-- ============================================
-- MultiLogicTrade — шаг 1: таблицы и справочники
-- Версия: v66 (идемпотентный запуск)
-- v66: режим торговых периодов non_trading_periods_mode (off|trading|non_trading) вместо чекбокса
-- v65: мультитаймфрейм-сигналы tf=<База>[×k] (#843): уникальность timeframes(tf/sec)
--      для автосоздания производных ТФ (M7 и т.п.); сами ТФ создаёт signal_tf_id_for_sec
-- v64: T-Bank API host invest-public-api.tbank.ru (не tinkoff.ru); см. developer.tbank.ru network
-- v63: APP_TBANK_ORDER_CHANNEL (postgres|node) — канал боевых PostOrder; node = прокси через локальный API
-- v62: EOD close (close_positions_eod) не зависит от use_non_trading_periods; last bar до вечернего окна
-- v61: убран целевой DELETE Futures Price Channel / Fuge (seed и так не ставится; локальные копии не трогаем)
-- v60: убран seed «Futures Price Channel and LNREG Base Asset» (contango/base_asset/DONCHIAN остаются)
-- v59: signal_acts_on += contango (синтет. ряд fut−und); таблица contango_securities
-- v58: rename seed «Futures Price Channel…» (было Fuge); sell_futures_before_expiry / days
-- v57: signal_acts_on (security|base_asset); underlying_security_id у futures; DONCHIAN
-- v56: seed «LinReg Fade Twice Optimized» — OPT(std_dev,10)+OPT(period,10)
-- v54: install-on-top ensure всех seed-логик (в т.ч. LinReg Fade Optimized); бумаги Optimized после назначения LinReg Fade
--      + sql/ensure_seed_logics.sql (post-01, installer проверяет наличие LinReg Fade Optimized)
-- v53: logic_backtest_runs.last_opt_eval_bar_dt — курсор OPT в тесте (не трогает live param)
-- v52: logic_opt_param_history — снимок/promote параметров OPT для отчёта теста
-- v51: position_size_base default = free_cash (свободные деньги)
-- v50: order_execution — тип заявок market|limit (по умолчанию market)
-- v49: logic_backtest_reports — сохранённые HTML-отчёты тестов (async, не в hot loop)
-- v47: +8 контртренд OsEngine Custom (прокси на calc-индикаторы; без DELETE)
-- v46: неторговые периоды MOEX; close_positions_eod; use_non_trading_periods
-- v45: +5 тренд +10 контртренд OsEngine; seed без DELETE (INSERT IF NOT EXISTS / DO NOTHING)
-- v44: logics.note — примечание; +5 контртрендовых OsEngine; подписи типа стратегии у seed
-- v43c: logic_trades.run_id — привязка тестовых сделок к прогону (изоляция финреза)
-- v43: комиссия default 0.03; L1–L4 из MultiLogicTradeA; LINREG/ADX/CCI calc
-- v42: rating_lookback_days — окно предрасчёта боевого рейтинга сигналов при enable
-- v41: пакет из 10 классических логик (OsEngine-style) + демо; все на FAKE, все акции
-- v40: сигналы AND (все open/close стороны); rating; base_annual_rate_pct; pending рейтинга
-- v39: DROP logics_detail; убраны дубликаты колонок logics → logic_params;
--      legacy-поля indicator_values/parameter_*; prices.trades
-- v38: logic_indicator_signals.position_event (open|close); logic_trades.position_event
-- ============================================
-- Подключение: база multilogictrade
-- Можно выполнять многократно: объекты и строки не дублируются.
-- Используются CREATE IF NOT EXISTS и INSERT ... ON CONFLICT DO NOTHING/UPDATE.
--
-- ================================================================
-- ПЕРЕД ЗАПУСКОМ ЭТОГО СКРИПТА
-- ================================================================
--
-- 1. Выполнен 00_create_database.sql (база multilogictrade создана).
-- 2. Query Tool / psql подключены к multilogictrade, НЕ к postgres.
-- 3. Расширения PostgreSQL для этого шага НЕ нужны
--    (ни http, ни postgis, ни pg_cron).
--
-- Следующий шаг после успешного выполнения:
--   02_multilogictrade_functions_and_procedures.sql
--   Перед HTTP-блоком в 02 — установить pgsql-http (см. комментарии в 02).
--
-- psql:
--   psql -U postgres -d multilogictrade -f 01_multilogictrade_tables_and_data.sql
-- ================================================================
-- ============================================

-- ============================================

-- Блок миграции: v36 — стоп-лосс (security_resume), is_shadow, pause/resume по бумаге
-- ============================================
DO $$
BEGIN
    ALTER TABLE logic_stops DROP CONSTRAINT IF EXISTS logic_stops_scope_type_check;
    ALTER TABLE logic_stops ADD CONSTRAINT logic_stops_scope_type_check
        CHECK (scope_type IN (
            'security', 'security_resume', 'security_inversion', 'portfolio', 'portfolio_resume',
            'portfolio_ltp_renew', 'security_ltp_renew'
        ));
EXCEPTION
    WHEN undefined_table THEN NULL;
    WHEN duplicate_object THEN NULL;
END $$;

-- Блок миграции: обновление существующей схемы v16 → v17
-- ============================================
DO $$
BEGIN
    NULL;
END $$;

-- Блок миграции: обновление существующей схемы v15 → v16
-- ============================================
DO $$
BEGIN
    NULL;
END $$;

-- Блок миграции: обновление существующей схемы v14 → v15
-- ============================================
DO $$
BEGIN
    UPDATE logic_stops SET scope_type = 'security' WHERE scope_type = 'logic';
EXCEPTION
    WHEN undefined_table THEN NULL;
END $$;

DO $$
BEGIN
    ALTER TABLE logic_stops DROP CONSTRAINT IF EXISTS logic_stops_scope_type_check;
    ALTER TABLE logic_stops ADD CONSTRAINT logic_stops_scope_type_check
        CHECK (scope_type IN (
            'security', 'security_resume', 'security_inversion', 'portfolio', 'portfolio_resume',
            'portfolio_ltp_renew', 'security_ltp_renew'
        ));
EXCEPTION
    WHEN undefined_table THEN NULL;
    WHEN duplicate_object THEN NULL;
END $$;

-- Блок миграции: обновление существующей схемы v13 → v14
-- ============================================
DO $$
BEGIN
    NULL;
END $$;

-- Блок миграции: обновление существующей схемы v12 → v13
-- ============================================
DO $$
BEGIN
    NULL;
END $$;

-- Блок миграции: обновление существующей схемы v11 → v12
-- ============================================
DO $$
BEGIN
    -- Убираем глобальный UNIQUE(prefix): один тикер может быть у акции и фьючерса
    IF EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'security_prefixes_prefix_key'
          AND conrelid = 'security_prefixes'::regclass
    ) THEN
        ALTER TABLE security_prefixes DROP CONSTRAINT security_prefixes_prefix_key;
    END IF;
EXCEPTION
    WHEN undefined_table THEN NULL;
END $$;

-- ============================================
-- Таблица: security_types (типы ценных бумаг)
-- ============================================
CREATE TABLE IF NOT EXISTS security_types (
    id SERIAL PRIMARY KEY,
    name VARCHAR(50) NOT NULL UNIQUE
);
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE security_types ADD COLUMN IF NOT EXISTS name VARCHAR(50);

-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.




INSERT INTO security_types (name) VALUES
    ('Stock'),
    ('Bond'),
    ('Futures'),
    ('Options'),
    ('ETF'),
    ('CFD'),
    ('Warrant'),
    ('Swap'),
    ('Commodity'),
    ('Index'),
    ('Forex'),
    ('MutualFund'),
    ('PreferredStock'),
    ('ConvertibleBond')
ON CONFLICT (name) DO NOTHING;

ALTER TABLE security_types DROP COLUMN IF EXISTS note;

COMMENT ON TABLE security_types IS 'Таблица типов ценных бумаг';

-- ============================================
-- Таблица: exchanges (торговые площадки)
-- ============================================
CREATE TABLE IF NOT EXISTS exchanges (
    id SERIAL PRIMARY KEY,
    name VARCHAR(50) NOT NULL UNIQUE
);
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE exchanges ADD COLUMN IF NOT EXISTS name VARCHAR(50);

-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.




INSERT INTO exchanges (name) VALUES ('MOEX'), ('SPB')
ON CONFLICT (name) DO NOTHING;

COMMENT ON TABLE exchanges IS 'Таблица торговых площадок';

-- ============================================
-- Таблица: securities (ценные бумаги)
-- ============================================
CREATE TABLE IF NOT EXISTS securities (
    id SERIAL PRIMARY KEY,
    name VARCHAR(200) NOT NULL,
    security_type_id INTEGER REFERENCES security_types(id),
    lot_size INTEGER NOT NULL DEFAULT 1 CHECK (lot_size >= 1)
);
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE securities ADD COLUMN IF NOT EXISTS name VARCHAR(200);
ALTER TABLE securities ADD COLUMN IF NOT EXISTS security_type_id INTEGER REFERENCES security_types(id);
ALTER TABLE securities ADD COLUMN IF NOT EXISTS lot_size INTEGER NOT NULL DEFAULT 1 CHECK (lot_size >= 1);

-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.




ALTER TABLE securities DROP CONSTRAINT IF EXISTS securities_lot_size_check;
ALTER TABLE securities ADD CONSTRAINT securities_lot_size_check CHECK (lot_size >= 1);

COMMENT ON COLUMN securities.lot_size IS 'Лотность: минимальный шаг объёма сделки в штуках (MOEX TQBR)';
CREATE UNIQUE INDEX IF NOT EXISTS idx_securities_name_unique ON securities(name);

COMMENT ON TABLE securities IS 'Таблица ценных бумаг';

-- ============================================
-- Таблица: security_prefixes (тикеры на площадках)
-- ============================================
-- Решение для одинаковых тикеров (VTBR, LKOH у акции и фьючерса):
--   • UNIQUE(security_id, exchange_id) — одна запись на инструмент и биржу
--   • instrument_market — рынок: stock / futures / bonds / index
--   • prefix — тикер MOEX; у акции и фьючерса может совпадать
--   • tbank_figi — FIGI для T-Bank API (для акций заполняется, для фьючерсов — в futures_expirations)
-- ============================================
CREATE TABLE IF NOT EXISTS security_prefixes (
    id SERIAL PRIMARY KEY,
    security_id INTEGER NOT NULL REFERENCES securities(id) ON DELETE CASCADE,
    exchange_id INTEGER NOT NULL REFERENCES exchanges(id) ON DELETE CASCADE,
    prefix VARCHAR(50) NOT NULL,
    instrument_market VARCHAR(20) NOT NULL DEFAULT 'stock'
        CHECK (instrument_market IN ('stock', 'futures', 'bonds', 'index', 'other')),
    tbank_figi VARCHAR(50),
    note VARCHAR(200),
    underlying_security_id INTEGER REFERENCES securities(id) ON DELETE SET NULL
);
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE security_prefixes ADD COLUMN IF NOT EXISTS security_id INTEGER REFERENCES securities(id) ON DELETE CASCADE;
ALTER TABLE security_prefixes ADD COLUMN IF NOT EXISTS exchange_id INTEGER REFERENCES exchanges(id) ON DELETE CASCADE;
ALTER TABLE security_prefixes ADD COLUMN IF NOT EXISTS prefix VARCHAR(50);
ALTER TABLE security_prefixes ADD COLUMN IF NOT EXISTS instrument_market VARCHAR(20) NOT NULL DEFAULT 'stock' CHECK (instrument_market IN ('stock', 'futures', 'bonds', 'index', 'other'));
ALTER TABLE security_prefixes ADD COLUMN IF NOT EXISTS tbank_figi VARCHAR(50);
ALTER TABLE security_prefixes ADD COLUMN IF NOT EXISTS note VARCHAR(200);
ALTER TABLE security_prefixes ADD COLUMN IF NOT EXISTS underlying_security_id INTEGER REFERENCES securities(id) ON DELETE SET NULL;

-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.




UPDATE security_prefixes SET instrument_market = 'stock' WHERE instrument_market IS NULL;

CREATE UNIQUE INDEX IF NOT EXISTS idx_security_prefixes_security_exchange
    ON security_prefixes(security_id, exchange_id);
CREATE INDEX IF NOT EXISTS idx_security_prefixes_prefix
    ON security_prefixes(exchange_id, prefix, instrument_market);

COMMENT ON TABLE security_prefixes IS 'Тикеры на торговых площадках; акция и фьючерс различаются security_id и instrument_market';
COMMENT ON COLUMN security_prefixes.instrument_market IS 'Рынок: stock, futures, bonds, index — различает VTBR-акцию и VTBR-фьючерс';
COMMENT ON COLUMN security_prefixes.tbank_figi IS 'FIGI инструмента в T-Bank Invest API';
COMMENT ON COLUMN security_prefixes.underlying_security_id IS
'Для futures: базовая бумага (акция / вечный фьючерс / иной ряд), на которой считаются сигналы signal_acts_on=base_asset';

-- ============================================
-- Справочник: 34 акции ММВБ
-- ============================================
INSERT INTO securities (name, security_type_id)
SELECT v.name, st.id
FROM (VALUES
    ('Сбербанк (обыкновенные)', 'Stock'),
    ('Сбербанк (привилегированные)', 'PreferredStock'),
    ('Газпром', 'Stock'),
    ('ЛУКОЙЛ', 'Stock'),
    ('Роснефть', 'Stock'),
    ('НОВАТЭК', 'Stock'),
    ('Норникель', 'Stock'),
    ('Татнефть (обыкновенные)', 'Stock'),
    ('Татнефть (привилегированные)', 'PreferredStock'),
    ('Сургутнефтегаз (обыкновенные)', 'Stock'),
    ('Сургутнефтегаз (привилегированные)', 'PreferredStock'),
    ('Полюс', 'Stock'),
    ('Алроса', 'Stock'),
    ('Северсталь', 'Stock'),
    ('НЛМК', 'Stock'),
    ('ММК', 'Stock'),
    ('Мечел (обыкновенные)', 'Stock'),
    ('Мечел (привилегированные)', 'PreferredStock'),
    ('Магнит', 'Stock'),
    ('МТС', 'Stock'),
    ('ВТБ', 'Stock'),
    ('РУСАЛ', 'Stock'),
    ('РусГидро', 'Stock'),
    ('Интер РАО', 'Stock'),
    ('ФСК-Россети', 'Stock'),
    ('Транснефть (привилегированные)', 'PreferredStock'),
    ('Юнипро', 'Stock'),
    ('Московская биржа', 'Stock'),
    ('Ростелеком', 'Stock'),
    ('Яндекс', 'Stock'),
    ('Аэрофлот', 'Stock'),
    ('Совкомфлот', 'Stock'),
    ('ФосАгро', 'Stock'),
    ('АФК Система', 'Stock')
) AS v(name, type_name)
JOIN security_types st ON st.name = v.type_name
ON CONFLICT (name) DO NOTHING;

-- ============================================
-- Справочник: 20 фьючерсов ММВБ
-- ============================================
INSERT INTO securities (name, security_type_id)
SELECT v.name, st.id
FROM (VALUES
    ('USD/RUB (доллар/рубль)', 'Futures'),
    ('EUR/RUB (евро/рубль)', 'Futures'),
    ('CNY/RUB (юань/рубль)', 'Futures'),
    ('CNY/RUB вечный фьючерс', 'Futures'),
    ('USD/RUB вечный фьючерс', 'Futures'),
    ('Природный газ', 'Futures'),
    ('Нефть Brent', 'Futures'),
    ('Золото (USD)', 'Futures'),
    ('Серебро (USD)', 'Futures'),
    ('Золото (рублевый)', 'Futures'),
    ('Золото вечный фьючерс', 'Futures'),
    ('Сбербанк (фьючерс на акции)', 'Futures'),
    ('ВТБ (фьючерс на акции)', 'Futures'),
    ('Газпром (фьючерс на акции)', 'Futures'),
    ('ЛУКОЙЛ (фьючерс на акции)', 'Futures'),
    ('Индекс Мосбиржи (IMOEX)', 'Futures'),
    ('Индекс РТС', 'Futures'),
    ('Индекс Мосбиржи (дневной фьючерс)', 'Futures'),
    ('Серебро (квартальный)', 'Futures'),
    ('Золото (квартальный)', 'Futures')
) AS v(name, type_name)
JOIN security_types st ON st.name = v.type_name
ON CONFLICT (name) DO NOTHING;

-- ============================================
-- Префиксы ММВБ (exchange MOEX = id 1)
-- instrument_market отделяет акцию от фьючерса при одинаковом prefix
-- ============================================
INSERT INTO security_prefixes (security_id, exchange_id, prefix, instrument_market, tbank_figi, note)
SELECT s.id, e.id, v.prefix, v.instrument_market, v.tbank_figi, v.note
FROM exchanges e
CROSS JOIN (VALUES
    ('Сбербанк (обыкновенные)', 'SBER', 'stock', 'BBG004730N88', 'Акция MOEX TQBR'),
    ('Сбербанк (привилегированные)', 'SBERP', 'stock', 'BBG0047315Y7', NULL),
    ('Газпром', 'GAZP', 'stock', 'BBG004730RP0', NULL),
    ('ЛУКОЙЛ', 'LKOH', 'stock', 'BBG004731032', 'Акция; тикер LKOH'),
    ('Роснефть', 'ROSN', 'stock', 'BBG004731354', NULL),
    ('НОВАТЭК', 'NVTK', 'stock', 'BBG00475KKY8', NULL),
    ('Норникель', 'GMKN', 'stock', 'BBG004731489', NULL),
    ('Татнефть (обыкновенные)', 'TATN', 'stock', 'BBG004RVFFC0', NULL),
    ('Татнефть (привилегированные)', 'TATNP', 'stock', 'BBG004S681W1', NULL),
    ('Сургутнефтегаз (обыкновенные)', 'SNGS', 'stock', 'BBG0047315D0', NULL),
    ('Сургутнефтегаз (привилегированные)', 'SNGSP', 'stock', 'BBG004S681M2', NULL),
    ('Полюс', 'PLZL', 'stock', 'BBG000R607Y3', NULL),
    ('Алроса', 'ALRS', 'stock', 'BBG004S68B31', NULL),
    ('Северсталь', 'CHMF', 'stock', 'BBG00475KHX6', NULL),
    ('НЛМК', 'NLMK', 'stock', 'BBG004S681BH', NULL),
    ('ММК', 'MAGN', 'stock', 'BBG004S68507', NULL),
    ('Мечел (обыкновенные)', 'MTLR', 'stock', 'BBG004S68598', NULL),
    ('Мечел (привилегированные)', 'MTLRP', 'stock', 'BBG004S686N0', NULL),
    ('Магнит', 'MGNT', 'stock', 'BBG004RVFCY3', NULL),
    ('МТС', 'MTSS', 'stock', 'BBG004S681W1', NULL),
    ('ВТБ', 'VTBR', 'stock', 'BBG004730ZJ9', 'Акция; тикер VTBR'),
    ('РУСАЛ', 'RUAL', 'stock', 'BBG008F2T3T2', NULL),
    ('РусГидро', 'HYDR', 'stock', 'BBG00475K2X9', NULL),
    ('Интер РАО', 'IRAO', 'stock', 'BBG004S68473', NULL),
    ('ФСК-Россети', 'FEES', 'stock', 'BBG00475JZZ6', NULL),
    ('Транснефть (привилегированные)', 'TRNFP', 'stock', 'BBG00475KHX6', NULL),
    ('Юнипро', 'UPRO', 'stock', 'BBG004S686W0', NULL),
    ('Московская биржа', 'MOEX', 'stock', 'BBG004730JJ5', NULL),
    ('Ростелеком', 'RTKM', 'stock', 'BBG004S682Z6', NULL),
    ('Яндекс', 'YDEX', 'stock', NULL, NULL),
    ('Аэрофлот', 'AFLT', 'stock', 'BBG004S683W7', NULL),
    ('Совкомфлот', 'FLOT', 'stock', NULL, NULL),
    ('ФосАгро', 'PHOR', 'stock', 'BBG004S689R0', NULL),
    ('АФК Система', 'AFKS', 'stock', 'BBG004S68614', NULL),
    ('USD/RUB (доллар/рубль)', 'Si', 'futures', NULL, 'Базовый код MOEX FORTS'),
    ('EUR/RUB (евро/рубль)', 'Eu', 'futures', NULL, NULL),
    ('CNY/RUB (юань/рубль)', 'CR', 'futures', NULL, NULL),
    ('CNY/RUB вечный фьючерс', 'CNYRUBF', 'futures', NULL, 'Вечный фьючерс'),
    ('USD/RUB вечный фьючерс', 'USDRUBF', 'futures', NULL, 'Вечный фьючерс'),
    ('Природный газ', 'NG', 'futures', NULL, NULL),
    ('Нефть Brent', 'Br', 'futures', NULL, NULL),
    ('Золото (USD)', 'GD', 'futures', NULL, NULL),
    ('Серебро (USD)', 'SV', 'futures', NULL, NULL),
    ('Золото (рублевый)', 'GL', 'futures', NULL, NULL),
    ('Золото вечный фьючерс', 'GLDRUBF', 'futures', NULL, NULL),
    ('Сбербанк (фьючерс на акции)', 'SBRF', 'futures', NULL, 'Фьючерс MOEX FORTS'),
    ('ВТБ (фьючерс на акции)', 'VTBR', 'futures', NULL, 'Фьючерс; тот же prefix, другой security_id'),
    ('Газпром (фьючерс на акции)', 'GAZR', 'futures', NULL, NULL),
    ('ЛУКОЙЛ (фьючерс на акции)', 'LKOH', 'futures', NULL, 'Фьючерс; тот же prefix, другой security_id'),
    ('Индекс Мосбиржи (IMOEX)', 'MX', 'futures', NULL, NULL),
    ('Индекс РТС', 'RI', 'futures', NULL, NULL),
    ('Индекс Мосбиржи (дневной фьючерс)', 'IMOEXF', 'futures', NULL, NULL),
    ('Серебро (квартальный)', 'SILV', 'futures', NULL, NULL),
    ('Золото (квартальный)', 'GOLD', 'futures', NULL, NULL)
) AS v(security_name, prefix, instrument_market, tbank_figi, note)
JOIN securities s ON s.name = v.security_name
WHERE e.name = 'MOEX'
ON CONFLICT (security_id, exchange_id) DO UPDATE SET
    prefix = EXCLUDED.prefix,
    instrument_market = EXCLUDED.instrument_market,
    tbank_figi = COALESCE(EXCLUDED.tbank_figi, security_prefixes.tbank_figi),
    note = EXCLUDED.note;

-- v57: futures → underlying (базовый актив для signal_acts_on=base_asset)
UPDATE security_prefixes fut
SET underlying_security_id = und.security_id
FROM (VALUES
    ('SBRF', 'futures', 'SBER', 'stock'),
    ('GAZR', 'futures', 'GAZP', 'stock'),
    ('LKOH', 'futures', 'LKOH', 'stock'),
    ('VTBR', 'futures', 'VTBR', 'stock'),
    ('CR', 'futures', 'CNYRUBF', 'futures'),
    ('Si', 'futures', 'USDRUBF', 'futures'),
    ('GL', 'futures', 'GLDRUBF', 'futures'),
    ('GD', 'futures', 'GOLD', 'futures'),
    ('SV', 'futures', 'SILV', 'futures'),
    ('MX', 'futures', 'IMOEXF', 'futures')
) AS m(fut_prefix, fut_market, und_prefix, und_market)
JOIN security_prefixes und
  ON und.prefix = m.und_prefix
 AND und.instrument_market = m.und_market
WHERE fut.prefix = m.fut_prefix
  AND fut.instrument_market = m.fut_market;

-- ============================================
-- Денежные фонды (парк кэша): TMON / LQDT / SBMM
-- ============================================
INSERT INTO securities (name, security_type_id, lot_size)
SELECT v.name, st.id, 1
FROM (VALUES
    ('Т-Капитал денежный рынок (TMON)', 'ETF'),
    ('ВИМ Ликвидность (LQDT)', 'ETF'),
    ('Сбер Первый / Сберегательный (SBMM)', 'ETF')
) AS v(name, type_name)
JOIN security_types st ON st.name = v.type_name
ON CONFLICT (name) DO NOTHING;

INSERT INTO security_prefixes (security_id, exchange_id, prefix, instrument_market, tbank_figi, note)
SELECT s.id, e.id, v.prefix, 'other', NULL, v.note
FROM exchanges e
CROSS JOIN (VALUES
    ('Т-Капитал денежный рынок (TMON)', 'TMON', 'БПИФ денежного рынка; парковка кэша'),
    ('ВИМ Ликвидность (LQDT)', 'LQDT', 'БПИФ денежного рынка; парковка кэша'),
    ('Сбер Первый / Сберегательный (SBMM)', 'SBMM', 'БПИФ денежного рынка; парковка кэша')
) AS v(security_name, prefix, note)
JOIN securities s ON s.name = v.security_name
WHERE e.name = 'MOEX'
ON CONFLICT (security_id, exchange_id) DO UPDATE SET
    prefix = EXCLUDED.prefix,
    instrument_market = EXCLUDED.instrument_market,
    note = EXCLUDED.note;

-- ============================================
-- Облигационные фонды (БПИФ/ETF): Т-Капитал + другие провайдеры
-- Все активны по умолчанию (is_active TRUE при добавлении в логики).
-- Денежные фонды (TMON/LQDT/SBMM) НЕ включаем — это парковка кэша, не портфельные бумаги.
-- ============================================
INSERT INTO securities (name, security_type_id, lot_size)
SELECT v.name, st.id, 1
FROM (VALUES
    ('Т-Капитал Валютные облигации (TLCB)', 'ETF'),
    ('Т-Капитал ОФЗ (TOFZ)', 'ETF'),
    ('Т-Капитал Облигации (TBRU)', 'ETF'),
    ('Первая Корпоративные облигации (SBRB)', 'ETF'),
    ('Первая Государственные облигации (SBGB)', 'ETF')
) AS v(name, type_name)
JOIN security_types st ON st.name = v.type_name
ON CONFLICT (name) DO NOTHING;

INSERT INTO security_prefixes (security_id, exchange_id, prefix, instrument_market, tbank_figi, note)
SELECT s.id, e.id, v.prefix, 'other', NULL, v.note
FROM exchanges e
CROSS JOIN (VALUES
    ('Т-Капитал Валютные облигации (TLCB)', 'TLCB', 'БПИФ облигаций; валютные (локальные валютные) облигации'),
    ('Т-Капитал ОФЗ (TOFZ)', 'TOFZ', 'БПИФ облигаций; государственные облигации (ОФЗ)'),
    ('Т-Капитал Облигации (TBRU)', 'TBRU', 'БПИФ облигаций; рублёвые корпоративные облигации'),
    ('Первая Корпоративные облигации (SBRB)', 'SBRB', 'БПИФ облигаций; корпоративные облигации'),
    ('Первая Государственные облигации (SBGB)', 'SBGB', 'БПИФ облигаций; государственные облигации')
) AS v(security_name, prefix, note)
JOIN securities s ON s.name = v.security_name
WHERE e.name = 'MOEX'
ON CONFLICT (security_id, exchange_id) DO UPDATE SET
    prefix = EXCLUDED.prefix,
    instrument_market = EXCLUDED.instrument_market,
    note = EXCLUDED.note;

-- Лотность акций MOEX TQBR (штук в лоте; актуальные LOTSIZE на 2026-07-28; фьючерсы — 1 контракт)
UPDATE securities s
SET lot_size = v.lot
FROM security_prefixes sp
JOIN exchanges e ON e.id = sp.exchange_id
JOIN (VALUES
    ('SBER', 1), ('SBERP', 1), ('GAZP', 10), ('LKOH', 1),
    ('ROSN', 1), ('NVTK', 1), ('GMKN', 10), ('TATN', 1), ('TATNP', 1),
    ('PLZL', 1), ('ALRS', 10), ('CHMF', 1), ('NLMK', 10), ('MAGN', 10),
    ('MTLR', 1), ('MTLRP', 10), ('MGNT', 1), ('MTSS', 10), ('RUAL', 10),
    ('HYDR', 1000), ('PHOR', 1), ('MOEX', 10), ('TRNFP', 1), ('UPRO', 1000),
    ('SNGS', 100), ('SNGSP', 10), ('VTBR', 1), ('IRAO', 100), ('FEES', 10000),
    ('RTKM', 10), ('YDEX', 1), ('AFLT', 10), ('FLOT', 10), ('AFKS', 100),
    ('TMON', 1), ('LQDT', 1), ('SBMM', 1),
    ('TLCB', 1), ('TOFZ', 1), ('TBRU', 1), ('SBRB', 1), ('SBGB', 1)
) AS v(prefix, lot) ON sp.prefix = v.prefix
WHERE s.id = sp.security_id
  AND e.name = 'MOEX'
  AND sp.instrument_market IN ('stock', 'other');

-- ============================================
-- Таблица: timeframes (таймфреймы)
-- ============================================
CREATE TABLE IF NOT EXISTS timeframes (
    id SERIAL PRIMARY KEY,
    tf VARCHAR(20) NOT NULL UNIQUE,
    full_name VARCHAR(50) NOT NULL,
    sec INTEGER NOT NULL CHECK (sec > 0),
    is_active BOOLEAN NOT NULL DEFAULT TRUE
);
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE timeframes ADD COLUMN IF NOT EXISTS tf VARCHAR(20);
ALTER TABLE timeframes ADD COLUMN IF NOT EXISTS full_name VARCHAR(50);
ALTER TABLE timeframes ADD COLUMN IF NOT EXISTS sec INTEGER CHECK (sec > 0);
ALTER TABLE timeframes ADD COLUMN IF NOT EXISTS is_active BOOLEAN NOT NULL DEFAULT TRUE;
-- v65: для ON CONFLICT (tf) при автосоздании производных ТФ (tf=M1*7 → M7) на старых БД
CREATE UNIQUE INDEX IF NOT EXISTS uq_timeframes_tf ON timeframes(tf);

-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.




INSERT INTO timeframes (tf, full_name, sec, is_active) VALUES
    ('M1', '1 минута', 60, TRUE), ('M2', '2 минуты', 120, TRUE), ('M3', '3 минуты', 180, TRUE),
    ('M5', '5 минут', 300, TRUE), ('M10', '10 минут', 600, TRUE), ('M15', '15 минут', 900, TRUE),
    ('M20', '20 минут', 1200, TRUE), ('M30', '30 минут', 1800, TRUE),
    ('H1', '1 час', 3600, TRUE), ('H2', '2 часа', 7200, TRUE), ('H4', '4 часа', 14400, TRUE),
    ('H6', '6 часов', 21600, TRUE), ('H8', '8 часов', 28800, TRUE), ('H12', '12 часов', 43200, TRUE),
    ('D1', '1 день', 86400, TRUE), ('D2', '2 дня', 172800, TRUE), ('D3', '3 дня', 259200, TRUE),
    ('W1', '1 неделя', 604800, TRUE), ('W2', '2 недели', 1209600, TRUE), ('W3', '3 недели', 1814400, TRUE),
    ('MN1', '1 месяц', 2592000, TRUE), ('MN2', '2 месяца', 5184000, TRUE), ('MN3', '3 месяца', 7776000, TRUE),
    ('MN6', '6 месяцев', 15552000, TRUE), ('Y1', '1 год', 31536000, TRUE)
ON CONFLICT (tf) DO UPDATE SET
    full_name = EXCLUDED.full_name,
    sec = EXCLUDED.sec,
    is_active = EXCLUDED.is_active;

COMMENT ON TABLE timeframes IS 'Таблица таймфреймов';
COMMENT ON COLUMN timeframes.is_active IS 'Использовать при массовой загрузке load_all_timeframes*';

-- ============================================
-- Таблица: brokers (брокеры)
-- ============================================
CREATE TABLE IF NOT EXISTS brokers (
    id SERIAL PRIMARY KEY,
    code VARCHAR(50) NOT NULL UNIQUE,
    name VARCHAR(100) NOT NULL,
    api_url VARCHAR(255),
    is_active BOOLEAN NOT NULL DEFAULT TRUE
);
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE brokers ADD COLUMN IF NOT EXISTS code VARCHAR(50);
ALTER TABLE brokers ADD COLUMN IF NOT EXISTS name VARCHAR(100);
ALTER TABLE brokers ADD COLUMN IF NOT EXISTS api_url VARCHAR(255);
ALTER TABLE brokers ADD COLUMN IF NOT EXISTS is_active BOOLEAN NOT NULL DEFAULT TRUE;

-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.




ALTER TABLE brokers DROP COLUMN IF EXISTS created_at;

INSERT INTO brokers (code, name, api_url) VALUES
    ('T-BANK', 'T-Bank (Т-Банк)', 'https://invest-public-api.tbank.ru/rest')
ON CONFLICT (code) DO NOTHING;

-- v64 / T-Bank support: prod = invest-public-api.tbank.ru:443 (REST → https://…/rest)
UPDATE brokers
SET api_url = 'https://invest-public-api.tbank.ru/rest'
WHERE code = 'T-BANK'
  AND (
      api_url IS NULL
      OR btrim(api_url) = ''
      OR api_url ILIKE '%invest-public-api.tinkoff.ru%'
  );

-- ============================================
-- Таблица: accounts (счета)
-- ============================================
CREATE TABLE IF NOT EXISTS accounts (
    id SERIAL PRIMARY KEY,
    broker_id INTEGER NOT NULL REFERENCES brokers(id) ON DELETE CASCADE,
    account_code VARCHAR(100) NOT NULL,
    name VARCHAR(100) NOT NULL,
    account_type VARCHAR(20) NOT NULL CHECK (account_type IN ('real', 'fake')),
    is_efficient BOOLEAN NOT NULL DEFAULT FALSE,
    token_encrypted TEXT,
    token_hash VARCHAR(64),
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    terminal_cash NUMERIC(20,6) NOT NULL DEFAULT 0,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE accounts ADD COLUMN IF NOT EXISTS broker_id INTEGER REFERENCES brokers(id) ON DELETE CASCADE;
ALTER TABLE accounts ADD COLUMN IF NOT EXISTS account_code VARCHAR(100);
ALTER TABLE accounts ADD COLUMN IF NOT EXISTS name VARCHAR(100);
ALTER TABLE accounts ADD COLUMN IF NOT EXISTS account_type VARCHAR(20) CHECK (account_type IN ('real', 'fake'));
ALTER TABLE accounts ADD COLUMN IF NOT EXISTS is_efficient BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE accounts ADD COLUMN IF NOT EXISTS token_encrypted TEXT;
ALTER TABLE accounts ADD COLUMN IF NOT EXISTS token_hash VARCHAR(64);
ALTER TABLE accounts ADD COLUMN IF NOT EXISTS is_active BOOLEAN NOT NULL DEFAULT TRUE;
ALTER TABLE accounts ADD COLUMN IF NOT EXISTS updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP;

-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.




ALTER TABLE accounts DROP COLUMN IF EXISTS created_at;

CREATE UNIQUE INDEX IF NOT EXISTS idx_accounts_broker_account_code ON accounts(broker_id, account_code);

INSERT INTO accounts (broker_id, account_code, name, account_type, is_efficient, token_encrypted, token_hash)
SELECT b.id, 'FAKE-EFF-001', 'Демо-счет T-Bank (эффективный)', 'fake', TRUE, NULL, NULL
FROM brokers b WHERE b.code = 'T-BANK'
ON CONFLICT (broker_id, account_code) DO NOTHING;

-- ============================================
-- Таблица: prices (цены OHLCV)
-- ============================================
CREATE TABLE IF NOT EXISTS prices (
    id BIGSERIAL PRIMARY KEY,
    security_id INTEGER NOT NULL REFERENCES securities(id) ON DELETE CASCADE,
    timeframe_id INTEGER NOT NULL REFERENCES timeframes(id) ON DELETE CASCADE,
    dt TIMESTAMP NOT NULL,
    open_price NUMERIC(18, 6) NOT NULL,
    high_price NUMERIC(18, 6) NOT NULL,
    low_price NUMERIC(18, 6) NOT NULL,
    close_price NUMERIC(18, 6) NOT NULL,
    volume NUMERIC(20, 2),
    value NUMERIC(20, 2),
    contract_prefix VARCHAR(50)
);
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE prices ADD COLUMN IF NOT EXISTS security_id INTEGER REFERENCES securities(id) ON DELETE CASCADE;
ALTER TABLE prices ADD COLUMN IF NOT EXISTS timeframe_id INTEGER REFERENCES timeframes(id) ON DELETE CASCADE;
ALTER TABLE prices ADD COLUMN IF NOT EXISTS dt TIMESTAMP;
ALTER TABLE prices ADD COLUMN IF NOT EXISTS open_price NUMERIC(18, 6);
ALTER TABLE prices ADD COLUMN IF NOT EXISTS high_price NUMERIC(18, 6);
ALTER TABLE prices ADD COLUMN IF NOT EXISTS low_price NUMERIC(18, 6);
ALTER TABLE prices ADD COLUMN IF NOT EXISTS close_price NUMERIC(18, 6);
ALTER TABLE prices ADD COLUMN IF NOT EXISTS volume NUMERIC(20, 2);
ALTER TABLE prices ADD COLUMN IF NOT EXISTS value NUMERIC(20, 2);
ALTER TABLE prices ADD COLUMN IF NOT EXISTS contract_prefix VARCHAR(50);

-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.




-- Существующие БД: CREATE TABLE IF NOT EXISTS не добавляет новые колонки
ALTER TABLE prices DROP COLUMN IF EXISTS trades;
ALTER TABLE prices DROP COLUMN IF EXISTS created_at;

CREATE INDEX IF NOT EXISTS idx_prices_security_id ON prices(security_id);
CREATE INDEX IF NOT EXISTS idx_prices_timeframe_id ON prices(timeframe_id);
CREATE INDEX IF NOT EXISTS idx_prices_dt ON prices(dt);
CREATE INDEX IF NOT EXISTS idx_prices_security_timeframe ON prices(security_id, timeframe_id);
CREATE INDEX IF NOT EXISTS idx_prices_security_timeframe_dt ON prices(security_id, timeframe_id, dt);
CREATE UNIQUE INDEX IF NOT EXISTS idx_prices_unique_candle ON prices(security_id, timeframe_id, dt);
CREATE INDEX IF NOT EXISTS idx_prices_contract_prefix ON prices(contract_prefix)
    WHERE contract_prefix IS NOT NULL;

COMMENT ON TABLE prices IS 'Таблица цен (OHLCV)';
COMMENT ON COLUMN prices.contract_prefix IS 'Тикер конкретного контракта (Si-6.26); NULL для акций. Групповой префикс — в security_prefixes.prefix';

-- ============================================
-- Таблица: parameter_types (типы параметров)
-- ============================================
CREATE TABLE IF NOT EXISTS parameter_types (
    id SERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL UNIQUE,
    short_name VARCHAR(40) NOT NULL UNIQUE,
    value_type VARCHAR(20) NOT NULL,
    default_value TEXT
);
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE parameter_types ADD COLUMN IF NOT EXISTS name VARCHAR(100);
ALTER TABLE parameter_types ADD COLUMN IF NOT EXISTS short_name VARCHAR(40);
ALTER TABLE parameter_types ADD COLUMN IF NOT EXISTS value_type VARCHAR(20);
ALTER TABLE parameter_types ADD COLUMN IF NOT EXISTS default_value TEXT;
-- Widen short_name for keys like APP_TRADE_RUNNER_REQUIRE_UI (was VARCHAR(20)).
ALTER TABLE parameter_types ALTER COLUMN short_name TYPE VARCHAR(40);

-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.




ALTER TABLE parameter_types DROP COLUMN IF EXISTS is_control;
ALTER TABLE parameter_types DROP COLUMN IF EXISTS is_fake_only;
ALTER TABLE parameter_types DROP COLUMN IF EXISTS description;
ALTER TABLE parameter_types DROP COLUMN IF EXISTS min_value;
ALTER TABLE parameter_types DROP COLUMN IF EXISTS max_value;
ALTER TABLE parameter_types DROP COLUMN IF EXISTS created_at;

CREATE UNIQUE INDEX IF NOT EXISTS idx_parameter_types_short_name ON parameter_types(short_name);

INSERT INTO parameter_types (name, short_name, value_type, default_value) VALUES
    ('RSI период', 'RSI_PERIOD', 'integer', '14'),
    ('SMA период', 'SMA_PERIOD', 'integer', '20'),
    ('EMA период', 'EMA_PERIOD', 'integer', '20'),
    ('BB период', 'BB_PERIOD', 'integer', '20'),
    ('ATR период', 'ATR_PERIOD', 'integer', '14'),
    ('STOCH период K', 'STOCH_PERIOD', 'integer', '14'),
    ('T-Bank API токен', 'TBANK_API_TOKEN', 'secret', ''),
    ('Техническое логирование', 'APP_TECH_LOGGING', 'boolean', '0'),
    ('Очистка лишних данных (диск)', 'APP_CLEANUP_DISK', 'boolean', '1'),
    ('Последняя автоочистка диска', 'APP_CLEANUP_LAST_AT', 'text', ''),
    ('Фоновые расчеты индикаторов (по рейтингу)', 'APP_INDICATOR_PRECALC_BG', 'boolean', '1'),
    ('Последний фоновый предрасчёт индикаторов', 'APP_INDICATOR_PRECALC_LAST_AT', 'text', ''),
    ('Heartbeat UI trade runner', 'APP_TRADE_RUNNER_HB', 'text', ''),
    ('Trade runner требует открытый UI', 'APP_TRADE_RUNNER_REQUIRE_UI', 'boolean', '0'),
    ('Trade runner last OK', 'APP_TRADE_RUNNER_LAST_OK', 'text', ''),
    ('Канал боевых заявок T-Bank', 'APP_TBANK_ORDER_CHANNEL', 'text', 'node'),
    ('URL Node API для заявок T-Bank', 'APP_TBANK_ORDER_NODE_URL', 'text', 'http://127.0.0.1:3000')
ON CONFLICT (short_name) DO NOTHING;



-- ============================================
-- Таблица: parameter_sets (наборы параметров)
-- ============================================
CREATE TABLE IF NOT EXISTS parameter_sets (
    id SERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL
);
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE parameter_sets ADD COLUMN IF NOT EXISTS name VARCHAR(100);

-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.




ALTER TABLE parameter_sets DROP COLUMN IF EXISTS description;
ALTER TABLE parameter_sets DROP COLUMN IF EXISTS is_active;
ALTER TABLE parameter_sets DROP COLUMN IF EXISTS created_at;

CREATE UNIQUE INDEX IF NOT EXISTS idx_parameter_sets_name ON parameter_sets(name);

INSERT INTO parameter_sets (name) VALUES
    ('Default')
ON CONFLICT (name) DO NOTHING;

-- ============================================
-- Таблица: parameter_values (значения параметров)
-- ============================================
CREATE TABLE IF NOT EXISTS parameter_values (
    id SERIAL PRIMARY KEY,
    parameter_set_id INTEGER NOT NULL REFERENCES parameter_sets(id) ON DELETE CASCADE,
    parameter_type_id INTEGER NOT NULL REFERENCES parameter_types(id) ON DELETE CASCADE,
    value TEXT NOT NULL
);
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE parameter_values ADD COLUMN IF NOT EXISTS parameter_set_id INTEGER REFERENCES parameter_sets(id) ON DELETE CASCADE;
ALTER TABLE parameter_values ADD COLUMN IF NOT EXISTS parameter_type_id INTEGER REFERENCES parameter_types(id) ON DELETE CASCADE;
ALTER TABLE parameter_values ADD COLUMN IF NOT EXISTS value TEXT;

-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.




ALTER TABLE parameter_values DROP COLUMN IF EXISTS record_date;
ALTER TABLE parameter_values DROP COLUMN IF EXISTS created_at;

CREATE UNIQUE INDEX IF NOT EXISTS idx_parameter_values_unique ON parameter_values(parameter_set_id, parameter_type_id);

INSERT INTO parameter_values (parameter_set_id, parameter_type_id, value)
SELECT ps.id, pt.id, pt.default_value
FROM parameter_sets ps
CROSS JOIN parameter_types pt
WHERE ps.name = 'Default'
ON CONFLICT (parameter_set_id, parameter_type_id) DO NOTHING;

INSERT INTO parameter_values (parameter_set_id, parameter_type_id, value)
SELECT ps.id, pt.id, ''
FROM parameter_sets ps
JOIN parameter_types pt ON pt.short_name = 'TBANK_API_TOKEN'
WHERE ps.name = 'Default'
ON CONFLICT (parameter_set_id, parameter_type_id) DO NOTHING;

-- v57: автоочистка диска по умолчанию ON (обрезка indicator_values в cleanup).
-- После CREATE/seed parameter_values — иначе fresh DB в CI падает (relation does not exist).
UPDATE parameter_values pv
SET value = '1'
FROM parameter_types pt, parameter_sets ps
WHERE pv.parameter_type_id = pt.id
  AND pv.parameter_set_id = ps.id
  AND ps.name = 'Default'
  AND pt.short_name = 'APP_CLEANUP_DISK'
  AND COALESCE(pv.value, '0') IS DISTINCT FROM '1';

-- ============================================
-- Таблица: indicators (справочник индикаторов)
-- ============================================
CREATE TABLE IF NOT EXISTS indicators (
    id SERIAL PRIMARY KEY,
    code VARCHAR(20) NOT NULL UNIQUE,
    name VARCHAR(100) NOT NULL,
    -- Шаблон/тело вычисления (legacy per-bar SQL, EXECUTE в PostgreSQL / EXECUTE IMMEDIATE в Oracle).
    -- Плейсхолдеры :period, :fast_period, :series, :security_id, :timeframe_id, :dt, :indicator_id и т.п.
    -- :series — тип ряда из indicator_value_types (RSI, MACD, UPPER, ...).
    script TEXT,
    -- Многочленная формула для синхронного вычисления (sync / calc_poly_formula_array):
    -- pp, sma(pp), pp * (1;-2;1), @RSI, sma() * sma() * sma() и т.д.
    formula TEXT,
    is_custom BOOLEAN NOT NULL DEFAULT FALSE,
    -- Пользовательский JS-код индикатора (calc_kind='js'): function calc(ctx, params) { ... return number|null; }
    js_code TEXT,
    -- Способ вычисления: poly_formula | sql_script | js
    calc_kind VARCHAR(20) NOT NULL DEFAULT 'poly_formula',
    -- Подробное описание: алгоритм вычисления, интерпретация, сигналы, параметры (многострочный TEXT).
    description TEXT,
    category VARCHAR(50),
    -- Шаблоны follow/fade по профилю точности сигнала (logic_indicator_signals).
    sig_trend_def TEXT,
    sig_ct_def TEXT,
    sig_profile VARCHAR(20),
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE indicators ADD COLUMN IF NOT EXISTS code VARCHAR(20);
ALTER TABLE indicators ADD COLUMN IF NOT EXISTS name VARCHAR(100);
ALTER TABLE indicators ADD COLUMN IF NOT EXISTS script TEXT;
ALTER TABLE indicators ADD COLUMN IF NOT EXISTS formula TEXT;
ALTER TABLE indicators ADD COLUMN IF NOT EXISTS is_custom BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE indicators ADD COLUMN IF NOT EXISTS js_code TEXT;
ALTER TABLE indicators ADD COLUMN IF NOT EXISTS calc_kind VARCHAR(20);
ALTER TABLE indicators ADD COLUMN IF NOT EXISTS description TEXT;
ALTER TABLE indicators ADD COLUMN IF NOT EXISTS category VARCHAR(50);
ALTER TABLE indicators ADD COLUMN IF NOT EXISTS sig_trend_def TEXT;
ALTER TABLE indicators ADD COLUMN IF NOT EXISTS sig_ct_def TEXT;
ALTER TABLE indicators ADD COLUMN IF NOT EXISTS sig_profile VARCHAR(20);
ALTER TABLE indicators ADD COLUMN IF NOT EXISTS is_active BOOLEAN NOT NULL DEFAULT TRUE;
ALTER TABLE indicators ADD COLUMN IF NOT EXISTS created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP;

-- Нормализация calc_kind для существующих записей (идемпотентно).
UPDATE indicators
SET calc_kind = CASE
    WHEN COALESCE(NULLIF(btrim(js_code), ''), NULL) IS NOT NULL THEN 'js'
    WHEN COALESCE(is_custom, FALSE) = TRUE AND COALESCE(NULLIF(btrim(formula), ''), NULL) IS NOT NULL THEN 'poly_formula'
    WHEN COALESCE(NULLIF(btrim(script), ''), NULL) IS NOT NULL AND COALESCE(NULLIF(btrim(formula), ''), NULL) IS NULL THEN 'sql_script'
    ELSE 'poly_formula'
END
WHERE calc_kind IS NULL OR btrim(calc_kind) = '';

ALTER TABLE indicators ALTER COLUMN calc_kind SET DEFAULT 'poly_formula';

-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.




COMMENT ON COLUMN indicators.script IS
'Устаревший per-bar шаблон SELECT calc_ind_*(…). Для новых индикаторов — поле formula.';

COMMENT ON COLUMN indicators.formula IS
'Многочленная формула массивного расчёта: pp, sma, @SMA, pp * (1;-2;1). Код индикатора (SMA, RSI) = ссылка @CODE в других формулах.';

COMMENT ON COLUMN indicators.is_custom IS
'TRUE — пользовательская/составная формула (подсветка в списке индикаторов).';

COMMENT ON COLUMN indicators.js_code IS
'Пользовательский JS-код (calc_kind=js): function calc(ctx, params) { ... } -> number|null (серия VALUE).';

COMMENT ON COLUMN indicators.calc_kind IS
'Способ вычисления: poly_formula | sql_script | js.';

COMMENT ON COLUMN indicators.description IS
'Справочное описание: полное наименование, расчёт, типичные сигналы и область применения.';

INSERT INTO indicators (code, name, description, category) VALUES
    ('SMA', 'Simple Moving Average', 'Простое скользящее среднее', 'trend'),
    ('EMA', 'Exponential Moving Average', 'Экспоненциальное скользящее среднее', 'trend'),
    ('WMA', 'Weighted Moving Average', 'Взвешенное скользящее среднее', 'trend'),
    ('RSI', 'Relative Strength Index', 'Индекс относительной силы (0-100)', 'momentum'),
    ('MACD', 'Moving Average Convergence Divergence', 'Схождение/расхождение скользящих средних', 'momentum'),
    ('STOCH', 'Stochastic Oscillator', 'Стохастический осциллятор (%K, %D)', 'momentum'),
    ('BB', 'Bollinger Bands', 'Полосы Боллинджера', 'volatility'),
    ('ATR', 'Average True Range', 'Средний истинный диапазон', 'volatility'),
    ('PACC', 'Price Acceleration', 'Ускорение цены', 'momentum'),
    ('ADX', 'Average Directional Index', 'Индекс среднего направления', 'trend'),
    ('OBV', 'On-Balance Volume', 'Накопленный объем', 'volume'),
    ('VWAP', 'Volume Weighted Average Price', 'Объемно-взвешенная средняя цена', 'volume'),
    ('MFI', 'Money Flow Index', 'Индекс денежного потока', 'momentum'),
    ('CCI', 'Commodity Channel Index', 'Индекс товарного канала', 'momentum'),
    ('WILLR', 'Williams %R', 'Процентный диапазон Вильямса', 'momentum'),
    ('PSAR', 'Parabolic SAR', 'Параболическая система SAR', 'trend'),
    ('ICHIMOKU', 'Ichimoku Cloud', 'Облако Ишимоку', 'trend'),
    ('KDJ', 'KDJ Indicator', 'Индикатор KDJ', 'momentum'),
    ('DMI', 'Directional Movement Index', 'Индекс направленного движения', 'trend'),
    ('KELTNER', 'Keltner Channels', 'Каналы Кельтнера', 'volatility'),
    ('DONCHIAN', 'Price Channel (Donchian)', 'Канал цен / Дончиан (max high / min low)', 'volatility'),
    ('ROC', 'Rate of Change', 'Темп изменения', 'momentum'),
    ('TRIX', 'Triple Exponential Average', 'Тройное экспоненциальное среднее', 'momentum'),
    ('CMO', 'Chande Momentum Oscillator', 'Осциллятор моментума Чанде', 'momentum'),
    ('RVI', 'Relative Vigor Index', 'Индекс относительной бодрости', 'momentum'),
    ('TSI', 'True Strength Index', 'Индекс истинной силы', 'momentum'),
    ('UO', 'Ultimate Oscillator', 'Ультимативный осциллятор', 'momentum'),
    ('AROON', 'Aroon Indicator', 'Индикатор Арун', 'trend'),
    ('SAR', 'Stop And Reverse', 'Стоп и реверс', 'trend'),
    ('HMA', 'Hull Moving Average', 'Скользящее среднее Халла', 'trend'),
    ('ZLEMA', 'Zero Lag EMA', 'EMA с нулевым запаздыванием', 'trend'),
    ('SMAT3', 'SMA Triple', 'Тройное SMA (тройная свёртка)', 'trend'),
    ('LINREG', 'Linear Regression Channel', 'Канал линейной регрессии (mid ± Dev·σ остатков)', 'trend'),
    ('SQUARE', 'Quadratic Regression Channel', 'Квадратичный канал (b+a·x+c·x²; mid ± Dev·σ остатков)', 'trend'),
    ('POLY', 'Polynomial Regression Channel', 'Полиномиальный МНК-канал (степень 1/2/3; mid ± width_k·ATR)', 'trend'),
    ('TRIG', 'Trigonometric (Fourier) Regression Channel', 'Trigonometric (truncated Fourier series) price approximation; degree=1..5 harmonics; mid +/- width_k*ATR; SLOPE degrees like KELTNER/POLY', 'trend'),
    ('SOLDIERS', 'N Soldiers', 'Солдаты: N последовательных бычьих/медвежьих свечей; +1/−1/0', 'trend')
ON CONFLICT (code) DO NOTHING;

-- #1030: границы параметров индикаторов для ползунка «строже / мягче»
-- в списке сигналов логики. strict_value — «строже» (меньше сделок),
-- loose_value — «мягче»; ползунок в середине не меняет текущие значения.
CREATE TABLE IF NOT EXISTS indicator_param_bounds (
    indicator_code VARCHAR(32) NOT NULL,
    param_key VARCHAR(64) NOT NULL,
    strict_value NUMERIC NOT NULL,
    loose_value NUMERIC NOT NULL,
    is_integer BOOLEAN NOT NULL DEFAULT TRUE,
    PRIMARY KEY (indicator_code, param_key)
);

ALTER TABLE indicator_param_bounds ADD COLUMN IF NOT EXISTS indicator_code VARCHAR(32);
ALTER TABLE indicator_param_bounds ADD COLUMN IF NOT EXISTS param_key VARCHAR(64);
ALTER TABLE indicator_param_bounds ADD COLUMN IF NOT EXISTS strict_value NUMERIC;
ALTER TABLE indicator_param_bounds ADD COLUMN IF NOT EXISTS loose_value NUMERIC;
ALTER TABLE indicator_param_bounds ADD COLUMN IF NOT EXISTS is_integer BOOLEAN NOT NULL DEFAULT TRUE;
ALTER TABLE indicator_param_bounds ADD COLUMN IF NOT EXISTS default_value NUMERIC;

INSERT INTO indicator_param_bounds (indicator_code, param_key, strict_value, loose_value, is_integer) VALUES
    ('SMA', 'period', 100, 5, TRUE),
    ('EMA', 'period', 100, 5, TRUE),
    ('WMA', 'period', 100, 5, TRUE),
    ('HMA', 'period', 100, 5, TRUE),
    ('ZLEMA', 'period', 100, 5, TRUE),
    ('SMAT3', 'period', 100, 5, TRUE),
    ('RSI', 'period', 30, 5, TRUE),
    ('CMO', 'period', 30, 5, TRUE),
    ('CCI', 'period', 40, 10, TRUE),
    ('ROC', 'period', 30, 5, TRUE),
    ('ADX', 'period', 30, 7, TRUE),
    ('ATR', 'period', 40, 7, TRUE),
    ('MFI', 'period', 40, 7, TRUE),
    ('WILLR', 'period', 40, 7, TRUE),
    ('STOCH', 'k_period', 40, 5, TRUE),
    ('STOCH', 'd_period', 10, 2, TRUE),
    ('STOCH', 'smooth', 10, 1, TRUE),
    ('MACD', 'fast_period', 30, 5, TRUE),
    ('MACD', 'slow_period', 60, 10, TRUE),
    ('MACD', 'signal_period', 20, 5, TRUE),
    ('BB', 'period', 50, 10, TRUE),
    ('BB', 'std_dev', 3, 1, FALSE),
    ('LINREG', 'period', 100, 10, TRUE),
    ('LINREG', 'std_dev', 3, 1, FALSE),
    ('SQUARE', 'period', 100, 10, TRUE),
    ('SQUARE', 'std_dev', 3, 1, FALSE),
    ('POLY', 'degree', 3, 1, TRUE),
    ('POLY', 'lookback', 100, 10, TRUE),
    ('POLY', 'atr_period', 50, 5, TRUE),
    ('POLY', 'width_k', 4, 1, FALSE),
    ('TRIG', 'degree', 3, 1, TRUE),
    ('TRIG', 'lookback', 100, 10, TRUE),
    ('TRIG', 'atr_period', 50, 5, TRUE),
    ('TRIG', 'width_k', 4, 1, FALSE),
    ('DONCHIAN', 'period', 100, 10, TRUE),
    ('KELTNER', 'period', 100, 10, TRUE),
    ('KELTNER', 'multiplier', 4, 1, FALSE),
    ('KELTNER', 'atr_period', 50, 5, TRUE),
    ('SOLDIERS', 'period', 10, 2, TRUE),
    ('PSAR', 'step', 0.05, 0.01, FALSE),
    ('PSAR', 'max', 0.5, 0.1, FALSE)
ON CONFLICT (indicator_code, param_key) DO NOTHING;

-- #1033: дефолт параметра — «середина» ползунка (период 20 и т.п.).
UPDATE indicator_param_bounds b
SET default_value = v.def
FROM (VALUES
    ('SMA','period',20), ('EMA','period',20), ('WMA','period',20),
    ('HMA','period',20), ('ZLEMA','period',20), ('SMAT3','period',20),
    ('RSI','period',14), ('CMO','period',14), ('CCI','period',20),
    ('ROC','period',10), ('ADX','period',14), ('ATR','period',14),
    ('MFI','period',14), ('WILLR','period',14),
    ('STOCH','k_period',14), ('STOCH','d_period',3), ('STOCH','smooth',3),
    ('MACD','fast_period',12), ('MACD','slow_period',26), ('MACD','signal_period',9),
    ('BB','period',20), ('BB','std_dev',2),
    ('LINREG','period',20), ('LINREG','std_dev',2),
    ('SQUARE','period',20), ('SQUARE','std_dev',2),
    ('POLY','degree',2), ('POLY','lookback',20), ('POLY','atr_period',20), ('POLY','width_k',2.75),
    ('TRIG','degree',2), ('TRIG','lookback',20), ('TRIG','atr_period',20), ('TRIG','width_k',2.0),
    ('DONCHIAN','period',20), ('SOLDIERS','period',3), ('KELTNER','period',20),
    ('PSAR','step',0.02), ('PSAR','max',0.2)
) AS v(code, key, def)
WHERE b.indicator_code = v.code AND b.param_key = v.key
  AND b.default_value IS DISTINCT FROM v.def;

-- #216: канонические границы KELTNER — на уже существующих БД старый
-- ('KELTNER','period',50,10) и отсутствующие default_value для multiplier/atr_period
-- заставляли ползунок «строже/мягче» ставить неверные значения (atr_period → 0).
INSERT INTO indicator_param_bounds (indicator_code, param_key, strict_value, loose_value, is_integer, default_value)
VALUES
    ('KELTNER', 'period', 100, 10, TRUE, 20),
    ('KELTNER', 'multiplier', 4, 1, FALSE, 2),
    ('KELTNER', 'atr_period', 50, 5, TRUE, 20)
ON CONFLICT (indicator_code, param_key) DO UPDATE SET
    strict_value = EXCLUDED.strict_value,
    loose_value = EXCLUDED.loose_value,
    is_integer = EXCLUDED.is_integer,
    default_value = EXCLUDED.default_value;

-- Шаблоны расчёта (функция + параметры; :series подставляется для каждой линии индикатора)
UPDATE indicators SET script = 'SELECT calc_ind_rsi(:period, :series, :security_id, :timeframe_id, :dt, :indicator_id)' WHERE code = 'RSI';
UPDATE indicators SET script = 'SELECT calc_ind_sma(:period, :series, :security_id, :timeframe_id, :dt, :indicator_id)' WHERE code = 'SMA';
UPDATE indicators SET script = 'SELECT calc_ind_ema(:period, :series, :security_id, :timeframe_id, :dt, :indicator_id)' WHERE code = 'EMA';
UPDATE indicators SET script = 'SELECT calc_ind_macd(:fast_period, :slow_period, :signal_period, :series, :security_id, :timeframe_id, :dt, :indicator_id)' WHERE code = 'MACD';
UPDATE indicators SET script = 'SELECT calc_ind_bb(:period, :std_dev, :series, :security_id, :timeframe_id, :dt, :indicator_id)' WHERE code = 'BB';
UPDATE indicators SET script = 'SELECT calc_ind_donchian(:period, :series, :security_id, :timeframe_id, :dt, :indicator_id)' WHERE code = 'DONCHIAN';
UPDATE indicators SET script = 'SELECT calc_ind_keltner(:period, :std_dev, :k_period, :series, :security_id, :timeframe_id, :dt, :indicator_id)', calc_kind = 'sql_script', sig_trend_def = 'pp > UPPER', sig_ct_def = 'pp < LOWER', sig_profile = 'channel' WHERE code = 'KELTNER';
UPDATE indicators SET script = 'SELECT calc_ind_atr(:period, :series, :security_id, :timeframe_id, :dt, :indicator_id)' WHERE code = 'ATR';
UPDATE indicators SET name = 'Price Channel (Donchian)', description = 'Канал цен / Дончиан (max high / min low)' WHERE code = 'DONCHIAN';
UPDATE indicators SET formula = NULL, is_custom = FALSE WHERE code = 'DONCHIAN';
UPDATE indicators SET script = 'SELECT calc_ind_stoch(:k_period, :d_period, :smooth, :series, :security_id, :timeframe_id, :dt, :indicator_id)' WHERE code = 'STOCH';
UPDATE indicators SET script = 'SELECT calc_ind_cmo(:period, :series, :security_id, :timeframe_id, :dt, :indicator_id)' WHERE code = 'CMO';
UPDATE indicators SET script = 'SELECT calc_ind_cci(:period, :series, :security_id, :timeframe_id, :dt, :indicator_id)' WHERE code = 'CCI';
UPDATE indicators SET script = 'SELECT calc_ind_adx(:period, :series, :security_id, :timeframe_id, :dt, :indicator_id)' WHERE code = 'ADX';
UPDATE indicators SET script = 'SELECT calc_ind_linreg(:period, :std_dev, :series, :security_id, :timeframe_id, :dt, :indicator_id)' WHERE code = 'LINREG';
UPDATE indicators SET script = 'SELECT calc_ind_square(:period, :std_dev, :series, :security_id, :timeframe_id, :dt, :indicator_id)' WHERE code = 'SQUARE';
-- POLY: degree → :fast_period, lookback → :period, atr_period → :k_period, width_k → :std_dev.
-- В логиках параметры берутся из формулы сигнала (logic_opt_calc_ind_at), этот шаблон — для precompute/UI.
UPDATE indicators SET
    script = 'SELECT calc_ind_poly(:fast_period, :period, :k_period, :std_dev, :series, :security_id, :timeframe_id, :dt, :indicator_id)',
    calc_kind = 'sql_script',
    sig_trend_def = 'pp > UPPER',
    sig_ct_def = 'pp < LOWER',
    sig_profile = 'channel'
WHERE code = 'POLY';
UPDATE indicators SET script = 'SELECT calc_ind_soldiers(:period, :series, :security_id, :timeframe_id, :dt, :indicator_id)' WHERE code = 'SOLDIERS';

-- Профиль шаблонов сигнала: какие двоичные смыслы «по течению / против» типичны для индикатора

COMMENT ON COLUMN indicators.sig_trend_def IS
'Шаблон follow («по течению»): пробой/импульс/бычья половина. В logic_indicator_signals.signal_kind=trend';

COMMENT ON COLUMN indicators.sig_ct_def IS
'Шаблон fade («против»): возврат от края/перепроданность. В logic_indicator_signals.signal_kind=counter';

COMMENT ON COLUMN indicators.sig_profile IS
'Как читать двоичность follow/fade: trend_line | oscillator | channel | zero_line | strength | volume';

-- Многочленные формулы (массивный расчёт — единый парсер, без SELECT)
UPDATE indicators SET formula = 'sma', is_custom = FALSE WHERE code = 'SMA';
UPDATE indicators SET formula = 'ema', is_custom = FALSE WHERE code = 'EMA';
UPDATE indicators SET formula = 'pp * (1; -2; 1)', is_custom = TRUE WHERE code = 'PACC';
UPDATE indicators SET formula = 'sma(period=20, series=VALUE) * sma(period=20, series=VALUE) * sma(period=20, series=VALUE)', is_custom = TRUE WHERE code = 'SMAT3';
-- Как у STOCH/ATR/MACD: пустая formula → calc_indicator_series_array / calc_ind_*_array (не poly)
UPDATE indicators SET formula = NULL, is_custom = FALSE WHERE code IN ('CCI', 'ADX', 'LINREG', 'SQUARE', 'POLY', 'ATR', 'STOCH', 'MACD', 'BB', 'RSI');

-- Профили + шаблоны follow(trend) / fade(counter)
-- trend_line: цена относительно линии
UPDATE indicators SET
    sig_profile = 'trend_line',
    sig_trend_def = 'pp > VALUE',
    sig_ct_def = 'pp < VALUE'
WHERE code IN ('SMA', 'EMA', 'WMA', 'HMA', 'ZLEMA', 'SMAT3', 'ICHIMOKU', 'PSAR', 'SAR', 'LINREG', 'SQUARE');

-- oscillator 0..100: follow = бычья половина / кросс; fade = зона перепроданности
UPDATE indicators SET
    sig_profile = 'oscillator',
    sig_trend_def = 'VALUE > 50',
    sig_ct_def = 'VALUE < 30'
WHERE code IN ('RSI', 'CCI', 'CMO', 'MFI', 'WILLR', 'UO', 'RVI', 'ROC', 'TRIX', 'TSI', 'KDJ');

UPDATE indicators SET
    sig_profile = 'oscillator',
    sig_trend_def = 'K > D',
    sig_ct_def = 'K < 20'
WHERE code = 'STOCH';

-- channel: follow = пробой верхней (breakout up); fade = цена у нижней (reversion long-zone).
-- ВАЖНО: UPPER/LOWER здесь — ИМЯ СЕРИИ в «официальном» условии, а не оператор значения.
-- Перед использованием в формуле сигнала серию нужно вынести в series=...@CODE(...),
-- а в условии оставить VALUE: @DONCHIAN(series=LOWER) pp < VALUE. Так делают
-- SQL-хелпер indicator_signal_series_and_condition и UI buildLogicSignalFormula.
UPDATE indicators SET
    sig_profile = 'channel',
    sig_trend_def = 'pp > UPPER',
    sig_ct_def = 'pp < LOWER'
WHERE code IN ('BB', 'KELTNER', 'DONCHIAN', 'POLY');

-- zero_line: выше/ниже нуля
UPDATE indicators SET
    sig_profile = 'zero_line',
    sig_trend_def = 'VALUE > 0',
    sig_ct_def = 'VALUE < 0'
WHERE code IN ('MACD', 'PACC', 'ATR', 'OBV', 'VWAP', 'SOLDIERS');

UPDATE indicators SET sig_profile = 'volume' WHERE category = 'volume' AND sig_profile IS NULL;

-- strength: сила тренда / направление
UPDATE indicators SET
    sig_profile = 'strength',
    sig_trend_def = 'VALUE > 25',
    sig_ct_def = 'VALUE < 20'
WHERE code IN ('ADX', 'DMI');

UPDATE indicators SET
    sig_profile = 'strength',
    sig_trend_def = 'UP > DOWN',
    sig_ct_def = 'DOWN > UP'
WHERE code = 'AROON';

UPDATE indicators SET
    sig_trend_def = COALESCE(sig_trend_def, 'VALUE > 50'),
    sig_ct_def = COALESCE(sig_ct_def, 'VALUE < 50'),
    sig_profile = COALESCE(sig_profile, 'oscillator')
WHERE sig_trend_def IS NULL OR sig_ct_def IS NULL OR sig_profile IS NULL;

-- Подробные описания индикаторов с функциями расчёта в PostgreSQL
UPDATE indicators SET description = $desc$
Relative Strength Index (RSI) — индекс относительной силы

Расчёт: за период N (по умолчанию 14) суммируются приросты и падения цены закрытия; RS = средний прирост / среднее падение; RSI = 100 − 100/(1+RS). Значения в диапазоне 0–100.

Сигналы: RSI выше 70 — зона перекупленности (риск коррекции вниз); ниже 30 — перепроданность (возможен отскок); пересечение уровня 50 — смена краткосрочного импульса; расхождение RSI и цены предупреждает о ослаблении тренда.

Применение: фильтр входов в тренд и контртренд, оценка силы движения, тайминг на боковом рынке, комбинация с MA и объёмом.
$desc$ WHERE code = 'RSI';

UPDATE indicators SET description = $desc$
Simple Moving Average (SMA) — простое скользящее среднее

Расчёт: среднее арифметическое цен закрытия за последние N свечей (по умолчанию 20). Каждая свеча в окне имеет одинаковый вес.

Сигналы: цена выше SMA — бычий фон, ниже — медвежий; пересечение цены и линии SMA — возможная смена краткосрочного тренда; наклон SMA показывает направление и силу тренда; несколько SMA разного периода дают «золотой/мёртвый крест».

Применение: определение тренда, динамические уровни поддержки и сопротивления, trailing stop, база для MACD, полос Боллинджера и других индикаторов.
$desc$ WHERE code = 'SMA';

UPDATE indicators SET description = $desc$
Exponential Moving Average (EMA) — экспоненциальное скользящее среднее

Расчёт: рекурсивное сглаживание цены закрытия; последним свечам присваивается больший вес (множитель 2/(N+1), по умолчанию N=20). Быстрее реагирует на изменения, чем SMA.

Сигналы: цена выше EMA — восходящий импульс, ниже — нисходящий; пересечение быстрой и медленной EMA — классический трендовый сигнал; резкий отрыв цены от EMA — перегрев движения.

Применение: трендовые системы, основа MACD, фильтр направления сделок, короткие и среднесрочные стратегии на ликвидных инструментах.
$desc$ WHERE code = 'EMA';

UPDATE indicators SET description = $desc$
Moving Average Convergence Divergence (MACD) — схождение/расхождение скользящих средних

Расчёт: линия MACD = EMA(12) − EMA(26); сигнальная линия = EMA(9) от MACD; гистограмма = MACD − Signal. Серии: MACD, SIGNAL, HISTOGRAM, ZERO.

Сигналы: пересечение MACD и Signal снизу вверх — бычий сигнал, сверху вниз — медвежий; гистограмма выше/ниже нуля подтверждает импульс; дивергенция MACD и цены — предупреждение о развороте; пересечение нулевой линии — смена доминирующего тренда.

Применение: определение момента входа в тренд, подтверждение пробоев, фильтр для swing- и позиционной торговли, сочетание с RSI и объёмом.
$desc$ WHERE code = 'MACD';

UPDATE indicators SET description = $desc$
Bollinger Bands (BB) — полосы Боллинджера

Расчёт: средняя полоса = SMA(N), по умолчанию N=20; верхняя и нижняя = SMA ± k·σ (k=2 стандартных отклонения); bandwidth — относительная ширина канала. Серии: UPPER, MIDDLE, LOWER, BANDWIDTH.

Сигналы: касание/пробой верхней полосы — перекупленность или сильный тренд; нижней — перепроданность или падение; сжатие полос (низкий bandwidth) — ожидание всплеска волатильности; «walking the bands» — устойчивый тренд вдоль границы.

Применение: оценка волатильности, mean-reversion на боковике, подтверждение пробоев при расширении полос, постановка стопов относительно полос.
$desc$ WHERE code = 'BB';

UPDATE indicators SET description = $desc$
Average True Range (ATR) — средний истинный диапазон

Расчёт: True Range = max(High−Low, |High−Close_prev|, |Low−Close_prev|); ATR — сглаженное среднее TR за N периодов (Wilder, по умолчанию 14). ATR_PCT — ATR в процентах от цены.

Сигналы: рост ATR — усиление волатильности и движения; падение ATR — затишье и сжатие; резкий скачок ATR после консолидации — начало импульса. Сам по себе не даёт направления buy/sell.

Применение: расчёт стоп-лоссов и тейк-профитов в пунктах цены, sizing позиции, фильтр «достаточной» волатильности для входа, сравнение активности инструментов.
$desc$ WHERE code = 'ATR';

UPDATE indicators SET description = $desc$
Stochastic Oscillator (STOCH) — стохастический осциллятор

Расчёт: %K = (Close − Low_N) / (High_N − Low_N) × 100 за период N (по умолчанию 14); %D — SMA(%K) за 3 периода. Значения 0–100. Серии: K, D, пороги 80/20.

Сигналы: %K и %D выше 80 — перекупленность; ниже 20 — перепроданность; пересечение %K и %D в зонах экстремумов — сигнал разворота; бычья/медвежья дивергенция с ценой — предупреждение о смене импульса.

Применение: тайминг входа на коррекциях в тренде, скальпинг и intraday, комбинация с уровнями и трендовыми фильтрами (MA, ADX).
$desc$ WHERE code = 'STOCH';

UPDATE indicators SET description = $desc$
Price Acceleration (PACC) — ускорение цены

Расчёт: вторая разность цены закрытия — дискретный аналог второй производной по времени.
Формула в терминах многочленов MultiLogic: pp * (1; -2; 1), где pp — ряд Close, оператор * — свёртка (см. MultiLogic PolynomialIndicators).
На баре k: a_k = p_k − 2·p_{k−1} + p_{k−2}. Показывает, ускоряется или замедляется движение цены.

Сигналы: смена знака ускорения — возможный разворот импульса; положительное ускорение на растущей цене — усиление тренда; отрицательное — замедление роста или усиление падения.

Применение: фильтр импульса, подтверждение пробоев, оценка «кривизны» траектории цены; линия строится на шкале цены (как SMA).
$desc$ WHERE code = 'PACC';

UPDATE indicators SET description = $desc$
SMA Triple (SMAT3) — тройная свёртка ряда SMA

Расчёт: sma(period=20, series=VALUE) * … (трижды). В () — параметры: позиционно (20, VALUE) или period=20, series=VALUE; без () — дефолты серии на бумаге.
S = sma(…), затем ((S * S) * S) с нормализацией при равной длине рядов.

Сигналы: усиленное сглаживание на шкале цены; отлично от одинарного SMA.

Применение: тройная свёртка многочленов; запись через * без скобок и без композиции.
$desc$ WHERE code = 'SMAT3';

UPDATE indicators SET description = $desc$
N Soldiers (Солдаты) — обобщение паттерна «Три солдата» (OsEngine ThreeSoldier) на произвольное число свечей N.

Расчёт: на баре t проверяются N последних свечей [t−N+1 .. t].
Бычий паттерн (+1): у каждой из N свечей Open < Close; у каждой следующей свечи Open строго между Open и Close предыдущей, а Close строго больше Close предыдущей.
Медвежий паттерн (−1): зеркально — Open > Close у каждой свечи, Open следующей внутри тела предыдущей, Close следующей строго меньше Close предыдущей.
Если условия не выполняются — 0. Число свечей N задаётся параметром period (по умолчанию 3); N=1 — просто бычья/медвежья свеча.

Сигналы: VALUE > 0 — бычьи солдаты (лонг), VALUE < 0 — медвежьи солдаты (шорт/выход из лонга), VALUE = 0 — паттерна нет.

Применение: трендовая логика с открытием и закрытием позиций; чем больше N, тем строже паттерн и реже сигналы.
$desc$ WHERE code = 'SOLDIERS';

-- SMAT3COMP удалён (композиция sma(sma(...)) не используется)

-- ============================================
-- Таблица: indicator_value_types (линии индикаторов)
-- ============================================
CREATE TABLE IF NOT EXISTS indicator_value_types (
    id SERIAL PRIMARY KEY,
    indicator_id INTEGER NOT NULL REFERENCES indicators(id) ON DELETE CASCADE,
    code VARCHAR(20) NOT NULL,
    name VARCHAR(50) NOT NULL,
    value_type VARCHAR(20) NOT NULL DEFAULT 'float',
    is_threshold BOOLEAN NOT NULL DEFAULT FALSE,
    threshold_value NUMERIC(18, 6),
    description TEXT,
    display_order INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE indicator_value_types ADD COLUMN IF NOT EXISTS indicator_id INTEGER REFERENCES indicators(id) ON DELETE CASCADE;
ALTER TABLE indicator_value_types ADD COLUMN IF NOT EXISTS code VARCHAR(20);
ALTER TABLE indicator_value_types ADD COLUMN IF NOT EXISTS name VARCHAR(50);
ALTER TABLE indicator_value_types ADD COLUMN IF NOT EXISTS value_type VARCHAR(20) NOT NULL DEFAULT 'float';
ALTER TABLE indicator_value_types ADD COLUMN IF NOT EXISTS is_threshold BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE indicator_value_types ADD COLUMN IF NOT EXISTS threshold_value NUMERIC(18, 6);
ALTER TABLE indicator_value_types ADD COLUMN IF NOT EXISTS description TEXT;
ALTER TABLE indicator_value_types ADD COLUMN IF NOT EXISTS display_order INTEGER NOT NULL DEFAULT 0;
ALTER TABLE indicator_value_types ADD COLUMN IF NOT EXISTS created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP;

-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.




CREATE UNIQUE INDEX IF NOT EXISTS idx_indicator_value_types_unique ON indicator_value_types(indicator_id, code);

-- Типы значений (привязка по коду индикатора, не по id)
INSERT INTO indicator_value_types (indicator_id, code, name, value_type, is_threshold, threshold_value, description, display_order)
SELECT i.id, v.code, v.name, v.value_type, v.is_threshold, v.threshold_value, v.description, v.display_order
FROM indicators i
JOIN (VALUES
    ('RSI', 'RSI', 'Значение RSI', 'float', FALSE, NULL, 'Основное значение RSI', 1),
    ('RSI', 'OVERBOUGHT', 'Перекупленность', 'float', TRUE, 70, 'Порог перекупленности', 2),
    ('RSI', 'OVERSOLD', 'Перепроданность', 'float', TRUE, 30, 'Порог перепроданности', 3),
    ('RSI', 'NEUTRAL', 'Нейтральная зона', 'float', TRUE, 50, 'Нейтральный уровень', 4),
    ('MACD', 'MACD', 'MACD линия', 'float', FALSE, NULL, 'Разница EMA', 1),
    ('MACD', 'SIGNAL', 'Сигнальная линия', 'float', FALSE, NULL, 'Signal line', 2),
    ('MACD', 'HISTOGRAM', 'Гистограмма', 'float', FALSE, NULL, 'MACD - Signal', 3),
    ('MACD', 'ZERO', 'Нулевая линия', 'float', TRUE, 0, 'Нулевой уровень', 4),
    ('STOCH', 'K', '%K линия', 'float', FALSE, NULL, 'Быстрая линия', 1),
    ('STOCH', 'D', '%D линия', 'float', FALSE, NULL, 'Медленная линия', 2),
    ('STOCH', 'OVERBOUGHT', 'Перекупленность', 'float', TRUE, 80, 'Порог 80', 3),
    ('STOCH', 'OVERSOLD', 'Перепроданность', 'float', TRUE, 20, 'Порог 20', 4),
    ('CMO', 'VALUE', 'Значение CMO', 'float', FALSE, NULL, 'Моментум Чанде (−100..100)', 1),
    ('CMO', 'OVERBOUGHT', 'Перекупленность', 'float', TRUE, 50, 'Порог 50', 2),
    ('CMO', 'OVERSOLD', 'Перепроданность', 'float', TRUE, -50, 'Порог −50', 3),
    ('BB', 'UPPER', 'Верхняя полоса', 'float', FALSE, NULL, 'Upper band', 1),
    ('BB', 'MIDDLE', 'Средняя полоса', 'float', FALSE, NULL, 'Middle band', 2),
    ('BB', 'LOWER', 'Нижняя полоса', 'float', FALSE, NULL, 'Lower band', 3),
    ('BB', 'BANDWIDTH', 'Ширина полос', 'float', FALSE, NULL, 'Bandwidth', 4),
    ('DONCHIAN', 'UPPER', 'Верх канала (Price Channel)', 'float', FALSE, NULL, 'Max high за period', 1),
    ('DONCHIAN', 'MIDDLE', 'Середина канала', 'float', FALSE, NULL, '(Upper+Lower)/2', 2),
    ('DONCHIAN', 'LOWER', 'Низ канала (Price Channel)', 'float', FALSE, NULL, 'Min low за period', 3),
    ('KELTNER', 'UPPER', 'Верхний канал Кельтнера', 'float', FALSE, NULL, 'EMA + multiplier*ATR', 1),
    ('KELTNER', 'MIDDLE', 'Средняя линия Кельтнера', 'float', FALSE, NULL, 'EMA(close, period)', 2),
    ('KELTNER', 'LOWER', 'Нижний канал Кельтнера', 'float', FALSE, NULL, 'EMA - multiplier*ATR', 3),
    ('KELTNER', 'SLOPE', 'Наклон Келтнера (градусы)', 'float', FALSE, NULL, 'atan2(MIDDLE-MIDDLE[period], period*ATR) в градусах, -90..90', 4),
    ('ATR', 'ATR', 'Значение ATR', 'float', FALSE, NULL, 'ATR', 1),
    ('ATR', 'ATR_PCT', 'ATR в процентах', 'float', FALSE, NULL, 'ATR %', 2),
    ('ATR', 'GROWTH5', 'Рост ATR за 5 баров %', 'float', FALSE, NULL, 'Бывший GrOk: (ATR/ATR[-5]-1)*100', 3),
    ('CCI', 'VALUE', 'Значение CCI', 'float', FALSE, NULL, 'CCI', 1),
    ('ADX', 'ADX', 'Значение ADX', 'float', FALSE, NULL, 'ADX Wilder', 1),
    ('ADX', 'PDI', '+DI', 'float', FALSE, NULL, 'Plus DI', 2),
    ('ADX', 'MDI', '−DI', 'float', FALSE, NULL, 'Minus DI', 3),
    ('LINREG', 'MIDDLE', 'Линия LinReg', 'float', FALSE, NULL, 'Середина канала', 1),
    ('LINREG', 'UPPER', 'Верхняя граница', 'float', FALSE, NULL, 'mid + Dev·σ', 2),
    ('LINREG', 'LOWER', 'Нижняя граница', 'float', FALSE, NULL, 'mid − Dev·σ', 3),
    ('LINREG', 'SLOPE', 'Наклон LinReg', 'float', FALSE, NULL, 'Наклон регрессии', 4),
    ('SQUARE', 'MIDDLE', 'Линия Square', 'float', FALSE, NULL, 'Середина квадратичного канала', 1),
    ('SQUARE', 'UPPER', 'Верхняя граница', 'float', FALSE, NULL, 'mid + Dev·σ', 2),
    ('SQUARE', 'LOWER', 'Нижняя граница', 'float', FALSE, NULL, 'mid − Dev·σ', 3),
    ('SQUARE', 'SLOPE', 'Наклон Square', 'float', FALSE, NULL, 'Мгновенный наклон a+2·c·x на конце окна', 4),
    ('SQUARE', 'C', 'Коэффициент C', 'float', FALSE, NULL, 'Квадратичный коэффициент c в b+a·x+c·x²', 5),
    ('POLY', 'MIDDLE', 'Линия POLY', 'float', FALSE, NULL, 'МНК-полином на последнем баре окна', 1),
    ('POLY', 'UPPER', 'Верхняя граница POLY', 'float', FALSE, NULL, 'mid + width_k·ATR', 2),
    ('POLY', 'LOWER', 'Нижняя граница POLY', 'float', FALSE, NULL, 'mid − width_k·ATR', 3),
    ('POLY', 'SLOPE', 'Наклон POLY (градусы)', 'float', FALSE, NULL, 'Средний наклон средней линии за period баров в градусах, как у KELTNER', 4),
    ('POLY', 'C', 'Старший коэффициент POLY', 'float', FALSE, NULL, 'Коэффициент при x^degree', 5),
    ('TRIG', 'MIDDLE', 'Линия TRIG', 'float', FALSE, NULL, 'МНК-полином на последнем баре окна', 1),
    ('TRIG', 'UPPER', 'Верхняя граница TRIG', 'float', FALSE, NULL, 'mid + width_k·ATR', 2),
    ('TRIG', 'LOWER', 'Нижняя граница TRIG', 'float', FALSE, NULL, 'mid − width_k·ATR', 3),
    ('TRIG', 'SLOPE', 'Наклон TRIG (градусы)', 'float', FALSE, NULL, 'Средний наклон средней линии за period баров в градусах, как у KELTNER', 4),
    ('TRIG', 'C', 'Старший коэффициент TRIG', 'float', FALSE, NULL, 'Коэффициент при x^degree', 5),
    ('PACC', 'VALUE', 'Ускорение цены', 'float', FALSE, NULL, 'pp * (1;-2;1)', 1),
    ('SOLDIERS', 'VALUE', 'Сигнал солдат', 'float', FALSE, NULL, '+1 бычьи N солдат, −1 медвежьи, 0 нет паттерна', 1),
    ('SMAT3', 'VALUE', 'SMA³ свёртка', 'float', FALSE, NULL, 'sma(period=20,series=VALUE)*3', 1),
    ('SMA', 'VALUE', 'Значение MA', 'float', FALSE, NULL, 'SMA value', 1),
    ('EMA', 'VALUE', 'Значение EMA', 'float', FALSE, NULL, 'EMA value', 1),
    ('WMA', 'VALUE', 'Значение WMA', 'float', FALSE, NULL, 'WMA value', 1)
) AS v(indicator_code, code, name, value_type, is_threshold, threshold_value, description, display_order)
    ON i.code = v.indicator_code
ON CONFLICT (indicator_id, code) DO NOTHING;

-- Upgrade: POLY SLOPE теперь средний наклон средней линии в градусах (как KELTNER),
-- а не производная полинома. Обновляем описание и в уже существующих БД.
UPDATE indicator_value_types vt
SET name = 'Наклон POLY (градусы)',
    description = 'Средний наклон средней линии за period баров в градусах, как у KELTNER'
FROM indicators i
WHERE vt.indicator_id = i.id AND i.code = 'POLY' AND vt.code = 'SLOPE';

-- ============================================
-- Таблица: security_indicator_series (серии индикаторов на бумаге)
-- Одна строка = одна линия на графике (серия) с формулой вызова calc_ind_*_array
-- ============================================
CREATE TABLE IF NOT EXISTS security_indicator_series (
    id SERIAL PRIMARY KEY,
    security_id INTEGER NOT NULL REFERENCES securities(id) ON DELETE CASCADE,
    indicator_id INTEGER NOT NULL REFERENCES indicators(id) ON DELETE CASCADE,
    series_code VARCHAR(20) NOT NULL,
    invoke_formula TEXT NOT NULL,
    param_period INTEGER,
    param_fast_period INTEGER,
    param_slow_period INTEGER,
    param_signal_period INTEGER,
    param_std_dev NUMERIC(10, 4) DEFAULT 2.0,
    param_k_period INTEGER,
    param_d_period INTEGER,
    param_smooth INTEGER,
    point_count INTEGER NOT NULL DEFAULT 100,
    display_order INTEGER NOT NULL DEFAULT 0,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE security_indicator_series ADD COLUMN IF NOT EXISTS security_id INTEGER REFERENCES securities(id) ON DELETE CASCADE;
ALTER TABLE security_indicator_series ADD COLUMN IF NOT EXISTS indicator_id INTEGER REFERENCES indicators(id) ON DELETE CASCADE;
ALTER TABLE security_indicator_series ADD COLUMN IF NOT EXISTS series_code VARCHAR(20);
ALTER TABLE security_indicator_series ADD COLUMN IF NOT EXISTS invoke_formula TEXT;
ALTER TABLE security_indicator_series ADD COLUMN IF NOT EXISTS param_period INTEGER;
ALTER TABLE security_indicator_series ADD COLUMN IF NOT EXISTS param_fast_period INTEGER;
ALTER TABLE security_indicator_series ADD COLUMN IF NOT EXISTS param_slow_period INTEGER;
ALTER TABLE security_indicator_series ADD COLUMN IF NOT EXISTS param_signal_period INTEGER;
ALTER TABLE security_indicator_series ADD COLUMN IF NOT EXISTS param_std_dev NUMERIC(10, 4) DEFAULT 2.0;
ALTER TABLE security_indicator_series ADD COLUMN IF NOT EXISTS param_k_period INTEGER;
ALTER TABLE security_indicator_series ADD COLUMN IF NOT EXISTS param_d_period INTEGER;
ALTER TABLE security_indicator_series ADD COLUMN IF NOT EXISTS param_smooth INTEGER;
ALTER TABLE security_indicator_series ADD COLUMN IF NOT EXISTS point_count INTEGER NOT NULL DEFAULT 100;
ALTER TABLE security_indicator_series ADD COLUMN IF NOT EXISTS display_order INTEGER NOT NULL DEFAULT 0;
ALTER TABLE security_indicator_series ADD COLUMN IF NOT EXISTS is_active BOOLEAN NOT NULL DEFAULT TRUE;
ALTER TABLE security_indicator_series ADD COLUMN IF NOT EXISTS created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP;

-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.




CREATE UNIQUE INDEX IF NOT EXISTS idx_security_indicator_series_unique
    ON security_indicator_series(security_id, indicator_id, series_code);
CREATE INDEX IF NOT EXISTS idx_security_indicator_series_security_id
    ON security_indicator_series(security_id);
CREATE INDEX IF NOT EXISTS idx_security_indicator_series_indicator_id
    ON security_indicator_series(indicator_id);

COMMENT ON TABLE security_indicator_series IS
'Привязка серий индикатора к бумаге: invoke_formula — calc_ind_*_array(…) или многочленная формула (pp * (1;-2;1), @SMA, …)';

-- Пример: SBER + STOCH, серии %K и %D с параметрами по умолчанию
INSERT INTO security_indicator_series (
    security_id, indicator_id, series_code, invoke_formula,
    param_k_period, param_d_period, param_smooth, point_count, display_order
)
SELECT s.id, i.id, v.series_code, v.formula, 14, 3, 3, 100, v.ord
FROM securities s
JOIN security_prefixes sp ON sp.security_id = s.id AND sp.prefix = 'SBER'
JOIN indicators i ON i.code = 'STOCH'
CROSS JOIN (
    VALUES
        ('K', 'calc_ind_stoch_array(:param_k_period, :param_d_period, :param_smooth, :series, :security_id, :timeframe_id, :point_count, :end_dt)', 1),
        ('D', 'calc_ind_stoch_array(:param_k_period, :param_d_period, :param_smooth, :series, :security_id, :timeframe_id, :point_count, :end_dt)', 2)
) AS v(series_code, formula, ord)
ON CONFLICT (security_id, indicator_id, series_code) DO NOTHING;

-- Пример: SBER + PACC (ускорение цены), многочленная формула по умолчанию
INSERT INTO security_indicator_series (
    security_id, indicator_id, series_code, invoke_formula,
    point_count, display_order
)
SELECT s.id, i.id, 'VALUE', 'pp * (1; -2; 1)', 100, 3
FROM securities s
JOIN security_prefixes sp ON sp.security_id = s.id AND sp.prefix = 'SBER'
JOIN indicators i ON i.code = 'PACC'
ON CONFLICT (security_id, indicator_id, series_code) DO NOTHING;

-- ============================================
-- Таблица: indicator_values (рассчитанные значения)
-- ============================================
CREATE TABLE IF NOT EXISTS indicator_values (
    id BIGSERIAL PRIMARY KEY,
    indicator_id INTEGER NOT NULL REFERENCES indicators(id) ON DELETE CASCADE,
    indicator_value_type_id INTEGER NOT NULL REFERENCES indicator_value_types(id) ON DELETE CASCADE,
    security_id INTEGER NOT NULL REFERENCES securities(id) ON DELETE CASCADE,
    timeframe_id INTEGER NOT NULL REFERENCES timeframes(id) ON DELETE CASCADE,
    dt TIMESTAMP NOT NULL,
    value NUMERIC(18, 6)
);
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE indicator_values ADD COLUMN IF NOT EXISTS indicator_id INTEGER REFERENCES indicators(id) ON DELETE CASCADE;
ALTER TABLE indicator_values ADD COLUMN IF NOT EXISTS indicator_value_type_id INTEGER REFERENCES indicator_value_types(id) ON DELETE CASCADE;
ALTER TABLE indicator_values ADD COLUMN IF NOT EXISTS security_id INTEGER REFERENCES securities(id) ON DELETE CASCADE;
ALTER TABLE indicator_values ADD COLUMN IF NOT EXISTS timeframe_id INTEGER REFERENCES timeframes(id) ON DELETE CASCADE;
ALTER TABLE indicator_values ADD COLUMN IF NOT EXISTS dt TIMESTAMP;
ALTER TABLE indicator_values ADD COLUMN IF NOT EXISTS value NUMERIC(18, 6);

-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.




ALTER TABLE indicator_values DROP COLUMN IF EXISTS is_signal;
ALTER TABLE indicator_values DROP COLUMN IF EXISTS signal_type;
ALTER TABLE indicator_values DROP COLUMN IF EXISTS created_at;

CREATE INDEX IF NOT EXISTS idx_indicator_values_indicator_id ON indicator_values(indicator_id);
CREATE INDEX IF NOT EXISTS idx_indicator_values_security_id ON indicator_values(security_id);
CREATE INDEX IF NOT EXISTS idx_indicator_values_timeframe_id ON indicator_values(timeframe_id);
CREATE INDEX IF NOT EXISTS idx_indicator_values_dt ON indicator_values(dt);
ALTER TABLE indicator_values ADD COLUMN IF NOT EXISTS param_profile_id INTEGER;
DROP INDEX IF EXISTS idx_indicator_values_unique;
CREATE UNIQUE INDEX IF NOT EXISTS idx_indicator_values_unique
    ON indicator_values(indicator_id, indicator_value_type_id, security_id, timeframe_id, dt, COALESCE(param_profile_id, 0));
CREATE INDEX IF NOT EXISTS idx_indicator_values_lookup
    ON indicator_values(indicator_id, security_id, timeframe_id, dt DESC, COALESCE(param_profile_id, 0));
CREATE INDEX IF NOT EXISTS idx_indicator_values_param_profile_id ON indicator_values(param_profile_id);

-- ============================================
-- Таблицы торговой логики (заготовка)
-- logics — основная сущность: одна строка = одна торговля (трейд)
-- ============================================
CREATE TABLE IF NOT EXISTS logics (
    id SERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL UNIQUE,
    account_id INTEGER NOT NULL REFERENCES accounts(id) ON DELETE RESTRICT,
    is_enabled BOOLEAN NOT NULL DEFAULT TRUE,
    note TEXT
);
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE logics ADD COLUMN IF NOT EXISTS name VARCHAR(100);
ALTER TABLE logics ADD COLUMN IF NOT EXISTS account_id INTEGER REFERENCES accounts(id) ON DELETE RESTRICT;
ALTER TABLE logics ADD COLUMN IF NOT EXISTS is_enabled BOOLEAN NOT NULL DEFAULT TRUE;
ALTER TABLE logics ADD COLUMN IF NOT EXISTS note TEXT;
ALTER TABLE logics ADD COLUMN IF NOT EXISTS portfolio_trading_paused BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE logics ADD COLUMN IF NOT EXISTS portfolio_equity_peak NUMERIC(20, 6);
ALTER TABLE logics ADD COLUMN IF NOT EXISTS portfolio_stop_resume_equity NUMERIC(20, 6);
ALTER TABLE logics ADD COLUMN IF NOT EXISTS portfolio_stop_resume_baseline NUMERIC(20, 6);
ALTER TABLE logics ADD COLUMN IF NOT EXISTS portfolio_stop_resume_at TIMESTAMP;
ALTER TABLE logics ADD COLUMN IF NOT EXISTS portfolio_linear_tp_armed BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE logics ADD COLUMN IF NOT EXISTS portfolio_linear_tp_peak_equity NUMERIC(20, 6);
ALTER TABLE logics ADD COLUMN IF NOT EXISTS portfolio_linear_tp_arm_bar_dt TIMESTAMP;
ALTER TABLE logics ADD COLUMN IF NOT EXISTS portfolio_linear_tp_latched BOOLEAN NOT NULL DEFAULT FALSE;
COMMENT ON COLUMN logics.portfolio_linear_tp_latched IS
'После срабатывания portfolio_ltp_renew: не взводить снова, пока track% не уйдёт ниже arm% (анти-чоп)';
ALTER TABLE logics ADD COLUMN IF NOT EXISTS use_as_terminal_signal BOOLEAN NOT NULL DEFAULT FALSE;
COMMENT ON COLUMN logics.use_as_terminal_signal IS
'Выдавать open-сигналы логики в терминал (бумага+ТФ+сторона) как сигнал к покупке/продаже; сделки логика исполняет как обычно (счёт может отличаться от терминала)';

-- Last offline OPT grid (checkbox «Оптимизировать»): survives until explicit «Сброс OPT» / «Параметры по умолчанию».
ALTER TABLE logics ADD COLUMN IF NOT EXISTS last_opt_grid_results JSONB;
ALTER TABLE logics ADD COLUMN IF NOT EXISTS last_opt_grid_run_id BIGINT;
ALTER TABLE logics ADD COLUMN IF NOT EXISTS last_opt_grid_at TIMESTAMP;
COMMENT ON COLUMN logics.last_opt_grid_results IS
'Последняя offline-сетка OPT [{lane,values,finres,rank,is_champion}]; для «Применить лучшие OPT» до явного сброса';
COMMENT ON COLUMN logics.last_opt_grid_run_id IS
'logic_backtest_runs.id источника last_opt_grid_results';
COMMENT ON COLUMN logics.last_opt_grid_at IS
'Когда записан last_opt_grid_results';

COMMENT ON COLUMN logics.portfolio_trading_paused IS
'portfolio_resume SL: реал остановлен, сделки идут в shadow до восстановления equity';
COMMENT ON COLUMN logics.portfolio_equity_peak IS
'Пик equity портфеля (обновляется на баре, пока нет portfolio pause)';
COMMENT ON COLUMN logics.portfolio_stop_resume_equity IS
'Цель возобновления реальной торговли (уровень до срабатывания portfolio_resume)';
COMMENT ON COLUMN logics.portfolio_stop_resume_baseline IS
'Equity после закрытия реальных позиций при portfolio_resume';

-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.





-- Сигналы логик для терминала: open-сигнал → бумага+ТФ+сторона (покупка/продажа).
-- Сделки НЕ исполняются этой записью: терминал добавляет бумагу для ручного решения.
CREATE TABLE IF NOT EXISTS logic_terminal_signals (
    id BIGSERIAL PRIMARY KEY,
    logic_id INTEGER NOT NULL REFERENCES logics(id) ON DELETE CASCADE,
    security_id INTEGER NOT NULL REFERENCES securities(id) ON DELETE CASCADE,
    timeframe_id INTEGER NOT NULL REFERENCES timeframes(id),
    bar_dt TIMESTAMP NOT NULL,
    position_side VARCHAR(10) NOT NULL,
    signal_kind VARCHAR(20),
    formula TEXT,
    price NUMERIC(20, 6),
    suggested_quantity INTEGER NOT NULL DEFAULT 0,
    suggested_amount NUMERIC(20, 2) NOT NULL DEFAULT 0,
    indicator_ids INTEGER[],
    is_read BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT logic_terminal_signals_dedup
        UNIQUE (logic_id, security_id, timeframe_id, bar_dt, position_side)
);
CREATE INDEX IF NOT EXISTS idx_logic_terminal_signals_unread
    ON logic_terminal_signals (is_read, created_at);
CREATE INDEX IF NOT EXISTS idx_logic_terminal_signals_security
    ON logic_terminal_signals (security_id, timeframe_id);
COMMENT ON TABLE logic_terminal_signals IS
'Сработавший open-сигнал логики для терминала (не сделка) — одно значение на (логика, бумага, TF, бар, сторона)';
COMMENT ON COLUMN logic_terminal_signals.position_side IS
'Эффективная сторона с учётом инверсий: long → покупка, short → продажа';
COMMENT ON COLUMN logic_terminal_signals.indicator_ids IS
'Активные индикаторы сработавшей группы сигналов (для отрисовки на графике терминала)';
COMMENT ON COLUMN logic_terminal_signals.bar_dt IS
'Закрытая свеча TF логики, на которой сработал сигнал';
COMMENT ON COLUMN logic_terminal_signals.is_read IS
'Прочитан терминалом (бумага уже добавлена/отмечена)';
-- Upgrade existing DBs: CREATE TABLE IF NOT EXISTS does not add columns.
ALTER TABLE logic_terminal_signals
    ADD COLUMN IF NOT EXISTS suggested_quantity INTEGER NOT NULL DEFAULT 0;
ALTER TABLE logic_terminal_signals
    ADD COLUMN IF NOT EXISTS suggested_amount NUMERIC(20, 2) NOT NULL DEFAULT 0;
COMMENT ON COLUMN logic_terminal_signals.suggested_quantity IS
'Количество к подстановке в блок сделок терминала (расчёт лота логики: base × % / цена, вниз до лота)';
COMMENT ON COLUMN logic_terminal_signals.suggested_amount IS
'Сумма к подстановке (лот × цена сигнала), 0 — расчёт не дал количества';

CREATE INDEX IF NOT EXISTS idx_logics_account_id ON logics(account_id);
-- Старые БД: CREATE TABLE IF NOT EXISTS не добавит UNIQUE(name) — ON CONFLICT (name) иначе падает.
CREATE UNIQUE INDEX IF NOT EXISTS logics_name_key ON logics (name);

COMMENT ON TABLE logics IS 'Торговые логики: одна строка — одна торговля (трейд); параметры — в logic_params';
COMMENT ON COLUMN logics.name IS 'Уникальное имя логики';
COMMENT ON COLUMN logics.account_id IS 'Счёт (accounts), на котором выполняется эта торговля';
COMMENT ON COLUMN logics.is_enabled IS 'Логика включена (активна) или выключена';
COMMENT ON COLUMN logics.note IS 'Примечание: тип стратегии, источник (OsEngine и т.д.), комментарий в свободной форме';

-- Пример: SMA Price Cross Demo (фейковый счёт T-Bank); параметры — в logic_params ниже
INSERT INTO logics (name, account_id, is_enabled)
SELECT
    'SMA Price Cross Demo',
    a.id,
    FALSE
FROM accounts a
JOIN brokers b ON b.id = a.broker_id
WHERE b.code = 'T-BANK' AND a.account_code = 'FAKE-EFF-001'
ON CONFLICT (name) DO NOTHING;

-- ============================================
-- Параметры торговой логики (EAV: logic_param_defs + logic_params)
-- ============================================
CREATE TABLE IF NOT EXISTS logic_param_defs (
    param_key VARCHAR(64) PRIMARY KEY,
    name_ru VARCHAR(200) NOT NULL,
    value_type VARCHAR(20) NOT NULL CHECK (value_type IN ('number', 'integer', 'money', 'boolean', 'text')),
    default_value TEXT NOT NULL DEFAULT '',
    description TEXT,
    display_order INTEGER NOT NULL DEFAULT 0
);
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE logic_param_defs ADD COLUMN IF NOT EXISTS param_key VARCHAR(64);
ALTER TABLE logic_param_defs ADD COLUMN IF NOT EXISTS name_ru VARCHAR(200);
ALTER TABLE logic_param_defs ADD COLUMN IF NOT EXISTS value_type VARCHAR(20) CHECK (value_type IN ('number', 'integer', 'money', 'boolean', 'text'));
ALTER TABLE logic_param_defs ADD COLUMN IF NOT EXISTS default_value TEXT NOT NULL DEFAULT '';
ALTER TABLE logic_param_defs ADD COLUMN IF NOT EXISTS description TEXT;
ALTER TABLE logic_param_defs ADD COLUMN IF NOT EXISTS display_order INTEGER NOT NULL DEFAULT 0;

-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.




INSERT INTO logic_param_defs (param_key, name_ru, value_type, default_value, description, display_order) VALUES
    ('timeframe', 'Таймфрейм', 'text', 'M15',
     'Таймфрейм цен, индикаторов и цикла сделок (M15, H1, D1 …)', 0),
    ('position_size_base', 'База расчёта лота', 'text', 'free_cash',
     'free_cash (по умолчанию) — % от свободных денег; portfolio — % от портфеля без ден. фонда; portfolio_incl_fund — весь портфель с фондом', 1),
    ('position_size_pct', '% депозита на сделку', 'number', '10',
     'Доля выбранной базы (портфель или свободные) на одну покупку (1–100)', 2),
    ('max_open_positions', 'Макс. открытых позиций', 'integer', '10',
     'Число одновременных позиций. Потолок номинала long+short = база × (%/100) × это число (10×10%=100% базы; 20×10%=200%)', 3),
    ('max_order_amount', 'Макс. сумма на сделку, ₽', 'money', '',
     'Потолок номинала одной покупки (пусто = без лимита), после расчёта %', 4),
    ('order_gap_buffer_pct', 'Буфер цены исполнения, %', 'number', '',
     'Защита от гэпа: количество Open считается по цене сигнала × (1 + буфер). Пусто/0 = выкл. Пример: 1 — при цене 100 ₽ лимит считают как по 101 ₽', 23),
    ('max_open_gap_pct', 'Макс. гэп входа, %', 'number', '',
     'Перед Open сверяется свежая цена (стоп-ТФ): отклонение от цены сигнала больше порога → вход пропускается до следующей свечи. Пусто/0 = выкл', 24),
    ('initial_balance', 'Начальный остаток', 'money', '',
     'Базовая линия боя. Старт исторического теста — из отдельного test_initial_balance (если задан), иначе из этого поля (или 1 000 000). Тест (fake): значение из параметров. Real: всегда с брокера (или 0), не из формы/теста', 5),
    ('current_balance', 'Текущий остаток', 'money', '',
     'Тест (fake): свободный кэш. Real: свободный кэш T-Bank (или 0). Не база лота при режиме portfolio', 6),
    ('test_initial_balance', 'Начальный остаток (старт теста)', 'money', '1000000',
     'Отдельный старт ТОЛЬКО для исторического теста (не трогает живую базовую линию initial_balance). Дефолт 1 000 000; задайте своё число — тест начнёт с него', 5),
    ('commission_pct', '% комиссии от сделки', 'number', '0.03',
     'Только фейковый счёт/тест: комиссия = цена × количество × % / 100. Real: комиссия с T-Bank (executedCommission), этот % не используется', 7),
    ('cost_method', 'Метод расчёта PnL', 'text', 'FIFO',
     'FIFO — по очереди покупок; AVERAGE — по средней цене остатка', 8),
    ('stop_loss_timeframe', 'Таймфрейм стоп-лосса', 'text', 'M5',
     'TF для проверки стоп-лоссов (по умолчанию M5)', 9),
    ('base_annual_rate_pct', 'Базовая ставка (% годовых)', 'number', '20',
     'Порог для рейтинга сигнала: ход цены на следующей свече в годовых ≥ этой ставки', 10),
    ('rating_lookback_days', 'Дней предрасчёта рейтинга', 'integer', '7',
     'При включении боя: предрасчёт боевых рейтингов сигналов по свечам за N дней (фон)', 11),
    ('inversion', 'Инверсия', 'boolean', 'false',
     'Инверсия логики: Long↔Short при тех же условиях сигналов (зеркальные позиции). Условия ≥/≤ не меняются.', 12),
    ('warmup_pretest', 'Прогрев (предварительное тестирование)', 'boolean', 'true',
     'Перед включением боя: прогнать тест за rating_lookback_days и перенести состояния бумаг для security_resume/security_inversion', 13),
    ('resume_sl_no_reduce', 'Не снижать цель возобновления SL', 'boolean', 'false',
     'Только для stop-loss «с возобновлением» (security_resume): при новой остановке цель track не ниже прежнего максимума (только вверх). Выкл. по умолчанию', 20),
    ('cash_fund_code', 'Денежный фонд (парк кэша)', 'text', '',
     'Пусто = не покупать. TMON / LQDT / SBMM — runner паркует избыток кэша на реальном счёте (1 раз на закрытую свечу TF)', 14),
    ('cash_fund_threshold', 'Порог портфеля (equity), ₽', 'money', '1000000',
     'Если equity выше порога и выбран фонд — парковать избыток (buy-only). По умолчанию = начальный остаток теста (1 000 000)', 15),
    ('use_non_trading_periods', 'Учитывать неторговые периоды (устарел)', 'boolean', 'false',
     'Устаревший флаг. Используйте «Режим торговых периодов» (non_trading_periods_mode) — он имеет приоритет', 16),
    ('non_trading_periods_mode', 'Режим торговых периодов', 'text', 'off',
     'off — не учитывать интервалы (торговать в любое время); trading — только торговые периоды; non_trading — только неторговые периоды', 16),
    ('close_positions_eod', 'Закрывать позиции в конце дня (кроме фондов)', 'boolean', 'false',
     'В конце каждого торгового дня закрыть все позиции, кроме TMON/LQDT/SBMM. Не зависит от «Учитывать неторговые периоды» (тот чекбокс только блокирует новые входы). Фонды не закрываются', 17),
    ('sell_futures_before_expiry', 'Продавать фьючерсы до экспирации', 'boolean', 'false',
     'В конце сессии закрыть открытые фьючерсы, если до экспирации осталось не больше N календарных дней (параметр ниже). Вечные фьючерсы не трогает', 21),
    ('sell_futures_days_before_expiry', 'Дней до экспирации (продажа)', 'integer', '3',
     'Порог в календарных днях: при sell_futures_before_expiry закрыть фьючерс, если (дата экспирации − дата бара) ≤ N. По умолчанию 3', 22),
    -- Присутствует в рабочих БД (у части логик, напр. M15 DONCHIAN-OC = 12), но отсутствовал в сиде:
    -- при импорте логики в свежую/целевую БД параметр пропускался с предупреждением.
    ('futures_guarantee_pct', 'Гарантийное обеспечение фьючерса, % от стоимости контракта', 'number', '12',
     'GO futures for margin position sizing in backtest', 25),
    ('order_execution', 'Тип исполнения заявок', 'text', 'market',
     'market — рыночная заявка (сразу в сессию); limit — лимитная по цене сигнала (может висеть в стакане). По умолчанию market', 18),
    ('opt_eval_candles', 'Свечей окна OPT', 'integer', '200',
     'Через сколько закрытых свечей TF сравнить FinRes чемпиона и OPT-веток (±%) и подставить лучшие значения параметров в формулы', 19),
    ('auto_optimize', 'Авто оптимизация', 'boolean', 'false',
     'При закрытии позиции подстраивает главный период (period) сигналов входа: проигрыш — период, при котором сигнал не сработал бы на баре входа (условия жёстче); выигрыш — период, при котором сигнал сработал бы на предыдущем баре, если вход там был бы выгоднее. Работает и в бою, и в тесте. По умолчанию выкл', 26),
    ('last_opt_eval_bar_dt', 'Последняя оценка OPT', 'text', '',
     'Служебный: open time свечи TF последней смены OPT-параметров', 95),
    ('last_cash_fund_bar_dt', 'Последняя парковка кэша', 'text', '',
     'Служебный: open time закрытой свечи TF последней попытки парковки в фонд', 96),
    ('last_stop_bar_dt', 'Последняя свеча стоп-лосса', 'text', '',
     'Служебный: open time закрытой свечи TF стоп-лосса', 97),
    ('last_trade_check_at', 'Последняя проверка сигналов', 'text', '',
     'Служебный: время последнего run_trade_cycle (не редактировать)', 98),
    ('last_trade_bar_dt', 'Последняя обработанная свеча', 'text', '',
     'Служебный: open time закрытой свечи TF (не редактировать)', 99)
ON CONFLICT (param_key) DO UPDATE SET
    name_ru = EXCLUDED.name_ru,
    value_type = EXCLUDED.value_type,
    default_value = EXCLUDED.default_value,
    description = EXCLUDED.description,
    display_order = EXCLUDED.display_order;

CREATE TABLE IF NOT EXISTS logic_params (
    id SERIAL PRIMARY KEY,
    logic_id INTEGER NOT NULL REFERENCES logics(id) ON DELETE CASCADE,
    param_key VARCHAR(64) NOT NULL REFERENCES logic_param_defs(param_key) ON DELETE RESTRICT,
    param_value TEXT NOT NULL DEFAULT '',
    value_type VARCHAR(20) NOT NULL CHECK (value_type IN ('number', 'integer', 'money', 'boolean', 'text')),
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (logic_id, param_key)
);
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE logic_params ADD COLUMN IF NOT EXISTS logic_id INTEGER REFERENCES logics(id) ON DELETE CASCADE;
ALTER TABLE logic_params ADD COLUMN IF NOT EXISTS param_key VARCHAR(64) REFERENCES logic_param_defs(param_key) ON DELETE RESTRICT;
ALTER TABLE logic_params ADD COLUMN IF NOT EXISTS param_value TEXT NOT NULL DEFAULT '';
ALTER TABLE logic_params ADD COLUMN IF NOT EXISTS value_type VARCHAR(20) CHECK (value_type IN ('number', 'integer', 'money', 'boolean', 'text'));
ALTER TABLE logic_params ADD COLUMN IF NOT EXISTS updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP;

-- Плечо задаётся только как % × max_open_positions (отдельный param не используем).
-- Must run AFTER CREATE logic_params (fresh verify DB / wipe).
DELETE FROM logic_params WHERE param_key = 'margin_leverage';
DELETE FROM logic_param_defs WHERE param_key = 'margin_leverage';

-- Служебный параметр: последняя обработанная свеча терминальных сигналов (дедупликация).
-- Добавлен в logic_param_defs, чтобы logic_upsert_param в process_logic_terminal_signals не падал по FK.
INSERT INTO logic_param_defs (param_key, name_ru, value_type, default_value, description, display_order)
VALUES ('terminal_signal_last_bar_dt', 'Последняя обработанная свеча (сигналы в терминал)', 'text', '',
        'Служебный: дедупликация выдачи сигналов в терминал (OPEN-сигналы на закрытой свече)', 99)
ON CONFLICT (param_key) DO NOTHING;

-- Upgrade: старый дефолт порога TMON 100000 → 1000000 (= initial_balance теста)
-- Must run AFTER CREATE logic_params (fresh DBs / wipe recreate public schema).
UPDATE logic_params
SET param_value = '1000000',
    updated_at = CURRENT_TIMESTAMP
WHERE param_key = 'cash_fund_threshold'
  AND replace(replace(btrim(param_value), ' ', ''), ',', '.') IN ('100000', '100000.0', '100000.00');

-- Upgrade v51: старый дефолт portfolio → free_cash (явный portfolio_incl_fund не трогаем)
UPDATE logic_params
SET param_value = 'free_cash',
    updated_at = CURRENT_TIMESTAMP
WHERE param_key = 'position_size_base'
  AND lower(btrim(COALESCE(param_value, ''))) IN ('', 'portfolio');

-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.




CREATE INDEX IF NOT EXISTS idx_logic_params_logic_id ON logic_params(logic_id);

COMMENT ON TABLE logic_param_defs IS 'Справочник ключей параметров торговой логики';
COMMENT ON TABLE logic_params IS 'Значения параметров logics: одна строка = один параметр одной логики';
COMMENT ON COLUMN logic_params.param_key IS 'Имя параметра (ссылка на logic_param_defs)';
COMMENT ON COLUMN logic_params.param_value IS 'Значение в текстовом виде';
COMMENT ON COLUMN logic_params.value_type IS 'Тип значения: number | integer | money | boolean | text';

-- v39: перенос из legacy-колонок logics (если ещё есть) → logic_params, затем DROP
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_schema = 'public' AND table_name = 'logics' AND column_name = 'position_size_pct'
    ) THEN
        INSERT INTO logic_params (logic_id, param_key, param_value, value_type)
        SELECT l.id, 'position_size_pct', l.position_size_pct::text, 'number'
        FROM logics l
        ON CONFLICT (logic_id, param_key) DO NOTHING;

        INSERT INTO logic_params (logic_id, param_key, param_value, value_type)
        SELECT l.id, 'max_open_positions', l.max_open_positions::text, 'integer'
        FROM logics l
        ON CONFLICT (logic_id, param_key) DO NOTHING;

        INSERT INTO logic_params (logic_id, param_key, param_value, value_type)
        SELECT l.id, 'initial_balance', l.initial_balance::text, 'money'
        FROM logics l
        WHERE l.initial_balance IS NOT NULL
        ON CONFLICT (logic_id, param_key) DO NOTHING;

        INSERT INTO logic_params (logic_id, param_key, param_value, value_type)
        SELECT l.id, 'current_balance', l.current_balance::text, 'money'
        FROM logics l
        WHERE l.current_balance IS NOT NULL
        ON CONFLICT (logic_id, param_key) DO NOTHING;
    END IF;
END $$;

ALTER TABLE logics DROP CONSTRAINT IF EXISTS chk_logics_position_size_pct;
ALTER TABLE logics DROP CONSTRAINT IF EXISTS chk_logics_max_open_positions;
ALTER TABLE logics DROP COLUMN IF EXISTS position_size_pct;
ALTER TABLE logics DROP COLUMN IF EXISTS max_open_positions;
ALTER TABLE logics DROP COLUMN IF EXISTS initial_balance;
ALTER TABLE logics DROP COLUMN IF EXISTS current_balance;

-- Дефолты для всех логик без строк в logic_params
INSERT INTO logic_params (logic_id, param_key, param_value, value_type)
SELECT l.id, d.param_key, d.default_value, d.value_type
FROM logics l
CROSS JOIN logic_param_defs d
ON CONFLICT (logic_id, param_key) DO NOTHING;

-- v66: торговые периоды — режим non_trading_periods_mode (off|trading|non_trading).
-- Сохраняем прежнее поведение: где старый флаг use_non_trading_periods был включён — ставим 'trading'.
-- Идемпотентно: API поддерживает use_non_trading_periods = (mode = 'trading'), поэтому повторный
-- прогон не перезатрёт явный выбор пользователя ('off' / 'non_trading').
UPDATE logic_params m
SET param_value = 'trading',
    updated_at = CURRENT_TIMESTAMP
WHERE m.param_key = 'non_trading_periods_mode'
  AND m.param_value = 'off'
  AND EXISTS (
      SELECT 1
      FROM logic_params b
      WHERE b.logic_id = m.logic_id
        AND b.param_key = 'use_non_trading_periods'
        AND lower(btrim(b.param_value)) IN ('true', '1', 'yes')
  );

-- Upgrade / install-over: на real — сбросить paper-остатки в 0 (в т.ч. «миллион» после теста).
-- Затем 02 вызовет logic_sync_all_real_account_balances() → кэш брокера или 0.
UPDATE logic_params lp
SET param_value = '0',
    updated_at = CURRENT_TIMESTAMP
FROM logics l
JOIN accounts a ON a.id = l.account_id
WHERE lp.logic_id = l.id
  AND lower(COALESCE(a.account_type, 'fake')) <> 'fake'
  AND lp.param_key IN ('initial_balance', 'current_balance');

-- #1064: paper-логики с пустыми initial/current не создают сделки:
-- logic_ensure_balance() = NULL → sizing base = 0 → qty = 0 (33978 DONCHIAN-OC).
-- Ставим 1000000 только если ОБА баланса пустые. Явные '0', PnL и real-счета
-- (баланс синхронизируется с брокера в 02) не трогаем. Повторный прогон безопасен.
UPDATE logic_params lp
SET param_value = '1000000',
    value_type = 'money',
    updated_at = CURRENT_TIMESTAMP
FROM logics l
LEFT JOIN accounts a ON a.id = l.account_id
WHERE lp.logic_id = l.id
  AND lower(COALESCE(a.account_type, 'fake')) = 'fake'
  AND lp.param_key IN ('initial_balance', 'current_balance')
  AND btrim(COALESCE(lp.param_value, '')) = ''
  AND NOT EXISTS (
      SELECT 1
      FROM logic_params other
      WHERE other.logic_id = l.id
        AND other.param_key <> lp.param_key
        AND other.param_key IN ('initial_balance', 'current_balance')
        AND btrim(COALESCE(other.param_value, '')) <> ''
  );

-- Демо SMA: параметры в logic_params
INSERT INTO logic_params (logic_id, param_key, param_value, value_type)
SELECT l.id, v.param_key, v.param_value, v.value_type
FROM logics l
CROSS JOIN (VALUES
    ('timeframe', 'M15', 'text'),
    ('position_size_pct', '10', 'number'),
    ('max_open_positions', '3', 'integer'),
    ('initial_balance', '1000000', 'money'),
    ('current_balance', '1000000', 'money'),
    ('commission_pct', '0.03', 'number'),
    ('cost_method', 'FIFO', 'text'),
    ('stop_loss_timeframe', 'M5', 'text'),
    ('base_annual_rate_pct', '20', 'number'),
    ('rating_lookback_days', '7', 'integer')
) AS v(param_key, param_value, value_type)
WHERE l.name = 'SMA Price Cross Demo'
ON CONFLICT (logic_id, param_key) DO NOTHING;

CREATE TABLE IF NOT EXISTS sides (
    id SERIAL PRIMARY KEY,
    name VARCHAR(20) NOT NULL UNIQUE
);
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE sides ADD COLUMN IF NOT EXISTS name VARCHAR(20);

-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.




INSERT INTO sides (name) VALUES ('Open'), ('Close') ON CONFLICT (name) DO NOTHING;

CREATE TABLE IF NOT EXISTS actions (
    id SERIAL PRIMARY KEY,
    name VARCHAR(20) NOT NULL UNIQUE
);
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE actions ADD COLUMN IF NOT EXISTS name VARCHAR(20);

-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.




INSERT INTO actions (name) VALUES ('Long'), ('Short') ON CONFLICT (name) DO NOTHING;

-- v39: устаревшая logics_detail удалена (заменена logic_indicator_signals)
DROP TABLE IF EXISTS logics_detail;

-- Сигналы индикаторов, привязанные к торговой логике
CREATE TABLE IF NOT EXISTS logic_indicator_signals (
    id SERIAL PRIMARY KEY,
    logic_id INTEGER NOT NULL REFERENCES logics(id) ON DELETE CASCADE,
    indicator_id INTEGER NOT NULL REFERENCES indicators(id) ON DELETE RESTRICT,
    position_event VARCHAR(10) NOT NULL DEFAULT 'open' CHECK (position_event IN ('open', 'close')),
    position_side VARCHAR(10) NOT NULL DEFAULT 'long' CHECK (position_side IN ('long', 'short')),
    -- OR-группа: сигналы внутри группы объединяются через AND, группы — через OR.
    -- 0 — историческое поведение (одна AND-группа на событие/сторону).
    signal_group INTEGER NOT NULL DEFAULT 0 CHECK (signal_group >= 0),
    signal_kind VARCHAR(10) NOT NULL CHECK (signal_kind IN ('trend', 'counter')),
    signal_acts_on VARCHAR(20) NOT NULL DEFAULT 'security'
        CHECK (signal_acts_on IN ('security', 'base_asset', 'contango', 'portfolio')),
    -- #972: секунды подтверждения типа сигнала (0 = не подтверждать; 10/20/30/40/50/60/120)
    signal_confirm_sec INTEGER NOT NULL DEFAULT 0 CHECK (signal_confirm_sec >= 0),
    formula TEXT NOT NULL,
    rating INTEGER NOT NULL DEFAULT 0,
    rating_test INTEGER NOT NULL DEFAULT 0,
    display_order INTEGER NOT NULL DEFAULT 0,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
    -- v65 (#831): UNIQUE (logic_id, indicator_id, position_event, position_side,
    -- signal_kind, signal_acts_on) убран — одинаковых сигналов может быть сколько угодно.
);
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE logic_indicator_signals ADD COLUMN IF NOT EXISTS logic_id INTEGER REFERENCES logics(id) ON DELETE CASCADE;
ALTER TABLE logic_indicator_signals ADD COLUMN IF NOT EXISTS indicator_id INTEGER REFERENCES indicators(id) ON DELETE RESTRICT;
ALTER TABLE logic_indicator_signals ADD COLUMN IF NOT EXISTS position_event VARCHAR(10) NOT NULL DEFAULT 'open' CHECK (position_event IN ('open', 'close'));
ALTER TABLE logic_indicator_signals ADD COLUMN IF NOT EXISTS position_side VARCHAR(10) NOT NULL DEFAULT 'long' CHECK (position_side IN ('long', 'short'));
ALTER TABLE logic_indicator_signals ADD COLUMN IF NOT EXISTS signal_group INTEGER NOT NULL DEFAULT 0 CHECK (signal_group >= 0);
ALTER TABLE logic_indicator_signals ADD COLUMN IF NOT EXISTS signal_kind VARCHAR(10) CHECK (signal_kind IN ('trend', 'counter'));
ALTER TABLE logic_indicator_signals ADD COLUMN IF NOT EXISTS signal_acts_on VARCHAR(20) NOT NULL DEFAULT 'security';
ALTER TABLE logic_indicator_signals ADD COLUMN IF NOT EXISTS signal_confirm_sec INTEGER NOT NULL DEFAULT 0;
ALTER TABLE logic_indicator_signals ADD COLUMN IF NOT EXISTS formula TEXT;
ALTER TABLE logic_indicator_signals ADD COLUMN IF NOT EXISTS rating INTEGER NOT NULL DEFAULT 0;
ALTER TABLE logic_indicator_signals ADD COLUMN IF NOT EXISTS rating_test INTEGER NOT NULL DEFAULT 0;
ALTER TABLE logic_indicator_signals ADD COLUMN IF NOT EXISTS display_order INTEGER NOT NULL DEFAULT 0;
ALTER TABLE logic_indicator_signals ADD COLUMN IF NOT EXISTS is_active BOOLEAN NOT NULL DEFAULT TRUE;
ALTER TABLE logic_indicator_signals ADD COLUMN IF NOT EXISTS created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP;
CREATE INDEX IF NOT EXISTS idx_logic_indicator_signals_or_group
    ON logic_indicator_signals(logic_id, position_event, position_side, signal_group, display_order);

UPDATE logic_indicator_signals
SET signal_acts_on = 'security'
WHERE signal_acts_on IS NULL OR btrim(signal_acts_on) = '';

ALTER TABLE logic_indicator_signals DROP CONSTRAINT IF EXISTS logic_indicator_signals_signal_acts_on_check;
DO $$
BEGIN
    ALTER TABLE logic_indicator_signals ADD CONSTRAINT logic_indicator_signals_signal_acts_on_check
        CHECK (signal_acts_on IN ('security', 'base_asset', 'contango', 'portfolio'));
EXCEPTION
    WHEN duplicate_object THEN NULL;
END $$;

-- Синтетические бумаги для signal_acts_on=contango (ряд цен = фьючерс − базовый актив)
CREATE TABLE IF NOT EXISTS contango_securities (
    id SERIAL PRIMARY KEY,
    future_security_id INTEGER NOT NULL REFERENCES securities(id) ON DELETE CASCADE,
    underlying_security_id INTEGER NOT NULL REFERENCES securities(id) ON DELETE CASCADE,
    synthetic_security_id INTEGER NOT NULL REFERENCES securities(id) ON DELETE CASCADE,
    UNIQUE (future_security_id),
    UNIQUE (synthetic_security_id)
);
CREATE INDEX IF NOT EXISTS idx_contango_securities_und
    ON contango_securities(underlying_security_id);
COMMENT ON TABLE contango_securities IS
'Синтетическая бумага контанго: prices = OHLC(fut) − OHLC(und); для signal_acts_on=contango';

-- #972: отложенные подтверждения сигналов логик (подождать N секунд и проверить направление цены).
-- Группа сигналов (position_event × position_side) с signal_confirm_sec>0 не исполняется сразу:
-- записывается сюда, а logic_signal_confirm_finalize() после deadline сравнивает свежую цену
-- с fire_price по expected_dir и только при подтверждении повторно прогоняет группу на баре bar_dt.
CREATE TABLE IF NOT EXISTS logic_signal_confirm_pending (
    id BIGSERIAL PRIMARY KEY,
    logic_id INTEGER NOT NULL REFERENCES logics(id) ON DELETE CASCADE,
    security_id INTEGER NOT NULL REFERENCES securities(id) ON DELETE CASCADE,
    timeframe_id INTEGER NOT NULL REFERENCES timeframes(id) ON DELETE CASCADE,
    bar_dt TIMESTAMP NOT NULL,
    position_event VARCHAR(10) NOT NULL DEFAULT 'open',
    position_side VARCHAR(10) NOT NULL DEFAULT 'long',
    signal_group INTEGER NOT NULL DEFAULT 0,
    signal_kind VARCHAR(10) NOT NULL DEFAULT 'trend',
    formula TEXT NOT NULL DEFAULT '',
    fire_price NUMERIC NOT NULL,
    expected_dir VARCHAR(10) NOT NULL CHECK (expected_dir IN ('up', 'down')),
    confirm_sec INTEGER NOT NULL DEFAULT 0,
    deadline TIMESTAMP NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'confirmed', 'failed')),
    check_price NUMERIC,
    note TEXT,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    confirmed_at TIMESTAMP,
    UNIQUE (logic_id, security_id, timeframe_id, bar_dt, position_event, position_side, signal_group)
);
CREATE INDEX IF NOT EXISTS idx_signal_confirm_pending_due
    ON logic_signal_confirm_pending(status, deadline)
    WHERE status = 'pending';

-- Upgrade existing DBs: pending-подтверждение теперь различает OR-группы.
ALTER TABLE logic_signal_confirm_pending ADD COLUMN IF NOT EXISTS signal_group INTEGER NOT NULL DEFAULT 0;
DO $$
DECLARE
    v_conname TEXT;
BEGIN
    SELECT conname INTO v_conname
    FROM pg_constraint
    WHERE conrelid = 'logic_signal_confirm_pending'::regclass
      AND contype = 'u'
      AND pg_get_constraintdef(oid) NOT LIKE '%signal_group%'
    LIMIT 1;
    IF v_conname IS NOT NULL THEN
        EXECUTE format('ALTER TABLE logic_signal_confirm_pending DROP CONSTRAINT %I', v_conname);
    END IF;
END $$;
CREATE UNIQUE INDEX IF NOT EXISTS ux_logic_signal_confirm_pending_group
    ON logic_signal_confirm_pending(logic_id, security_id, timeframe_id, bar_dt,
                                    position_event, position_side, signal_group);

COMMENT ON TABLE logic_signal_confirm_pending IS
'Отложенные подтверждения сигналов логик (#972): группа (position_event × position_side) '
'с signal_confirm_sec>0 ждёт deadline, logic_signal_confirm_finalize() сверяет свежую цену '
'с fire_price по expected_dir и при подтверждении повторно прогоняет группу на баре bar_dt';

-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.




-- Рейтинг может быть отрицательным (успех +1 / неуспех −1 по следующей свече)
ALTER TABLE logic_indicator_signals DROP CONSTRAINT IF EXISTS logic_indicator_signals_rating_check;
ALTER TABLE logic_indicator_signals DROP CONSTRAINT IF EXISTS logic_indicator_signals_rating_test_check;
UPDATE logic_indicator_signals SET rating = 0 WHERE rating IS NULL;
UPDATE logic_indicator_signals SET rating_test = 0 WHERE rating_test IS NULL;

-- Миграция v18 → v19: position_side (long | short)

-- Миграция v38: position_event (open | close) — явно открытие/закрытие

DO $$
BEGIN
    ALTER TABLE logic_indicator_signals ADD CONSTRAINT logic_indicator_signals_position_side_check
        CHECK (position_side IN ('long', 'short'));
EXCEPTION
    WHEN duplicate_object THEN NULL;
END $$;

DO $$
BEGIN
    ALTER TABLE logic_indicator_signals ADD CONSTRAINT logic_indicator_signals_position_event_check
        CHECK (position_event IN ('open', 'close'));
EXCEPTION
    WHEN duplicate_object THEN NULL;
END $$;

UPDATE logic_indicator_signals SET position_side = 'long' WHERE position_side IS NULL OR position_side = '';

-- Backfill v38 один раз: если ещё нет ни одного close — старая модель (counter = закрытие)
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM logic_indicator_signals WHERE position_event = 'close' LIMIT 1
    ) THEN
        RETURN;
    END IF;
    UPDATE logic_indicator_signals
    SET position_event = CASE WHEN signal_kind = 'counter' THEN 'close' ELSE 'open' END;
END $$;

ALTER TABLE logic_indicator_signals DROP CONSTRAINT IF EXISTS logic_indicator_signals_logic_id_indicator_id_signal_kind_key;
ALTER TABLE logic_indicator_signals DROP CONSTRAINT IF EXISTS logic_indicator_signals_logic_id_indicator_id_position_side_signal_kind_key;
ALTER TABLE logic_indicator_signals DROP CONSTRAINT IF EXISTS logic_indicator_signals_logic_id_indicator_id_position_event_position_side_signal_kind_key;
ALTER TABLE logic_indicator_signals DROP CONSTRAINT IF EXISTS logic_indicator_signals_logic_id_indicator_id_position_event_position_side_signal_kind_signal_acts_on_key;

-- v65 (#831): одинаковые сигналы разрешены — снять ВСЕ unique-индексы/ограничения
-- (кроме PK) с logic_indicator_signals, как бы они ни назывались в старых БД.
-- Сначала снимаем UNIQUE-constraints, которые опираются на эти индексы (иначе DROP INDEX падает).
DO $$
DECLARE
    r RECORD;
BEGIN
    FOR r IN
        SELECT con.conname AS constraint_name
        FROM pg_constraint con
        JOIN pg_class t ON t.oid = con.conrelid
        JOIN pg_namespace n ON n.oid = t.relnamespace
        WHERE t.relname = 'logic_indicator_signals'
          AND con.contype = 'u'
          AND n.nspname = current_schema()
    LOOP
        EXECUTE format('ALTER TABLE logic_indicator_signals DROP CONSTRAINT IF EXISTS %I', r.constraint_name);
    END LOOP;

    FOR r IN
        SELECT i.relname AS indexname
        FROM pg_index x
        JOIN pg_class i ON i.oid = x.indexrelid
        JOIN pg_class t ON t.oid = x.indrelid
        JOIN pg_namespace n ON n.oid = t.relnamespace
        WHERE t.relname = 'logic_indicator_signals'
          AND x.indisunique
          AND NOT x.indisprimary
          AND n.nspname = current_schema()
    LOOP
        EXECUTE format('DROP INDEX IF EXISTS %I', r.indexname);
    END LOOP;
END $$;

DROP INDEX IF EXISTS logic_indicator_signals_logic_id_indicator_id_signal_kind_key;
DROP INDEX IF EXISTS idx_logic_indicator_signals_unique;

CREATE INDEX IF NOT EXISTS idx_logic_indicator_signals_group
    ON logic_indicator_signals (logic_id, indicator_id, position_event, position_side, signal_kind, signal_acts_on);

CREATE INDEX IF NOT EXISTS idx_logic_indicator_signals_logic_id
    ON logic_indicator_signals(logic_id);
CREATE INDEX IF NOT EXISTS idx_logic_indicator_signals_indicator_id
    ON logic_indicator_signals(indicator_id);

COMMENT ON TABLE logic_indicator_signals IS
'Сигналы индикаторов для logics: position_event open|close, сторона long|short, тип trend|counter, '
'signal_acts_on security|base_asset|contango. '
'Внутри signal_group активные сигналы той же стороны и open/close объединяются через AND; '
'группы с разным signal_group — через OR (signal_group=0 — историческая одна AND-группа).';
COMMENT ON COLUMN logic_indicator_signals.position_event IS 'open | close — открытие или закрытие позиции';
COMMENT ON COLUMN logic_indicator_signals.position_side IS 'long | short — сторона позиции сигнала';
COMMENT ON COLUMN logic_indicator_signals.signal_group IS
'OR-группа: одинаковые (logic_id, position_event, position_side, signal_group) — AND; разные signal_group — OR';
COMMENT ON COLUMN logic_indicator_signals.signal_kind IS 'trend | counter';
COMMENT ON COLUMN logic_indicator_signals.signal_acts_on IS
'security — торгуемая бумага; base_asset — базовый актив; contango — ряд (фьючерс − база) как цены для индикатора';
COMMENT ON COLUMN logic_indicator_signals.formula IS
'Редактируемая формула: @RSI(period=14,series=VALUE) VALUE > 50';
COMMENT ON COLUMN logic_indicator_signals.rating IS
'Боевой рейтинг сигнала на логике (может быть <0): сработал → pending; на следующей свече '
'ход → % годовых vs base_annual_rate_pct → +1/−1. Не рейтинг индикатора из справочника.';
COMMENT ON COLUMN logic_indicator_signals.rating_test IS
'Тестовый рейтинг сигнала (is_test), сумма по бумагам; не смешивается с rating.';

-- Ожидание проверки рейтинга сигнала: сработал на баре → на следующей свече TF оцениваем ход цены
CREATE TABLE IF NOT EXISTS logic_signal_rating_pending (
    id BIGSERIAL PRIMARY KEY,
    signal_id INTEGER NOT NULL REFERENCES logic_indicator_signals(id) ON DELETE CASCADE,
    logic_id INTEGER NOT NULL REFERENCES logics(id) ON DELETE CASCADE,
    security_id INTEGER NOT NULL REFERENCES securities(id) ON DELETE CASCADE,
    timeframe_id INTEGER NOT NULL REFERENCES timeframes(id) ON DELETE RESTRICT,
    bar_dt TIMESTAMP NOT NULL,
    price NUMERIC(18, 6) NOT NULL CHECK (price > 0),
    position_side VARCHAR(10) NOT NULL CHECK (position_side IN ('long', 'short')),
    signal_kind VARCHAR(10) NOT NULL CHECK (signal_kind IN ('trend', 'counter')),
    is_test BOOLEAN NOT NULL DEFAULT FALSE,
    run_id BIGINT,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE logic_signal_rating_pending ADD COLUMN IF NOT EXISTS signal_id INTEGER REFERENCES logic_indicator_signals(id) ON DELETE CASCADE;
ALTER TABLE logic_signal_rating_pending ADD COLUMN IF NOT EXISTS logic_id INTEGER REFERENCES logics(id) ON DELETE CASCADE;
ALTER TABLE logic_signal_rating_pending ADD COLUMN IF NOT EXISTS security_id INTEGER REFERENCES securities(id) ON DELETE CASCADE;
ALTER TABLE logic_signal_rating_pending ADD COLUMN IF NOT EXISTS timeframe_id INTEGER REFERENCES timeframes(id) ON DELETE RESTRICT;
ALTER TABLE logic_signal_rating_pending ADD COLUMN IF NOT EXISTS bar_dt TIMESTAMP;
ALTER TABLE logic_signal_rating_pending ADD COLUMN IF NOT EXISTS price NUMERIC(18, 6) CHECK (price > 0);
ALTER TABLE logic_signal_rating_pending ADD COLUMN IF NOT EXISTS position_side VARCHAR(10) CHECK (position_side IN ('long', 'short'));
ALTER TABLE logic_signal_rating_pending ADD COLUMN IF NOT EXISTS signal_kind VARCHAR(10) CHECK (signal_kind IN ('trend', 'counter'));
ALTER TABLE logic_signal_rating_pending ADD COLUMN IF NOT EXISTS is_test BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE logic_signal_rating_pending ADD COLUMN IF NOT EXISTS run_id BIGINT;
ALTER TABLE logic_signal_rating_pending ADD COLUMN IF NOT EXISTS created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP;

-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.





ALTER TABLE logic_signal_rating_pending
    DROP CONSTRAINT IF EXISTS logic_signal_rating_pending_signal_id_security_id_bar_dt_key;
DROP INDEX IF EXISTS logic_signal_rating_pending_signal_id_security_id_bar_dt_key;
CREATE UNIQUE INDEX IF NOT EXISTS idx_logic_signal_rating_pending_uniq
    ON logic_signal_rating_pending (signal_id, security_id, bar_dt, is_test);

CREATE INDEX IF NOT EXISTS idx_logic_signal_rating_pending_logic
    ON logic_signal_rating_pending(logic_id, timeframe_id, is_test);

COMMENT ON TABLE logic_signal_rating_pending IS
'Срабатывания сигналов логики, ожидающие проверки на следующей свече TF; is_test отделяет тест от боя.';

-- История рейтинга для графиков (шаг на каждом resolve)
CREATE TABLE IF NOT EXISTS logic_signal_rating_history (
    id BIGSERIAL PRIMARY KEY,
    signal_id INTEGER NOT NULL REFERENCES logic_indicator_signals(id) ON DELETE CASCADE,
    logic_id INTEGER NOT NULL REFERENCES logics(id) ON DELETE CASCADE,
    security_id INTEGER REFERENCES securities(id) ON DELETE SET NULL,
    run_id BIGINT,
    bar_dt TIMESTAMP NOT NULL,
    rating INTEGER NOT NULL,
    delta SMALLINT NOT NULL CHECK (delta IN (-1, 1)),
    is_test BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE logic_signal_rating_history ADD COLUMN IF NOT EXISTS signal_id INTEGER REFERENCES logic_indicator_signals(id) ON DELETE CASCADE;
ALTER TABLE logic_signal_rating_history ADD COLUMN IF NOT EXISTS logic_id INTEGER REFERENCES logics(id) ON DELETE CASCADE;
ALTER TABLE logic_signal_rating_history ADD COLUMN IF NOT EXISTS security_id INTEGER REFERENCES securities(id) ON DELETE SET NULL;
ALTER TABLE logic_signal_rating_history ADD COLUMN IF NOT EXISTS run_id BIGINT;
ALTER TABLE logic_signal_rating_history ADD COLUMN IF NOT EXISTS bar_dt TIMESTAMP;
ALTER TABLE logic_signal_rating_history ADD COLUMN IF NOT EXISTS rating INTEGER;
ALTER TABLE logic_signal_rating_history ADD COLUMN IF NOT EXISTS delta SMALLINT CHECK (delta IN (-1, 1));
ALTER TABLE logic_signal_rating_history ADD COLUMN IF NOT EXISTS is_test BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE logic_signal_rating_history ADD COLUMN IF NOT EXISTS created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP;

-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.




ALTER TABLE logic_signal_rating_history DROP CONSTRAINT IF EXISTS logic_signal_rating_history_rating_check;

CREATE INDEX IF NOT EXISTS idx_logic_signal_rating_history_signal
    ON logic_signal_rating_history (signal_id, is_test, bar_dt);
CREATE INDEX IF NOT EXISTS idx_logic_signal_rating_history_run
    ON logic_signal_rating_history (run_id, signal_id, bar_dt)
    WHERE run_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_logic_signal_rating_history_logic_test
    ON logic_signal_rating_history (logic_id, is_test, bar_dt);
CREATE INDEX IF NOT EXISTS idx_logic_signal_rating_history_sec
    ON logic_signal_rating_history (logic_id, security_id, is_test, signal_id, bar_dt);

COMMENT ON TABLE logic_signal_rating_history IS
'Рейтинг сигнала на бумаге во времени: rating — кумулятив по (signal×security), delta ±1 после проверки следующей свечи';

-- Стоп-лосс и тейк-профит по торговой логике
CREATE TABLE IF NOT EXISTS logic_stops (
    id SERIAL PRIMARY KEY,
    logic_id INTEGER NOT NULL REFERENCES logics(id) ON DELETE CASCADE,
    rule_kind VARCHAR(20) NOT NULL CHECK (rule_kind IN ('stop_loss', 'take_profit')),
    scope_type VARCHAR(40) NOT NULL CHECK (scope_type IN (
        'security', 'security_resume', 'security_inversion', 'portfolio', 'portfolio_resume',
        'portfolio_ltp_renew', 'security_ltp_renew'
    )),
    value NUMERIC(18, 6) NOT NULL CHECK (value > 0),
    value_unit VARCHAR(10) NOT NULL CHECK (value_unit IN ('percent', 'atr')),
    display_order INTEGER NOT NULL DEFAULT 0,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE logic_stops ADD COLUMN IF NOT EXISTS logic_id INTEGER REFERENCES logics(id) ON DELETE CASCADE;
ALTER TABLE logic_stops ADD COLUMN IF NOT EXISTS rule_kind VARCHAR(20) CHECK (rule_kind IN ('stop_loss', 'take_profit'));
ALTER TABLE logic_stops ADD COLUMN IF NOT EXISTS scope_type VARCHAR(40);
ALTER TABLE logic_stops ADD COLUMN IF NOT EXISTS value NUMERIC(18, 6) CHECK (value > 0);
ALTER TABLE logic_stops ADD COLUMN IF NOT EXISTS value_unit VARCHAR(10) CHECK (value_unit IN ('percent', 'atr'));
ALTER TABLE logic_stops ADD COLUMN IF NOT EXISTS inversion_value NUMERIC(18, 6);
ALTER TABLE logic_stops ADD COLUMN IF NOT EXISTS display_order INTEGER NOT NULL DEFAULT 0;
ALTER TABLE logic_stops ADD COLUMN IF NOT EXISTS is_active BOOLEAN NOT NULL DEFAULT TRUE;
ALTER TABLE logic_stops ADD COLUMN IF NOT EXISTS created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP;

-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.




CREATE INDEX IF NOT EXISTS idx_logic_stops_logic_id ON logic_stops(logic_id);
CREATE INDEX IF NOT EXISTS idx_logic_stops_rule_kind ON logic_stops(logic_id, rule_kind);

COMMENT ON TABLE logic_stops IS
'Стоп-лосс и тейк-профит для logics: security (по бумаге) или portfolio (портфель логики)';

-- #1041: аудит изменений стопов/ТП — видно, кто и когда сменил тип/значение.
CREATE TABLE IF NOT EXISTS logic_stops_audit (
    id BIGSERIAL PRIMARY KEY,
    stop_id BIGINT,
    logic_id INTEGER,
    action TEXT NOT NULL,
    old_scope TEXT,
    new_scope TEXT,
    old_value NUMERIC,
    new_value NUMERIC,
    old_active BOOLEAN,
    new_active BOOLEAN,
    changed_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_logic_stops_audit_logic
    ON logic_stops_audit(logic_id, changed_at DESC);

CREATE OR REPLACE FUNCTION logic_stops_audit_trg() RETURNS TRIGGER
LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO logic_stops_audit
            (stop_id, logic_id, action, new_scope, new_value, new_active)
        VALUES (NEW.id, NEW.logic_id, 'insert', NEW.scope_type, NEW.value, NEW.is_active);
        RETURN NEW;
    ELSIF TG_OP = 'UPDATE' THEN
        IF NEW.scope_type IS DISTINCT FROM OLD.scope_type
           OR NEW.value IS DISTINCT FROM OLD.value
           OR NEW.is_active IS DISTINCT FROM OLD.is_active THEN
            INSERT INTO logic_stops_audit
                (stop_id, logic_id, action, old_scope, new_scope, old_value,
                 new_value, old_active, new_active)
            VALUES (NEW.id, NEW.logic_id, 'update', OLD.scope_type, NEW.scope_type,
                    OLD.value, NEW.value, OLD.is_active, NEW.is_active);
        END IF;
        RETURN NEW;
    ELSE
        INSERT INTO logic_stops_audit
            (stop_id, logic_id, action, old_scope, old_value, old_active)
        VALUES (OLD.id, OLD.logic_id, 'delete', OLD.scope_type, OLD.value, OLD.is_active);
        RETURN OLD;
    END IF;
END;
$$;

DROP TRIGGER IF EXISTS logic_stops_audit_ins ON logic_stops;
DROP TRIGGER IF EXISTS logic_stops_audit_upd ON logic_stops;
DROP TRIGGER IF EXISTS logic_stops_audit_del ON logic_stops;
CREATE TRIGGER logic_stops_audit_ins AFTER INSERT ON logic_stops
    FOR EACH ROW EXECUTE FUNCTION logic_stops_audit_trg();
CREATE TRIGGER logic_stops_audit_upd AFTER UPDATE ON logic_stops
    FOR EACH ROW EXECUTE FUNCTION logic_stops_audit_trg();
CREATE TRIGGER logic_stops_audit_del AFTER DELETE ON logic_stops
    FOR EACH ROW EXECUTE FUNCTION logic_stops_audit_trg();

-- #1046: запрет на переписывание типа TP «по бумаге» → портфельный без
-- явного разрешения (set_config('app.allow_tp_scope_change','1')).
CREATE OR REPLACE FUNCTION logic_stops_scope_guard_trg() RETURNS TRIGGER
LANGUAGE plpgsql AS $$
BEGIN
    IF OLD.rule_kind = 'take_profit'
       AND NEW.scope_type IS DISTINCT FROM OLD.scope_type
       AND NEW.scope_type = 'portfolio_ltp_renew'
       AND current_setting('app.allow_tp_scope_change', true) IS DISTINCT FROM '1'
    THEN
        RAISE EXCEPTION 'TP scope portfolio_ltp_renew требует подтверждения';
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS logic_stops_scope_guard_upd ON logic_stops;
CREATE TRIGGER logic_stops_scope_guard_upd BEFORE UPDATE ON logic_stops
    FOR EACH ROW EXECUTE FUNCTION logic_stops_scope_guard_trg();
COMMENT ON COLUMN logic_stops.rule_kind IS 'stop_loss | take_profit';
COMMENT ON COLUMN logic_stops.scope_type IS
'stop_loss: security|security_resume|security_inversion|portfolio|portfolio_resume; take_profit: security|portfolio|portfolio_ltp_renew';

-- v48: portfolio_ltp_renew (replaces security_ltp_renew)
ALTER TABLE logic_stops ALTER COLUMN scope_type TYPE VARCHAR(40);
ALTER TABLE logic_stops DROP CONSTRAINT IF EXISTS logic_stops_scope_type_check;
DO $mlt$
BEGIN
    ALTER TABLE logic_stops ADD CONSTRAINT logic_stops_scope_type_check
        CHECK (scope_type IN (
            'security', 'security_resume', 'security_inversion', 'portfolio', 'portfolio_resume',
            'portfolio_ltp_renew', 'security_ltp_renew'
        ));
EXCEPTION
    WHEN duplicate_object THEN NULL;
END $mlt$;

UPDATE logic_stops
SET scope_type = 'portfolio_ltp_renew'
WHERE scope_type = 'security_ltp_renew';

UPDATE logic_stops
SET scope_type = 'security'
WHERE rule_kind = 'take_profit'
  AND scope_type IN ('security_resume', 'security_inversion', 'portfolio_resume');

DO $mlt$
BEGIN
    ALTER TABLE logic_stops DROP CONSTRAINT IF EXISTS logic_stops_tp_scope_check;
    ALTER TABLE logic_stops ADD CONSTRAINT logic_stops_tp_scope_check
        CHECK (
            rule_kind = 'stop_loss'
            OR scope_type IN ('security', 'portfolio', 'portfolio_ltp_renew')
        );
EXCEPTION
    WHEN duplicate_object THEN NULL;
END $mlt$;

-- Drop legacy name from scope check after migrate
ALTER TABLE logic_stops DROP CONSTRAINT IF EXISTS logic_stops_scope_type_check;
DO $mlt$
BEGIN
    ALTER TABLE logic_stops ADD CONSTRAINT logic_stops_scope_type_check
        CHECK (scope_type IN (
            'security', 'security_resume', 'security_inversion', 'portfolio', 'portfolio_resume',
            'portfolio_ltp_renew'
        ));
EXCEPTION
    WHEN duplicate_object THEN NULL;
END $mlt$;

COMMENT ON COLUMN logic_stops.value_unit IS 'percent | atr';
COMMENT ON COLUMN logic_stops.inversion_value IS
'Устарело (2026-07-28): security_inversion использует только value (%). Колонка оставлена для совместимости; всегда NULL.';

-- Неторговые интервалы логики (MSK): сделки в эти окна не открываются при use_non_trading_periods
CREATE TABLE IF NOT EXISTS logic_non_trading_intervals (
    id SERIAL PRIMARY KEY,
    logic_id INTEGER NOT NULL REFERENCES logics(id) ON DELETE CASCADE,
    day_of_week SMALLINT NOT NULL CHECK (day_of_week BETWEEN 1 AND 7),
    time_from TIME NOT NULL,
    time_to TIME NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    display_order INTEGER NOT NULL DEFAULT 0,
    note TEXT,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CHECK (time_from <= time_to)
);
ALTER TABLE logic_non_trading_intervals ADD COLUMN IF NOT EXISTS logic_id INTEGER REFERENCES logics(id) ON DELETE CASCADE;
ALTER TABLE logic_non_trading_intervals ADD COLUMN IF NOT EXISTS day_of_week SMALLINT;
ALTER TABLE logic_non_trading_intervals ADD COLUMN IF NOT EXISTS time_from TIME;
ALTER TABLE logic_non_trading_intervals ADD COLUMN IF NOT EXISTS time_to TIME;
ALTER TABLE logic_non_trading_intervals ADD COLUMN IF NOT EXISTS is_active BOOLEAN NOT NULL DEFAULT TRUE;
ALTER TABLE logic_non_trading_intervals ADD COLUMN IF NOT EXISTS display_order INTEGER NOT NULL DEFAULT 0;
ALTER TABLE logic_non_trading_intervals ADD COLUMN IF NOT EXISTS note TEXT;
ALTER TABLE logic_non_trading_intervals ADD COLUMN IF NOT EXISTS created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP;

CREATE INDEX IF NOT EXISTS idx_logic_non_trading_logic_id
    ON logic_non_trading_intervals(logic_id);

COMMENT ON TABLE logic_non_trading_intervals IS
'Неторговые окна логики (день недели ISO 1=Пн…7=Вс + интервал времени MSK)';
COMMENT ON COLUMN logic_non_trading_intervals.day_of_week IS '1=понедельник … 7=воскресенье (ISO)';

-- Ценные бумаги, привязанные к торговой логике (портфель логики)
CREATE TABLE IF NOT EXISTS logic_securities (
    id SERIAL PRIMARY KEY,
    logic_id INTEGER NOT NULL REFERENCES logics(id) ON DELETE CASCADE,
    security_id INTEGER NOT NULL REFERENCES securities(id) ON DELETE RESTRICT,
    display_order INTEGER NOT NULL DEFAULT 0,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    real_trading_paused BOOLEAN NOT NULL DEFAULT FALSE,
    real_trading_paused_long BOOLEAN NOT NULL DEFAULT FALSE,
    real_trading_paused_short BOOLEAN NOT NULL DEFAULT FALSE,
    real_trading_inverted BOOLEAN NOT NULL DEFAULT FALSE,
    stop_resume_equity NUMERIC(20, 6),
    stop_resume_baseline NUMERIC(20, 6),
    stop_resume_triggered_at TIMESTAMP,
    stop_resume_equity_long NUMERIC(20, 6),
    stop_resume_baseline_long NUMERIC(20, 6),
    stop_resume_triggered_at_long TIMESTAMP,
    stop_resume_equity_short NUMERIC(20, 6),
    stop_resume_baseline_short NUMERIC(20, 6),
    stop_resume_triggered_at_short TIMESTAMP,
    stop_resume_hwm_long NUMERIC(20, 6),
    stop_resume_hwm_short NUMERIC(20, 6),
    linear_tp_armed BOOLEAN NOT NULL DEFAULT FALSE,
    linear_tp_last_price NUMERIC(18, 6),
    linear_tp_arm_bar_dt TIMESTAMP,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (logic_id, security_id)
);
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE logic_securities ADD COLUMN IF NOT EXISTS logic_id INTEGER REFERENCES logics(id) ON DELETE CASCADE;
ALTER TABLE logic_securities ADD COLUMN IF NOT EXISTS security_id INTEGER REFERENCES securities(id) ON DELETE RESTRICT;
ALTER TABLE logic_securities ADD COLUMN IF NOT EXISTS display_order INTEGER NOT NULL DEFAULT 0;
ALTER TABLE logic_securities ADD COLUMN IF NOT EXISTS is_active BOOLEAN NOT NULL DEFAULT TRUE;
ALTER TABLE logic_securities ADD COLUMN IF NOT EXISTS real_trading_paused BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE logic_securities ADD COLUMN IF NOT EXISTS real_trading_paused_long BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE logic_securities ADD COLUMN IF NOT EXISTS real_trading_paused_short BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE logic_securities ADD COLUMN IF NOT EXISTS real_trading_inverted BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE logic_securities ADD COLUMN IF NOT EXISTS stop_resume_equity NUMERIC(20, 6);
ALTER TABLE logic_securities ADD COLUMN IF NOT EXISTS stop_resume_baseline NUMERIC(20, 6);
ALTER TABLE logic_securities ADD COLUMN IF NOT EXISTS stop_resume_triggered_at TIMESTAMP;
ALTER TABLE logic_securities ADD COLUMN IF NOT EXISTS stop_resume_equity_long NUMERIC(20, 6);
ALTER TABLE logic_securities ADD COLUMN IF NOT EXISTS stop_resume_baseline_long NUMERIC(20, 6);
ALTER TABLE logic_securities ADD COLUMN IF NOT EXISTS stop_resume_triggered_at_long TIMESTAMP;
ALTER TABLE logic_securities ADD COLUMN IF NOT EXISTS stop_resume_equity_short NUMERIC(20, 6);
ALTER TABLE logic_securities ADD COLUMN IF NOT EXISTS stop_resume_baseline_short NUMERIC(20, 6);
ALTER TABLE logic_securities ADD COLUMN IF NOT EXISTS stop_resume_triggered_at_short TIMESTAMP;
ALTER TABLE logic_securities ADD COLUMN IF NOT EXISTS stop_resume_hwm_long NUMERIC(20, 6);
ALTER TABLE logic_securities ADD COLUMN IF NOT EXISTS stop_resume_hwm_short NUMERIC(20, 6);
ALTER TABLE logic_securities ADD COLUMN IF NOT EXISTS linear_tp_armed BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE logic_securities ADD COLUMN IF NOT EXISTS linear_tp_last_price NUMERIC(18, 6);
ALTER TABLE logic_securities ADD COLUMN IF NOT EXISTS linear_tp_arm_bar_dt TIMESTAMP;
ALTER TABLE logic_securities ADD COLUMN IF NOT EXISTS created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP;

-- v48: migrate paper-level security_resume pause → both sides (once)
UPDATE logic_securities
SET
    real_trading_paused_long = TRUE,
    real_trading_paused_short = TRUE,
    stop_resume_equity_long = COALESCE(stop_resume_equity_long, stop_resume_equity),
    stop_resume_baseline_long = COALESCE(stop_resume_baseline_long, stop_resume_baseline),
    stop_resume_triggered_at_long = COALESCE(stop_resume_triggered_at_long, stop_resume_triggered_at),
    stop_resume_equity_short = COALESCE(stop_resume_equity_short, stop_resume_equity),
    stop_resume_baseline_short = COALESCE(stop_resume_baseline_short, stop_resume_baseline),
    stop_resume_triggered_at_short = COALESCE(stop_resume_triggered_at_short, stop_resume_triggered_at)
WHERE COALESCE(real_trading_paused, FALSE)
  AND NOT COALESCE(real_trading_paused_long, FALSE)
  AND NOT COALESCE(real_trading_paused_short, FALSE);

-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.




CREATE INDEX IF NOT EXISTS idx_logic_securities_logic_id ON logic_securities(logic_id);
CREATE INDEX IF NOT EXISTS idx_logic_securities_security_id ON logic_securities(security_id);

COMMENT ON TABLE logic_securities IS
'Портфель ценных бумаг торговой логики: одна строка — одна бумага в logics';
COMMENT ON COLUMN logic_securities.display_order IS 'Порядок отображения в UI';
COMMENT ON COLUMN logic_securities.real_trading_paused IS
'TRUE если пауза long и/или short (OR); теневой режим security_resume по сторонам — см. *_long/*_short';
COMMENT ON COLUMN logic_securities.real_trading_paused_long IS
'TRUE — реальная торговля Long по бумаге в тени после security_resume (Short может оставаться боевой)';
COMMENT ON COLUMN logic_securities.real_trading_paused_short IS
'TRUE — реальная торговля Short по бумаге в тени после security_resume (Long может оставаться боевой)';
COMMENT ON COLUMN logic_securities.real_trading_inverted IS
'TRUE — по этой бумаге включена локальная инверсия логики после security_inversion SL';
COMMENT ON COLUMN logic_securities.stop_resume_equity IS
'Устарело: цель resume по бумаге целиком; актуальные — stop_resume_equity_long/short';
COMMENT ON COLUMN logic_securities.stop_resume_baseline IS
'Устарело: база resume по бумаге; актуальные — stop_resume_baseline_long/short';
COMMENT ON COLUMN logic_securities.stop_resume_equity_long IS
'Цель возобновления реальной Long-торговли (track до SL по стороне)';
COMMENT ON COLUMN logic_securities.stop_resume_baseline_long IS
'Track Long сразу после SL (база для теневого восстановления)';
COMMENT ON COLUMN logic_securities.stop_resume_equity_short IS
'Цель возобновления реальной Short-торговли (track до SL по стороне)';
COMMENT ON COLUMN logic_securities.stop_resume_baseline_short IS
'Track Short сразу после SL (база для теневого восстановления)';
COMMENT ON COLUMN logic_securities.stop_resume_hwm_long IS
'High-water mark цели resume Long (resume_sl_no_reduce): не снижать ниже этого максимума';
COMMENT ON COLUMN logic_securities.stop_resume_hwm_short IS
'High-water mark цели resume Short (resume_sl_no_reduce)';
COMMENT ON COLUMN logic_securities.linear_tp_armed IS
'TRUE — линейный TP (security_ltp_renew) взведён: ждём снижения цены для продажи';
COMMENT ON COLUMN logic_securities.linear_tp_last_price IS
'Цена закрытия бара при взведении / последняя цена пока TP взведён (для детекта падения)';
COMMENT ON COLUMN logic_securities.linear_tp_arm_bar_dt IS
'Бар, на котором взвели линейный TP';


-- Демо (v40b): follow/breakout — SMA + подтверждение BB/STOCH на OPEN; CLOSE только по SMA
-- (mean-reversion BB/STOCH вместе с SMA в AND почти никогда не срабатывает)
-- Демо-сигналы: не удаляем при upgrade; вставка только если сигналов ещё нет

INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    -- Open long (AND follow): выше SMA + пробой верхней BB + импульс STOCH
    ('SMA',   'open',  'long',  'trend',   '@SMA(period=20,series=VALUE) pp > VALUE', 0),
    ('BB',    'open',  'long',  'trend',   '@BB(period=20,series=UPPER) pp > VALUE', 1),
    ('STOCH', 'open',  'long',  'trend',   '@STOCH(series=K) VALUE > 50', 2),
    -- Close long: только потеря тренда по SMA (без жёсткого AND по коридору)
    ('SMA',   'close', 'long',  'counter', '@SMA(period=20,series=VALUE) pp < VALUE', 3),
    -- Open short (AND follow): ниже SMA + пробой нижней BB + слабый STOCH
    ('SMA',   'open',  'short', 'trend',   '@SMA(period=20,series=VALUE) pp < VALUE', 4),
    ('BB',    'open',  'short', 'trend',   '@BB(period=20,series=LOWER) pp < VALUE', 5),
    ('STOCH', 'open',  'short', 'trend',   '@STOCH(series=K) VALUE < 50', 6),
    -- Close short: только SMA
    ('SMA',   'close', 'short', 'counter', '@SMA(period=20,series=VALUE) pp > VALUE', 7)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'SMA Price Cross Demo'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);
-- v65 (#831): ON CONFLICT (...) DO NOTHING убран вместе с unique-индексом;
-- идемпотентность seed держится на NOT EXISTS выше.

-- Все акции (stock) в портфель демо-логики (без дублей при нескольких prefix)
INSERT INTO logic_securities (logic_id, security_id, display_order)
SELECT l.id, q.security_id, ROW_NUMBER() OVER (ORDER BY q.sort_key) - 1
FROM logics l
CROSS JOIN LATERAL (
    SELECT DISTINCT ON (s.id)
        s.id AS security_id,
        COALESCE(sp.prefix, s.name) AS sort_key
    FROM securities s
    JOIN security_prefixes sp ON sp.security_id = s.id AND sp.instrument_market = 'stock'
    ORDER BY s.id, sp.prefix
) q
WHERE l.name = 'SMA Price Cross Demo'
ON CONFLICT (logic_id, security_id) DO NOTHING;

-- Стоп-лосс 1% security_resume; тейк 5% portfolio_ltp_renew (линейный TP с renew)
-- Демо-стопы: insert only if empty

INSERT INTO logic_stops (logic_id, rule_kind, scope_type, value, value_unit, display_order, is_active)
SELECT l.id, v.rule_kind, v.scope_type, v.value, v.value_unit, v.display_order, TRUE
FROM logics l
CROSS JOIN (VALUES
    ('stop_loss',   'security_resume', 1.0, 'percent', 0),
    ('take_profit', 'portfolio_ltp_renew', 5.0, 'percent', 1)
) AS v(rule_kind, scope_type, value, value_unit, display_order)
WHERE l.name = 'SMA Price Cross Demo'
  AND NOT EXISTS (SELECT 1 FROM logic_stops z WHERE z.logic_id = l.id);

-- =====================================================================
-- v41: классические стратегии (по мотивам OsEngine Robots / Custom)
-- Демо «SMA Price Cross Demo» выше не трогаем.
-- Все на FAKE-EFF-001, выключены, все акции, SL 1% security_resume / TP 5% portfolio_ltp_renew.
-- =====================================================================

INSERT INTO logics (name, account_id, is_enabled)
SELECT v.name, a.id, FALSE
FROM accounts a
JOIN brokers b ON b.id = a.broker_id
CROSS JOIN (VALUES
    ('RSI Mean Reversion'),
    ('Bollinger Bounce'),
    ('Bollinger Breakout'),
    ('MACD Zero Line'),
    ('Stochastic Levels'),
    ('EMA Price Cross'),
    ('Dual MA Trend'),
    ('SMA Stoch Pullback'),
    ('BB Stoch Bounce'),
    ('SMAT3 Trend')
) AS v(name)
WHERE b.code = 'T-BANK' AND a.account_code = 'FAKE-EFF-001'
ON CONFLICT (name) DO NOTHING;

-- Параметры как у демо (перекрывают пустые default_value из logic_param_defs)
INSERT INTO logic_params (logic_id, param_key, param_value, value_type)
SELECT l.id, v.param_key, v.param_value, v.value_type
FROM logics l
CROSS JOIN (VALUES
    ('timeframe', 'M15', 'text'),
    ('position_size_pct', '10', 'number'),
    ('max_open_positions', '3', 'integer'),
    ('initial_balance', '1000000', 'money'),
    ('current_balance', '1000000', 'money'),
    ('commission_pct', '0.03', 'number'),
    ('cost_method', 'FIFO', 'text'),
    ('stop_loss_timeframe', 'M5', 'text'),
    ('base_annual_rate_pct', '20', 'number'),
    ('rating_lookback_days', '7', 'integer')
) AS v(param_key, param_value, value_type)
WHERE l.name IN (
    'RSI Mean Reversion', 'Bollinger Bounce', 'Bollinger Breakout', 'MACD Zero Line',
    'Stochastic Levels', 'EMA Price Cross', 'Dual MA Trend', 'SMA Stoch Pullback',
    'BB Stoch Bounce', 'SMAT3 Trend'
)
ON CONFLICT (logic_id, param_key) DO NOTHING;

-- Дозаполнение любых отсутствующих ключей из справочника
INSERT INTO logic_params (logic_id, param_key, param_value, value_type)
SELECT l.id, d.param_key, d.default_value, d.value_type
FROM logics l
CROSS JOIN logic_param_defs d
WHERE l.name IN (
    'RSI Mean Reversion', 'Bollinger Bounce', 'Bollinger Breakout', 'MACD Zero Line',
    'Stochastic Levels', 'EMA Price Cross', 'Dual MA Trend', 'SMA Stoch Pullback',
    'BB Stoch Bounce', 'SMAT3 Trend'
)
ON CONFLICT (logic_id, param_key) DO NOTHING;

-- Сигналы seed: только если у логики ещё нет сигналов (не затираем копии и правки)

-- RSI Mean Reversion (OsEngine RsiTrade)
INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('RSI', 'open',  'long',  'counter', '@RSI(period=14,series=VALUE) VALUE < 30', 0),
    ('RSI', 'close', 'long',  'trend',   '@RSI(period=14,series=VALUE) VALUE > 50', 1),
    ('RSI', 'open',  'short', 'counter', '@RSI(period=14,series=VALUE) VALUE > 70', 2),
    ('RSI', 'close', 'short', 'trend',   '@RSI(period=14,series=VALUE) VALUE < 50', 3)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'RSI Mean Reversion'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

-- Bollinger Bounce (OsEngine StrategyBollinger)
INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('BB',  'open',  'long',  'counter', '@BB(period=20,series=LOWER) pp < VALUE', 0),
    ('BB',  'close', 'long',  'trend',   '@BB(period=20,series=MIDDLE) pp > VALUE', 1),
    ('BB',  'open',  'short', 'counter', '@BB(period=20,series=UPPER) pp > VALUE', 2),
    ('BB',  'close', 'short', 'trend',   '@BB(period=20,series=MIDDLE) pp < VALUE', 3)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'Bollinger Bounce'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

-- Bollinger Breakout (OsEngine BollingerRevers)
INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('BB',  'open',  'long',  'trend',   '@BB(period=20,series=UPPER) pp > VALUE', 0),
    ('BB',  'close', 'long',  'counter', '@BB(period=20,series=MIDDLE) pp < VALUE', 1),
    ('BB',  'open',  'short', 'trend',   '@BB(period=20,series=LOWER) pp < VALUE', 2),
    ('BB',  'close', 'short', 'counter', '@BB(period=20,series=MIDDLE) pp > VALUE', 3)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'Bollinger Breakout'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

-- MACD Zero Line (OsEngine MacdRevers упрощённо: пересечение нуля)
INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('MACD', 'open',  'long',  'trend',   '@MACD(series=MACD) VALUE > 0', 0),
    ('MACD', 'close', 'long',  'counter', '@MACD(series=MACD) VALUE < 0', 1),
    ('MACD', 'open',  'short', 'trend',   '@MACD(series=MACD) VALUE < 0', 2),
    ('MACD', 'close', 'short', 'counter', '@MACD(series=MACD) VALUE > 0', 3)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'MACD Zero Line'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

-- Stochastic Levels (контртренд по уровням, как RsiTrade для Stoch)
INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('STOCH', 'open',  'long',  'counter', '@STOCH(series=K) VALUE < 20', 0),
    ('STOCH', 'close', 'long',  'trend',   '@STOCH(series=K) VALUE > 50', 1),
    ('STOCH', 'open',  'short', 'counter', '@STOCH(series=K) VALUE > 80', 2),
    ('STOCH', 'close', 'short', 'trend',   '@STOCH(series=K) VALUE < 50', 3)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'Stochastic Levels'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

-- EMA Price Cross (OsEngine SmaTrendSample на EMA)
INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('EMA', 'open',  'long',  'trend',   '@EMA(period=20,series=VALUE) pp > VALUE', 0),
    ('EMA', 'close', 'long',  'counter', '@EMA(period=20,series=VALUE) pp < VALUE', 1),
    ('EMA', 'open',  'short', 'trend',   '@EMA(period=20,series=VALUE) pp < VALUE', 2),
    ('EMA', 'close', 'short', 'counter', '@EMA(period=20,series=VALUE) pp > VALUE', 3)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'EMA Price Cross'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

-- Dual MA Trend (SMA+EMA как в SmaWithAShift: фильтр «цена выше/ниже обеих»)
INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('SMA', 'open',  'long',  'trend',   '@SMA(period=20,series=VALUE) pp > VALUE', 0),
    ('EMA', 'open',  'long',  'trend',   '@EMA(period=50,series=VALUE) pp > VALUE', 1),
    ('SMA', 'close', 'long',  'counter', '@SMA(period=20,series=VALUE) pp < VALUE', 2),
    ('SMA', 'open',  'short', 'trend',   '@SMA(period=20,series=VALUE) pp < VALUE', 3),
    ('EMA', 'open',  'short', 'trend',   '@EMA(period=50,series=VALUE) pp < VALUE', 4),
    ('SMA', 'close', 'short', 'counter', '@SMA(period=20,series=VALUE) pp > VALUE', 5)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'Dual MA Trend'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

-- SMA Stoch Pullback (OsEngine SmaStochastic: тренд SMA + откат Stoch)
INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('SMA',   'open',  'long',  'trend',   '@SMA(period=20,series=VALUE) pp > VALUE', 0),
    ('STOCH', 'open',  'long',  'counter', '@STOCH(series=K) VALUE < 30', 1),
    ('SMA',   'close', 'long',  'counter', '@SMA(period=20,series=VALUE) pp < VALUE', 2),
    ('SMA',   'open',  'short', 'trend',   '@SMA(period=20,series=VALUE) pp < VALUE', 3),
    ('STOCH', 'open',  'short', 'counter', '@STOCH(series=K) VALUE > 70', 4),
    ('SMA',   'close', 'short', 'counter', '@SMA(period=20,series=VALUE) pp > VALUE', 5)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'SMA Stoch Pullback'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

-- BB Stoch Bounce (OsEngine StrategyBollingerAndStochastic)
INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('BB',    'open',  'long',  'counter', '@BB(period=20,series=LOWER) pp < VALUE', 0),
    ('STOCH', 'open',  'long',  'counter', '@STOCH(series=K) VALUE < 20', 1),
    ('BB',    'close', 'long',  'trend',   '@BB(period=20,series=MIDDLE) pp > VALUE', 2),
    ('BB',    'open',  'short', 'counter', '@BB(period=20,series=UPPER) pp > VALUE', 3),
    ('STOCH', 'open',  'short', 'counter', '@STOCH(series=K) VALUE > 80', 4),
    ('BB',    'close', 'short', 'trend',   '@BB(period=20,series=MIDDLE) pp < VALUE', 5)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'BB Stoch Bounce'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

-- SMAT3 Trend (тройное SMA как сглаженный тренд)
INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('SMAT3', 'open',  'long',  'trend',   '@SMAT3(series=VALUE) pp > VALUE', 0),
    ('SMAT3', 'close', 'long',  'counter', '@SMAT3(series=VALUE) pp < VALUE', 1),
    ('SMAT3', 'open',  'short', 'trend',   '@SMAT3(series=VALUE) pp < VALUE', 2),
    ('SMAT3', 'close', 'short', 'counter', '@SMAT3(series=VALUE) pp > VALUE', 3)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'SMAT3 Trend'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

-- Все акции во все seed-логики (включая уже существующие строки)
INSERT INTO logic_securities (logic_id, security_id, display_order)
SELECT l.id, q.security_id, ROW_NUMBER() OVER (PARTITION BY l.id ORDER BY q.sort_key) - 1
FROM logics l
CROSS JOIN LATERAL (
    SELECT DISTINCT ON (s.id)
        s.id AS security_id,
        COALESCE(sp.prefix, s.name) AS sort_key
    FROM securities s
    JOIN security_prefixes sp ON sp.security_id = s.id AND sp.instrument_market = 'stock'
    ORDER BY s.id, sp.prefix
) q
WHERE l.name IN (
    'RSI Mean Reversion', 'Bollinger Bounce', 'Bollinger Breakout', 'MACD Zero Line',
    'Stochastic Levels', 'EMA Price Cross', 'Dual MA Trend', 'SMA Stoch Pullback',
    'BB Stoch Bounce', 'SMAT3 Trend'
)
ON CONFLICT (logic_id, security_id) DO NOTHING;

-- SL/TP как у демо
-- Стопы seed: insert only if empty

INSERT INTO logic_stops (logic_id, rule_kind, scope_type, value, value_unit, display_order, is_active)
SELECT l.id, v.rule_kind, v.scope_type, v.value, v.value_unit, v.display_order, TRUE
FROM logics l
CROSS JOIN (VALUES
    ('stop_loss',   'security_resume', 1.0, 'percent', 0),
    ('take_profit', 'portfolio_ltp_renew', 5.0, 'percent', 1)
) AS v(rule_kind, scope_type, value, value_unit, display_order)
WHERE l.name IN (
    'RSI Mean Reversion', 'Bollinger Bounce', 'Bollinger Breakout', 'MACD Zero Line',
    'Stochastic Levels', 'EMA Price Cross', 'Dual MA Trend', 'SMA Stoch Pullback',
    'BB Stoch Bounce', 'SMAT3 Trend'
)
  AND NOT EXISTS (SELECT 1 FROM logic_stops z WHERE z.logic_id = l.id);

-- =====================================================================
-- v43: L1–L4 из MultiLogicTradeA (FINRESP) — AND-сигналы, без Strict/Regime/OnFlip
-- Адаптация: SMA100, LINREG±2σ, ATR GROWTH5≥3, ADX TrOk/WkOk, CCI, MACD HISTOGRAM
-- =====================================================================

INSERT INTO logics (name, account_id, is_enabled)
SELECT v.name, a.id, FALSE
FROM accounts a
JOIN brokers b ON b.id = a.broker_id
CROSS JOIN (VALUES
    ('L1 — лонг, тренд'),
    ('L2 — лонг, боковик'),
    ('L3 — шорт, тренд'),
    ('L4 — шорт, боковик')
) AS v(name)
WHERE b.code = 'T-BANK' AND a.account_code = 'FAKE-EFF-001'
ON CONFLICT (name) DO NOTHING;

INSERT INTO logic_params (logic_id, param_key, param_value, value_type)
SELECT l.id, v.param_key, v.param_value, v.value_type
FROM logics l
CROSS JOIN (VALUES
    ('timeframe', 'M15', 'text'),
    ('position_size_pct', '10', 'number'),
    ('max_open_positions', '3', 'integer'),
    ('initial_balance', '1000000', 'money'),
    ('current_balance', '1000000', 'money'),
    ('commission_pct', '0.03', 'number'),
    ('cost_method', 'FIFO', 'text'),
    ('stop_loss_timeframe', 'M5', 'text'),
    ('base_annual_rate_pct', '20', 'number'),
    ('rating_lookback_days', '7', 'integer')
) AS v(param_key, param_value, value_type)
WHERE l.name IN (
    'L1 — лонг, тренд', 'L2 — лонг, боковик', 'L3 — шорт, тренд', 'L4 — шорт, боковик'
)
ON CONFLICT (logic_id, param_key) DO NOTHING;

INSERT INTO logic_params (logic_id, param_key, param_value, value_type)
SELECT l.id, d.param_key, d.default_value, d.value_type
FROM logics l
CROSS JOIN logic_param_defs d
WHERE l.name IN (
    'L1 — лонг, тренд', 'L2 — лонг, боковик', 'L3 — шорт, тренд', 'L4 — шорт, боковик'
)
ON CONFLICT (logic_id, param_key) DO NOTHING;

-- Сигналы seed: insert only if empty (см. AND NOT EXISTS ниже)

-- L1 long trend: Op SMA Ab + LinReg AbUp + ATR GrOk + ADX TrOk + CCI>=100 + MACD>Sig
INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('SMA',    'open',  'long', 'trend',   '@SMA(period=100,series=VALUE) pp > VALUE', 0),
    ('LINREG', 'open',  'long', 'trend',   '@LINREG(period=20,std_dev=2,series=UPPER) pp > VALUE', 1),
    ('ATR',    'open',  'long', 'trend',   '@ATR(period=14,series=GROWTH5) VALUE >= 3', 2),
    ('ADX',    'open',  'long', 'trend',   '@ADX(period=14,series=ADX) VALUE >= 25', 3),
    ('CCI',    'open',  'long', 'trend',   '@CCI(period=20,series=VALUE) VALUE >= 100', 4),
    ('MACD',   'open',  'long', 'trend',   '@MACD(fast_period=12,slow_period=26,signal_period=9,series=HISTOGRAM) VALUE > 0', 5),
    ('SMA',    'close', 'long', 'counter', '@SMA(period=100,series=VALUE) pp < VALUE', 6),
    ('LINREG', 'close', 'long', 'counter', '@LINREG(period=20,std_dev=2,series=LOWER) pp < VALUE', 7),
    ('CCI',    'close', 'long', 'counter', '@CCI(period=20,series=VALUE) VALUE <= -100', 8),
    ('MACD',   'close', 'long', 'counter', '@MACD(fast_period=12,slow_period=26,signal_period=9,series=HISTOGRAM) VALUE < 0', 9)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'L1 — лонг, тренд'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

-- L2 long flat: Stoch oversold + ADX weak + ATR growth + SMA Ab + MACD
INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('SMA',   'open',  'long', 'trend',   '@SMA(period=100,series=VALUE) pp > VALUE', 0),
    ('STOCH', 'open',  'long', 'counter', '@STOCH(k_period=14,d_period=3,smooth=3,series=K) VALUE <= 10', 1),
    ('ATR',   'open',  'long', 'trend',   '@ATR(period=14,series=GROWTH5) VALUE >= 3', 2),
    ('ADX',   'open',  'long', 'counter', '@ADX(period=14,series=ADX) VALUE < 25', 3),
    ('MACD',  'open',  'long', 'trend',   '@MACD(fast_period=12,slow_period=26,signal_period=9,series=HISTOGRAM) VALUE > 0', 4),
    ('SMA',   'close', 'long', 'counter', '@SMA(period=100,series=VALUE) pp < VALUE', 5),
    ('STOCH', 'close', 'long', 'trend',   '@STOCH(k_period=14,d_period=3,smooth=3,series=K) VALUE >= 90', 6),
    ('MACD',  'close', 'long', 'counter', '@MACD(fast_period=12,slow_period=26,signal_period=9,series=HISTOGRAM) VALUE < 0', 7)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'L2 — лонг, боковик'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

-- L3 short trend
INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('SMA',    'open',  'short', 'trend',   '@SMA(period=100,series=VALUE) pp < VALUE', 0),
    ('LINREG', 'open',  'short', 'trend',   '@LINREG(period=20,std_dev=2,series=LOWER) pp < VALUE', 1),
    ('ATR',    'open',  'short', 'trend',   '@ATR(period=14,series=GROWTH5) VALUE >= 3', 2),
    ('ADX',    'open',  'short', 'trend',   '@ADX(period=14,series=ADX) VALUE >= 25', 3),
    ('CCI',    'open',  'short', 'trend',   '@CCI(period=20,series=VALUE) VALUE <= -100', 4),
    ('MACD',   'open',  'short', 'trend',   '@MACD(fast_period=12,slow_period=26,signal_period=9,series=HISTOGRAM) VALUE < 0', 5),
    ('SMA',    'close', 'short', 'counter', '@SMA(period=100,series=VALUE) pp > VALUE', 6),
    ('LINREG', 'close', 'short', 'counter', '@LINREG(period=20,std_dev=2,series=UPPER) pp > VALUE', 7),
    ('CCI',    'close', 'short', 'counter', '@CCI(period=20,series=VALUE) VALUE >= 100', 8),
    ('MACD',   'close', 'short', 'counter', '@MACD(fast_period=12,slow_period=26,signal_period=9,series=HISTOGRAM) VALUE > 0', 9)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'L3 — шорт, тренд'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

-- L4 short flat
INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('SMA',   'open',  'short', 'trend',   '@SMA(period=100,series=VALUE) pp < VALUE', 0),
    ('STOCH', 'open',  'short', 'counter', '@STOCH(k_period=14,d_period=3,smooth=3,series=K) VALUE >= 90', 1),
    ('ATR',   'open',  'short', 'trend',   '@ATR(period=14,series=GROWTH5) VALUE >= 3', 2),
    ('ADX',   'open',  'short', 'counter', '@ADX(period=14,series=ADX) VALUE < 25', 3),
    ('MACD',  'open',  'short', 'trend',   '@MACD(fast_period=12,slow_period=26,signal_period=9,series=HISTOGRAM) VALUE < 0', 4),
    ('SMA',   'close', 'short', 'counter', '@SMA(period=100,series=VALUE) pp > VALUE', 5),
    ('STOCH', 'close', 'short', 'trend',   '@STOCH(k_period=14,d_period=3,smooth=3,series=K) VALUE <= 10', 6),
    ('MACD',  'close', 'short', 'counter', '@MACD(fast_period=12,slow_period=26,signal_period=9,series=HISTOGRAM) VALUE > 0', 7)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'L4 — шорт, боковик'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

INSERT INTO logic_securities (logic_id, security_id, display_order)
SELECT l.id, q.security_id, ROW_NUMBER() OVER (PARTITION BY l.id ORDER BY q.sort_key) - 1
FROM logics l
CROSS JOIN LATERAL (
    SELECT DISTINCT ON (s.id)
        s.id AS security_id,
        COALESCE(sp.prefix, s.name) AS sort_key
    FROM securities s
    JOIN security_prefixes sp ON sp.security_id = s.id AND sp.instrument_market = 'stock'
    ORDER BY s.id, sp.prefix
) q
WHERE l.name IN (
    'L1 — лонг, тренд', 'L2 — лонг, боковик', 'L3 — шорт, тренд', 'L4 — шорт, боковик'
)
ON CONFLICT (logic_id, security_id) DO NOTHING;

-- Стопы seed: insert only if empty

INSERT INTO logic_stops (logic_id, rule_kind, scope_type, value, value_unit, display_order, is_active)
SELECT l.id, v.rule_kind, v.scope_type, v.value, v.value_unit, v.display_order, TRUE
FROM logics l
CROSS JOIN (VALUES
    ('stop_loss',   'security_resume', 1.0, 'percent', 0),
    ('take_profit', 'portfolio_ltp_renew', 5.0, 'percent', 1)
) AS v(rule_kind, scope_type, value, value_unit, display_order)
WHERE l.name IN (
    'L1 — лонг, тренд', 'L2 — лонг, боковик', 'L3 — шорт, тренд', 'L4 — шорт, боковик'
)
  AND NOT EXISTS (SELECT 1 FROM logic_stops z WHERE z.logic_id = l.id);

-- =====================================================================
-- v44: ещё 5 контртрендовых стратегий (OsEngine-style)
-- FAKE, выключены, все акции, SL 1% security_resume / TP 5% portfolio_ltp_renew.
-- =====================================================================

INSERT INTO logics (name, account_id, is_enabled, note)
SELECT v.name, a.id, FALSE, v.note
FROM accounts a
JOIN brokers b ON b.id = a.broker_id
CROSS JOIN (VALUES
    (
        'CCI Countertrade',
        'Контртрендовая. По мотивам OsEngine CciTrade: long при CCI ≤ −100, short при CCI ≥ +100; выход к нулевой зоне.'
    ),
    (
        'LinReg Fade',
        'Контртрендовая. OsEngine-style fade по каналу LinReg: отскок от нижней/верхней границы к середине канала.'
    ),
    (
        'Square Fade',
        'Контртрендовая. Как LinReg Fade, но канал SQUARE (квадратичная регрессия b+a·x+c·x²): отскок от границ к середине.'
    ),
    (
        'ADX Range RSI',
        'Контртрендовая (боковик). Слабый тренд ADX < 25 + перепроданность/перекупленность RSI — OsEngine range-trading.'
    ),
    (
        'MACD Hist Fade',
        'Контртрендовая. OsEngine MacdRevers (упрощ.): вход против импульса гистограммы MACD, выход при смене знака HISTOGRAM.'
    ),
    (
        'ATR Spike Reversal',
        'Контртрендовая. Всплеск волатильности ATR GROWTH5 ≥ 3 + экстремум RSI — откат после импульса (OsEngine-style fade).'
    )
) AS v(name, note)
WHERE b.code = 'T-BANK' AND a.account_code = 'FAKE-EFF-001'
ON CONFLICT (name) DO NOTHING;

INSERT INTO logic_params (logic_id, param_key, param_value, value_type)
SELECT l.id, v.param_key, v.param_value, v.value_type
FROM logics l
CROSS JOIN (VALUES
    ('timeframe', 'M15', 'text'),
    ('position_size_pct', '10', 'number'),
    ('max_open_positions', '3', 'integer'),
    ('initial_balance', '1000000', 'money'),
    ('current_balance', '1000000', 'money'),
    ('commission_pct', '0.03', 'number'),
    ('cost_method', 'FIFO', 'text'),
    ('stop_loss_timeframe', 'M5', 'text'),
    ('base_annual_rate_pct', '20', 'number'),
    ('rating_lookback_days', '7', 'integer')
) AS v(param_key, param_value, value_type)
WHERE l.name IN (
    'CCI Countertrade', 'LinReg Fade', 'Square Fade', 'ADX Range RSI', 'MACD Hist Fade', 'ATR Spike Reversal'
)
ON CONFLICT (logic_id, param_key) DO NOTHING;

INSERT INTO logic_params (logic_id, param_key, param_value, value_type)
SELECT l.id, d.param_key, d.default_value, d.value_type
FROM logics l
CROSS JOIN logic_param_defs d
WHERE l.name IN (
    'CCI Countertrade', 'LinReg Fade', 'Square Fade', 'ADX Range RSI', 'MACD Hist Fade', 'ATR Spike Reversal'
)
ON CONFLICT (logic_id, param_key) DO NOTHING;

-- Сигналы seed: insert only if empty (см. AND NOT EXISTS ниже)

INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('CCI', 'open',  'long',  'counter', '@CCI(period=20,series=VALUE) VALUE <= -100', 0),
    ('CCI', 'close', 'long',  'trend',   '@CCI(period=20,series=VALUE) VALUE >= 0', 1),
    ('CCI', 'open',  'short', 'counter', '@CCI(period=20,series=VALUE) VALUE >= 100', 2),
    ('CCI', 'close', 'short', 'trend',   '@CCI(period=20,series=VALUE) VALUE <= 0', 3)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'CCI Countertrade'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('LINREG', 'open',  'long',  'counter', '@LINREG(period=20,std_dev=2,series=LOWER) pp <= VALUE', 0),
    ('LINREG', 'close', 'long',  'trend',   '@LINREG(period=20,std_dev=2,series=MIDDLE) pp >= VALUE', 1),
    ('LINREG', 'open',  'short', 'counter', '@LINREG(period=20,std_dev=2,series=UPPER) pp >= VALUE', 2),
    ('LINREG', 'close', 'short', 'trend',   '@LINREG(period=20,std_dev=2,series=MIDDLE) pp <= VALUE', 3)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'LinReg Fade'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

-- LinReg Fade Optimized: same fade, std_dev wrapped in OPT(...,10%)
-- Счёт: FAKE-EFF-001, иначе любой fake T-BANK (install-on-top / чужой репозиторий).
INSERT INTO logics (name, account_id, is_enabled, note)
SELECT
    'LinReg Fade Optimized',
    a.id,
    FALSE,
    'Как LinReg Fade, но std_dev оптимизируется на лету: OPT(std_dev,10) — чемпион + ветки ±10%, окно opt_eval_candles.'
FROM (
    SELECT acc.id
    FROM accounts acc
    JOIN brokers br ON br.id = acc.broker_id
    WHERE br.code = 'T-BANK'
      AND (acc.account_code = 'FAKE-EFF-001' OR lower(acc.account_type::text) = 'fake')
    ORDER BY CASE WHEN acc.account_code = 'FAKE-EFF-001' THEN 0 ELSE 1 END, acc.id
    LIMIT 1
) a
ON CONFLICT (name) DO NOTHING;

INSERT INTO logic_params (logic_id, param_key, param_value, value_type)
SELECT l.id, d.param_key, d.default_value, d.value_type
FROM logics l
CROSS JOIN logic_param_defs d
WHERE l.name = 'LinReg Fade Optimized'
ON CONFLICT (logic_id, param_key) DO NOTHING;

INSERT INTO logic_params (logic_id, param_key, param_value, value_type)
SELECT l.id, v.param_key, v.param_value, v.value_type
FROM logics l
CROSS JOIN (VALUES
    ('timeframe', 'M15', 'text'),
    ('position_size_pct', '10', 'number'),
    ('max_open_positions', '3', 'integer'),
    ('initial_balance', '1000000', 'money'),
    ('current_balance', '1000000', 'money'),
    ('commission_pct', '0.03', 'number'),
    ('cost_method', 'FIFO', 'text'),
    ('opt_eval_candles', '200', 'integer')
) AS v(param_key, param_value, value_type)
WHERE l.name = 'LinReg Fade Optimized'
  AND EXISTS (SELECT 1 FROM logic_param_defs d WHERE d.param_key = v.param_key)
ON CONFLICT (logic_id, param_key) DO UPDATE SET
    param_value = EXCLUDED.param_value,
    value_type = EXCLUDED.value_type;

-- Upgrade: empty initial_balance on Optimized / copies → backtest cash=0 → zero opens
UPDATE logic_params lp
SET param_value = '1000000',
    value_type = 'money',
    updated_at = CURRENT_TIMESTAMP
FROM logics l
WHERE l.id = lp.logic_id
  AND l.name ILIKE 'LinReg Fade Optimized%'
  AND lp.param_key IN ('initial_balance', 'current_balance')
  AND btrim(COALESCE(lp.param_value, '')) = '';

INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('LINREG', 'open',  'long',  'counter', '@LINREG(period=20,std_dev=2,series=LOWER,OPT(std_dev,10)) pp <= VALUE', 0),
    ('LINREG', 'close', 'long',  'trend',   '@LINREG(period=20,std_dev=2,series=MIDDLE,OPT(std_dev,10)) pp >= VALUE', 1),
    ('LINREG', 'open',  'short', 'counter', '@LINREG(period=20,std_dev=2,series=UPPER,OPT(std_dev,10)) pp >= VALUE', 2),
    ('LINREG', 'close', 'short', 'trend',   '@LINREG(period=20,std_dev=2,series=MIDDLE,OPT(std_dev,10)) pp <= VALUE', 3)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'LinReg Fade Optimized'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

-- LinReg Fade Twice Optimized: OPT on sigma and period (2² challenger arms + champion)
INSERT INTO logics (name, account_id, is_enabled, note)
SELECT
    'LinReg Fade Twice Optimized',
    a.id,
    FALSE,
    'Как LinReg Fade, но два OPT: std_dev (±10%) и period/свечи (±10%) — чемпион + 4 ветки, окно opt_eval_candles.'
FROM (
    SELECT acc.id
    FROM accounts acc
    JOIN brokers br ON br.id = acc.broker_id
    WHERE br.code = 'T-BANK'
      AND (acc.account_code = 'FAKE-EFF-001' OR lower(acc.account_type::text) = 'fake')
    ORDER BY CASE WHEN acc.account_code = 'FAKE-EFF-001' THEN 0 ELSE 1 END, acc.id
    LIMIT 1
) a
ON CONFLICT (name) DO NOTHING;

INSERT INTO logic_params (logic_id, param_key, param_value, value_type)
SELECT l.id, d.param_key, d.default_value, d.value_type
FROM logics l
CROSS JOIN logic_param_defs d
WHERE l.name = 'LinReg Fade Twice Optimized'
ON CONFLICT (logic_id, param_key) DO NOTHING;

INSERT INTO logic_params (logic_id, param_key, param_value, value_type)
SELECT l.id, v.param_key, v.param_value, v.value_type
FROM logics l
CROSS JOIN (VALUES
    ('timeframe', 'M15', 'text'),
    ('position_size_pct', '10', 'number'),
    ('max_open_positions', '3', 'integer'),
    ('initial_balance', '1000000', 'money'),
    ('current_balance', '1000000', 'money'),
    ('commission_pct', '0.03', 'number'),
    ('cost_method', 'FIFO', 'text'),
    ('opt_eval_candles', '200', 'integer')
) AS v(param_key, param_value, value_type)
WHERE l.name = 'LinReg Fade Twice Optimized'
  AND EXISTS (SELECT 1 FROM logic_param_defs d WHERE d.param_key = v.param_key)
ON CONFLICT (logic_id, param_key) DO UPDATE SET
    param_value = EXCLUDED.param_value,
    value_type = EXCLUDED.value_type;

UPDATE logic_params lp
SET param_value = '1000000',
    value_type = 'money',
    updated_at = CURRENT_TIMESTAMP
FROM logics l
WHERE l.id = lp.logic_id
  AND l.name ILIKE 'LinReg Fade%Optimized%'
  AND lp.param_key IN ('initial_balance', 'current_balance')
  AND btrim(COALESCE(lp.param_value, '')) = '';

INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('LINREG', 'open',  'long',  'counter', '@LINREG(period=20,std_dev=2,series=LOWER,OPT(std_dev,10),OPT(period,10)) pp <= VALUE', 0),
    ('LINREG', 'close', 'long',  'trend',   '@LINREG(period=20,std_dev=2,series=MIDDLE,OPT(std_dev,10),OPT(period,10)) pp >= VALUE', 1),
    ('LINREG', 'open',  'short', 'counter', '@LINREG(period=20,std_dev=2,series=UPPER,OPT(std_dev,10),OPT(period,10)) pp >= VALUE', 2),
    ('LINREG', 'close', 'short', 'trend',   '@LINREG(period=20,std_dev=2,series=MIDDLE,OPT(std_dev,10),OPT(period,10)) pp <= VALUE', 3)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'LinReg Fade Twice Optimized'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

-- Бумаги Optimized / Twice — после назначения LinReg Fade (ниже); здесь только сигналы.

INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('SQUARE', 'open',  'long',  'counter', '@SQUARE(period=20,std_dev=2,series=LOWER) pp <= VALUE', 0),
    ('SQUARE', 'close', 'long',  'trend',   '@SQUARE(period=20,std_dev=2,series=MIDDLE) pp >= VALUE', 1),
    ('SQUARE', 'open',  'short', 'counter', '@SQUARE(period=20,std_dev=2,series=UPPER) pp >= VALUE', 2),
    ('SQUARE', 'close', 'short', 'trend',   '@SQUARE(period=20,std_dev=2,series=MIDDLE) pp <= VALUE', 3)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'Square Fade'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

-- Upgrade: убрать неудачный LINREGV / LinRegV Fade (если ставили раньше).
-- Tables logic_trades / logic_trade_lots are created later in this script — guard with to_regclass.
DO $$
BEGIN
    IF to_regclass('public.logic_trade_lots') IS NOT NULL THEN
        DELETE FROM logic_trade_lots
        WHERE logic_id IN (SELECT id FROM logics WHERE name = 'LinRegV Fade');
    END IF;
    IF to_regclass('public.logic_trades') IS NOT NULL THEN
        DELETE FROM logic_trades
        WHERE logic_id IN (SELECT id FROM logics WHERE name = 'LinRegV Fade');
    END IF;
    DELETE FROM logics WHERE name = 'LinRegV Fade';
    IF to_regclass('public.logic_indicator_signals') IS NOT NULL THEN
        DELETE FROM logic_indicator_signals
        WHERE indicator_id IN (SELECT id FROM indicators WHERE code = 'LINREGV');
    END IF;
    DELETE FROM indicators WHERE code = 'LINREGV';
END $$;

INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('ADX', 'open',  'long',  'counter', '@ADX(period=14,series=ADX) VALUE < 25', 0),
    ('RSI', 'open',  'long',  'counter', '@RSI(period=14,series=VALUE) VALUE < 30', 1),
    ('RSI', 'close', 'long',  'trend',   '@RSI(period=14,series=VALUE) VALUE > 50', 2),
    ('ADX', 'open',  'short', 'counter', '@ADX(period=14,series=ADX) VALUE < 25', 3),
    ('RSI', 'open',  'short', 'counter', '@RSI(period=14,series=VALUE) VALUE > 70', 4),
    ('RSI', 'close', 'short', 'trend',   '@RSI(period=14,series=VALUE) VALUE < 50', 5)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'ADX Range RSI'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('MACD', 'open',  'long',  'counter', '@MACD(fast_period=12,slow_period=26,signal_period=9,series=HISTOGRAM) VALUE < 0', 0),
    ('MACD', 'close', 'long',  'trend',   '@MACD(fast_period=12,slow_period=26,signal_period=9,series=HISTOGRAM) VALUE > 0', 1),
    ('MACD', 'open',  'short', 'counter', '@MACD(fast_period=12,slow_period=26,signal_period=9,series=HISTOGRAM) VALUE > 0', 2),
    ('MACD', 'close', 'short', 'trend',   '@MACD(fast_period=12,slow_period=26,signal_period=9,series=HISTOGRAM) VALUE < 0', 3)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'MACD Hist Fade'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('ATR', 'open',  'long',  'counter', '@ATR(period=14,series=GROWTH5) VALUE >= 3', 0),
    ('RSI', 'open',  'long',  'counter', '@RSI(period=14,series=VALUE) VALUE < 35', 1),
    ('RSI', 'close', 'long',  'trend',   '@RSI(period=14,series=VALUE) VALUE > 55', 2),
    ('ATR', 'open',  'short', 'counter', '@ATR(period=14,series=GROWTH5) VALUE >= 3', 3),
    ('RSI', 'open',  'short', 'counter', '@RSI(period=14,series=VALUE) VALUE > 65', 4),
    ('RSI', 'close', 'short', 'trend',   '@RSI(period=14,series=VALUE) VALUE < 45', 5)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'ATR Spike Reversal'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

INSERT INTO logic_securities (logic_id, security_id, display_order)
SELECT l.id, q.security_id, ROW_NUMBER() OVER (PARTITION BY l.id ORDER BY q.sort_key) - 1
FROM logics l
CROSS JOIN LATERAL (
    SELECT DISTINCT ON (s.id)
        s.id AS security_id,
        COALESCE(sp.prefix, s.name) AS sort_key
    FROM securities s
    JOIN security_prefixes sp ON sp.security_id = s.id AND sp.instrument_market = 'stock'
    ORDER BY s.id, sp.prefix
) q
WHERE l.name IN (
    'CCI Countertrade', 'LinReg Fade', 'LinReg Fade Optimized', 'LinReg Fade Twice Optimized',
    'Square Fade', 'ADX Range RSI', 'MACD Hist Fade', 'ATR Spike Reversal'
)
ON CONFLICT (logic_id, security_id) DO NOTHING;

-- Optimized / Twice: предпочтительно те же бумаги, что у LinReg Fade (если уже есть)
INSERT INTO logic_securities (logic_id, security_id, display_order, is_active)
SELECT dst.id, ls.security_id, ls.display_order, ls.is_active
FROM logics src
JOIN logic_securities ls ON ls.logic_id = src.id
JOIN logics dst ON dst.name IN ('LinReg Fade Optimized', 'LinReg Fade Twice Optimized')
WHERE src.name = 'LinReg Fade'
ON CONFLICT (logic_id, security_id) DO UPDATE SET
    is_active = EXCLUDED.is_active,
    display_order = EXCLUDED.display_order;

-- Стопы seed: insert only if empty

INSERT INTO logic_stops (logic_id, rule_kind, scope_type, value, value_unit, display_order, is_active)
SELECT l.id, v.rule_kind, v.scope_type, v.value, v.value_unit, v.display_order, TRUE
FROM logics l
CROSS JOIN (VALUES
    ('stop_loss',   'security_resume', 1.0, 'percent', 0),
    ('take_profit', 'portfolio_ltp_renew', 5.0, 'percent', 1)
) AS v(rule_kind, scope_type, value, value_unit, display_order)
WHERE l.name IN (
    'CCI Countertrade', 'LinReg Fade', 'LinReg Fade Optimized', 'LinReg Fade Twice Optimized',
    'Square Fade', 'ADX Range RSI', 'MACD Hist Fade', 'ATR Spike Reversal'
)
  AND NOT EXISTS (SELECT 1 FROM logic_stops z WHERE z.logic_id = l.id);

-- =====================================================================
-- v45: +5 трендовых и +10 контртрендовых (OsEngine-style), ещё не в seed
-- FAKE, выключены, все акции, SL 1% security_resume / TP 5% portfolio_ltp_renew.
-- Только INSERT IF NOT EXISTS — копии пользователя и правки не затираются.
-- =====================================================================

INSERT INTO logics (name, account_id, is_enabled, note)
SELECT v.name, a.id, FALSE, v.note
FROM accounts a
JOIN brokers b ON b.id = a.broker_id
CROSS JOIN (VALUES
    -- 5 trend
    ('MACD Signal Cross', 'Трендовая. OsEngine MacdLine: long при HISTOGRAM>0 (MACD выше Signal), short при HISTOGRAM<0.'),
    ('ADX DI Trend', 'Трендовая. OsEngine AdxTrade: ADX>25 и направление +DI/−DI; выход при ослаблении ADX.'),
    ('SMA100 Trend', 'Трендовая. OsEngine SmaTrendSample (долгая SMA): long выше SMA(100), short ниже.'),
    ('LinReg Slope Trend', 'Трендовая. Следование наклону LinReg: long при SLOPE>0 и цене выше mid, short зеркально.'),
    ('PACC Momentum Trend', 'Трендовая. OsEngine-style по ускорению цены PACC: long при PACC>0, short при PACC<0.'),
    -- 10 counter-trend
    ('RSI Extreme 20/80', 'Контртрендовая. OsEngine RsiTrade (жёсткие уровни): long RSI<20, short RSI>80.'),
    ('Stoch D Fade', 'Контртрендовая. OsEngine Stochastic по %D: long %D<20, short %D>80.'),
    ('CCI Extreme 200', 'Контртрендовая. OsEngine CciTrade (экстремум ±200): вход на перегибе, выход к нулю.'),
    ('MACD Signal Fade', 'Контртрендовая. Fade против гистограммы MACD (зеркало MacdLine): long при HISTOGRAM<0.'),
    ('ADX Exhaustion Fade', 'Контртрендовая. Сильный ADX>40 + RSI-экстремум — усталость тренда (OsEngine exhaustion).'),
    ('ATR Quiet RSI', 'Контртрендовая. Низкая волатильность ATR GROWTH5<1 + RSI fade — боковик.'),
    ('SMA Stretch Fade', 'Контртрендовая. Сильный отрыв цены от SMA(20) + RSI — возврат к средней (OsEngine stretch).'),
    ('Stoch RSI Combo', 'Контртрендовая (комбо). OsEngine-style: одновременно Stoch и RSI в экстремуме.'),
    ('PACC Reversal', 'Контртрендовая. Разворот ускорения PACC против цены/RSI — fade после импульса.'),
    ('EMA RSI Fade', 'Контртрендовая. Цена у EMA + RSI перепродан/перекуп — откат к EMA (OsEngine pullback fade).')
) AS v(name, note)
WHERE b.code = 'T-BANK' AND a.account_code = 'FAKE-EFF-001'
ON CONFLICT (name) DO NOTHING;

INSERT INTO logic_params (logic_id, param_key, param_value, value_type)
SELECT l.id, v.param_key, v.param_value, v.value_type
FROM logics l
CROSS JOIN (VALUES
    ('timeframe', 'M15', 'text'),
    ('position_size_pct', '10', 'number'),
    ('max_open_positions', '3', 'integer'),
    ('initial_balance', '1000000', 'money'),
    ('current_balance', '1000000', 'money'),
    ('commission_pct', '0.03', 'number'),
    ('cost_method', 'FIFO', 'text'),
    ('stop_loss_timeframe', 'M5', 'text'),
    ('base_annual_rate_pct', '20', 'number'),
    ('rating_lookback_days', '7', 'integer')
) AS v(param_key, param_value, value_type)
WHERE l.name IN (
    'MACD Signal Cross', 'ADX DI Trend', 'SMA100 Trend', 'LinReg Slope Trend', 'PACC Momentum Trend',
    'RSI Extreme 20/80', 'Stoch D Fade', 'CCI Extreme 200', 'MACD Signal Fade', 'ADX Exhaustion Fade',
    'ATR Quiet RSI', 'SMA Stretch Fade', 'Stoch RSI Combo', 'PACC Reversal', 'EMA RSI Fade'
)
ON CONFLICT (logic_id, param_key) DO NOTHING;

INSERT INTO logic_params (logic_id, param_key, param_value, value_type)
SELECT l.id, d.param_key, d.default_value, d.value_type
FROM logics l
CROSS JOIN logic_param_defs d
WHERE l.name IN (
    'MACD Signal Cross', 'ADX DI Trend', 'SMA100 Trend', 'LinReg Slope Trend', 'PACC Momentum Trend',
    'RSI Extreme 20/80', 'Stoch D Fade', 'CCI Extreme 200', 'MACD Signal Fade', 'ADX Exhaustion Fade',
    'ATR Quiet RSI', 'SMA Stretch Fade', 'Stoch RSI Combo', 'PACC Reversal', 'EMA RSI Fade'
)
ON CONFLICT (logic_id, param_key) DO NOTHING;

-- --- trend signals ---
INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('MACD', 'open',  'long',  'trend',   '@MACD(fast_period=12,slow_period=26,signal_period=9,series=HISTOGRAM) VALUE > 0', 0),
    ('MACD', 'close', 'long',  'trend',   '@MACD(fast_period=12,slow_period=26,signal_period=9,series=HISTOGRAM) VALUE < 0', 1),
    ('MACD', 'open',  'short', 'trend',   '@MACD(fast_period=12,slow_period=26,signal_period=9,series=HISTOGRAM) VALUE < 0', 2),
    ('MACD', 'close', 'short', 'trend',   '@MACD(fast_period=12,slow_period=26,signal_period=9,series=HISTOGRAM) VALUE > 0', 3)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'MACD Signal Cross'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('ADX', 'open',  'long',  'trend',   '@ADX(period=14,series=ADX) VALUE > 25', 0),
    ('SMA', 'open',  'long',  'trend',   '@SMA(period=50,series=VALUE) pp > VALUE', 1),
    ('ADX', 'close', 'long',  'trend',   '@ADX(period=14,series=ADX) VALUE < 20', 2),
    ('ADX', 'open',  'short', 'trend',   '@ADX(period=14,series=ADX) VALUE > 25', 3),
    ('SMA', 'open',  'short', 'trend',   '@SMA(period=50,series=VALUE) pp < VALUE', 4),
    ('ADX', 'close', 'short', 'trend',   '@ADX(period=14,series=ADX) VALUE < 20', 5)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'ADX DI Trend'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('SMA', 'open',  'long',  'trend',   '@SMA(period=100,series=VALUE) pp > VALUE', 0),
    ('SMA', 'close', 'long',  'trend',   '@SMA(period=100,series=VALUE) pp < VALUE', 1),
    ('SMA', 'open',  'short', 'trend',   '@SMA(period=100,series=VALUE) pp < VALUE', 2),
    ('SMA', 'close', 'short', 'trend',   '@SMA(period=100,series=VALUE) pp > VALUE', 3)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'SMA100 Trend'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('LINREG', 'open',  'long',  'trend',   '@LINREG(period=20,std_dev=2,series=SLOPE) VALUE > 0', 0),
    ('SMA',    'open',  'long',  'trend',   '@SMA(period=20,series=VALUE) pp > VALUE', 1),
    ('LINREG', 'close', 'long',  'trend',   '@LINREG(period=20,std_dev=2,series=SLOPE) VALUE < 0', 2),
    ('LINREG', 'open',  'short', 'trend',   '@LINREG(period=20,std_dev=2,series=SLOPE) VALUE < 0', 3),
    ('SMA',    'open',  'short', 'trend',   '@SMA(period=20,series=VALUE) pp < VALUE', 4),
    ('LINREG', 'close', 'short', 'trend',   '@LINREG(period=20,std_dev=2,series=SLOPE) VALUE > 0', 5)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'LinReg Slope Trend'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('PACC', 'open',  'long',  'trend',   '@PACC(series=VALUE) VALUE > 0', 0),
    ('PACC', 'close', 'long',  'trend',   '@PACC(series=VALUE) VALUE < 0', 1),
    ('PACC', 'open',  'short', 'trend',   '@PACC(series=VALUE) VALUE < 0', 2),
    ('PACC', 'close', 'short', 'trend',   '@PACC(series=VALUE) VALUE > 0', 3)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'PACC Momentum Trend'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

-- --- counter-trend signals ---
INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('RSI', 'open',  'long',  'counter', '@RSI(period=14,series=VALUE) VALUE < 20', 0),
    ('RSI', 'close', 'long',  'trend',   '@RSI(period=14,series=VALUE) VALUE > 50', 1),
    ('RSI', 'open',  'short', 'counter', '@RSI(period=14,series=VALUE) VALUE > 80', 2),
    ('RSI', 'close', 'short', 'trend',   '@RSI(period=14,series=VALUE) VALUE < 50', 3)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'RSI Extreme 20/80'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('STOCH', 'open',  'long',  'counter', '@STOCH(series=D) VALUE < 20', 0),
    ('STOCH', 'close', 'long',  'trend',   '@STOCH(series=D) VALUE > 50', 1),
    ('STOCH', 'open',  'short', 'counter', '@STOCH(series=D) VALUE > 80', 2),
    ('STOCH', 'close', 'short', 'trend',   '@STOCH(series=D) VALUE < 50', 3)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'Stoch D Fade'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('CCI', 'open',  'long',  'counter', '@CCI(period=20,series=VALUE) VALUE <= -200', 0),
    ('CCI', 'close', 'long',  'trend',   '@CCI(period=20,series=VALUE) VALUE >= 0', 1),
    ('CCI', 'open',  'short', 'counter', '@CCI(period=20,series=VALUE) VALUE >= 200', 2),
    ('CCI', 'close', 'short', 'trend',   '@CCI(period=20,series=VALUE) VALUE <= 0', 3)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'CCI Extreme 200'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('MACD', 'open',  'long',  'counter', '@MACD(fast_period=12,slow_period=26,signal_period=9,series=HISTOGRAM) VALUE < 0', 0),
    ('MACD', 'close', 'long',  'trend',   '@MACD(fast_period=12,slow_period=26,signal_period=9,series=HISTOGRAM) VALUE > 0', 1),
    ('MACD', 'open',  'short', 'counter', '@MACD(fast_period=12,slow_period=26,signal_period=9,series=HISTOGRAM) VALUE > 0', 2),
    ('MACD', 'close', 'short', 'trend',   '@MACD(fast_period=12,slow_period=26,signal_period=9,series=HISTOGRAM) VALUE < 0', 3)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'MACD Signal Fade'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('ADX', 'open',  'long',  'counter', '@ADX(period=14,series=ADX) VALUE > 40', 0),
    ('RSI', 'open',  'long',  'counter', '@RSI(period=14,series=VALUE) VALUE < 30', 1),
    ('RSI', 'close', 'long',  'trend',   '@RSI(period=14,series=VALUE) VALUE > 50', 2),
    ('ADX', 'open',  'short', 'counter', '@ADX(period=14,series=ADX) VALUE > 40', 3),
    ('RSI', 'open',  'short', 'counter', '@RSI(period=14,series=VALUE) VALUE > 70', 4),
    ('RSI', 'close', 'short', 'trend',   '@RSI(period=14,series=VALUE) VALUE < 50', 5)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'ADX Exhaustion Fade'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('ATR', 'open',  'long',  'counter', '@ATR(period=14,series=GROWTH5) VALUE < 1', 0),
    ('RSI', 'open',  'long',  'counter', '@RSI(period=14,series=VALUE) VALUE < 35', 1),
    ('RSI', 'close', 'long',  'trend',   '@RSI(period=14,series=VALUE) VALUE > 55', 2),
    ('ATR', 'open',  'short', 'counter', '@ATR(period=14,series=GROWTH5) VALUE < 1', 3),
    ('RSI', 'open',  'short', 'counter', '@RSI(period=14,series=VALUE) VALUE > 65', 4),
    ('RSI', 'close', 'short', 'trend',   '@RSI(period=14,series=VALUE) VALUE < 45', 5)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'ATR Quiet RSI'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('SMA', 'open',  'long',  'counter', '@SMA(period=20,series=VALUE) pp < VALUE', 0),
    ('RSI', 'open',  'long',  'counter', '@RSI(period=14,series=VALUE) VALUE < 30', 1),
    ('SMA', 'close', 'long',  'trend',   '@SMA(period=20,series=VALUE) pp >= VALUE', 2),
    ('SMA', 'open',  'short', 'counter', '@SMA(period=20,series=VALUE) pp > VALUE', 3),
    ('RSI', 'open',  'short', 'counter', '@RSI(period=14,series=VALUE) VALUE > 70', 4),
    ('SMA', 'close', 'short', 'trend',   '@SMA(period=20,series=VALUE) pp <= VALUE', 5)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'SMA Stretch Fade'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('STOCH', 'open',  'long',  'counter', '@STOCH(series=K) VALUE < 20', 0),
    ('RSI',   'open',  'long',  'counter', '@RSI(period=14,series=VALUE) VALUE < 30', 1),
    ('RSI',   'close', 'long',  'trend',   '@RSI(period=14,series=VALUE) VALUE > 50', 2),
    ('STOCH', 'open',  'short', 'counter', '@STOCH(series=K) VALUE > 80', 3),
    ('RSI',   'open',  'short', 'counter', '@RSI(period=14,series=VALUE) VALUE > 70', 4),
    ('RSI',   'close', 'short', 'trend',   '@RSI(period=14,series=VALUE) VALUE < 50', 5)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'Stoch RSI Combo'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('PACC', 'open',  'long',  'counter', '@PACC(series=VALUE) VALUE < 0', 0),
    ('RSI',  'open',  'long',  'counter', '@RSI(period=14,series=VALUE) VALUE < 35', 1),
    ('PACC', 'close', 'long',  'trend',   '@PACC(series=VALUE) VALUE > 0', 2),
    ('PACC', 'open',  'short', 'counter', '@PACC(series=VALUE) VALUE > 0', 3),
    ('RSI',  'open',  'short', 'counter', '@RSI(period=14,series=VALUE) VALUE > 65', 4),
    ('PACC', 'close', 'short', 'trend',   '@PACC(series=VALUE) VALUE < 0', 5)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'PACC Reversal'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('EMA', 'open',  'long',  'counter', '@EMA(period=20,series=VALUE) pp <= VALUE', 0),
    ('RSI', 'open',  'long',  'counter', '@RSI(period=14,series=VALUE) VALUE < 35', 1),
    ('EMA', 'close', 'long',  'trend',   '@EMA(period=20,series=VALUE) pp > VALUE', 2),
    ('EMA', 'open',  'short', 'counter', '@EMA(period=20,series=VALUE) pp >= VALUE', 3),
    ('RSI', 'open',  'short', 'counter', '@RSI(period=14,series=VALUE) VALUE > 65', 4),
    ('EMA', 'close', 'short', 'trend',   '@EMA(period=20,series=VALUE) pp < VALUE', 5)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'EMA RSI Fade'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

INSERT INTO logic_securities (logic_id, security_id, display_order)
SELECT l.id, q.security_id, ROW_NUMBER() OVER (PARTITION BY l.id ORDER BY q.sort_key) - 1
FROM logics l
CROSS JOIN LATERAL (
    SELECT DISTINCT ON (s.id)
        s.id AS security_id,
        COALESCE(sp.prefix, s.name) AS sort_key
    FROM securities s
    JOIN security_prefixes sp ON sp.security_id = s.id AND sp.instrument_market = 'stock'
    ORDER BY s.id, sp.prefix
) q
WHERE l.name IN (
    'MACD Signal Cross', 'ADX DI Trend', 'SMA100 Trend', 'LinReg Slope Trend', 'PACC Momentum Trend',
    'RSI Extreme 20/80', 'Stoch D Fade', 'CCI Extreme 200', 'MACD Signal Fade', 'ADX Exhaustion Fade',
    'ATR Quiet RSI', 'SMA Stretch Fade', 'Stoch RSI Combo', 'PACC Reversal', 'EMA RSI Fade'
)
ON CONFLICT (logic_id, security_id) DO NOTHING;

INSERT INTO logic_stops (logic_id, rule_kind, scope_type, value, value_unit, display_order, is_active)
SELECT l.id, v.rule_kind, v.scope_type, v.value, v.value_unit, v.display_order, TRUE
FROM logics l
CROSS JOIN (VALUES
    ('stop_loss',   'security_resume', 1.0, 'percent', 0),
    ('take_profit', 'portfolio_ltp_renew', 5.0, 'percent', 1)
) AS v(rule_kind, scope_type, value, value_unit, display_order)
WHERE l.name IN (
    'MACD Signal Cross', 'ADX DI Trend', 'SMA100 Trend', 'LinReg Slope Trend', 'PACC Momentum Trend',
    'RSI Extreme 20/80', 'Stoch D Fade', 'CCI Extreme 200', 'MACD Signal Fade', 'ADX Exhaustion Fade',
    'ATR Quiet RSI', 'SMA Stretch Fade', 'Stoch RSI Combo', 'PACC Reversal', 'EMA RSI Fade'
)
  AND NOT EXISTS (SELECT 1 FROM logic_stops z WHERE z.logic_id = l.id);

-- =====================================================================
-- v47: +8 контртрендовых OsEngine Custom Robots (ещё не в seed)
-- Прокси на индикаторы с calc в PG (NRTR/RAVI/SuperTrend/FI/MI/Aroon/CMO/StdDev нет).
-- FAKE, выключены, все акции, SL 1% security_resume / TP 5% portfolio_ltp_renew.
-- Только INSERT IF NOT EXISTS — копии пользователя и правки не затираются.
-- =====================================================================

INSERT INTO logics (name, account_id, is_enabled, note)
SELECT v.name, a.id, FALSE, v.note
FROM accounts a
JOIN brokers b ON b.id = a.broker_id
CROSS JOIN (VALUES
    (
        'NRTR ROC Fade',
        'Контртрендовая. OsEngine ContrTrendNrtrAndROC; прокси: SMA(24)≈NRTR, RSI≈ROC — long ниже SMA+RSI<30, short выше SMA+RSI>70.'
    ),
    (
        'RAVI BB Fade',
        'Контртрендовая. OsEngine ContrtrendRaviAndBollinger; прокси: ADX<25≈слабый RAVI + отскок BB к середине.'
    ),
    (
        'Stoch Aroon Fade',
        'Контртрендовая. OsEngine ContrtrendStochAndAroon; прокси: ADX≈Aroon strength + Stoch %K экстремум.'
    ),
    (
        'MI SMA Reversal',
        'Контртрендовая. OsEngine ContrtrendStrategyMiAndSma; прокси: ATR GROWTH5≈Mass Index bulge + направление SMA(20).'
    ),
    (
        'SuperTrend CMO Fade',
        'Контртрендовая. OsEngine ContrtrendSuperTrendAndCMO; прокси: EMA(10)≈SuperTrend, RSI≈CMO ±50.'
    ),
    (
        'Force Index Fade',
        'Контртрендовая. OsEngine CounterTrendFI; прокси: MACD HISTOGRAM (знак силы) + RSI.'
    ),
    (
        'BB StdDev Fade',
        'Контртрендовая. OsEngine CountertrendBollingerAndStdDev; прокси: BB + ATR GROWTH5>1 как фильтр StdDev.'
    ),
    (
        'BB Volume Fade',
        'Контртрендовая. OsEngine CountertrendBollingerAndVolumes; прокси: BB + ADX<30 как объёмный/режимный фильтр.'
    )
) AS v(name, note)
WHERE b.code = 'T-BANK' AND a.account_code = 'FAKE-EFF-001'
ON CONFLICT (name) DO NOTHING;

INSERT INTO logic_params (logic_id, param_key, param_value, value_type)
SELECT l.id, v.param_key, v.param_value, v.value_type
FROM logics l
CROSS JOIN (VALUES
    ('timeframe', 'M15', 'text'),
    ('position_size_pct', '10', 'number'),
    ('max_open_positions', '3', 'integer'),
    ('initial_balance', '1000000', 'money'),
    ('current_balance', '1000000', 'money'),
    ('commission_pct', '0.03', 'number'),
    ('cost_method', 'FIFO', 'text'),
    ('stop_loss_timeframe', 'M5', 'text'),
    ('base_annual_rate_pct', '20', 'number'),
    ('rating_lookback_days', '7', 'integer')
) AS v(param_key, param_value, value_type)
WHERE l.name IN (
    'NRTR ROC Fade', 'RAVI BB Fade', 'Stoch Aroon Fade', 'MI SMA Reversal',
    'SuperTrend CMO Fade', 'Force Index Fade', 'BB StdDev Fade', 'BB Volume Fade'
)
ON CONFLICT (logic_id, param_key) DO NOTHING;

INSERT INTO logic_params (logic_id, param_key, param_value, value_type)
SELECT l.id, d.param_key, d.default_value, d.value_type
FROM logics l
CROSS JOIN logic_param_defs d
WHERE l.name IN (
    'NRTR ROC Fade', 'RAVI BB Fade', 'Stoch Aroon Fade', 'MI SMA Reversal',
    'SuperTrend CMO Fade', 'Force Index Fade', 'BB StdDev Fade', 'BB Volume Fade'
)
ON CONFLICT (logic_id, param_key) DO NOTHING;

-- NRTR ROC Fade (ContrTrendNrtrAndROC)
INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('SMA', 'open',  'long',  'counter', '@SMA(period=24,series=VALUE) pp < VALUE', 0),
    ('RSI', 'open',  'long',  'counter', '@RSI(period=14,series=VALUE) VALUE < 30', 1),
    ('SMA', 'close', 'long',  'trend',   '@SMA(period=24,series=VALUE) pp > VALUE', 2),
    ('SMA', 'open',  'short', 'counter', '@SMA(period=24,series=VALUE) pp > VALUE', 3),
    ('RSI', 'open',  'short', 'counter', '@RSI(period=14,series=VALUE) VALUE > 70', 4),
    ('SMA', 'close', 'short', 'trend',   '@SMA(period=24,series=VALUE) pp < VALUE', 5)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'NRTR ROC Fade'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

-- RAVI BB Fade (ContrtrendRaviAndBollinger)
INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('ADX', 'open',  'long',  'counter', '@ADX(period=14,series=ADX) VALUE < 25', 0),
    ('BB',  'open',  'long',  'counter', '@BB(period=21,std_dev=1,series=LOWER) pp < VALUE', 1),
    ('BB',  'close', 'long',  'trend',   '@BB(period=21,std_dev=1,series=MIDDLE) pp > VALUE', 2),
    ('ADX', 'open',  'short', 'counter', '@ADX(period=14,series=ADX) VALUE < 25', 3),
    ('BB',  'open',  'short', 'counter', '@BB(period=21,std_dev=1,series=UPPER) pp > VALUE', 4),
    ('BB',  'close', 'short', 'trend',   '@BB(period=21,std_dev=1,series=MIDDLE) pp < VALUE', 5)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'RAVI BB Fade'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

-- Stoch Aroon Fade (ContrtrendStochAndAroon)
INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('ADX',   'open',  'long',  'counter', '@ADX(period=14,series=ADX) VALUE > 25', 0),
    ('STOCH', 'open',  'long',  'counter', '@STOCH(k_period=9,d_period=5,smooth=3,series=K) VALUE < 30', 1),
    ('ADX',   'close', 'long',  'trend',   '@ADX(period=14,series=ADX) VALUE < 20', 2),
    ('ADX',   'open',  'short', 'counter', '@ADX(period=14,series=ADX) VALUE > 25', 3),
    ('STOCH', 'open',  'short', 'counter', '@STOCH(k_period=9,d_period=5,smooth=3,series=K) VALUE > 80', 4),
    ('ADX',   'close', 'short', 'trend',   '@ADX(period=14,series=ADX) VALUE < 20', 5)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'Stoch Aroon Fade'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

-- MI SMA Reversal (ContrtrendStrategyMiAndSma)
INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('ATR', 'open',  'long',  'counter', '@ATR(period=14,series=GROWTH5) VALUE >= 2', 0),
    ('SMA', 'open',  'long',  'counter', '@SMA(period=20,series=VALUE) pp < VALUE', 1),
    ('SMA', 'close', 'long',  'trend',   '@SMA(period=20,series=VALUE) pp > VALUE', 2),
    ('ATR', 'open',  'short', 'counter', '@ATR(period=14,series=GROWTH5) VALUE >= 2', 3),
    ('SMA', 'open',  'short', 'counter', '@SMA(period=20,series=VALUE) pp > VALUE', 4),
    ('SMA', 'close', 'short', 'trend',   '@SMA(period=20,series=VALUE) pp < VALUE', 5)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'MI SMA Reversal'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

-- SuperTrend CMO Fade (ContrtrendSuperTrendAndCMO)
INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('EMA', 'open',  'long',  'counter', '@EMA(period=10,series=VALUE) pp > VALUE', 0),
    ('RSI', 'open',  'long',  'counter', '@RSI(period=14,series=VALUE) VALUE < 30', 1),
    ('EMA', 'close', 'long',  'trend',   '@EMA(period=10,series=VALUE) pp < VALUE', 2),
    ('EMA', 'open',  'short', 'counter', '@EMA(period=10,series=VALUE) pp < VALUE', 3),
    ('RSI', 'open',  'short', 'counter', '@RSI(period=14,series=VALUE) VALUE > 70', 4),
    ('EMA', 'close', 'short', 'trend',   '@EMA(period=10,series=VALUE) pp > VALUE', 5)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'SuperTrend CMO Fade'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

-- Force Index Fade (CounterTrendFI)
INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('MACD', 'open',  'long',  'counter', '@MACD(fast_period=12,slow_period=26,signal_period=9,series=HISTOGRAM) VALUE < 0', 0),
    ('RSI',  'open',  'long',  'counter', '@RSI(period=14,series=VALUE) VALUE < 40', 1),
    ('RSI',  'close', 'long',  'trend',   '@RSI(period=14,series=VALUE) VALUE > 50', 2),
    ('MACD', 'open',  'short', 'counter', '@MACD(fast_period=12,slow_period=26,signal_period=9,series=HISTOGRAM) VALUE > 0', 3),
    ('RSI',  'open',  'short', 'counter', '@RSI(period=14,series=VALUE) VALUE > 60', 4),
    ('RSI',  'close', 'short', 'trend',   '@RSI(period=14,series=VALUE) VALUE < 50', 5)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'Force Index Fade'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

-- BB StdDev Fade (CountertrendBollingerAndStdDev)
INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('BB',  'open',  'long',  'counter', '@BB(period=21,std_dev=1,series=LOWER) pp <= VALUE', 0),
    ('ATR', 'open',  'long',  'counter', '@ATR(period=14,series=GROWTH5) VALUE > 1', 1),
    ('BB',  'close', 'long',  'trend',   '@BB(period=21,std_dev=1,series=MIDDLE) pp > VALUE', 2),
    ('BB',  'open',  'short', 'counter', '@BB(period=21,std_dev=1,series=UPPER) pp >= VALUE', 3),
    ('ATR', 'open',  'short', 'counter', '@ATR(period=14,series=GROWTH5) VALUE > 1', 4),
    ('BB',  'close', 'short', 'trend',   '@BB(period=21,std_dev=1,series=MIDDLE) pp < VALUE', 5)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'BB StdDev Fade'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

-- BB Volume Fade (CountertrendBollingerAndVolumes)
INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('BB',  'open',  'long',  'counter', '@BB(period=21,std_dev=1,series=LOWER) pp < VALUE', 0),
    ('ADX', 'open',  'long',  'counter', '@ADX(period=14,series=ADX) VALUE < 30', 1),
    ('BB',  'close', 'long',  'trend',   '@BB(period=21,std_dev=1,series=MIDDLE) pp > VALUE', 2),
    ('BB',  'open',  'short', 'counter', '@BB(period=21,std_dev=1,series=UPPER) pp > VALUE', 3),
    ('ADX', 'open',  'short', 'counter', '@ADX(period=14,series=ADX) VALUE < 30', 4),
    ('BB',  'close', 'short', 'trend',   '@BB(period=21,std_dev=1,series=MIDDLE) pp < VALUE', 5)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'BB Volume Fade'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

INSERT INTO logic_securities (logic_id, security_id, display_order)
SELECT l.id, q.security_id, ROW_NUMBER() OVER (PARTITION BY l.id ORDER BY q.sort_key) - 1
FROM logics l
CROSS JOIN LATERAL (
    SELECT DISTINCT ON (s.id)
        s.id AS security_id,
        COALESCE(sp.prefix, s.name) AS sort_key
    FROM securities s
    JOIN security_prefixes sp ON sp.security_id = s.id AND sp.instrument_market = 'stock'
    ORDER BY s.id, sp.prefix
) q
WHERE l.name IN (
    'NRTR ROC Fade', 'RAVI BB Fade', 'Stoch Aroon Fade', 'MI SMA Reversal',
    'SuperTrend CMO Fade', 'Force Index Fade', 'BB StdDev Fade', 'BB Volume Fade'
)
ON CONFLICT (logic_id, security_id) DO NOTHING;

INSERT INTO logic_stops (logic_id, rule_kind, scope_type, value, value_unit, display_order, is_active)
SELECT l.id, v.rule_kind, v.scope_type, v.value, v.value_unit, v.display_order, TRUE
FROM logics l
CROSS JOIN (VALUES
    ('stop_loss',   'security_resume', 1.0, 'percent', 0),
    ('take_profit', 'portfolio_ltp_renew', 5.0, 'percent', 1)
) AS v(rule_kind, scope_type, value, value_unit, display_order)
WHERE l.name IN (
    'NRTR ROC Fade', 'RAVI BB Fade', 'Stoch Aroon Fade', 'MI SMA Reversal',
    'SuperTrend CMO Fade', 'Force Index Fade', 'BB StdDev Fade', 'BB Volume Fade'
)
  AND NOT EXISTS (SELECT 1 FROM logic_stops z WHERE z.logic_id = l.id);

-- =====================================================================
-- v54: install-on-top ensure — все default seed-логики, если отсутствуют.
-- Не затирает копии/правки пользователя (только INSERT … ON CONFLICT DO NOTHING).
-- =====================================================================
INSERT INTO logics (name, account_id, is_enabled, note)
SELECT v.name, a.id, FALSE, v.note
FROM (
    SELECT acc.id
    FROM accounts acc
    JOIN brokers br ON br.id = acc.broker_id
    WHERE br.code = 'T-BANK'
      AND (acc.account_code = 'FAKE-EFF-001' OR lower(acc.account_type::text) = 'fake')
    ORDER BY CASE WHEN acc.account_code = 'FAKE-EFF-001' THEN 0 ELSE 1 END, acc.id
    LIMIT 1
) a
CROSS JOIN (VALUES
    ('SMA Price Cross Demo', 'Демо: пересечение цены и SMA.'),
    ('RSI Mean Reversion', NULL),
    ('Bollinger Bounce', NULL),
    ('Bollinger Breakout', NULL),
    ('MACD Zero Line', NULL),
    ('Stochastic Levels', NULL),
    ('EMA Price Cross', NULL),
    ('Dual MA Trend', NULL),
    ('SMA Stoch Pullback', NULL),
    ('BB Stoch Bounce', NULL),
    ('SMAT3 Trend', NULL),
    ('L1 — лонг, тренд', NULL),
    ('L2 — лонг, боковик', NULL),
    ('L3 — шорт, тренд', NULL),
    ('L4 — шорт, боковик', NULL),
    ('CCI Countertrade', 'Контртрендовая. OsEngine-style CCI fade.'),
    ('LinReg Fade', 'Контртрендовая. Fade по каналу LinReg.'),
    ('LinReg Fade Optimized', 'Как LinReg Fade + OPT(std_dev,10).'),
    ('LinReg Fade Twice Optimized', 'Как LinReg Fade + OPT(std_dev,10)+OPT(period,10).'),
    ('Square Fade', 'Контртрендовая. Fade по каналу SQUARE.'),
    ('ADX Range RSI', NULL),
    ('MACD Hist Fade', NULL),
    ('ATR Spike Reversal', NULL),
    ('MACD Signal Cross', NULL),
    ('ADX DI Trend', NULL),
    ('SMA100 Trend', NULL),
    ('LinReg Slope Trend', NULL),
    ('PACC Momentum Trend', NULL),
    ('RSI Extreme 20/80', NULL),
    ('Stoch D Fade', NULL),
    ('CCI Extreme 200', NULL),
    ('MACD Signal Fade', NULL),
    ('ADX Exhaustion Fade', NULL),
    ('ATR Quiet RSI', NULL),
    ('SMA Stretch Fade', NULL),
    ('Stoch RSI Combo', NULL),
    ('PACC Reversal', NULL),
    ('EMA RSI Fade', NULL),
    ('NRTR ROC Fade', NULL),
    ('RAVI BB Fade', NULL),
    ('Stoch Aroon Fade', NULL),
    ('MI SMA Reversal', NULL),
    ('SuperTrend CMO Fade', NULL),
    ('Force Index Fade', NULL),
    ('BB StdDev Fade', NULL),
    ('BB Volume Fade', NULL)
) AS v(name, note)
ON CONFLICT (name) DO NOTHING;

-- Базовые params для любых seed без ключей (не перезаписывает уже заданные)
INSERT INTO logic_params (logic_id, param_key, param_value, value_type)
SELECT l.id, v.param_key, v.param_value, v.value_type
FROM logics l
CROSS JOIN (VALUES
    ('timeframe', 'M15', 'text'),
    ('position_size_pct', '10', 'number'),
    ('max_open_positions', '3', 'integer'),
    ('initial_balance', '1000000', 'money'),
    ('current_balance', '1000000', 'money'),
    ('commission_pct', '0.03', 'number'),
    ('cost_method', 'FIFO', 'text')
) AS v(param_key, param_value, value_type)
WHERE l.name IN (
    'SMA Price Cross Demo',
    'RSI Mean Reversion', 'Bollinger Bounce', 'Bollinger Breakout', 'MACD Zero Line',
    'Stochastic Levels', 'EMA Price Cross', 'Dual MA Trend', 'SMA Stoch Pullback',
    'BB Stoch Bounce', 'SMAT3 Trend',
    'L1 — лонг, тренд', 'L2 — лонг, боковик', 'L3 — шорт, тренд', 'L4 — шорт, боковик',
    'CCI Countertrade', 'LinReg Fade', 'LinReg Fade Optimized', 'LinReg Fade Twice Optimized', 'Square Fade',
    'ADX Range RSI', 'MACD Hist Fade', 'ATR Spike Reversal',
    'MACD Signal Cross', 'ADX DI Trend', 'SMA100 Trend', 'LinReg Slope Trend', 'PACC Momentum Trend',
    'RSI Extreme 20/80', 'Stoch D Fade', 'CCI Extreme 200', 'MACD Signal Fade', 'ADX Exhaustion Fade',
    'ATR Quiet RSI', 'SMA Stretch Fade', 'Stoch RSI Combo', 'PACC Reversal', 'EMA RSI Fade',
    'NRTR ROC Fade', 'RAVI BB Fade', 'Stoch Aroon Fade', 'MI SMA Reversal',
    'SuperTrend CMO Fade', 'Force Index Fade', 'BB StdDev Fade', 'BB Volume Fade'
)
  AND EXISTS (SELECT 1 FROM logic_param_defs d WHERE d.param_key = v.param_key)
ON CONFLICT (logic_id, param_key) DO NOTHING;

INSERT INTO logic_params (logic_id, param_key, param_value, value_type)
SELECT l.id, 'opt_eval_candles', '200', 'integer'
FROM logics l
WHERE l.name IN ('LinReg Fade Optimized', 'LinReg Fade Twice Optimized')
  AND EXISTS (SELECT 1 FROM logic_param_defs d WHERE d.param_key = 'opt_eval_candles')
ON CONFLICT (logic_id, param_key) DO NOTHING;

-- v56: окно OPT по умолчанию 200 (раньше 20)
UPDATE logic_params
SET param_value = '200',
    value_type = 'integer',
    updated_at = CURRENT_TIMESTAMP
WHERE param_key = 'opt_eval_candles'
  AND param_value IS DISTINCT FROM '200';

-- Сигналы Optimized / Twice, если логику только что создали ensure-блоком
INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('LINREG', 'open',  'long',  'counter', '@LINREG(period=20,std_dev=2,series=LOWER,OPT(std_dev,10)) pp <= VALUE', 0),
    ('LINREG', 'close', 'long',  'trend',   '@LINREG(period=20,std_dev=2,series=MIDDLE,OPT(std_dev,10)) pp >= VALUE', 1),
    ('LINREG', 'open',  'short', 'counter', '@LINREG(period=20,std_dev=2,series=UPPER,OPT(std_dev,10)) pp >= VALUE', 2),
    ('LINREG', 'close', 'short', 'trend',   '@LINREG(period=20,std_dev=2,series=MIDDLE,OPT(std_dev,10)) pp <= VALUE', 3)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'LinReg Fade Optimized'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

INSERT INTO logic_indicator_signals (
    logic_id, indicator_id, position_event, position_side, signal_kind, formula, display_order
)
SELECT l.id, i.id, v.position_event, v.position_side, v.signal_kind, v.formula, v.display_order
FROM logics l
CROSS JOIN (VALUES
    ('LINREG', 'open',  'long',  'counter', '@LINREG(period=20,std_dev=2,series=LOWER,OPT(std_dev,10),OPT(period,10)) pp <= VALUE', 0),
    ('LINREG', 'close', 'long',  'trend',   '@LINREG(period=20,std_dev=2,series=MIDDLE,OPT(std_dev,10),OPT(period,10)) pp >= VALUE', 1),
    ('LINREG', 'open',  'short', 'counter', '@LINREG(period=20,std_dev=2,series=UPPER,OPT(std_dev,10),OPT(period,10)) pp >= VALUE', 2),
    ('LINREG', 'close', 'short', 'trend',   '@LINREG(period=20,std_dev=2,series=MIDDLE,OPT(std_dev,10),OPT(period,10)) pp <= VALUE', 3)
) AS v(ind_code, position_event, position_side, signal_kind, formula, display_order)
JOIN indicators i ON i.code = v.ind_code
WHERE l.name = 'LinReg Fade Twice Optimized'
  AND NOT EXISTS (SELECT 1 FROM logic_indicator_signals z WHERE z.logic_id = l.id);

-- Бумаги: если у seed пусто — все акции; Optimized/Twice предпочитают состав LinReg Fade
INSERT INTO logic_securities (logic_id, security_id, display_order, is_active)
SELECT dst.id, ls.security_id, ls.display_order, ls.is_active
FROM logics src
JOIN logic_securities ls ON ls.logic_id = src.id
JOIN logics dst ON dst.name IN ('LinReg Fade Optimized', 'LinReg Fade Twice Optimized')
WHERE src.name = 'LinReg Fade'
  AND NOT EXISTS (SELECT 1 FROM logic_securities z WHERE z.logic_id = dst.id)
ON CONFLICT (logic_id, security_id) DO NOTHING;

INSERT INTO logic_securities (logic_id, security_id, display_order)
SELECT l.id, q.security_id, ROW_NUMBER() OVER (PARTITION BY l.id ORDER BY q.sort_key) - 1
FROM logics l
CROSS JOIN LATERAL (
    SELECT DISTINCT ON (s.id)
        s.id AS security_id,
        COALESCE(sp.prefix, s.name) AS sort_key
    FROM securities s
    JOIN security_prefixes sp ON sp.security_id = s.id AND sp.instrument_market = 'stock'
    ORDER BY s.id, sp.prefix
) q
WHERE l.name IN (
    'SMA Price Cross Demo',
    'RSI Mean Reversion', 'Bollinger Bounce', 'Bollinger Breakout', 'MACD Zero Line',
    'Stochastic Levels', 'EMA Price Cross', 'Dual MA Trend', 'SMA Stoch Pullback',
    'BB Stoch Bounce', 'SMAT3 Trend',
    'L1 — лонг, тренд', 'L2 — лонг, боковик', 'L3 — шорт, тренд', 'L4 — шорт, боковик',
    'CCI Countertrade', 'LinReg Fade', 'LinReg Fade Optimized', 'LinReg Fade Twice Optimized', 'Square Fade',
    'ADX Range RSI', 'MACD Hist Fade', 'ATR Spike Reversal',
    'MACD Signal Cross', 'ADX DI Trend', 'SMA100 Trend', 'LinReg Slope Trend', 'PACC Momentum Trend',
    'RSI Extreme 20/80', 'Stoch D Fade', 'CCI Extreme 200', 'MACD Signal Fade', 'ADX Exhaustion Fade',
    'ATR Quiet RSI', 'SMA Stretch Fade', 'Stoch RSI Combo', 'PACC Reversal', 'EMA RSI Fade',
    'NRTR ROC Fade', 'RAVI BB Fade', 'Stoch Aroon Fade', 'MI SMA Reversal',
    'SuperTrend CMO Fade', 'Force Index Fade', 'BB StdDev Fade', 'BB Volume Fade'
)
  AND NOT EXISTS (SELECT 1 FROM logic_securities z WHERE z.logic_id = l.id)
ON CONFLICT (logic_id, security_id) DO NOTHING;

-- Облигационные фонды (TLCB/TOFZ/TBRU/SBRB/SBGB): добавить во все логики, у которых уже есть хотя бы одна бумага.
-- Все активны по умолчанию (is_active TRUE). Денежные фонды (TMON/LQDT/SBMM) не включаются.
INSERT INTO logic_securities (logic_id, security_id, display_order, is_active)
SELECT l.id, f.security_id,
       COALESCE(mx.max_order, -1) + ROW_NUMBER() OVER (PARTITION BY l.id ORDER BY f.sort_key) AS display_order,
       TRUE
FROM logics l
JOIN (
    SELECT DISTINCT s.id AS security_id, sp.prefix AS sort_key
    FROM securities s
    JOIN security_prefixes sp ON sp.security_id = s.id AND sp.instrument_market = 'other'
    WHERE sp.prefix IN ('TLCB', 'TOFZ', 'TBRU', 'SBRB', 'SBGB')
) f ON TRUE
LEFT JOIN (
    SELECT logic_id, MAX(display_order) AS max_order
    FROM logic_securities
    GROUP BY logic_id
) mx ON mx.logic_id = l.id
WHERE EXISTS (SELECT 1 FROM logic_securities z WHERE z.logic_id = l.id)
  AND NOT EXISTS (SELECT 1 FROM logic_securities z WHERE z.logic_id = l.id AND z.security_id = f.security_id)
ON CONFLICT (logic_id, security_id) DO NOTHING;

INSERT INTO logic_stops (logic_id, rule_kind, scope_type, value, value_unit, display_order, is_active)
SELECT l.id, v.rule_kind, v.scope_type, v.value, v.value_unit, v.display_order, TRUE
FROM logics l
CROSS JOIN (VALUES
    ('stop_loss',   'security_resume', 1.0, 'percent', 0),
    ('take_profit', 'portfolio_ltp_renew', 5.0, 'percent', 1)
) AS v(rule_kind, scope_type, value, value_unit, display_order)
WHERE l.name IN (
    'SMA Price Cross Demo',
    'RSI Mean Reversion', 'Bollinger Bounce', 'Bollinger Breakout', 'MACD Zero Line',
    'Stochastic Levels', 'EMA Price Cross', 'Dual MA Trend', 'SMA Stoch Pullback',
    'BB Stoch Bounce', 'SMAT3 Trend',
    'L1 — лонг, тренд', 'L2 — лонг, боковик', 'L3 — шорт, тренд', 'L4 — шорт, боковик',
    'CCI Countertrade', 'LinReg Fade', 'LinReg Fade Optimized', 'LinReg Fade Twice Optimized', 'Square Fade',
    'ADX Range RSI', 'MACD Hist Fade', 'ATR Spike Reversal',
    'MACD Signal Cross', 'ADX DI Trend', 'SMA100 Trend', 'LinReg Slope Trend', 'PACC Momentum Trend',
    'RSI Extreme 20/80', 'Stoch D Fade', 'CCI Extreme 200', 'MACD Signal Fade', 'ADX Exhaustion Fade',
    'ATR Quiet RSI', 'SMA Stretch Fade', 'Stoch RSI Combo', 'PACC Reversal', 'EMA RSI Fade',
    'NRTR ROC Fade', 'RAVI BB Fade', 'Stoch Aroon Fade', 'MI SMA Reversal',
    'SuperTrend CMO Fade', 'Force Index Fade', 'BB StdDev Fade', 'BB Volume Fade'
)
  AND NOT EXISTS (SELECT 1 FROM logic_stops z WHERE z.logic_id = l.id);

-- Upgrade (01 re-run): дефолты стопов для всех логик
-- SL → security_resume (бумага×сторона, возобновление при сумме прерывания)
-- TP → portfolio_ltp_renew (линейный TP по портфелю с renew); 3% → 5%
UPDATE logic_stops
SET scope_type = 'security_resume'
WHERE rule_kind = 'stop_loss'
  AND scope_type IS DISTINCT FROM 'security_resume';

UPDATE logic_stops
SET scope_type = 'portfolio_ltp_renew'
WHERE rule_kind = 'take_profit'
  AND scope_type IS DISTINCT FROM 'portfolio_ltp_renew';

UPDATE logic_stops
SET value = 5.0
WHERE rule_kind = 'take_profit'
  AND value_unit = 'percent'
  AND value = 3.0;

-- Логики без стопов — вставить пару дефолтов
INSERT INTO logic_stops (logic_id, rule_kind, scope_type, value, value_unit, display_order, is_active)
SELECT l.id, v.rule_kind, v.scope_type, v.value, v.value_unit, v.display_order, TRUE
FROM logics l
CROSS JOIN (VALUES
    ('stop_loss',   'security_resume', 1.0, 'percent', 0),
    ('take_profit', 'portfolio_ltp_renew', 5.0, 'percent', 1)
) AS v(rule_kind, scope_type, value, value_unit, display_order)
WHERE NOT EXISTS (SELECT 1 FROM logic_stops z WHERE z.logic_id = l.id);

-- Примечания ко всем seed-логикам (тип стратегии + источник)
UPDATE logics l
SET note = v.note
FROM (VALUES
    (
        'SMA Price Cross Demo',
        'Демо-логика проекта. Трендовая по пересечению цены и SMA: long выше средней, short ниже. Для проверки UI и runner, не из OsEngine.'
    ),
    (
        'RSI Mean Reversion',
        'Контртрендовая (mean reversion). OsEngine RsiTrade: покупка в перепроданности RSI<30, продажа в перекупленности RSI>70.'
    ),
    (
        'Bollinger Bounce',
        'Контртрендовая. OsEngine StrategyBollinger: отскок от нижней/верхней полосы BB к середине канала.'
    ),
    (
        'Bollinger Breakout',
        'Трендовая. OsEngine BollingerRevers / пробой: вход по выходу за полосу, выход у середины BB.'
    ),
    (
        'MACD Zero Line',
        'Трендовая. OsEngine MacdTrend (упрощ.): long при MACD>0, short при MACD<0.'
    ),
    (
        'Stochastic Levels',
        'Контртрендовая. OsEngine Stochastic fade: long при %K<20, short при %K>80.'
    ),
    (
        'EMA Price Cross',
        'Трендовая. OsEngine SmaTrendSample на EMA: цена выше EMA — long, ниже — short.'
    ),
    (
        'Dual MA Trend',
        'Трендовая. OsEngine SmaWithAShift: цена выше SMA(20) и EMA(50) — long, ниже обеих — short.'
    ),
    (
        'SMA Stoch Pullback',
        'Смешанная: тренд + контртренд. OsEngine SmaStochastic — фильтр тренда по SMA, вход на откате Stoch.'
    ),
    (
        'BB Stoch Bounce',
        'Контртрендовая (комбо). OsEngine StrategyBollingerAndStochastic: экстремум одновременно по BB и Stoch.'
    ),
    (
        'SMAT3 Trend',
        'Трендовая. Сглаженное тройное SMA (SMAT3): long выше линии, short ниже — тренд по сглаженной средней.'
    ),
    (
        'L1 — лонг, тренд',
        'Трендовая комплексная. Адаптация MultiLogicTradeA FINRESP L1 (SMA, LinReg, ATR, ADX, CCI, MACD). Не OsEngine.'
    ),
    (
        'L2 — лонг, боковик',
        'Контртрендовая / боковик. FINRESP L2 — long в диапазоне, слабый ADX и откат к нижней границе LinReg.'
    ),
    (
        'L3 — шорт, тренд',
        'Трендовая шорт. FINRESP L3 — зеркало L1 для short по тем же фильтрам.'
    ),
    (
        'L4 — шорт, боковик',
        'Контртрендовая / боковик. FINRESP L4 — short в диапазоне.'
    ),
    ('MACD Signal Cross', 'Трендовая. OsEngine MacdLine: long при HISTOGRAM>0 (MACD выше Signal), short при HISTOGRAM<0.'),
    ('ADX DI Trend', 'Трендовая. OsEngine AdxTrade: ADX>25 + направление по SMA(50); выход при ADX<20.'),
    ('SMA100 Trend', 'Трендовая. OsEngine SmaTrendSample (долгая SMA): long выше SMA(100), short ниже.'),
    ('LinReg Slope Trend', 'Трендовая. Следование наклону LinReg + фильтр SMA(20).'),
    ('PACC Momentum Trend', 'Трендовая. Ускорение цены PACC: long при PACC>0, short при PACC<0.'),
    ('RSI Extreme 20/80', 'Контртрендовая. OsEngine RsiTrade (жёсткие уровни): long RSI<20, short RSI>80.'),
    ('Stoch D Fade', 'Контртрендовая. OsEngine Stochastic по %D: long %D<20, short %D>80.'),
    ('CCI Extreme 200', 'Контртрендовая. OsEngine CciTrade (экстремум ±200).'),
    ('MACD Signal Fade', 'Контртрендовая. Fade против гистограммы MACD (зеркало MacdLine).'),
    ('ADX Exhaustion Fade', 'Контртрендовая. ADX>40 + RSI-экстремум — усталость тренда.'),
    ('ATR Quiet RSI', 'Контртрендовая. Низкая волатильность ATR + RSI fade.'),
    ('SMA Stretch Fade', 'Контртрендовая. Отрыв от SMA(20) + RSI — возврат к средней.'),
    ('Stoch RSI Combo', 'Контртрендовая (комбо). Stoch и RSI одновременно в экстремуме.'),
    ('PACC Reversal', 'Контртрендовая. Разворот ускорения PACC + RSI.'),
    ('EMA RSI Fade', 'Контртрендовая. Цена у EMA + RSI — откат к EMA.'),
    ('NRTR ROC Fade', 'Контртрендовая. OsEngine ContrTrendNrtrAndROC; прокси SMA(24)≈NRTR, RSI≈ROC.'),
    ('RAVI BB Fade', 'Контртрендовая. OsEngine ContrtrendRaviAndBollinger; прокси ADX<25 + BB.'),
    ('Stoch Aroon Fade', 'Контртрендовая. OsEngine ContrtrendStochAndAroon; прокси ADX + Stoch %K.'),
    ('MI SMA Reversal', 'Контртрендовая. OsEngine ContrtrendStrategyMiAndSma; прокси ATR GROWTH5 + SMA.'),
    ('SuperTrend CMO Fade', 'Контртрендовая. OsEngine ContrtrendSuperTrendAndCMO; прокси EMA(10) + RSI.'),
    ('Force Index Fade', 'Контртрендовая. OsEngine CounterTrendFI; прокси MACD HISTOGRAM + RSI.'),
    ('BB StdDev Fade', 'Контртрендовая. OsEngine CountertrendBollingerAndStdDev; прокси BB + ATR GROWTH5.'),
    ('BB Volume Fade', 'Контртрендовая. OsEngine CountertrendBollingerAndVolumes; прокси BB + ADX<30.')
) AS v(name, note)
WHERE l.name = v.name
  AND (l.note IS NULL OR btrim(l.note) = '');

-- Сделки по торговой логике (исполнение по сигналам индикаторов)
CREATE TABLE IF NOT EXISTS logic_trades (
    id BIGSERIAL PRIMARY KEY,
    logic_id INTEGER NOT NULL REFERENCES logics(id) ON DELETE CASCADE,
    account_id INTEGER NOT NULL REFERENCES accounts(id) ON DELETE RESTRICT,
    security_id INTEGER NOT NULL REFERENCES securities(id) ON DELETE RESTRICT,
    timeframe_id INTEGER NOT NULL REFERENCES timeframes(id) ON DELETE RESTRICT,
    side_id INTEGER NOT NULL REFERENCES sides(id) ON DELETE RESTRICT,
    action_id INTEGER NOT NULL REFERENCES actions(id) ON DELETE RESTRICT,
    position_event VARCHAR(10) NOT NULL DEFAULT 'open'
        CHECK (position_event IN ('open', 'close')),
    signal_kind VARCHAR(10) NOT NULL CHECK (signal_kind IN ('trend', 'counter', 'cash_fund', 'opt')),
    signal_formula TEXT NOT NULL,
    quantity NUMERIC(20, 6) NOT NULL DEFAULT 1 CHECK (quantity > 0),
    price NUMERIC(18, 6) NOT NULL CHECK (price > 0),
    bar_dt TIMESTAMP NOT NULL,
    executed_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    -- #1083: задержка исполнения = executed_at − закрытие сигнального бара (bar_dt + tf.sec), сек.
    -- NULL — не измерима (EOD/forced-close, где bar_dt пишется текущим временем).
    exec_delay_sec NUMERIC(12, 3),
    is_simulated BOOLEAN NOT NULL DEFAULT FALSE,
    is_fictitious BOOLEAN NOT NULL DEFAULT FALSE,
    is_shadow BOOLEAN NOT NULL DEFAULT FALSE,
    is_test BOOLEAN NOT NULL DEFAULT FALSE,
    run_id BIGINT,
    broker_order_id VARCHAR(100),
    broker_order_missing BOOLEAN NOT NULL DEFAULT FALSE,
    status VARCHAR(20) NOT NULL DEFAULT 'filled'
        CHECK (status IN ('pending', 'submitted', 'filled', 'rejected', 'cancelled')),
    commission NUMERIC(18, 6) NOT NULL DEFAULT 0,
    financial_result NUMERIC(20, 6),
    note TEXT,
    trade_reason TEXT,
    opt_lane TEXT NOT NULL DEFAULT '',
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- #1045: демо-счёт (fake): автоматические сделки логик должны менять остаток
-- так же, как ручные заявки терминала (покупка списывает, продажа зачисляет).
CREATE OR REPLACE FUNCTION logic_trades_demo_cash_trg() RETURNS TRIGGER
LANGUAGE plpgsql AS $$
DECLARE
    v_type TEXT;
    v_side TEXT;
    v_action TEXT;
    v_amount NUMERIC;
    v_commission NUMERIC;
BEGIN
    IF COALESCE(NEW.is_test, TRUE)
       OR COALESCE(NEW.is_shadow, FALSE)
       OR NEW.status NOT IN ('filled', 'submitted')
       OR COALESCE(NEW.opt_lane, '') <> '' THEN
        RETURN NEW;
    END IF;
    SELECT account_type INTO v_type FROM accounts WHERE id = NEW.account_id;
    IF lower(COALESCE(v_type, '')) <> 'fake' THEN
        RETURN NEW;
    END IF;
    SELECT name INTO v_side FROM sides WHERE id = NEW.side_id;
    SELECT name INTO v_action FROM actions WHERE id = NEW.action_id;
    v_amount := COALESCE(NEW.quantity, 0) * COALESCE(NEW.price, 0);
    -- Для симулированных (фейковых) сделок комиссия берётся как в logic_trade_finalize,
    -- чтобы остаток был верным даже если финализация обновит commission позже/отдельно.
    IF COALESCE(NEW.is_simulated, FALSE) THEN
        v_commission := COALESCE(
            logic_trade_calc_commission(NEW.logic_id, v_amount),
            COALESCE(NEW.commission, 0),
            0
        );
    ELSE
        v_commission := COALESCE(NEW.commission, 0);
    END IF;
    IF v_side = 'Open' AND v_action = 'Long' THEN
        UPDATE accounts SET terminal_cash = COALESCE(terminal_cash, 0) - (v_amount + v_commission),
            updated_at = now() WHERE id = NEW.account_id;
    ELSIF v_side = 'Close' AND v_action = 'Long' THEN
        UPDATE accounts SET terminal_cash = COALESCE(terminal_cash, 0) + (v_amount - v_commission),
            updated_at = now() WHERE id = NEW.account_id;
    ELSIF v_side = 'Open' AND v_action = 'Short' THEN
        UPDATE accounts SET terminal_cash = COALESCE(terminal_cash, 0) + (v_amount - v_commission),
            updated_at = now() WHERE id = NEW.account_id;
    ELSIF v_side = 'Close' AND v_action = 'Short' THEN
        UPDATE accounts SET terminal_cash = COALESCE(terminal_cash, 0) - (v_amount + v_commission),
            updated_at = now() WHERE id = NEW.account_id;
    END IF;

    -- #1065: зеркало остатка счёта во все логики этого счёта.
    UPDATE logic_params lp
    SET param_value = (SELECT COALESCE(a.terminal_cash, 0)::TEXT
                       FROM accounts a WHERE a.id = NEW.account_id),
        value_type = 'money',
        updated_at = CURRENT_TIMESTAMP
    WHERE lp.logic_id IN (SELECT l.id FROM logics l WHERE l.account_id = NEW.account_id)
      AND lp.param_key = 'current_balance';
    INSERT INTO logic_params (logic_id, param_key, param_value, value_type)
    SELECT l.id, 'current_balance',
           (SELECT COALESCE(a.terminal_cash, 0)::TEXT FROM accounts a WHERE a.id = NEW.account_id),
           'money'
    FROM logics l
    WHERE l.account_id = NEW.account_id
    ON CONFLICT (logic_id, param_key) DO UPDATE
      SET param_value = EXCLUDED.param_value,
          value_type = EXCLUDED.value_type,
          updated_at = CURRENT_TIMESTAMP;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS logic_trades_demo_cash_ins ON logic_trades;
CREATE TRIGGER logic_trades_demo_cash_ins AFTER INSERT ON logic_trades
    FOR EACH ROW EXECUTE FUNCTION logic_trades_demo_cash_trg();
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE logic_trades ADD COLUMN IF NOT EXISTS logic_id INTEGER REFERENCES logics(id) ON DELETE CASCADE;
ALTER TABLE logic_trades ADD COLUMN IF NOT EXISTS account_id INTEGER REFERENCES accounts(id) ON DELETE RESTRICT;
ALTER TABLE logic_trades ADD COLUMN IF NOT EXISTS security_id INTEGER REFERENCES securities(id) ON DELETE RESTRICT;
ALTER TABLE logic_trades ADD COLUMN IF NOT EXISTS timeframe_id INTEGER REFERENCES timeframes(id) ON DELETE RESTRICT;
ALTER TABLE logic_trades ADD COLUMN IF NOT EXISTS side_id INTEGER REFERENCES sides(id) ON DELETE RESTRICT;
ALTER TABLE logic_trades ADD COLUMN IF NOT EXISTS action_id INTEGER REFERENCES actions(id) ON DELETE RESTRICT;

-- Upgrade: удаление логики должно убирать её сделки (раньше RESTRICT → ошибка FK).
DO $$
BEGIN
    ALTER TABLE logic_trades DROP CONSTRAINT IF EXISTS logic_trades_logic_id_fkey;
    ALTER TABLE logic_trades
      ADD CONSTRAINT logic_trades_logic_id_fkey
      FOREIGN KEY (logic_id) REFERENCES logics(id) ON DELETE CASCADE;
EXCEPTION
    WHEN duplicate_object THEN NULL;
END $$;
ALTER TABLE logic_trades ADD COLUMN IF NOT EXISTS position_event VARCHAR(10) NOT NULL DEFAULT 'open' CHECK (position_event IN ('open', 'close'));
ALTER TABLE logic_trades ADD COLUMN IF NOT EXISTS signal_kind VARCHAR(10) CHECK (signal_kind IN ('trend', 'counter', 'cash_fund', 'opt'));
ALTER TABLE logic_trades ADD COLUMN IF NOT EXISTS signal_formula TEXT;
-- Upgrade: cash_fund (парк) + opt (OPT promote reset closes)
ALTER TABLE logic_trades DROP CONSTRAINT IF EXISTS logic_trades_signal_kind_check;
DO $$
BEGIN
    ALTER TABLE logic_trades ADD CONSTRAINT logic_trades_signal_kind_check
        CHECK (signal_kind IN ('trend', 'counter', 'cash_fund', 'opt'));
EXCEPTION
    WHEN duplicate_object THEN NULL;
END $$;
ALTER TABLE logic_trades ADD COLUMN IF NOT EXISTS quantity NUMERIC(20, 6) NOT NULL DEFAULT 1 CHECK (quantity > 0);
ALTER TABLE logic_trades ADD COLUMN IF NOT EXISTS price NUMERIC(18, 6) CHECK (price > 0);
ALTER TABLE logic_trades ADD COLUMN IF NOT EXISTS bar_dt TIMESTAMP;
ALTER TABLE logic_trades ADD COLUMN IF NOT EXISTS executed_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP;
ALTER TABLE logic_trades ADD COLUMN IF NOT EXISTS exec_delay_sec NUMERIC(12, 3);
ALTER TABLE logic_trades ADD COLUMN IF NOT EXISTS is_simulated BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE logic_trades ADD COLUMN IF NOT EXISTS is_fictitious BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE logic_trades ADD COLUMN IF NOT EXISTS is_shadow BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE logic_trades ADD COLUMN IF NOT EXISTS is_test BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE logic_trades ADD COLUMN IF NOT EXISTS run_id BIGINT;
ALTER TABLE logic_trades ADD COLUMN IF NOT EXISTS broker_order_id VARCHAR(100);
ALTER TABLE logic_trades ADD COLUMN IF NOT EXISTS broker_order_missing BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE logic_trades ADD COLUMN IF NOT EXISTS status VARCHAR(20) NOT NULL DEFAULT 'filled' CHECK (status IN ('pending', 'submitted', 'filled', 'rejected', 'cancelled'));
ALTER TABLE logic_trades ADD COLUMN IF NOT EXISTS commission NUMERIC(18, 6) NOT NULL DEFAULT 0;
ALTER TABLE logic_trades ADD COLUMN IF NOT EXISTS financial_result NUMERIC(20, 6);
ALTER TABLE logic_trades ADD COLUMN IF NOT EXISTS note TEXT;
ALTER TABLE logic_trades ADD COLUMN IF NOT EXISTS trade_reason TEXT;
ALTER TABLE logic_trades ADD COLUMN IF NOT EXISTS opt_lane TEXT NOT NULL DEFAULT '';
ALTER TABLE logic_trades ADD COLUMN IF NOT EXISTS created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP;

-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.




CREATE INDEX IF NOT EXISTS idx_logic_trades_logic_id ON logic_trades(logic_id);
CREATE INDEX IF NOT EXISTS idx_logic_trades_executed_at ON logic_trades(executed_at DESC);
CREATE INDEX IF NOT EXISTS idx_logic_trades_security_id ON logic_trades(security_id);

-- Прогон теста, породивший сделку (NULL = бой / старые записи до v43c)

DO $$
BEGIN
    ALTER TABLE logic_trades ADD CONSTRAINT logic_trades_position_event_check
        CHECK (position_event IN ('open', 'close'));
EXCEPTION
    WHEN duplicate_object THEN NULL;
END $$;

-- Backfill: Close side → position_event=close
UPDATE logic_trades lt
SET position_event = 'close'
FROM sides s
WHERE s.id = lt.side_id AND s.name = 'Close' AND lt.position_event = 'open';

UPDATE logic_trades lt
SET position_event = 'open'
FROM sides s
WHERE s.id = lt.side_id AND s.name = 'Open' AND lt.position_event = 'close';

ALTER TABLE logic_trades DROP CONSTRAINT IF EXISTS logic_trades_logic_id_security_id_signal_kind_bar_dt_key;
DROP INDEX IF EXISTS logic_trades_logic_id_security_id_signal_kind_bar_dt_key;
-- v40: одна сделка на open/close × сторону (action) на баре — сигналы объединяются AND
DROP INDEX IF EXISTS idx_logic_trades_signal_bar_book;
CREATE UNIQUE INDEX IF NOT EXISTS idx_logic_trades_signal_bar_book
    ON logic_trades (logic_id, security_id, position_event, action_id, bar_dt, is_test, is_shadow, opt_lane);

CREATE INDEX IF NOT EXISTS idx_logic_trades_test ON logic_trades(logic_id) WHERE is_test;
CREATE INDEX IF NOT EXISTS idx_logic_trades_opt_lane ON logic_trades(logic_id, opt_lane)
    WHERE opt_lane <> '';

COMMENT ON TABLE logic_trades IS
'Сделки logics: исполнение по logic_indicator_signals; is_simulated — фейковый счёт; is_fictitious — резерв';
COMMENT ON COLUMN logic_trades.is_simulated IS 'TRUE — сделка на фейковом счёте (бумажная торговля)';
COMMENT ON COLUMN logic_trades.is_fictitious IS 'Фиктивная сделка (резерв, заполнение позже)';
COMMENT ON COLUMN logic_trades.is_shadow IS
'Теневая сделка: не влияет на реальный депозит; режим возобновления после стоп-лосса по бумаге';
COMMENT ON COLUMN logic_trades.is_test IS
'TRUE — сделка исторического тестирования (отдельная книга, не смешивается с боевыми и live-теневыми)';
COMMENT ON COLUMN logic_trades.opt_lane IS
'Ветка OPT: пусто = чемпион; иначе напр. std_dev:up или period:down|std_dev:up. Не смешивать с is_shadow/is_test';
COMMENT ON COLUMN logic_trades.trade_reason IS
'Причина сделки: сигнал индикатора, stop_loss/take_profit (тип), market:close_all и т.п.';
COMMENT ON COLUMN logic_trades.bar_dt IS 'Свеча, на которой сработал сигнал';
COMMENT ON COLUMN logic_trades.commission IS 'Комиссия по сделке (фейк/тест: commission_pct % от номинала; real: T-Bank executedCommission/initialCommission)';
COMMENT ON COLUMN logic_trades.financial_result IS 'Итог PnL закрывающей сделки (сумма пакетов); NULL для открытия';
COMMENT ON COLUMN logic_trades.run_id IS
'FK → logic_backtest_runs: прогон теста, породивший сделку; NULL для боевых и legacy';
COMMENT ON COLUMN logic_trades.exec_delay_sec IS
'#1083: задержка исполнения в секундах от закрытия сигнального бара (bar_dt + timeframe.sec) до executed_at; NULL — не измерима (EOD/forced close)';

-- #1083: единая формула задержки исполнения: сигнал = закрытие бара bar_dt + tf.sec.
-- И тест, и бой считаются одной формулой: тест с задержкой 0 даёт 0, а с
-- exec_delay_sec > 0 даёт реальную задержку. Forced close (EOD/stop/close_all)
-- пишет bar_dt как текущее время (не выровненную свечу) → NULL.
CREATE OR REPLACE FUNCTION logic_trades_calc_exec_delay_sec(
    p_bar_dt TIMESTAMP,
    p_executed_at TIMESTAMP,
    p_timeframe_id INTEGER,
    p_is_test BOOLEAN,
    p_signal_formula TEXT,
    p_trade_reason TEXT
)
RETURNS NUMERIC LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_tf_sec INTEGER;
BEGIN
    -- #1083: задержка считается и для теста (executed_at = закрытие бара + задержка).
    IF p_bar_dt IS NULL OR p_executed_at IS NULL THEN
        RETURN NULL;
    END IF;
    IF COALESCE(p_signal_formula, '') LIKE '%eod.close%'
       OR COALESCE(p_trade_reason, '') ~* '(eod|close_all|force|stop_loss|take_profit)' THEN
        RETURN NULL;
    END IF;
    SELECT sec INTO v_tf_sec FROM timeframes WHERE id = p_timeframe_id;
    IF v_tf_sec IS NULL OR v_tf_sec <= 0 THEN
        RETURN NULL;
    END IF;
    IF EXTRACT(SECOND FROM p_bar_dt) <> 0
       OR MOD(EXTRACT(MINUTE FROM p_bar_dt)::INTEGER, GREATEST(1, v_tf_sec / 60)) <> 0 THEN
        RETURN NULL;
    END IF;
    RETURN GREATEST(0, ROUND(EXTRACT(EPOCH FROM
        (p_executed_at - (p_bar_dt + v_tf_sec * INTERVAL '1 second')))::NUMERIC, 3));
END;
$$;

CREATE OR REPLACE FUNCTION logic_trades_exec_delay_trg() RETURNS TRIGGER
LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.exec_delay_sec IS NULL THEN
        NEW.exec_delay_sec := logic_trades_calc_exec_delay_sec(
            NEW.bar_dt, NEW.executed_at, NEW.timeframe_id, NEW.is_test,
            NEW.signal_formula, NEW.trade_reason);
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS logic_trades_exec_delay_trg ON logic_trades;
CREATE TRIGGER logic_trades_exec_delay_trg
    BEFORE INSERT OR UPDATE OF bar_dt, executed_at, timeframe_id, signal_formula, trade_reason
    ON logic_trades FOR EACH ROW EXECUTE FUNCTION logic_trades_exec_delay_trg();

-- #1084: безопасная цена исполнения T-Bank «за штуку».
-- Раньше везде вызывался tbank_order_unit_price; в части развёрнутых БД этой функции
-- нет, и при закрытии позиций падало «function tbank_order_unit_price(jsonb) does not exist»
-- (попадало в общий WHEN undefined_function → сделка rejected).
-- Новый хелпер самодостаточен: не вызывает tbank_order_unit_price, при отсутствии
-- данных возвращает NULL, поэтому закрытие позиций всегда завершается.
CREATE OR REPLACE FUNCTION logic_order_fill_unit_price(p_order JSONB)
RETURNS NUMERIC LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE
    v NUMERIC;
    v_lots NUMERIC;
    v_total NUMERIC;
BEGIN
    IF p_order IS NULL THEN
        RETURN NULL;
    END IF;
    v := parse_tbank_quotation(
        COALESCE(p_order->'averagePositionPrice', p_order->'average_position_price'));
    IF v IS NOT NULL AND v > 0 THEN
        RETURN round(v, 6);
    END IF;
    v := parse_tbank_quotation(
        COALESCE(p_order->'initialSecurityPrice', p_order->'initial_security_price'));
    IF v IS NOT NULL AND v > 0 THEN
        RETURN round(v, 6);
    END IF;
    v := parse_tbank_quotation(p_order->'stages'->0->'price');
    IF v IS NOT NULL AND v > 0 THEN
        RETURN round(v, 6);
    END IF;
    v_lots := COALESCE(
        NULLIF(regexp_replace(
            COALESCE(p_order->>'lotsExecuted', p_order->>'lots_executed', '0'),
            '[^0-9.\-]', '', 'g'
        ), ''), '0')::numeric;
    v_total := parse_tbank_quotation(
        COALESCE(p_order->'executedOrderPrice', p_order->'executed_order_price'));
    IF v_total IS NOT NULL AND v_total > 0 THEN
        IF v_lots > 1 THEN
            RETURN round(v_total / v_lots, 6);
        END IF;
        RETURN round(v_total, 6);
    END IF;
    RETURN NULL;
END;
$$;

COMMENT ON FUNCTION logic_order_fill_unit_price(JSONB) IS
'#1084: безопасная цена T-Bank за штуку; не зависит от tbank_order_unit_price (которой может не быть в БД)';

-- Backfill старых сделок: идемпотентно, считаем только незаполненные строки.
UPDATE logic_trades lt
SET exec_delay_sec = logic_trades_calc_exec_delay_sec(
    lt.bar_dt, lt.executed_at, lt.timeframe_id, lt.is_test,
    lt.signal_formula, lt.trade_reason)
WHERE lt.exec_delay_sec IS NULL;

CREATE TABLE IF NOT EXISTS logic_backtest_runs (
    id BIGSERIAL PRIMARY KEY,
    logic_id INTEGER NOT NULL REFERENCES logics(id) ON DELETE CASCADE,
    date_from DATE NOT NULL,
    date_to DATE NOT NULL,
    status VARCHAR(30) NOT NULL DEFAULT 'pending'
        CHECK (status IN (
            'pending', 'loading_prices', 'loading_indicators', 'running',
            'completed', 'cancelled', 'failed'
        )),
    progress_pct NUMERIC(5, 2) NOT NULL DEFAULT 0,
    phase_message TEXT,
    phase_detail TEXT,
    current_bar_dt TIMESTAMP,
    total_bars INTEGER NOT NULL DEFAULT 0,
    processed_bars INTEGER NOT NULL DEFAULT 0,
    trades_created INTEGER NOT NULL DEFAULT 0,
    test_balance NUMERIC(20, 6),
    -- legacy: раньше случайный ±% сдвиг цены, теперь не используется (см. exec_delay_sec).
    slippage_pct NUMERIC(5, 2) NOT NULL DEFAULT 0,
    -- #1083: задержка исполнения теста в секундах от закрытия сигнального бара; 0 = без задержки.
    exec_delay_sec INTEGER NOT NULL DEFAULT 0,
    -- #1061: галочка в диалоге теста «По окончании теста закрыть все позиции» (по умолчанию включена).
    close_all_at_end BOOLEAN NOT NULL DEFAULT TRUE,
    portfolio_close_pending BOOLEAN NOT NULL DEFAULT FALSE,
    financial_result NUMERIC(20, 6),
    cancel_requested BOOLEAN NOT NULL DEFAULT FALSE,
    error_message TEXT,
    started_at TIMESTAMP,
    finished_at TIMESTAMP,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    last_opt_eval_bar_dt TIMESTAMP,
    opt_grid_config JSONB,
    opt_grid_arms JSONB,
    opt_grid_results JSONB
);

-- #1040: переоценка открытых позиций на каждом баре — equity без «обрыва» в конце.
CREATE TABLE IF NOT EXISTS logic_backtest_equity_points (
    run_id BIGINT NOT NULL REFERENCES logic_backtest_runs(id) ON DELETE CASCADE,
    dt TIMESTAMP NOT NULL,
    equity NUMERIC(20, 6) NOT NULL,
    PRIMARY KEY (run_id, dt)
);

-- Portfolio signals: live equity bars (TF логики) для расчёта индикаторов acts_on='portfolio'
CREATE TABLE IF NOT EXISTS logic_portfolio_equity_bars (
    logic_id INTEGER NOT NULL REFERENCES logics(id) ON DELETE CASCADE,
    timeframe_id INTEGER NOT NULL REFERENCES timeframes(id) ON DELETE CASCADE,
    dt TIMESTAMP NOT NULL,
    open_price NUMERIC(20, 6) NOT NULL,
    high_price NUMERIC(20, 6) NOT NULL,
    low_price NUMERIC(20, 6) NOT NULL,
    close_price NUMERIC(20, 6) NOT NULL,
    PRIMARY KEY (logic_id, timeframe_id, dt)
);
COMMENT ON TABLE logic_portfolio_equity_bars IS
'Свечи equity портфеля логики (acts_on=portfolio): close=equity на закрытом баре, O=prev_close, H=max(O,C), L=min(O,C)';

-- Portfolio signals: флаг ожидания закрытия всего портфеля (live)
CREATE TABLE IF NOT EXISTS logic_portfolio_signal_state (
    logic_id INTEGER PRIMARY KEY REFERENCES logics(id) ON DELETE CASCADE,
    pending BOOLEAN NOT NULL DEFAULT FALSE,
    set_at TIMESTAMP,
    set_bar_dt TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);
COMMENT ON TABLE logic_portfolio_signal_state IS
'Состояние portfolio-сигналов: pending=true после open-сигнала на портфель, сбрасывается при portfolio-close/когда нет не-фондовых позиций';
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS slippage_pct NUMERIC(5, 2) NOT NULL DEFAULT 0;
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS exec_delay_sec INTEGER NOT NULL DEFAULT 0;
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP;
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS close_all_at_end BOOLEAN NOT NULL DEFAULT TRUE;
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS portfolio_close_pending BOOLEAN NOT NULL DEFAULT FALSE;
COMMENT ON COLUMN logic_backtest_runs.close_all_at_end IS
'#1061: последним актом теста закрыть все открытые позиции (галочка в диалоге запуска, default TRUE)';
COMMENT ON COLUMN logic_backtest_runs.exec_delay_sec IS
'#1083: исполнение сделок теста через N секунд после закрытия сигнального бара (вместо случайного ±% проскальзывания); UI default 30';
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS logic_id INTEGER REFERENCES logics(id) ON DELETE CASCADE;
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS date_from DATE;
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS date_to DATE;
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS status VARCHAR(30) NOT NULL DEFAULT 'pending' CHECK (status IN ( 'pending', 'loading_prices', 'loading_indicators', 'running', 'completed', 'cancelled', 'failed' ));
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS progress_pct NUMERIC(5, 2) NOT NULL DEFAULT 0;
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS phase_message TEXT;
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS phase_detail TEXT;
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS current_bar_dt TIMESTAMP;
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS total_bars INTEGER NOT NULL DEFAULT 0;
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS processed_bars INTEGER NOT NULL DEFAULT 0;
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS trades_created INTEGER NOT NULL DEFAULT 0;
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS test_balance NUMERIC(20, 6);
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS financial_result NUMERIC(20, 6);
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS cancel_requested BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS error_message TEXT;
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS portfolio_trading_paused BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS portfolio_equity_peak NUMERIC(20, 6);
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS portfolio_stop_resume_equity NUMERIC(20, 6);
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS portfolio_stop_resume_baseline NUMERIC(20, 6);
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS portfolio_tp_latched BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS portfolio_linear_tp_armed BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS portfolio_linear_tp_peak_equity NUMERIC(20, 6);
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS portfolio_linear_tp_arm_bar_dt TIMESTAMP;
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS portfolio_linear_tp_latched BOOLEAN NOT NULL DEFAULT FALSE;
COMMENT ON COLUMN logic_backtest_runs.portfolio_linear_tp_latched IS
'После LTP close: не взводить снова, пока track% < arm%';
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS started_at TIMESTAMP;
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS finished_at TIMESTAMP;
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP;
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS last_opt_eval_bar_dt TIMESTAMP;
COMMENT ON COLUMN logic_backtest_runs.last_opt_eval_bar_dt IS
'Курсор окна OPT в прогоне теста (отдельно от live last_opt_eval_bar_dt в logic_params)';

-- Offline grid optimization (checkbox «Оптимизировать» next to test): paper opt_lanes, no promote.
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS opt_grid_config JSONB;
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS opt_grid_arms JSONB;
ALTER TABLE logic_backtest_runs ADD COLUMN IF NOT EXISTS opt_grid_results JSONB;
COMMENT ON COLUMN logic_backtest_runs.opt_grid_config IS
'UI grid: {params:[{param_key,base,step,iterations,enabled,...}], max_combos}';
COMMENT ON COLUMN logic_backtest_runs.opt_grid_arms IS
'Prebuilt lanes [{lane, values}] for process_logic_opt_trades (absolute steps, no promote)';
COMMENT ON COLUMN logic_backtest_runs.opt_grid_results IS
'Ranked FinRes after run: [{lane, values, finres, rank, is_champion}]';

-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.




CREATE INDEX IF NOT EXISTS idx_logic_backtest_runs_logic ON logic_backtest_runs(logic_id, created_at DESC);

-- FK logic_trades.run_id после CREATE logic_backtest_runs (порядок таблиц)
DO $$
BEGIN
    ALTER TABLE logic_trades
        ADD CONSTRAINT logic_trades_run_id_fkey
        FOREIGN KEY (run_id) REFERENCES logic_backtest_runs(id) ON DELETE SET NULL;
EXCEPTION
    WHEN duplicate_object THEN NULL;
END $$;

CREATE INDEX IF NOT EXISTS idx_logic_trades_run_id
    ON logic_trades(run_id)
    WHERE run_id IS NOT NULL;

-- Backtest/OPT: filter by logic + run + lane without seq scan as trades grow
CREATE INDEX IF NOT EXISTS idx_logic_trades_test_run_lane
    ON logic_trades(logic_id, run_id, opt_lane)
    WHERE is_test AND NOT is_shadow;

COMMENT ON TABLE logic_backtest_runs IS
'Историческое тестирование: прогресс, период, итог (сделки is_test=TRUE)';

-- v49: archived backtest HTML reports (one row per run_id; rewritten on snapshot/finish)
CREATE TABLE IF NOT EXISTS logic_backtest_reports (
    id BIGSERIAL PRIMARY KEY,
    run_id BIGINT NOT NULL UNIQUE REFERENCES logic_backtest_runs(id) ON DELETE CASCADE,
    logic_id INTEGER NOT NULL REFERENCES logics(id) ON DELETE CASCADE,
    logic_name TEXT NOT NULL DEFAULT '',
    date_from DATE,
    date_to DATE,
    timeframe TEXT,
    run_status VARCHAR(30),
    is_snapshot BOOLEAN NOT NULL DEFAULT FALSE,
    deal_count INTEGER NOT NULL DEFAULT 0,
    net_pnl NUMERIC(20, 6),
    net_pnl_pct NUMERIC(12, 4),
    profit_factor NUMERIC(12, 4),
    max_drawdown_pct NUMERIC(12, 4),
    download_name TEXT,
    summary JSONB NOT NULL DEFAULT '{}'::jsonb,
    html_body TEXT NOT NULL DEFAULT '',
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);
ALTER TABLE logic_backtest_reports ADD COLUMN IF NOT EXISTS run_id BIGINT REFERENCES logic_backtest_runs(id) ON DELETE CASCADE;
ALTER TABLE logic_backtest_reports ADD COLUMN IF NOT EXISTS logic_id INTEGER REFERENCES logics(id) ON DELETE CASCADE;
ALTER TABLE logic_backtest_reports ADD COLUMN IF NOT EXISTS logic_name TEXT NOT NULL DEFAULT '';
ALTER TABLE logic_backtest_reports ADD COLUMN IF NOT EXISTS date_from DATE;
ALTER TABLE logic_backtest_reports ADD COLUMN IF NOT EXISTS date_to DATE;
ALTER TABLE logic_backtest_reports ADD COLUMN IF NOT EXISTS timeframe TEXT;
ALTER TABLE logic_backtest_reports ADD COLUMN IF NOT EXISTS run_status VARCHAR(30);
ALTER TABLE logic_backtest_reports ADD COLUMN IF NOT EXISTS is_snapshot BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE logic_backtest_reports ADD COLUMN IF NOT EXISTS deal_count INTEGER NOT NULL DEFAULT 0;
ALTER TABLE logic_backtest_reports ADD COLUMN IF NOT EXISTS net_pnl NUMERIC(20, 6);
ALTER TABLE logic_backtest_reports ADD COLUMN IF NOT EXISTS net_pnl_pct NUMERIC(12, 4);
ALTER TABLE logic_backtest_reports ADD COLUMN IF NOT EXISTS profit_factor NUMERIC(12, 4);
ALTER TABLE logic_backtest_reports ADD COLUMN IF NOT EXISTS max_drawdown_pct NUMERIC(12, 4);
ALTER TABLE logic_backtest_reports ADD COLUMN IF NOT EXISTS download_name TEXT;
ALTER TABLE logic_backtest_reports ADD COLUMN IF NOT EXISTS summary JSONB NOT NULL DEFAULT '{}'::jsonb;
ALTER TABLE logic_backtest_reports ADD COLUMN IF NOT EXISTS html_body TEXT NOT NULL DEFAULT '';
ALTER TABLE logic_backtest_reports ADD COLUMN IF NOT EXISTS created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP;
ALTER TABLE logic_backtest_reports ADD COLUMN IF NOT EXISTS updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP;

CREATE UNIQUE INDEX IF NOT EXISTS uq_logic_backtest_reports_run
    ON logic_backtest_reports(run_id);
CREATE INDEX IF NOT EXISTS idx_logic_backtest_reports_logic_updated
    ON logic_backtest_reports(logic_id, updated_at DESC);
CREATE INDEX IF NOT EXISTS idx_logic_backtest_reports_updated
    ON logic_backtest_reports(updated_at DESC);

COMMENT ON TABLE logic_backtest_reports IS
'Сохранённые отчёты тестов (HTML+summary). Пишется API вне bar-loop (finish / редкий snapshot).';

-- v52: история баз OPT (снимок при старте теста / promote в бою)
CREATE TABLE IF NOT EXISTS logic_opt_param_history (
    id BIGSERIAL PRIMARY KEY,
    logic_id INTEGER NOT NULL REFERENCES logics(id) ON DELETE CASCADE,
    run_id BIGINT REFERENCES logic_backtest_runs(id) ON DELETE CASCADE,
    bar_dt TIMESTAMP,
    event_kind TEXT NOT NULL CHECK (event_kind IN ('snapshot', 'promote')),
    lane TEXT NOT NULL DEFAULT '',
    params JSONB NOT NULL DEFAULT '{}'::jsonb,
    params_prev JSONB,
    opt_specs JSONB NOT NULL DEFAULT '{}'::jsonb,
    formulas JSONB NOT NULL DEFAULT '[]'::jsonb,
    champion_finres NUMERIC(20, 6),
    winner_finres NUMERIC(20, 6),
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);
ALTER TABLE logic_opt_param_history ADD COLUMN IF NOT EXISTS logic_id INTEGER REFERENCES logics(id) ON DELETE CASCADE;
ALTER TABLE logic_opt_param_history ADD COLUMN IF NOT EXISTS run_id BIGINT REFERENCES logic_backtest_runs(id) ON DELETE CASCADE;
ALTER TABLE logic_opt_param_history ADD COLUMN IF NOT EXISTS bar_dt TIMESTAMP;
ALTER TABLE logic_opt_param_history ADD COLUMN IF NOT EXISTS event_kind TEXT;
ALTER TABLE logic_opt_param_history ADD COLUMN IF NOT EXISTS lane TEXT NOT NULL DEFAULT '';
ALTER TABLE logic_opt_param_history ADD COLUMN IF NOT EXISTS params JSONB NOT NULL DEFAULT '{}'::jsonb;
ALTER TABLE logic_opt_param_history ADD COLUMN IF NOT EXISTS params_prev JSONB;
ALTER TABLE logic_opt_param_history ADD COLUMN IF NOT EXISTS opt_specs JSONB NOT NULL DEFAULT '{}'::jsonb;
ALTER TABLE logic_opt_param_history ADD COLUMN IF NOT EXISTS formulas JSONB NOT NULL DEFAULT '[]'::jsonb;
ALTER TABLE logic_opt_param_history ADD COLUMN IF NOT EXISTS champion_finres NUMERIC(20, 6);
ALTER TABLE logic_opt_param_history ADD COLUMN IF NOT EXISTS winner_finres NUMERIC(20, 6);
ALTER TABLE logic_opt_param_history ADD COLUMN IF NOT EXISTS created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP;

CREATE INDEX IF NOT EXISTS idx_logic_opt_param_history_logic_created
    ON logic_opt_param_history(logic_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_logic_opt_param_history_run
    ON logic_opt_param_history(run_id, created_at ASC)
    WHERE run_id IS NOT NULL;

COMMENT ON TABLE logic_opt_param_history IS
'Снимки и promote баз OPT/формул: для отчёта теста (история или один снимок).';

CREATE TABLE IF NOT EXISTS logic_backtest_security_state (
    run_id BIGINT NOT NULL REFERENCES logic_backtest_runs(id) ON DELETE CASCADE,
    security_id INTEGER NOT NULL REFERENCES securities(id) ON DELETE CASCADE,
    real_trading_paused BOOLEAN NOT NULL DEFAULT FALSE,
    real_trading_paused_long BOOLEAN NOT NULL DEFAULT FALSE,
    real_trading_paused_short BOOLEAN NOT NULL DEFAULT FALSE,
    real_trading_inverted BOOLEAN NOT NULL DEFAULT FALSE,
    stop_resume_equity NUMERIC(20, 6),
    stop_resume_baseline NUMERIC(20, 6),
    stop_resume_equity_long NUMERIC(20, 6),
    stop_resume_baseline_long NUMERIC(20, 6),
    stop_resume_equity_short NUMERIC(20, 6),
    stop_resume_baseline_short NUMERIC(20, 6),
    stop_resume_hwm_long NUMERIC(20, 6),
    stop_resume_hwm_short NUMERIC(20, 6),
    linear_tp_armed BOOLEAN NOT NULL DEFAULT FALSE,
    linear_tp_last_price NUMERIC(18, 6),
    linear_tp_arm_bar_dt TIMESTAMP,
    PRIMARY KEY (run_id, security_id)
);
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE logic_backtest_security_state ADD COLUMN IF NOT EXISTS run_id BIGINT REFERENCES logic_backtest_runs(id) ON DELETE CASCADE;
ALTER TABLE logic_backtest_security_state ADD COLUMN IF NOT EXISTS security_id INTEGER REFERENCES securities(id) ON DELETE CASCADE;
ALTER TABLE logic_backtest_security_state ADD COLUMN IF NOT EXISTS real_trading_paused BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE logic_backtest_security_state ADD COLUMN IF NOT EXISTS real_trading_paused_long BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE logic_backtest_security_state ADD COLUMN IF NOT EXISTS real_trading_paused_short BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE logic_backtest_security_state ADD COLUMN IF NOT EXISTS real_trading_inverted BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE logic_backtest_security_state ADD COLUMN IF NOT EXISTS stop_resume_equity NUMERIC(20, 6);
ALTER TABLE logic_backtest_security_state ADD COLUMN IF NOT EXISTS stop_resume_baseline NUMERIC(20, 6);
ALTER TABLE logic_backtest_security_state ADD COLUMN IF NOT EXISTS stop_resume_equity_long NUMERIC(20, 6);
ALTER TABLE logic_backtest_security_state ADD COLUMN IF NOT EXISTS stop_resume_baseline_long NUMERIC(20, 6);
ALTER TABLE logic_backtest_security_state ADD COLUMN IF NOT EXISTS stop_resume_equity_short NUMERIC(20, 6);
ALTER TABLE logic_backtest_security_state ADD COLUMN IF NOT EXISTS stop_resume_baseline_short NUMERIC(20, 6);
ALTER TABLE logic_backtest_security_state ADD COLUMN IF NOT EXISTS stop_resume_hwm_long NUMERIC(20, 6);
ALTER TABLE logic_backtest_security_state ADD COLUMN IF NOT EXISTS stop_resume_hwm_short NUMERIC(20, 6);
ALTER TABLE logic_backtest_security_state ADD COLUMN IF NOT EXISTS linear_tp_armed BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE logic_backtest_security_state ADD COLUMN IF NOT EXISTS linear_tp_last_price NUMERIC(18, 6);
ALTER TABLE logic_backtest_security_state ADD COLUMN IF NOT EXISTS linear_tp_arm_bar_dt TIMESTAMP;

-- v48: migrate paper-level backtest pause → both sides (once)
UPDATE logic_backtest_security_state
SET
    real_trading_paused_long = TRUE,
    real_trading_paused_short = TRUE,
    stop_resume_equity_long = COALESCE(stop_resume_equity_long, stop_resume_equity),
    stop_resume_baseline_long = COALESCE(stop_resume_baseline_long, stop_resume_baseline),
    stop_resume_equity_short = COALESCE(stop_resume_equity_short, stop_resume_equity),
    stop_resume_baseline_short = COALESCE(stop_resume_baseline_short, stop_resume_baseline)
WHERE COALESCE(real_trading_paused, FALSE)
  AND NOT COALESCE(real_trading_paused_long, FALSE)
  AND NOT COALESCE(real_trading_paused_short, FALSE);

-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.




COMMENT ON TABLE logic_backtest_security_state IS
'Пауза security_resume по бумаге×стороне (long/short) и локальная инверсия security_inversion внутри backtest (не меняет live logic_securities)';
COMMENT ON COLUMN logic_backtest_security_state.real_trading_paused_long IS
'Теневой режим Long внутри backtest после security_resume';
COMMENT ON COLUMN logic_backtest_security_state.real_trading_paused_short IS
'Теневой режим Short внутри backtest после security_resume';


-- Пакеты закрытия (FIFO / средняя): связь продажи с покупками
CREATE TABLE IF NOT EXISTS logic_trade_lots (
    id BIGSERIAL PRIMARY KEY,
    logic_id INTEGER NOT NULL REFERENCES logics(id) ON DELETE CASCADE,
    close_trade_id BIGINT NOT NULL REFERENCES logic_trades(id) ON DELETE CASCADE,
    open_trade_id BIGINT REFERENCES logic_trades(id) ON DELETE SET NULL,
    action_id INTEGER NOT NULL REFERENCES actions(id) ON DELETE RESTRICT,
    cost_method VARCHAR(10) NOT NULL DEFAULT 'FIFO'
        CHECK (cost_method IN ('FIFO', 'AVERAGE')),
    quantity NUMERIC(20, 6) NOT NULL CHECK (quantity > 0),
    close_amount NUMERIC(20, 6) NOT NULL,
    open_amount NUMERIC(20, 6) NOT NULL,
    close_commission NUMERIC(18, 6) NOT NULL DEFAULT 0,
    open_commission NUMERIC(18, 6) NOT NULL DEFAULT 0,
    financial_result NUMERIC(20, 6) NOT NULL,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE logic_trade_lots ADD COLUMN IF NOT EXISTS logic_id INTEGER REFERENCES logics(id) ON DELETE CASCADE;
ALTER TABLE logic_trade_lots ADD COLUMN IF NOT EXISTS close_trade_id BIGINT REFERENCES logic_trades(id) ON DELETE CASCADE;
ALTER TABLE logic_trade_lots ADD COLUMN IF NOT EXISTS open_trade_id BIGINT REFERENCES logic_trades(id) ON DELETE SET NULL;
ALTER TABLE logic_trade_lots ADD COLUMN IF NOT EXISTS action_id INTEGER REFERENCES actions(id) ON DELETE RESTRICT;
ALTER TABLE logic_trade_lots ADD COLUMN IF NOT EXISTS cost_method VARCHAR(10) NOT NULL DEFAULT 'FIFO' CHECK (cost_method IN ('FIFO', 'AVERAGE'));
ALTER TABLE logic_trade_lots ADD COLUMN IF NOT EXISTS quantity NUMERIC(20, 6) CHECK (quantity > 0);
ALTER TABLE logic_trade_lots ADD COLUMN IF NOT EXISTS close_amount NUMERIC(20, 6);
ALTER TABLE logic_trade_lots ADD COLUMN IF NOT EXISTS open_amount NUMERIC(20, 6);
ALTER TABLE logic_trade_lots ADD COLUMN IF NOT EXISTS close_commission NUMERIC(18, 6) NOT NULL DEFAULT 0;
ALTER TABLE logic_trade_lots ADD COLUMN IF NOT EXISTS open_commission NUMERIC(18, 6) NOT NULL DEFAULT 0;
ALTER TABLE logic_trade_lots ADD COLUMN IF NOT EXISTS financial_result NUMERIC(20, 6);
ALTER TABLE logic_trade_lots ADD COLUMN IF NOT EXISTS created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP;

-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.




CREATE INDEX IF NOT EXISTS idx_logic_trade_lots_close ON logic_trade_lots(close_trade_id);
CREATE INDEX IF NOT EXISTS idx_logic_trade_lots_open ON logic_trade_lots(open_trade_id);
CREATE INDEX IF NOT EXISTS idx_logic_trade_lots_logic ON logic_trade_lots(logic_id);

COMMENT ON TABLE logic_trade_lots IS
'Пакеты по сделкам: закрытие → открытие; PnL = доход − расход − комиссии';
COMMENT ON COLUMN logic_trade_lots.open_trade_id IS 'NULL при методе AVERAGE (средняя цена)';

-- ============================================
-- Таблица: futures_expirations (контракты фьючерсов)
-- ============================================
CREATE TABLE IF NOT EXISTS futures_expirations (
    id SERIAL PRIMARY KEY,
    security_id INTEGER NOT NULL REFERENCES securities(id) ON DELETE CASCADE,
    prefix VARCHAR(50) NOT NULL,
    moex_secid VARCHAR(20),
    expiration_date DATE NOT NULL,
    tbank_figi VARCHAR(50),
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE futures_expirations ADD COLUMN IF NOT EXISTS security_id INTEGER REFERENCES securities(id) ON DELETE CASCADE;
ALTER TABLE futures_expirations ADD COLUMN IF NOT EXISTS prefix VARCHAR(50);
ALTER TABLE futures_expirations ADD COLUMN IF NOT EXISTS moex_secid VARCHAR(20);
ALTER TABLE futures_expirations ADD COLUMN IF NOT EXISTS expiration_date DATE;
ALTER TABLE futures_expirations ADD COLUMN IF NOT EXISTS tbank_figi VARCHAR(50);
ALTER TABLE futures_expirations ADD COLUMN IF NOT EXISTS is_active BOOLEAN NOT NULL DEFAULT TRUE;
ALTER TABLE futures_expirations ADD COLUMN IF NOT EXISTS created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP;

-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.




CREATE INDEX IF NOT EXISTS idx_futures_exp_security_id ON futures_expirations(security_id);
CREATE INDEX IF NOT EXISTS idx_futures_exp_prefix ON futures_expirations(prefix);
CREATE INDEX IF NOT EXISTS idx_futures_exp_date ON futures_expirations(expiration_date);
CREATE UNIQUE INDEX IF NOT EXISTS idx_futures_exp_security_prefix ON futures_expirations(security_id, prefix);


COMMENT ON TABLE futures_expirations IS 'Контракты фьючерсов; prefix — SHORTNAME MOEX (CNY-9.26), moex_secid — SECID (CRU6) для T-Bank/MOEX. Sync из MOEX ISS.';

-- Ручной INSERT контрактов не нужен — sync_futures_expirations_from_moex подтягивает список с MOEX.
-- ============================================
-- Таблица: price_load_log (лог загрузки цен)
-- ============================================
CREATE TABLE IF NOT EXISTS price_load_log (
    id BIGSERIAL PRIMARY KEY,
    security_id INTEGER NOT NULL REFERENCES securities(id),
    timeframe_id INTEGER NOT NULL REFERENCES timeframes(id),
    date_from DATE NOT NULL,
    date_to DATE NOT NULL,
    source VARCHAR(20) NOT NULL,
    records_loaded INTEGER DEFAULT 0,
    contract_prefix VARCHAR(50),
    error_message TEXT,
    loaded_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE price_load_log ADD COLUMN IF NOT EXISTS security_id INTEGER REFERENCES securities(id);
ALTER TABLE price_load_log ADD COLUMN IF NOT EXISTS timeframe_id INTEGER REFERENCES timeframes(id);
ALTER TABLE price_load_log ADD COLUMN IF NOT EXISTS date_from DATE;
ALTER TABLE price_load_log ADD COLUMN IF NOT EXISTS date_to DATE;
ALTER TABLE price_load_log ADD COLUMN IF NOT EXISTS source VARCHAR(20);
ALTER TABLE price_load_log ADD COLUMN IF NOT EXISTS records_loaded INTEGER DEFAULT 0;
ALTER TABLE price_load_log ADD COLUMN IF NOT EXISTS contract_prefix VARCHAR(50);
ALTER TABLE price_load_log ADD COLUMN IF NOT EXISTS error_message TEXT;
ALTER TABLE price_load_log ADD COLUMN IF NOT EXISTS loaded_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP;

-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.





CREATE INDEX IF NOT EXISTS idx_price_load_log_security ON price_load_log(security_id, timeframe_id);
CREATE INDEX IF NOT EXISTS idx_price_load_log_loaded_at ON price_load_log(loaded_at);

-- ============================================
-- Таблица: app_tech_log (технический журнал UI/API)
-- ============================================
CREATE TABLE IF NOT EXISTS app_tech_log (
    id BIGSERIAL PRIMARY KEY,
    trace_id UUID NOT NULL DEFAULT gen_random_uuid(),
    span_id VARCHAR(64) NOT NULL,
    parent_span_id VARCHAR(64),
    thread_key VARCHAR(128) NOT NULL,
    source VARCHAR(32) NOT NULL DEFAULT 'web',
    operation VARCHAR(128) NOT NULL,
    phase VARCHAR(16) NOT NULL CHECK (phase IN ('start', 'end', 'event')),
    started_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    finished_at TIMESTAMPTZ,
    duration_ms INTEGER,
    security_id INTEGER REFERENCES securities(id) ON DELETE SET NULL,
    timeframe_id INTEGER REFERENCES timeframes(id) ON DELETE SET NULL,
    logic_id INTEGER REFERENCES logics(id) ON DELETE SET NULL,
    sync_gen INTEGER,
    message TEXT,
    payload JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE app_tech_log ADD COLUMN IF NOT EXISTS trace_id UUID NOT NULL DEFAULT gen_random_uuid();
ALTER TABLE app_tech_log ADD COLUMN IF NOT EXISTS span_id VARCHAR(64);
ALTER TABLE app_tech_log ADD COLUMN IF NOT EXISTS parent_span_id VARCHAR(64);
ALTER TABLE app_tech_log ADD COLUMN IF NOT EXISTS thread_key VARCHAR(128);
ALTER TABLE app_tech_log ADD COLUMN IF NOT EXISTS source VARCHAR(32) NOT NULL DEFAULT 'web';
ALTER TABLE app_tech_log ADD COLUMN IF NOT EXISTS operation VARCHAR(128);
ALTER TABLE app_tech_log ADD COLUMN IF NOT EXISTS phase VARCHAR(16) CHECK (phase IN ('start', 'end', 'event'));
ALTER TABLE app_tech_log ADD COLUMN IF NOT EXISTS started_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP;
ALTER TABLE app_tech_log ADD COLUMN IF NOT EXISTS finished_at TIMESTAMPTZ;
ALTER TABLE app_tech_log ADD COLUMN IF NOT EXISTS duration_ms INTEGER;
ALTER TABLE app_tech_log ADD COLUMN IF NOT EXISTS security_id INTEGER REFERENCES securities(id) ON DELETE SET NULL;
ALTER TABLE app_tech_log ADD COLUMN IF NOT EXISTS timeframe_id INTEGER REFERENCES timeframes(id) ON DELETE SET NULL;
ALTER TABLE app_tech_log ADD COLUMN IF NOT EXISTS logic_id INTEGER REFERENCES logics(id) ON DELETE SET NULL;
ALTER TABLE app_tech_log ADD COLUMN IF NOT EXISTS sync_gen INTEGER;
ALTER TABLE app_tech_log ADD COLUMN IF NOT EXISTS message TEXT;
ALTER TABLE app_tech_log ADD COLUMN IF NOT EXISTS payload JSONB;
ALTER TABLE app_tech_log ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP;

-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.





CREATE INDEX IF NOT EXISTS idx_app_tech_log_created_at ON app_tech_log(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_app_tech_log_trace_id ON app_tech_log(trace_id);
CREATE INDEX IF NOT EXISTS idx_app_tech_log_thread_key ON app_tech_log(thread_key);
CREATE INDEX IF NOT EXISTS idx_app_tech_log_security ON app_tech_log(security_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_app_tech_log_logic_id ON app_tech_log(logic_id, created_at DESC);

COMMENT ON TABLE app_tech_log IS
'Технический журнал проекта: sync графика, trade runner, сигналы, параметры логики (если APP_TECH_LOGGING=1)';
COMMENT ON COLUMN app_tech_log.trace_id IS 'Цепочка одного жеста пользователя (pan/zoom)';
COMMENT ON COLUMN app_tech_log.thread_key IS 'Поток: sec:29:gen:3, logic:1:trade, trade-runner и т.п.';
COMMENT ON COLUMN app_tech_log.logic_id IS 'Торговая логика (trade runner, параметры, enable/disable)';
COMMENT ON COLUMN app_tech_log.phase IS 'start | end | event';

-- ============================================
-- Таблица: app_error_log (журнал ошибок для закладки «Мониторинг системы»)
-- Отдельная от app_tech_log: ошибки/сбои (внешние сервисы, API, БД, процессы), а также
-- «success» — успешные результаты проверки сервисов (кнопка «Пинг»), чтобы пользователь
-- видел, что всё в порядке. Уровни severity (warning < error < fatal) + success.
-- Хранение 24 ч: фоновый планировщик API чистит записи старше суток каждый час (+ на старте).
-- ============================================
CREATE TABLE IF NOT EXISTS app_error_log (
    id BIGSERIAL PRIMARY KEY,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    level VARCHAR(10) NOT NULL DEFAULT 'error'
        CHECK (level IN ('warning', 'error', 'fatal', 'success')),
    source VARCHAR(32) NOT NULL DEFAULT 'api',
    category VARCHAR(32) NOT NULL DEFAULT 'internal',
    code VARCHAR(64),
    message TEXT NOT NULL,
    detail TEXT,
    endpoint TEXT,
    http_status INTEGER,
    method VARCHAR(10),
    trace_id UUID,
    logic_id INTEGER REFERENCES logics(id) ON DELETE SET NULL,
    security_id INTEGER REFERENCES securities(id) ON DELETE SET NULL,
    context JSONB
);
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE app_error_log ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT now();
ALTER TABLE app_error_log ADD COLUMN IF NOT EXISTS level VARCHAR(10) NOT NULL DEFAULT 'error';
ALTER TABLE app_error_log ADD COLUMN IF NOT EXISTS source VARCHAR(32) NOT NULL DEFAULT 'api';
ALTER TABLE app_error_log ADD COLUMN IF NOT EXISTS category VARCHAR(32) NOT NULL DEFAULT 'internal';
ALTER TABLE app_error_log ADD COLUMN IF NOT EXISTS code VARCHAR(64);
ALTER TABLE app_error_log ADD COLUMN IF NOT EXISTS message TEXT;
ALTER TABLE app_error_log ADD COLUMN IF NOT EXISTS detail TEXT;
ALTER TABLE app_error_log ADD COLUMN IF NOT EXISTS endpoint TEXT;
ALTER TABLE app_error_log ADD COLUMN IF NOT EXISTS http_status INTEGER;
ALTER TABLE app_error_log ADD COLUMN IF NOT EXISTS method VARCHAR(10);
ALTER TABLE app_error_log ADD COLUMN IF NOT EXISTS trace_id UUID;
ALTER TABLE app_error_log ADD COLUMN IF NOT EXISTS logic_id INTEGER REFERENCES logics(id) ON DELETE SET NULL;
ALTER TABLE app_error_log ADD COLUMN IF NOT EXISTS security_id INTEGER REFERENCES securities(id) ON DELETE SET NULL;
ALTER TABLE app_error_log ADD COLUMN IF NOT EXISTS context JSONB;
-- Upgrade existing DBs: расширяем CHECK до нового уровня «success» (кнопка «Пинг»).
ALTER TABLE app_error_log DROP CONSTRAINT IF EXISTS app_error_log_level_check;
ALTER TABLE app_error_log ADD CONSTRAINT app_error_log_level_check
    CHECK (level IN ('warning', 'error', 'fatal', 'success'));

CREATE INDEX IF NOT EXISTS idx_app_error_log_created_at ON app_error_log(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_app_error_log_level ON app_error_log(level, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_app_error_log_source ON app_error_log(source, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_app_error_log_category ON app_error_log(category, created_at DESC);

COMMENT ON TABLE app_error_log IS
'Журнал событий для закладки «Мониторинг системы»: сбои внешних сервисов, API, БД и процессов, а также успешные результаты проверки сервисов (кнопка «Пинг», уровень success). Хранение 24 ч';
COMMENT ON COLUMN app_error_log.level IS 'Уровень: warning | error | fatal | success (успешная проверка сервисов)';
COMMENT ON COLUMN app_error_log.source IS 'Источник: api | web | trade-runner | maintenance | tbank | moex | postgresql | process | ping';
COMMENT ON COLUMN app_error_log.category IS 'Категория: http | external | internal | db | runner | signal | process';
COMMENT ON COLUMN app_error_log.code IS 'Код ошибки: HTTP_500, ETIMEDOUT, SQLSTATE и т.п.';
COMMENT ON COLUMN app_error_log.message IS 'Краткое сообщение об ошибке';
COMMENT ON COLUMN app_error_log.detail IS 'Подробности / расшифровка кода';
COMMENT ON COLUMN app_error_log.endpoint IS 'HTTP endpoint, если применимо';
COMMENT ON COLUMN app_error_log.http_status IS 'HTTP-статус, если применимо';
COMMENT ON COLUMN app_error_log.trace_id IS 'Корреляция с app_tech_log';
COMMENT ON COLUMN app_error_log.context IS 'Произвольные поля (params, stack и т.п.)';

-- ============================================
-- Таблица: terminal_state (состояние закладки «Терминал»)
-- Выбранные бумаги (полосы) и прочие настройки UI в одном JSONB.
-- ============================================
CREATE TABLE IF NOT EXISTS terminal_state (
    id BIGSERIAL PRIMARY KEY,
    account_id BIGINT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
    payload JSONB NOT NULL DEFAULT '{"panels": [], "settings": {}}'::jsonb,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE terminal_state ADD COLUMN IF NOT EXISTS account_id BIGINT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE;
ALTER TABLE terminal_state ADD COLUMN IF NOT EXISTS payload JSONB NOT NULL DEFAULT '{"panels": [], "settings": {}}'::jsonb;
ALTER TABLE terminal_state ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT now();
CREATE UNIQUE INDEX IF NOT EXISTS idx_terminal_state_account ON terminal_state(account_id);

COMMENT ON TABLE terminal_state IS
'Состояние закладки «Терминал»: выбранные бумаги (полосы) и прочие настройки для счёта';
COMMENT ON COLUMN terminal_state.account_id IS 'Счёт, для которого хранится состояние (0/пусто — для всех)';
COMMENT ON COLUMN terminal_state.payload IS 'JSON: { "panels": [{ "security_id", "timeframe_id", "chart_height" }], "settings": { ... } }';
COMMENT ON COLUMN terminal_state.updated_at IS 'Время последнего сохранения';

-- Остаток (демо-кэш) фейкового счёта в терминале; у реального — не используется
-- (там источник — живой баланс брокера).
ALTER TABLE accounts ADD COLUMN IF NOT EXISTS terminal_cash NUMERIC(20,6) NOT NULL DEFAULT 0;

-- #1065: фейковый счёт — единственный источник торгового остатка (читается
-- сайзингом логик). Старт 1 000 000 только там, где кассы ещё нет (<= 0):
-- не затираем уже накопленный PnL на удалённом сервере. Идемпотентно.
UPDATE accounts
SET terminal_cash = 1000000,
    updated_at = CURRENT_TIMESTAMP
WHERE lower(COALESCE(account_type, 'fake')) = 'fake'
  AND COALESCE(terminal_cash, 0) <= 0;

-- Сделки, размещённые из закладки «Терминал» (фейк — демо; реальные — ордера T-Bank).
-- По структуре повторяют logic_trades (для отображения блоком «Сделки»).
CREATE TABLE IF NOT EXISTS terminal_trades (
    id              BIGSERIAL PRIMARY KEY,
    account_id      INTEGER NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
    security_id     INTEGER NOT NULL REFERENCES securities(id) ON DELETE RESTRICT,
    direction       VARCHAR(4) NOT NULL CHECK (direction IN ('BUY','SELL')),
    execution       VARCHAR(10) NOT NULL DEFAULT 'market' CHECK (execution IN ('market','limit')),
    quantity        NUMERIC(20,6) NOT NULL CHECK (quantity > 0),
    price           NUMERIC(18,6) NOT NULL CHECK (price > 0),
    amount          NUMERIC(20,6) NOT NULL,
    commission      NUMERIC(20,6) NOT NULL DEFAULT 0,
    status          VARCHAR(20) NOT NULL DEFAULT 'filled'
        CHECK (status IN ('pending','submitted','filled','rejected','cancelled')),
    broker_order_id VARCHAR(100),
    broker_order_missing BOOLEAN NOT NULL DEFAULT FALSE,
    note            TEXT,
    executed_at     TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    created_at      TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_terminal_trades_account_executed
    ON terminal_trades (account_id, executed_at DESC);

-- Миграция для уже развёрнутых БД (CREATE TABLE IF NOT EXISTS не меняет существующую таблицу).
ALTER TABLE terminal_trades ADD COLUMN IF NOT EXISTS commission NUMERIC(20,6) NOT NULL DEFAULT 0;
ALTER TABLE terminal_trades ADD COLUMN IF NOT EXISTS broker_order_missing BOOLEAN NOT NULL DEFAULT FALSE;

COMMENT ON TABLE terminal_trades IS
'Сделки терминала: account_id, бумага, направление, количество, цена, сумма, комиссия, статус';
COMMENT ON COLUMN terminal_trades.broker_order_id IS 'ID заявки T-Bank для реального счёта';
COMMENT ON COLUMN terminal_trades.broker_order_missing IS 'T-Bank вернул 404 Order not found — заявку больше не опрашиваем';
COMMENT ON COLUMN terminal_trades.note IS 'Сообщение/причина отклонения';
COMMENT ON COLUMN terminal_trades.commission IS
'Комиссия сделки, ₽: у фейка — notional × commission_pct, у реального — из ответа T-Bank';

-- Глобальный выбор счёта закладки «Терминал» (сохраняется при перезапуске).
CREATE TABLE IF NOT EXISTS terminal_ui_state (
    id                  SMALLINT PRIMARY KEY CHECK (id = 1),
    selected_account_id INTEGER REFERENCES accounts(id) ON DELETE CASCADE,
    updated_at          TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

COMMENT ON TABLE terminal_ui_state IS
'Глобальное состояние UI терминала: запомненный выбранный счёт';

-- ============================================
-- Дополнительные индексы
-- ============================================
CREATE INDEX IF NOT EXISTS idx_security_types_name ON security_types(name);
CREATE INDEX IF NOT EXISTS idx_exchanges_name ON exchanges(name);
CREATE INDEX IF NOT EXISTS idx_securities_type_id ON securities(security_type_id);
CREATE INDEX IF NOT EXISTS idx_security_prefixes_security_id ON security_prefixes(security_id);
CREATE INDEX IF NOT EXISTS idx_timeframes_tf ON timeframes(tf);
CREATE INDEX IF NOT EXISTS idx_brokers_code ON brokers(code);
CREATE INDEX IF NOT EXISTS idx_indicators_code ON indicators(code);

-- ============================================
-- Комментарии ко всем таблицам и полям (PostgreSQL COMMENT ON)
-- ============================================

-- security_types
COMMENT ON COLUMN security_types.id IS 'Surrogate PK';
COMMENT ON COLUMN security_types.name IS 'Код типа: Stock, Futures, Bond …';
-- exchanges
COMMENT ON COLUMN exchanges.id IS 'Surrogate PK';
COMMENT ON COLUMN exchanges.name IS 'Код площадки: MOEX, SPB';

-- securities
COMMENT ON COLUMN securities.id IS 'Surrogate PK';
COMMENT ON COLUMN securities.name IS 'Полное наименование инструмента (уникально)';
COMMENT ON COLUMN securities.security_type_id IS 'FK → security_types';

-- security_prefixes
COMMENT ON COLUMN security_prefixes.id IS 'Surrogate PK';
COMMENT ON COLUMN security_prefixes.security_id IS 'FK → securities';
COMMENT ON COLUMN security_prefixes.exchange_id IS 'FK → exchanges';
COMMENT ON COLUMN security_prefixes.prefix IS 'Тикер на бирже (SBER, VTBR, Si …)';
COMMENT ON COLUMN security_prefixes.note IS 'Произвольная заметка';

-- timeframes
COMMENT ON COLUMN timeframes.id IS 'Surrogate PK';
COMMENT ON COLUMN timeframes.tf IS 'Код TF: M15, H1, D1 …';
COMMENT ON COLUMN timeframes.full_name IS 'Человекочитаемое название';
COMMENT ON COLUMN timeframes.sec IS 'Длительность одной свечи в секундах';

-- brokers
COMMENT ON TABLE brokers IS 'Брокеры / провайдеры API (T-Bank и др.)';
COMMENT ON COLUMN brokers.id IS 'Surrogate PK';
COMMENT ON COLUMN brokers.code IS 'Уникальный код брокера (T-BANK)';
COMMENT ON COLUMN brokers.name IS 'Отображаемое имя';
COMMENT ON COLUMN brokers.api_url IS 'Базовый URL REST API';
COMMENT ON COLUMN brokers.is_active IS 'Брокер доступен для подключения счетов';

-- accounts
COMMENT ON TABLE accounts IS 'Торговые счета брокера (real / fake); логики привязаны к account_id';
COMMENT ON COLUMN accounts.id IS 'Surrogate PK';
COMMENT ON COLUMN accounts.broker_id IS 'FK → brokers';
COMMENT ON COLUMN accounts.account_code IS 'Код счёта у брокера (уникален в рамках broker_id)';
COMMENT ON COLUMN accounts.name IS 'Имя счёта в UI';
COMMENT ON COLUMN accounts.account_type IS 'real — боевой; fake — бумажная торговля';
COMMENT ON COLUMN accounts.is_efficient IS 'Эффективный (маржинальный) счёт T-Bank';
COMMENT ON COLUMN accounts.token_encrypted IS 'Зашифрованный токен счёта (если отличается от глобального)';
COMMENT ON COLUMN accounts.token_hash IS 'Хеш токена для проверки без расшифровки';
COMMENT ON COLUMN accounts.is_active IS 'Счёт активен';
COMMENT ON COLUMN accounts.updated_at IS 'Дата последнего изменения';

-- prices
COMMENT ON COLUMN prices.id IS 'Surrogate PK';
COMMENT ON COLUMN prices.security_id IS 'FK → securities';
COMMENT ON COLUMN prices.timeframe_id IS 'FK → timeframes';
COMMENT ON COLUMN prices.dt IS 'Open time свечи (UTC/локаль БД)';
COMMENT ON COLUMN prices.open_price IS 'Цена открытия';
COMMENT ON COLUMN prices.high_price IS 'Максимум';
COMMENT ON COLUMN prices.low_price IS 'Минимум';
COMMENT ON COLUMN prices.close_price IS 'Цена закрытия';
COMMENT ON COLUMN prices.volume IS 'Объём в лотах/штуках';
COMMENT ON COLUMN prices.value IS 'Оборот в деньгах (MOEX resample)';

-- parameter_types (глобальные настройки приложения, не per-logic)
COMMENT ON TABLE parameter_types IS 'Справочник типов глобальных параметров (RSI_PERIOD, TBANK_API_TOKEN …)';
COMMENT ON COLUMN parameter_types.id IS 'Surrogate PK';
COMMENT ON COLUMN parameter_types.name IS 'Полное имя параметра';
COMMENT ON COLUMN parameter_types.short_name IS 'Ключ в коде (RSI_PERIOD, TBANK_API_TOKEN)';
COMMENT ON COLUMN parameter_types.value_type IS 'integer | number | boolean | text | secret';
COMMENT ON COLUMN parameter_types.default_value IS 'Значение по умолчанию (текст)';

-- parameter_sets
COMMENT ON TABLE parameter_sets IS 'Наборы глобальных параметров (обычно Default)';
COMMENT ON COLUMN parameter_sets.id IS 'Surrogate PK';
COMMENT ON COLUMN parameter_sets.name IS 'Имя набора (уникально)';

-- parameter_values
COMMENT ON TABLE parameter_values IS 'Значения глобальных parameter_types внутри parameter_sets';
COMMENT ON COLUMN parameter_values.id IS 'Surrogate PK';
COMMENT ON COLUMN parameter_values.parameter_set_id IS 'FK → parameter_sets';
COMMENT ON COLUMN parameter_values.parameter_type_id IS 'FK → parameter_types';
COMMENT ON COLUMN parameter_values.value IS 'Текущее значение (текст)';

-- indicators
COMMENT ON TABLE indicators IS 'Справочник индикаторов: код (SMA, RSI), formula/script, описание';
COMMENT ON COLUMN indicators.id IS 'Surrogate PK';
COMMENT ON COLUMN indicators.code IS 'Короткий код (@SMA в формулах сигналов)';
COMMENT ON COLUMN indicators.name IS 'Полное английское название';
COMMENT ON COLUMN indicators.category IS 'Группа: trend, momentum, volatility …';
COMMENT ON COLUMN indicators.is_active IS 'Индикатор доступен в UI и расчётах';
COMMENT ON COLUMN indicators.created_at IS 'Дата создания';
COMMENT ON COLUMN indicators.sig_trend_def IS 'Шаблон follow (signal_kind=trend): по течению / пробой';
COMMENT ON COLUMN indicators.sig_ct_def IS 'Шаблон fade (signal_kind=counter): против / возврат от края';
COMMENT ON COLUMN indicators.sig_profile IS
'Профиль шаблонов: trend_line | oscillator | channel | zero_line | strength | volume';

-- indicator_value_types
COMMENT ON TABLE indicator_value_types IS 'Линии/серии индикатора: RSI, OVERBOUGHT, MACD, UPPER …';
COMMENT ON COLUMN indicator_value_types.id IS 'Surrogate PK';
COMMENT ON COLUMN indicator_value_types.indicator_id IS 'FK → indicators';
COMMENT ON COLUMN indicator_value_types.code IS 'Код серии в рамках индикатора';
COMMENT ON COLUMN indicator_value_types.name IS 'Отображаемое имя линии';
COMMENT ON COLUMN indicator_value_types.value_type IS 'Тип значения (float …)';
COMMENT ON COLUMN indicator_value_types.is_threshold IS 'TRUE — горизонтальный порог на графике';
COMMENT ON COLUMN indicator_value_types.threshold_value IS 'Значение порога (70 для RSI OVERBOUGHT)';
COMMENT ON COLUMN indicator_value_types.description IS 'Описание серии';
COMMENT ON COLUMN indicator_value_types.display_order IS 'Порядок на графике';
COMMENT ON COLUMN indicator_value_types.created_at IS 'Дата создания';

-- security_indicator_series
COMMENT ON COLUMN security_indicator_series.id IS 'Surrogate PK';
COMMENT ON COLUMN security_indicator_series.security_id IS 'FK → securities';
COMMENT ON COLUMN security_indicator_series.indicator_id IS 'FK → indicators';
COMMENT ON COLUMN security_indicator_series.series_code IS 'Код серии (VALUE, K, D …)';
COMMENT ON COLUMN security_indicator_series.invoke_formula IS 'Формула расчёта: calc_ind_*_array или многочлен pp * (1;-2;1)';
COMMENT ON COLUMN security_indicator_series.param_period IS 'period для SMA/RSI/BB …';
COMMENT ON COLUMN security_indicator_series.param_fast_period IS 'fast_period для MACD';
COMMENT ON COLUMN security_indicator_series.param_slow_period IS 'slow_period для MACD';
COMMENT ON COLUMN security_indicator_series.param_signal_period IS 'signal_period для MACD';
COMMENT ON COLUMN security_indicator_series.param_std_dev IS 'std_dev для Bollinger';
COMMENT ON COLUMN security_indicator_series.param_k_period IS '%K period для STOCH';
COMMENT ON COLUMN security_indicator_series.param_d_period IS '%D period для STOCH';
COMMENT ON COLUMN security_indicator_series.param_smooth IS 'Сглаживание STOCH';
COMMENT ON COLUMN security_indicator_series.point_count IS 'Число баров в массивном расчёте';
COMMENT ON COLUMN security_indicator_series.display_order IS 'Порядок линий на графике';
COMMENT ON COLUMN security_indicator_series.is_active IS 'Серия участвует в sync/calc';
COMMENT ON COLUMN security_indicator_series.created_at IS 'Дата создания';

-- indicator_values
COMMENT ON TABLE indicator_values IS 'Рассчитанные значения индикаторов по бумаге, TF и времени';
COMMENT ON COLUMN indicator_values.id IS 'Surrogate PK';
COMMENT ON COLUMN indicator_values.indicator_id IS 'FK → indicators';
COMMENT ON COLUMN indicator_values.indicator_value_type_id IS 'FK → indicator_value_types (какая линия)';
COMMENT ON COLUMN indicator_values.security_id IS 'FK → securities';
COMMENT ON COLUMN indicator_values.timeframe_id IS 'FK → timeframes';
COMMENT ON COLUMN indicator_values.dt IS 'Open time свечи значения';
COMMENT ON COLUMN indicator_values.value IS 'Числовое значение индикатора';

-- logics (дополнение)
COMMENT ON COLUMN logics.id IS 'Surrogate PK; все дочерние таблицы ссылаются logic_id → logics.id';
COMMENT ON COLUMN logics.note IS 'Примечание: тип стратегии, источник, комментарий в свободной форме';

-- logic_param_defs
COMMENT ON COLUMN logic_param_defs.param_key IS 'Уникальный ключ параметра логики (timeframe, commission_pct …)';
COMMENT ON COLUMN logic_param_defs.name_ru IS 'Подпись в UI';
COMMENT ON COLUMN logic_param_defs.value_type IS 'number | integer | money | boolean | text';
COMMENT ON COLUMN logic_param_defs.default_value IS 'Значение при создании новой логики';
COMMENT ON COLUMN logic_param_defs.description IS 'Подсказка в UI';
COMMENT ON COLUMN logic_param_defs.display_order IS 'Порядок полей в форме параметров';

-- logic_params
COMMENT ON COLUMN logic_params.id IS 'Surrogate PK';
COMMENT ON COLUMN logic_params.logic_id IS 'FK → logics: параметры изолированы по логике';
COMMENT ON COLUMN logic_params.updated_at IS 'Время последнего изменения значения';

-- sides / actions (справочники сделок)
COMMENT ON TABLE sides IS 'Сторона сделки: Open (открытие) | Close (закрытие)';
COMMENT ON COLUMN sides.id IS 'Surrogate PK';
COMMENT ON COLUMN sides.name IS 'Open | Close';

COMMENT ON TABLE actions IS 'Направление позиции: Long | Short';
COMMENT ON COLUMN actions.id IS 'Surrogate PK';
COMMENT ON COLUMN actions.name IS 'Long | Short';

-- logic_indicator_signals (дополнение)
COMMENT ON COLUMN logic_indicator_signals.id IS 'Surrogate PK';
COMMENT ON COLUMN logic_indicator_signals.logic_id IS 'FK → logics';
COMMENT ON COLUMN logic_indicator_signals.indicator_id IS 'FK → indicators';
COMMENT ON COLUMN logic_indicator_signals.display_order IS 'Приоритет проверки сигналов';
COMMENT ON COLUMN logic_indicator_signals.is_active IS 'Сигнал участвует в trade runner';
COMMENT ON COLUMN logic_indicator_signals.created_at IS 'Дата создания';

-- logic_stops (дополнение)
COMMENT ON COLUMN logic_stops.id IS 'Surrogate PK';
COMMENT ON COLUMN logic_stops.logic_id IS 'FK → logics';
COMMENT ON COLUMN logic_stops.value IS 'Величина SL/TP (% или множитель ATR)';
COMMENT ON COLUMN logic_stops.display_order IS 'Порядок применения правил';
COMMENT ON COLUMN logic_stops.is_active IS 'Правило включено';
COMMENT ON COLUMN logic_stops.created_at IS 'Дата создания';

-- logic_securities (дополнение)
COMMENT ON COLUMN logic_securities.id IS 'Surrogate PK';
COMMENT ON COLUMN logic_securities.logic_id IS 'FK → logics';
COMMENT ON COLUMN logic_securities.security_id IS 'FK → securities — бумага в портфеле логики';
COMMENT ON COLUMN logic_securities.is_active IS 'Бумага участвует в торговле/тесте';
COMMENT ON COLUMN logic_securities.real_trading_inverted IS 'Локальная инверсия сигналов по бумаге внутри логики';
COMMENT ON COLUMN logic_securities.stop_resume_triggered_at IS 'Когда сработал security_resume SL';
COMMENT ON COLUMN logic_securities.created_at IS 'Дата добавления в портфель';

-- logic_trades (дополнение)
COMMENT ON COLUMN logic_trades.id IS 'Surrogate PK сделки';
COMMENT ON COLUMN logic_trades.logic_id IS 'FK → logics — все сделки логики здесь';
COMMENT ON COLUMN logic_trades.account_id IS 'FK → accounts — счёт исполнения';
COMMENT ON COLUMN logic_trades.security_id IS 'FK → securities';
COMMENT ON COLUMN logic_trades.timeframe_id IS 'FK → timeframes — TF сигнала';
COMMENT ON COLUMN logic_trades.side_id IS 'FK → sides: Open | Close';
COMMENT ON COLUMN logic_trades.action_id IS 'FK → actions: Long | Short';
COMMENT ON COLUMN logic_trades.position_event IS 'open | close — действие сигнала (копия с logic_indicator_signals)';
COMMENT ON COLUMN logic_trades.signal_kind IS 'trend | counter | cash_fund | opt — сигнал, парк кэша или закрытие OPT promote';
COMMENT ON COLUMN logic_trades.signal_formula IS 'Копия формулы logic_indicator_signals на момент сделки';
COMMENT ON COLUMN logic_trades.quantity IS 'Объём в лотах/штуках';
COMMENT ON COLUMN logic_trades.price IS 'Цена исполнения';
COMMENT ON COLUMN logic_trades.executed_at IS 'Время записи/исполнения';
COMMENT ON COLUMN logic_trades.is_simulated IS 'Бумажная торговля (fake account)';
COMMENT ON COLUMN logic_trades.broker_order_id IS 'ID заявки у брокера (real)';
COMMENT ON COLUMN logic_trades.broker_order_missing IS 'T-Bank вернул 404 Order not found — заявку больше не опрашиваем';
COMMENT ON COLUMN logic_trades.status IS 'pending | submitted | filled | rejected | cancelled';
COMMENT ON COLUMN logic_trades.note IS 'Произвольная заметка';
COMMENT ON COLUMN logic_trades.created_at IS 'Дата создания записи';

-- logic_backtest_runs
COMMENT ON COLUMN logic_backtest_runs.id IS 'Surrogate PK прогона теста';
COMMENT ON COLUMN logic_backtest_runs.logic_id IS 'FK → logics';
COMMENT ON COLUMN logic_backtest_runs.date_from IS 'Начало периода теста';
COMMENT ON COLUMN logic_backtest_runs.date_to IS 'Конец периода теста';
COMMENT ON COLUMN logic_backtest_runs.status IS 'pending | loading_prices | running | completed | …';
COMMENT ON COLUMN logic_backtest_runs.progress_pct IS 'Прогресс 0–100';
COMMENT ON COLUMN logic_backtest_runs.phase_message IS 'Текущая фаза для UI';
COMMENT ON COLUMN logic_backtest_runs.phase_detail IS 'Детали фазы (JSON-текст)';
COMMENT ON COLUMN logic_backtest_runs.current_bar_dt IS 'Обрабатываемая свеча';
COMMENT ON COLUMN logic_backtest_runs.total_bars IS 'Всего баров в прогоне';
COMMENT ON COLUMN logic_backtest_runs.processed_bars IS 'Обработано баров';
COMMENT ON COLUMN logic_backtest_runs.trades_created IS 'Создано test-сделок';
COMMENT ON COLUMN logic_backtest_runs.test_balance IS 'Итоговый баланс в тесте';
COMMENT ON COLUMN logic_backtest_runs.financial_result IS 'Суммарный PnL теста';
COMMENT ON COLUMN logic_backtest_runs.cancel_requested IS 'Запрошена отмена';
COMMENT ON COLUMN logic_backtest_runs.error_message IS 'Текст ошибки при failed';
COMMENT ON COLUMN logic_backtest_runs.started_at IS 'Старт прогона';
COMMENT ON COLUMN logic_backtest_runs.finished_at IS 'Завершение прогона';
COMMENT ON COLUMN logic_backtest_runs.created_at IS 'Создание записи прогона';

-- logic_backtest_security_state
COMMENT ON COLUMN logic_backtest_security_state.run_id IS 'FK → logic_backtest_runs';
COMMENT ON COLUMN logic_backtest_security_state.security_id IS 'FK → securities';
COMMENT ON COLUMN logic_backtest_security_state.real_trading_paused IS 'Теневой режим внутри backtest';
COMMENT ON COLUMN logic_backtest_security_state.real_trading_inverted IS 'Локальная инверсия сигналов по бумаге внутри backtest';
COMMENT ON COLUMN logic_backtest_security_state.stop_resume_equity IS 'Цель возобновления (копия logic_securities)';
COMMENT ON COLUMN logic_backtest_security_state.stop_resume_baseline IS 'База после SL в тесте';

-- logic_trade_lots
COMMENT ON COLUMN logic_trade_lots.id IS 'Surrogate PK пакета закрытия';
COMMENT ON COLUMN logic_trade_lots.logic_id IS 'FK → logics';
COMMENT ON COLUMN logic_trade_lots.close_trade_id IS 'FK → logic_trades (Close)';
COMMENT ON COLUMN logic_trade_lots.action_id IS 'Long | Short — сторона закрываемой позиции';
COMMENT ON COLUMN logic_trade_lots.cost_method IS 'FIFO | AVERAGE — из logic_params.cost_method';
COMMENT ON COLUMN logic_trade_lots.quantity IS 'Объём в пакете';
COMMENT ON COLUMN logic_trade_lots.close_amount IS 'Сумма по цене закрытия';
COMMENT ON COLUMN logic_trade_lots.open_amount IS 'Сумма по цене открытия (FIFO) или средней';
COMMENT ON COLUMN logic_trade_lots.close_commission IS 'Комиссия закрывающей сделки (доля)';
COMMENT ON COLUMN logic_trade_lots.open_commission IS 'Комиссия открывающей сделки (доля)';
COMMENT ON COLUMN logic_trade_lots.financial_result IS 'PnL пакета';
COMMENT ON COLUMN logic_trade_lots.created_at IS 'Дата создания';

-- futures_expirations
COMMENT ON COLUMN futures_expirations.id IS 'Surrogate PK контракта';
COMMENT ON COLUMN futures_expirations.security_id IS 'FK → securities (группа фьючерса)';
COMMENT ON COLUMN futures_expirations.prefix IS 'SHORTNAME MOEX (Si-6.26, CNY-9.26)';
COMMENT ON COLUMN futures_expirations.moex_secid IS 'SECID для API (CRU6, SiM6)';
COMMENT ON COLUMN futures_expirations.expiration_date IS 'Дата экспирации';
COMMENT ON COLUMN futures_expirations.tbank_figi IS 'FIGI контракта в T-Bank';
COMMENT ON COLUMN futures_expirations.is_active IS 'Контракт доступен для загрузки цен';
COMMENT ON COLUMN futures_expirations.created_at IS 'Дата синхронизации';

-- price_load_log
COMMENT ON TABLE price_load_log IS 'Журнал загрузок цен (T-Bank / MOEX): период, источник, результат';
COMMENT ON COLUMN price_load_log.id IS 'Surrogate PK';
COMMENT ON COLUMN price_load_log.security_id IS 'FK → securities';
COMMENT ON COLUMN price_load_log.timeframe_id IS 'FK → timeframes';
COMMENT ON COLUMN price_load_log.date_from IS 'Начало запрошенного периода';
COMMENT ON COLUMN price_load_log.date_to IS 'Конец запрошенного периода';
COMMENT ON COLUMN price_load_log.source IS 'T-BANK | MOEX | …';
COMMENT ON COLUMN price_load_log.records_loaded IS 'Число загруженных свечей';
COMMENT ON COLUMN price_load_log.contract_prefix IS 'Конкретный фьючерсный контракт (если есть)';
COMMENT ON COLUMN price_load_log.error_message IS 'Текст ошибки загрузки';
COMMENT ON COLUMN price_load_log.loaded_at IS 'Время завершения загрузки';

-- app_tech_log (дополнение)
COMMENT ON COLUMN app_tech_log.id IS 'Surrogate PK';
COMMENT ON COLUMN app_tech_log.span_id IS 'Идентификатор span в trace';
COMMENT ON COLUMN app_tech_log.parent_span_id IS 'Родительский span';
COMMENT ON COLUMN app_tech_log.source IS 'web | api | sql';
COMMENT ON COLUMN app_tech_log.operation IS 'Имя операции (run_trade_cycle, backtest.start …)';
COMMENT ON COLUMN app_tech_log.started_at IS 'Начало операции';
COMMENT ON COLUMN app_tech_log.finished_at IS 'Конец операции';
COMMENT ON COLUMN app_tech_log.duration_ms IS 'Длительность, мс';
COMMENT ON COLUMN app_tech_log.security_id IS 'FK → securities (если применимо)';
COMMENT ON COLUMN app_tech_log.timeframe_id IS 'FK → timeframes (если применимо)';
COMMENT ON COLUMN app_tech_log.sync_gen IS 'Поколение sync графика';
COMMENT ON COLUMN app_tech_log.message IS 'Краткое сообщение';
COMMENT ON COLUMN app_tech_log.payload IS 'JSON с деталями';
COMMENT ON COLUMN app_tech_log.created_at IS 'Время записи в журнал';

-- Неторговые периоды MOEX TQBR по умолчанию (если у логики ещё пусто)
INSERT INTO logic_non_trading_intervals (
    logic_id, day_of_week, time_from, time_to, note, display_order, is_active
)
SELECT
    l.id,
    v.day_of_week,
    v.time_from,
    v.time_to,
    v.note,
    v.ord,
    TRUE
FROM logics l
CROSS JOIN (
    VALUES
        (1::SMALLINT, TIME '00:00', TIME '09:59:59', 'Пн до открытия', 1),
        (1::SMALLINT, TIME '18:40', TIME '23:59:59', 'Пн после сессии', 2),
        (2::SMALLINT, TIME '00:00', TIME '09:59:59', 'Вт до открытия', 3),
        (2::SMALLINT, TIME '18:40', TIME '23:59:59', 'Вт после сессии', 4),
        (3::SMALLINT, TIME '00:00', TIME '09:59:59', 'Ср до открытия', 5),
        (3::SMALLINT, TIME '18:40', TIME '23:59:59', 'Ср после сессии', 6),
        (4::SMALLINT, TIME '00:00', TIME '09:59:59', 'Чт до открытия', 7),
        (4::SMALLINT, TIME '18:40', TIME '23:59:59', 'Чт после сессии', 8),
        (5::SMALLINT, TIME '00:00', TIME '09:59:59', 'Пт до открытия', 9),
        (5::SMALLINT, TIME '18:40', TIME '23:59:59', 'Пт после сессии', 10),
        (6::SMALLINT, TIME '00:00', TIME '23:59:59', 'Суббота', 11),
        (7::SMALLINT, TIME '00:00', TIME '23:59:59', 'Воскресенье', 12)
) AS v(day_of_week, time_from, time_to, note, ord)
WHERE NOT EXISTS (
    SELECT 1 FROM logic_non_trading_intervals x WHERE x.logic_id = l.id
);

-- ============================================
-- Тест неиспользуемых индикаторов → рейтинг в справочнике (фоновый, по остаточному принципу)
-- Считается на УЖЕ загруженных ценах, без load_prices. Не путать с рейтингом
-- сигнала на логике (logic_indicator_signals.rating / logic_signal_rating_*).
-- ============================================

-- Сырые сэмплы: одна строка = (индикатор × бумага × ТФ × сторона × тип × тип времени),
-- усреднённый % годовых по всем сигналам этого разреза. Живут сутки.
CREATE TABLE IF NOT EXISTS indicator_rating_sample (
    id SERIAL PRIMARY KEY,
    indicator_id INTEGER NOT NULL REFERENCES indicators(id) ON DELETE CASCADE,
    -- Логика-источник юниверса (информационно; расчёт не зависит от конкретной логики).
    logic_id INTEGER REFERENCES logics(id) ON DELETE SET NULL,
    security_id INTEGER NOT NULL REFERENCES securities(id) ON DELETE CASCADE,
    timeframe_id INTEGER NOT NULL REFERENCES timeframes(id) ON DELETE CASCADE,
    position_side VARCHAR(10) NOT NULL CHECK (position_side IN ('long', 'short')),
    signal_kind VARCHAR(10) NOT NULL CHECK (signal_kind IN ('trend', 'counter')),
    -- Разрез по типу времени бара: рабочий день/выходной × торговая/неторговая сессия.
    time_kind VARCHAR(20) NOT NULL DEFAULT 'workday_trade',
    signals_count INTEGER NOT NULL DEFAULT 0,
    avg_annual_pct NUMERIC(14, 4),
    best_annual_pct NUMERIC(14, 4),
    computed_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);
ALTER TABLE indicator_rating_sample ADD COLUMN IF NOT EXISTS indicator_id INTEGER REFERENCES indicators(id) ON DELETE CASCADE;
ALTER TABLE indicator_rating_sample ADD COLUMN IF NOT EXISTS logic_id INTEGER REFERENCES logics(id) ON DELETE SET NULL;
ALTER TABLE indicator_rating_sample ADD COLUMN IF NOT EXISTS security_id INTEGER REFERENCES securities(id) ON DELETE CASCADE;
ALTER TABLE indicator_rating_sample ADD COLUMN IF NOT EXISTS timeframe_id INTEGER REFERENCES timeframes(id) ON DELETE CASCADE;
ALTER TABLE indicator_rating_sample ADD COLUMN IF NOT EXISTS position_side VARCHAR(10);
ALTER TABLE indicator_rating_sample ADD COLUMN IF NOT EXISTS signal_kind VARCHAR(10);
ALTER TABLE indicator_rating_sample ADD COLUMN IF NOT EXISTS time_kind VARCHAR(20) NOT NULL DEFAULT 'workday_trade';
ALTER TABLE indicator_rating_sample ADD COLUMN IF NOT EXISTS signals_count INTEGER NOT NULL DEFAULT 0;
ALTER TABLE indicator_rating_sample ADD COLUMN IF NOT EXISTS avg_annual_pct NUMERIC(14, 4);
ALTER TABLE indicator_rating_sample ADD COLUMN IF NOT EXISTS best_annual_pct NUMERIC(14, 4);
ALTER TABLE indicator_rating_sample ADD COLUMN IF NOT EXISTS computed_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP;
ALTER TABLE indicator_rating_sample ALTER COLUMN logic_id DROP NOT NULL;

-- Уникальный ключ разреза изменился (добавлен time_kind, убран logic_id) — пересоздаём явно.
DROP INDEX IF EXISTS idx_indicator_rating_sample_unique;
CREATE UNIQUE INDEX IF NOT EXISTS idx_indicator_rating_sample_unique
    ON indicator_rating_sample(indicator_id, security_id, timeframe_id, position_side, signal_kind, time_kind);
CREATE INDEX IF NOT EXISTS idx_indicator_rating_sample_indicator_id ON indicator_rating_sample(indicator_id);
CREATE INDEX IF NOT EXISTS idx_indicator_rating_sample_computed_at ON indicator_rating_sample(computed_at);

COMMENT ON TABLE indicator_rating_sample IS
'Сэмплы теста неиспользуемых индикаторов: усреднённый % годовых по разрезу (индикатор×бумага×ТФ×сторона×тип×тип времени). Очистка старше 24 ч.';
COMMENT ON COLUMN indicator_rating_sample.time_kind IS
'workday_trade | workday_nontrade | weekend_trade | weekend_nontrade (рабочий день/выходной × торговая/неторговая сессия по шаблону MOEX)';

-- Итоговый рейтинг индикатора (текущий): максимум среднего % годовых по логикам и разрезам.
CREATE TABLE IF NOT EXISTS indicator_rating (
    indicator_id INTEGER PRIMARY KEY REFERENCES indicators(id) ON DELETE CASCADE,
    rating NUMERIC(14, 4) NOT NULL DEFAULT 0,
    best_logic_id INTEGER REFERENCES logics(id) ON DELETE SET NULL,
    best_position_side VARCHAR(10),
    best_signal_kind VARCHAR(10),
    best_time_kind VARCHAR(20),
    slices_count INTEGER NOT NULL DEFAULT 0,
    samples_count INTEGER NOT NULL DEFAULT 0,
    avg_annual_pct NUMERIC(14, 4),
    computed_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);
ALTER TABLE indicator_rating ADD COLUMN IF NOT EXISTS rating NUMERIC(14, 4) NOT NULL DEFAULT 0;
ALTER TABLE indicator_rating ADD COLUMN IF NOT EXISTS best_logic_id INTEGER REFERENCES logics(id) ON DELETE SET NULL;
ALTER TABLE indicator_rating ADD COLUMN IF NOT EXISTS best_position_side VARCHAR(10);
ALTER TABLE indicator_rating ADD COLUMN IF NOT EXISTS best_signal_kind VARCHAR(10);
ALTER TABLE indicator_rating ADD COLUMN IF NOT EXISTS best_time_kind VARCHAR(20);
ALTER TABLE indicator_rating ADD COLUMN IF NOT EXISTS slices_count INTEGER NOT NULL DEFAULT 0;
ALTER TABLE indicator_rating ADD COLUMN IF NOT EXISTS samples_count INTEGER NOT NULL DEFAULT 0;
ALTER TABLE indicator_rating ADD COLUMN IF NOT EXISTS avg_annual_pct NUMERIC(14, 4);
ALTER TABLE indicator_rating ADD COLUMN IF NOT EXISTS computed_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP;

CREATE INDEX IF NOT EXISTS idx_indicator_rating_rating ON indicator_rating(rating DESC);

COMMENT ON TABLE indicator_rating IS
'Рейтинг индикатора справочника (% годовых): максимум среднего по логикам и разрезам (сторона × тренд/контр × тип времени). Питает колонку рейтинга в списке индикаторов.';

-- Маркер запуска фонового теста (троттлинг + диагностика).
CREATE TABLE IF NOT EXISTS indicator_rating_run (
    id BOOLEAN PRIMARY KEY DEFAULT TRUE CHECK (id),
    last_run_at TIMESTAMP,
    last_status INTEGER,
    last_message TEXT,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);
INSERT INTO indicator_rating_run (id) VALUES (TRUE) ON CONFLICT (id) DO NOTHING;

COMMENT ON TABLE indicator_rating_run IS 'Маркер фонового теста неиспользуемых индикаторов: время и результат последнего запуска';

-- Троттлинг событийного пересчёта рейтинга по конкретной логике (после её
-- цикла/загрузки цен): последний запуск и статус на каждую логику.
CREATE TABLE IF NOT EXISTS indicator_rating_logic_run (
    logic_id INTEGER PRIMARY KEY REFERENCES logics(id) ON DELETE CASCADE,
    last_run_at TIMESTAMP,
    last_status INTEGER,
    last_message TEXT,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

COMMENT ON TABLE indicator_rating_logic_run IS
'Маркер событийного пересчёта рейтинга индикаторов по логике: время и результат последнего прогона (троттл per-logic)';

-- #1011: троттлинг РУЧНОГО расчёта рейтинга одного индикатора по кнопке в списке.
-- Последний запуск и статус на каждый индикатор.
CREATE TABLE IF NOT EXISTS indicator_rating_manual_run (
    indicator_id INTEGER PRIMARY KEY REFERENCES indicators(id) ON DELETE CASCADE,
    last_run_at TIMESTAMP,
    last_status INTEGER,
    last_message TEXT,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

COMMENT ON TABLE indicator_rating_manual_run IS
'#1011: маркер ручного расчёта рейтинга индикатора по кнопке: время и результат последнего прогона (троттл per-indicator)';

-- #994-доработка: рейтинг индикатора В РАЗРЕЗЕ КАЖДОГО ТАЙМФРЕЙМА + окно расчёта.
-- Питает разворот строки индикатора в списке (по какому ТФ какой рейтинг, на каком
-- окне свечей он посчитан). Пересчитывается вместе с общим indicator_rating.
CREATE TABLE IF NOT EXISTS indicator_rating_timeframe (
    indicator_id INTEGER NOT NULL REFERENCES indicators(id) ON DELETE CASCADE,
    timeframe_id INTEGER NOT NULL REFERENCES timeframes(id) ON DELETE CASCADE,
    rating NUMERIC(14, 4) NOT NULL DEFAULT 0,
    best_position_side VARCHAR(10),
    best_signal_kind VARCHAR(10),
    best_time_kind VARCHAR(20),
    slices_count INTEGER NOT NULL DEFAULT 0,
    samples_count INTEGER NOT NULL DEFAULT 0,
    avg_annual_pct NUMERIC(14, 4),
    bars_count INTEGER NOT NULL DEFAULT 0,
    bars_from TIMESTAMP,
    bars_to TIMESTAMP,
    computed_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (indicator_id, timeframe_id)
);
ALTER TABLE indicator_rating_timeframe ADD COLUMN IF NOT EXISTS rating NUMERIC(14, 4) NOT NULL DEFAULT 0;
ALTER TABLE indicator_rating_timeframe ADD COLUMN IF NOT EXISTS best_position_side VARCHAR(10);
ALTER TABLE indicator_rating_timeframe ADD COLUMN IF NOT EXISTS best_signal_kind VARCHAR(10);
ALTER TABLE indicator_rating_timeframe ADD COLUMN IF NOT EXISTS best_time_kind VARCHAR(20);
ALTER TABLE indicator_rating_timeframe ADD COLUMN IF NOT EXISTS slices_count INTEGER NOT NULL DEFAULT 0;
ALTER TABLE indicator_rating_timeframe ADD COLUMN IF NOT EXISTS samples_count INTEGER NOT NULL DEFAULT 0;
ALTER TABLE indicator_rating_timeframe ADD COLUMN IF NOT EXISTS avg_annual_pct NUMERIC(14, 4);
ALTER TABLE indicator_rating_timeframe ADD COLUMN IF NOT EXISTS bars_count INTEGER NOT NULL DEFAULT 0;
ALTER TABLE indicator_rating_timeframe ADD COLUMN IF NOT EXISTS bars_from TIMESTAMP;
ALTER TABLE indicator_rating_timeframe ADD COLUMN IF NOT EXISTS bars_to TIMESTAMP;
ALTER TABLE indicator_rating_timeframe ADD COLUMN IF NOT EXISTS computed_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP;

CREATE INDEX IF NOT EXISTS idx_indicator_rating_timeframe_rating ON indicator_rating_timeframe(rating DESC);
CREATE INDEX IF NOT EXISTS idx_indicator_rating_timeframe_tf ON indicator_rating_timeframe(timeframe_id);

COMMENT ON TABLE indicator_rating_timeframe IS
'Рейтинг индикатора в разрезе таймфрейма (% годовых): тот же расчёт, что indicator_rating, но отдельно по каждому ТФ + окно свечей (bars_from/bars_to/bars_count). Питает разворот строки индикатора в списке.';
COMMENT ON COLUMN indicator_rating_timeframe.bars_count IS
'Сколько последних свечей ТФ реально участвовало в расчёте (по данным prices, limit p_bars_window)';
COMMENT ON COLUMN indicator_rating_timeframe.bars_from IS
'Начало окна свечей, на котором считался рейтинг по этому ТФ';
COMMENT ON COLUMN indicator_rating_timeframe.bars_to IS
'Конец окна свечей, на котором считался рейтинг по этому ТФ';

-- #1006: универсум бумаг рейтинга (индикатор × ТФ × бумага): по каким именно бумагам
-- считался рейтинг. Переживает очистку indicator_rating_sample (TTL 24 ч) и питает
-- создание логики из лучших рейтингов — в новую логику добавляются все бумаги,
-- участвовавшие в расчёте, а не только бумаги уже существующих логик.
CREATE TABLE IF NOT EXISTS indicator_rating_universe (
    indicator_id INTEGER NOT NULL REFERENCES indicators(id) ON DELETE CASCADE,
    timeframe_id INTEGER NOT NULL REFERENCES timeframes(id) ON DELETE CASCADE,
    security_id INTEGER NOT NULL REFERENCES securities(id) ON DELETE CASCADE,
    logic_id INTEGER REFERENCES logics(id) ON DELETE SET NULL,
    signals_count INTEGER NOT NULL DEFAULT 0,
    computed_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (indicator_id, timeframe_id, security_id)
);
ALTER TABLE indicator_rating_universe ADD COLUMN IF NOT EXISTS logic_id INTEGER REFERENCES logics(id) ON DELETE SET NULL;
ALTER TABLE indicator_rating_universe ADD COLUMN IF NOT EXISTS signals_count INTEGER NOT NULL DEFAULT 0;
ALTER TABLE indicator_rating_universe ADD COLUMN IF NOT EXISTS computed_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP;

CREATE INDEX IF NOT EXISTS idx_indicator_rating_universe_tf ON indicator_rating_universe(timeframe_id);

COMMENT ON TABLE indicator_rating_universe IS
'#1006: универсум бумаг рейтинга индикатора в разрезе ТФ (переживает очистку сэмплов). Питает создание логики из лучших рейтингов — привязывает к новой логике все бумаги, по которым был посчитан рейтинг.';
COMMENT ON COLUMN indicator_rating_universe.signals_count IS
'Сумма сигналов по разрезам этой бумаги в этом ТФ (информационно, из indicator_rating_sample)';

-- ============================================
-- Фоновый предрасчёт индикаторов: профили параметров и состояние
-- ============================================

CREATE TABLE IF NOT EXISTS indicator_param_profiles (
    id SERIAL PRIMARY KEY,
    indicator_id INTEGER NOT NULL REFERENCES indicators(id) ON DELETE CASCADE,
    profile_key VARCHAR(40) NOT NULL DEFAULT 'default',
    param_period INTEGER,
    param_fast_period INTEGER,
    param_slow_period INTEGER,
    param_signal_period INTEGER,
    param_std_dev NUMERIC(10, 4),
    param_k_period INTEGER,
    param_d_period INTEGER,
    param_smooth INTEGER,
    is_default BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT uq_indicator_param_profiles_indicator_key UNIQUE (indicator_id, profile_key)
);

ALTER TABLE indicator_param_profiles ADD COLUMN IF NOT EXISTS indicator_id INTEGER REFERENCES indicators(id) ON DELETE CASCADE;
ALTER TABLE indicator_param_profiles ADD COLUMN IF NOT EXISTS profile_key VARCHAR(40) NOT NULL DEFAULT 'default';
ALTER TABLE indicator_param_profiles ADD COLUMN IF NOT EXISTS param_period INTEGER;
ALTER TABLE indicator_param_profiles ADD COLUMN IF NOT EXISTS param_fast_period INTEGER;
ALTER TABLE indicator_param_profiles ADD COLUMN IF NOT EXISTS param_slow_period INTEGER;
ALTER TABLE indicator_param_profiles ADD COLUMN IF NOT EXISTS param_signal_period INTEGER;
ALTER TABLE indicator_param_profiles ADD COLUMN IF NOT EXISTS param_std_dev NUMERIC(10, 4);
ALTER TABLE indicator_param_profiles ADD COLUMN IF NOT EXISTS param_k_period INTEGER;
ALTER TABLE indicator_param_profiles ADD COLUMN IF NOT EXISTS param_d_period INTEGER;
ALTER TABLE indicator_param_profiles ADD COLUMN IF NOT EXISTS param_smooth INTEGER;
ALTER TABLE indicator_param_profiles ADD COLUMN IF NOT EXISTS is_default BOOLEAN NOT NULL DEFAULT TRUE;
ALTER TABLE indicator_param_profiles ADD COLUMN IF NOT EXISTS created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP;
ALTER TABLE indicator_param_profiles ADD COLUMN IF NOT EXISTS updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP;

CREATE UNIQUE INDEX IF NOT EXISTS uq_indicator_param_profiles_default
    ON indicator_param_profiles(indicator_id)
    WHERE is_default = TRUE;

CREATE INDEX IF NOT EXISTS idx_indicator_param_profiles_lookup
    ON indicator_param_profiles(
        indicator_id, param_period, param_fast_period, param_slow_period, param_signal_period,
        param_std_dev, param_k_period, param_d_period, param_smooth
    );

COMMENT ON TABLE indicator_param_profiles IS
'Профили параметров индикаторов для предрасчёта/хранения значений. По умолчанию используется default/average профиль.';
COMMENT ON COLUMN indicator_param_profiles.profile_key IS
'Ключ профиля (default, avg, custom...). Для фонового предрасчёта используется default.';
COMMENT ON COLUMN indicator_param_profiles.is_default IS
'Профиль по умолчанию/средний для фонового предрасчёта значений индикатора.';

ALTER TABLE indicator_values ADD COLUMN IF NOT EXISTS param_profile_id INTEGER REFERENCES indicator_param_profiles(id) ON DELETE SET NULL;
CREATE INDEX IF NOT EXISTS idx_indicator_values_param_profile_id ON indicator_values(param_profile_id);

ALTER TABLE security_indicator_series ADD COLUMN IF NOT EXISTS param_profile_id INTEGER REFERENCES indicator_param_profiles(id) ON DELETE SET NULL;
CREATE INDEX IF NOT EXISTS idx_security_indicator_series_param_profile_id ON security_indicator_series(param_profile_id);

CREATE TABLE IF NOT EXISTS indicator_precalc_state (
    id BOOLEAN PRIMARY KEY DEFAULT TRUE CHECK (id),
    last_run_at TIMESTAMP,
    last_ok_at TIMESTAMP,
    last_status TEXT,
    last_message TEXT,
    current_activity TEXT,
    cursor_indicator_id INTEGER,
    cursor_security_id INTEGER,
    cursor_timeframe_id INTEGER,
    processed_count INTEGER NOT NULL DEFAULT 0,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

ALTER TABLE indicator_precalc_state ADD COLUMN IF NOT EXISTS current_activity TEXT;

INSERT INTO indicator_precalc_state (id) VALUES (TRUE) ON CONFLICT (id) DO NOTHING;

COMMENT ON TABLE indicator_precalc_state IS
'Состояние фонового предрасчёта значений индикаторов (курсор/статус, прерываемый процесс).';

-- ============================================
-- Таблицы: trainer_sessions / trainer_trades (результаты вкладки «Тренажёр»)
-- Сессии интерактивной посвечной торговли и сделки пользователя.
-- Питают статистический отчёт «Статистика тренировок» (по бумаге / таймфрейму / действиям).
-- Сохраняются клиентом при завершении/перезапуске сессии (upsert по session_key).
-- ============================================
CREATE TABLE IF NOT EXISTS trainer_sessions (
    id BIGSERIAL PRIMARY KEY,
    session_key UUID NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    security_id INTEGER REFERENCES securities(id) ON DELETE SET NULL,
    timeframe_id INTEGER REFERENCES timeframes(id) ON DELETE SET NULL,
    security_name TEXT,
    timeframe_tf VARCHAR(16),
    started_at TIMESTAMP,
    ended_at TIMESTAMP,
    trading_ms BIGINT,
    commission_pct NUMERIC(8, 4) NOT NULL DEFAULT 0,
    exec_delay_sec INTEGER NOT NULL DEFAULT 0,
    finished BOOLEAN NOT NULL DEFAULT FALSE,
    trades_count INTEGER NOT NULL DEFAULT 0,
    wins_count INTEGER NOT NULL DEFAULT 0,
    losses_count INTEGER NOT NULL DEFAULT 0,
    total_pnl NUMERIC(18, 6) NOT NULL DEFAULT 0,
    unrealized_pnl NUMERIC(18, 6) NOT NULL DEFAULT 0,
    total_pnl_with_unrealized NUMERIC(18, 6) NOT NULL DEFAULT 0,
    annual_pct NUMERIC(14, 4),
    avg_holding_ms BIGINT,
    avg_exec_delay_sec NUMERIC(12, 3),
    CONSTRAINT uq_trainer_sessions_key UNIQUE (session_key)
);
-- Upgrade existing DBs: CREATE IF NOT EXISTS does not add columns; keep in sync with CREATE above.
ALTER TABLE trainer_sessions ADD COLUMN IF NOT EXISTS session_key UUID;
ALTER TABLE trainer_sessions ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT now();
ALTER TABLE trainer_sessions ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT now();
ALTER TABLE trainer_sessions ADD COLUMN IF NOT EXISTS security_id INTEGER REFERENCES securities(id) ON DELETE SET NULL;
ALTER TABLE trainer_sessions ADD COLUMN IF NOT EXISTS timeframe_id INTEGER REFERENCES timeframes(id) ON DELETE SET NULL;
ALTER TABLE trainer_sessions ADD COLUMN IF NOT EXISTS security_name TEXT;
ALTER TABLE trainer_sessions ADD COLUMN IF NOT EXISTS timeframe_tf VARCHAR(16);
ALTER TABLE trainer_sessions ADD COLUMN IF NOT EXISTS started_at TIMESTAMP;
ALTER TABLE trainer_sessions ADD COLUMN IF NOT EXISTS ended_at TIMESTAMP;
ALTER TABLE trainer_sessions ADD COLUMN IF NOT EXISTS trading_ms BIGINT;
ALTER TABLE trainer_sessions ADD COLUMN IF NOT EXISTS commission_pct NUMERIC(8, 4) NOT NULL DEFAULT 0;
ALTER TABLE trainer_sessions ADD COLUMN IF NOT EXISTS exec_delay_sec INTEGER NOT NULL DEFAULT 0;
ALTER TABLE trainer_sessions ADD COLUMN IF NOT EXISTS finished BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE trainer_sessions ADD COLUMN IF NOT EXISTS trades_count INTEGER NOT NULL DEFAULT 0;
ALTER TABLE trainer_sessions ADD COLUMN IF NOT EXISTS wins_count INTEGER NOT NULL DEFAULT 0;
ALTER TABLE trainer_sessions ADD COLUMN IF NOT EXISTS losses_count INTEGER NOT NULL DEFAULT 0;
ALTER TABLE trainer_sessions ADD COLUMN IF NOT EXISTS total_pnl NUMERIC(18, 6) NOT NULL DEFAULT 0;
ALTER TABLE trainer_sessions ADD COLUMN IF NOT EXISTS unrealized_pnl NUMERIC(18, 6) NOT NULL DEFAULT 0;
ALTER TABLE trainer_sessions ADD COLUMN IF NOT EXISTS total_pnl_with_unrealized NUMERIC(18, 6) NOT NULL DEFAULT 0;
ALTER TABLE trainer_sessions ADD COLUMN IF NOT EXISTS annual_pct NUMERIC(14, 4);
ALTER TABLE trainer_sessions ADD COLUMN IF NOT EXISTS avg_holding_ms BIGINT;
ALTER TABLE trainer_sessions ADD COLUMN IF NOT EXISTS avg_exec_delay_sec NUMERIC(12, 3);

CREATE INDEX IF NOT EXISTS idx_trainer_sessions_security ON trainer_sessions(security_id);
CREATE INDEX IF NOT EXISTS idx_trainer_sessions_timeframe ON trainer_sessions(timeframe_id);
CREATE INDEX IF NOT EXISTS idx_trainer_sessions_created_at ON trainer_sessions(created_at DESC);

COMMENT ON TABLE trainer_sessions IS
'Сессии вкладки «Тренажёр»: интерактивная посвечная торговля пользователя. Upsert по session_key при завершении/перезапуске; питает статистический отчёт по бумагам/таймфреймам.';
COMMENT ON COLUMN trainer_sessions.session_key IS 'UUID сессии, генерируется клиентом при старте; ключ идемпотентного сохранения';
COMMENT ON COLUMN trainer_sessions.started_at IS 'Время первой свечи воспроизведения (симуляционное время)';
COMMENT ON COLUMN trainer_sessions.ended_at IS 'Время последней показанной свечи (симуляционное время)';
COMMENT ON COLUMN trainer_sessions.trading_ms IS 'Симуляционное время торговли, мс (ended_at - started_at)';
COMMENT ON COLUMN trainer_sessions.total_pnl IS 'Финрез закрытых сделок (пункты, 1 юнит)';
COMMENT ON COLUMN trainer_sessions.unrealized_pnl IS 'Нереализованный финрез открытой позиции на момент сохранения (mark-to-market)';
COMMENT ON COLUMN trainer_sessions.annual_pct IS 'Годовых, % — как в «Итог» тренажёра (по симуляционному времени)';

CREATE TABLE IF NOT EXISTS trainer_trades (
    id BIGSERIAL PRIMARY KEY,
    session_id BIGINT NOT NULL REFERENCES trainer_sessions(id) ON DELETE CASCADE,
    seq INTEGER NOT NULL,
    side VARCHAR(5) NOT NULL CHECK (side IN ('long', 'short')),
    open_dt TIMESTAMP NOT NULL,
    open_price NUMERIC(18, 6) NOT NULL,
    close_dt TIMESTAMP,
    close_price NUMERIC(18, 6),
    commission NUMERIC(18, 6) NOT NULL DEFAULT 0,
    pnl NUMERIC(18, 6),
    pnl_pct NUMERIC(14, 4),
    annual_pct NUMERIC(14, 4),
    holding_ms BIGINT,
    is_open BOOLEAN NOT NULL DEFAULT FALSE,
    CONSTRAINT uq_trainer_trades_session_seq UNIQUE (session_id, seq)
);
ALTER TABLE trainer_trades ADD COLUMN IF NOT EXISTS session_id BIGINT REFERENCES trainer_sessions(id) ON DELETE CASCADE;
ALTER TABLE trainer_trades ADD COLUMN IF NOT EXISTS seq INTEGER;
ALTER TABLE trainer_trades ADD COLUMN IF NOT EXISTS side VARCHAR(5);
ALTER TABLE trainer_trades ADD COLUMN IF NOT EXISTS open_dt TIMESTAMP;
ALTER TABLE trainer_trades ADD COLUMN IF NOT EXISTS open_price NUMERIC(18, 6);
ALTER TABLE trainer_trades ADD COLUMN IF NOT EXISTS close_dt TIMESTAMP;
ALTER TABLE trainer_trades ADD COLUMN IF NOT EXISTS close_price NUMERIC(18, 6);
ALTER TABLE trainer_trades ADD COLUMN IF NOT EXISTS commission NUMERIC(18, 6) NOT NULL DEFAULT 0;
ALTER TABLE trainer_trades ADD COLUMN IF NOT EXISTS pnl NUMERIC(18, 6);
ALTER TABLE trainer_trades ADD COLUMN IF NOT EXISTS pnl_pct NUMERIC(14, 4);
ALTER TABLE trainer_trades ADD COLUMN IF NOT EXISTS annual_pct NUMERIC(14, 4);
ALTER TABLE trainer_trades ADD COLUMN IF NOT EXISTS holding_ms BIGINT;
ALTER TABLE trainer_trades ADD COLUMN IF NOT EXISTS is_open BOOLEAN NOT NULL DEFAULT FALSE;

CREATE INDEX IF NOT EXISTS idx_trainer_trades_session ON trainer_trades(session_id);

COMMENT ON TABLE trainer_trades IS
'Сделки пользователя в сессии тренажёра (1 юнит). is_open=TRUE — mark-to-market строка ещё открытой позиции на момент сохранения.';
COMMENT ON COLUMN trainer_trades.seq IS 'Порядковый номер сделки в сессии (хронологически, с 1)';
COMMENT ON COLUMN trainer_trades.pnl IS 'Финрез сделки в пунктах после комиссии; для is_open — нереализованный PnL';
COMMENT ON COLUMN trainer_trades.holding_ms IS 'Время удержания позиции, мс (симуляционное)';

-- ============================================
-- Готово: шаг 1 завершён
-- ============================================
