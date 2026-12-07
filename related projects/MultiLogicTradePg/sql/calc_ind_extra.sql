-- Доп. индикаторы для логик L1–L4 (из MultiLogicTradeA / FINRESP):
-- ADX, CCI, LINREG (+ ATR series GROWTH5).
-- Подключается в 02 через маркеры begin/end calc_ind_extra (см. sync-sql-modules-to-02.mjs)

-- ========== SOLDIERS: паттерн «N солдат» (обобщение «3 солдат» OsEngine) ==========
-- На каждом баре возвращает +1 — бычьи N солдат, −1 — медвежьи N солдат, 0 — паттерна нет.
-- Бычьи: у всех N последних свечей Open < Close; у каждой следующей свечи Open лежит
-- строго между Open и Close предыдущей, а Close строго больше Close предыдущей.
-- Медвежьи — зеркально: Open > Close, Open следующей между Open/Close предыдущей,
-- Close следующей строго меньше Close предыдущей.
CREATE OR REPLACE FUNCTION calc_ind_soldiers_array(
    p_period INTEGER,
    p_series VARCHAR,
    p_security_id INTEGER,
    p_timeframe_id INTEGER,
    p_point_count INTEGER DEFAULT 100,
    p_end_dt TIMESTAMP DEFAULT NULL
)
RETURNS TABLE (dt TIMESTAMP, value NUMERIC)
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_end TIMESTAMP;
    v_bars INTEGER;
    v_dts TIMESTAMP[];
    v_opens NUMERIC[];
    v_closes NUMERIC[];
    v_n INTEGER;
    v_soldiers INTEGER;
    v_start INTEGER;
    i INTEGER;
    j INTEGER;
    v_bull BOOLEAN;
    v_bear BOOLEAN;
BEGIN
    IF upper(btrim(COALESCE(p_series, 'VALUE'))) NOT IN ('VALUE', 'SOLDIERS') THEN
        RETURN;
    END IF;

    v_soldiers := GREATEST(COALESCE(p_period, 3), 1);
    v_end := ind_resolve_end_dt(p_security_id, p_timeframe_id, p_end_dt);
    IF v_end IS NULL THEN RETURN; END IF;
    v_bars := ind_warmup_bars(v_soldiers, p_point_count);

    SELECT array_agg(x.dt ORDER BY x.dt),
           array_agg(x.open_price ORDER BY x.dt),
           array_agg(x.close_price ORDER BY x.dt),
           COUNT(*)::INTEGER
    INTO v_dts, v_opens, v_closes, v_n
    FROM (
        SELECT p.dt, p.open_price, p.close_price FROM prices p
        WHERE p.security_id = p_security_id AND p.timeframe_id = p_timeframe_id AND p.dt <= v_end
        ORDER BY p.dt DESC LIMIT v_bars
    ) x;

    IF v_n IS NULL OR v_n < v_soldiers THEN RETURN; END IF;

    v_start := GREATEST(v_soldiers, v_n - COALESCE(p_point_count, 100) + 1);
    FOR i IN v_start .. v_n LOOP
        v_bull := TRUE;
        v_bear := TRUE;
        FOR j IN (i - v_soldiers + 1) .. i LOOP
            -- Тело свечи: бычья Open < Close, медвежья Open > Close (доджи не подходит).
            IF v_opens[j] >= v_closes[j] THEN v_bull := FALSE; END IF;
            IF v_opens[j] <= v_closes[j] THEN v_bear := FALSE; END IF;

            -- Для 2-й и последующих свечей: Open внутри тела предыдущей и Close дальше.
            IF j > i - v_soldiers + 1 THEN
                IF NOT (v_opens[j] > LEAST(v_opens[j - 1], v_closes[j - 1])
                    AND v_opens[j] < GREATEST(v_opens[j - 1], v_closes[j - 1])) THEN
                    v_bull := FALSE;
                    v_bear := FALSE;
                END IF;
                IF v_closes[j] <= v_closes[j - 1] THEN v_bull := FALSE; END IF;
                IF v_closes[j] >= v_closes[j - 1] THEN v_bear := FALSE; END IF;
            END IF;

            IF NOT v_bull AND NOT v_bear THEN EXIT; END IF;
        END LOOP;

        dt := v_dts[i];
        value := CASE WHEN v_bull THEN 1 WHEN v_bear THEN -1 ELSE 0 END;
        RETURN NEXT;
    END LOOP;
END;
$$;

COMMENT ON FUNCTION calc_ind_soldiers_array(INTEGER, VARCHAR, INTEGER, INTEGER, INTEGER, TIMESTAMP) IS
'Паттерн «N солдат»: +1 бычьи N свечей (Open<Close, Open следующей внутри тела предыдущей, Close выше), −1 медвежьи (зеркально), 0 — нет паттерна; p_period = число солдат.';

CREATE OR REPLACE FUNCTION calc_ind_soldiers(
    p_period INTEGER,
    p_series VARCHAR,
    p_security_id INTEGER,
    p_timeframe_id INTEGER,
    p_dt TIMESTAMP,
    p_indicator_id INTEGER DEFAULT NULL
)
RETURNS NUMERIC
LANGUAGE plpgsql STABLE AS $$
BEGIN
    RETURN (
        SELECT a.value
        FROM calc_ind_soldiers_array(
            COALESCE(p_period, 3), p_series, p_security_id, p_timeframe_id, 1, p_dt
        ) a
        ORDER BY a.dt DESC
        LIMIT 1
    );
END;
$$;

COMMENT ON FUNCTION calc_ind_soldiers(INTEGER, VARCHAR, INTEGER, INTEGER, TIMESTAMP, INTEGER) IS
'Значение паттерна «N солдат» на одном баре (+1/−1/0) для оценок сигналов логик и бэктеста.';

-- ========== ATR: GROWTH5 = % роста ATR за 5 баров (бывший GrOk: Gr=3%, Lb=5) ==========
CREATE OR REPLACE FUNCTION calc_ind_atr_array(
    p_period INTEGER,
    p_series VARCHAR,
    p_security_id INTEGER,
    p_timeframe_id INTEGER,
    p_point_count INTEGER DEFAULT 100,
    p_end_dt TIMESTAMP DEFAULT NULL
)
RETURNS TABLE (dt TIMESTAMP, value NUMERIC)
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_end TIMESTAMP;
    v_bars INTEGER;
    v_dts TIMESTAMP[];
    v_highs NUMERIC[];
    v_lows NUMERIC[];
    v_closes NUMERIC[];
    v_n INTEGER;
    v_atr NUMERIC;
    v_tr NUMERIC;
    v_tr_high NUMERIC;
    v_tr_low NUMERIC;
    v_tr_close NUMERIC;
    v_atr_hist NUMERIC[] := ARRAY[]::NUMERIC[];
    i INTEGER;
    v_start INTEGER;
    v_lb INTEGER := 5;
    v_prev NUMERIC;
BEGIN
    IF upper(btrim(p_series)) NOT IN ('ATR', 'ATR_PCT', 'GROWTH5') THEN
        RETURN;
    END IF;

    v_end := ind_resolve_end_dt(p_security_id, p_timeframe_id, p_end_dt);
    IF v_end IS NULL THEN RETURN; END IF;
    v_bars := ind_warmup_bars(p_period + v_lb + 5, p_point_count);

    SELECT array_agg(x.dt ORDER BY x.dt),
           array_agg(x.high_price ORDER BY x.dt),
           array_agg(x.low_price ORDER BY x.dt),
           array_agg(x.close_price ORDER BY x.dt),
           COUNT(*)::INTEGER
    INTO v_dts, v_highs, v_lows, v_closes, v_n
    FROM (
        SELECT p.dt, p.high_price, p.low_price, p.close_price FROM prices p
        WHERE p.security_id = p_security_id AND p.timeframe_id = p_timeframe_id AND p.dt <= v_end
        ORDER BY p.dt DESC LIMIT v_bars
    ) x;

    IF v_n IS NULL OR v_n < p_period + 1 THEN RETURN; END IF;

    v_atr := 0;
    v_start := GREATEST(p_period, v_n - p_point_count + 1);
    FOR i IN 2 .. v_n LOOP
        v_tr_high := v_highs[i] - v_lows[i];
        v_tr_low := ABS(v_highs[i] - v_closes[i - 1]);
        v_tr_close := ABS(v_lows[i] - v_closes[i - 1]);
        v_tr := GREATEST(v_tr_high, v_tr_low, v_tr_close);
        IF i <= p_period THEN
            v_atr := v_atr + v_tr;
            IF i = p_period THEN v_atr := v_atr / p_period; END IF;
        ELSE
            v_atr := (v_atr * (p_period - 1) + v_tr) / p_period;
        END IF;
        IF i >= p_period THEN
            v_atr_hist := array_append(v_atr_hist, v_atr);
        END IF;
        IF i >= v_start AND i >= p_period THEN
            dt := v_dts[i];
            IF upper(btrim(p_series)) = 'ATR' THEN
                value := v_atr;
            ELSIF upper(btrim(p_series)) = 'ATR_PCT' THEN
                value := CASE WHEN v_closes[i] = 0 THEN NULL ELSE v_atr / v_closes[i] * 100 END;
            ELSE
                -- GROWTH5
                IF array_length(v_atr_hist, 1) > v_lb THEN
                    v_prev := v_atr_hist[array_length(v_atr_hist, 1) - v_lb];
                    value := CASE
                        WHEN v_prev IS NULL OR v_prev = 0 THEN NULL
                        ELSE (v_atr / v_prev - 1.0) * 100.0
                    END;
                ELSE
                    value := NULL;
                END IF;
            END IF;
            IF value IS NOT NULL THEN
                RETURN NEXT;
            END IF;
        END IF;
    END LOOP;
END;
$$;

-- ========== CCI ==========
CREATE OR REPLACE FUNCTION calc_ind_cci_array(
    p_period INTEGER,
    p_series VARCHAR,
    p_security_id INTEGER,
    p_timeframe_id INTEGER,
    p_point_count INTEGER DEFAULT 100,
    p_end_dt TIMESTAMP DEFAULT NULL
)
RETURNS TABLE (dt TIMESTAMP, value NUMERIC)
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_end TIMESTAMP;
    v_bars INTEGER;
    v_dts TIMESTAMP[];
    v_highs NUMERIC[];
    v_lows NUMERIC[];
    v_closes NUMERIC[];
    v_tp NUMERIC[];
    v_n INTEGER;
    i INTEGER;
    j INTEGER;
    v_start INTEGER;
    v_sma NUMERIC;
    v_md NUMERIC;
    v_period INTEGER;
BEGIN
    IF upper(btrim(COALESCE(p_series, 'VALUE'))) NOT IN ('VALUE', 'CCI') THEN
        RETURN;
    END IF;
    v_period := GREATEST(COALESCE(p_period, 20), 2);
    v_end := ind_resolve_end_dt(p_security_id, p_timeframe_id, p_end_dt);
    IF v_end IS NULL THEN RETURN; END IF;
    v_bars := ind_warmup_bars(v_period, p_point_count);

    SELECT array_agg(x.dt ORDER BY x.dt),
           array_agg(x.high_price ORDER BY x.dt),
           array_agg(x.low_price ORDER BY x.dt),
           array_agg(x.close_price ORDER BY x.dt),
           COUNT(*)::INTEGER
    INTO v_dts, v_highs, v_lows, v_closes, v_n
    FROM (
        SELECT p.dt, p.high_price, p.low_price, p.close_price FROM prices p
        WHERE p.security_id = p_security_id AND p.timeframe_id = p_timeframe_id AND p.dt <= v_end
        ORDER BY p.dt DESC LIMIT v_bars
    ) x;

    IF v_n IS NULL OR v_n < v_period THEN RETURN; END IF;

    v_tp := ARRAY[]::NUMERIC[];
    FOR i IN 1 .. v_n LOOP
        v_tp := array_append(v_tp, (v_highs[i] + v_lows[i] + v_closes[i]) / 3.0);
    END LOOP;

    v_start := GREATEST(v_period, v_n - p_point_count + 1);
    FOR i IN v_period .. v_n LOOP
        IF i < v_start THEN CONTINUE; END IF;
        v_sma := 0;
        FOR j IN (i - v_period + 1) .. i LOOP
            v_sma := v_sma + v_tp[j];
        END LOOP;
        v_sma := v_sma / v_period;
        v_md := 0;
        FOR j IN (i - v_period + 1) .. i LOOP
            v_md := v_md + ABS(v_tp[j] - v_sma);
        END LOOP;
        v_md := v_md / v_period;
        dt := v_dts[i];
        value := CASE
            WHEN v_md = 0 THEN 0
            ELSE (v_tp[i] - v_sma) / (0.015 * v_md)
        END;
        RETURN NEXT;
    END LOOP;
END;
$$;

-- ========== ADX (Wilder) ==========
CREATE OR REPLACE FUNCTION calc_ind_adx_array(
    p_period INTEGER,
    p_series VARCHAR,
    p_security_id INTEGER,
    p_timeframe_id INTEGER,
    p_point_count INTEGER DEFAULT 100,
    p_end_dt TIMESTAMP DEFAULT NULL
)
RETURNS TABLE (dt TIMESTAMP, value NUMERIC)
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_end TIMESTAMP;
    v_bars INTEGER;
    v_dts TIMESTAMP[];
    v_highs NUMERIC[];
    v_lows NUMERIC[];
    v_closes NUMERIC[];
    v_n INTEGER;
    v_period INTEGER;
    v_ser TEXT;
    i INTEGER;
    v_start INTEGER;
    v_tr NUMERIC;
    v_plus_dm NUMERIC;
    v_minus_dm NUMERIC;
    v_atr NUMERIC := 0;
    v_plus_dm_s NUMERIC := 0;
    v_minus_dm_s NUMERIC := 0;
    v_plus_di NUMERIC;
    v_minus_di NUMERIC;
    v_dx NUMERIC;
    v_adx NUMERIC := NULL;
    v_dx_sum NUMERIC := 0;
    v_dx_n INTEGER := 0;
BEGIN
    v_ser := upper(btrim(COALESCE(p_series, 'ADX')));
    IF v_ser NOT IN ('ADX', 'PDI', 'MDI', 'VALUE') THEN
        RETURN;
    END IF;
    IF v_ser = 'VALUE' THEN v_ser := 'ADX'; END IF;
    v_period := GREATEST(COALESCE(p_period, 14), 2);

    v_end := ind_resolve_end_dt(p_security_id, p_timeframe_id, p_end_dt);
    IF v_end IS NULL THEN RETURN; END IF;
    v_bars := ind_warmup_bars(v_period * 3, p_point_count);

    SELECT array_agg(x.dt ORDER BY x.dt),
           array_agg(x.high_price ORDER BY x.dt),
           array_agg(x.low_price ORDER BY x.dt),
           array_agg(x.close_price ORDER BY x.dt),
           COUNT(*)::INTEGER
    INTO v_dts, v_highs, v_lows, v_closes, v_n
    FROM (
        SELECT p.dt, p.high_price, p.low_price, p.close_price FROM prices p
        WHERE p.security_id = p_security_id AND p.timeframe_id = p_timeframe_id AND p.dt <= v_end
        ORDER BY p.dt DESC LIMIT v_bars
    ) x;

    IF v_n IS NULL OR v_n < v_period + 2 THEN RETURN; END IF;

    v_start := GREATEST(v_period * 2, v_n - p_point_count + 1);

    FOR i IN 2 .. v_n LOOP
        v_tr := GREATEST(
            v_highs[i] - v_lows[i],
            ABS(v_highs[i] - v_closes[i - 1]),
            ABS(v_lows[i] - v_closes[i - 1])
        );
        v_plus_dm := CASE
            WHEN (v_highs[i] - v_highs[i - 1]) > (v_lows[i - 1] - v_lows[i])
                 AND (v_highs[i] - v_highs[i - 1]) > 0
            THEN v_highs[i] - v_highs[i - 1]
            ELSE 0
        END;
        v_minus_dm := CASE
            WHEN (v_lows[i - 1] - v_lows[i]) > (v_highs[i] - v_highs[i - 1])
                 AND (v_lows[i - 1] - v_lows[i]) > 0
            THEN v_lows[i - 1] - v_lows[i]
            ELSE 0
        END;

        IF i <= v_period THEN
            v_atr := v_atr + v_tr;
            v_plus_dm_s := v_plus_dm_s + v_plus_dm;
            v_minus_dm_s := v_minus_dm_s + v_minus_dm;
            IF i = v_period THEN
                v_atr := v_atr / v_period;
                v_plus_dm_s := v_plus_dm_s / v_period;
                v_minus_dm_s := v_minus_dm_s / v_period;
            END IF;
        ELSE
            v_atr := (v_atr * (v_period - 1) + v_tr) / v_period;
            v_plus_dm_s := (v_plus_dm_s * (v_period - 1) + v_plus_dm) / v_period;
            v_minus_dm_s := (v_minus_dm_s * (v_period - 1) + v_minus_dm) / v_period;
        END IF;

        IF i < v_period THEN
            CONTINUE;
        END IF;

        IF v_atr = 0 THEN
            v_plus_di := 0;
            v_minus_di := 0;
        ELSE
            v_plus_di := 100.0 * v_plus_dm_s / v_atr;
            v_minus_di := 100.0 * v_minus_dm_s / v_atr;
        END IF;

        IF (v_plus_di + v_minus_di) = 0 THEN
            v_dx := 0;
        ELSE
            v_dx := 100.0 * ABS(v_plus_di - v_minus_di) / (v_plus_di + v_minus_di);
        END IF;

        IF i < v_period * 2 THEN
            v_dx_sum := v_dx_sum + v_dx;
            v_dx_n := v_dx_n + 1;
            IF i = v_period * 2 - 1 THEN
                v_adx := v_dx_sum / GREATEST(v_dx_n, 1);
            END IF;
        ELSIF v_adx IS NOT NULL THEN
            v_adx := (v_adx * (v_period - 1) + v_dx) / v_period;
        END IF;

        IF i >= v_start AND v_adx IS NOT NULL THEN
            dt := v_dts[i];
            value := CASE v_ser
                WHEN 'ADX' THEN v_adx
                WHEN 'PDI' THEN v_plus_di
                WHEN 'MDI' THEN v_minus_di
            END;
            RETURN NEXT;
        END IF;
    END LOOP;
END;
$$;

-- ========== LINREG канал (mid ± Dev·σ остатков) ==========
CREATE OR REPLACE FUNCTION calc_ind_linreg_array(
    p_period INTEGER,
    p_std_dev NUMERIC,
    p_series VARCHAR,
    p_security_id INTEGER,
    p_timeframe_id INTEGER,
    p_point_count INTEGER DEFAULT 100,
    p_end_dt TIMESTAMP DEFAULT NULL
)
RETURNS TABLE (dt TIMESTAMP, value NUMERIC)
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_end TIMESTAMP;
    v_bars INTEGER;
    v_dts TIMESTAMP[];
    v_closes NUMERIC[];
    v_n INTEGER;
    v_period INTEGER;
    v_dev NUMERIC;
    v_ser TEXT;
    i INTEGER;
    j INTEGER;
    v_start INTEGER;
    v_sum_x NUMERIC;
    v_sum_y NUMERIC;
    v_sum_xy NUMERIC;
    v_sum_xx NUMERIC;
    v_slope NUMERIC;
    v_intercept NUMERIC;
    v_mid NUMERIC;
    v_var NUMERIC;
    v_std NUMERIC;
    v_pred NUMERIC;
    n NUMERIC;
BEGIN
    v_ser := upper(btrim(COALESCE(p_series, 'VALUE')));
    IF v_ser NOT IN ('VALUE', 'MIDDLE', 'UPPER', 'LOWER', 'SLOPE') THEN
        RETURN;
    END IF;
    IF v_ser = 'VALUE' THEN v_ser := 'MIDDLE'; END IF;
    v_period := GREATEST(COALESCE(p_period, 20), 3);
    v_dev := GREATEST(COALESCE(p_std_dev, 2.0), 0.1);

    v_end := ind_resolve_end_dt(p_security_id, p_timeframe_id, p_end_dt);
    IF v_end IS NULL THEN RETURN; END IF;
    v_bars := ind_warmup_bars(v_period, p_point_count);

    SELECT array_agg(x.dt ORDER BY x.dt),
           array_agg(x.close_price ORDER BY x.dt),
           COUNT(*)::INTEGER
    INTO v_dts, v_closes, v_n
    FROM (
        SELECT p.dt, p.close_price FROM prices p
        WHERE p.security_id = p_security_id AND p.timeframe_id = p_timeframe_id AND p.dt <= v_end
        ORDER BY p.dt DESC LIMIT v_bars
    ) x;

    IF v_n IS NULL OR v_n < v_period THEN RETURN; END IF;

    v_start := GREATEST(v_period, v_n - p_point_count + 1);
    n := v_period;

    FOR i IN v_period .. v_n LOOP
        IF i < v_start THEN CONTINUE; END IF;
        v_sum_x := 0;
        v_sum_y := 0;
        v_sum_xy := 0;
        v_sum_xx := 0;
        FOR j IN 0 .. (v_period - 1) LOOP
            -- x = 0..period-1 на окне, y = close
            v_sum_x := v_sum_x + j;
            v_sum_y := v_sum_y + v_closes[i - v_period + 1 + j];
            v_sum_xy := v_sum_xy + j * v_closes[i - v_period + 1 + j];
            v_sum_xx := v_sum_xx + j * j;
        END LOOP;
        v_slope := (n * v_sum_xy - v_sum_x * v_sum_y) / NULLIF(n * v_sum_xx - v_sum_x * v_sum_x, 0);
        v_intercept := (v_sum_y - v_slope * v_sum_x) / n;
        v_mid := v_intercept + v_slope * (v_period - 1);

        v_var := 0;
        FOR j IN 0 .. (v_period - 1) LOOP
            v_pred := v_intercept + v_slope * j;
            v_var := v_var + power(v_closes[i - v_period + 1 + j] - v_pred, 2);
        END LOOP;
        v_std := sqrt(v_var / n);

        dt := v_dts[i];
        value := CASE v_ser
            WHEN 'MIDDLE' THEN v_mid
            WHEN 'UPPER' THEN v_mid + v_dev * v_std
            WHEN 'LOWER' THEN v_mid - v_dev * v_std
            WHEN 'SLOPE' THEN v_slope
        END;
        RETURN NEXT;
    END LOOP;
END;
$$;

COMMENT ON FUNCTION calc_ind_cci_array(INTEGER, VARCHAR, INTEGER, INTEGER, INTEGER, TIMESTAMP) IS
'CCI (Commodity Channel Index), серия VALUE';
COMMENT ON FUNCTION calc_ind_adx_array(INTEGER, VARCHAR, INTEGER, INTEGER, INTEGER, TIMESTAMP) IS
'ADX / +DI / −DI (Wilder), серии ADX|PDI|MDI';
COMMENT ON FUNCTION calc_ind_linreg_array(INTEGER, NUMERIC, VARCHAR, INTEGER, INTEGER, INTEGER, TIMESTAMP) IS
'Линейная регрессия по close: MIDDLE/UPPER/LOWER/SLOPE (канал Dev·σ остатков)';

-- Upgrade: drop removed LINREGV functions if present
DROP FUNCTION IF EXISTS calc_ind_linregv(INTEGER, NUMERIC, VARCHAR, INTEGER, INTEGER, TIMESTAMP, INTEGER);
DROP FUNCTION IF EXISTS calc_ind_linregv_array(INTEGER, NUMERIC, VARCHAR, INTEGER, INTEGER, INTEGER, TIMESTAMP);

-- ========== CMO (Chande Momentum Oscillator) ==========
-- Моментум Чанде: CMO = 100 * (Σ+ − Σ−) / (Σ+ + Σ−) по приростам close за период,
-- где Σ+ = сумма положительных приростов, Σ− = сумма абсолютных отрицательных.
-- Диапазон −100..100: >0 — бычий моментум, <0 — медвежий.
CREATE OR REPLACE FUNCTION calc_ind_cmo_array(
    p_period INTEGER,
    p_series VARCHAR,
    p_security_id INTEGER,
    p_timeframe_id INTEGER,
    p_point_count INTEGER DEFAULT 100,
    p_end_dt TIMESTAMP DEFAULT NULL
)
RETURNS TABLE (dt TIMESTAMP, value NUMERIC)
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_end TIMESTAMP;
    v_bars INTEGER;
    v_dts TIMESTAMP[];
    v_closes NUMERIC[];
    v_n INTEGER;
    i INTEGER;
    v_start INTEGER;
    v_period INTEGER;
    v_delta NUMERIC;
    v_sum_up NUMERIC;
    v_sum_down NUMERIC;
BEGIN
    IF upper(btrim(COALESCE(p_series, 'VALUE'))) NOT IN ('VALUE', 'CMO') THEN
        RETURN;
    END IF;
    v_period := GREATEST(COALESCE(p_period, 14), 1);
    v_end := ind_resolve_end_dt(p_security_id, p_timeframe_id, p_end_dt);
    IF v_end IS NULL THEN RETURN; END IF;
    v_bars := ind_warmup_bars(v_period, p_point_count);

    SELECT array_agg(x.dt ORDER BY x.dt),
           array_agg(x.close_price ORDER BY x.dt),
           COUNT(*)::INTEGER
    INTO v_dts, v_closes, v_n
    FROM (
        SELECT p.dt, p.close_price FROM prices p
        WHERE p.security_id = p_security_id AND p.timeframe_id = p_timeframe_id AND p.dt <= v_end
        ORDER BY p.dt DESC LIMIT v_bars
    ) x;

    -- Для CMO нужно period приростов + начальная цена → period + 1 баров минимум.
    IF v_n IS NULL OR v_n < (v_period + 1) THEN RETURN; END IF;

    v_start := GREATEST(v_period + 1, v_n - p_point_count + 1);
    FOR i IN (v_period + 1) .. v_n LOOP
        IF i < v_start THEN CONTINUE; END IF;
        v_sum_up := 0;
        v_sum_down := 0;
        FOR j IN (i - v_period) .. i LOOP
            v_delta := v_closes[j] - v_closes[j - 1];
            IF v_delta > 0 THEN
                v_sum_up := v_sum_up + v_delta;
            ELSE
                v_sum_down := v_sum_down + abs(v_delta);
            END IF;
        END LOOP;
        IF v_sum_down = 0 AND v_sum_up = 0 THEN
            value := 0;
        ELSE
            value := (v_sum_up - v_sum_down) / (v_sum_up + v_sum_down) * 100.0;
        END IF;
        dt := v_dts[i];
        RETURN NEXT;
    END LOOP;
END;
$$;

CREATE OR REPLACE FUNCTION calc_ind_cmo(
    p_period INTEGER,
    p_series VARCHAR,
    p_security_id INTEGER,
    p_timeframe_id INTEGER,
    p_dt TIMESTAMP,
    p_indicator_id INTEGER DEFAULT NULL
)
RETURNS NUMERIC
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_thr NUMERIC;
BEGIN
    IF p_indicator_id IS NOT NULL AND p_series IS NOT NULL
       AND upper(btrim(p_series)) IN ('OVERBOUGHT', 'OVERSOLD') THEN
        v_thr := get_ind_series_threshold(p_indicator_id, p_series);
        IF v_thr IS NOT NULL THEN
            RETURN v_thr;
        END IF;
        RETURN NULL;
    END IF;
    IF upper(btrim(COALESCE(p_series, 'VALUE'))) NOT IN ('VALUE', 'CMO') THEN
        RETURN NULL;
    END IF;
    RETURN (
        SELECT a.value
        FROM calc_ind_cmo_array(
            p_period, p_series, p_security_id, p_timeframe_id, 1, p_dt
        ) a
        ORDER BY a.dt DESC
        LIMIT 1
    );
END;
$$;

COMMENT ON FUNCTION calc_ind_cmo_array(INTEGER, VARCHAR, INTEGER, INTEGER, INTEGER, TIMESTAMP) IS
'CMO (Chande Momentum Oscillator), серия VALUE (−100..100), период приростов close';
COMMENT ON FUNCTION calc_ind_cmo(INTEGER, VARCHAR, INTEGER, INTEGER, TIMESTAMP, INTEGER) IS
'CMO (Chande Momentum Oscillator): 100×(Σ+−Σ−)/(Σ++Σ−) — моментум по приростам close';

-- =====================================================================
-- Скалярные calc_ind_* (тот же контракт, что у SMA/STOCH: script → calc_ind_*)
-- =====================================================================
CREATE OR REPLACE FUNCTION calc_ind_cci(
    p_period INTEGER,
    p_series VARCHAR,
    p_security_id INTEGER,
    p_timeframe_id INTEGER,
    p_dt TIMESTAMP,
    p_indicator_id INTEGER DEFAULT NULL
)
RETURNS NUMERIC
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    RETURN (
        SELECT a.value
        FROM calc_ind_cci_array(
            p_period, p_series, p_security_id, p_timeframe_id, 1, p_dt
        ) a
        ORDER BY a.dt DESC
        LIMIT 1
    );
END;
$$;

-- ========== ROC (Rate of Change) ==========
CREATE OR REPLACE FUNCTION calc_ind_roc_array(
    p_period INTEGER,
    p_series VARCHAR,
    p_security_id INTEGER,
    p_timeframe_id INTEGER,
    p_point_count INTEGER DEFAULT 100,
    p_end_dt TIMESTAMP DEFAULT NULL
)
RETURNS TABLE (dt TIMESTAMP, value NUMERIC)
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_end TIMESTAMP;
    v_bars INTEGER;
    v_dts TIMESTAMP[];
    v_closes NUMERIC[];
    v_n INTEGER;
    i INTEGER;
    v_start INTEGER;
    v_period INTEGER;
    v_prev NUMERIC;
BEGIN
    IF upper(btrim(COALESCE(p_series, 'VALUE'))) NOT IN ('VALUE', 'ROC') THEN
        RETURN;
    END IF;
    v_period := GREATEST(COALESCE(p_period, 14), 1);
    v_end := ind_resolve_end_dt(p_security_id, p_timeframe_id, p_end_dt);
    IF v_end IS NULL THEN RETURN; END IF;
    v_bars := ind_warmup_bars(v_period, p_point_count);

    SELECT array_agg(x.dt ORDER BY x.dt),
           array_agg(x.close_price ORDER BY x.dt),
           COUNT(*)::INTEGER
    INTO v_dts, v_closes, v_n
    FROM (
        SELECT p.dt, p.close_price FROM prices p
        WHERE p.security_id = p_security_id AND p.timeframe_id = p_timeframe_id AND p.dt <= v_end
        ORDER BY p.dt DESC LIMIT v_bars
    ) x;

    IF v_n IS NULL OR v_n < (v_period + 1) THEN RETURN; END IF;

    v_start := GREATEST(v_period + 1, v_n - p_point_count + 1);
    FOR i IN (v_period + 1) .. v_n LOOP
        IF i < v_start THEN CONTINUE; END IF;
        v_prev := v_closes[i - v_period];
        IF v_prev = 0 THEN
            value := 0;
        ELSE
            value := (v_closes[i] - v_prev) / v_prev * 100.0;
        END IF;
        dt := v_dts[i];
        RETURN NEXT;
    END LOOP;
END;
$$;

CREATE OR REPLACE FUNCTION calc_ind_roc(
    p_period INTEGER,
    p_series VARCHAR,
    p_security_id INTEGER,
    p_timeframe_id INTEGER,
    p_dt TIMESTAMP,
    p_indicator_id INTEGER DEFAULT NULL
)
RETURNS NUMERIC
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    RETURN (
        SELECT a.value
        FROM calc_ind_roc_array(
            p_period, p_series, p_security_id, p_timeframe_id, 1, p_dt
        ) a
        ORDER BY a.dt DESC
        LIMIT 1
    );
END;
$$;

CREATE OR REPLACE FUNCTION calc_ind_adx(
    p_period INTEGER,
    p_series VARCHAR,
    p_security_id INTEGER,
    p_timeframe_id INTEGER,
    p_dt TIMESTAMP,
    p_indicator_id INTEGER DEFAULT NULL
)
RETURNS NUMERIC
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    RETURN (
        SELECT a.value
        FROM calc_ind_adx_array(
            p_period, p_series, p_security_id, p_timeframe_id, 1, p_dt
        ) a
        ORDER BY a.dt DESC
        LIMIT 1
    );
END;
$$;

-- Один бар: mid/upper/lower/slope за один проход (без array на point_count свечей).
CREATE OR REPLACE FUNCTION calc_ind_linreg_levels_at(
    p_period INTEGER,
    p_std_dev NUMERIC,
    p_security_id INTEGER,
    p_timeframe_id INTEGER,
    p_dt TIMESTAMP
)
RETURNS TABLE (middle NUMERIC, upper NUMERIC, lower NUMERIC, slope NUMERIC)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_period INTEGER;
    v_dev NUMERIC;
    v_end TIMESTAMP;
    v_closes NUMERIC[];
    v_n INTEGER;
    j INTEGER;
    n NUMERIC;
    v_sum_x NUMERIC := 0;
    v_sum_y NUMERIC := 0;
    v_sum_xy NUMERIC := 0;
    v_sum_xx NUMERIC := 0;
    v_slope NUMERIC;
    v_intercept NUMERIC;
    v_mid NUMERIC;
    v_var NUMERIC := 0;
    v_std NUMERIC;
    v_pred NUMERIC;
BEGIN
    v_period := GREATEST(COALESCE(p_period, 20), 3);
    v_dev := GREATEST(COALESCE(p_std_dev, 2.0), 0.1);
    v_end := ind_resolve_end_dt(p_security_id, p_timeframe_id, p_dt);
    IF v_end IS NULL THEN
        RETURN;
    END IF;

    SELECT array_agg(x.close_price ORDER BY x.dt), COUNT(*)::INTEGER
    INTO v_closes, v_n
    FROM (
        SELECT p.dt, p.close_price
        FROM prices p
        WHERE p.security_id = p_security_id
          AND p.timeframe_id = p_timeframe_id
          AND p.dt <= v_end
        ORDER BY p.dt DESC
        LIMIT v_period
    ) x;

    IF v_n IS NULL OR v_n < v_period THEN
        RETURN;
    END IF;

    -- array_agg ORDER BY dt ASC in subquery? We used ORDER BY dt DESC LIMIT then
    -- array_agg ORDER BY x.dt → chronological oldest→newest. Good.
    n := v_period;
    FOR j IN 0 .. (v_period - 1) LOOP
        v_sum_x := v_sum_x + j;
        v_sum_y := v_sum_y + v_closes[j + 1];
        v_sum_xy := v_sum_xy + j * v_closes[j + 1];
        v_sum_xx := v_sum_xx + j * j;
    END LOOP;
    v_slope := (n * v_sum_xy - v_sum_x * v_sum_y) / NULLIF(n * v_sum_xx - v_sum_x * v_sum_x, 0);
    v_intercept := (v_sum_y - v_slope * v_sum_x) / n;
    v_mid := v_intercept + v_slope * (v_period - 1);
    FOR j IN 0 .. (v_period - 1) LOOP
        v_pred := v_intercept + v_slope * j;
        v_var := v_var + power(v_closes[j + 1] - v_pred, 2);
    END LOOP;
    v_std := sqrt(v_var / n);

    middle := v_mid;
    upper := v_mid + v_dev * v_std;
    lower := v_mid - v_dev * v_std;
    slope := v_slope;
    RETURN NEXT;
END;
$$;

COMMENT ON FUNCTION calc_ind_linreg_levels_at(INTEGER, NUMERIC, INTEGER, INTEGER, TIMESTAMP) IS
'LINREG канал на одном баре: middle/upper/lower/slope за один проход (для OPT и скаляра)';

CREATE OR REPLACE FUNCTION calc_ind_linreg(
    p_period INTEGER,
    p_std_dev NUMERIC,
    p_series VARCHAR,
    p_security_id INTEGER,
    p_timeframe_id INTEGER,
    p_dt TIMESTAMP,
    p_indicator_id INTEGER DEFAULT NULL
)
RETURNS NUMERIC
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_ser TEXT := upper(btrim(COALESCE(p_series, 'MIDDLE')));
    v_lv RECORD;
BEGIN
    IF v_ser = 'VALUE' THEN
        v_ser := 'MIDDLE';
    END IF;
    SELECT * INTO v_lv
    FROM calc_ind_linreg_levels_at(
        p_period, COALESCE(p_std_dev, 2.0),
        p_security_id, p_timeframe_id, p_dt
    );
    IF NOT FOUND THEN
        RETURN NULL;
    END IF;
    RETURN CASE v_ser
        WHEN 'MIDDLE' THEN v_lv.middle
        WHEN 'UPPER' THEN v_lv.upper
        WHEN 'LOWER' THEN v_lv.lower
        WHEN 'SLOPE' THEN v_lv.slope
        ELSE v_lv.middle
    END;
END;
$$;

-- ATR: серия GROWTH5 через array (старый scalar умел только ATR / ATR_PCT)
CREATE OR REPLACE FUNCTION calc_ind_atr(
    p_period INTEGER,
    p_series VARCHAR,
    p_security_id INTEGER,
    p_timeframe_id INTEGER,
    p_dt TIMESTAMP,
    p_indicator_id INTEGER DEFAULT NULL
)
RETURNS NUMERIC
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_ser TEXT := upper(btrim(COALESCE(p_series, 'ATR')));
    v_thr NUMERIC;
BEGIN
    IF v_ser = 'GROWTH5' THEN
        RETURN (
            SELECT a.value
            FROM calc_ind_atr_array(
                p_period, 'GROWTH5', p_security_id, p_timeframe_id, 1, p_dt
            ) a
            ORDER BY a.dt DESC
            LIMIT 1
        );
    END IF;

    IF v_ser = 'ATR_PCT' THEN
        RETURN (
            SELECT a.value
            FROM calc_ind_atr_array(
                p_period, 'ATR_PCT', p_security_id, p_timeframe_id, 1, p_dt
            ) a
            ORDER BY a.dt DESC
            LIMIT 1
        );
    END IF;

    IF v_ser <> 'ATR' AND p_indicator_id IS NOT NULL THEN
        v_thr := get_ind_series_threshold(p_indicator_id, p_series);
        IF v_thr IS NOT NULL THEN RETURN v_thr; END IF;
        RETURN NULL;
    END IF;

    RETURN (
        SELECT a.value
        FROM calc_ind_atr_array(
            p_period, 'ATR', p_security_id, p_timeframe_id, 1, p_dt
        ) a
        ORDER BY a.dt DESC
        LIMIT 1
    );
END;
$$;

COMMENT ON FUNCTION calc_ind_cci(INTEGER, VARCHAR, INTEGER, INTEGER, TIMESTAMP, INTEGER) IS
'Скаляр CCI на баре (как calc_ind_sma) — через calc_ind_cci_array';
COMMENT ON FUNCTION calc_ind_adx(INTEGER, VARCHAR, INTEGER, INTEGER, TIMESTAMP, INTEGER) IS
'Скаляр ADX/+DI/−DI на баре — через calc_ind_adx_array';
COMMENT ON FUNCTION calc_ind_linreg(INTEGER, NUMERIC, VARCHAR, INTEGER, INTEGER, TIMESTAMP, INTEGER) IS
'Скаляр LinReg-канала на баре — через calc_ind_linreg_array';

-- ========== SQUARE: квадратичный канал (y = b + a·x + c·x²; mid ± Dev·σ остатков) ==========
-- Те же серии, что у LINREG (MIDDLE/UPPER/LOWER/SLOPE) + C (квадратичный коэффициент).
-- SLOPE = мгновенный наклон в конце окна: a + 2·c·(period−1).
CREATE OR REPLACE FUNCTION calc_ind_square_array(
    p_period INTEGER,
    p_std_dev NUMERIC,
    p_series VARCHAR,
    p_security_id INTEGER,
    p_timeframe_id INTEGER,
    p_point_count INTEGER DEFAULT 100,
    p_end_dt TIMESTAMP DEFAULT NULL
)
RETURNS TABLE (dt TIMESTAMP, value NUMERIC)
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_end TIMESTAMP;
    v_bars INTEGER;
    v_dts TIMESTAMP[];
    v_closes NUMERIC[];
    v_n INTEGER;
    v_period INTEGER;
    v_dev NUMERIC;
    v_ser TEXT;
    i INTEGER;
    j INTEGER;
    x NUMERIC;
    y NUMERIC;
    v_start INTEGER;
    s0 NUMERIC;
    s1 NUMERIC;
    s2 NUMERIC;
    s3 NUMERIC;
    s4 NUMERIC;
    sy NUMERIC;
    sxy NUMERIC;
    sx2y NUMERIC;
    det NUMERIC;
    det_b NUMERIC;
    det_a NUMERIC;
    det_c NUMERIC;
    v_b NUMERIC;
    v_a NUMERIC;
    v_c NUMERIC;
    v_mid NUMERIC;
    v_var NUMERIC;
    v_std NUMERIC;
    v_pred NUMERIC;
    v_x_end NUMERIC;
BEGIN
    v_ser := upper(btrim(COALESCE(p_series, 'VALUE')));
    IF v_ser NOT IN ('VALUE', 'MIDDLE', 'UPPER', 'LOWER', 'SLOPE', 'C') THEN
        RETURN;
    END IF;
    IF v_ser = 'VALUE' THEN v_ser := 'MIDDLE'; END IF;
    -- Минимум 3 точки для трёх коэффициентов (b, a, c).
    v_period := GREATEST(COALESCE(p_period, 20), 3);
    v_dev := GREATEST(COALESCE(p_std_dev, 2.0), 0.1);

    v_end := ind_resolve_end_dt(p_security_id, p_timeframe_id, p_end_dt);
    IF v_end IS NULL THEN RETURN; END IF;
    v_bars := ind_warmup_bars(v_period, p_point_count);

    SELECT array_agg(x.dt ORDER BY x.dt),
           array_agg(x.close_price ORDER BY x.dt),
           COUNT(*)::INTEGER
    INTO v_dts, v_closes, v_n
    FROM (
        SELECT p.dt, p.close_price FROM prices p
        WHERE p.security_id = p_security_id AND p.timeframe_id = p_timeframe_id AND p.dt <= v_end
        ORDER BY p.dt DESC LIMIT v_bars
    ) x;

    IF v_n IS NULL OR v_n < v_period THEN RETURN; END IF;

    v_start := GREATEST(v_period, v_n - p_point_count + 1);
    s0 := v_period;
    v_x_end := v_period - 1;

    FOR i IN v_period .. v_n LOOP
        IF i < v_start THEN CONTINUE; END IF;

        s1 := 0; s2 := 0; s3 := 0; s4 := 0;
        sy := 0; sxy := 0; sx2y := 0;
        FOR j IN 0 .. (v_period - 1) LOOP
            x := j;
            y := v_closes[i - v_period + 1 + j];
            s1 := s1 + x;
            s2 := s2 + x * x;
            s3 := s3 + x * x * x;
            s4 := s4 + x * x * x * x;
            sy := sy + y;
            sxy := sxy + x * y;
            sx2y := sx2y + x * x * y;
        END LOOP;

        -- Нормальные уравнения: [s0 s1 s2; s1 s2 s3; s2 s3 s4] · [b;a;c] = [sy;sxy;sx2y]
        det := s0 * (s2 * s4 - s3 * s3)
             - s1 * (s1 * s4 - s2 * s3)
             + s2 * (s1 * s3 - s2 * s2);
        IF det IS NULL OR abs(det) < 1e-18 THEN
            CONTINUE;
        END IF;

        det_b := sy * (s2 * s4 - s3 * s3)
               - s1 * (sxy * s4 - s3 * sx2y)
               + s2 * (sxy * s3 - s2 * sx2y);
        det_a := s0 * (sxy * s4 - s3 * sx2y)
               - sy * (s1 * s4 - s2 * s3)
               + s2 * (s1 * sx2y - s2 * sxy);
        det_c := s0 * (s2 * sx2y - s3 * sxy)
               - s1 * (s1 * sx2y - s2 * sxy)
               + sy * (s1 * s3 - s2 * s2);

        v_b := det_b / det;
        v_a := det_a / det;
        v_c := det_c / det;
        v_mid := v_b + v_a * v_x_end + v_c * v_x_end * v_x_end;

        v_var := 0;
        FOR j IN 0 .. (v_period - 1) LOOP
            x := j;
            v_pred := v_b + v_a * x + v_c * x * x;
            v_var := v_var + power(v_closes[i - v_period + 1 + j] - v_pred, 2);
        END LOOP;
        v_std := sqrt(v_var / s0);

        dt := v_dts[i];
        value := CASE v_ser
            WHEN 'MIDDLE' THEN v_mid
            WHEN 'UPPER' THEN v_mid + v_dev * v_std
            WHEN 'LOWER' THEN v_mid - v_dev * v_std
            WHEN 'SLOPE' THEN v_a + 2 * v_c * v_x_end
            WHEN 'C' THEN v_c
        END;
        RETURN NEXT;
    END LOOP;
END;
$$;

COMMENT ON FUNCTION calc_ind_square_array(INTEGER, NUMERIC, VARCHAR, INTEGER, INTEGER, INTEGER, TIMESTAMP) IS
'Квадратичная регрессия по close (b+a·x+c·x²): MIDDLE/UPPER/LOWER/SLOPE/C (канал Dev·σ остатков)';

CREATE OR REPLACE FUNCTION calc_ind_square(
    p_period INTEGER,
    p_std_dev NUMERIC,
    p_series VARCHAR,
    p_security_id INTEGER,
    p_timeframe_id INTEGER,
    p_dt TIMESTAMP,
    p_indicator_id INTEGER DEFAULT NULL
)
RETURNS NUMERIC
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    RETURN (
        SELECT a.value
        FROM calc_ind_square_array(
            p_period, COALESCE(p_std_dev, 2.0), p_series,
            p_security_id, p_timeframe_id, 1, p_dt
        ) a
        ORDER BY a.dt DESC
        LIMIT 1
    );
END;
$$;

COMMENT ON FUNCTION calc_ind_square(INTEGER, NUMERIC, VARCHAR, INTEGER, INTEGER, TIMESTAMP, INTEGER) IS
'Скаляр SQUARE-канала на баре — через calc_ind_square_array';

-- ========== POLY: полиномиальная регрессияdegree=1|2|3, ширина k·ATR(Wilder) ==========
-- Отличие от SQUARE: степень задаётся параметром, а границы канала считаются
-- через ATR, а не через σ остатков. x центрирован: x_j = j − (period−1)/2,
-- поэтому Mid — значение МНК-полинома на последнем баре окна.
-- Серии: VALUE/MIDDLE, UPPER, LOWER, SLOPE (средний наклон середины за period
-- баров в градусах, как у KELTNER), C (коэффициент старшей степени).
CREATE OR REPLACE FUNCTION calc_ind_poly_array(
    p_degree INTEGER,
    p_period INTEGER,
    p_atr_period INTEGER,
    p_width_k NUMERIC,
    p_series VARCHAR,
    p_security_id INTEGER,
    p_timeframe_id INTEGER,
    p_point_count INTEGER DEFAULT 100,
    p_end_dt TIMESTAMP DEFAULT NULL
)
RETURNS TABLE (dt TIMESTAMP, value NUMERIC)
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_end TIMESTAMP;
    v_bars INTEGER;
    v_dts TIMESTAMP[];
    v_closes NUMERIC[];
    v_highs NUMERIC[];
    v_lows NUMERIC[];
    v_atrs NUMERIC[] := ARRAY[]::NUMERIC[];
    v_n INTEGER;
    v_degree INTEGER;
    v_period INTEGER;
    v_atr_period INTEGER;
    v_k NUMERIC;
    v_ser TEXT;
    v_start INTEGER;
    v_center NUMERIC;
    v_x NUMERIC;
    v_x_end NUMERIC;
    v_y NUMERIC;
    v_tr NUMERIC;
    v_prev_close NUMERIC;
    v_tr_sum NUMERIC := 0;
    v_atr NUMERIC;
    v_w NUMERIC;
    v_mid NUMERIC;
    v_angle NUMERIC;
    v_top NUMERIC;
    v_mids NUMERIC[];
    v_calc_start INTEGER;
    v_pivot NUMERIC;
    v_factor NUMERIC;
    v_tmp NUMERIC;
    v_pow NUMERIC[];
    v_sum NUMERIC[];
    v_rhs NUMERIC[];
    v_mat NUMERIC[];
    v_coef NUMERIC[];
    m INTEGER;
    i INTEGER;
    j INTEGER;
    k INTEGER;
    r INTEGER;
    c INTEGER;
    cc INTEGER;
    piv INTEGER;
    ii INTEGER;
BEGIN
    v_ser := upper(btrim(COALESCE(p_series, 'VALUE')));
    IF v_ser NOT IN ('VALUE', 'MIDDLE', 'UPPER', 'LOWER', 'SLOPE', 'C') THEN
        RETURN;
    END IF;
    IF v_ser = 'VALUE' THEN v_ser := 'MIDDLE'; END IF;

    v_degree := COALESCE(p_degree, 2);
    IF v_degree NOT IN (1, 2, 3) THEN RETURN; END IF;
    v_period := GREATEST(COALESCE(p_period, 20), v_degree + 1);
    v_atr_period := GREATEST(COALESCE(p_atr_period, 20), 1);
    v_k := GREATEST(COALESCE(p_width_k, 2.75), 0);

    v_end := ind_resolve_end_dt(p_security_id, p_timeframe_id, p_end_dt);
    IF v_end IS NULL THEN RETURN; END IF;
    v_bars := ind_warmup_bars(GREATEST(v_period, v_atr_period), p_point_count);

    SELECT array_agg(x.dt ORDER BY x.dt),
           array_agg(x.close_price ORDER BY x.dt),
           array_agg(x.high_price ORDER BY x.dt),
           array_agg(x.low_price ORDER BY x.dt),
           COUNT(*)::INTEGER
    INTO v_dts, v_closes, v_highs, v_lows, v_n
    FROM (
        SELECT p.dt, p.close_price, p.high_price, p.low_price
        FROM prices p
        WHERE p.security_id = p_security_id AND p.timeframe_id = p_timeframe_id AND p.dt <= v_end
        ORDER BY p.dt DESC LIMIT v_bars
    ) x;

    IF v_n IS NULL OR v_n < GREATEST(v_period, v_atr_period) THEN RETURN; END IF;

    v_mids := array_fill(NULL::NUMERIC, ARRAY[v_n]);
    v_start := GREATEST(v_period, v_atr_period, v_n - GREATEST(COALESCE(p_point_count, 100), 1) + 1);
    -- Считаем середину с начала окна, чтобы для SLOPE была доступна MIDDLE[i - period].
    v_calc_start := GREATEST(v_period, v_atr_period);
    v_center := (v_period - 1)::NUMERIC / 2;
    v_x_end := v_center;
    m := v_degree + 1;

    -- Явная инициализация: присваивание по индексу к NULL-массиву задаёт
    -- нижнюю границу индекса от первого записанного элемента.
    v_pow := array_fill(0::NUMERIC, ARRAY[2 * v_degree + 2]);
    v_sum := array_fill(0::NUMERIC, ARRAY[2 * v_degree + 1]);
    v_rhs := array_fill(0::NUMERIC, ARRAY[m]);
    v_mat := array_fill(0::NUMERIC, ARRAY[m * (m + 1)]);
    v_coef := array_fill(0::NUMERIC, ARRAY[m]);

    -- ATR(Wilder) — как calc_ind_atr_array: TR считается со 2-го бара,
    -- первое значение = среднее TR баров 2..atr_period, затем сглаживание 1/atr_period.
    v_atrs := array_fill(NULL::NUMERIC, ARRAY[v_n]);
    FOR i IN 2 .. v_n LOOP
        v_prev_close := v_closes[i - 1];
        v_tr := GREATEST(
            v_highs[i] - v_lows[i],
            abs(v_highs[i] - v_prev_close),
            abs(v_lows[i] - v_prev_close)
        );
        IF v_atr_period = 1 THEN
            v_atr := v_tr;
        ELSIF i <= v_atr_period THEN
            v_tr_sum := v_tr_sum + v_tr;
            IF i = v_atr_period THEN
                v_atr := v_tr_sum / v_atr_period;
            END IF;
        ELSIF v_atr IS NOT NULL THEN
            v_atr := (v_atr * (v_atr_period - 1) + v_tr) / v_atr_period;
        END IF;
        v_atrs[i] := v_atr;
    END LOOP;

    <<bars_loop>>
    FOR i IN v_calc_start .. v_n LOOP
        FOR k IN 0 .. (2 * v_degree) LOOP
            v_sum[k + 1] := 0;
        END LOOP;
        FOR k IN 0 .. v_degree LOOP
            v_rhs[k + 1] := 0;
        END LOOP;

        FOR j IN 0 .. (v_period - 1) LOOP
            v_x := j::NUMERIC - v_center;
            v_y := v_closes[i - v_period + 1 + j];
            v_pow[1] := 1;
            FOR k IN 1 .. (2 * v_degree) LOOP
                v_pow[k + 1] := v_pow[k] * v_x;
            END LOOP;
            FOR k IN 0 .. (2 * v_degree) LOOP
                v_sum[k + 1] := v_sum[k + 1] + v_pow[k + 1];
            END LOOP;
            FOR k IN 0 .. v_degree LOOP
                v_rhs[k + 1] := v_rhs[k + 1] + v_pow[k + 1] * v_y;
            END LOOP;
        END LOOP;

        -- Нормальные уравнения с частичным выбором ведущего элемента.
        FOR r IN 0 .. (m - 1) LOOP
            FOR c IN 0 .. (m - 1) LOOP
                v_mat[r * (m + 1) + c + 1] := v_sum[r + c + 1];
            END LOOP;
            v_mat[r * (m + 1) + m + 1] := v_rhs[r + 1];
        END LOOP;

        FOR c IN 0 .. (m - 1) LOOP
            piv := c;
            FOR r IN (c + 1) .. (m - 1) LOOP
                IF abs(v_mat[r * (m + 1) + c + 1]) > abs(v_mat[piv * (m + 1) + c + 1]) THEN
                    piv := r;
                END IF;
            END LOOP;
            IF abs(v_mat[piv * (m + 1) + c + 1]) < 1e-18 THEN
                CONTINUE bars_loop;
            END IF;
            IF piv <> c THEN
                FOR cc IN c .. m LOOP
                    v_tmp := v_mat[c * (m + 1) + cc + 1];
                    v_mat[c * (m + 1) + cc + 1] := v_mat[piv * (m + 1) + cc + 1];
                    v_mat[piv * (m + 1) + cc + 1] := v_tmp;
                END LOOP;
            END IF;
            FOR r IN (c + 1) .. (m - 1) LOOP
                v_factor := v_mat[r * (m + 1) + c + 1] / v_mat[c * (m + 1) + c + 1];
                FOR cc IN c .. m LOOP
                    v_mat[r * (m + 1) + cc + 1] :=
                        v_mat[r * (m + 1) + cc + 1] - v_factor * v_mat[c * (m + 1) + cc + 1];
                END LOOP;
            END LOOP;
        END LOOP;

        -- Обратная подстановка.
        FOR cc IN 1 .. m LOOP
            k := m - cc;
            v_tmp := v_mat[k * (m + 1) + m + 1];
            FOR ii IN (k + 1) .. (m - 1) LOOP
                v_tmp := v_tmp - v_mat[k * (m + 1) + ii + 1] * v_coef[ii + 1];
            END LOOP;
            v_coef[k + 1] := v_tmp / v_mat[k * (m + 1) + k + 1];
        END LOOP;

        v_pow[1] := 1;
        FOR k IN 1 .. v_degree LOOP
            v_pow[k + 1] := v_pow[k] * v_x_end;
        END LOOP;
        v_mid := 0;
        FOR k IN 0 .. v_degree LOOP
            v_mid := v_mid + v_coef[k + 1] * v_pow[k + 1];
        END LOOP;
        v_mids[i] := v_mid;
        v_top := v_coef[m];
        v_w := v_k * v_atrs[i];

        IF i < v_start THEN
            CONTINUE bars_loop;
        END IF;

        -- SLOPE как у KELTNER: наклон средней линии за period баров в градусах,
        -- нормированный на period * ATR. Нельзя брать производную многочлена в
        -- конце окна: вблизи границы она нестабильна.
        v_angle := NULL;
        IF v_ser = 'SLOPE' THEN
            j := i - v_period;
            IF j >= 1 AND v_mids[j] IS NOT NULL AND v_atrs[i] IS NOT NULL AND v_atrs[i] <> 0 THEN
                v_angle := degrees(atan2(v_mid - v_mids[j], v_period * v_atrs[i]));
            END IF;
        END IF;

        dt := v_dts[i];
        value := CASE v_ser
            WHEN 'MIDDLE' THEN v_mid
            WHEN 'UPPER' THEN v_mid + v_w
            WHEN 'LOWER' THEN v_mid - v_w
            WHEN 'SLOPE' THEN v_angle
            WHEN 'C' THEN v_top
        END;
        RETURN NEXT;
    END LOOP;
END;
$$;

COMMENT ON FUNCTION calc_ind_poly_array(INTEGER, INTEGER, INTEGER, NUMERIC, VARCHAR, INTEGER, INTEGER, INTEGER, TIMESTAMP) IS
'Полиномиальная регрессия степени 1/2/3 по close: MIDDLE/UPPER/LOWER/SLOPE/C; SLOPE — средний наклон средней линии за period баров в градусах (как у KELTNER); ширина width_k·ATR(atr_period)';

CREATE OR REPLACE FUNCTION calc_ind_poly(
    p_degree INTEGER,
    p_period INTEGER,
    p_atr_period INTEGER,
    p_width_k NUMERIC,
    p_series VARCHAR,
    p_security_id INTEGER,
    p_timeframe_id INTEGER,
    p_dt TIMESTAMP,
    p_indicator_id INTEGER DEFAULT NULL
)
RETURNS NUMERIC
LANGUAGE plpgsql STABLE AS $$
BEGIN
    RETURN (
        SELECT a.value
        FROM calc_ind_poly_array(
            p_degree, p_period, p_atr_period, p_width_k, p_series,
            p_security_id, p_timeframe_id, 1, p_dt
        ) a
        ORDER BY a.dt DESC
        LIMIT 1
    );
END;
$$;

COMMENT ON FUNCTION calc_ind_poly(INTEGER, INTEGER, INTEGER, NUMERIC, VARCHAR, INTEGER, INTEGER, TIMESTAMP, INTEGER) IS
'Скаляр POLY на баре — через calc_ind_poly_array';

-- ========== TRIG: тригонометрическая (усечённый ряд Фурье) аппроксимация, degree(harmonics)=1..5 ==========
-- Как POLY: окно lookback, канал width_k*ATR(Wilder), SLOPE в градусах как KELTNER/POLY:
-- atan2(Mid[i]-Mid[i-period], period*ATR[i]) * 180/pi. Mid = значение усечённого ряда Фурье в конце окна.
CREATE OR REPLACE FUNCTION calc_ind_trig_array(
    p_degree INTEGER,
    p_period INTEGER,
    p_atr_period INTEGER,
    p_width_k NUMERIC,
    p_series VARCHAR,
    p_security_id INTEGER,
    p_timeframe_id INTEGER,
    p_point_count INTEGER DEFAULT 100,
    p_end_dt TIMESTAMP DEFAULT NULL
)
RETURNS TABLE (dt TIMESTAMP, value NUMERIC)
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_end TIMESTAMP;
    v_bars INTEGER;
    v_dts TIMESTAMP[];
    v_closes NUMERIC[];
    v_highs NUMERIC[];
    v_lows NUMERIC[];
    v_atrs NUMERIC[] := ARRAY[]::NUMERIC[];
    v_n INTEGER;
    v_degree INTEGER;
    v_period INTEGER;
    v_atr_period INTEGER;
    v_k NUMERIC;
    v_ser TEXT;
    v_calc_start INTEGER;
    v_start INTEGER;
    v_tr NUMERIC;
    v_prev_close NUMERIC;
    v_tr_sum NUMERIC := 0;
    v_atr NUMERIC;
    v_mid NUMERIC;
    v_angle NUMERIC;
    v_mids NUMERIC[];
    v_a0 NUMERIC;
    v_ak NUMERIC;
    v_bk NUMERIC;
    v_arg NUMERIC;
    v_y NUMERIC;
    v_w NUMERIC;
    v_top NUMERIC;
    i INTEGER;
    j INTEGER;
    h INTEGER;
BEGIN
    v_ser := upper(btrim(COALESCE(p_series, 'VALUE')));
    IF v_ser NOT IN ('VALUE', 'MIDDLE', 'UPPER', 'LOWER', 'SLOPE', 'C') THEN
        RETURN;
    END IF;
    IF v_ser = 'VALUE' THEN v_ser := 'MIDDLE'; END IF;

    v_degree := LEAST(GREATEST(COALESCE(p_degree, 2), 1), 5);
    v_period := GREATEST(COALESCE(p_period, 20), v_degree * 2 + 1);
    v_atr_period := GREATEST(COALESCE(p_atr_period, 20), 1);
    v_k := GREATEST(COALESCE(p_width_k, 2.0), 0);

    v_end := ind_resolve_end_dt(p_security_id, p_timeframe_id, p_end_dt);
    IF v_end IS NULL THEN RETURN; END IF;
    v_bars := ind_warmup_bars(GREATEST(v_period, v_atr_period), p_point_count);

    SELECT array_agg(x.dt ORDER BY x.dt),
           array_agg(x.close_price ORDER BY x.dt),
           array_agg(x.high_price ORDER BY x.dt),
           array_agg(x.low_price ORDER BY x.dt),
           COUNT(*)::INTEGER
    INTO v_dts, v_closes, v_highs, v_lows, v_n
    FROM (
        SELECT p.dt, p.close_price, p.high_price, p.low_price
        FROM prices p
        WHERE p.security_id = p_security_id AND p.timeframe_id = p_timeframe_id AND p.dt <= v_end
        ORDER BY p.dt DESC LIMIT v_bars
    ) x;

    IF v_n IS NULL OR v_n < GREATEST(v_period, v_atr_period) THEN RETURN; END IF;

    v_mids := array_fill(NULL::NUMERIC, ARRAY[v_n]);
    v_start := GREATEST(v_period, v_atr_period, v_n - GREATEST(COALESCE(p_point_count, 100), 1) + 1);
    v_calc_start := GREATEST(v_period, v_atr_period);

    v_atrs := array_fill(NULL::NUMERIC, ARRAY[v_n]);
    FOR i IN 2 .. v_n LOOP
        v_prev_close := v_closes[i - 1];
        v_tr := GREATEST(
            v_highs[i] - v_lows[i],
            abs(v_highs[i] - v_prev_close),
            abs(v_lows[i] - v_prev_close)
        );
        IF v_atr_period = 1 THEN
            v_atr := v_tr;
        ELSIF i <= v_atr_period THEN
            v_tr_sum := v_tr_sum + v_tr;
            IF i = v_atr_period THEN
                v_atr := v_tr_sum / v_atr_period;
            END IF;
        ELSIF v_atr IS NOT NULL THEN
            v_atr := (v_atr * (v_atr_period - 1) + v_tr) / v_atr_period;
        END IF;
        v_atrs[i] := v_atr;
    END LOOP;

    FOR i IN v_calc_start .. v_n LOOP
        v_a0 := 0;
        FOR j IN 0 .. (v_period - 1) LOOP
            v_a0 := v_a0 + v_closes[i - v_period + 1 + j];
        END LOOP;
        v_a0 := v_a0 / v_period;

        v_mid := v_a0;
        v_top := 0;
        FOR h IN 1 .. v_degree LOOP
            v_ak := 0;
            v_bk := 0;
            FOR j IN 0 .. (v_period - 1) LOOP
                v_y := v_closes[i - v_period + 1 + j];
                v_arg := 2 * pi() * h * j / v_period;
                v_ak := v_ak + v_y * cos(v_arg);
                v_bk := v_bk + v_y * sin(v_arg);
            END LOOP;
            v_ak := 2 * v_ak / v_period;
            v_bk := 2 * v_bk / v_period;
            v_arg := 2 * pi() * h * (v_period - 1) / v_period;
            v_mid := v_mid + v_ak * cos(v_arg) + v_bk * sin(v_arg);
            IF h = v_degree THEN
                v_top := sqrt(v_ak * v_ak + v_bk * v_bk);
            END IF;
        END LOOP;

        v_mids[i] := v_mid;
        v_w := v_k * COALESCE(v_atrs[i], 0);

        IF i < v_start THEN
            CONTINUE;
        END IF;

        v_angle := NULL;
        IF v_ser = 'SLOPE' THEN
            j := i - v_period;
            IF j >= 1 AND v_mids[j] IS NOT NULL AND v_atrs[i] IS NOT NULL AND v_atrs[i] <> 0 THEN
                v_angle := degrees(atan2(v_mid - v_mids[j], v_period * v_atrs[i]));
            END IF;
        END IF;

        dt := v_dts[i];
        value := CASE v_ser
            WHEN 'MIDDLE' THEN v_mid
            WHEN 'UPPER' THEN v_mid + v_w
            WHEN 'LOWER' THEN v_mid - v_w
            WHEN 'SLOPE' THEN v_angle
            WHEN 'C' THEN v_top
        END;
        RETURN NEXT;
    END LOOP;
END;
$$;

COMMENT ON FUNCTION calc_ind_trig_array(INTEGER, INTEGER, INTEGER, NUMERIC, VARCHAR, INTEGER, INTEGER, INTEGER, TIMESTAMP) IS
'TRIG: тригонометрическая (усечённый ряд Фурье) аппроксимация close, degree=1..5 гармоник, окно=period; MIDDLE/UPPER/LOWER/SLOPE/C; SLOPE как KELTNER/POLY (градусы); ширина width_k*ATR(atr_period)';

CREATE OR REPLACE FUNCTION calc_ind_trig(
    p_degree INTEGER,
    p_period INTEGER,
    p_atr_period INTEGER,
    p_width_k NUMERIC,
    p_series VARCHAR,
    p_security_id INTEGER,
    p_timeframe_id INTEGER,
    p_dt TIMESTAMP,
    p_indicator_id INTEGER DEFAULT NULL
)
RETURNS NUMERIC
LANGUAGE plpgsql STABLE AS $$
BEGIN
    RETURN (
        SELECT a.value
        FROM calc_ind_trig_array(
            p_degree, p_period, p_atr_period, p_width_k, p_series,
            p_security_id, p_timeframe_id, 1, p_dt
        ) a
        ORDER BY a.dt DESC
        LIMIT 1
    );
END;
$$;

COMMENT ON FUNCTION calc_ind_trig(INTEGER, INTEGER, INTEGER, NUMERIC, VARCHAR, INTEGER, INTEGER, TIMESTAMP, INTEGER) IS
'Скаляр TRIG на дату — через calc_ind_trig_array';


-- =====================================================================
-- Параметры серии из @IND(...period=N...) в formula сигнала (до sync)
-- тот же парсер сигналов, что у SMA (@SMA(period=20,series=VALUE) …)
-- =====================================================================
CREATE OR REPLACE FUNCTION parse_signal_param_num(p_params TEXT, p_key TEXT)
RETURNS NUMERIC
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
    v_part TEXT;
    v_key TEXT;
    v_val TEXT;
BEGIN
    IF p_params IS NULL OR btrim(p_params) = '' OR p_key IS NULL THEN
        RETURN NULL;
    END IF;
    FOREACH v_part IN ARRAY string_to_array(p_params, ',')
    LOOP
        v_part := btrim(v_part);
        IF position('=' IN v_part) > 0 THEN
            v_key := lower(btrim(split_part(v_part, '=', 1)));
            v_val := btrim(split_part(v_part, '=', 2));
            IF v_key = lower(btrim(p_key)) AND v_val <> '' THEN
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

CREATE OR REPLACE PROCEDURE logic_apply_indicator_params_from_signals(
    p_logic_id INTEGER,
    p_security_id INTEGER
)
LANGUAGE plpgsql
AS $$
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

COMMENT ON PROCEDURE logic_apply_indicator_params_from_signals(INTEGER, INTEGER) IS
'Устарела (#1032): ничего не делает — параметры индикатора берутся из формулы сигнала своей логики, общая серия не перезаписывается.';
