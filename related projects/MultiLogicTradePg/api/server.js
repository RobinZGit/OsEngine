/**
 * MultiLogicTradePg Express API — мост Angular ↔ PostgreSQL.
 *
 * Маршруты разнесены по api/routes/* (Phase A). Общие хелперы — api/lib/server-shared.js.
 *
 * Группы:
 * - settings — health, settings, maintenance
 * - indicators / market — рынок и индикаторы
 * - references — brokers, exchanges, accounts
 * - logics / trades / backtest — торговые логики
 * - ops — tech-log, processes, schema
 */
require('dotenv').config();

// Set before other TLS use when possible (https.Agent in tbank-tls is the real fix).
const path = require('path');
const fs = require('fs');
const _ruPem = path.join(__dirname, 'certs', 'russiantrustedca.pem');
if (fs.existsSync(_ruPem)) {
  process.env.NODE_EXTRA_CA_CERTS = _ruPem;
}

// T-Bank Invest needs Russian Trusted CA (gosuslugi.ru/crt); Node ignores Windows store.
const { ensureTbankTls } = require('./lib/tbank-tls');

const express = require('express');
const cors = require('cors');
const { Pool } = require('pg');
const { resumeOrphanBacktests, sweepStaleBacktestRuns } = require('./logic-backtest');
const { startTradeRunner } = require('./trade-runner');
const { startMaintenanceScheduler } = require('./maintenance-scheduler');
const { startBrowserSignalWatch } = require('./lib/browser-focus');
const { startTerminalStopWatch } = require('./lib/terminal-stop-watch');
const { createRouteContext, resumeOrphanWarmups } = require('./lib/server-shared');
const { describeHttpStatus, decorate } = require('./lib/error-codes');
const { writeErrorLog, levelForHttpStatus } = require('./lib/error-log');

const registerSettingsRoutes = require('./routes/settings');
const registerInternalTbankRoutes = require('./routes/internal-tbank');
const registerIndicatorsRoutes = require('./routes/indicators');
const registerMarketRoutes = require('./routes/market');
const registerReferencesRoutes = require('./routes/references');
const registerLogicsRoutes = require('./routes/logics');
const registerFilterAnalysisRoutes = require('./routes/filter-analysis');
const registerTradesRoutes = require('./routes/trades');
const registerBacktestRoutes = require('./routes/backtest');
const registerOpsRoutes = require('./routes/ops');
const registerTerminalRoutes = require('./routes/terminal');
const registerMonitoringRoutes = require('./routes/monitoring');
const registerTrainerRoutes = require('./routes/trainer');
const registerSqlRoutes = require('./routes/sql');

const app = express();
const port = Number(process.env.PORT) || 3000;
const corsOrigin = process.env.CORS_ORIGIN || 'http://localhost:4200';
const corsOrigins = corsOrigin.split(',').map((s) => s.trim()).filter(Boolean);
const allowLocalhost = (origin) => /^https?:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/.test(origin);

const pool = new Pool({
  host: process.env.PGHOST || 'localhost',
  port: Number(process.env.PGPORT) || 5432,
  database: process.env.PGDATABASE || 'multilogictrade',
  user: process.env.PGUSER || 'postgres',
  password: process.env.PGPASSWORD,
  max: Math.max(10, Math.min(40, Number(process.env.PGPOOL_MAX) || 24)),
  idleTimeoutMillis: 30_000,
  connectionTimeoutMillis: 15_000,
});

const ctx = createRouteContext(pool);

app.use(cors({
  origin(origin, cb) {
    if (!origin || corsOrigins.includes(origin) || allowLocalhost(origin)) return cb(null, true);
    return cb(null, false);
  },
}));
app.use(express.json());

app.use((req, res, next) => {
  res.on('finish', () => {
    const status = res.statusCode;
    if (status < 400) return;
    const info = describeHttpStatus(status);
    console.warn(
      `[HTTP ${status}] ${req.method} ${req.originalUrl}` + (info ? `\n         -> ${info}` : '')
    );
    // Журнал «Мониторинг системы»: 4xx → warning, 5xx → error.
    const level = levelForHttpStatus(status);
    if (level) {
      writeErrorLog(pool, {
        level,
        source: 'api',
        category: 'http',
        code: `HTTP_${status}`,
        message: `${req.method} ${req.originalUrl} → HTTP ${status}`,
        detail: info,
        endpoint: req.originalUrl,
        httpStatus: status,
        method: req.method,
      });
    }
  });
  next();
});

// Необработанные исключения процесса — в журнал ошибок (не даём API молча упасть).
process.on('unhandledRejection', (reason) => {
  const err = reason instanceof Error ? reason : new Error(String(reason));
  console.error('[unhandledRejection]', decorate(err.message || String(reason)));
  writeErrorLog(pool, {
    level: 'fatal',
    source: 'process',
    category: 'process',
    code: 'UNHANDLED_REJECTION',
    message: err.message || String(reason),
    detail: err.stack,
  });
});

process.on('uncaughtException', (err) => {
  console.error('[uncaughtException]', err?.stack || err?.message || err);
  writeErrorLog(pool, {
    level: 'fatal',
    source: 'process',
    category: 'process',
    code: 'UNCAUGHT_EXCEPTION',
    message: err?.message || String(err),
    detail: err?.stack,
  });
});

registerSettingsRoutes(app, ctx);
registerInternalTbankRoutes(app, ctx);
registerIndicatorsRoutes(app, ctx);
registerMarketRoutes(app, ctx);
registerReferencesRoutes(app, ctx);
registerLogicsRoutes(app, ctx);
registerFilterAnalysisRoutes(app, ctx);
registerTradesRoutes(app, ctx);
registerBacktestRoutes(app, ctx);
registerOpsRoutes(app, ctx);
registerTerminalRoutes(app, ctx);
registerMonitoringRoutes(app, ctx);
registerTrainerRoutes(app, ctx);
registerSqlRoutes(app, ctx);

app.use((_req, res) => {
  res.status(404).json({
    error: `Маршрут API не найден. Перезапустите web\\MultiLogic_Trade_Progress_Start.bat.`,
  });
});

(async () => {
  try {
    const tlsInfo = await ensureTbankTls();
    if (tlsInfo.ok) {
      console.log(`T-Bank TLS: Russian Trusted CA ready (${tlsInfo.path})`);
    } else {
      console.warn(
        `T-Bank TLS: ${tlsInfo.error || 'CA not loaded'} — install https://www.gosuslugi.ru/crt`
      );
    }
  } catch (err) {
    console.warn('T-Bank TLS init:', err.message);
  }

  app.listen(port, () => {
    console.log(`MultiLogicTrade API: http://localhost:${port}`);
    console.log(`CORS origin: ${corsOrigin}`);
    // Keep SQL→Node PostOrder proxy URL in sync with this process PORT.
    pool
      .query(
        `
      INSERT INTO parameter_values (parameter_set_id, parameter_type_id, value)
      SELECT ps.id, pt.id, $1
      FROM parameter_sets ps
      CROSS JOIN parameter_types pt
      WHERE ps.name = 'Default'
        AND pt.short_name = 'APP_TBANK_ORDER_NODE_URL'
      ON CONFLICT (parameter_set_id, parameter_type_id)
      DO UPDATE SET value = EXCLUDED.value
      `,
        [`http://127.0.0.1:${port}`]
      )
      .then(() => console.log(`T-Bank order Node URL: http://127.0.0.1:${port}`))
      .catch((err) => console.warn('APP_TBANK_ORDER_NODE_URL sync skipped:', err.message));
    startTradeRunner(pool);
    startMaintenanceScheduler(pool);
    // #998: поднимаем окно браузера при новом сигнале терминала (независимо от вкладки).
    startBrowserSignalWatch(pool);
    // #999: стоп-лосс / тейк-профит терминала — закрываем позицию при уходе цены за порог.
    startTerminalStopWatch(pool, `http://127.0.0.1:${port}`);
    pool
      .query(
        `
      SELECT COUNT(*)::int AS n
      FROM logics l
      JOIN accounts a ON a.id = l.account_id
      WHERE (l.is_enabled = TRUE OR COALESCE(l.use_as_terminal_signal, FALSE))
        AND a.is_active = TRUE
      `
      )
      .then((r) => {
        const n = r.rows[0]?.n ?? 0;
        console.log(`Enabled logics for live trading: ${n}`);
        if (n === 0) {
          console.log(
            'No enabled logics — open Angular UI and turn on the logic checkbox, or keep this API running after enable.'
          );
        }
      })
      .catch((err) => console.error('enabled logics count', err.message));
    pool
      .query(`SELECT logic_sync_all_real_account_balances() AS n`)
      .then((r) => {
        const n = r.rows[0]?.n;
        if (n != null) {
          console.log(`Real account balances synced for ${n} logic(s)`);
        }
      })
      .catch((err) => console.error('logic_sync_all_real_account_balances', err.message));
    resumeOrphanWarmups(pool)
      .then((r) => {
        console.log(
          `Warm-up resume: watching=${r.watching} finished_enabled=${r.finished}`
        );
      })
      .catch((err) => console.error('resumeOrphanWarmups', err));
    resumeOrphanBacktests(pool)
      .then((r) => {
        console.log(
          `Backtest resume: scheduled=${r.scheduled ?? 0} found=${r.found ?? 0}`
        );
      })
      .catch((err) => console.error('resumeOrphanBacktests', err));
    // Safety net: close stale in-progress runs whose worker died/timed out.
    const backtestStaleSweepMs = Math.max(60_000, Number(process.env.BACKTEST_STALE_SWEEP_MS) || 60_000);
    const backtestStaleMs = Math.max(120_000, Number(process.env.BACKTEST_STALE_MS) || 5 * 60_000);
    setInterval(() => {
      sweepStaleBacktestRuns(pool, backtestStaleMs)
        .then((r) => { if (r && r.marked) console.warn(`Backtest stale sweep: marked=${r.marked} staleSec=${r.staleSec}`); })
        .catch((err) => console.error('sweepStaleBacktestRuns', err));
    }, backtestStaleSweepMs);
    console.log('API ready — keep this window open. Trade cycles every 15s (see lines below).');
    console.log(
      'Коды ошибок расшифровываются ниже (HTTP 429, ETIMEDOUT ...). Справочник: node api/lib/error-codes.js'
    );
  });
})();
