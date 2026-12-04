-- ============================================
-- Trade runner: оценка сигналов и logic_trades (PostgreSQL)
-- Вставляется в 02 перед @optional-pgcron-block
-- ============================================

CREATE OR REPLACE FUNCTION get_logic_param_text(p_logic_id INTEGER, p_param_key TEXT)
RETURNS TEXT
LANGUAGE sql STABLE AS $$
    SELECT lp.param_value
    FROM logic_params lp
    WHERE lp.logic_id = p_logic_id AND lp.param_key = p_param_key
    LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION get_logic_param_numeric(p_logic_id INTEGER, p_param_key TEXT, p_default NUMERIC)
RETURNS NUMERIC
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_raw TEXT;
    v_num NUMERIC;
BEGIN
    v_raw := btrim(COALESCE(get_logic_param_text(p_logic_id, p_param_key), ''));
    IF v_raw = '' THEN
        RETURN p_default;
    END IF;
    v_num := replace(v_raw, ',', '.')::NUMERIC;
    IF v_num IS NULL THEN
        RETURN p_default;
    END IF;
    RETURN v_num;
END;
$$;

CREATE OR REPLACE FUNCTION logic_order_execution(p_logic_id INTEGER)
RETURNS TEXT
LANGUAGE sql STABLE AS $$
    SELECT CASE
        WHEN lower(btrim(COALESCE(get_logic_param_text(p_logic_id, 'order_execution'), 'market')))
             IN ('limit', 'l', 'order_type_limit')
        THEN 'limit'
        ELSE 'market'
    END;
$$;

COMMENT ON FUNCTION logic_order_execution(INTEGER) IS
'Тип исполнения заявок логики: market (по умолчанию) или limit — из logic_params.order_execution';

CREATE OR REPLACE FUNCTION logic_resolve_timeframe_id(p_logic_id INTEGER)
RETURNS INTEGER
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_tf TEXT;
    v_id INTEGER;
BEGIN
    v_tf := upper(btrim(COALESCE(get_logic_param_text(p_logic_id, 'timeframe'), 'M15')));
    SELECT t.id INTO v_id
    FROM timeframes t
    WHERE upper(t.tf) = v_tf AND COALESCE(t.is_active, TRUE)
    ORDER BY t.sec
    LIMIT 1;
    IF v_id IS NULL THEN
        SELECT t.id INTO v_id FROM timeframes t WHERE upper(t.tf) = 'M15' LIMIT 1;
    END IF;
    RETURN v_id;
END;
$$;

COMMENT ON FUNCTION logic_resolve_timeframe_id(INTEGER) IS
'timeframe_id из logic_params.timeframe (код TF, по умолчанию M15)';

CREATE OR REPLACE FUNCTION logic_last_closed_bar_dt(
    p_tf_sec INTEGER,
    p_at TIMESTAMP DEFAULT LOCALTIMESTAMP
)
RETURNS TIMESTAMP
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_tz TEXT := current_setting('TimeZone');
    v_epoch NUMERIC;
    v_current_bar_start NUMERIC;
BEGIN
    IF p_tf_sec IS NULL OR p_tf_sec <= 0 THEN
        RETURN NULL;
    END IF;
    v_epoch := EXTRACT(EPOCH FROM (COALESCE(p_at, LOCALTIMESTAMP) AT TIME ZONE v_tz));
    v_current_bar_start := floor(v_epoch / p_tf_sec) * p_tf_sec;
    RETURN (to_timestamp(v_current_bar_start - p_tf_sec) AT TIME ZONE v_tz)::timestamp;
END;
$$;

COMMENT ON FUNCTION logic_last_closed_bar_dt(INTEGER, TIMESTAMP) IS
'Начало последней закрытой свечи (open time) для TF с периодом p_tf_sec секунд';

CREATE OR REPLACE FUNCTION logic_bar_data_at(
    p_security_id INTEGER,
    p_timeframe_id INTEGER,
    p_indicator_id INTEGER,
    p_series TEXT,
    p_bar_dt TIMESTAMP
)
RETURNS TABLE (bar_dt TIMESTAMP, ind_value NUMERIC, close_price NUMERIC)
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_tf_sec INTEGER;
    v_ind_dt TIMESTAMP;
    v_ind_val NUMERIC;
    v_pp NUMERIC;
BEGIN
    SELECT t.sec INTO v_tf_sec FROM timeframes t WHERE t.id = p_timeframe_id;

    SELECT iv.dt, iv.value
    INTO v_ind_dt, v_ind_val
    FROM indicator_values iv
    JOIN indicator_value_types ivt ON ivt.id = iv.indicator_value_type_id
    WHERE iv.security_id = p_security_id
      AND iv.timeframe_id = p_timeframe_id
      AND iv.indicator_id = p_indicator_id
      AND upper(ivt.code) = upper(COALESCE(p_series, 'VALUE'))
      AND iv.dt = p_bar_dt
    LIMIT 1;

    IF v_ind_dt IS NULL AND v_tf_sec IS NOT NULL THEN
        SELECT iv.dt, iv.value
        INTO v_ind_dt, v_ind_val
        FROM indicator_values iv
        JOIN indicator_value_types ivt ON ivt.id = iv.indicator_value_type_id
        WHERE iv.security_id = p_security_id
          AND iv.timeframe_id = p_timeframe_id
          AND iv.indicator_id = p_indicator_id
          AND upper(ivt.code) = upper(COALESCE(p_series, 'VALUE'))
          AND iv.dt > p_bar_dt - make_interval(secs => v_tf_sec)
          AND iv.dt <= p_bar_dt
        ORDER BY iv.dt DESC
        LIMIT 1;
    END IF;

    IF v_ind_dt IS NULL THEN
        RETURN;
    END IF;

    SELECT p.close_price
    INTO v_pp
    FROM prices p
    WHERE p.security_id = p_security_id
      AND p.timeframe_id = p_timeframe_id
      AND p.dt = v_ind_dt
    LIMIT 1;

    IF v_pp IS NULL THEN
        SELECT p.close_price
        INTO v_pp
        FROM prices p
        WHERE p.security_id = p_security_id
          AND p.timeframe_id = p_timeframe_id
          AND p.dt <= v_ind_dt
        ORDER BY p.dt DESC
        LIMIT 1;
    END IF;

    -- close может быть ≤0 у синтетики contango (спред); торги идут по trade security.
    IF v_pp IS NULL THEN
        RETURN;
    END IF;

    bar_dt := v_ind_dt;
    ind_value := v_ind_val;
    close_price := v_pp;
    RETURN NEXT;
END;
$$;

COMMENT ON FUNCTION logic_bar_data_at(INTEGER, INTEGER, INTEGER, TEXT, TIMESTAMP) IS
'Индикатор и close на закрытой свече; close допускается ≤0 (контанго/спред)';

CREATE OR REPLACE FUNCTION signal_split_params_top_level(p_params TEXT)
RETURNS TEXT[]
LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE
    v_out TEXT[] := ARRAY[]::TEXT[];
    v_cur TEXT := '';
    v_depth INTEGER := 0;
    v_ch TEXT;
    v_i INTEGER;
    v_s TEXT;
BEGIN
    v_s := COALESCE(p_params, '');
    FOR v_i IN 1..length(v_s) LOOP
        v_ch := substr(v_s, v_i, 1);
        IF v_ch = '(' THEN
            v_depth := v_depth + 1;
        ELSIF v_ch = ')' THEN
            v_depth := GREATEST(0, v_depth - 1);
        END IF;
        IF v_ch = ',' AND v_depth = 0 THEN
            IF btrim(v_cur) <> '' THEN
                v_out := v_out || btrim(v_cur);
            END IF;
            v_cur := '';
        ELSE
            v_cur := v_cur || v_ch;
        END IF;
    END LOOP;
    IF btrim(v_cur) <> '' THEN
        v_out := v_out || btrim(v_cur);
    END IF;
    RETURN v_out;
END;
$$;

CREATE OR REPLACE FUNCTION parse_signal_series(p_params TEXT)
RETURNS TEXT
LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE
    v_part TEXT;
    v_key TEXT;
    v_val TEXT;
BEGIN
    IF p_params IS NULL OR btrim(p_params) = '' THEN
        RETURN 'VALUE';
    END IF;
    FOREACH v_part IN ARRAY signal_split_params_top_level(p_params)
    LOOP
        IF v_part ~* '^OPT\s*\(' THEN
            CONTINUE;
        END IF;
        IF position('=' IN v_part) > 0 THEN
            v_key := lower(btrim(split_part(v_part, '=', 1)));
            v_val := btrim(substr(v_part, position('=' IN v_part) + 1));
            IF v_key = 'series' AND v_val <> '' THEN
                RETURN upper(v_val);
            END IF;
        END IF;
    END LOOP;
    RETURN 'VALUE';
END;
$$;

CREATE OR REPLACE FUNCTION parse_signal_param_num(p_params TEXT, p_key TEXT)
RETURNS NUMERIC
LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE
    v_part TEXT;
    v_key TEXT;
    v_val TEXT;
    v_canon_key TEXT;
    v_canon_want TEXT;
BEGIN
    IF p_params IS NULL OR btrim(p_params) = '' OR p_key IS NULL THEN
        RETURN NULL;
    END IF;
    v_canon_want := CASE lower(btrim(p_key))
        WHEN 'std' THEN 'std_dev'
        WHEN 'fast' THEN 'fast_period'
        WHEN 'slow' THEN 'slow_period'
        WHEN 'signal' THEN 'signal_period'
        WHEN 'k' THEN 'k_period'
        WHEN 'd' THEN 'd_period'
        ELSE lower(btrim(p_key))
    END;
    FOREACH v_part IN ARRAY signal_split_params_top_level(p_params)
    LOOP
        IF v_part ~* '^OPT\s*\(' THEN
            CONTINUE;
        END IF;
        IF position('=' IN v_part) > 0 THEN
            v_key := lower(btrim(split_part(v_part, '=', 1)));
            v_canon_key := CASE v_key
                WHEN 'std' THEN 'std_dev'
                WHEN 'fast' THEN 'fast_period'
                WHEN 'slow' THEN 'slow_period'
                WHEN 'signal' THEN 'signal_period'
                WHEN 'k' THEN 'k_period'
                WHEN 'd' THEN 'd_period'
                ELSE v_key
            END;
            v_val := btrim(substr(v_part, position('=' IN v_part) + 1));
            IF v_canon_key = v_canon_want AND v_val <> '' AND v_val !~* '^OPT\s*\(' THEN
                BEGIN
                    RETURN replace(v_val, ',', '.')::NUMERIC;
                EXCEPTION WHEN OTHERS THEN
                    RETURN NULL;
                END;
            END IF;
        END IF;
    END LOOP;
    RETURN NULL;
END;
$$;

-- Проставить period/std_dev/… из формул сигналов логики на серии бумаги (до sync).
CREATE OR REPLACE PROCEDURE logic_apply_indicator_params_from_signals(
    p_logic_id INTEGER,
    p_security_id INTEGER
)
LANGUAGE plpgsql AS $$
DECLARE
    v_sig RECORD;
    v_parsed RECORD;
    v_period NUMERIC;
    v_std NUMERIC;
    v_fast NUMERIC;
    v_slow NUMERIC;
    v_signal NUMERIC;
    v_k NUMERIC;
    v_d NUMERIC;
    v_smooth NUMERIC;
BEGIN
    FOR v_sig IN
        SELECT lis.indicator_id, lis.formula
        FROM logic_indicator_signals lis
        WHERE lis.logic_id = p_logic_id AND lis.is_active = TRUE
    LOOP
        SELECT * INTO v_parsed FROM parse_signal_formula(v_sig.formula);
        IF NOT COALESCE(v_parsed.valid, FALSE) THEN
            CONTINUE;
        END IF;
        v_period := parse_signal_param_num(v_parsed.params, 'period');
        v_std := COALESCE(
            parse_signal_param_num(v_parsed.params, 'std_dev'),
            parse_signal_param_num(v_parsed.params, 'std')
        );
        v_fast := COALESCE(
            parse_signal_param_num(v_parsed.params, 'fast_period'),
            parse_signal_param_num(v_parsed.params, 'fast')
        );
        v_slow := COALESCE(
            parse_signal_param_num(v_parsed.params, 'slow_period'),
            parse_signal_param_num(v_parsed.params, 'slow')
        );
        v_signal := COALESCE(
            parse_signal_param_num(v_parsed.params, 'signal_period'),
            parse_signal_param_num(v_parsed.params, 'signal')
        );
        v_k := COALESCE(
            parse_signal_param_num(v_parsed.params, 'k_period'),
            parse_signal_param_num(v_parsed.params, 'atr_period'),
            parse_signal_param_num(v_parsed.params, 'k')
        );
        v_d := COALESCE(
            parse_signal_param_num(v_parsed.params, 'd_period'),
            parse_signal_param_num(v_parsed.params, 'd')
        );
        v_smooth := parse_signal_param_num(v_parsed.params, 'smooth');

        -- #1032: параметры из формулы больше НЕ пишутся в общую серию
        -- security_indicator_series — иначе последняя логика меняла параметры
        -- индикатора для всех. Каждая логика считает по своей формуле.
        NULL;
    END LOOP;
END;
$$;

CREATE OR REPLACE FUNCTION evaluate_signal_condition(
    p_condition TEXT,
    p_pp NUMERIC,
    p_value NUMERIC
)
RETURNS BOOLEAN
LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE
    v_expr TEXT;
    v_left TEXT;
    v_right TEXT;
    v_op TEXT;
    v_lv NUMERIC;
    v_rv NUMERIC;
    v_i INTEGER;
    v_ch TEXT;
    v_next TEXT;
    v_num_pp TEXT;
    v_num_value TEXT;
    v_depth INTEGER := 0;
BEGIN
    v_expr := btrim(COALESCE(p_condition, ''));
    IF v_expr = '' OR p_pp IS NULL OR p_value IS NULL THEN
        RETURN FALSE;
    END IF;
    IF p_pp <= 0 THEN
        RETURN FALSE;
    END IF;

    -- Подстановка значений как NUMERIC-литералов (с точкой),
    -- иначе арифметика становится целочисленной: -10/90 = 0 вместо -0.111…
    v_num_pp := btrim(p_pp::TEXT);
    IF position('.' IN v_num_pp) = 0 THEN
        v_num_pp := v_num_pp || '.0';
    END IF;
    v_num_value := btrim(p_value::TEXT);
    IF position('.' IN v_num_value) = 0 THEN
        v_num_value := v_num_value || '.0';
    END IF;

    v_expr := regexp_replace(v_expr, '\mpp\y', v_num_pp, 'gi');
    v_expr := regexp_replace(v_expr, '\yVALUE\y', v_num_value, 'gi');
    IF v_expr ~ '[A-Za-z_]' THEN
        RETURN FALSE;
    END IF;

    -- Оператор сравнения на верхнем уровне (вне скобок): >= <= <> != > < =
    v_op := NULL;
    FOR v_i IN 1..length(v_expr) LOOP
        v_ch := substr(v_expr, v_i, 1);
        IF v_ch = '(' THEN
            v_depth := v_depth + 1;
        ELSIF v_ch = ')' THEN
            v_depth := v_depth - 1;
        ELSIF v_depth = 0 AND (v_ch = '>' OR v_ch = '<' OR v_ch = '=' OR v_ch = '!') THEN
            v_next := CASE WHEN v_i < length(v_expr) THEN substr(v_expr, v_i + 1, 1) ELSE '' END;
            IF (v_ch = '>' AND v_next = '=') OR (v_ch = '<' AND (v_next = '=' OR v_next = '>'))
               OR (v_ch = '!' AND v_next = '=') THEN
                v_op := substr(v_expr, v_i, 2);
                v_left := btrim(substr(v_expr, 1, v_i - 1));
                v_right := btrim(substr(v_expr, v_i + 2));
            ELSIF v_ch <> '!' THEN
                v_op := v_ch;
                v_left := btrim(substr(v_expr, 1, v_i - 1));
                v_right := btrim(substr(v_expr, v_i + 1));
            END IF;
            EXIT WHEN v_op IS NOT NULL;
        END IF;
    END LOOP;

    IF v_op IS NULL OR v_left IS NULL OR v_right IS NULL OR v_left = '' OR v_right = '' THEN
        RETURN FALSE;
    END IF;

    -- Арифметика над рядами: # — покомпонентное произведение (на баре = *),
    -- * / + - и скобки — числовое выражение; для рядов: свёртка/покомпонентно.
    v_left := replace(v_left, '#', '*');
    v_right := replace(v_right, '#', '*');
    IF v_left ~ '[^0-9+*/().[:space:]-]' OR v_right ~ '[^0-9+*/().[:space:]-]' THEN
        RETURN FALSE;
    END IF;

    BEGIN
        EXECUTE 'SELECT (' || v_left || ')::numeric' INTO v_lv;
        EXECUTE 'SELECT (' || v_right || ')::numeric' INTO v_rv;
    EXCEPTION WHEN OTHERS THEN
        RETURN FALSE;
    END;

    IF v_lv IS NULL OR v_rv IS NULL THEN
        RETURN FALSE;
    END IF;

    CASE v_op
        WHEN '>' THEN RETURN v_lv > v_rv;
        WHEN '<' THEN RETURN v_lv < v_rv;
        WHEN '>=' THEN RETURN v_lv >= v_rv;
        WHEN '<=' THEN RETURN v_lv <= v_rv;
        WHEN '=' THEN RETURN v_lv = v_rv;
        WHEN '!=' THEN RETURN v_lv <> v_rv;
        WHEN '<>' THEN RETURN v_lv <> v_rv;
        ELSE RETURN FALSE;
    END CASE;
END;
$$;

CREATE OR REPLACE FUNCTION parse_signal_formula(p_formula TEXT)
RETURNS TABLE (
    valid BOOLEAN,
    indicator_code TEXT,
    params TEXT,
    condition TEXT
)
LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE
    v_text TEXT;
    v_at INTEGER;
    v_open INTEGER;
    v_depth INTEGER := 0;
    v_i INTEGER;
    v_code TEXT;
    v_close INTEGER;
BEGIN
    valid := FALSE;
    indicator_code := NULL;
    params := NULL;
    condition := NULL;

    v_text := btrim(COALESCE(p_formula, ''));
    v_at := position('@' IN v_text);
    IF v_at <= 0 THEN
        RETURN NEXT;
        RETURN;
    END IF;
    v_open := position('(' IN substr(v_text, v_at));
    IF v_open <= 0 THEN
        RETURN NEXT;
        RETURN;
    END IF;
    v_open := v_at + v_open - 1;
    v_code := upper(btrim(substr(v_text, v_at + 1, v_open - v_at - 1)));
    IF v_code = '' OR v_code !~ '^[A-Z0-9_]+$' THEN
        RETURN NEXT;
        RETURN;
    END IF;

    v_close := NULL;
    FOR v_i IN v_open..length(v_text) LOOP
        IF substr(v_text, v_i, 1) = '(' THEN
            v_depth := v_depth + 1;
        ELSIF substr(v_text, v_i, 1) = ')' THEN
            v_depth := v_depth - 1;
            IF v_depth = 0 THEN
                v_close := v_i;
                EXIT;
            END IF;
        END IF;
    END LOOP;
    IF v_close IS NULL THEN
        RETURN NEXT;
        RETURN;
    END IF;

    valid := TRUE;
    indicator_code := v_code;
    params := btrim(substr(v_text, v_open + 1, v_close - v_open - 1));
    condition := btrim(substr(v_text, v_close + 1));
    RETURN NEXT;
END;
$$;

-- logic_long_position_qty / logic_short_position_qty / logic_count_open_positions
-- определены в sql/logic_stop_runner.sql (поддержка is_shadow)

CREATE OR REPLACE FUNCTION logic_security_lot_size(p_security_id INTEGER)
RETURNS INTEGER
LANGUAGE sql STABLE AS $$
    SELECT GREATEST(1, COALESCE(
        (SELECT lot_size FROM securities WHERE id = p_security_id),
        1
    ));
$$;

COMMENT ON FUNCTION logic_security_lot_size(INTEGER) IS
'Лотность бумаги (штук в лоте); минимум 1';

CREATE OR REPLACE FUNCTION logic_security_is_futures(p_security_id INTEGER)
RETURNS BOOLEAN
LANGUAGE sql STABLE AS $$
    SELECT EXISTS (
        SELECT 1
        FROM security_prefixes sp
        WHERE sp.security_id = p_security_id
          AND sp.instrument_market = 'futures'
    );
$$;

COMMENT ON FUNCTION logic_security_is_futures(INTEGER) IS
'True если у бумаги есть prefix с instrument_market = futures';

DROP FUNCTION IF EXISTS logic_calc_open_quantity(NUMERIC, NUMERIC, NUMERIC, INTEGER);

CREATE OR REPLACE FUNCTION logic_calc_open_quantity(
    p_balance NUMERIC,
    p_position_size_pct NUMERIC,
    p_price NUMERIC,
    p_lot_size INTEGER DEFAULT 1,
    p_max_order_amount NUMERIC DEFAULT NULL
)
RETURNS INTEGER
LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE
    v_amount NUMERIC;
    v_raw INTEGER;
    v_lot INTEGER;
    v_qty INTEGER;
BEGIN
    IF p_balance IS NULL OR p_balance <= 0 THEN
        RETURN 0;
    END IF;
    IF p_price IS NULL OR p_price <= 0 THEN
        RETURN 0;
    END IF;
    IF p_position_size_pct IS NULL OR p_position_size_pct <= 0 THEN
        RETURN 0;
    END IF;
    v_lot := GREATEST(1, COALESCE(p_lot_size, 1));
    v_amount := p_balance * (p_position_size_pct / 100.0);
    IF p_max_order_amount IS NOT NULL AND p_max_order_amount > 0 THEN
        v_amount := LEAST(v_amount, p_max_order_amount);
    END IF;
    v_raw := floor(v_amount / p_price)::INTEGER;
    -- Округление вниз до целого числа лотов
    v_qty := (v_raw / v_lot) * v_lot;
    IF v_qty >= v_lot THEN
        RETURN v_qty;
    END IF;
    RETURN 0;
END;
$$;

COMMENT ON FUNCTION logic_calc_open_quantity(NUMERIC, NUMERIC, NUMERIC, INTEGER, NUMERIC) IS
'Лот: % базы / цена (опц. потолок суммы), вниз до lot_size';

-- MTM выбранного денежного фонда логики (для исключения из базы «весь портфель»).
CREATE OR REPLACE FUNCTION logic_selected_cash_fund_mtm(
    p_logic_id INTEGER,
    p_timeframe_id INTEGER
)
RETURNS NUMERIC
LANGUAGE plpgsql AS $$
DECLARE
    v_code TEXT;
    v_sec RECORD;
    v_price NUMERIC;
    v_qty NUMERIC;
    v_mtm NUMERIC := 0;
BEGIN
    v_code := upper(btrim(COALESCE(
        get_logic_param_text(p_logic_id, 'cash_fund_code'),
        ''
    )));
    IF v_code = '' OR v_code NOT IN ('TMON', 'LQDT', 'SBMM') THEN
        RETURN 0;
    END IF;

    FOR v_sec IN
        SELECT ls.security_id
        FROM logic_securities ls
        JOIN security_prefixes sp ON sp.security_id = ls.security_id
        WHERE ls.logic_id = p_logic_id
          AND ls.is_active = TRUE
          AND upper(sp.prefix) = v_code
    LOOP
        v_qty := logic_long_position_qty(p_logic_id, v_sec.security_id, FALSE);
        IF v_qty <= 0 THEN
            CONTINUE;
        END IF;
        v_price := logic_ensure_security_market_price(
            p_logic_id, v_sec.security_id, p_timeframe_id
        );
        IF v_price IS NOT NULL AND v_price > 0 THEN
            v_mtm := v_mtm + v_qty * v_price;
        END IF;
    END LOOP;

    RETURN GREATEST(0, v_mtm);
END;
$$;

COMMENT ON FUNCTION logic_selected_cash_fund_mtm(INTEGER, INTEGER) IS
'Рыночная оценка выбранного cash_fund_code в логике; 0 если фонд не выбран';

-- База для % лота:
--   free_cash            — свободный кэш
--   portfolio (default)  — весь портфель без выбранного денежного фонда
--   portfolio_incl_fund  — весь портфель включая денежный фонд
CREATE OR REPLACE FUNCTION logic_position_sizing_base(
    p_logic_id INTEGER,
    p_timeframe_id INTEGER
)
RETURNS NUMERIC
LANGUAGE plpgsql AS $$
DECLARE
    v_account_id INTEGER;
    v_account_type VARCHAR;
    v_mode TEXT;
    v_fund_code TEXT;
    v_excl_fund BOOLEAN;
    v_bal JSONB;
    v_cash NUMERIC;
    v_portfolio NUMERIC;
    v_sec RECORD;
    v_price NUMERIC;
    v_long_qty NUMERIC;
BEGIN
    SELECT l.account_id, lower(COALESCE(a.account_type, 'fake'))
    INTO v_account_id, v_account_type
    FROM logics l
    JOIN accounts a ON a.id = l.account_id
    WHERE l.id = p_logic_id;

    IF NOT FOUND THEN
        RETURN 0;
    END IF;

    v_mode := lower(btrim(COALESCE(
        get_logic_param_text(p_logic_id, 'position_size_base'),
        'free_cash'
    )));
    IF v_mode NOT IN ('free_cash', 'portfolio', 'portfolio_incl_fund') THEN
        v_mode := 'free_cash';
    END IF;

    v_fund_code := upper(btrim(COALESCE(
        get_logic_param_text(p_logic_id, 'cash_fund_code'),
        ''
    )));
    IF v_fund_code NOT IN ('TMON', 'LQDT', 'SBMM') THEN
        v_fund_code := '';
    END IF;
    v_excl_fund := (v_mode = 'portfolio' AND v_fund_code <> '');

    IF v_account_type <> 'fake' THEN
        BEGIN
            v_bal := fetch_tbank_account_balance(v_account_id);
            IF v_bal IS NULL OR (v_bal->>'error') IS NOT NULL THEN
                RETURN 0;
            END IF;
            IF v_mode IN ('portfolio', 'portfolio_incl_fund') THEN
                v_portfolio := GREATEST(0, COALESCE((v_bal->>'amount')::NUMERIC, 0));
                IF v_excl_fund THEN
                    v_portfolio := GREATEST(
                        0,
                        v_portfolio - logic_selected_cash_fund_mtm(p_logic_id, p_timeframe_id)
                    );
                END IF;
                RETURN v_portfolio;
            END IF;
            -- free_cash: только кэш (totalAmountCurrencies). Если брокер не отдал
            -- cash_amount (пропуск поля / частичный ответ при лимитах API) —
            -- НЕ подменяем базу всем портфелем: это покупало сверх остатка счёта.
            IF v_bal ? 'cash_amount' AND (v_bal->>'cash_amount') IS NOT NULL THEN
                RETURN GREATEST(0, COALESCE((v_bal->>'cash_amount')::NUMERIC, 0));
            END IF;
            RETURN 0;
        EXCEPTION
            WHEN OTHERS THEN
                RETURN 0;
        END;
    END IF;

    -- Test (fake): свободные = current; портфель = current + MTM бумаг
    v_cash := COALESCE(logic_ensure_balance(p_logic_id), 0);
    IF v_mode = 'free_cash' THEN
        RETURN GREATEST(0, v_cash);
    END IF;

    v_portfolio := v_cash;
    FOR v_sec IN
        SELECT ls.security_id
        FROM logic_securities ls
        WHERE ls.logic_id = p_logic_id AND ls.is_active = TRUE
          AND (
              NOT v_excl_fund
              OR NOT EXISTS (
                  SELECT 1
                  FROM security_prefixes sp
                  WHERE sp.security_id = ls.security_id
                    AND upper(sp.prefix) = v_fund_code
              )
          )
    LOOP
        v_long_qty := logic_long_position_qty(p_logic_id, v_sec.security_id, FALSE);
        IF v_long_qty <= 0 THEN
            CONTINUE;
        END IF;
        v_price := logic_ensure_security_market_price(
            p_logic_id, v_sec.security_id, p_timeframe_id
        );
        IF v_price IS NOT NULL AND v_price > 0 THEN
            v_portfolio := v_portfolio + v_long_qty * v_price;
        END IF;
    END LOOP;

    RETURN GREATEST(0, v_portfolio);
END;
$$;

COMMENT ON FUNCTION logic_position_sizing_base(INTEGER, INTEGER) IS
'База % лота: free_cash (default)|portfolio (без фонда)|portfolio_incl_fund (с фондом)';

-- Номинал открытых шортов по входной цене (remaining qty, без shadow/test/opt_lane).
-- Общий хелпер для fake-equity и защитного неттинга реального счёта (#844).
CREATE OR REPLACE FUNCTION logic_open_short_entry_notional(
    p_logic_id INTEGER,
    p_is_test BOOLEAN DEFAULT FALSE
)
RETURNS NUMERIC
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_notional NUMERIC;
BEGIN
    SELECT GREATEST(0, COALESCE(SUM(rem.qty * lt.price), 0))
    INTO v_notional
    FROM logic_trades lt
    JOIN sides s ON s.id = lt.side_id
    JOIN actions a ON a.id = lt.action_id
    CROSS JOIN LATERAL (
        SELECT GREATEST(
            lt.quantity - COALESCE((
                SELECT SUM(l.quantity)
                FROM logic_trade_lots l
                WHERE l.open_trade_id = lt.id
            ), 0),
            0
        ) AS qty
    ) rem
    WHERE lt.logic_id = p_logic_id
      AND NOT lt.is_shadow
      AND lt.is_test = COALESCE(p_is_test, FALSE)
      AND COALESCE(lt.opt_lane, '') = ''
      AND lt.status IN ('filled', 'submitted')
      AND s.name = 'Open'
      AND a.name = 'Short'
      AND rem.qty > 0;
    RETURN COALESCE(v_notional, 0);
END;
$$;

COMMENT ON FUNCTION logic_open_short_entry_notional(INTEGER, BOOLEAN) IS
'Номинал открытых шортов логики по входной цене (remaining); 0 если нет';

-- Чистая стоимость счёта для потолка риска (плечо 1):
-- real → amount брокера МИНУС номинал открытых шортов (#844): T-Bank cash_amount /
-- totalAmountPortfolio могут не чистить шорт-выручку и заём → без вычитания потолок
-- раздувается выше собственных средств; вычитание консервативно и чинит оба случая.
-- fake → cash − short_notional + long_mtm.
CREATE OR REPLACE FUNCTION logic_account_net_equity(
    p_logic_id INTEGER,
    p_timeframe_id INTEGER
)
RETURNS NUMERIC
LANGUAGE plpgsql AS $$
DECLARE
    v_account_id INTEGER;
    v_account_type VARCHAR;
    v_bal JSONB;
    v_cash NUMERIC;
    v_equity NUMERIC;
    v_short_notional NUMERIC;
    v_long_mtm NUMERIC := 0;
    v_sec RECORD;
    v_price NUMERIC;
    v_long_qty NUMERIC;
BEGIN
    SELECT l.account_id, lower(COALESCE(a.account_type, 'fake'))
    INTO v_account_id, v_account_type
    FROM logics l
    JOIN accounts a ON a.id = l.account_id
    WHERE l.id = p_logic_id;

    IF NOT FOUND THEN
        RETURN 0;
    END IF;

    v_short_notional := logic_open_short_entry_notional(p_logic_id, FALSE);

    IF v_account_type <> 'fake' THEN
        BEGIN
            v_bal := fetch_tbank_account_balance(v_account_id);
            IF v_bal IS NULL OR (v_bal->>'error') IS NOT NULL THEN
                RETURN 0;
            END IF;
            -- Защитный неттинг: даже если брокер вернул «грязный» amount
            -- (с шорт-выручкой/заёмом), вычитаем наши открытые шорты.
            RETURN GREATEST(
                0,
                COALESCE((v_bal->>'amount')::NUMERIC, 0) - COALESCE(v_short_notional, 0)
            );
        EXCEPTION
            WHEN OTHERS THEN
                RETURN 0;
        END;
    END IF;

    -- Fake: current_balance includes short proceeds — subtract short entry notional.
    v_cash := COALESCE(logic_ensure_balance(p_logic_id), 0);

    FOR v_sec IN
        SELECT ls.security_id
        FROM logic_securities ls
        WHERE ls.logic_id = p_logic_id AND ls.is_active = TRUE
    LOOP
        v_long_qty := logic_long_position_qty(p_logic_id, v_sec.security_id, FALSE);
        IF v_long_qty <= 0 THEN
            CONTINUE;
        END IF;
        v_price := logic_ensure_security_market_price(
            p_logic_id, v_sec.security_id, p_timeframe_id
        );
        IF v_price IS NOT NULL AND v_price > 0 THEN
            v_long_mtm := v_long_mtm + v_long_qty * v_price;
        END IF;
    END LOOP;

    v_equity := v_cash - COALESCE(v_short_notional, 0) + COALESCE(v_long_mtm, 0);
    RETURN GREATEST(0, v_equity);
END;
$$;

COMMENT ON FUNCTION logic_account_net_equity(INTEGER, INTEGER) IS
'Equity для потолка Open (плечо 1): real=amount−открытые шорты (#844); fake=cash−short+long_mtm.';

-- База цикла / потолка: min(база лота, equity).
-- #844: equity неизвестен или равен 0 (брокер не ответил / лимиты API) → бюджет 0 —
-- НЕ торгуем. Прежний fallback на сырой sizing при equity=0 открывал маржу сверх счёта.
CREATE OR REPLACE FUNCTION logic_exposure_cycle_budget(
    p_logic_id INTEGER,
    p_timeframe_id INTEGER
)
RETURNS NUMERIC
LANGUAGE plpgsql AS $$
DECLARE
    v_sizing NUMERIC;
    v_equity NUMERIC;
BEGIN
    v_sizing := GREATEST(0, COALESCE(logic_position_sizing_base(p_logic_id, p_timeframe_id), 0));
    v_equity := GREATEST(0, COALESCE(logic_account_net_equity(p_logic_id, p_timeframe_id), 0));
    IF v_sizing <= 0 OR v_equity <= 0 THEN
        RETURN 0;
    END IF;
    RETURN LEAST(v_sizing, v_equity);
END;
$$;

COMMENT ON FUNCTION logic_exposure_cycle_budget(INTEGER, INTEGER) IS
'База цикла: LEAST(sizing_base, net equity); equity<=0 → 0 (не торгуем вслепую, #844).';

-- Свежая цена бумаги на момент постановки Open-заявки: стоп-ТФ (обычно M5) свежее ТФ сигнала.
-- Догружает цены при отсутствии (один HTTP на сигнал), возвращает последнюю цену + её бар.
CREATE OR REPLACE FUNCTION logic_fresh_order_price(
    p_logic_id INTEGER,
    p_security_id INTEGER,
    p_timeframe_id INTEGER
)
RETURNS TABLE (price NUMERIC, bar_dt TIMESTAMP)
LANGUAGE plpgsql AS $$
DECLARE
    v_stop_tf_text TEXT;
    v_tf_id INTEGER;
    v_res NUMERIC;
BEGIN
    v_stop_tf_text := upper(btrim(COALESCE(get_logic_param_text(p_logic_id, 'stop_loss_timeframe'), '')));
    IF v_stop_tf_text <> '' THEN
        SELECT t.id INTO v_tf_id FROM timeframes t WHERE upper(t.tf) = v_stop_tf_text LIMIT 1;
    END IF;
    IF v_tf_id IS NULL THEN
        v_tf_id := p_timeframe_id;
    END IF;

    v_res := logic_security_latest_price(p_security_id, v_tf_id);
    IF v_res IS NULL OR v_res <= 0 THEN
        BEGIN
            PERFORM logic_ensure_security_market_price(p_logic_id, p_security_id, v_tf_id);
            v_res := logic_security_latest_price(p_security_id, v_tf_id);
        EXCEPTION
            WHEN OTHERS THEN
                v_res := NULL;
        END;
    END IF;

    RETURN QUERY
    SELECT v_res, p.dt
    FROM prices p
    WHERE p.security_id = p_security_id
      AND p.timeframe_id = v_tf_id
      AND v_res IS NOT NULL AND v_res > 0
    ORDER BY p.dt DESC
    LIMIT 1;
END;
$$;

COMMENT ON FUNCTION logic_fresh_order_price(INTEGER, INTEGER, INTEGER) IS
'Свежая цена+бар для гэп-проверки входа: стоп-ТФ (fallback TF), догрузка при необходимости';

-- Номинал уже открытых long+short (чемпион / бой или test; opt_lane отделяет paper OPT).
-- Drop 3-arg overload so callers use the 4-arg form (p_run_id DEFAULT NULL).
DROP FUNCTION IF EXISTS logic_open_notional_exposure(INTEGER, BOOLEAN, TEXT);

CREATE OR REPLACE FUNCTION logic_open_notional_exposure(
    p_logic_id INTEGER,
    p_is_test BOOLEAN DEFAULT FALSE,
    p_opt_lane TEXT DEFAULT '',
    p_run_id BIGINT DEFAULT NULL
)
RETURNS NUMERIC
LANGUAGE sql STABLE AS $$
    SELECT GREATEST(0, COALESCE(SUM(rem.qty * lt.price), 0))
    FROM logic_trades lt
    JOIN sides s ON s.id = lt.side_id
    JOIN actions a ON a.id = lt.action_id
    CROSS JOIN LATERAL (
        SELECT GREATEST(
            lt.quantity - COALESCE((
                SELECT SUM(l.quantity)
                FROM logic_trade_lots l
                WHERE l.open_trade_id = lt.id
            ), 0),
            0
        ) AS qty
    ) rem
    WHERE lt.logic_id = p_logic_id
      AND NOT lt.is_shadow
      AND lt.is_test = p_is_test
      AND COALESCE(lt.opt_lane, '') = COALESCE(p_opt_lane, '')
      AND (p_run_id IS NULL OR lt.run_id = p_run_id)
      AND lt.status IN ('filled', 'submitted')
      AND s.name = 'Open'
      AND a.name IN ('Long', 'Short')
      AND rem.qty > 0;
$$;

COMMENT ON FUNCTION logic_open_notional_exposure(INTEGER, BOOLEAN, TEXT, BIGINT) IS
'Суммарный номинал открытых long+short (цена входа). Потолок: база × (%/100) × max_open_positions — одинаково для long и short. p_run_id — только для is_test.';

CREATE OR REPLACE FUNCTION logic_upsert_param(
    p_logic_id INTEGER,
    p_param_key TEXT,
    p_value TEXT,
    p_value_type TEXT DEFAULT 'text'
)
RETURNS VOID
LANGUAGE plpgsql AS $$
BEGIN
    INSERT INTO logic_params (logic_id, param_key, param_value, value_type)
    VALUES (p_logic_id, p_param_key, COALESCE(p_value, ''), p_value_type)
    ON CONFLICT (logic_id, param_key) DO UPDATE SET
        param_value = EXCLUDED.param_value,
        value_type = EXCLUDED.value_type,
        updated_at = CURRENT_TIMESTAMP;
END;
$$;

-- Paper-дефолт 1_000_000 / пусто — для real никогда не оставлять как «остаток».
CREATE OR REPLACE FUNCTION logic_is_paper_balance_text(p_raw TEXT)
RETURNS BOOLEAN
LANGUAGE sql IMMUTABLE AS $$
    SELECT CASE
        WHEN p_raw IS NULL OR btrim(p_raw) = '' THEN TRUE
        WHEN replace(replace(btrim(p_raw), ' ', ''), ',', '.')
            IN ('1000000', '1000000.0', '1000000.00', '1000000.000', '1000000.000000')
        THEN TRUE
        ELSE FALSE
    END;
$$;

CREATE OR REPLACE FUNCTION logic_apply_real_account_balances(
    p_logic_id INTEGER,
    p_force_initial BOOLEAN DEFAULT TRUE
)
RETURNS NUMERIC
LANGUAGE plpgsql AS $$
DECLARE
    v_account_id INTEGER;
    v_account_type VARCHAR;
    v_bal JSONB;
    v_amount NUMERIC := 0;
    v_ok BOOLEAN := FALSE;
BEGIN
    SELECT l.account_id, lower(COALESCE(a.account_type, 'fake'))
    INTO v_account_id, v_account_type
    FROM logics l
    JOIN accounts a ON a.id = l.account_id
    WHERE l.id = p_logic_id;

    IF NOT FOUND OR v_account_type = 'fake' THEN
        RETURN NULL;
    END IF;

    BEGIN
        v_bal := fetch_tbank_account_balance(v_account_id);
        IF v_bal IS NOT NULL AND (v_bal->>'error') IS NULL THEN
            -- Только кэш брокера. Фолбэк на весь портфель запрещён:
            -- он завышал current_balance и размер позиции сверх остатка.
            IF v_bal ? 'cash_amount' AND (v_bal->>'cash_amount') IS NOT NULL THEN
                v_amount := COALESCE((v_bal->>'cash_amount')::NUMERIC, 0);
            ELSE
                v_amount := 0;
            END IF;
            IF v_amount < 0 THEN
                v_amount := 0;
            END IF;
            v_ok := TRUE;
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            v_ok := FALSE;
            v_amount := 0;
    END;

    IF NOT v_ok THEN
        v_amount := 0;
    END IF;

    -- Real: текущий — с брокера; начальный — редактируется вручную, не затирается sync.
    PERFORM logic_upsert_param(p_logic_id, 'current_balance', v_amount::TEXT, 'money');

    RETURN v_amount;
END;
$$;

COMMENT ON FUNCTION logic_apply_real_account_balances(INTEGER, BOOLEAN) IS
'Real: current = T-Bank cash или 0; initial_balance редактируется вручную. Fake: no-op.';

CREATE OR REPLACE FUNCTION logic_sync_all_real_account_balances()
RETURNS INTEGER
LANGUAGE plpgsql AS $$
DECLARE
    r RECORD;
    v_n INTEGER := 0;
BEGIN
    FOR r IN
        SELECT l.id
        FROM logics l
        JOIN accounts a ON a.id = l.account_id
        WHERE lower(COALESCE(a.account_type, 'fake')) <> 'fake'
    LOOP
        PERFORM logic_apply_real_account_balances(r.id, TRUE);
        v_n := v_n + 1;
    END LOOP;
    RETURN v_n;
END;
$$;

COMMENT ON FUNCTION logic_sync_all_real_account_balances() IS
'Upgrade/install: для всех real-логик выставить остатки с брокера (или 0).';

CREATE OR REPLACE FUNCTION logic_ensure_balance(p_logic_id INTEGER)
RETURNS NUMERIC
LANGUAGE plpgsql AS $$
DECLARE
    v_account_type VARCHAR;
    v_account_id INTEGER;
    v_cash NUMERIC;
BEGIN
    SELECT lower(COALESCE(a.account_type, 'fake')), l.account_id
    INTO v_account_type, v_account_id
    FROM logics l
    LEFT JOIN accounts a ON a.id = l.account_id
    WHERE l.id = p_logic_id;

    IF NOT FOUND THEN
        RETURN NULL;
    END IF;

    -- Реальный счёт: текущий — с брокера (или 0), не из параметров теста.
    IF v_account_type <> 'fake' THEN
        RETURN COALESCE(logic_apply_real_account_balances(p_logic_id, TRUE), 0);
    END IF;

    -- #1065: фейковый счёт — деньги лежат на accounts.terminal_cash,
    -- параметр логики current_balance лишь зеркало (для UI). Бэктест сюда не заходит.
    SELECT COALESCE(terminal_cash, 0) INTO v_cash FROM accounts WHERE id = v_account_id;
    v_cash := COALESCE(v_cash, 0);
    PERFORM logic_upsert_param(p_logic_id, 'current_balance', v_cash::TEXT, 'money');
    RETURN v_cash;
END;
$$;

COMMENT ON FUNCTION logic_ensure_balance(INTEGER) IS
'#1065 Fake: остаток с accounts.terminal_cash (зеркало в current_balance). Real: с T-Bank (или 0).';

-- #1065: запись параметра current_balance после сделки.
-- Fake: триггер logic_trades_demo_cash_ins уже изменил accounts.terminal_cash —
-- только зеркалим его в параметр, чтобы не списать сумму дважды.
-- Real: как и раньше — пишем переданное значение (с брокера).
CREATE OR REPLACE FUNCTION logic_cash_set_param(
    p_logic_id INTEGER,
    p_balance NUMERIC
)
RETURNS NUMERIC
LANGUAGE plpgsql AS $$
DECLARE
    v_account_type VARCHAR;
    v_account_id INTEGER;
    v_cash NUMERIC;
BEGIN
    SELECT lower(COALESCE(a.account_type, 'fake')), l.account_id
    INTO v_account_type, v_account_id
    FROM logics l
    LEFT JOIN accounts a ON a.id = l.account_id
    WHERE l.id = p_logic_id;

    IF NOT FOUND THEN
        RETURN p_balance;
    END IF;

    IF v_account_type = 'fake' THEN
        SELECT COALESCE(terminal_cash, 0) INTO v_cash FROM accounts WHERE id = v_account_id;
        v_cash := COALESCE(v_cash, 0);
        PERFORM logic_upsert_param(p_logic_id, 'current_balance', v_cash::TEXT, 'money');
        RETURN v_cash;
    END IF;

    PERFORM logic_upsert_param(p_logic_id, 'current_balance', COALESCE(p_balance, 0)::TEXT, 'money');
    RETURN p_balance;
END;
$$;

COMMENT ON FUNCTION logic_cash_set_param(INTEGER, NUMERIC) IS
'#1065: fake — current_balance = accounts.terminal_cash; real — current_balance = аргумент.';

-- #1065: ручная правка остатка счёта в UI → обновить зеркало у всех логик счёта.
CREATE OR REPLACE FUNCTION logic_mirror_account_cash(p_account_id INTEGER)
RETURNS INTEGER
LANGUAGE plpgsql AS $$
DECLARE
    v_cash NUMERIC;
    v_n INTEGER := 0;
    r RECORD;
BEGIN
    SELECT COALESCE(terminal_cash, 0) INTO v_cash FROM accounts WHERE id = p_account_id;
    IF NOT FOUND THEN
        RETURN 0;
    END IF;
    FOR r IN SELECT id FROM logics WHERE account_id = p_account_id LOOP
        PERFORM logic_upsert_param(r.id, 'current_balance', v_cash::TEXT, 'money');
        v_n := v_n + 1;
    END LOOP;
    RETURN v_n;
END;
$$;

COMMENT ON FUNCTION logic_mirror_account_cash(INTEGER) IS
'#1065: синхронизировать current_balance всех логик счёта с accounts.terminal_cash.';

CREATE OR REPLACE FUNCTION logic_trade_load_date_from(
    p_tf_sec INTEGER,
    p_point_count INTEGER,
    p_closed_bar_dt TIMESTAMP
)
RETURNS DATE
LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE
    v_date_to DATE;
    v_need_days INTEGER;
    v_max_days INTEGER;
    v_span INTEGER;
BEGIN
    v_date_to := GREATEST(p_closed_bar_dt::date, CURRENT_DATE);
    v_need_days := GREATEST(1, CEIL(GREATEST(COALESCE(p_point_count, 100), 30) * COALESCE(NULLIF(p_tf_sec, 0), 900) / 86400.0)::INTEGER);

    v_max_days := CASE
        WHEN COALESCE(p_tf_sec, 0) <= 120 THEN 0
        WHEN p_tf_sec <= 600 THEN 3
        WHEN p_tf_sec <= 1800 THEN 7
        WHEN p_tf_sec <= 3600 THEN 14
        ELSE 30
    END;

    IF v_max_days = 0 THEN
        RETURN v_date_to;
    END IF;

    v_span := LEAST(GREATEST(v_need_days, 1), v_max_days);
    RETURN v_date_to - v_span;
END;
$$;

COMMENT ON FUNCTION logic_trade_load_date_from(INTEGER, INTEGER, TIMESTAMP) IS
'date_from для load_prices с учётом лимитов T-Bank по TF (M1/M2 — только текущий день)';

CREATE OR REPLACE FUNCTION logic_trade_sync_point_count(p_tf_sec INTEGER)
RETURNS INTEGER
LANGUAGE sql
IMMUTABLE AS $$
    SELECT CASE
        WHEN COALESCE(p_tf_sec, 0) <= 60 THEN 400
        WHEN p_tf_sec <= 120 THEN 300
        WHEN p_tf_sec <= 300 THEN 200
        ELSE 150
    END;
$$;

COMMENT ON FUNCTION logic_trade_sync_point_count(INTEGER) IS
'Число свечей для sync индикаторов в runner: больше на M1/M2/M5';

-- Есть ли уже закрытая свеча в prices (без повторного HTTP).
CREATE OR REPLACE FUNCTION prices_have_closed_bar(
    p_security_id INTEGER,
    p_timeframe_id INTEGER,
    p_closed_bar_dt TIMESTAMP
)
RETURNS BOOLEAN
LANGUAGE sql STABLE AS $$
    SELECT EXISTS (
        SELECT 1
        FROM prices p
        WHERE p.security_id = p_security_id
          AND p.timeframe_id = p_timeframe_id
          AND p.dt = p_closed_bar_dt
    );
$$;

COMMENT ON FUNCTION prices_have_closed_bar(INTEGER, INTEGER, TIMESTAMP) IS
'True если в prices уже есть свеча ровно на закрытой свече — load_prices можно пропустить';

-- =============================================================
-- Мультитаймфрейм-сигналы (#843): параметр tf=<База>[×k] в формуле.
--   tf=M15 — каталожный ТФ; tf=M1*7 (или M1×7) — производный M7 (sec=420),
--   строка в каталоге timeframes создаётся автоматически при первом использовании.
-- Сетка баров выровнена к началу эпохи (тот же якорь использует ресемпл из M1).
-- Правило без заглядывания: сигнал ТФ=X оценивается на последнем баре X,
-- который ЗАКРЫЛСЯ не позже закрытия текущего бара ТФ логики.
-- Пустой/неверный tf → сигнал наследует ТФ логики.
-- =============================================================

CREATE OR REPLACE FUNCTION signal_param_value(p_params TEXT, p_key TEXT)
RETURNS TEXT
LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE
    v_chunk TEXT;
    v_lower TEXT;
    v_prefix TEXT := lower(p_key) || '=';
BEGIN
    IF p_params IS NULL OR p_key IS NULL THEN
        RETURN NULL;
    END IF;
    FOR v_chunk IN
        SELECT unnest(signal_split_params_top_level(p_params))
    LOOP
        v_lower := lower(btrim(v_chunk));
        IF v_lower LIKE v_prefix || '%' THEN
            RETURN btrim(substr(v_lower, length(v_prefix) + 1));
        END IF;
    END LOOP;
    RETURN NULL;
END;
$$;

COMMENT ON FUNCTION signal_param_value(TEXT, TEXT) IS
'Значение параметра key=… из строки params формулы сигнала (top-level запятые), NULL если нет';

CREATE OR REPLACE FUNCTION signal_tf_parse_sec(p_tf_expr TEXT)
RETURNS INTEGER
LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE
    v TEXT;
    v_units TEXT;
    v_num INTEGER;
    v_mult INTEGER := 1;
    v_unit_sec INTEGER;
BEGIN
    v := lower(btrim(COALESCE(p_tf_expr, '')));
    IF v = '' THEN
        RETURN NULL;
    END IF;
    -- Формы: m15 | m15*4 | m15 x 4 | m15×4 ; регистр и пробелы не важны
    IF v !~ '^([mhdw])[ ]?([0-9]{1,4})([ ]?[*x×][ ]?([0-9]{1,3}))?$' THEN
        RETURN NULL;
    END IF;
    v_units := substring(v from '^([mhdw])');
    v_num := substring(v from '[ ]?([0-9]{1,4})')::INTEGER;
    BEGIN
        v_mult := COALESCE(substring(v from '[*x×][ ]?([0-9]{1,3})$'), '')::INTEGER;
    EXCEPTION WHEN OTHERS THEN
        v_mult := 1;
    END;
    IF v_mult IS NULL OR v_mult < 1 THEN v_mult := 1; END IF;
    v_unit_sec := CASE v_units
        WHEN 'm' THEN 60
        WHEN 'h' THEN 3600
        WHEN 'd' THEN 86400
        WHEN 'w' THEN 604800
        ELSE NULL
    END;
    IF v_unit_sec IS NULL OR v_num < 1 THEN
        RETURN NULL;
    END IF;
    RETURN v_unit_sec * v_num * v_mult;
END;
$$;

COMMENT ON FUNCTION signal_tf_parse_sec(TEXT) IS
'tf-выражение (M15, M1*7, H1×2 …) → секунды ТФ; NULL если пусто/неверно';

CREATE OR REPLACE FUNCTION signal_tf_name_for_sec(p_sec INTEGER)
RETURNS TEXT
LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
    IF p_sec IS NULL OR p_sec < 60 THEN
        RETURN NULL;
    END IF;
    IF p_sec < 3600 THEN
        RETURN 'M' || (p_sec / 60);
    ELSIF p_sec < 86400 AND p_sec % 3600 = 0 THEN
        RETURN 'H' || (p_sec / 3600);
    ELSIF p_sec < 604800 AND p_sec % 86400 = 0 THEN
        RETURN 'D' || (p_sec / 86400);
    ELSIF p_sec % 604800 = 0 THEN
        RETURN 'W' || (p_sec / 604800);
    ELSE
        RETURN 'T' || p_sec;
    END IF;
END;
$$;

CREATE OR REPLACE FUNCTION signal_tf_id_for_sec(p_sig_sec INTEGER, p_fallback_tf_id INTEGER)
RETURNS INTEGER
LANGUAGE plpgsql AS $$
DECLARE
    v_id INTEGER;
    v_name TEXT;
BEGIN
    IF p_sig_sec IS NULL OR p_sig_sec < 60 THEN
        RETURN p_fallback_tf_id;
    END IF;
    SELECT t.id INTO v_id FROM timeframes t WHERE t.sec = p_sig_sec LIMIT 1;
    IF v_id IS NOT NULL THEN
        RETURN v_id;
    END IF;
    v_name := signal_tf_name_for_sec(p_sig_sec);
    INSERT INTO timeframes (tf, full_name, sec, is_active)
    VALUES (
        v_name,
        v_name || ' (авто, tf-параметр сигнала)',
        p_sig_sec,
        TRUE
    )
    ON CONFLICT (tf) DO NOTHING
    RETURNING id INTO v_id;
    IF v_id IS NULL THEN
        SELECT t.id INTO v_id FROM timeframes t WHERE t.sec = p_sig_sec LIMIT 1;
    END IF;
    RETURN COALESCE(v_id, p_fallback_tf_id);
END;
$$;

COMMENT ON FUNCTION signal_tf_id_for_sec(INTEGER, INTEGER) IS
'id каталога timeframes для секунд ТФ; строка M7-style создаётся при первом использовании';

-- Точка оценки сигнала: его собственный tf_id и выровненный закрытый бар
-- (последний бар sig-TF, закрывшийся не позже close текущего бара логики).
CREATE OR REPLACE FUNCTION logic_signal_eval_point(
    p_formula TEXT,
    p_logic_tf_id INTEGER,
    p_logic_bar_dt TIMESTAMP
)
RETURNS TABLE (tf_id INTEGER, bar_dt TIMESTAMP)
LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE
    v_parsed RECORD;
    v_expr TEXT;
    v_logic_sec INTEGER;
    v_sig_sec INTEGER;
    v_limit_epoch DOUBLE PRECISION;
    v_n DOUBLE PRECISION;
BEGIN
    SELECT t.sec INTO v_logic_sec FROM timeframes t WHERE t.id = p_logic_tf_id;
    IF v_logic_sec IS NULL OR v_logic_sec < 60 THEN
        tf_id := p_logic_tf_id;
        bar_dt := p_logic_bar_dt;
        RETURN NEXT;
        RETURN;
    END IF;

    SELECT * INTO v_parsed FROM parse_signal_formula(p_formula);
    v_expr := CASE WHEN COALESCE(v_parsed.valid, FALSE)
        THEN signal_param_value(v_parsed.params, 'tf')
        ELSE NULL END;

    v_sig_sec := signal_tf_parse_sec(v_expr);
    IF v_sig_sec IS NULL THEN
        -- Наследование: ТФ логики, бар как передан
        tf_id := p_logic_tf_id;
        bar_dt := p_logic_bar_dt;
        RETURN NEXT;
        RETURN;
    END IF;

    tf_id := signal_tf_id_for_sec(v_sig_sec, p_logic_tf_id);

    v_limit_epoch := EXTRACT(EPOCH FROM (p_logic_bar_dt + make_interval(secs => v_logic_sec)));
    v_n := floor(v_limit_epoch / v_sig_sec);
    IF v_n < 1 THEN
        tf_id := NULL;
        bar_dt := NULL;
        RETURN NEXT;
        RETURN;
    END IF;
    bar_dt := TIMESTAMP '1970-01-01 00:00:00'
        + make_interval(secs => ((v_n - 1) * v_sig_sec)::INTEGER);
    RETURN NEXT;
END;
$$;

COMMENT ON FUNCTION logic_signal_eval_point(TEXT, INTEGER, TIMESTAMP) IS
'Точка оценки сигнала по его tf= параметру: (id ТФ, последний закрытый бар этого ТФ до close бара логики); NULL = данных ещё нет';

-- Различные ТФ всех активных сигналов логики (+ базовый) — для догрузки цен/серий.
CREATE OR REPLACE FUNCTION logic_signal_extra_tf_ids(
    p_logic_id INTEGER,
    p_base_tf_id INTEGER
)
RETURNS TABLE (tf_id INTEGER)
LANGUAGE plpgsql AS $$
DECLARE
    r RECORD;
    v_expr TEXT;
    v_parsed RECORD;
    v_sec INTEGER;
    v_tid INTEGER;
    v_seen INTEGER[] := ARRAY[p_base_tf_id];
BEGIN
    FOR r IN
        SELECT lis.formula
        FROM logic_indicator_signals lis
        WHERE lis.logic_id = p_logic_id AND lis.is_active = TRUE
    LOOP
        SELECT * INTO v_parsed FROM parse_signal_formula(r.formula);
        IF NOT COALESCE(v_parsed.valid, FALSE) THEN
            CONTINUE;
        END IF;
        v_expr := signal_param_value(v_parsed.params, 'tf');
        v_sec := signal_tf_parse_sec(v_expr);
        IF v_sec IS NULL THEN
            CONTINUE;
        END IF;
        v_tid := signal_tf_id_for_sec(v_sec, p_base_tf_id);
        IF NOT (v_tid = ANY(v_seen)) THEN
            v_seen := array_append(v_seen, v_tid);
            tf_id := v_tid;
            RETURN NEXT;
        END IF;
    END LOOP;
END;
$$;

COMMENT ON FUNCTION logic_signal_extra_tf_ids(INTEGER, INTEGER) IS
'Различные дополнительные ТФ активных сигналов логики (кроме базового) — для загрузки цен/серий';

-- Если история уже есть — догружаем только день закрытого бара (1 HTTP), не весь lookback.
CREATE OR REPLACE FUNCTION prices_topup_date_from(
    p_security_id INTEGER,
    p_timeframe_id INTEGER,
    p_closed_bar_dt TIMESTAMP,
    p_fallback_from DATE
)
RETURNS DATE
LANGUAGE plpgsql STABLE AS $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM prices p
        WHERE p.security_id = p_security_id
          AND p.timeframe_id = p_timeframe_id
          AND p.dt >= (p_closed_bar_dt - INTERVAL '5 days')
        LIMIT 1
    ) THEN
        RETURN p_closed_bar_dt::date;
    END IF;
    RETURN p_fallback_from;
END;
$$;

COMMENT ON FUNCTION prices_topup_date_from(INTEGER, INTEGER, TIMESTAMP, DATE) IS
'date_from для load_prices: день closed bar, если в БД уже есть недавние свечи';

CREATE OR REPLACE FUNCTION indicator_has_closed_bar(
    p_security_id INTEGER,
    p_timeframe_id INTEGER,
    p_indicator_id INTEGER,
    p_closed_bar_dt TIMESTAMP
)
RETURNS BOOLEAN
LANGUAGE sql STABLE AS $$
    SELECT EXISTS (
        SELECT 1
        FROM indicator_values iv
        WHERE iv.security_id = p_security_id
          AND iv.timeframe_id = p_timeframe_id
          AND iv.indicator_id = p_indicator_id
          AND iv.dt = p_closed_bar_dt
        LIMIT 1
    );
$$;

COMMENT ON FUNCTION indicator_has_closed_bar(INTEGER, INTEGER, INTEGER, TIMESTAMP) IS
'True если индикатор уже посчитан на closed bar';

-- #984: в ранее установленных БД могли остаться обе перегрузки — старая 3-арг
-- (без p_skip_http) и 4-арг ниже. Тогда CALL по 3 аргументам падает с
-- «procedure is not unique» (42725), а исключение в вызывающем коде глотается —
-- из-за этого подтверждения сигналов не находили цену. Убираем 3-арг перегрузку.
DROP PROCEDURE IF EXISTS logic_refresh_market_data(INTEGER, INTEGER, TIMESTAMP);

-- Early exit: все бумаги уже имеют closed-свечу — не трогаем HTTP/sync.
CREATE OR REPLACE PROCEDURE logic_refresh_market_data(
    p_logic_id INTEGER,
    p_timeframe_id INTEGER,
    p_closed_bar_dt TIMESTAMP,
    p_skip_http BOOLEAN DEFAULT FALSE
)
LANGUAGE plpgsql AS $$
DECLARE
    v_sec RECORD;
    v_sig RECORD;
    v_date_from DATE;
    v_date_to DATE;
    v_point_count INTEGER;
    v_tf_sec INTEGER;
    v_err TEXT;
    v_skip_http BOOLEAN := FALSE;
    v_missing_prices INTEGER;
BEGIN
    -- #1022: «сдвинутая» молния считает сигналы на временном ряде prices —
    -- догрузка/резэмплинг нативных баров сюда не нужны и только смешают ряд.
    IF current_setting('app.lightning_skip_refresh', TRUE) = '1' THEN
        RETURN;
    END IF;

    SELECT t.sec INTO v_tf_sec FROM timeframes t WHERE t.id = p_timeframe_id;

    v_point_count := logic_trade_sync_point_count(v_tf_sec);
    v_date_to := GREATEST(p_closed_bar_dt::date, CURRENT_DATE);
    v_date_from := logic_trade_load_date_from(v_tf_sec, v_point_count, p_closed_bar_dt);

    SELECT EXISTS (
        SELECT 1
        FROM logic_backtest_runs r
        WHERE r.status IN ('pending', 'loading_prices', 'loading_indicators', 'running')
    ) INTO v_skip_http;

    -- Терминальные сигналы (use_as_terminal_signal) догружают недостающие closed-свечи
    -- инкрементально (1 HTTP через prices_topup_date_from), как обычная торговля — чтобы
    -- сигналы шли даже без открытых панелей. Без HTTP остаются только при активном бэктесте.
    v_skip_http := v_skip_http OR COALESCE(p_skip_http, FALSE);

    SELECT COUNT(*)::INTEGER INTO v_missing_prices
    FROM logic_securities ls
    WHERE ls.logic_id = p_logic_id
      AND ls.is_active = TRUE
      AND NOT prices_have_closed_bar(ls.security_id, p_timeframe_id, p_closed_bar_dt);

    -- Быстрый путь: цены на closed bar есть у всех — только недостающие индикаторы, без HTTP.
    IF v_missing_prices = 0 THEN
        FOR v_sec IN
            SELECT ls.security_id
            FROM logic_securities ls
            WHERE ls.logic_id = p_logic_id AND ls.is_active = TRUE
        LOOP
            -- Параметры из формул — один раз на бумагу (не на каждый indicator_id)
            BEGIN
                CALL logic_apply_indicator_params_from_signals(p_logic_id, v_sec.security_id);
            EXCEPTION
                WHEN OTHERS THEN
                    NULL;
            END;
            -- Contango: материализовать спред, если есть такие сигналы
            IF EXISTS (
                SELECT 1 FROM logic_indicator_signals lis
                WHERE lis.logic_id = p_logic_id AND lis.is_active
                  AND COALESCE(lis.signal_acts_on, 'security') = 'contango'
            ) THEN
                PERFORM sync_contango_prices(
                    v_sec.security_id,
                    p_timeframe_id,
                    prices_topup_date_from(
                        v_sec.security_id, p_timeframe_id, p_closed_bar_dt, v_date_from
                    ),
                    v_date_to
                );
            END IF;
            FOR v_sig IN
                SELECT DISTINCT
                    lis.indicator_id,
                    logic_signal_resolve_eval_security(
                        lis.signal_acts_on, v_sec.security_id
                    ) AS eval_sec_id
                FROM logic_indicator_signals lis
                WHERE lis.logic_id = p_logic_id AND lis.is_active = TRUE
            LOOP
                IF v_sig.eval_sec_id IS NULL THEN
                    CONTINUE;
                END IF;
                IF indicator_has_closed_bar(
                    v_sig.eval_sec_id, p_timeframe_id, v_sig.indicator_id, p_closed_bar_dt
                ) THEN
                    CONTINUE;
                END IF;
                BEGIN
                    CALL ensure_security_indicator_series(v_sig.eval_sec_id, v_sig.indicator_id);
                    CALL logic_apply_indicator_params_from_signals(p_logic_id, v_sig.eval_sec_id);
                    CALL sync_security_indicator_series_for_indicator(
                        v_sig.eval_sec_id,
                        v_sig.indicator_id,
                        p_timeframe_id,
                        p_closed_bar_dt,
                        v_point_count,
                        TRUE
                    );
                EXCEPTION
                    WHEN OTHERS THEN
                        v_err := SQLERRM;
                        PERFORM logic_trade_log(
                            p_logic_id,
                            'trade.indicator.error',
                            format('Ошибка расчёта индикатора id=%s sec=%s: %s', v_sig.indicator_id, v_sig.eval_sec_id, v_err),
                            jsonb_build_object(
                                'security_id', v_sig.eval_sec_id,
                                'trade_security_id', v_sec.security_id,
                                'indicator_id', v_sig.indicator_id,
                                'error', v_err
                            ),
                            v_sec.security_id,
                            p_timeframe_id
                        );
                END;
            END LOOP;
        END LOOP;
        RETURN;
    END IF;

    IF v_skip_http THEN
        PERFORM logic_trade_log(
            p_logic_id,
            'trade.prices.skip_http',
            'Пропуск load_prices: активен бэктест (используем уже загруженные цены)',
            jsonb_build_object('closed_bar', p_closed_bar_dt),
            NULL,
            p_timeframe_id
        );
    END IF;

    FOR v_sec IN
        SELECT ls.security_id
        FROM logic_securities ls
        WHERE ls.logic_id = p_logic_id AND ls.is_active = TRUE
    LOOP
        -- Повторный HTTP на уже имеющуюся closed-свечу блокирует API / раскрытие бумаги
        IF NOT v_skip_http
           AND NOT prices_have_closed_bar(v_sec.security_id, p_timeframe_id, p_closed_bar_dt) THEN
            BEGIN
                CALL load_prices(
                    v_sec.security_id,
                    p_timeframe_id,
                    prices_topup_date_from(
                        v_sec.security_id, p_timeframe_id, p_closed_bar_dt, v_date_from
                    ),
                    v_date_to
                );
            EXCEPTION
                WHEN undefined_function THEN
                    PERFORM logic_trade_log(
                        p_logic_id,
                        'trade.prices.error',
                        'load_prices недоступен (нет HTTP-расширения)',
                        jsonb_build_object('security_id', v_sec.security_id),
                        v_sec.security_id,
                        p_timeframe_id
                    );
                WHEN OTHERS THEN
                    v_err := SQLERRM;
                    PERFORM logic_trade_log(
                        p_logic_id,
                        'trade.prices.error',
                        format('Ошибка загрузки цен sec=%s: %s', v_sec.security_id, v_err),
                        jsonb_build_object('security_id', v_sec.security_id, 'error', v_err),
                        v_sec.security_id,
                        p_timeframe_id
                    );
            END;
        END IF;

        -- Цены базовых активов для base_asset / contango
        IF NOT v_skip_http THEN
            FOR v_sig IN
                SELECT DISTINCT logic_future_underlying_security_id(v_sec.security_id) AS und_id
                FROM logic_indicator_signals lis
                WHERE lis.logic_id = p_logic_id
                  AND lis.is_active = TRUE
                  AND COALESCE(lis.signal_acts_on, 'security') IN ('base_asset', 'contango')
            LOOP
                IF v_sig.und_id IS NULL OR v_sig.und_id = v_sec.security_id THEN
                    CONTINUE;
                END IF;
                IF prices_have_closed_bar(v_sig.und_id, p_timeframe_id, p_closed_bar_dt) THEN
                    CONTINUE;
                END IF;
                BEGIN
                    CALL load_prices(
                        v_sig.und_id,
                        p_timeframe_id,
                        prices_topup_date_from(
                            v_sig.und_id, p_timeframe_id, p_closed_bar_dt, v_date_from
                        ),
                        v_date_to
                    );
                EXCEPTION
                    WHEN OTHERS THEN
                        NULL;
                END;
            END LOOP;
        END IF;

        IF EXISTS (
            SELECT 1 FROM logic_indicator_signals lis
            WHERE lis.logic_id = p_logic_id AND lis.is_active
              AND COALESCE(lis.signal_acts_on, 'security') = 'contango'
        ) THEN
            PERFORM sync_contango_prices(
                v_sec.security_id, p_timeframe_id, v_date_from, v_date_to
            );
        END IF;

        BEGIN
            CALL logic_apply_indicator_params_from_signals(p_logic_id, v_sec.security_id);
        EXCEPTION
            WHEN OTHERS THEN
                NULL;
        END;

        FOR v_sig IN
            SELECT DISTINCT
                lis.indicator_id,
                logic_signal_resolve_eval_security(
                    lis.signal_acts_on, v_sec.security_id
                ) AS eval_sec_id
            FROM logic_indicator_signals lis
            WHERE lis.logic_id = p_logic_id AND lis.is_active = TRUE
        LOOP
            IF v_sig.eval_sec_id IS NULL THEN
                CONTINUE;
            END IF;
            IF indicator_has_closed_bar(
                v_sig.eval_sec_id, p_timeframe_id, v_sig.indicator_id, p_closed_bar_dt
            ) THEN
                CONTINUE;
            END IF;
            BEGIN
                CALL ensure_security_indicator_series(v_sig.eval_sec_id, v_sig.indicator_id);
                CALL logic_apply_indicator_params_from_signals(p_logic_id, v_sig.eval_sec_id);
                CALL sync_security_indicator_series_for_indicator(
                    v_sig.eval_sec_id,
                    v_sig.indicator_id,
                    p_timeframe_id,
                    p_closed_bar_dt,
                    v_point_count,
                    TRUE
                );
            EXCEPTION
                WHEN OTHERS THEN
                    v_err := SQLERRM;
                    PERFORM logic_trade_log(
                        p_logic_id,
                        'trade.indicator.error',
                        format('Ошибка расчёта индикатора id=%s sec=%s: %s', v_sig.indicator_id, v_sig.eval_sec_id, v_err),
                        jsonb_build_object(
                            'security_id', v_sig.eval_sec_id,
                            'trade_security_id', v_sec.security_id,
                            'indicator_id', v_sig.indicator_id,
                            'error', v_err
                        ),
                        v_sec.security_id,
                        p_timeframe_id
                    );
            END;
        END LOOP;
    END LOOP;
END;
$$;

COMMENT ON PROCEDURE logic_refresh_market_data(INTEGER, INTEGER, TIMESTAMP, BOOLEAN) IS
'Догружает/резэмплит закрытые свечи ТФ логики и доп. ТФ формул, применяет параметры индикаторов; '
'p_skip_http=TRUE или session app.lightning_skip_refresh=1 — без HTTP (молния/бэктест).';

CREATE OR REPLACE FUNCTION process_logic_trades(p_logic_id INTEGER)
RETURNS INTEGER
LANGUAGE plpgsql AS $$
DECLARE
    v_logic RECORD;
    v_tf_id INTEGER;
    v_tf_sec INTEGER;
    v_position_size_pct NUMERIC;
    v_max_positions INTEGER;
    v_max_order_amount NUMERIC;
    v_sizing_base NUMERIC;
    v_balance NUMERIC;
    v_open_positions INTEGER;
    v_created INTEGER := 0;
    v_side_open_id INTEGER;
    v_side_close_id INTEGER;
    v_action_long_id INTEGER;
    v_action_short_id INTEGER;
    v_grp RECORD;
    v_sig RECORD;
    v_sec RECORD;
    v_eval RECORD;
    v_pp NUMERIC;
    v_held_long NUMERIC;
    v_held_short NUMERIC;
    v_is_open_event BOOLEAN;
    v_quantity INTEGER;
    v_side_id INTEGER;
    v_action_id INTEGER;
    v_direction TEXT;
    v_is_simulated BOOLEAN;
    v_is_shadow BOOLEAN;
    v_broker_order_id TEXT;
    v_status TEXT;
    v_note TEXT;
    v_trade_id BIGINT;
    v_figi TEXT;
    v_order JSONB;
    v_commission NUMERIC;
    v_notional NUMERIC;
    v_is_open BOOLEAN;
    v_closed_bar_dt TIMESTAMP;
    v_last_bar_raw TEXT;
    v_last_bar_dt TIMESTAMP;
    v_all_ok BOOLEAN;
    v_formulas TEXT;
    v_signal_kind TEXT;
    v_ind_dt TIMESTAMP;
    v_lot_size INTEGER;
    v_is_futures BOOLEAN;
    v_inversion BOOLEAN;
    v_eff_inversion BOOLEAN;
    v_eff_side TEXT;
    v_cycle_budget NUMERIC;       -- база % на весь цикл (не растёт от short-кэша)
    v_max_exposure NUMERIC;       -- база × (%/100) × max_open_positions
    v_spent_notional NUMERIC := 0; -- уже занятый номинал Open (старые + этот прогон)
    v_room NUMERIC;
    v_order_notional NUMERIC;
    v_gap_buffer_pct NUMERIC;     -- order_gap_buffer_pct: расчёт qty по цене pp×(1+буфер)
    v_max_open_gap_pct NUMERIC;   -- max_open_gap_pct: пропуск входа при резком движении
    v_fresh RECORD;               -- свежая цена (стоп-ТФ) для гэп-проверки
    v_q2 INTEGER;                 -- количество после буфера
    v_up NUMERIC;                 -- цена исполнения из ответа/состояния заявки
    v_state JSONB;                -- GetOrderState (комиссия/цена исполнения)
    v_c NUMERIC;                  -- комиссия из состояния заявки
    v_pt RECORD;                  -- точка оценки сигнала (его ТФ + выровненный бар)
    v_tf_list INTEGER[];          -- все ТФ сигналов логики (+ базовый) для загрузки
    v_rtf INTEGER;
    v_rtf_sec INTEGER;
    v_rclosed TIMESTAMP;
    v_confirm_disabled BOOLEAN;      -- #972: повторный прогон при подтверждении цены
    v_confirm_sec INTEGER;           -- #972: настройка подтверждения группы (сек)
    v_group_filter_event TEXT;       -- #972: создавать только подтверждённую группу
    v_group_filter_side TEXT;
    v_group_filter_group INTEGER;    -- OR-группа подтверждённого сигнала
    v_group_filter_sec INTEGER;      -- #990: подтверждение на уровне бумаги (security_id)
    v_expected_dir TEXT;             -- #972: направление подтверждения up/down
    v_portfolio_did_close BOOLEAN := FALSE;
BEGIN
    SELECT l.id, l.account_id, a.account_type,
           COALESCE(l.portfolio_trading_paused, FALSE) AS portfolio_trading_paused
    INTO v_logic
    FROM logics l
    JOIN accounts a ON a.id = l.account_id
    WHERE l.id = p_logic_id
      AND l.is_enabled = TRUE
      AND a.is_active = TRUE;

    IF NOT FOUND THEN
        PERFORM logic_trade_log(p_logic_id, 'logic.skip', 'Логика выключена или счёт неактивен');
        RETURN 0;
    END IF;

    v_tf_id := logic_resolve_timeframe_id(p_logic_id);
    IF v_tf_id IS NULL THEN
        PERFORM logic_trade_log(p_logic_id, 'logic.skip', 'Не задан timeframe в logic_params');
        RETURN 0;
    END IF;

    SELECT t.sec INTO v_tf_sec FROM timeframes t WHERE t.id = v_tf_id;

    -- Бар обработки: logic_lightning_run выставляет session-переменную app.lightning_bar_dt
    -- (local, только в транзакции молнии) = последний ЗАКРЫТЫЙ бар ТФ (#990); для обычного
    -- цикла переменной нет — берём последний закрытый бар тем же способом.
    v_closed_bar_dt := COALESCE(
        NULLIF(current_setting('app.lightning_bar_dt', TRUE), '')::TIMESTAMP,
        logic_last_closed_bar_dt(v_tf_sec)
    );
    IF v_closed_bar_dt IS NULL THEN
        PERFORM logic_trade_log(p_logic_id, 'logic.skip', 'Не удалось вычислить закрытую свечу TF', NULL, NULL, v_tf_id);
        RETURN 0;
    END IF;

    -- #972: подтверждение типа сигнала. Обычный цикл — удержание сработавшей группы до проверки
    -- цены. Повторный прогон подтверждённой группы (logic_signal_confirm_finalize) — session-флаги
    -- app.confirm_disabled / app.confirm_group_{event,side}: создаётся только она, дедуп обходится.
    v_confirm_disabled := COALESCE(NULLIF(current_setting('app.confirm_disabled', TRUE), '')::BOOLEAN, FALSE);
    v_group_filter_event := lower(NULLIF(current_setting('app.confirm_group_event', TRUE), ''));
    v_group_filter_side := lower(NULLIF(current_setting('app.confirm_group_side', TRUE), ''));
    v_group_filter_group := NULLIF(current_setting('app.confirm_group_signal_group', TRUE), '')::INTEGER;
    v_group_filter_sec := NULLIF(current_setting('app.confirm_group_sec', TRUE), '')::INTEGER;
    v_confirm_sec := 0;

    v_last_bar_raw := btrim(COALESCE(get_logic_param_text(p_logic_id, 'last_trade_bar_dt'), ''));
    IF v_last_bar_raw <> '' THEN
        BEGIN
            v_last_bar_dt := v_last_bar_raw::TIMESTAMP;
            -- Если бар уже обработан обычным циклом — повтор только для подтверждённой группы (#972).
            IF v_closed_bar_dt <= v_last_bar_dt AND NOT v_confirm_disabled THEN
                PERFORM logic_trade_log(
                    p_logic_id,
                    'trade.bar_skip',
                    format('Свеча %s уже обработана (last=%s)', v_closed_bar_dt, v_last_bar_dt),
                    jsonb_build_object('closed_bar', v_closed_bar_dt, 'last_bar', v_last_bar_dt),
                    NULL,
                    v_tf_id
                );
                -- Pulse every cycle while waiting for next TF bar (M15 etc.),
                -- so per-logic health is not tied to bar frequency.
                PERFORM logic_upsert_param(
                    p_logic_id,
                    'last_trade_check_at',
                    to_char(CURRENT_TIMESTAMP, 'YYYY-MM-DD"T"HH24:MI:SS'),
                    'text'
                );
                RETURN 0;
            END IF;
        EXCEPTION
            WHEN OTHERS THEN
                NULL;
        END;
    END IF;

    SELECT id INTO v_side_open_id FROM sides WHERE name = 'Open' LIMIT 1;
    SELECT id INTO v_side_close_id FROM sides WHERE name = 'Close' LIMIT 1;
    SELECT id INTO v_action_long_id FROM actions WHERE name = 'Long' LIMIT 1;
    SELECT id INTO v_action_short_id FROM actions WHERE name = 'Short' LIMIT 1;

    IF v_side_open_id IS NULL OR v_side_close_id IS NULL
       OR v_action_long_id IS NULL OR v_action_short_id IS NULL THEN
        RETURN 0;
    END IF;

    v_position_size_pct := get_logic_param_numeric(p_logic_id, 'position_size_pct', 10);
    v_max_positions := GREATEST(1, get_logic_param_numeric(p_logic_id, 'max_open_positions', 10)::INTEGER);
    v_max_order_amount := get_logic_param_numeric(p_logic_id, 'max_order_amount', NULL);
    v_inversion := get_logic_param_boolean(p_logic_id, 'inversion', FALSE);
    v_balance := logic_ensure_balance(p_logic_id);
    v_sizing_base := logic_position_sizing_base(p_logic_id, v_tf_id);
    -- Защита от займа при резком движении цены между сигналом и исполнением:
    -- буфер увеличивает расчётную цену (qty меньше), гэп-порог пропускает вход.
    v_gap_buffer_pct := GREATEST(0, COALESCE(get_logic_param_numeric(p_logic_id, 'order_gap_buffer_pct', 0), 0));
    v_max_open_gap_pct := GREATEST(0, COALESCE(get_logic_param_numeric(p_logic_id, 'max_open_gap_pct', 0), 0));
    -- База цикла ≤ equity: free_cash/cash_amount растёт от short-выручки / займа;
    -- mid-cycle freeze alone does not stop that. LEAST(sizing, equity) = плечо ≤ 1.
    -- После Close базу обновляем (свитч: кэш +/- для следующего Open).
    v_cycle_budget := logic_exposure_cycle_budget(p_logic_id, v_tf_id);
    -- Потолок риска из тех же 2 параметров: 10 поз × 10% = 100% базы; 20×10% = 200%.
    -- Long и short считаются в одном номинале (шорт не может «набрать» сверх этого).
    v_max_exposure := v_cycle_budget
        * (GREATEST(0, COALESCE(v_position_size_pct, 0)) / 100.0)
        * v_max_positions;
    v_spent_notional := logic_open_notional_exposure(p_logic_id, FALSE, '');
    v_open_positions := logic_count_open_positions(p_logic_id);

    IF NOT EXISTS (
        SELECT 1 FROM logic_indicator_signals lis
        WHERE lis.logic_id = p_logic_id AND lis.is_active = TRUE
    ) OR NOT EXISTS (
        SELECT 1 FROM logic_securities ls
        WHERE ls.logic_id = p_logic_id AND ls.is_active = TRUE
    ) THEN
        PERFORM logic_trade_log(p_logic_id, 'logic.skip', 'Нет активных сигналов или бумаг');
        RETURN 0;
    END IF;

    -- Загрузка цен/серий по ТФ логики И по всем ТФ сигналов (tf= в формулах).
    v_tf_list := ARRAY[v_tf_id] || COALESCE(
        (SELECT array_agg(x.tf_id ORDER BY x.tf_id)
         FROM logic_signal_extra_tf_ids(p_logic_id, v_tf_id) x),
        ARRAY[]::INTEGER[]
    );
    FOREACH v_rtf IN ARRAY v_tf_list LOOP
        IF v_rtf IS NULL THEN
            CONTINUE;
        END IF;
        IF v_rtf = v_tf_id THEN
            CALL logic_refresh_market_data(p_logic_id, v_rtf, v_closed_bar_dt);
        ELSE
            SELECT t.sec INTO v_rtf_sec FROM timeframes t WHERE t.id = v_rtf;
            v_rclosed := COALESCE(
                logic_last_closed_bar_dt(v_rtf_sec),
                v_closed_bar_dt
            );
            CALL logic_refresh_market_data(p_logic_id, v_rtf, v_rclosed);
        END IF;
    END LOOP;

    -- Рейтинг сигнала на логике: проверить прошлые срабатывания на следующей свече
    PERFORM logic_signal_rating_resolve_pending(p_logic_id, v_tf_id, v_closed_bar_dt);

    PERFORM logic_ensure_non_trading_periods(p_logic_id);

    -- EOD-сессия: close_positions_eod и/или продажа фьючерсов до экспирации
    IF logic_is_eod_session_bar(
        p_logic_id,
        v_closed_bar_dt,
        v_last_bar_dt,
        v_closed_bar_dt + make_interval(secs => v_tf_sec)
    ) THEN
        IF get_logic_param_boolean(p_logic_id, 'close_positions_eod', FALSE) THEN
            PERFORM logic_close_positions_eod_except_funds(p_logic_id);
        END IF;
        PERFORM logic_close_futures_near_expiry(p_logic_id, v_closed_bar_dt::DATE);
        v_balance := logic_ensure_balance(p_logic_id);
        v_sizing_base := logic_position_sizing_base(p_logic_id, v_tf_id);
        v_cycle_budget := logic_exposure_cycle_budget(p_logic_id, v_tf_id);
        v_max_exposure := v_cycle_budget
            * (GREATEST(0, COALESCE(v_position_size_pct, 0)) / 100.0)
            * v_max_positions;
        v_spent_notional := logic_open_notional_exposure(p_logic_id, FALSE, '');
        v_open_positions := logic_count_open_positions(p_logic_id);
    END IF;

    IF logic_skip_signal_by_periods(p_logic_id, v_closed_bar_dt) THEN
        PERFORM logic_trade_log(
            p_logic_id,
            'trade.non_trading_skip',
            format('Неторговый период: свеча %s — сигналы пропущены', v_closed_bar_dt),
            jsonb_build_object('closed_bar', v_closed_bar_dt),
            NULL,
            v_tf_id
        );
        PERFORM logic_upsert_param(
            p_logic_id,
            'last_trade_check_at',
            to_char(CURRENT_TIMESTAMP, 'YYYY-MM-DD"T"HH24:MI:SS'),
            'text'
        );
        PERFORM logic_upsert_param(
            p_logic_id,
            'last_trade_bar_dt',
            to_char(v_closed_bar_dt, 'YYYY-MM-DD"T"HH24:MI:SS'),
            'text'
        );
        RETURN 0;
    END IF;

    PERFORM logic_trade_log(
        p_logic_id,
        'trade.bar_check',
        format('Проверка AND-сигналов на закрытой свече %s', v_closed_bar_dt),
        jsonb_build_object('closed_bar', v_closed_bar_dt, 'timeframe_id', v_tf_id),
        NULL,
        v_tf_id
    );

    -- При нехватке слотов — лучший PnL; один GROUP BY, без коррелированного SUM на бумагу.
    -- Portfolio signals (acts_on=portfolio): record equity bar and process first
    PERFORM logic_portfolio_record_equity_bar(p_logic_id, v_tf_id, v_closed_bar_dt);
    SELECT did_close INTO v_portfolio_did_close
    FROM logic_process_portfolio_signal_groups(p_logic_id, v_tf_id, v_closed_bar_dt);
    IF COALESCE(v_portfolio_did_close, FALSE) THEN
        v_balance := logic_ensure_balance(p_logic_id);
        v_sizing_base := logic_position_sizing_base(p_logic_id, v_tf_id);
        v_cycle_budget := logic_exposure_cycle_budget(p_logic_id, v_tf_id);
        v_max_exposure := v_cycle_budget
            * (GREATEST(0, COALESCE(v_position_size_pct, 0)) / 100.0)
            * v_max_positions;
        v_spent_notional := logic_open_notional_exposure(p_logic_id, FALSE, '');
        v_open_positions := logic_count_open_positions(p_logic_id);
    END IF;
    FOR v_sec IN
        SELECT
            ls.security_id,
            COALESCE(ls.real_trading_paused, FALSE) AS real_trading_paused,
            COALESCE(ls.real_trading_paused_long, FALSE) AS real_trading_paused_long,
            COALESCE(ls.real_trading_paused_short, FALSE) AS real_trading_paused_short,
            COALESCE(ls.real_trading_inverted, FALSE) AS real_trading_inverted
        FROM logic_securities ls
        LEFT JOIN (
            SELECT lt.security_id,
                   COALESCE(SUM(lt.financial_result), 0) AS pnl
            FROM logic_trades lt
            JOIN sides s ON s.id = lt.side_id
            WHERE lt.logic_id = p_logic_id
              AND lt.is_test = FALSE
              AND NOT lt.is_shadow
              AND COALESCE(lt.opt_lane, '') = ''
              AND s.name = 'Close'
              AND lt.status IN ('filled', 'submitted')
            GROUP BY lt.security_id
        ) pnl ON pnl.security_id = ls.security_id
        WHERE ls.logic_id = p_logic_id AND ls.is_active = TRUE
          -- Денежный фонд только для парковки кэша, не для сигналов
          AND NOT logic_is_cash_fund_security(ls.security_id)
        ORDER BY COALESCE(pnl.pnl, 0) DESC,
                 ls.display_order NULLS LAST,
                 ls.id
    LOOP
        -- #990: повторный прогон подтверждённой группы — только для подтверждённой бумаги.
        IF v_group_filter_sec IS NOT NULL AND v_sec.security_id <> v_group_filter_sec THEN
            CONTINUE;
        END IF;
        v_lot_size := logic_security_lot_size(v_sec.security_id);
        v_is_futures := logic_security_is_futures(v_sec.security_id);

        FOR v_grp IN
            SELECT lis.position_event, lis.position_side, lis.signal_group
            FROM logic_indicator_signals lis
            WHERE lis.logic_id = p_logic_id AND lis.is_active = TRUE
              AND COALESCE(lis.signal_acts_on, 'security') <> 'portfolio'
            GROUP BY lis.position_event, lis.position_side, lis.signal_group
            ORDER BY lis.position_event, lis.position_side, lis.signal_group
        LOOP
            -- Shadow только для просевшей стороны; другая сторона бумаги остаётся боевой.
            v_is_shadow := COALESCE(v_logic.portfolio_trading_paused, FALSE)
                OR CASE lower(btrim(COALESCE(v_grp.position_side, '')))
                    WHEN 'long' THEN v_sec.real_trading_paused_long
                        OR (v_sec.real_trading_paused
                            AND NOT v_sec.real_trading_paused_long
                            AND NOT v_sec.real_trading_paused_short)
                    WHEN 'short' THEN v_sec.real_trading_paused_short
                        OR (v_sec.real_trading_paused
                            AND NOT v_sec.real_trading_paused_long
                            AND NOT v_sec.real_trading_paused_short)
                    ELSE v_sec.real_trading_paused
                END;
            -- Shadow → zero uses base logic only; paper inverted applies to real book.
            v_eff_inversion := (
                v_inversion <> CASE
                    WHEN v_is_shadow THEN FALSE
                    ELSE COALESCE(v_sec.real_trading_inverted, FALSE)
                END
            );
            v_all_ok := TRUE;
            v_formulas := NULL;
            v_signal_kind := NULL;
            v_pp := NULL;
            v_ind_dt := NULL;

            FOR v_sig IN
                SELECT lis.id, lis.position_event, lis.position_side, lis.signal_kind, lis.formula, lis.indicator_id
                FROM logic_indicator_signals lis
                WHERE lis.logic_id = p_logic_id
                  AND lis.is_active = TRUE
                  AND COALESCE(lis.signal_acts_on, 'security') <> 'portfolio'
                  AND lis.position_event = v_grp.position_event
                  AND lis.position_side = v_grp.position_side
                  AND lis.signal_group = v_grp.signal_group
                ORDER BY lis.display_order, lis.id
            LOOP
                -- ТФ сигнала (tf= в формуле) и его последний закрытый бар
                -- до закрытия бара логики — без заглядывания в будущее.
                SELECT * INTO v_pt
                FROM logic_signal_eval_point(v_sig.formula, v_tf_id, v_closed_bar_dt);
                IF v_pt.tf_id IS NULL OR v_pt.bar_dt IS NULL THEN
                    v_all_ok := FALSE;
                    PERFORM logic_trade_log(
                        p_logic_id,
                        'trade.not_ready',
                        format('Нет истории для tf сигнала: %s', v_sig.formula),
                        jsonb_build_object('formula', v_sig.formula),
                        v_sec.security_id,
                        v_tf_id
                    );
                    CONTINUE;
                END IF;

                SELECT * INTO v_eval
                FROM logic_signal_evaluate_at(
                    -- Inversion flips sides only (see backtest runner); keep conditions.
                    v_sig.id, v_sec.security_id, v_pt.tf_id, v_pt.bar_dt, FALSE
                );

                IF v_eval.close_price IS NULL THEN
                    v_all_ok := FALSE;
                    PERFORM logic_trade_log(
                        p_logic_id,
                        'trade.not_ready',
                        format(
                            'Нет данных на свече %s для security=%s signal=%s',
                            v_closed_bar_dt, v_sec.security_id, v_sig.formula
                        ),
                        jsonb_build_object(
                            'closed_bar', v_closed_bar_dt,
                            'security_id', v_sec.security_id,
                            'formula', v_sig.formula,
                            'position_event', v_grp.position_event,
                            'position_side', v_grp.position_side
                        ),
                        v_sec.security_id,
                        v_tf_id
                    );
                    CONTINUE;
                END IF;

                IF v_signal_kind IS NULL THEN
                    v_signal_kind := v_sig.signal_kind;
                    v_pp := v_eval.close_price;
                    v_ind_dt := v_eval.bar_dt;
                END IF;
                v_formulas := CASE
                    WHEN v_formulas IS NULL THEN v_sig.formula
                    ELSE v_formulas || ' AND ' || v_sig.formula
                END;

                IF COALESCE(v_eval.ok, FALSE) THEN
                    PERFORM logic_signal_record_fire(
                        v_sig.id, p_logic_id, v_sec.security_id, v_tf_id,
                        v_eval.bar_dt, v_eval.close_price,
                        v_sig.position_side, v_sig.signal_kind
                    );
                    PERFORM logic_trade_log(
                        p_logic_id,
                        'trade.signal_hit',
                        format(
                            'Сигнал %s/%s/%s: %s',
                            v_sig.position_event, v_sig.position_side, v_sig.signal_kind, v_sig.formula
                        ),
                        jsonb_build_object(
                            'formula', v_sig.formula,
                            'position_event', v_sig.position_event,
                            'pp', v_eval.close_price,
                            'ind_value', v_eval.ind_value,
                            'bar_dt', v_eval.bar_dt
                        ),
                        v_sec.security_id,
                        v_tf_id
                    );
                ELSE
                    v_all_ok := FALSE;
                    PERFORM logic_trade_log(
                        p_logic_id,
                        'trade.signal_skip',
                        format(
                            'Условие не выполнено: %s (pp=%s, value=%s)',
                            v_sig.formula, v_eval.close_price, v_eval.ind_value
                        ),
                        jsonb_build_object(
                            'formula', v_sig.formula,
                            'position_event', v_sig.position_event,
                            'signal_kind', v_sig.signal_kind,
                            'position_side', v_sig.position_side,
                            'pp', v_eval.close_price,
                            'ind_value', v_eval.ind_value,
                            'bar_dt', v_eval.bar_dt
                        ),
                        v_sec.security_id,
                        v_tf_id
                    );
                END IF;
            END LOOP;

            IF NOT v_all_ok OR v_pp IS NULL OR v_formulas IS NULL THEN
                CONTINUE;
            END IF;

            v_eff_side := lower(COALESCE(v_grp.position_side, 'long'));
            IF v_eff_inversion THEN
                v_eff_side := CASE WHEN v_eff_side = 'long' THEN 'short' ELSE 'long' END;
            END IF;

            -- #972: повторный прогон после подтверждения — создаём только подтверждённую группу.
            IF (COALESCE(v_group_filter_event, '') <> '' OR COALESCE(v_group_filter_side, '') <> ''
                OR v_group_filter_group IS NOT NULL)
               AND (v_group_filter_event <> lower(COALESCE(v_grp.position_event, 'open'))
                    OR v_group_filter_side <> lower(COALESCE(v_grp.position_side, 'long'))
                    OR (v_group_filter_group IS NOT NULL
                        AND v_grp.signal_group <> v_group_filter_group)) THEN
                CONTINUE;
            END IF;
            -- #972: подтверждение типа сигнала. Все активные сигналы группы сработали (AND), но
            -- у одного из них включено подтверждение — вход придерживается на N секунд: создаётся
            -- запись logic_signal_confirm_pending, после deadline финализатор сверяет цену и лишь
            -- при подтверждении направления повторно прогоняет эту группу на баре bar_dt.
            IF NOT v_confirm_disabled THEN
                SELECT COALESCE(max(lis.signal_confirm_sec), 0)
                INTO v_confirm_sec
                FROM logic_indicator_signals lis
                WHERE lis.logic_id = p_logic_id
                  AND lis.is_active = TRUE
                  AND lis.position_event = v_grp.position_event
                  AND lis.position_side = v_grp.position_side
                  AND lis.signal_group = v_grp.signal_group
                  AND lis.signal_confirm_sec > 0;
                IF v_confirm_sec > 0 THEN
                    v_expected_dir := CASE
                        WHEN lower(COALESCE(v_signal_kind, 'trend')) = 'counter'
                            THEN CASE WHEN v_eff_side = 'long' THEN 'up' ELSE 'down' END
                        ELSE CASE WHEN v_eff_side = 'long' THEN 'up' ELSE 'down' END
                    END;
                    INSERT INTO logic_signal_confirm_pending (
                        logic_id, security_id, timeframe_id, bar_dt,
                        position_event, position_side, signal_group, signal_kind, formula,
                        fire_price, expected_dir, confirm_sec, deadline
                    )
                    VALUES (
                        p_logic_id, v_sec.security_id, v_tf_id, v_closed_bar_dt,
                        v_grp.position_event, v_grp.position_side, v_grp.signal_group,
                        v_signal_kind, v_formulas,
                        v_pp, v_expected_dir, v_confirm_sec,
                        CURRENT_TIMESTAMP + make_interval(secs => v_confirm_sec)
                    )
                    ON CONFLICT (logic_id, security_id, timeframe_id, bar_dt, position_event, position_side, signal_group)
                    DO NOTHING;
                    PERFORM logic_trade_log(
                        p_logic_id,
                        'trade.confirm_wait',
                        format('Сигнал %s/%s придержан: проверка направления цены через %s с',
                            v_grp.position_event, v_grp.position_side, v_confirm_sec),
                        jsonb_build_object(
                            'closed_bar', v_closed_bar_dt,
                            'security_id', v_sec.security_id,
                            'fire_price', v_pp,
                            'expected_dir', v_expected_dir
                        ),
                        v_sec.security_id,
                        v_tf_id
                    );
                    CONTINUE;
                END IF;
            END IF;

            v_held_long := CASE
                WHEN v_eff_side = 'long'
                THEN logic_long_position_qty(p_logic_id, v_sec.security_id, v_is_shadow)
                ELSE 0
            END;
            v_held_short := CASE
                WHEN v_eff_side = 'short'
                THEN logic_short_position_qty(p_logic_id, v_sec.security_id, v_is_shadow)
                ELSE 0
            END;
            v_is_open_event := COALESCE(v_grp.position_event, 'open') = 'open';

                IF v_eff_side = 'long' THEN
                IF v_is_open_event THEN
                    IF v_held_long > 0 OR (NOT v_is_shadow AND v_open_positions >= v_max_positions) THEN
                        CONTINUE;
                    END IF;
                    -- Гэп-фильтр входа: свежая цена ушла от цены сигнала больше порога — пропуск.
                    IF NOT v_is_shadow AND v_max_open_gap_pct > 0 THEN
                        SELECT * INTO v_fresh FROM logic_fresh_order_price(p_logic_id, v_sec.security_id, v_tf_id);
                        IF v_fresh.price IS NOT NULL AND v_fresh.bar_dt IS NOT NULL
                           AND v_fresh.bar_dt >= v_closed_bar_dt AND COALESCE(v_pp, 0) > 0
                           AND ABS(v_fresh.price - v_pp) / v_pp * 100.0 > v_max_open_gap_pct THEN
                            PERFORM logic_trade_log(
                                p_logic_id,
                                'trade.gap_skip',
                                format(
                                    'Гэп %s%% > %s%%: цена сигнала %s → рынок %s — вход пропущен',
                                    round(ABS(v_fresh.price - v_pp) / v_pp * 100.0, 2),
                                    v_max_open_gap_pct, v_pp, v_fresh.price
                                ),
                                jsonb_build_object(
                                    'security_id', v_sec.security_id,
                                    'pp', v_pp,
                                    'fresh_price', v_fresh.price,
                                    'fresh_bar_dt', v_fresh.bar_dt,
                                    'max_open_gap_pct', v_max_open_gap_pct
                                ),
                                v_sec.security_id,
                                v_tf_id
                            );
                            CONTINUE;
                        END IF;
                    END IF;
                    -- Остаток под потолком %×макс.позиций (не весь баланс целиком).
                    v_room := GREATEST(0, v_max_exposure - v_spent_notional);
                    IF v_max_order_amount IS NOT NULL AND v_max_order_amount > 0 THEN
                        v_room := LEAST(v_room, v_max_order_amount);
                    END IF;
                    v_quantity := logic_calc_open_quantity(
                        v_cycle_budget, v_position_size_pct, v_pp, v_lot_size, v_room
                    );
                    -- Буфер цены исполнения: qty по худшей цене pp×(1+буфер) — меньше шанс займа.
                    IF v_quantity >= v_lot_size AND v_gap_buffer_pct > 0 THEN
                        v_q2 := logic_calc_open_quantity(
                            v_cycle_budget, v_position_size_pct,
                            v_pp * (1.0 + v_gap_buffer_pct / 100.0), v_lot_size, v_room
                        );
                        IF v_q2 < v_quantity THEN
                            v_quantity := v_q2;
                        END IF;
                    END IF;
                    IF v_quantity < v_lot_size THEN
                        -- Фьючерсы: % депозита / цена контракта часто даёт 0 → 1 лот
                        -- (только при известной базе; акции — без force 1 лот)
                        IF v_is_futures AND v_cycle_budget IS NOT NULL AND v_cycle_budget > 0
                           AND v_lot_size * v_pp <= v_room THEN
                            v_quantity := v_lot_size;
                        ELSE
                            CONTINUE;
                        END IF;
                    END IF;
                    v_order_notional := v_quantity * v_pp;
                    IF v_order_notional > v_room + 0.000001 THEN
                        CONTINUE;
                    END IF;
                    v_side_id := v_side_open_id;
                    v_action_id := v_action_long_id;
                    v_direction := 'BUY';
                ELSE
                    IF v_held_long <= 0 THEN
                        CONTINUE;
                    END IF;
                    v_quantity := v_held_long::INTEGER;
                    v_side_id := v_side_close_id;
                    v_action_id := v_action_long_id;
                    v_direction := 'SELL';
                END IF;
            ELSIF v_is_open_event THEN
                IF v_held_short > 0 OR (NOT v_is_shadow AND v_open_positions >= v_max_positions) THEN
                    CONTINUE;
                END IF;
                -- Гэп-фильтр входа (шорт): свежая цена ушла от цены сигнала больше порога — пропуск.
                IF NOT v_is_shadow AND v_max_open_gap_pct > 0 THEN
                    SELECT * INTO v_fresh FROM logic_fresh_order_price(p_logic_id, v_sec.security_id, v_tf_id);
                    IF v_fresh.price IS NOT NULL AND v_fresh.bar_dt IS NOT NULL
                       AND v_fresh.bar_dt >= v_closed_bar_dt AND COALESCE(v_pp, 0) > 0
                       AND ABS(v_fresh.price - v_pp) / v_pp * 100.0 > v_max_open_gap_pct THEN
                        PERFORM logic_trade_log(
                            p_logic_id,
                            'trade.gap_skip',
                            format(
                                'Гэп %s%% > %s%%: цена сигнала %s → рынок %s — вход пропущен',
                                round(ABS(v_fresh.price - v_pp) / v_pp * 100.0, 2),
                                v_max_open_gap_pct, v_pp, v_fresh.price
                            ),
                            jsonb_build_object(
                                'security_id', v_sec.security_id,
                                'pp', v_pp,
                                'fresh_price', v_fresh.price,
                                'fresh_bar_dt', v_fresh.bar_dt,
                                'max_open_gap_pct', v_max_open_gap_pct
                            ),
                            v_sec.security_id,
                            v_tf_id
                        );
                        CONTINUE;
                    END IF;
                END IF;
                -- Short: тот же потолок, что и long (10×10% = 100% базы и т.д.).
                v_room := GREATEST(0, v_max_exposure - v_spent_notional);
                IF v_max_order_amount IS NOT NULL AND v_max_order_amount > 0 THEN
                    v_room := LEAST(v_room, v_max_order_amount);
                END IF;
                v_quantity := logic_calc_open_quantity(
                    v_cycle_budget, v_position_size_pct, v_pp, v_lot_size, v_room
                );
                -- Буфер цены исполнения (шорт): qty по цене pp×(1+буфер) — номинал под контролем.
                IF v_quantity >= v_lot_size AND v_gap_buffer_pct > 0 THEN
                    v_q2 := logic_calc_open_quantity(
                        v_cycle_budget, v_position_size_pct,
                        v_pp * (1.0 + v_gap_buffer_pct / 100.0), v_lot_size, v_room
                    );
                    IF v_q2 < v_quantity THEN
                        v_quantity := v_q2;
                    END IF;
                END IF;
                IF v_quantity < v_lot_size THEN
                    IF v_is_futures AND v_cycle_budget IS NOT NULL AND v_cycle_budget > 0
                       AND v_lot_size * v_pp <= v_room THEN
                        v_quantity := v_lot_size;
                    ELSE
                        CONTINUE;
                    END IF;
                END IF;
                v_order_notional := v_quantity * v_pp;
                IF v_order_notional > v_room + 0.000001 THEN
                    CONTINUE;
                END IF;
                v_side_id := v_side_open_id;
                v_action_id := v_action_short_id;
                v_direction := 'SELL';
            ELSE
                IF v_held_short <= 0 THEN
                    CONTINUE;
                END IF;
                v_quantity := v_held_short::INTEGER;
                v_side_id := v_side_close_id;
                v_action_id := v_action_short_id;
                v_direction := 'BUY';
            END IF;

            v_is_simulated := v_logic.account_type = 'fake';
            v_broker_order_id := NULL;
            v_status := 'filled';
            v_note := NULL;
            v_commission := 0;

            -- Shadow (pause/resume track): paper only — never PostOrder to broker.
            IF v_logic.account_type <> 'fake' AND NOT v_is_shadow THEN
                v_is_simulated := FALSE;
                BEGIN
                    SELECT sp.tbank_figi INTO v_figi
                    FROM security_prefixes sp
                    WHERE sp.security_id = v_sec.security_id
                      AND sp.tbank_figi IS NOT NULL
                    ORDER BY sp.exchange_id
                    LIMIT 1;

                    IF v_figi IS NULL THEN
                        v_status := 'rejected';
                        v_note := 'Нет tbank_figi для бумаги';
                    ELSE
                        -- Пауза между реальными заявками: без неё пачка сигналов
                        -- упирается в лимиты T-Bank API (HTTP 429) и отклоняется.
                        PERFORM pg_sleep(0.30);
                        v_order := tbank_post_order(
                            v_logic.account_id, v_figi, v_quantity, v_pp, v_direction,
                            logic_order_execution(p_logic_id)
                        );
                        v_broker_order_id := COALESCE(
                            v_order->>'orderId',
                            v_order->>'order_id',
                            v_order->'orderState'->>'orderId'
                        );
                        v_status := tbank_trade_status_from_post_order(v_order);
                        -- Точная цена исполнения важна для потолка exposure:
                        -- если PostOrder не дал цену/комиссию — добираем из GetOrderState.
                        v_c := tbank_order_commission(v_order);
                        IF v_c > 0 THEN
                            v_commission := v_c;
                        END IF;
                        v_up := logic_order_fill_unit_price(v_order);
                        IF (v_commission <= 0 OR v_up IS NULL) AND v_broker_order_id IS NOT NULL THEN
                            BEGIN
                                v_state := tbank_get_order_state(
                                    v_logic.account_id, v_broker_order_id
                                );
                                v_c := tbank_order_commission(v_state);
                                IF v_c > 0 THEN
                                    v_commission := v_c;
                                END IF;
                                v_status := COALESCE(
                                    NULLIF(tbank_trade_status_from_post_order(v_state), 'rejected'),
                                    v_status
                                );
                                IF v_up IS NULL THEN
                                    v_up := logic_order_fill_unit_price(v_state);
                                END IF;
                            EXCEPTION
                                WHEN OTHERS THEN
                                    NULL;
                            END;
                        END IF;
                        IF v_up IS NOT NULL AND v_up > 0 THEN
                            v_pp := v_up;
                        END IF;
                        IF v_status = 'rejected' THEN
                            v_note := v_order::TEXT;
                        END IF;
                    END IF;
                EXCEPTION
                    WHEN undefined_function THEN
                        v_status := 'rejected';
                        v_note := 'tbank_post_order недоступен (нет HTTP-расширения)';
                    WHEN OTHERS THEN
                        v_status := 'rejected';
                        v_note := SQLERRM;
                END;
            END IF;

            INSERT INTO logic_trades (
                logic_id, account_id, security_id, timeframe_id,
                side_id, action_id, position_event, signal_kind, signal_formula,
                quantity, price, commission, bar_dt, is_simulated, is_fictitious, is_shadow, is_test,
                opt_lane, broker_order_id, status, note
            )
            VALUES (
                p_logic_id, v_logic.account_id, v_sec.security_id, v_tf_id,
                v_side_id, v_action_id, v_grp.position_event, v_signal_kind, v_formulas,
                -- bar_dt сделки = бар ТФ логики (стабильная идемпотентность,
                -- даже если члены AND-группы на разных tf=)
                v_quantity, v_pp, COALESCE(v_commission, 0), v_closed_bar_dt, v_is_simulated, FALSE, v_is_shadow, FALSE,
                '', v_broker_order_id, v_status, v_note
            )
            ON CONFLICT (logic_id, security_id, position_event, action_id, bar_dt, is_test, is_shadow, opt_lane) DO NOTHING
            RETURNING id INTO v_trade_id;

            IF v_trade_id IS NULL THEN
                CONTINUE;
            END IF;

            v_created := v_created + 1;

            -- Бюджет цикла: учитываем номинал боевого Open (в т.ч. short — иначе маржа нарастает)
            IF NOT v_is_shadow
               AND v_is_open_event
               AND v_status <> 'rejected'
               AND v_quantity IS NOT NULL
               AND v_pp IS NOT NULL THEN
                v_spent_notional := v_spent_notional + (v_quantity * v_pp);
            END IF;

            IF NOT v_is_shadow AND v_logic.account_type = 'fake' AND v_balance IS NOT NULL AND v_status <> 'rejected' THEN
                v_balance := logic_trade_finalize(v_trade_id, v_balance);
                v_notional := v_quantity * v_pp;
                v_is_open := v_is_open_event;
                IF v_eff_side = 'long' THEN
                    v_balance := v_balance + CASE WHEN v_is_open THEN -v_notional ELSE v_notional END;
                ELSE
                    v_balance := v_balance + CASE WHEN v_is_open THEN v_notional ELSE -v_notional END;
                END IF;
                IF v_is_open AND NOT v_is_shadow THEN
                    v_open_positions := v_open_positions + 1;
                ELSIF NOT v_is_open AND NOT v_is_shadow THEN
                    v_open_positions := GREATEST(0, v_open_positions - 1);
                END IF;
                v_balance := logic_cash_set_param(p_logic_id, v_balance);
            ELSIF NOT v_is_shadow THEN
                PERFORM logic_trade_finalize(v_trade_id, v_balance);
                -- Real: перечитать остаток с брокера (не paper ± notional к миллиону)
                IF v_logic.account_type <> 'fake' THEN
                    v_balance := logic_ensure_balance(p_logic_id);
                END IF;
                IF v_is_open_event AND v_status <> 'rejected' THEN
                    v_open_positions := v_open_positions + 1;
                ELSIF NOT v_is_open_event AND v_status <> 'rejected' THEN
                    v_open_positions := GREATEST(0, v_open_positions - 1);
                END IF;
            ELSE
                PERFORM logic_trade_finalize(v_trade_id, NULL);
            END IF;

            -- Switch same bar: after Close free exposure + refresh % base (cash in/out).
            -- Never refresh after Open — short proceeds must not inflate the cycle base.
            IF NOT v_is_shadow
               AND NOT v_is_open_event
               AND v_status <> 'rejected' THEN
                v_spent_notional := logic_open_notional_exposure(p_logic_id, FALSE, '');
                v_sizing_base := logic_position_sizing_base(p_logic_id, v_tf_id);
                v_cycle_budget := logic_exposure_cycle_budget(p_logic_id, v_tf_id);
                v_max_exposure := v_cycle_budget
                    * (GREATEST(0, COALESCE(v_position_size_pct, 0)) / 100.0)
                    * v_max_positions;
            END IF;

            PERFORM logic_trade_log(
                p_logic_id,
                'trade.created',
                format('Сделка #%s qty=%s price=%s status=%s', v_trade_id, v_quantity, v_pp, v_status),
                jsonb_build_object(
                    'trade_id', v_trade_id,
                    'quantity', v_quantity,
                    'price', v_pp,
                    'status', v_status,
                    'position_event', v_grp.position_event,
                    'position_side', v_grp.position_side,
                    'effective_side', v_eff_side,
                    'global_inversion', v_inversion,
                    'security_inversion', COALESCE(v_sec.real_trading_inverted, FALSE),
                    'signal_kind', v_signal_kind,
                    'formula', v_formulas,
                    'bar_dt', v_ind_dt
                ),
                v_sec.security_id,
                v_tf_id
            );
        END LOOP;
    END LOOP;

    -- OPT challenger books (paper) + promote window
    BEGIN
        v_created := v_created + process_logic_opt_trades(p_logic_id, v_tf_id, v_closed_bar_dt);
        PERFORM logic_opt_maybe_promote(p_logic_id, v_tf_id, v_closed_bar_dt);
    EXCEPTION
        WHEN undefined_function THEN
            NULL;
        WHEN OTHERS THEN
            PERFORM logic_trade_log(
                p_logic_id,
                'opt.error',
                format('OPT runner: %s', SQLERRM),
                jsonb_build_object('sqlstate', SQLSTATE),
                NULL,
                v_tf_id
            );
    END;

    PERFORM logic_upsert_param(
        p_logic_id,
        'last_trade_check_at',
        to_char(CURRENT_TIMESTAMP, 'YYYY-MM-DD"T"HH24:MI:SS'),
        'text'
    );
    -- #972: повторный прогон подтверждённой группы не должен откатывать дедуп-маркер.
    IF NOT v_confirm_disabled THEN
        PERFORM logic_upsert_param(
            p_logic_id,
            'last_trade_bar_dt',
            to_char(v_closed_bar_dt, 'YYYY-MM-DD"T"HH24:MI:SS'),
            'text'
        );
    END IF;

    IF v_created = 0 THEN
        PERFORM logic_trade_log(
            p_logic_id,
            'trade.bar_done',
            format('Свеча %s проверена, сделок не создано', v_closed_bar_dt),
            jsonb_build_object('closed_bar', v_closed_bar_dt),
            NULL,
            v_tf_id
        );
    END IF;

    RETURN v_created;
END;
$$;

COMMENT ON FUNCTION process_logic_trades(INTEGER) IS
'AND внутри signal_group, OR между группами (position_event × position_side × signal_group): сделка, '
'если все активные сигналы хотя бы одной группы сработали; signal_group=0 — историческая одна AND-группа; '
'рейтинг сигнала на логике обновляется через pending на следующей свече TF; '
'при OPT() — бумажные ветки opt_lane и promote каждые opt_eval_candles';

CREATE OR REPLACE FUNCTION run_trade_cycle()
RETURNS JSONB
LANGUAGE plpgsql AS $$
DECLARE
    v_logic RECORD;
    v_total_created INTEGER := 0;
    v_total_stops INTEGER := 0;
    v_total_signals INTEGER := 0;
    v_processed INTEGER := 0;
    v_skipped_bt INTEGER := 0;
    v_got_lock BOOLEAN;
BEGIN
    v_got_lock := pg_try_advisory_lock(hashtext('multilogictrade_run_trade_cycle'));
    IF NOT v_got_lock THEN
        PERFORM app_tech_log_event('trade-runner', 'cycle.skip', 'Пропуск: другой цикл уже выполняется', 'postgresql');
        RETURN jsonb_build_object('skipped', TRUE, 'reason', 'locked');
    END IF;

    IF trade_runner_require_ui() AND NOT trade_runner_ui_is_active() THEN
        PERFORM pg_advisory_unlock(hashtext('multilogictrade_run_trade_cycle'));
        PERFORM app_tech_log_event(
            'trade-runner',
            'cycle.skip',
            'Пропуск: UI не активен (APP_TRADE_RUNNER_REQUIRE_UI=1)',
            'postgresql'
        );
        RETURN jsonb_build_object('skipped', TRUE, 'reason', 'ui_inactive');
    END IF;

    PERFORM app_tech_log_event('trade-runner', 'cycle.start', 'run_trade_cycle начат', 'postgresql');

    FOR v_logic IN
        SELECT l.id, l.is_enabled,
               COALESCE(l.use_as_terminal_signal, FALSE) AS use_sig
        FROM logics l
        JOIN accounts a ON a.id = l.account_id
        WHERE (l.is_enabled = TRUE OR COALESCE(l.use_as_terminal_signal, FALSE))
          AND a.is_active = TRUE
        ORDER BY l.id
    LOOP
        -- Не мешать бэктесту той же логики (цены/индикаторы/сделки)
        IF EXISTS (
            SELECT 1
            FROM logic_backtest_runs r
            WHERE r.logic_id = v_logic.id
              AND r.status IN ('pending', 'loading_prices', 'loading_indicators', 'running')
        ) THEN
            v_skipped_bt := v_skipped_bt + 1;
            CONTINUE;
        END IF;

        v_processed := v_processed + 1;
        IF v_logic.use_sig THEN
            v_total_signals := v_total_signals + process_logic_terminal_signals(v_logic.id);
        END IF;
        IF v_logic.is_enabled THEN
            v_total_stops := v_total_stops + process_logic_stops(v_logic.id);
            v_total_created := v_total_created + process_logic_trades(v_logic.id);
            PERFORM logic_park_excess_cash(v_logic.id);
        END IF;
    END LOOP;

    PERFORM pg_advisory_unlock(hashtext('multilogictrade_run_trade_cycle'));

    -- #972: финализируем отложенные подтверждения сигналов (свежие цены, повтор групп).
    BEGIN
        PERFORM logic_signal_confirm_finalize();
    EXCEPTION
        WHEN OTHERS THEN
            PERFORM app_tech_log_event(
                'trade-runner',
                'cycle.confirm_error',
                format('logic_signal_confirm_finalize: %s', SQLERRM),
                'postgresql',
                'error',
                NULL, NULL, NULL, NULL
            );
    END;

    CALL touch_trade_runner_last_ok('postgresql');

    PERFORM app_tech_log_event(
        'trade-runner',
        'cycle.end',
        format(
            'processed=%s stops=%s created=%s signals=%s skip_bt=%s',
            v_processed, v_total_stops, v_total_created, v_total_signals, v_skipped_bt
        ),
        'postgresql',
        'event',
        NULL,
        NULL,
        NULL,
        jsonb_build_object(
            'processed', v_processed,
            'stops', v_total_stops,
            'created', v_total_created,
            'signals', v_total_signals,
            'skipped_backtest', v_skipped_bt
        )
    );

    RETURN jsonb_build_object(
        'processed', v_processed,
        'stops', v_total_stops,
        'created', v_total_created,
        'signals', v_total_signals,
        'skipped_backtest', v_skipped_bt,
        'at', CURRENT_TIMESTAMP
    );
EXCEPTION
    WHEN OTHERS THEN
        PERFORM pg_advisory_unlock(hashtext('multilogictrade_run_trade_cycle'));
        RAISE;
END;
$$;

COMMENT ON FUNCTION run_trade_cycle() IS
'Цикл торговли по включённым logics (пропуск логик с активным бэктестом). '
'Node fallback предпочтителен: по логике отдельно (короткие tx). pg_cron — эта функция.';

-- ============================================================
-- Сигналы логик в терминал (use_as_terminal_signal): анализирует
-- только open-сигналы логики на закрытой свече её TF и записывает
-- logic_terminal_signals (НЕ торгует). Терминал добавляет бумагу+ТФ
-- для ручного решения пользователя.
-- ============================================================
CREATE OR REPLACE FUNCTION process_logic_terminal_signals(p_logic_id INTEGER)
RETURNS INTEGER
LANGUAGE plpgsql AS $$
DECLARE
    v_logic RECORD;
    v_tf_id INTEGER;
    v_tf_sec INTEGER;
    v_closed_bar_dt TIMESTAMP;
    v_last_bar_raw TEXT;
    v_last_bar_dt TIMESTAMP;
    v_grp RECORD;
    v_sec RECORD;
    v_sig RECORD;
    v_pt RECORD;
    v_eval RECORD;
    v_all_ok BOOLEAN;
    v_formulas TEXT;
    v_signal_kind TEXT;
    v_pp NUMERIC;
    v_eff_side TEXT;
    v_inversion BOOLEAN;
    v_created INTEGER := 0;
    v_ids_dedup INTEGER[] := ARRAY[]::INTEGER[];
    v_ind_ids INTEGER[] := ARRAY[]::INTEGER[];
    v_eval_sec INTEGER;
    v_new_id BIGINT;
    -- Подстановка количества/суммы в блок сделок терминала (расчёт лота логики).
    -- База/проценты считаются ОДИН раз на вызов (для real — один запрос T-Bank).
    v_sizing_base NUMERIC := 0;
    v_size_pct NUMERIC := 10;
    v_max_amt NUMERIC := NULL;
    v_base_ready BOOLEAN := FALSE;
    v_lot INTEGER := 1;
    v_sugg_qty INTEGER := 0;
    v_sugg_amount NUMERIC := 0;
    v_confirm_disabled BOOLEAN;      -- #972: повторный прогон при подтверждении цены
    v_confirm_sec INTEGER;           -- #972: настройка подтверждения группы (сек)
    v_group_filter_event TEXT;       -- #972: создавать только подтверждённую группу
    v_group_filter_side TEXT;
    v_group_filter_group INTEGER;    -- OR-группа подтверждённого сигнала
    v_group_filter_sec INTEGER;      -- #990: подтверждение на уровне бумаги (security_id)
    v_expected_dir TEXT;             -- #972: направление подтверждения up/down
    v_light_ignore_dedup BOOLEAN;    -- #990: молния пересчитывает закрытый бар даже если цикл уже его обработал
BEGIN
    SELECT l.id, l.account_id, a.account_type,
           COALESCE(l.use_as_terminal_signal, FALSE) AS use_sig
    INTO v_logic
    FROM logics l
    JOIN accounts a ON a.id = l.account_id
    WHERE l.id = p_logic_id
      AND a.is_active = TRUE;

    IF NOT FOUND OR NOT COALESCE(v_logic.use_sig, FALSE) THEN
        RETURN 0;
    END IF;

    v_tf_id := logic_resolve_timeframe_id(p_logic_id);
    IF v_tf_id IS NULL THEN
        PERFORM logic_trade_log(p_logic_id, 'signal.skip', 'Не задан timeframe в logic_params');
        RETURN 0;
    END IF;

    SELECT t.sec INTO v_tf_sec FROM timeframes t WHERE t.id = v_tf_id;
    -- Бар обработки: app.lightning_bar_dt = последний ЗАКРЫТЫЙ бар ТФ для молнии (#990);
    -- см. comment в process_logic_trades.
    v_closed_bar_dt := COALESCE(
        NULLIF(current_setting('app.lightning_bar_dt', TRUE), '')::TIMESTAMP,
        logic_last_closed_bar_dt(v_tf_sec)
    );
    IF v_closed_bar_dt IS NULL THEN
        PERFORM logic_trade_log(p_logic_id, 'signal.skip', 'Не удалось вычислить закрытую свечу TF', NULL, NULL, v_tf_id);
        RETURN 0;
    END IF;

    -- #972: подтверждение типа сигнала (см. process_logic_trades).
    v_confirm_disabled := COALESCE(NULLIF(current_setting('app.confirm_disabled', TRUE), '')::BOOLEAN, FALSE);
    -- #990: молния считает последний ЗАКРЫТЫЙ бар и не должна «глохнуть» из-за дедуп-маркера
    -- уже обработанного цикла бара — пересчитывает (дубли гасит ON CONFLICT).
    v_light_ignore_dedup := COALESCE(NULLIF(current_setting('app.lightning_ignore_dedup', TRUE), '')::BOOLEAN, FALSE);
    v_group_filter_event := lower(NULLIF(current_setting('app.confirm_group_event', TRUE), ''));
    v_group_filter_side := lower(NULLIF(current_setting('app.confirm_group_side', TRUE), ''));
    v_group_filter_group := NULLIF(current_setting('app.confirm_group_signal_group', TRUE), '')::INTEGER;
    v_group_filter_sec := NULLIF(current_setting('app.confirm_group_sec', TRUE), '')::INTEGER;
    v_confirm_sec := 0;

    -- Своя дедуп-ямка свечей: сигналы прогрессируют независимо от торговых last_trade_bar_dt.
    v_last_bar_raw := btrim(COALESCE(get_logic_param_text(p_logic_id, 'terminal_signal_last_bar_dt'), ''));
    IF v_last_bar_raw <> '' THEN
        BEGIN
            v_last_bar_dt := v_last_bar_raw::TIMESTAMP;
            IF v_closed_bar_dt <= v_last_bar_dt AND NOT v_confirm_disabled
               AND NOT v_light_ignore_dedup THEN
                RETURN 0;
            END IF;
        EXCEPTION WHEN OTHERS THEN
            NULL;
        END;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM logic_indicator_signals lis
        WHERE lis.logic_id = p_logic_id AND lis.is_active = TRUE
          AND lower(COALESCE(lis.position_event, 'open')) = 'open'
    ) OR NOT EXISTS (
        SELECT 1 FROM logic_securities ls
        WHERE ls.logic_id = p_logic_id AND ls.is_active = TRUE
    ) THEN
        PERFORM logic_upsert_param(p_logic_id, 'terminal_signal_last_bar_dt',
            to_char(v_closed_bar_dt, 'YYYY-MM-DD"T"HH24:MI:SS'), 'text');
        RETURN 0;
    END IF;

    -- Цены + значения индикаторов (как в process_logic_trades): бумаги из logic_securities.
    -- Догружаем недостающие closed-свечи инкрементально, чтобы сигналы проходили без
    -- открытых панелей терминала и без включённой торговли (skip_http не используется).
    -- Явная 4-арг сигнатура FALSE: защита от старых 3-арг overload'ов в живой БД.
    CALL logic_refresh_market_data(p_logic_id, v_tf_id, v_closed_bar_dt, FALSE);

    PERFORM logic_ensure_non_trading_periods(p_logic_id);
    IF logic_skip_signal_by_periods(p_logic_id, v_closed_bar_dt) THEN
        PERFORM logic_trade_log(p_logic_id, 'signal.skip', 'Неторговый период (сигнал в терминал не выдаётся)', NULL, NULL, v_tf_id);
        PERFORM logic_upsert_param(p_logic_id, 'terminal_signal_last_bar_dt',
            to_char(v_closed_bar_dt, 'YYYY-MM-DD"T"HH24:MI:SS'), 'text');
        RETURN 0;
    END IF;

    v_inversion := get_logic_param_boolean(p_logic_id, 'inversion', FALSE);

    FOR v_sec IN
        SELECT ls.security_id,
               COALESCE(ls.real_trading_inverted, FALSE) AS real_trading_inverted
        FROM logic_securities ls
        WHERE ls.logic_id = p_logic_id AND ls.is_active = TRUE
          AND NOT logic_is_cash_fund_security(ls.security_id)
        ORDER BY ls.display_order NULLS LAST, ls.id
    LOOP
        -- #990: повторный прогон подтверждённой группы — только для подтверждённой бумаги.
        IF v_group_filter_sec IS NOT NULL AND v_sec.security_id <> v_group_filter_sec THEN
            CONTINUE;
        END IF;
        FOR v_grp IN
            SELECT lis.position_event, lis.position_side, lis.signal_group
            FROM logic_indicator_signals lis
            WHERE lis.logic_id = p_logic_id AND lis.is_active = TRUE
              AND lower(COALESCE(lis.position_event, 'open')) = 'open'
              AND COALESCE(lis.signal_acts_on, 'security') <> 'portfolio'
            GROUP BY lis.position_event, lis.position_side, lis.signal_group
            ORDER BY lis.position_side, lis.signal_group
        LOOP
            v_all_ok := TRUE;
            v_formulas := NULL;
            v_signal_kind := NULL;
            v_pp := NULL;
            v_ids_dedup := ARRAY[]::INTEGER[];
            v_ind_ids := ARRAY[]::INTEGER[];

            FOR v_sig IN
                SELECT lis.id, lis.position_side, lis.signal_kind, lis.formula, lis.indicator_id
                FROM logic_indicator_signals lis
                WHERE lis.logic_id = p_logic_id
                  AND lis.is_active = TRUE
                  AND COALESCE(lis.signal_acts_on, 'security') <> 'portfolio'
                  AND lis.position_event = v_grp.position_event
                  AND lis.position_side = v_grp.position_side
                  AND lis.signal_group = v_grp.signal_group
                ORDER BY lis.display_order, lis.id
            LOOP
                SELECT * INTO v_pt
                FROM logic_signal_eval_point(v_sig.formula, v_tf_id, v_closed_bar_dt);
                IF v_pt.tf_id IS NULL OR v_pt.bar_dt IS NULL THEN
                    v_all_ok := FALSE;
                    CONTINUE;
                END IF;

                SELECT * INTO v_eval
                FROM logic_signal_evaluate_at(
                    v_sig.id, v_sec.security_id, v_pt.tf_id, v_pt.bar_dt, FALSE
                );

                IF v_eval.close_price IS NULL THEN
                    v_all_ok := FALSE;
                    CONTINUE;
                END IF;

                -- Индикаторы отрисовки: только те, что оцениваются по ЭТОЙ бумаге
                -- (base_asset/contango считаются по другим бумагам — их на график не тянем).
                v_eval_sec := logic_signal_eval_security_id(v_sig.id, v_sec.security_id);
                IF v_eval_sec IS NOT NULL AND v_eval_sec = v_sec.security_id THEN
                    IF NOT (v_sig.indicator_id = ANY(v_ids_dedup)) THEN
                        v_ids_dedup := array_append(v_ids_dedup, v_sig.indicator_id);
                        v_ind_ids := array_append(v_ind_ids, v_sig.indicator_id);
                    END IF;
                END IF;

                IF v_signal_kind IS NULL THEN
                    v_signal_kind := v_sig.signal_kind;
                    v_pp := v_eval.close_price;
                END IF;
                v_formulas := CASE
                    WHEN v_formulas IS NULL THEN v_sig.formula
                    ELSE v_formulas || ' AND ' || v_sig.formula
                END;

                IF NOT COALESCE(v_eval.ok, FALSE) THEN
                    v_all_ok := FALSE;
                END IF;
            END LOOP;

            IF NOT v_all_ok OR v_pp IS NULL OR v_formulas IS NULL THEN
                CONTINUE;
            END IF;

            v_eff_side := lower(COALESCE(v_grp.position_side, 'long'));
            IF v_inversion <> v_sec.real_trading_inverted THEN
                v_eff_side := CASE WHEN v_eff_side = 'long' THEN 'short' ELSE 'long' END;
            END IF;

            -- #972: повторный прогон после подтверждения — создаём только подтверждённую группу.
            IF (COALESCE(v_group_filter_event, '') <> '' OR COALESCE(v_group_filter_side, '') <> ''
                OR v_group_filter_group IS NOT NULL)
               AND (v_group_filter_event <> lower(COALESCE(v_grp.position_event, 'open'))
                    OR v_group_filter_side <> lower(COALESCE(v_grp.position_side, 'long'))
                    OR (v_group_filter_group IS NOT NULL
                        AND v_grp.signal_group <> v_group_filter_group)) THEN
                CONTINUE;
            END IF;
            -- #972: подтверждение типа сигнала (см. process_logic_trades).
            IF NOT v_confirm_disabled THEN
                SELECT COALESCE(max(lis.signal_confirm_sec), 0)
                INTO v_confirm_sec
                FROM logic_indicator_signals lis
                WHERE lis.logic_id = p_logic_id
                  AND lis.is_active = TRUE
                  AND lis.position_event = v_grp.position_event
                  AND lis.position_side = v_grp.position_side
                  AND lis.signal_group = v_grp.signal_group
                  AND lis.signal_confirm_sec > 0;
                IF v_confirm_sec > 0 THEN
                    v_expected_dir := CASE
                        WHEN lower(COALESCE(v_signal_kind, 'trend')) = 'counter'
                            THEN CASE WHEN v_eff_side = 'long' THEN 'up' ELSE 'down' END
                        ELSE CASE WHEN v_eff_side = 'long' THEN 'up' ELSE 'down' END
                    END;
                    INSERT INTO logic_signal_confirm_pending (
                        logic_id, security_id, timeframe_id, bar_dt,
                        position_event, position_side, signal_group, signal_kind, formula,
                        fire_price, expected_dir, confirm_sec, deadline
                    )
                    VALUES (
                        p_logic_id, v_sec.security_id, v_tf_id, v_closed_bar_dt,
                        v_grp.position_event, v_grp.position_side, v_grp.signal_group,
                        v_signal_kind, v_formulas,
                        v_pp, v_expected_dir, v_confirm_sec,
                        CURRENT_TIMESTAMP + make_interval(secs => v_confirm_sec)
                    )
                    ON CONFLICT (logic_id, security_id, timeframe_id, bar_dt, position_event, position_side, signal_group)
                    DO NOTHING;
                    PERFORM logic_trade_log(
                        p_logic_id,
                        'signal.confirm_wait',
                        format('Сигнал %s/%s придержан: проверка направления цены через %s с',
                            v_grp.position_event, v_grp.position_side, v_confirm_sec),
                        jsonb_build_object(
                            'closed_bar', v_closed_bar_dt,
                            'security_id', v_sec.security_id,
                            'fire_price', v_pp,
                            'expected_dir', v_expected_dir
                        ),
                        v_sec.security_id,
                        v_tf_id
                    );
                    CONTINUE;
                END IF;
            END IF;

            -- Количество к подстановке в терминал: та же база/%/лот/потолок, что у
            -- боевого входа (логика_posSizing_base + logic_calc_open_quantity).
            v_sugg_qty := 0;
            v_sugg_amount := 0;
            IF v_pp IS NOT NULL AND v_pp > 0 THEN
                IF NOT v_base_ready THEN
                    v_sizing_base := logic_position_sizing_base(p_logic_id, v_tf_id);
                    -- Демо/фейковые сигнальные логики часто без current_balance:
                    -- подставляем расчёт из тестового депо логики, чтобы количество
                    -- и сумма в блоке сделок заполнялись (осталось нажать «Купить/Продать»).
                    IF COALESCE(v_sizing_base, 0) <= 0 THEN
                        v_sizing_base := COALESCE(
                            NULLIF(
                                get_logic_param_numeric(p_logic_id, 'current_balance', NULL), 0
                            ),
                            NULLIF(
                                get_logic_param_numeric(p_logic_id, 'initial_balance', NULL), 0
                            ),
                            NULLIF(
                                get_logic_param_numeric(p_logic_id, 'test_initial_balance', NULL), 0
                            ),
                            0
                        );
                    END IF;
                    v_size_pct := COALESCE(
                        get_logic_param_numeric(p_logic_id, 'position_size_pct', 10), 10
                    );
                    v_max_amt := NULLIF(
                        get_logic_param_numeric(p_logic_id, 'max_order_amount', NULL), 0
                    );
                    v_base_ready := TRUE;
                END IF;
                v_lot := logic_security_lot_size(v_sec.security_id);
                v_sugg_qty := logic_calc_open_quantity(
                    v_sizing_base, v_size_pct, v_pp, v_lot, v_max_amt
                );
                v_sugg_amount := round(v_sugg_qty * v_pp, 2);
            END IF;

            -- #982: жёсткая проверка флага ПЕРЕД записью. Функция могла начать
            -- работу, когда «сигнал в терминал» был включён, и затем выполнить
            -- долгую догрузку цен (logic_refresh_market_data) и расчёт
            -- индикаторов. Если галочку выключили УЖЕ во время выполнения —
            -- сигнал не создаём: отдельный SELECT видит свежие закоммиченные
            -- данные, поэтому выключение срабатывает сразу, а не со следующего
            -- цикла. RETURN — проход целиком прекращаем.
            IF NOT COALESCE(
                (SELECT l.use_as_terminal_signal FROM logics l WHERE l.id = p_logic_id),
                FALSE
            ) THEN
                RETURN v_created;
            END IF;

            INSERT INTO logic_terminal_signals (
                logic_id, security_id, timeframe_id, bar_dt,
                position_side, signal_kind, formula, price,
                suggested_quantity, suggested_amount, indicator_ids
            )
            VALUES (
                p_logic_id, v_sec.security_id, v_tf_id, v_closed_bar_dt,
                v_eff_side, v_signal_kind, v_formulas, v_pp,
                v_sugg_qty, v_sugg_amount, v_ind_ids
            )
            ON CONFLICT (logic_id, security_id, timeframe_id, bar_dt, position_side) DO NOTHING
            RETURNING id INTO v_new_id;

            IF v_new_id IS NULL THEN
                CONTINUE;
            END IF;

            v_created := v_created + 1;
            PERFORM logic_trade_log(
                p_logic_id,
                'signal.terminal',
                format('Сигнал в терминал: sec=%s side=%s', v_sec.security_id, v_eff_side),
                jsonb_build_object(
                    'closed_bar', v_closed_bar_dt,
                    'timeframe_id', v_tf_id,
                    'effective_side', v_eff_side,
                    'signal_kind', v_signal_kind,
                    'formula', v_formulas,
                    'price', v_pp,
                    'suggested_quantity', v_sugg_qty,
                    'suggested_amount', v_sugg_amount,
                    'indicator_ids', v_ind_ids
                ),
                v_sec.security_id,
                v_tf_id
            );
        END LOOP;
    END LOOP;

    -- #972: повторный прогон подтверждённой группы не должен откатывать дедуп-маркер.
    IF NOT v_confirm_disabled THEN
        PERFORM logic_upsert_param(p_logic_id, 'terminal_signal_last_bar_dt',
            to_char(v_closed_bar_dt, 'YYYY-MM-DD"T"HH24:MI:SS'), 'text');
    END IF;

    RETURN v_created;
END;
$$;

COMMENT ON FUNCTION process_logic_terminal_signals(INTEGER) IS
'Open-сигналы логики для терминала: записывает logic_terminal_signals (сделки НЕ исполняет). '
'Сторона — эффективная с учётом инверсий: long → покупка, short → продажа. '
'Плюс suggested_quantity/suggested_amount — количество/сумма к подстановке в блок сделок '
'терминала (расчёт лота логики: логика_posSizing_base + logic_calc_open_quantity). '
'Работает при use_as_terminal_signal=TRUE независимо от is_enabled (включённая логика торгует как обычно + сигналит в терминал). '
'Недостающие closed-свечи цен сигнальных бумаг догружаются инкрементально (1 HTTP через prices_topup_date_from), '
'поэтому сигналы проходят даже без открытых панелей терминала и без включённой торговли логики.';

-- ============================================================
-- Живая цена T-Bank для подтверждений (#985)
-- Один запрос MarketDataService/GetLastPrices по всем бумагам сразу.
-- Возвращает {"<security_id>": price, ...} для logic_signal_confirm_finalize;
-- при ошибке/нет токена/нет pgsql-http → {} (финализатор откатится на свечу).
-- http-типы не объявляются в DECLARE (их нет до CREATE EXTENSION http) —
-- используются прямо в запросе, который plpgsql разбирает в момент вызова.
-- ============================================================
CREATE OR REPLACE FUNCTION logic_live_prices(p_security_ids INTEGER[])
RETURNS JSONB
LANGUAGE plpgsql AS $$
DECLARE
    v_token TEXT;
    v_api_url TEXT;
    v_figis JSONB;
    v_status INTEGER;
    v_content TEXT;
    v_price NUMERIC;
    v_out JSONB := '{}'::jsonb;
    v_rec RECORD;
BEGIN
    IF p_security_ids IS NULL OR COALESCE(array_length(p_security_ids, 1), 0) = 0 THEN
        RETURN v_out;
    END IF;

    SELECT jsonb_agg(DISTINCT NULLIF(btrim(COALESCE(sp.tbank_figi, '')), ''))
    INTO v_figis
    FROM security_prefixes sp
    WHERE sp.security_id = ANY(p_security_ids)
      AND NULLIF(btrim(COALESCE(sp.tbank_figi, '')), '') IS NOT NULL
      AND sp.tbank_figi <> '0';
    IF v_figis IS NULL THEN
        RETURN v_out;
    END IF;

    v_token := get_tbank_token();
    IF v_token IS NULL OR btrim(v_token) = '' THEN
        RETURN v_out;
    END IF;
    v_api_url := get_tbank_api_url();

    BEGIN
        PERFORM configure_http_ssl();
        SELECT (r).status, (r).content INTO v_status, v_content
        FROM http((
            'POST',
            v_api_url || '/tinkoff.public.invest.api.contract.v1.MarketDataService/GetLastPrices',
            ARRAY[
                http_header('Authorization', 'Bearer ' || v_token),
                http_header('Accept', 'application/json')
            ],
            'application/json',
            jsonb_build_object('figi', v_figis)::TEXT
        )::http_request) r;
    EXCEPTION
        WHEN OTHERS THEN
            RETURN '{}'::jsonb;
    END;

    IF v_status IS DISTINCT FROM 200 OR v_content IS NULL THEN
        RETURN v_out;
    END IF;

    FOR v_rec IN
        SELECT sp.security_id AS sid, NULLIF(btrim(COALESCE(sp.tbank_figi, '')), '') AS figi
        FROM security_prefixes sp
        WHERE sp.security_id = ANY(p_security_ids)
          AND NULLIF(btrim(COALESCE(sp.tbank_figi, '')), '') IS NOT NULL
    LOOP
        SELECT (elem->'price'->>'units')::NUMERIC
             + COALESCE((elem->'price'->>'nano')::NUMERIC, 0) / 1000000000.0
        INTO v_price
        FROM jsonb_array_elements(COALESCE(v_content::JSONB -> 'lastPrices', '[]'::JSONB)) elem
        WHERE elem->>'figi' = v_rec.figi
        LIMIT 1;

        IF v_price IS NOT NULL AND v_price > 0 THEN
            v_out := v_out || jsonb_build_object(v_rec.sid::TEXT, v_price);
        END IF;
    END LOOP;

    RETURN v_out;
END;
$$;

COMMENT ON FUNCTION logic_live_prices(INTEGER[]) IS
'Живые последние цены T-Bank (MarketDataService/GetLastPrices) одним запросом для подтверждений сигналов (#985): '
'{"<security_id>": price, ...}; при ошибке/нет токена/pgsql-http → {} (финализатор откатится на свечу).';

-- ============================================================
-- Подтверждение типа сигнала (#972, #984, #985)
-- Финализатор отложенных подтверждений: берёт по истёкшему дедлайну записи
-- logic_signal_confirm_pending, берёт цену на момент проверки — приоритетно живую
-- цену T-Bank: из p_live_prices (её передаёт боевой раннер) либо, если аргумент
-- не передан (молния, SQL-цикл run_trade_cycle), тянет её сам через logic_live_prices
-- (#985); иначе свечу (logic_fresh_order_price) — сравнивает с fire_price по expected_dir и при
-- подтверждении направления повторно прогоняет process_logic_trades /
-- process_logic_terminal_signals на баре bar_dt с флагом app.confirm_disabled=TRUE
-- (дедуп обходится, создаётся только подтверждённая группа). Вызывается из
-- run_trade_cycle(), боевого цикла api/trade-runner.js и logic_lightning_run.
-- ============================================================
-- #984: старая сигнатура без аргументов и новая с параметром DEFAULT дают
-- неоднозначность при 0-арг вызове («function is not unique»). Снимаем старую.
DROP FUNCTION IF EXISTS logic_signal_confirm_finalize();

CREATE OR REPLACE FUNCTION logic_signal_confirm_finalize(
    p_live_prices JSONB DEFAULT NULL
)
RETURNS INTEGER
LANGUAGE plpgsql AS $$
DECLARE
    v_pend RECORD;
    v_check_price NUMERIC;
    v_ok BOOLEAN;
    v_note TEXT;
    v_created INTEGER := 0;
    v_created_this INTEGER := 0;
    v_bt_skip BOOLEAN := FALSE;
    v_live JSONB := p_live_prices;
BEGIN
    -- #985: если боевой раннер не передал живые цены (молния, SQL-цикл
    -- run_trade_cycle), тянем их сами одним запросом T-Bank GetLastPrices
    -- по бумагам всех созревших подтверждений. При сбое v_live = NULL → свеча.
    IF v_live IS NULL THEN
        BEGIN
            SELECT logic_live_prices(array_agg(DISTINCT p.security_id))
            INTO v_live
            FROM logic_signal_confirm_pending p
            WHERE p.status = 'pending'
              AND p.deadline <= CURRENT_TIMESTAMP;
        EXCEPTION
            WHEN OTHERS THEN
                v_live := NULL;
        END;
    END IF;

    FOR v_pend IN
        SELECT p.id, p.logic_id, p.security_id, p.timeframe_id, p.bar_dt,
               p.position_event, p.position_side, p.signal_group, p.signal_kind, p.formula,
               p.fire_price, p.expected_dir, p.confirm_sec, p.deadline,
               l.is_enabled, COALESCE(l.use_as_terminal_signal, FALSE) AS use_sig,
               a.is_active AS account_active
        FROM logic_signal_confirm_pending p
        JOIN logics l ON l.id = p.logic_id
        JOIN accounts a ON a.id = l.account_id
        WHERE p.status = 'pending'
          AND p.deadline <= CURRENT_TIMESTAMP
        ORDER BY p.deadline, p.id
        FOR UPDATE SKIP LOCKED
    LOOP
        -- Бэктест логики идёт впереди — не мешаем ему (та же проверка, что в боевом цикле).
        v_bt_skip := FALSE;
        BEGIN
            SELECT coalesce(bool_or(bt.status IN ('running', 'queued')), FALSE)
            INTO v_bt_skip
            FROM logic_backtest_runs bt
            WHERE bt.logic_id = v_pend.logic_id
              AND bt.status IN ('running', 'queued');
        EXCEPTION
            WHEN undefined_table THEN
                v_bt_skip := FALSE;
        END;

        IF v_bt_skip OR NOT COALESCE(v_pend.account_active, FALSE) THEN
            UPDATE logic_signal_confirm_pending
            SET status = 'failed',
                note = CASE WHEN v_bt_skip THEN 'backtest busy' ELSE 'account inactive' END,
                confirmed_at = CURRENT_TIMESTAMP
            WHERE id = v_pend.id;
            CONTINUE;
        END IF;

        -- Цена на момент проверки. Приоритет — живая цена T-Bank в v_live
        -- ({"<security_id>": price, ...}): либо из p_live_prices раннера, либо
        -- добранная самим финализатором (#985). Сверка идёт по ней, а не по
        -- устаревшей свече стоп-ТФ. Если живой цены нет — откат на свечу
        -- (logic_refresh_market_data + logic_fresh_order_price). Скаляр (не RECORD):
        -- при исключении до SELECT INTO запись остаётся «не присвоенной» и чтение
        -- v_fresh.* падает с 55000.
        v_check_price := NULL;
        IF v_live IS NOT NULL THEN
            v_check_price := NULLIF(v_live ->> v_pend.security_id::text, '')::numeric;
        END IF;
        IF v_check_price IS NULL OR v_check_price <= 0 THEN
            v_check_price := NULL;
            BEGIN
                CALL logic_refresh_market_data(v_pend.logic_id, v_pend.timeframe_id, v_pend.bar_dt);
                SELECT fp.price INTO v_check_price
                FROM logic_fresh_order_price(v_pend.logic_id, v_pend.security_id, v_pend.timeframe_id) fp;
            EXCEPTION
                WHEN OTHERS THEN
                    v_check_price := NULL;
            END;
        END IF;

        v_ok := FALSE;
        v_note := NULL;
        IF v_check_price IS NOT NULL AND v_pend.fire_price IS NOT NULL
           AND v_check_price <> v_pend.fire_price THEN
            v_ok := (v_check_price > v_pend.fire_price) = (v_pend.expected_dir = 'up');
            IF NOT v_ok THEN
                v_note := format(
                    'цена %s против ожидания %s (была %s)', v_check_price, v_pend.expected_dir, v_pend.fire_price
                );
            END IF;
        ELSIF v_check_price IS NULL THEN
            v_note := 'цена недоступна';
        ELSE
            v_note := 'цена не изменилась';
        END IF;

        UPDATE logic_signal_confirm_pending
        SET status = CASE WHEN v_ok THEN 'confirmed' ELSE 'failed' END,
            check_price = v_check_price,
            note = v_note,
            confirmed_at = CURRENT_TIMESTAMP
        WHERE id = v_pend.id;

        IF NOT v_ok THEN
            PERFORM logic_trade_log(
                v_pend.logic_id,
                'trade.confirm_failed',
                format('Сигнал %s/%s НЕ подтверждён: %s',
                    v_pend.position_event, v_pend.position_side, COALESCE(v_note, 'цена не изменилась')),
                jsonb_build_object(
                    'closed_bar', v_pend.bar_dt,
                    'security_id', v_pend.security_id,
                    'fire_price', v_pend.fire_price,
                    'check_price', v_check_price,
                    'expected_dir', v_pend.expected_dir
                ),
                v_pend.security_id,
                v_pend.timeframe_id
            );
            CONTINUE;
        END IF;

        -- Подтверждено: повторно прогоняем боевые процессы на ОРИГИНАЛЬНОМ баре bar_dt.
        -- app.lightning_bar_dt фиксирует v_closed_bar_dt, app.confirm_disabled обходит дедуп
        -- и не перезаписывает last_trade_bar_dt, app.confirm_group_{event,side} создаёт
        -- только подтверждённую группу, app.confirm_group_sec — только подтверждённую бумагу (#990).
        PERFORM set_config('app.lightning_bar_dt', to_char(v_pend.bar_dt, 'YYYY-MM-DD"T"HH24:MI:SS'), TRUE);
        PERFORM set_config('app.confirm_disabled', 'TRUE', TRUE);
        PERFORM set_config('app.confirm_group_event', v_pend.position_event, TRUE);
        PERFORM set_config('app.confirm_group_side', v_pend.position_side, TRUE);
        PERFORM set_config('app.confirm_group_signal_group', COALESCE(v_pend.signal_group, 0)::text, TRUE);
        PERFORM set_config('app.confirm_group_sec', v_pend.security_id::text, TRUE);

        v_created_this := 0;
        IF COALESCE(v_pend.is_enabled, FALSE) THEN
            v_created_this := process_logic_trades(v_pend.logic_id);
        END IF;
        IF COALESCE(v_pend.use_sig, FALSE) THEN
            v_created_this := v_created_this + process_logic_terminal_signals(v_pend.logic_id);
        END IF;
        v_created := v_created + v_created_this;

        PERFORM set_config('app.lightning_bar_dt', '', TRUE);
        PERFORM set_config('app.confirm_disabled', '', TRUE);
        PERFORM set_config('app.confirm_group_event', '', TRUE);
        PERFORM set_config('app.confirm_group_side', '', TRUE);
        PERFORM set_config('app.confirm_group_signal_group', '', TRUE);
        PERFORM set_config('app.confirm_group_sec', '', TRUE);

        IF v_created_this = 0 THEN
            PERFORM logic_trade_log(
                v_pend.logic_id,
                'trade.confirm_ok',
                format('Сигнал %s/%s подтверждён, но сделка не создана',
                    v_pend.position_event, v_pend.position_side),
                jsonb_build_object('closed_bar', v_pend.bar_dt),
                v_pend.security_id,
                v_pend.timeframe_id
            );
        ELSE
            PERFORM logic_trade_log(
                v_pend.logic_id,
                'trade.confirm_ok',
                format('Сигнал %s/%s подтверждён: создано %s',
                    v_pend.position_event, v_pend.position_side, v_created_this),
                jsonb_build_object('closed_bar', v_pend.bar_dt),
                v_pend.security_id,
                v_pend.timeframe_id
            );
        END IF;
    END LOOP;

    RETURN v_created;
END;
$$;

COMMENT ON FUNCTION logic_signal_confirm_finalize(JSONB) IS
'Финализатор отложенных подтверждений сигналов (#972, #984, #985): по истёкшему дедлайну сравнивает '
'цену на момент проверки (живая цена T-Bank из p_live_prices либо, если аргумент не передан, добранная '
'самим финализатором через logic_live_prices; иначе свеча logic_fresh_order_price) '
'с fire_price по expected_dir и при подтверждении направления повторно прогоняет '
'process_logic_trades / process_logic_terminal_signals на исходном баре (app.confirm_disabled '
'обходит дедуп, app.confirm_group_* — только группу). p_live_prices — jsonb {"<security_id>": price}.
Вызывается из run_trade_cycle(), боевого цикла api/trade-runner.js и logic_lightning_run.';

-- ============================================================
-- Диагностика «молнии» (#991): почему на баре нет сигналов — чтобы кнопка
-- «Запросить сигналы» при нуле объясняла причину, а не молчала: нет активных
-- сигналов/бумаг, неторговый период, ошибки загрузки цен/сигналов/сделок,
-- когда были последние сигналы по логике. Только чтение, без захвата лока.
-- ============================================================
CREATE OR REPLACE FUNCTION logic_lightning_diagnostics(
    p_logic_id INTEGER,
    p_tf_id INTEGER,
    p_bar_dt TIMESTAMP
)
RETURNS JSONB
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_active_signals INTEGER := 0;
    v_active_securities INTEGER := 0;
    v_pending INTEGER := 0;
    v_last_signal_bar TIMESTAMP;
    v_last_signal_count INTEGER := 0;
    v_last_processed TEXT;
    v_non_trading BOOLEAN := FALSE;
    v_price_errors INTEGER := 0;
    v_signal_errors INTEGER := 0;
    v_trade_errors INTEGER := 0;
    v_last_error TEXT;
BEGIN
    SELECT count(*) INTO v_active_signals
    FROM logic_indicator_signals lis
    WHERE lis.logic_id = p_logic_id
      AND lis.is_active = TRUE
      AND lower(COALESCE(lis.position_event, 'open')) = 'open';

    SELECT count(*) INTO v_active_securities
    FROM logic_securities ls
    WHERE ls.logic_id = p_logic_id AND ls.is_active = TRUE;

    SELECT count(*) INTO v_pending
    FROM logic_signal_confirm_pending WHERE logic_id = p_logic_id;

    -- Самый свежий бар логики, на котором уже есть сигналы в терминал.
    SELECT bar_dt, cnt INTO v_last_signal_bar, v_last_signal_count
    FROM (
        SELECT bar_dt, count(*)::int AS cnt
        FROM logic_terminal_signals
        WHERE logic_id = p_logic_id
        GROUP BY bar_dt
        ORDER BY bar_dt DESC
        LIMIT 1
    ) s;

    -- Бар, который цикл уже обработал (дедуп-маркер самой логики).
    v_last_processed := NULLIF(
        btrim(COALESCE(get_logic_param_text(p_logic_id, 'terminal_signal_last_bar_dt'), '')),
        '');

    IF p_bar_dt IS NOT NULL THEN
        v_non_trading := logic_skip_signal_by_periods(p_logic_id, p_bar_dt);
    END IF;

    -- Ошибки последних прогонов «молнии» (за 2 часа) — почему часть бумаг не посчиталась.
    SELECT
        count(*) FILTER (WHERE operation = 'lightning.prices_http_error'),
        count(*) FILTER (WHERE operation = 'lightning.signal_error'),
        count(*) FILTER (WHERE operation = 'lightning.trade_error')
    INTO v_price_errors, v_signal_errors, v_trade_errors
    FROM app_tech_log
    WHERE logic_id = p_logic_id
      AND created_at > now() - interval '2 hours'
      AND operation IN ('lightning.prices_http_error', 'lightning.signal_error', 'lightning.trade_error');

    -- Последнее сообщение об ошибке (для показа причины в UI).
    SELECT a.message INTO v_last_error
    FROM app_tech_log a
    WHERE a.logic_id = p_logic_id
      AND a.created_at > now() - interval '2 hours'
      AND a.operation IN ('lightning.prices_http_error', 'lightning.signal_error', 'lightning.trade_error')
    ORDER BY a.created_at DESC
    LIMIT 1;

    RETURN jsonb_build_object(
        'active_signals', COALESCE(v_active_signals, 0),
        'active_securities', COALESCE(v_active_securities, 0),
        'pending_total', COALESCE(v_pending, 0),
        'last_signal_bar_dt', CASE WHEN v_last_signal_bar IS NULL THEN NULL
            ELSE to_char(v_last_signal_bar, 'YYYY-MM-DD"T"HH24:MI:SS') END,
        'last_signal_count', COALESCE(v_last_signal_count, 0),
        'last_processed_bar_dt', v_last_processed,
        'non_trading_period', COALESCE(v_non_trading, FALSE),
        'price_errors', COALESCE(v_price_errors, 0),
        'signal_errors', COALESCE(v_signal_errors, 0),
        'trade_errors', COALESCE(v_trade_errors, 0),
        'last_error', v_last_error
    );
END;
$$;

COMMENT ON FUNCTION logic_lightning_diagnostics(INTEGER, INTEGER, TIMESTAMP) IS
'Диагностика «молнии» (#991): почему на закрытом баре нет сигналов — активные сигналы/бумаги, '
'неторговый период, ошибки загрузки цен/сигналов/сделок за 2 ч и последний бар с сигналами. '
'Только чтение, без захвата advisory-lock.';

-- ============================================================
-- #1022: «сдвинутый» ТФ для кнопки «Запросить сигналы» / молнии.
-- Ряд баров ТФ логики собирается из минуток так, что ПРАВЫЙ край каждого
-- бара совпадает с последней закрытой минутой момента нажатия (например,
-- 15:07–15:22), а не с сеткой :00/:15/:30/:45. Сигнал считается на последнем
-- таком баре. Ряд существует только внутри вызова: чтение prices подменяется
-- временной таблицей (search_path = pg_temp, public) и удаляется до коммита;
-- в БД ничего не сохраняется. Минутки читаются из public.prices как обычно и
-- остаются в базе.
-- ============================================================
CREATE OR REPLACE FUNCTION logic_lightning_shifted_signals(
    p_logic_id INTEGER,
    p_tf_id INTEGER,
    p_tf_sec INTEGER,
    p_anchor TIMESTAMP
)
RETURNS JSONB
LANGUAGE plpgsql AS $$
DECLARE
    v_src_id INTEGER;
    v_src_sec INTEGER;
    v_shift_dt TIMESTAMP;
    v_depth INTEGER;
    v_max_period INTEGER := 0;
    v_warmup INTEGER := 0;
    v_from TIMESTAMP;
    v_sec_ids INTEGER[];
    v_xtf RECORD;
    v_created INTEGER := 0;
    v_bars INTEGER := 0;
    v_old_path TEXT := current_setting('search_path');
    v_prev_marker TEXT;
BEGIN
    IF p_tf_sec IS NULL OR p_tf_sec <= 0 OR p_anchor IS NULL THEN
        RETURN jsonb_build_object('ok', FALSE, 'reason', 'bad_args');
    END IF;

    SELECT id, sec INTO v_src_id, v_src_sec
    FROM timeframes WHERE sec >= 60 AND sec <= 300 ORDER BY sec LIMIT 1;
    IF v_src_id IS NULL THEN
        RETURN jsonb_build_object('ok', FALSE, 'reason', 'no_minute_source');
    END IF;

    v_shift_dt := p_anchor - (p_tf_sec * INTERVAL '1 second');

    -- Глубина истории: по максимальному period в формулах (+ прогрев),
    -- с запасом ×3 и минимумом 120 бар (Longer periods need more warmup).
    SELECT COALESCE(MAX(m.period), 0) INTO v_max_period
    FROM logic_indicator_signals lis
    CROSS JOIN LATERAL (
        SELECT (regexp_matches(lis.formula, 'period[[:space:]]*=[[:space:]]*([0-9]{1,4})', 'g'))[1]::INT AS period
    ) m
    WHERE lis.logic_id = p_logic_id AND lis.is_active = TRUE;

    v_depth := GREATEST(120, 3 * COALESCE(v_max_period, 0) + 10);
    v_depth := LEAST(v_depth, 2000);
    v_from := v_shift_dt - (v_depth * p_tf_sec * INTERVAL '1 second');

    SELECT array_agg(security_id) INTO v_sec_ids
    FROM logic_securities WHERE logic_id = p_logic_id AND is_active = TRUE;
    IF v_sec_ids IS NULL THEN
        RETURN jsonb_build_object('ok', FALSE, 'reason', 'no_securities');
    END IF;

    -- Сдвинутый ряд — только на время вызова.
    DROP TABLE IF EXISTS pg_temp.prices;
    CREATE TEMP TABLE prices (LIKE public.prices INCLUDING DEFAULTS) ON COMMIT DROP;
    CREATE UNIQUE INDEX ON pg_temp.prices (security_id, timeframe_id, dt);

    -- Бары логики: правый край кратен p_anchor, минутки группируются в бары.
    INSERT INTO pg_temp.prices (
        security_id, timeframe_id, dt, open_price, high_price, low_price,
        close_price, volume, value, contract_prefix
    )
    SELECT p.security_id, p_tf_id, g.bar_dt,
           (array_agg(p.open_price ORDER BY p.dt))[1],
           MAX(p.high_price), MIN(p.low_price),
           (array_agg(p.close_price ORDER BY p.dt DESC))[1],
           SUM(p.volume), SUM(p.value), MAX(p.contract_prefix)
    FROM public.prices p
    CROSS JOIN LATERAL (
        SELECT p_anchor
             - CEIL(EXTRACT(EPOCH FROM (p_anchor - p.dt)) / p_tf_sec)
               * (p_tf_sec * INTERVAL '1 second') AS bar_dt
    ) g
    WHERE p.timeframe_id = v_src_id
      AND p.security_id = ANY(v_sec_ids)
      AND p.dt > v_from
      AND p.dt <= p_anchor - INTERVAL '1 minute'
    GROUP BY p.security_id, g.bar_dt
    HAVING g.bar_dt >= v_from;

    -- Доп. ТФ формул (tf=): тот же приём, своя глубина по своему секундному шагу.
    FOR v_xtf IN
        SELECT x.tf_id AS tf_id, t.sec AS sec
        FROM logic_signal_extra_tf_ids(p_logic_id, p_tf_id) x
        JOIN timeframes t ON t.id = x.tf_id
        WHERE x.tf_id IS NOT NULL
          AND x.tf_id <> p_tf_id
          AND t.sec > 0
    LOOP
        INSERT INTO pg_temp.prices (
            security_id, timeframe_id, dt, open_price, high_price, low_price,
            close_price, volume, value, contract_prefix
        )
        SELECT p.security_id, v_xtf.tf_id, g.bar_dt,
               (array_agg(p.open_price ORDER BY p.dt))[1],
               MAX(p.high_price), MIN(p.low_price),
               (array_agg(p.close_price ORDER BY p.dt DESC))[1],
               SUM(p.volume), SUM(p.value), MAX(p.contract_prefix)
        FROM public.prices p
        CROSS JOIN LATERAL (
            SELECT p_anchor
                 - CEIL(EXTRACT(EPOCH FROM (p_anchor - p.dt)) / v_xtf.sec)
                   * (v_xtf.sec * INTERVAL '1 second') AS bar_dt
        ) g
        WHERE p.timeframe_id = v_src_id
          AND p.security_id = ANY(v_sec_ids)
          AND p.dt > (v_shift_dt - (v_depth * v_xtf.sec * INTERVAL '1 second'))
          AND p.dt <= p_anchor - INTERVAL '1 minute'
        GROUP BY p.security_id, g.bar_dt
        HAVING g.bar_dt >= (v_shift_dt - (v_depth * v_xtf.sec * INTERVAL '1 second'));
    END LOOP;

    SELECT count(*) INTO v_bars FROM pg_temp.prices;

    -- Дальше все чтения prices внутри оценки сигналов идут в сдвинутый ряд.
    PERFORM set_config('search_path', 'pg_temp, public', TRUE);
    PERFORM set_config('app.lightning_bar_dt',
                       to_char(v_shift_dt, 'YYYY-MM-DD"T"HH24:MI:SS'), TRUE);
    PERFORM set_config('app.lightning_ignore_dedup', '1', TRUE);
    -- #1022: не догружать/не резэмплить нативные бары в сдвинутый ряд.
    PERFORM set_config('app.lightning_skip_refresh', '1', TRUE);
    -- #1022: маркер обработанного бара цикла не должен сдвигаться сдвинутым ТФ —
    -- иначе цикл пропустит следующий настоящий бар (например, 15:30).
    v_prev_marker := NULLIF(btrim(COALESCE(
        get_logic_param_text(p_logic_id, 'terminal_signal_last_bar_dt'), '')), '');
    v_created := process_logic_terminal_signals(p_logic_id);
    IF v_prev_marker IS NULL THEN
        -- Удаляем только свой сдвинутый маркер — запись боевого цикла не трогаем.
        DELETE FROM logic_params
        WHERE logic_id = p_logic_id
          AND param_key = 'terminal_signal_last_bar_dt'
          AND param_value = to_char(v_shift_dt, 'YYYY-MM-DD"T"HH24:MI:SS');
    ELSE
        PERFORM logic_upsert_param(
            p_logic_id, 'terminal_signal_last_bar_dt', v_prev_marker, 'text'
        );
    END IF;
    PERFORM set_config('app.lightning_skip_refresh', '', TRUE);
    PERFORM set_config('app.lightning_ignore_dedup', '', TRUE);
    PERFORM set_config('search_path', v_old_path, TRUE);

    DROP TABLE pg_temp.prices;

    RETURN jsonb_build_object(
        'ok', TRUE,
        'created', v_created,
        'bar_dt', to_char(v_shift_dt, 'YYYY-MM-DD"T"HH24:MI:SS'),
        'anchor', to_char(p_anchor, 'YYYY-MM-DD"T"HH24:MI:SS'),
        'depth', v_depth,
        'max_period', v_max_period,
        'bars', v_bars,
        'history_from', to_char(v_from, 'YYYY-MM-DD"T"HH24:MI:SS')
    );
EXCEPTION
    WHEN OTHERS THEN
        BEGIN
            PERFORM set_config('search_path', v_old_path, TRUE);
            DROP TABLE IF EXISTS pg_temp.prices;
        EXCEPTION WHEN OTHERS THEN
            NULL;
        END;
        RETURN jsonb_build_object('ok', FALSE, 'reason', 'shifted_error', 'error', SQLERRM);
END;
$$;

COMMENT ON FUNCTION logic_lightning_shifted_signals(INTEGER, INTEGER, INTEGER, TIMESTAMP) IS
'#1022: считает сигналы логики на «сдвинутом» ТФ — бары собираются из минуток так, '
'что правый край совпадает с последней закрытой минутой (не сетка :00/:15/...); '
'ряд живёт только внутри вызова (temp prices + search_path) и в БД не сохраняется.';


-- ============================================================
-- Молния (#960): ручная проверка сигналов логики на момент нажатия.
-- Виртуальный бар логики = начало интервала её ТФ, в котором находится
-- момент нажатия (последний бар частичный — не ждём его закрытия).
-- Данные: минутный источник (M1/M2/M5) догружается HTTP до момента нажатия
-- и резэмплится в ТФ логики и доп. ТФ формул; боевые процессы сами
-- досчитывают индикаторы до виртуального бара, применяют дедуп
-- (не дублировать с боевым циклом) и исполняют по настройкам логики.
-- ============================================================
CREATE OR REPLACE FUNCTION logic_lightning_run(
    p_logic_id INTEGER,
    p_at TIMESTAMP,
    p_log_only BOOLEAN DEFAULT FALSE
)
RETURNS JSONB
LANGUAGE plpgsql AS $$
DECLARE
    v_logic RECORD;
    v_tf_id INTEGER;
    v_tf_sec INTEGER;
    v_bar_dt TIMESTAMP;
    v_moment TIMESTAMP;
    v_src_id INTEGER;
    v_src_sec INTEGER;
    v_date_from DATE;
    v_date_to DATE;
    v_need_last_min TIMESTAMP;
    v_loaded BOOLEAN;
    v_sec RECORD;
    v_xtf RECORD;
    v_trade INTEGER := 0;
    v_term INTEGER := 0;
    v_term_on_bar INTEGER := 0;
    v_pend_before INTEGER;
    v_pend_after INTEGER;
    v_pend_created INTEGER := 0;
    v_max_confirm INTEGER := 0;
    v_err TEXT;
    v_shift JSONB;               -- #1022: результат сдвинутого ТФ
    v_shift_dt TIMESTAMP;        -- #1022: бар сдвинутого ряда
BEGIN
    SELECT l.id, l.account_id, a.account_type,
           COALESCE(l.is_enabled, FALSE) AS is_enabled,
           COALESCE(l.use_as_terminal_signal, FALSE) AS use_sig
    INTO v_logic
    FROM logics l
    JOIN accounts a ON a.id = l.account_id
    WHERE l.id = p_logic_id
      AND a.is_active = TRUE;

    IF NOT FOUND THEN
        RETURN jsonb_build_object('ok', FALSE, 'reason', 'logic_not_found');
    END IF;

    v_tf_id := logic_resolve_timeframe_id(p_logic_id);
    IF v_tf_id IS NULL THEN
        RETURN jsonb_build_object('ok', FALSE, 'reason', 'no_timeframe');
    END IF;

    SELECT sec INTO v_tf_sec FROM timeframes t WHERE t.id = v_tf_id;
    IF v_tf_sec IS NULL OR v_tf_sec <= 0 THEN
        RETURN jsonb_build_object('ok', FALSE, 'reason', 'invalid_timeframe');
    END IF;

    -- Момент нажатия не может быть в будущем.
    v_moment := LEAST(COALESCE(p_at, CURRENT_TIMESTAMP), CURRENT_TIMESTAMP);
    -- #990: считаем на последнем ЗАКРЫТОМ баре ТФ (как боевой цикл), а не на текущем
    -- частичном — иначе кнопка на строке логики показывает сигналы на незакрытом баре
    -- и расходится с тем, что публикует цикл на закрытии свечи.
    v_bar_dt := logic_last_closed_bar_dt(v_tf_sec, v_moment);
    IF v_bar_dt IS NULL THEN
        RETURN jsonb_build_object('ok', FALSE, 'reason', 'no_closed_bar');
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM logic_indicator_signals lis
        WHERE lis.logic_id = p_logic_id AND lis.is_active = TRUE
    ) OR NOT EXISTS (
        SELECT 1 FROM logic_securities ls
        WHERE ls.logic_id = p_logic_id AND ls.is_active = TRUE
    ) THEN
        RETURN jsonb_build_object(
            'ok', TRUE,
            'reason', 'no_active_signals_or_securities',
            'bar_dt', to_char(v_bar_dt, 'YYYY-MM-DD"T"HH24:MI:SS'),
            'at', to_char(v_moment, 'YYYY-MM-DD"T"HH24:MI:SS'),
            'timeframe_id', v_tf_id,
            'is_enabled', v_logic.is_enabled,
            'use_sig', v_logic.use_sig,
            'trade_created', 0,
            'terminal_signals_created', 0,
            'terminal_signals_on_bar', 0,
            'pending_created', 0,
            'max_confirm_sec', 0,
            'diagnostics', logic_lightning_diagnostics(p_logic_id, v_tf_id, v_bar_dt)
        );
    END IF;

    -- Минутный источник: наименьший из доступных M1/M2/M5.
    SELECT id, sec INTO v_src_id, v_src_sec
    FROM timeframes
    WHERE sec >= 60 AND sec <= 300
    ORDER BY sec
    LIMIT 1;
    IF v_src_id IS NULL THEN
        RETURN jsonb_build_object('ok', FALSE, 'reason', 'no_minute_source');
    END IF;

    v_date_from := v_bar_dt::date;
    v_date_to   := v_moment::date;

    -- #987: сериализация с боевым циклом одним общим advisory-lock. Иначе длинные
    -- транзакции «молнии» и цикла вставляют одни и те же свечи `prices` и конфликтуют
    -- (дедлоки/ожидание локов → запрос кнопки зависает). xact-lock освобождается
    -- автоматически в конце оператора, утечки нет; тот же ключ держат
    -- api/trade-runner.js и run_trade_cycle(). При занятости возвращаем busy.
    IF NOT pg_try_advisory_xact_lock(hashtext('multilogictrade_run_trade_cycle')) THEN
        RETURN jsonb_build_object(
            'ok', FALSE, 'reason', 'busy', 'busy', TRUE,
            'bar_dt', to_char(v_bar_dt, 'YYYY-MM-DD"T"HH24:MI:SS'),
            'timeframe_id', v_tf_id,
            'is_enabled', v_logic.is_enabled,
            'use_sig', v_logic.use_sig,
            'diagnostics', logic_lightning_diagnostics(p_logic_id, v_tf_id, v_bar_dt)
        );
    END IF;

    -- T-Bank может долго не отвечать: ждём не более 1,5 с и уходим в MOEX fallback.
    -- Задаём таймаут через session-переменную (transaction-local), а НЕ http_set_curlopt:
    -- настройки curl живут на соединении и, переиспользуясь пулом, «протекали» в обычную
    -- загрузку свечей (тайм-аут 1,5 с) → массовые 502 на /api/prices/refresh.
    -- configure_http_ssl() применяет это значение только к вызовам внутри этого оператора.
    PERFORM set_config('app.http_timeout_ms', '1500', TRUE);

    -- #972: финализируем уже созревшие отложенные подтверждения (вновь созданные
    -- при этом прогоне имеют deadline в будущем — сюда не попадают).
    IF NOT p_log_only THEN
        BEGIN
            PERFORM logic_signal_confirm_finalize();
        EXCEPTION
            WHEN OTHERS THEN
                NULL;
        END;
    END IF;

    -- #990: сколько отложенных подтверждений (logic_signal_confirm_pending) добавит
    -- этот прогон — нужно кнопке «Запросить сигналы», т.к. open-сигналы с confirm_sec
    -- выдаются в терминал/на сделку не сразу, а после подтверждения цены.
    SELECT count(*) INTO v_pend_before
    FROM logic_signal_confirm_pending WHERE logic_id = p_logic_id;

    -- #993: не перекачивать уже загруженные минутки. Последняя нужная минута —
    -- конец закрытого бара (bar_dt + tf_sec - src_sec), т.е. последняя минута,
    -- входящая в интервал закрытого бара. Если она уже в prices — HTTP пропускаем.
    v_need_last_min := v_bar_dt
        + (GREATEST(v_tf_sec - v_src_sec, 0) * INTERVAL '1 second');

    -- Подготовка данных на виртуальный бар: свежие минуты + резample в ТФ логики
    -- и доп. ТФ формул сигналов (tf= в формулах).
    FOR v_sec IN
        SELECT security_id
        FROM logic_securities
        WHERE logic_id = p_logic_id AND is_active = TRUE
        ORDER BY security_id
    LOOP
        v_loaded := FALSE;
        -- Пропускаем HTTP, если минутки уже покрывают закрытый бар ИЛИ сам закрытый
        -- бар уже собран (у неликвидных бумаг минуты могут заканчиваться раньше).
        IF NOT EXISTS (
            SELECT 1 FROM prices p
            WHERE p.security_id = v_sec.security_id
              AND p.timeframe_id = v_src_id
              AND p.dt >= v_need_last_min
        ) AND NOT EXISTS (
            SELECT 1 FROM prices p
            WHERE p.security_id = v_sec.security_id
              AND p.timeframe_id = v_tf_id
              AND p.dt = v_bar_dt
        ) THEN
            BEGIN
                CALL load_prices_http(v_sec.security_id, v_src_id, v_date_from, v_date_to);
                v_loaded := TRUE;
            EXCEPTION
                WHEN OTHERS THEN
                    PERFORM logic_trade_log(
                        p_logic_id, 'lightning.prices_http_error', SQLERRM,
                        jsonb_build_object('security_id', v_sec.security_id),
                        v_sec.security_id, v_tf_id
                    );
            END;
        END IF;

        IF v_tf_sec > v_src_sec
           AND (v_loaded OR NOT EXISTS (
                SELECT 1 FROM prices p
                WHERE p.security_id = v_sec.security_id
                  AND p.timeframe_id = v_tf_id
                  AND p.dt = v_bar_dt
           )) THEN
            BEGIN
                CALL resample_prices_to_timeframe(
                    v_sec.security_id, v_src_id, v_tf_id, v_date_from, v_date_to
                );
            EXCEPTION
                WHEN OTHERS THEN
                    PERFORM logic_trade_log(
                        p_logic_id, 'lightning.resample_error', SQLERRM,
                        jsonb_build_object('security_id', v_sec.security_id, 'tf_id', v_tf_id),
                        v_sec.security_id, v_tf_id
                    );
            END;
        END IF;

        FOR v_xtf IN
            SELECT x.tf_id AS tf_id,
                   (SELECT t.sec FROM timeframes t WHERE t.id = x.tf_id) AS sec
            FROM logic_signal_extra_tf_ids(p_logic_id, v_tf_id) x
        LOOP
            IF v_xtf.tf_id IS NULL OR v_xtf.tf_id = v_tf_id OR v_xtf.tf_id <= 0 THEN
                CONTINUE;
            END IF;
            -- #993: резэмплим доп. ТФ только если обновили минутки или на его
            -- закрытом баре ещё нет свечи (иначе — повторная сборка зря).
            IF v_loaded OR NOT EXISTS (
                SELECT 1 FROM prices p
                WHERE p.security_id = v_sec.security_id
                  AND p.timeframe_id = v_xtf.tf_id
                  AND p.dt = logic_last_closed_bar_dt(v_xtf.sec, v_moment)
            ) THEN
                BEGIN
                    CALL resample_prices_to_timeframe(
                        v_sec.security_id, v_src_id, v_xtf.tf_id, v_date_from, v_date_to
                    );
                EXCEPTION
                    WHEN OTHERS THEN
                        NULL;
                END;
            END IF;
        END LOOP;
    END LOOP;

    -- Исполнение по настройкам: боевые процессы (через session-переменную
    -- app.lightning_bar_dt) работают на виртуальном баре. Дедуп «не дублировать»
    -- обеспечивают сами процессы (сравнение v_bar_dt <= last_* и ON CONFLICT).
    IF NOT p_log_only AND v_logic.is_enabled THEN
        BEGIN
            PERFORM set_config('app.lightning_bar_dt', to_char(v_bar_dt, 'YYYY-MM-DD"T"HH24:MI:SS'), TRUE);
            v_trade := process_logic_trades(p_logic_id);
        EXCEPTION
            WHEN OTHERS THEN
                v_err := SQLERRM;
                PERFORM logic_trade_log(
                    p_logic_id, 'lightning.trade_error', v_err, NULL, NULL, v_tf_id
                );
        END;
    END IF;

    IF NOT p_log_only AND v_logic.use_sig THEN
        BEGIN
            -- #1022: сигналы считаются на «сдвинутом» ТФ — ряд из минуток, у
            -- которого правый край совпадает с последней закрытой минутой
            -- (а не с сеткой :00/:15/:30/:45). Ряд временный: живёт внутри
            -- вызова (temp prices), в БД не сохраняется.
            v_shift := logic_lightning_shifted_signals(
                p_logic_id, v_tf_id, v_tf_sec, date_trunc('minute', v_moment)
            );
            IF COALESCE((v_shift->>'ok')::boolean, FALSE) THEN
                v_term := COALESCE((v_shift->>'created')::INT, 0);
                v_shift_dt := (v_shift->>'bar_dt')::TIMESTAMP;
            ELSE
                v_err := COALESCE(v_shift->>'error', v_shift->>'reason');
                PERFORM logic_trade_log(
                    p_logic_id, 'lightning.shifted_error', v_err,
                    v_shift, NULL, v_tf_id
                );
            END IF;
        EXCEPTION
            WHEN OTHERS THEN
                v_err := SQLERRM;
                PERFORM logic_trade_log(
                    p_logic_id, 'lightning.signal_error', v_err, NULL, NULL, v_tf_id
                );
        END;
    END IF;

    -- #990/#1022: сколько сигналов на сдвинутом баре всего (в т.ч. уже
    -- созданных циклом) — кнопка показывает это число, даже если новых нет.
    IF v_logic.use_sig AND v_shift_dt IS NOT NULL THEN
        SELECT count(*) INTO v_term_on_bar
        FROM logic_terminal_signals
        WHERE logic_id = p_logic_id AND bar_dt = v_shift_dt;
    END IF;

    -- #990: сколько сигналов ушло в отложенное подтверждение за этот прогон, и окно
    -- ожидания (макс. confirm_sec группы) — чтобы кнопка показала статус и дождалась.
    SELECT count(*) INTO v_pend_after
    FROM logic_signal_confirm_pending WHERE logic_id = p_logic_id;
    v_pend_created := GREATEST(0, v_pend_after - v_pend_before);
    v_max_confirm := COALESCE((
        SELECT max(lis.signal_confirm_sec)
        FROM logic_indicator_signals lis
        WHERE lis.logic_id = p_logic_id
          AND lis.is_active = TRUE
          AND lis.signal_confirm_sec > 0
    ), 0);

    RETURN jsonb_build_object(
        'ok', TRUE,
        'reason', 'ok',
        'bar_dt', to_char(v_bar_dt, 'YYYY-MM-DD"T"HH24:MI:SS'),
        'at', to_char(v_moment, 'YYYY-MM-DD"T"HH24:MI:SS'),
        'timeframe_id', v_tf_id,
        'is_enabled', v_logic.is_enabled,
        'use_sig', v_logic.use_sig,
        'trade_created', v_trade,
        'terminal_signals_created', v_term,
        'terminal_signals_on_bar', v_term_on_bar,
        'shifted_bar_dt', CASE
            WHEN v_shift_dt IS NULL THEN NULL
            ELSE to_char(v_shift_dt, 'YYYY-MM-DD"T"HH24:MI:SS')
        END,
        'shifted_ok', COALESCE((v_shift->>'ok')::boolean, FALSE),
        'shifted_bars', COALESCE((v_shift->>'bars')::int, 0),
        'shifted_depth', COALESCE((v_shift->>'depth')::int, 0),
        'shifted_error', v_shift->>'error',
        'pending_created', v_pend_created,
        'max_confirm_sec', v_max_confirm,
        'diagnostics', logic_lightning_diagnostics(p_logic_id, v_tf_id, v_bar_dt)
    );
END;
$$;

COMMENT ON FUNCTION logic_lightning_run(INTEGER, TIMESTAMP, BOOLEAN) IS
'Молния (#960): ручная проверка сигналов логики на последнем ЗАКРЫТОМ баре ТФ (как боевой '
'цикл; #990 — раньше брался текущий частичный бар и расходился с циклом). Догружает минутные '
'свечи до p_at, резэмплит их в ТФ логики и доп. ТФ, затем боевые процессы (через '
'session-переменную app.lightning_bar_dt) применяют дедуп и исполняют: '
'включённая логика — сделка, use_as_terminal_signal — сигнал в терминал. '
'#1022: сигналы считаются на «сдвинутом» ТФ (бары из минуток, правый край — последняя '
'закрытая минута), ряд временный и в БД не сохраняется; сделки — по обычному закрытому бару. '
'p_log_only=TRUE — только подготовка данных без действий. '
'#987: берёт общий advisory-lock боевого цикла (multilogictrade_run_trade_cycle); при занятости '
'возвращает {ok:false,reason:''busy''} — иначе молния и цикл конфликтуют на свечах `prices`.';

-- ============================================================
-- Снимок (#990): сигналы логики на последнем ЗАКРЫТОМ баре её ТФ БЕЗ захвата
-- advisory-lock боевого цикла. Нужен кнопке «Запросить сигналы»: когда цикл занят
-- (лок удерживается долгим прогревом цен по бумагам — на M1 это минуты), вместо
-- ошибки 409 кнопка получает актуальные цифры с того бара, который уже посчитал цикл.
-- Ничего не пишет: только читает logic_terminal_signals / pending.
-- ============================================================
CREATE OR REPLACE FUNCTION logic_lightning_snapshot(
    p_logic_id INTEGER,
    p_at TIMESTAMP
)
RETURNS JSONB
LANGUAGE plpgsql AS $$
DECLARE
    v_logic RECORD;
    v_tf_id INTEGER;
    v_tf_sec INTEGER;
    v_bar_dt TIMESTAMP;
    v_moment TIMESTAMP;
    v_on_bar INTEGER := 0;
    v_pending INTEGER := 0;
    v_max_confirm INTEGER := 0;
BEGIN
    SELECT l.id, COALESCE(l.is_enabled, FALSE) AS is_enabled,
           COALESCE(l.use_as_terminal_signal, FALSE) AS use_sig
    INTO v_logic
    FROM logics l
    JOIN accounts a ON a.id = l.account_id
    WHERE l.id = p_logic_id AND a.is_active = TRUE;

    IF NOT FOUND THEN
        RETURN jsonb_build_object('ok', FALSE, 'reason', 'logic_not_found');
    END IF;

    v_tf_id := logic_resolve_timeframe_id(p_logic_id);
    IF v_tf_id IS NULL THEN
        RETURN jsonb_build_object('ok', FALSE, 'reason', 'no_timeframe');
    END IF;

    SELECT sec INTO v_tf_sec FROM timeframes t WHERE t.id = v_tf_id;
    IF v_tf_sec IS NULL OR v_tf_sec <= 0 THEN
        RETURN jsonb_build_object('ok', FALSE, 'reason', 'invalid_timeframe');
    END IF;

    v_moment := LEAST(COALESCE(p_at, CURRENT_TIMESTAMP), CURRENT_TIMESTAMP);
    v_bar_dt := logic_last_closed_bar_dt(v_tf_sec, v_moment);

    IF v_bar_dt IS NOT NULL AND v_logic.use_sig THEN
        SELECT count(*) INTO v_on_bar
        FROM logic_terminal_signals
        WHERE logic_id = p_logic_id AND bar_dt = v_bar_dt;

        SELECT count(*) INTO v_pending
        FROM logic_signal_confirm_pending WHERE logic_id = p_logic_id;

        SELECT max(lis.signal_confirm_sec) INTO v_max_confirm
        FROM logic_indicator_signals lis
        WHERE lis.logic_id = p_logic_id
          AND lis.is_active = TRUE
          AND lis.signal_confirm_sec > 0;
    END IF;

    RETURN jsonb_build_object(
        'ok', TRUE,
        'busy', TRUE,
        'bar_dt', CASE WHEN v_bar_dt IS NULL THEN NULL
                       ELSE to_char(v_bar_dt, 'YYYY-MM-DD"T"HH24:MI:SS') END,
        'at', to_char(v_moment, 'YYYY-MM-DD"T"HH24:MI:SS'),
        'timeframe_id', v_tf_id,
        'is_enabled', v_logic.is_enabled,
        'use_sig', v_logic.use_sig,
        'trade_created', 0,
        'terminal_signals_created', 0,
        'terminal_signals_on_bar', COALESCE(v_on_bar, 0),
        'pending_created', 0,
        'pending_total', COALESCE(v_pending, 0),
        'max_confirm_sec', COALESCE(v_max_confirm, 0),
        'diagnostics', logic_lightning_diagnostics(p_logic_id, v_tf_id, v_bar_dt)
    );
END;
$$;

COMMENT ON FUNCTION logic_lightning_snapshot(INTEGER, TIMESTAMP) IS
'Снимок (#990): сигналы логики на последнем ЗАКРЫТОМ баре её ТФ без захвата advisory-lock '
'боевого цикла — читает только logic_terminal_signals (terminal_signals_on_bar) и pending. '
'Используется кнопкой «Запросить сигналы», когда logic_lightning_run вернул busy: вместо '
'ошибки 409 отдаём актуальные цифры с бара, который уже посчитал боевой цикл.';
