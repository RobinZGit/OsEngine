'use strict';

/**
 * Вкладка «SQL»: безопасный read-only терминал PostgreSQL.
 *
 * POST /api/sql/query — один оператор SELECT / WITH / EXPLAIN.
 * Запрос выполняется в отдельной транзакции READ ONLY с таймаутами и лимитом
 * строк. Любые мутации, служебные команды и блокирующие конструкции
 * отклоняются до обращения к БД.
 */

const { writeTechLogEvent } = require('../lib/tech-log');
const { writeErrorLog } = require('../lib/error-log');

const MAX_SQL_LENGTH = 8000;
const DEFAULT_MAX_ROWS = 200;
const MAX_ROWS_LIMIT = 500;
const STATEMENT_TIMEOUT = '5s';
const LOCK_TIMEOUT = '1s';

// Ключевые слова, которые не должны встречаться в читающем запросе.
// Проверка идёт по тексту без строковых литералов и комментариев.
const FORBIDDEN_WORDS = new RegExp(
  '\\b(INSERT|UPDATE|DELETE|MERGE|CREATE|ALTER|DROP|TRUNCATE|GRANT|REVOKE|COPY|' +
    'CALL|DO|EXECUTE|VACUUM|ANALYZE|REFRESH|REINDEX|CLUSTER|COMMENT|LOCK|BEGIN|' +
    'COMMIT|ROLLBACK|SAVEPOINT|PREPARE|DEALLOCATE|DISCARD|LISTEN|UNLISTEN|NOTIFY|' +
    'SET|RESET|INTO|IMPORT|SECURITY|LATERAL)\\b',
  'i'
);

// SELECT FOR UPDATE/SHARE снимает блокировки строк — в терминале не нужно.
const FORBIDING_LOCKS = /\bFOR\s+(NO\s+KEY\s+UPDATE|KEY\s+SHARE|UPDATE|SHARE)\b/i;

// Функции, меняющие состояние сервера или читающие файлы/завершающие бэкенды.
const FORBIDDEN_FUNCTIONS = new RegExp(
  '\\b(pg_sleep|pg_terminate_backend|pg_cancel_backend|dblink|pg_read_file|' +
    'pg_read_binary_file|pg_ls_dir|pg_stat_file|lo_import|lo_export|set_config|' +
    'pg_advisory_lock|pg_advisory_xact_lock|pg_advisory_unlock|pg_advisory_unlock_all)\\b',
  'i'
);

/**
 * Приводит SQL к «плоскому» виду для проверок: комментарии и строковые
 * литералы заменяются пробелами, кавычки и длина текста сохраняются.
 * Благодаря сохранению длины индексы совпадают с исходным запросом.
 */
function flattenSql(sql) {
  let out = '';
  let i = 0;
  const n = sql.length;

  const blank = (count) => {
    for (let k = 0; k < count; k += 1) {
      out += sql[i + k] === '\n' ? '\n' : ' ';
    }
    i += count;
  };

  while (i < n) {
    const ch = sql[i];
    const next = sql[i + 1];

    if (ch === '-' && next === '-') {
      const start = i;
      while (i < n && sql[i] !== '\n') i += 1;
      blank(i - start);
      continue;
    }

    if (ch === '/' && next === '*') {
      let depth = 1;
      const start = i;
      i += 2;
      while (i < n && depth > 0) {
        if (sql[i] === '/' && sql[i + 1] === '*') {
          depth += 1;
          i += 2;
        } else if (sql[i] === '*' && sql[i + 1] === '/') {
          depth -= 1;
          i += 2;
        } else {
          i += 1;
        }
      }
      blank(i - start);
      continue;
    }

    // dollar-quoted строки: $$...$$, $tag$...$tag$
    const dollar = /^\$[A-Za-z_][A-Za-z0-9_]*\$|^\$\$/.exec(sql.slice(i, i + 80));
    if (dollar) {
      const tag = dollar[0];
      const close = sql.indexOf(tag, i + tag.length);
      const end = close === -1 ? n : close + tag.length;
      blank(end - i);
      continue;
    }

    // Строковый литерал: содержимое скрываем, кавычки оставляем.
    if (ch === "'") {
      out += "'";
      i += 1;
      while (i < n) {
        if (sql[i] === "'") {
          if (sql[i + 1] === "'") {
            out += '  ';
            i += 2;
            continue;
          }
          out += "'";
          i += 1;
          break;
        }
        out += sql[i] === '\n' ? '\n' : ' ';
        i += 1;
      }
      continue;
    }

    // Идентификатор в кавычках: содержимое скрываем от проверки ключевых слов.
    if (ch === '"') {
      out += '"';
      i += 1;
      while (i < n) {
        if (sql[i] === '"') {
          if (sql[i + 1] === '"') {
            out += '  ';
            i += 2;
            continue;
          }
          out += '"';
          i += 1;
          break;
        }
        out += ' ';
        i += 1;
      }
      continue;
    }

    out += ch;
    i += 1;
  }

  return out;
}

function validationError(message) {
  const err = new Error(message);
  err.readOnlyValidation = true;
  return err;
}

/**
 * Проверяет и возвращает текст одного безопасного запроса.
 */
function prepareReadOnlySql(input) {
  const sql = String(input || '').trim();
  if (!sql) throw validationError('Введите SQL-запрос');
  if (sql.length > MAX_SQL_LENGTH) {
    throw validationError(`Запрос слишком длинный (максимум ${MAX_SQL_LENGTH} символов)`);
  }
  if (/^\s*[\\:]/.test(sql)) {
    throw validationError('Служебные команды psql запрещены');
  }

  const flat = flattenSql(sql);
  const statements = flat.split(';').map((part) => part.trim()).filter(Boolean);
  if (statements.length !== 1) {
    throw validationError('Разрешён только один SQL-запрос за раз');
  }

  const kind = /^(SELECT|WITH|EXPLAIN)\b/i.exec(statements[0]);
  if (!kind) {
    throw validationError('Разрешены только запросы SELECT, WITH и EXPLAIN');
  }

  if (FORBIDDEN_WORDS.test(flat)) {
    throw validationError('Запрос содержит запрещённую команду изменения данных или схемы');
  }
  if (FORBIDING_LOCKS.test(flat)) {
    throw validationError('Блокирующие конструкции FOR UPDATE / FOR SHARE запрещены');
  }
  if (FORBIDDEN_FUNCTIONS.test(flat)) {
    throw validationError('Запрос содержит запрещённую служебную функцию');
  }
  if (kind[1].toUpperCase() === 'EXPLAIN' && !/^EXPLAIN\s*(\([^)]*\))?\s*(SELECT|WITH)\b/i.test(statements[0])) {
    throw validationError('EXPLAIN допускается только для SELECT или WITH');
  }

  // Индексы flat совпадают с исходным текстом: отрезаем хвост после «;».
  const lastSemicolon = flat.lastIndexOf(';');
  return (lastSemicolon >= 0 ? sql.slice(0, lastSemicolon) : sql).trim();
}

function normalizeMaxRows(value) {
  const n = Number(value);
  if (!Number.isFinite(n) || n <= 0) return DEFAULT_MAX_ROWS;
  return Math.min(MAX_ROWS_LIMIT, Math.max(1, Math.floor(n)));
}

module.exports = function registerSqlRoutes(app, ctx) {
  const { pool } = ctx;

  app.post('/api/sql/query', async (req, res) => {
    const startedAt = Date.now();
    let maxRows = DEFAULT_MAX_ROWS;
    try {
      maxRows = normalizeMaxRows(req.body && req.body.maxRows);
      const safeSql = prepareReadOnlySql(req.body && req.body.sql);
      const isExplain = /^EXPLAIN\b/i.test(safeSql);

      const client = await pool.connect();
      let result;
      try {
        await client.query('BEGIN TRANSACTION READ ONLY');
        await client.query(`SET LOCAL statement_timeout = '${STATEMENT_TIMEOUT}'`);
        await client.query(`SET LOCAL lock_timeout = '${LOCK_TIMEOUT}'`);
        result = isExplain
          ? await client.query(safeSql)
          : await client.query(`SELECT * FROM (${safeSql}) AS q LIMIT $1`, [maxRows]);
      } finally {
        try {
          await client.query('ROLLBACK');
        } catch {
          // Транзакция уже закрыта сервером — соединение всё равно освобождаем.
        }
        client.release();
      }

      const columns = result.fields.map((f) => f.name);
      const rows = result.rows.map((row) => Object.values(row));
      const rowCount = rows.length;
      const payload = {
        ok: true,
        columns,
        rows,
        rowCount,
        truncated: !isExplain && rowCount >= maxRows,
        durationMs: Date.now() - startedAt,
        maxRows,
      };

      try {
        await writeTechLogEvent(pool, {
          threadKey: 'sql.terminal',
          operation: 'sql.query',
          message: `rows=${rowCount}, ms=${payload.durationMs}`,
          payload: { maxRows, truncated: payload.truncated, explain: isExplain },
        });
      } catch {
        // Журнал не должен ломать ответ терминала.
      }
      return res.json(payload);
    } catch (err) {
      const message = err && err.message ? String(err.message).slice(0, 2000) : 'Ошибка запроса';
      if (!err.readOnlyValidation) {
        try {
          await writeErrorLog(pool, {
            level: 'error',
            source: 'api',
            category: 'sql',
            code: err && err.code ? `SQL_${err.code}` : 'SQL_QUERY_FAILED',
            message: 'Ошибка выполнения read-only SQL-запроса',
            detail: `durationMs=${Date.now() - startedAt}; code=${err && err.code ? err.code : 'unknown'}`,
            endpoint: req.originalUrl,
            httpStatus: 400,
            method: req.method,
          });
        } catch {
          // Игнорируем сбой журналирования.
        }
      }
      return res.status(400).json({ ok: false, error: message });
    }
  });
};

module.exports.prepareReadOnlySql = prepareReadOnlySql;
module.exports.normalizeMaxRows = normalizeMaxRows;
