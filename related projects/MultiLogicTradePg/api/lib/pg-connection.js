'use strict';

/**
 * Восстановление подключения к локальной PostgreSQL по кнопке в «Мониторинге системы».
 *
 * Повторяет действия установщика (installer/windows/scripts/install.ps1:
 * Get-PostgresPortCandidates / Select-PostgresTarget / Start-PostgresService / Write-ApiEnv):
 * - перебирает порт из api\.env, 5432 и соседние 5433–5440;
 * - если служба не отвечает — пытается её запустить;
 * - проверяет пароль пользователя postgres (по умолчанию 111, но запрашивается в UI);
 * - обновляет api\.env и подменяет живой пул API без перезапуска процесса.
 */
const fs = require('fs');
const net = require('net');
const path = require('path');
const { execFile } = require('child_process');
const { Client, Pool } = require('pg');

const ENV_PATH = path.join(__dirname, '..', '.env');

function poolConfig(overrides = {}) {
  return {
    host: process.env.PGHOST || 'localhost',
    port: Number(process.env.PGPORT) || 5432,
    database: process.env.PGDATABASE || 'multilogictrade',
    user: process.env.PGUSER || 'postgres',
    password: process.env.PGPASSWORD,
    max: Math.max(10, Math.min(40, Number(process.env.PGPOOL_MAX) || 24)),
    idleTimeoutMillis: 30_000,
    connectionTimeoutMillis: 15_000,
    ...overrides,
  };
}

/**
 * Пул-прокси: все модули API держат ссылку на один объект, поэтому подмена
 * внутреннего Pool применяется сразу ко всем роутам, раннеру и сторожам.
 */
function createSwitchablePool(initialOverrides = {}) {
  let inner = new Pool(poolConfig(initialOverrides));
  return {
    query: (...args) => inner.query(...args),
    connect: (...args) => inner.connect(...args),
    end: (...args) => inner.end(...args),
    on: (...args) => inner.on(...args),
    once: (...args) => inner.once(...args),
    removeListener: (...args) => inner.removeListener(...args),
    get totalCount() { return inner.totalCount; },
    get idleCount() { return inner.idleCount; },
    get waitingCount() { return inner.waitingCount; },
    async replace(config) {
      const next = new Pool(config);
      try {
        await next.query('SELECT 1');
      } catch (err) {
        await next.end().catch(() => {});
        throw err;
      }
      const old = inner;
      inner = next;
      await old.end().catch(() => {});
      return config;
    },
  };
}

function readEnvText() {
  try {
    return fs.readFileSync(ENV_PATH, 'utf8').replace(/^\uFEFF/, '');
  } catch {
    return '';
  }
}

function envValue(text, key) {
  const m = text.match(new RegExp(`^\\s*${key}\\s*=\\s*(.*)$`, 'm'));
  return m ? m[1].trim().replace(/^["']|["']$/g, '') : '';
}

function envFormat(value) {
  const s = String(value);
  return /[\s#"']/.test(s) ? `"${s.replace(/\\/g, '\\\\').replace(/"/g, '\\"')}"` : s;
}

function upsertEnv(text, values) {
  const lines = text.replace(/\r\n/g, '\n').split('\n');
  while (lines.length && !lines[lines.length - 1].trim()) lines.pop();
  for (const [key, val] of Object.entries(values)) {
    const idx = lines.findIndex((l) => new RegExp(`^\\s*${key}\\s*=`).test(l));
    if (idx >= 0) lines[idx] = `${key}=${val}`;
    else lines.push(`${key}=${val}`);
  }
  return lines.join('\r\n') + '\r\n';
}

function portCandidates(explicitPort, envText) {
  const out = [];
  const add = (p) => {
    const n = Number(p);
    if (Number.isInteger(n) && n > 0 && n <= 65535 && !out.includes(n)) out.push(n);
  };
  add(explicitPort);
  add(envValue(envText, 'PGPORT'));
  add(5432);
  for (let p = 5433; p <= 5440; p++) add(p);
  return out;
}

function isPortOpen(port, host = '127.0.0.1', timeoutMs = 400) {
  return new Promise((resolve) => {
    const socket = net.createConnection({ host, port });
    let done = false;
    const finish = (ok) => {
      if (done) return;
      done = true;
      socket.destroy();
      resolve(ok);
    };
    socket.setTimeout(timeoutMs);
    socket.once('connect', () => finish(true));
    socket.once('timeout', () => finish(false));
    socket.once('error', () => finish(false));
  });
}

async function probePort(port, password, database, timeoutMs = 2500) {
  const client = new Client({
    host: '127.0.0.1',
    port,
    user: 'postgres',
    password,
    database: 'postgres',
    connectionTimeoutMillis: timeoutMs,
    query_timeout: timeoutMs,
  });
  try {
    await client.connect();
    const { rows } = await client.query(
      'SELECT EXISTS(SELECT 1 FROM pg_database WHERE datname = $1) AS ok',
      [database]
    );
    return { ok: true, databaseExists: Boolean(rows[0]?.ok) };
  } catch (err) {
    return { ok: false, error: err };
  } finally {
    await client.end().catch(() => {});
  }
}

function runCommand(cmd, args, timeoutMs = 15000) {
  return new Promise((resolve) => {
    execFile(cmd, args, { timeout: timeoutMs, windowsHide: true }, (err, stdout, stderr) => {
      resolve({
        ok: !err,
        stdout: String(stdout || ''),
        stderr: String(stderr || ''),
        error: err?.message || '',
      });
    });
  });
}

async function startPostgresService() {
  if (process.platform === 'win32') {
    const ps =
      "$s = Get-Service | Where-Object { $_.Name -like 'postgresql*x64*15*' -or $_.Name -like 'postgresql-15*' -or $_.Name -like 'postgresql*' } | " +
      "Sort-Object { $_.Name -notlike '*15*' } | Select-Object -First 1; " +
      "if (-not $s) { 'NOT_FOUND' } elseif ($s.Status -ne 'Running') { Start-Service -Name $s.Name -ErrorAction Stop; (Get-Service -Name $s.Name).Status } else { 'RUNNING' }";
    const r = await runCommand('powershell.exe', [
      '-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-Command', ps,
    ]);
    return {
      ok: r.ok && !r.stdout.includes('NOT_FOUND'),
      detail: (r.stdout || r.stderr || r.error).trim().slice(0, 300),
    };
  }
  const r = await runCommand('systemctl', ['start', 'postgresql']);
  if (r.ok) return { ok: true, detail: 'started' };
  const r2 = await runCommand('service', ['postgresql', 'start']);
  return { ok: r2.ok, detail: (r2.stdout || r2.stderr || r2.error).trim().slice(0, 300) };
}

/** Проверить подключение, при необходимости поднять службу и применить новые настройки. */
async function connectPostgres(pool, { password, port } = {}) {
  if (typeof password !== 'string' || !password.trim() || password.length > 200) {
    const err = new Error('Укажите пароль пользователя postgres (по умолчанию 111).');
    err.status = 400;
    throw err;
  }
  const pass = password;
  const envText = readEnvText();
  const database = process.env.PGDATABASE || envValue(envText, 'PGDATABASE') || 'multilogictrade';
  const candidates = portCandidates(port, envText);

  let found = null;
  let authFailed = false;
  let lastError = '';

  const probeAll = async () => {
    for (const p of candidates) {
      if (!(await isPortOpen(p))) continue;
      const probe = await probePort(p, pass, database);
      if (probe.ok) {
        if (!found || (probe.databaseExists && !found.databaseExists)) {
          found = { port: p, databaseExists: probe.databaseExists };
        }
        if (probe.databaseExists) return true;
      } else {
        const msg = probe.error?.message || String(probe.error || '');
        // Код 28P01 надёжнее текста: сообщение PostgreSQL локализовано (не только EN).
        if (probe.error?.code === '28P01' || /password authentication failed|28P01/i.test(msg)) authFailed = true;
        else lastError = msg;
      }
    }
    return Boolean(found);
  };

  let serviceStarted = false;
  let serviceDetail = '';
  if (!(await probeAll())) {
    const svc = await startPostgresService();
    serviceStarted = svc.ok;
    serviceDetail = svc.detail;
    for (let i = 0; i < 8 && !(await probeAll()); i++) {
      await new Promise((resolve) => setTimeout(resolve, 1000));
    }
  }

  if (!found) {
    const err = new Error(
      authFailed
        ? `PostgreSQL отвечает, но пароль пользователя postgres не подошёл. Попробуйте 111 или пароль, заданный при установке (порты: ${candidates.join(', ')}).`
        : `Нет подключения к PostgreSQL на портах ${candidates.join(', ')} (ECONNREFUSED). ` +
          (serviceDetail ? `Служба: ${serviceDetail}. ` : '') +
          'Проверьте, запущена ли служба PostgreSQL и верен ли пароль пользователя postgres (по умолчанию 111).'
    );
    err.status = 503;
    throw err;
  }
  if (!found.databaseExists) {
    const err = new Error(
      `PostgreSQL отвечает на порту ${found.port}, но база «${database}» не найдена. Переустановите приложение или создайте БД.`
    );
    err.status = 503;
    throw err;
  }

  const values = {
    PGHOST: 'localhost',
    PGPORT: String(found.port),
    PGDATABASE: database,
    PGUSER: 'postgres',
    PGPASSWORD: envFormat(pass),
  };
  // Если api\.env отсутствует, сохраняем базовые настройки API, чтобы после
  // перезапуска не потерялись PORT / CORS_ORIGIN / параметры раннера.
  const baseText = envText || [
    `PORT=${process.env.PORT || 3000}`,
    `CORS_ORIGIN=${process.env.CORS_ORIGIN || 'http://localhost:4200'}`,
    `TRADE_RUNNER_INTERVAL_MS=${process.env.TRADE_RUNNER_INTERVAL_MS || 15000}`,
    `TRADE_RUNNER_REQUIRE_UI=${process.env.TRADE_RUNNER_REQUIRE_UI || 0}`,
  ].join('\r\n') + '\r\n';
  fs.writeFileSync(ENV_PATH, upsertEnv(baseText, values), 'utf8');
  Object.assign(process.env, {
    PGHOST: values.PGHOST,
    PGPORT: values.PGPORT,
    PGDATABASE: database,
    PGUSER: 'postgres',
    PGPASSWORD: pass,
  });
  if (pool && typeof pool.replace === 'function') {
    await pool.replace(poolConfig({ password: pass }));
  }

  return {
    ok: true,
    host: values.PGHOST,
    port: found.port,
    database,
    databaseExists: true,
    serviceStarted,
    envUpdated: true,
    checkedPorts: candidates,
    ...(lastError ? { lastError } : {}),
  };
}

module.exports = {
  poolConfig,
  createSwitchablePool,
  connectPostgres,
  portCandidates,
  upsertEnv,
};
