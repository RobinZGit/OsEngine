/** Стандартные запросы вкладки SQL. Только чтение, по одному оператору. */
export interface SqlPreset {
  id: string;
  title: string;
  hint: string;
  sql: string;
}

export const SQL_PRESETS: SqlPreset[] = [
  {
    id: 'fake1-balance-logic',
    title: 'Счёт FAKE 1 и баланс логики',
    hint: 'Проверка из разбора 51009: счёт, is_active, terminal_cash, привязка логики',
    sql: `SELECT
  a.id AS account_id,
  a.account_code,
  a.account_type,
  a.is_active AS account_is_active,
  a.terminal_cash,
  b.code AS broker_code,
  l.id AS logic_id,
  l.name AS logic_name,
  l.is_enabled,
  (SELECT p.param_value FROM logic_params p
    WHERE p.logic_id = l.id AND p.param_key = 'current_balance') AS current_balance,
  (SELECT p.param_value FROM logic_params p
    WHERE p.logic_id = l.id AND p.param_key = 'initial_balance') AS initial_balance,
  (SELECT p.param_value FROM logic_params p
    WHERE p.logic_id = l.id AND p.param_key = 'last_trade_check_at') AS last_trade_check_at
FROM accounts a
JOIN brokers b ON b.id = a.broker_id
LEFT JOIN logics l ON l.account_id = a.id
WHERE a.account_code = 'FAKE 1'
   OR lower(a.account_type) = 'fake'
   OR l.name = 'KC Revert + STOCH M5 slope fake test'
ORDER BY a.id, l.id`,
  },
  {
    id: 'sizing-base',
    title: 'База размера позиции и qty',
    hint: 'Почему нет сделок: terminal_cash vs current_balance и расчёт количества',
    sql: `SELECT
  l.id AS logic_id,
  a.id AS account_id,
  a.account_type,
  a.terminal_cash,
  (SELECT p.param_value FROM logic_params p
    WHERE p.logic_id = l.id AND p.param_key = 'current_balance') AS current_balance,
  (SELECT p.param_value FROM logic_params p
    WHERE p.logic_id = l.id AND p.param_key = 'position_size_base') AS position_size_base,
  (SELECT p.param_value FROM logic_params p
    WHERE p.logic_id = l.id AND p.param_key = 'position_size_pct') AS position_size_pct,
  logic_calc_open_quantity(
    GREATEST(0, COALESCE(a.terminal_cash, 0)),
    COALESCE(NULLIF((SELECT p.param_value FROM logic_params p
      WHERE p.logic_id = l.id AND p.param_key = 'position_size_pct'), '')::numeric, 0),
    77.37,
    1
  ) AS qty_at_price_77_37
FROM logics l
JOIN accounts a ON a.id = l.account_id
WHERE l.id = 51009`,
  },
  {
    id: 'all-accounts',
    title: 'Все счета: реальные и fake',
    hint: 'Брокер, тип, активность и терминальный кэш',
    sql: `SELECT
  a.id,
  a.account_code,
  a.name,
  a.account_type,
  a.is_efficient,
  a.is_active,
  a.terminal_cash,
  b.code AS broker_code
FROM accounts a
JOIN brokers b ON b.id = a.broker_id
ORDER BY a.account_type, a.id`,
  },
  {
    id: 'all-logics',
    title: 'Все логики и их счета',
    hint: 'Включение, счёт, активность счёта, балансы params vs terminal',
    sql: `SELECT
  l.id,
  l.name,
  l.is_enabled,
  a.account_code,
  a.account_type,
  a.is_active AS account_is_active,
  a.terminal_cash,
  (SELECT p.param_value FROM logic_params p
    WHERE p.logic_id = l.id AND p.param_key = 'current_balance') AS current_balance,
  (SELECT p.param_value FROM logic_params p
    WHERE p.logic_id = l.id AND p.param_key = 'last_trade_check_at') AS last_trade_check_at
FROM logics l
LEFT JOIN accounts a ON a.id = l.account_id
ORDER BY l.id`,
  },
  {
    id: 'todays-trades',
    title: 'Сделки за сегодня',
    hint: 'Все сделки боя и теста с ценой,quantity и причиной',
    sql: `SELECT
  t.id,
  t.logic_id,
  l.name AS logic_name,
  t.created_at,
  t.bar_dt,
  t.security_id,
  t.position_event,
  t.side_id,
  t.status,
  t.quantity,
  t.price,
  t.financial_result,
  t.trade_reason,
  t.is_test,
  t.is_simulated
FROM logic_trades t
LEFT JOIN logics l ON l.id = t.logic_id
WHERE t.created_at >= CURRENT_DATE
ORDER BY t.id DESC
LIMIT 200`,
  },
  {
    id: 'open-positions',
    title: 'Открытые позиции по логикам',
    hint: 'logic_count_open_positions — быстрое состояние боя',
    sql: `SELECT
  l.id,
  l.name,
  l.is_enabled,
  logic_count_open_positions(l.id) AS open_positions
FROM logics l
ORDER BY l.id`,
  },
  {
    id: 'logic-params',
    title: 'Параметры логики 51009',
    hint: 'Все параметры одной логики по ключу',
    sql: `SELECT p.param_key, p.param_value, p.value_type
FROM logic_params p
WHERE p.logic_id = 51009
ORDER BY p.param_key`,
  },
  {
    id: 'logic-signals',
    title: 'Сигналы и стопы логики 51009',
    hint: 'Формулы, активность и стоп-правила',
    sql: `SELECT
  'signal' AS kind,
  s.id::text AS row_id,
  i.code AS indicator_code,
  s.formula,
  s.position_event,
  s.position_side,
  s.is_active::text AS is_active
FROM logic_indicator_signals s
LEFT JOIN indicators i ON i.id = s.indicator_id
WHERE s.logic_id = 51009
UNION ALL
SELECT
  'stop' AS kind,
  st.id::text AS row_id,
  st.rule_kind AS indicator_code,
  st.scope_type AS formula,
  NULL AS position_event,
  NULL AS position_side,
  st.is_active::text AS is_active
FROM logic_stops st
WHERE st.logic_id = 51009
ORDER BY kind, row_id`,
  },
  {
    id: 'logic-securities',
    title: 'Бумаги логики 51009',
    hint: 'Portfolio логики и флаги пауз/инверсии',
    sql: `SELECT
  s.security_id,
  sec.name AS security_name,
  s.display_order,
  s.is_active,
  s.real_trading_paused,
  s.real_trading_inverted
FROM logic_securities s
LEFT JOIN securities sec ON sec.id = s.security_id
WHERE s.logic_id = 51009
ORDER BY s.display_order`,
  },
  {
    id: 'api-errors',
    title: 'Ошибки API за сутки',
    hint: 'Журнал «Мониторинг системы»',
    sql: `SELECT
  e.created_at,
  e.level,
  e.category,
  e.code,
  e.message,
  e.http_status,
  e.endpoint
FROM app_error_log e
WHERE e.created_at >= now() - interval '1 day'
ORDER BY e.created_at DESC
LIMIT 200`,
  },
  {
    id: 'indicator-errors',
    title: 'Ошибки индикаторов и цен',
    hint: 'trade.indicator.error / trade.prices.error из tech log',
    sql: `SELECT
  tl.created_at,
  tl.operation,
  tl.logic_id,
  tl.security_id,
  tl.message,
  tl.payload
FROM app_tech_log tl
WHERE tl.operation IN ('trade.indicator.error', 'trade.prices.error')
ORDER BY tl.created_at DESC
LIMIT 200`,
  },
];
