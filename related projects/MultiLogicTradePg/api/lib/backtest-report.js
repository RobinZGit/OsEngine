'use strict';

/**
 * Server-side OsEngine-like backtest report (metrics + HTML).
 * Mirrors web/src/app/logics/backtest-report.ts for archive persistence.
 */

const paperChartsModule = require('./backtest-report-papers');
const overlays = require('./backtest-chart-overlays');

function num(v, fallback = 0) {
  const n = Number(v);
  return Number.isFinite(n) ? n : fallback;
}

function esc(s) {
  return String(s ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

function fmtMoney(v) {
  return Number(v).toLocaleString('ru-RU', {
    minimumFractionDigits: 2,
    maximumFractionDigits: 2,
  });
}

function fmtPct(v, digits = 2) {
  return `${Number(v).toLocaleString('ru-RU', {
    minimumFractionDigits: digits,
    maximumFractionDigits: digits,
  })}%`;
}

function fmtNum(v, digits = 2) {
  if (!Number.isFinite(v)) return '—';
  return Number(v).toLocaleString('ru-RU', {
    minimumFractionDigits: digits,
    maximumFractionDigits: digits,
  });
}

function fmtHold(ms) {
  if (ms == null || !Number.isFinite(ms) || ms < 0) return '—';
  const totalSec = Math.round(ms / 1000);
  const h = Math.floor(totalSec / 3600);
  const m = Math.floor((totalSec % 3600) / 60);
  const s = totalSec % 60;
  if (h > 0) return `H ${h} M ${m} S ${s}`;
  if (m > 0) return `M ${m} S ${s}`;
  return `S ${s}`;
}

function parseDt(raw) {
  if (!raw) return null;
  const t = Date.parse(String(raw).replace(' ', 'T'));
  return Number.isFinite(t) ? t : null;
}

function asDateOnly(raw) {
  if (raw == null) return '';
  if (raw instanceof Date) {
    if (Number.isNaN(raw.getTime())) return '';
    const y = raw.getUTCFullYear();
    const m = String(raw.getUTCMonth() + 1).padStart(2, '0');
    const d = String(raw.getUTCDate()).padStart(2, '0');
    return `${y}-${m}-${d}`;
  }
  const s = String(raw).trim();
  if (!s) return '';
  const m = s.match(/^(\d{4}-\d{2}-\d{2})/);
  return m ? m[1] : '';
}

function formatDateRangeLabel(from, to) {
  const a = asDateOnly(from);
  const b = asDateOnly(to);
  if (!a && !b) return '';
  if (a && b) return `${a} — ${b}`;
  return a || b;
}

function sanitizeReportFilenamePart(s, max = 80) {
  const cleaned = String(s ?? '')
    .trim()
    .replace(/[<>:"/\\|?*\u0000-\u001f]+/g, '')
    .replace(/\s+/g, '_')
    .replace(/_+/g, '_')
    .replace(/^_|_$/g, '');
  return (cleaned || 'logic').slice(0, max);
}

function buildBacktestReportDownloadName(model) {
  const name = sanitizeReportFilenamePart(model.logicName, 50);
  const from = model.dateFrom || 'nodate';
  const to = model.dateTo || 'nodate';
  const tf = sanitizeReportFilenamePart(model.params.timeframe || 'TF', 12);
  const pnl = model.all?.netPnlPct;
  const pnlBit = Number.isFinite(pnl)
    ? `PnL${pnl >= 0 ? '+' : ''}${pnl.toFixed(1)}pct`
    : 'PnL-na';
  const deals = `${Number(model.dealCount) || 0}deals`;
  return `MLT-report_${name}_${from}_${to}_${tf}_${pnlBit}_${deals}.html`;
}

/* ==== #1083: задержка исполнения (зеркало shared/logic-trade.ts + backtest-report.ts) ==== */
const EXEC_DELAY_ALERT_SEC = 30;
const EXEC_DELAY_WARNING_TEXT =
  'превышает 30 секунд внимание внимание большая задержка исполнения';
const WEEKDAY_LABELS = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];

function timeframeSeconds(tf) {
  const m = String(tf ?? '').match(/(\d+)\s*[smh]?/i);
  if (!m) return 300;
  const n = Number(m[1]);
  if (!Number.isFinite(n) || n <= 0) return 300;
  return /h/i.test(String(tf)) ? n * 3600 : /s/i.test(String(tf)) ? n : n * 60;
}

function tradeExecDelaySec(t) {
  if (!t) return null;
  const reason = `${t.signal_formula ?? ''} ${t.trade_reason ?? ''}`;
  if (/(eod\.close|close_all|force|stop_loss|take_profit)/i.test(reason)) return null;
  const barMs = parseDt(t.bar_dt);
  const execMs = parseDt(t.executed_at);
  if (barMs != null && execMs != null) {
    if (new Date(barMs).getSeconds() === 0) {
      const delay = (execMs - barMs) / 1000 - timeframeSeconds(t.timeframe_tf);
      if (Number.isFinite(delay) && delay >= 0) return delay;
    }
  }
  // fallback: сохранённое фактическое значение из БД (если времена недоступны)
  if (t.exec_delay_sec != null && Number.isFinite(Number(t.exec_delay_sec))) {
    return Number(t.exec_delay_sec);
  }
  return null;
}

function averageExecDelaySec(trades) {
  const values = (Array.isArray(trades) ? trades : [])
    .map((t) => tradeExecDelaySec(t))
    .filter((v) => v != null && Number.isFinite(v));
  if (!values.length) return null;
  return values.reduce((a, b) => a + b, 0) / values.length;
}

function hourlyExecDelayValues(trades) {
  const sum = new Array(24).fill(0);
  const count = new Array(24).fill(0);
  for (const t of trades || []) {
    if (!t || t.is_shadow || (t.opt_lane && String(t.opt_lane) !== '')) continue;
    if (t.status !== 'filled' && t.status !== 'submitted') continue;
    const delay = tradeExecDelaySec(t);
    if (delay == null) continue;
    const m = String(t.bar_dt || t.executed_at || '').match(/(\d{2}):(\d{2})/);
    if (!m) continue;
    const hour = Number(m[1]);
    if (hour > 23) continue;
    sum[hour] += delay;
    count[hour] += 1;
  }
  return sum.map((v, i) => (count[i] > 0 ? v / count[i] : 0));
}

function weekdayIndex(value) {
  const ms = parseDt(value);
  if (ms == null) return null;
  const d = new Date(ms).getDay();
  return d === 0 ? 6 : d - 1;
}

function losingOpenTradeIds(trades, tradeLots) {
  const ids = new Set();
  const closeRows = (trades || []).filter(
    (t) =>
      t &&
      t.side_name === 'Close' &&
      Number(t.financial_result) < 0 &&
      (t.status === 'filled' || t.status === 'submitted') &&
      !t.is_shadow &&
      !t.opt_lane
  );
  const queues = new Map();
  for (const t of trades || []) {
    if (!t || t.side_name !== 'Open' || (t.status !== 'filled' && t.status !== 'submitted')) continue;
    if (t.is_shadow || t.opt_lane) continue;
    const key = `${t.security_id}:${t.action_name}`;
    const q = queues.get(key) || [];
    q.push(t);
    queues.set(key, q);
  }
  for (const close of closeRows) {
    const lots = (tradeLots?.get(Number(close.id)) ?? []).filter(
      (l) => Number(l.financial_result) < 0
    );
    for (const l of lots) {
      const oid = Number(l.open_trade_id);
      if (oid > 0) ids.add(oid);
    }
    if (!lots.length) {
      const q = queues.get(`${close.security_id}:${close.action_name}`) || [];
      let need = Number(close.quantity) || 0;
      for (const open of q) {
        if (need <= 1e-9) break;
        if (ids.has(Number(open.id))) continue;
        ids.add(Number(open.id));
        need -= Number(open.quantity) || 0;
      }
    }
  }
  return ids;
}

function weekdayStats(trades, tradeLots) {
  const open = new Array(7).fill(0);
  const close = new Array(7).fill(0);
  const openLoss = new Array(7).fill(0);
  const closeLoss = new Array(7).fill(0);
  const delaySum = new Array(7).fill(0);
  const delayCount = new Array(7).fill(0);
  const lossOpenIds = losingOpenTradeIds(trades, tradeLots);
  for (const t of trades || []) {
    if (!t || t.is_shadow || (t.opt_lane && String(t.opt_lane) !== '')) continue;
    if (t.status !== 'filled' && t.status !== 'submitted') continue;
    const idx = weekdayIndex(t.bar_dt || t.executed_at);
    if (idx == null) continue;
    const side = String(t.side_name || '').toLowerCase();
    const pnl = Number(t.financial_result);
    if (side === 'open') {
      open[idx] += 1;
      if (lossOpenIds.has(Number(t.id))) openLoss[idx] += 1;
    } else if (side === 'close') {
      close[idx] += 1;
      if (Number.isFinite(pnl) && pnl < 0) closeLoss[idx] += 1;
    }
    const delay = tradeExecDelaySec(t);
    if (delay != null) {
      delaySum[idx] += delay;
      delayCount[idx] += 1;
    }
  }
  return { open, close, openLoss, closeLoss, delaySum, delayCount };
}

function delayBarsSvg(values, labels, title, color, aria, maxValue) {
  const w = 720;
  const h = 165;
  const left = 46;
  const right = 12;
  const top = 12;
  const bottom = 28;
  const maxY = Math.max(maxValue, EXEC_DELAY_ALERT_SEC, 1) * 1.15;
  const Y = (v) => top + (1 - v / maxY) * (h - top - bottom);
  const parts = [];
  parts.push(`<div style="margin:10px 0 2px;font-size:12px;font-weight:600;color:#334155">${esc(title)}</div>`);
  parts.push(`<svg viewBox="0 0 ${w} ${h}" width="100%" height="${h}" role="img" aria-label="${esc(aria)}">`);
  for (const t of [0, Math.round(maxY / 2), Math.round(maxY)]) {
    const gy = Y(t);
    parts.push(`<line x1="${left}" y1="${gy.toFixed(1)}" x2="${w - right}" y2="${gy.toFixed(1)}" stroke="#e2e8f0"/>`);
    parts.push(`<text x="${left - 6}" y="${(gy + 3).toFixed(1)}" text-anchor="end" font-size="9" fill="#64748b">${t}</text>`);
  }
  const thresholdY = Y(EXEC_DELAY_ALERT_SEC);
  parts.push(`<line x1="${left}" y1="${thresholdY.toFixed(1)}" x2="${w - right}" y2="${thresholdY.toFixed(1)}" stroke="#b91c1c" stroke-dasharray="4 3"/>`);
  parts.push(`<text x="${w - right}" y="${(thresholdY - 4).toFixed(1)}" text-anchor="end" font-size="9" fill="#b91c1c">${EXEC_DELAY_ALERT_SEC} сек</text>`);
  const step = (w - left - right) / Math.max(1, values.length);
  const barW = Math.max(3, step * 0.72);
  values.forEach((v, i) => {
    const x = left + i * step + (step - barW) / 2;
    const y = Y(v);
    parts.push(`<rect x="${x.toFixed(1)}" y="${y.toFixed(1)}" width="${barW.toFixed(1)}" height="${(h - bottom - y).toFixed(1)}" fill="${v > EXEC_DELAY_ALERT_SEC ? '#b91c1c' : color}" opacity="0.85"><title>${esc(labels[i])}: ${fmtNum(v, 1)} сек</title></rect>`);
    parts.push(`<text x="${(x + barW / 2).toFixed(1)}" y="${h - bottom + 13}" text-anchor="middle" font-size="9" fill="#64748b">${esc(labels[i])}</text>`);
  });
  parts.push('</svg>');
  return parts.join('\n');
}

function countBarsSvg(values, labels, title, color, aria, maxValue) {
  const w = 720;
  const h = 150;
  const left = 42;
  const right = 12;
  const top = 12;
  const bottom = 28;
  const maxY = Math.max(1, maxValue);
  const Y = (v) => top + (1 - v / maxY) * (h - top - bottom);
  const parts = [];
  parts.push(`<div style="margin:10px 0 2px;font-size:12px;font-weight:600;color:#334155">${esc(title)}</div>`);
  parts.push(`<svg viewBox="0 0 ${w} ${h}" width="100%" height="${h}" role="img" aria-label="${esc(aria)}">`);
  for (const t of [0, Math.round(maxY / 2), maxY]) {
    const gy = Y(t);
    parts.push(`<line x1="${left}" y1="${gy.toFixed(1)}" x2="${w - right}" y2="${gy.toFixed(1)}" stroke="#e2e8f0"/>`);
    parts.push(`<text x="${left - 6}" y="${(gy + 3).toFixed(1)}" text-anchor="end" font-size="9" fill="#64748b">${t}</text>`);
  }
  const step = (w - left - right) / Math.max(1, values.length);
  const barW = Math.max(6, step * 0.5);
  values.forEach((v, i) => {
    const x = left + i * step + (step - barW) / 2;
    const y = Y(v);
    parts.push(`<rect x="${x.toFixed(1)}" y="${y.toFixed(1)}" width="${barW.toFixed(1)}" height="${(h - bottom - y).toFixed(1)}" fill="${color}" opacity="0.85"><title>${esc(labels[i])}: ${v}</title></rect>`);
    parts.push(`<text x="${(x + barW / 2).toFixed(1)}" y="${h - bottom + 13}" text-anchor="middle" font-size="9" fill="#64748b">${esc(labels[i])}</text>`);
  });
  parts.push('</svg>');
  return parts.join('\n');
}

function hourlyExecDelaySvg(trades) {
  const values = hourlyExecDelayValues(trades);
  if (values.every((v) => v === 0)) {
    return '<div class="empty-chart">Нет измеримых задержек исполнения по часам</div>';
  }
  return `<div class="hourly-charts-stack">${delayBarsSvg(
    values,
    Array.from({ length: 24 }, (_, i) => String(i)),
    'Средняя задержка исполнения по часам, сек',
    '#0891b2',
    'Средняя задержка исполнения по часам',
    Math.max(...values)
  )}<div class="muted" style="font-size:11px;margin-top:4px">Красная линия — порог 30 секунд. Задержка считается от закрытия сигнального бара.</div></div>`;
}

function weekdayChartsSvg(trades, tradeLots) {
  const st = weekdayStats(trades, tradeLots);
  const delay = st.delaySum.map((v, i) => (st.delayCount[i] > 0 ? v / st.delayCount[i] : 0));
  const countMax = Math.max(1, ...st.open, ...st.close, ...st.openLoss, ...st.closeLoss);
  const out = ['<div class="hourly-charts-stack">'];
  out.push(countBarsSvg(st.open, WEEKDAY_LABELS, 'Открытия по дням недели', '#16a34a', 'Открытия по дням недели', countMax));
  out.push(countBarsSvg(st.close, WEEKDAY_LABELS, 'Закрытия по дням недели', '#2563eb', 'Закрытия по дням недели', countMax));
  out.push(countBarsSvg(st.openLoss, WEEKDAY_LABELS, 'Убыточные открытия по дням недели', '#dc2626', 'Убыточные открытия по дням недели', countMax));
  out.push(countBarsSvg(st.closeLoss, WEEKDAY_LABELS, 'Убыточные закрытия по дням недели', '#b91c1c', 'Убыточные закрытия по дням недели', countMax));
  out.push(delayBarsSvg(delay, WEEKDAY_LABELS, 'Средняя задержка исполнения по дням недели, сек', '#0891b2', 'Средняя задержка исполнения по дням недели', Math.max(...delay, 0)));
  out.push('</div>');
  return out.join('\n');
}

function normalizeCloseReasonLabel(tradeReason, signalFormula) {
  const reason = String(tradeReason ?? '').trim();
  const formula = String(signalFormula ?? '').trim();
  if (reason === 'eod.close' || formula === 'backtest:close') return 'EOD / конец периода (backtest:close)';
  if (/stop.?loss/i.test(reason) || /stop.?loss/i.test(formula)) return `Стоп-лосс${formula ? `: ${formula}` : reason ? `: ${reason}` : ''}`;
  if (/take.?profit/i.test(reason) || /take.?profit/i.test(formula)) return `Тейк-профит${formula ? `: ${formula}` : reason ? `: ${reason}` : ''}`;
  if (formula) return `Сигнал: ${formula}`;
  if (reason) return reason;
  return '—';
}

function closeReasonOutcomeStats(trades) {
  const map = new Map();
  for (const t of trades) {
    if (String(t.side_name ?? t.position_event ?? '').toLowerCase() !== 'close') continue;
    const fr = t.financial_result;
    const fin = fr == null ? NaN : Number(fr);
    const hasFin = Number.isFinite(fin);
    const outcome = !hasFin || fin === 0 ? 'zero' : fin > 0 ? 'win' : 'loss';
    const outcomeLabel = outcome === 'win' ? 'Угадали' : outcome === 'loss' ? 'Не угадали' : 'Ноль / н/д';
    const reason = normalizeCloseReasonLabel(t.trade_reason, t.signal_formula);
    const key = `${reason}\u0000${outcome}`;
    const row = map.get(key) || { reason, outcome, outcomeLabel, count: 0, finRes: 0, avgFin: 0 };
    row.count += 1;
    if (hasFin) row.finRes += fin;
    map.set(key, row);
  }
  const rows = Array.from(map.values()).map((r) => {
    const finRes = +r.finRes.toFixed(2);
    return { ...r, finRes, avgFin: r.count ? +(finRes / r.count).toFixed(2) : 0 };
  });
  const order = { win: 0, loss: 1, zero: 2 };
  rows.sort((a, b) => order[a.outcome] - order[b.outcome] || b.count - a.count || a.reason.localeCompare(b.reason, 'ru'));
  return rows;
}

function closeReasonOutcomeHtml(trades) {
  const rows = closeReasonOutcomeStats(trades);
  if (!rows.length) return '<div class="empty-chart">Нет закрытых сделок для разбивки по причинам</div>';
  const totals = { win: { count: 0, fin: 0 }, loss: { count: 0, fin: 0 }, zero: { count: 0, fin: 0 } };
  for (const r of rows) {
    totals[r.outcome].count += r.count;
    totals[r.outcome].fin += r.finRes;
  }
  const totalCount = rows.reduce((s, r) => s + r.count, 0);
  const body = rows.map((r) => {
    const finCls = r.finRes > 0 ? 'pos' : r.finRes < 0 ? 'neg' : '';
    const pct = totalCount ? ((r.count / totalCount) * 100).toFixed(1) : '0.0';
    return `<tr>
      <td>${esc(r.reason)}</td>
      <td>${esc(r.outcomeLabel)}</td>
      <td class="num">${r.count}</td>
      <td class="num">${esc(pct)}%</td>
      <td class="num ${finCls}">${esc(fmtMoney(r.finRes))}</td>
      <td class="num ${finCls}">${esc(fmtMoney(r.avgFin))}</td>
    </tr>`;
  }).join('');
  const sumRow = (label, c, fin) => {
    const cls = fin > 0 ? 'pos' : fin < 0 ? 'neg' : '';
    const pct = totalCount ? ((c / totalCount) * 100).toFixed(1) : '0.0';
    return `<tr style="font-weight:600;background:#f8fafc"><td colspan="2">${esc(label)}</td><td class="num">${c}</td><td class="num">${esc(pct)}%</td><td class="num ${cls}">${esc(fmtMoney(fin))}</td><td class="num"></td></tr>`;
  };
  return `<div style="overflow-x:auto"><table class="stats">
    <thead><tr><th>Причина закрытия</th><th>Исход</th><th>Сделок</th><th>Доля</th><th>FinRes</th><th>Средний FinRes</th></tr></thead>
    <tbody>
      ${body}
      ${sumRow('Итого угадали', totals.win.count, +totals.win.fin.toFixed(2))}
      ${sumRow('Итого не угадали', totals.loss.count, +totals.loss.fin.toFixed(2))}
      ${totals.zero.count ? sumRow('Итого ноль/н/д', totals.zero.count, +totals.zero.fin.toFixed(2)) : ''}
    </tbody>
  </table></div>`;
}

function execDelayCardHtml(avgSec) {
  if (avgSec == null || !Number.isFinite(avgSec)) {
    return '<div class="card"><div class="lbl">Средняя задержка</div><div class="val muted">—</div></div>';
  }
  const warn = avgSec > EXEC_DELAY_ALERT_SEC;
  return `<div class="card" title="executed_at − закрытие сигнального бара (bar_dt + таймфрейм)"><div class="lbl">Средняя задержка исполнения</div><div class="val ${warn ? 'neg' : ''}">${esc(fmtNum(avgSec, 1))} сек${
    warn ? `<span class="delay-warning"> (${esc(EXEC_DELAY_WARNING_TEXT)})</span>` : ''
  }</div></div>`;
}

function collectClosedDeals(trades, tradeLots) {
  const closes = trades.filter(
    (t) =>
      !t.is_shadow &&
      !t.opt_lane &&
      t.side_name === 'Close' &&
      (t.status === 'filled' || t.status === 'submitted') &&
      t.financial_result != null &&
      Number.isFinite(Number(t.financial_result))
  );

  const out = [];
  for (const t of closes) {
    const lots = tradeLots?.get(Number(t.id)) ?? [];
    let openDt = null;
    let openBarDt = null;
    let openPrice = null;
    if (lots.length > 0) {
      const times = lots
        .map((l) => l.open_executed_at)
        .filter((x) => !!x)
        .sort();
      openDt = times[0] ?? null;
      const barTimes = lots
        .map((l) => l.open_bar_dt)
        .filter((x) => !!x)
        .sort();
      openBarDt = barTimes[0] ?? null;
      const withPrice = lots.find((l) => l.open_price != null);
      openPrice = withPrice?.open_price ?? null;
    }
    const closeDt = t.bar_dt || t.executed_at;
    const closeBarDt = t.bar_dt || null;
    const openMs = parseDt(openDt);
    const closeMs = parseDt(closeDt);
    let holdMs = null;
    if (openMs != null && closeMs != null && closeMs >= openMs) {
      holdMs = closeMs - openMs;
    } else if (openBarDt && closeBarDt) {
      const openBarMs = parseDt(openBarDt);
      const closeBarMs = parseDt(closeBarDt);
      if (openBarMs != null && closeBarMs != null && closeBarMs >= openBarMs) {
        holdMs = closeBarMs - openBarMs;
      }
    }
    out.push({
      pnl: Number(t.financial_result),
      commission: num(t.commission),
      action: t.action_name === 'Short' ? 'Short' : 'Long',
      securityName: t.security_name || `#${t.security_id}`,
      securityPrefix: t.security_prefix ?? null,
      openDt,
      closeDt,
      holdMs,
      quantity: num(t.quantity),
      openPrice,
      closePrice: num(t.price),
    });
  }
  return out.sort((a, b) => String(a.closeDt).localeCompare(String(b.closeDt)));
}

function filterSide(deals, side) {
  if (side === 'long') return deals.filter((d) => d.action === 'Long');
  if (side === 'short') return deals.filter((d) => d.action === 'Short');
  return deals;
}

function maxStreak(deals, win) {
  let best = 0;
  let cur = 0;
  for (const d of deals) {
    const ok = win ? d.pnl > 0 : d.pnl < 0;
    if (ok) {
      cur += 1;
      if (cur > best) best = cur;
    } else {
      cur = 0;
    }
  }
  return best;
}

function maxDrawdownPct(deals, initialBalance) {
  const start = initialBalance > 0 ? initialBalance : 1;
  let equity = start;
  let peak = start;
  let maxDdAbs = 0;
  let maxDdPct = 0;
  for (const d of deals) {
    equity += d.pnl;
    if (equity > peak) peak = equity;
    const ddAbs = peak - equity;
    if (ddAbs > maxDdAbs) {
      maxDdAbs = ddAbs;
      maxDdPct = peak > 0 ? (ddAbs / peak) * 100 : 0;
    }
  }
  return { pct: maxDdPct, abs: maxDdAbs };
}

function sharpeRatio(deals, initialBalance, baseAnnualRatePct) {
  if (deals.length < 2) return 0;
  const start = initialBalance > 0 ? initialBalance : 1;
  const returns = deals.map((d) => (d.pnl / start) * 100);
  const mean = returns.reduce((a, b) => a + b, 0) / returns.length;
  const variance =
    returns.reduce((a, b) => a + (b - mean) ** 2, 0) / (returns.length - 1);
  const sd = Math.sqrt(variance);
  if (sd <= 0) return 0;

  const first = parseDt(deals[0].openDt || deals[0].closeDt);
  const last = parseDt(deals[deals.length - 1].closeDt);
  let rfr = 0;
  if (first != null && last != null && last > first && baseAnnualRatePct) {
    const days = (last - first) / (1000 * 60 * 60 * 24);
    rfr = (days / 365) * baseAnnualRatePct;
  }
  return (mean - rfr) / sd;
}

function computeSideStats(deals, initialBalance, baseAnnualRatePct, withMaxDrawdown, commissionPct = 0) {
  const bal = initialBalance > 0 ? initialBalance : 0;
  const netPnl = deals.reduce((s, d) => s + d.pnl, 0);
  const commission = deals.reduce((s, d) => s + d.commission, 0);
  // Комиссия пропорциональна объёму сделок (только вариативная, фиксированной нет).
  // Торговый объём не зависит от размера ставки, поэтому при ставке x итог =
  // gross - commission*(x/commissionPct), где gross = netPnl + commission.
  // Безубыток (итог = 0): x_be = commissionPct * gross / commission.
  const gross = netPnl + commission;
  let breakevenCommissionPct = null;
  if (commission > 0) {
    breakevenCommissionPct = (commissionPct * gross) / commission;
  } else if (gross > 0) {
    breakevenCommissionPct = commissionPct + 1; // нет комиссии в тесте — приравниваем к текущей+? (ориентир)
  } else if (gross < 0) {
    breakevenCommissionPct = 0; // убыточна даже при нулевой комиссии
  } else {
    breakevenCommissionPct = commissionPct;
  }
  const wins = deals.filter((d) => d.pnl > 0);
  const losses = deals.filter((d) => d.pnl < 0);
  const sumWin = wins.reduce((s, d) => s + d.pnl, 0);
  const sumLoss = losses.reduce((s, d) => s + d.pnl, 0);
  let profitFactor = 0;
  if (sumWin > 0 && sumLoss < 0) {
    profitFactor = Math.abs(sumWin / sumLoss);
  } else if (sumWin > 0 && sumLoss === 0) {
    profitFactor = 0;
  }
  const payOffRatio =
    wins.length > 0 && losses.length > 0
      ? Math.abs(sumWin / wins.length) / Math.abs(sumLoss / losses.length)
      : 0;

  const holds = deals.map((d) => d.holdMs).filter((x) => x != null);
  const avgHold =
    holds.length > 0 ? holds.reduce((a, b) => a + b, 0) / holds.length : null;

  const dd = withMaxDrawdown
    ? maxDrawdownPct(deals, bal > 0 ? bal : 1)
    : { pct: 0, abs: 0 };
  const recovery = withMaxDrawdown && dd.abs > 0 ? netPnl / dd.abs : 0;

  return {
    netPnl,
    netPnlPct: bal > 0 ? (netPnl / bal) * 100 : 0,
    dealCount: deals.length,
    avgHoldLabel: fmtHold(avgHold),
    sharpe: sharpeRatio(deals, bal > 0 ? bal : 1, baseAnnualRatePct),
    profitFactor: Number.isFinite(profitFactor) ? profitFactor : 0,
    recovery,
    avgPnl: deals.length ? netPnl / deals.length : 0,
    winCount: wins.length,
    winPct: deals.length ? (wins.length / deals.length) * 100 : 0,
    avgWin: wins.length ? sumWin / wins.length : 0,
    maxWinStreak: maxStreak(deals, true),
    lossCount: losses.length,
    lossPct: deals.length ? (losses.length / deals.length) * 100 : 0,
    avgLoss: losses.length ? sumLoss / losses.length : 0,
    maxLossStreak: maxStreak(deals, false),
    maxDrawdownPct: withMaxDrawdown ? dd.pct : null,
    commission,
    breakevenCommissionPct,
    payOffRatio,
  };
}

function equitySparklineSvg(deals) {
  if (deals.length < 2) {
    return `<div class="empty-chart">Недостаточно точек для графика эквити</div>`;
  }
  let cum = 0;
  const values = deals.map((d) => {
    cum += d.pnl;
    return cum;
  });
  const w = 720;
  const h = 160;
  const pad = 8;
  const min = Math.min(...values, 0);
  const max = Math.max(...values, 0);
  const span = max - min || 1;
  const coords = values.map((v, i) => {
    const x = pad + (i / (values.length - 1)) * (w - pad * 2);
    const y = pad + (1 - (v - min) / span) * (h - pad * 2);
    return `${x.toFixed(1)},${y.toFixed(1)}`;
  });
  const zeroY = pad + (1 - (0 - min) / span) * (h - pad * 2);
  const last = values[values.length - 1];
  const stroke = last >= 0 ? '#16a34a' : '#dc2626';
  return `<svg viewBox="0 0 ${w} ${h}" width="100%" height="${h}" role="img" aria-label="Equity">
  <line x1="${pad}" y1="${zeroY.toFixed(1)}" x2="${w - pad}" y2="${zeroY.toFixed(1)}" stroke="#cbd5e1" stroke-dasharray="4 4"/>
  <polyline fill="none" stroke="${stroke}" stroke-width="2.5" points="${coords.join(' ')}"/>
</svg>`;
}

/**
 * #1062: счётчики открытий/закрытий по 5-минутным бакетам часа (0..23).
 * Статистика отчёта исключает shadow и paper-ветки OPT — здесь то же правило.
 */
const HOURLY_BUCKETS = 24 * 12;

function hourlyOpenCloseCounts(trades) {
  const open = new Array(HOURLY_BUCKETS).fill(0);
  const close = new Array(HOURLY_BUCKETS).fill(0);
  const closeProfit = new Array(HOURLY_BUCKETS).fill(0);
  const closeLoss = new Array(HOURLY_BUCKETS).fill(0);
  let matched = 0;
  for (const t of trades || []) {
    if (!t || t.is_shadow || (t.opt_lane && String(t.opt_lane) !== '')) continue;
    if (t.status !== 'filled' && t.status !== 'submitted') continue;
    const side = String(t.side_name || '').toLowerCase();
    const isOpen = side === 'open';
    const isClose = side === 'close';
    if (!isOpen && !isClose) continue;
    const dt = String(t.bar_dt || t.executed_at || '');
    const m = dt.match(/(\d{2}):(\d{2})/);
    if (!m) continue;
    const hour = Number(m[1]);
    const minute = Number(m[2]);
    if (hour > 23 || minute > 59) continue;
    const idx = hour * 12 + Math.floor(minute / 5);
    if (isOpen) {
      open[idx] += 1;
    } else {
      close[idx] += 1;
      const pnl = Number(t.financial_result);
      if (Number.isFinite(pnl)) {
        if (pnl > 0) closeProfit[idx] += 1;
        else if (pnl < 0) closeLoss[idx] += 1;
      }
    }
    matched += 1;
  }
  return { open, close, closeProfit, closeLoss, matched };
}

/** Стек из 4 графиков по часам (5-минутные корзины): открытия, закрытия, закрытия в прибыль, закрытия в убыток.
 *  Одинаковая геометрия/оси/масштаб Y для синхронного сравнения по времени. */
function hourlyOpenCloseSvg(trades) {
  const { open, close, closeProfit, closeLoss, matched } = hourlyOpenCloseCounts(trades);
  if (matched === 0) {
    return '<div class="empty-chart">Нет сделок открытия/закрытия для графика по часам</div>';
  }
  const w = 720;
  const h = 170;
  const left = 42;
  const right = 12;
  const top = 12;
  const bottom = 28;
  const maxY = Math.max(1, ...open, ...close, ...closeProfit, ...closeLoss);
  const X = (i) => left + (i / HOURLY_BUCKETS) * (w - left - right);
  const Y = (v) => top + (1 - v / maxY) * (h - top - bottom);
  const ticks = [...new Set([0, Math.round(maxY / 2), maxY])].sort((a, b) => a - b);

  const one = (values, label, color, aria) => {
    const parts = [];
    parts.push(`<div style="margin:10px 0 2px;font-size:12px;font-weight:600;color:#334155">${esc(label)}</div>`);
    parts.push(`<svg viewBox="0 0 ${w} ${h}" width="100%" height="${h}" role="img" aria-label="${esc(aria)}">`);
    for (const t of ticks) {
      const gy = Y(t);
      parts.push(`<line x1="${left}" y1="${gy.toFixed(1)}" x2="${w - right}" y2="${gy.toFixed(1)}" stroke="#e2e8f0"/>`);
      parts.push(`<text x="${left - 6}" y="${(gy + 3).toFixed(1)}" text-anchor="end" font-size="9" fill="#64748b">${t}</text>`);
    }
    for (let hour = 0; hour <= 24; hour += 1) {
      const gx = X(hour * 12);
      parts.push(`<line x1="${gx.toFixed(1)}" y1="${top}" x2="${gx.toFixed(1)}" y2="${h - bottom}" stroke="#e2e8f0"/>`);
      parts.push(`<text x="${gx.toFixed(1)}" y="${h - bottom + 13}" text-anchor="middle" font-size="9" fill="#64748b">${hour}</text>`);
    }
    const pts = [];
    for (let i = 0; i < HOURLY_BUCKETS; i += 1) {
      const y = Y(values[i]).toFixed(1);
      pts.push(`${X(i).toFixed(1)},${y}`);
      pts.push(`${X(i + 1).toFixed(1)},${y}`);
    }
    parts.push(`<polyline fill="none" stroke="${color}" stroke-width="2" points="${pts.join(' ')}"/>`);
    parts.push('</svg>');
    return parts.join('\n');
  };

  const out = ['<div class="hourly-charts-stack">'];
  out.push(one(open, 'Открытия', '#16a34a', 'Открытия по часам'));
  out.push(one(close, 'Закрытия (все)', '#2563eb', 'Закрытия по часам'));
  out.push(one(closeProfit, 'Закрытия в прибыль', '#15803d', 'Закрытия в прибыль по часам'));
  out.push(one(closeLoss, 'Закрытия в убыток', '#dc2626', 'Закрытия в убыток по часам'));
  out.push('<div class="muted" style="font-size:11px;margin-top:4px">Ось X: часы 0–24, шаг 5 минут. Одинаковый масштаб по Y для всех графиков.</div>');
  out.push('</div>');
  return out.join('\n');
}


function formatParamMap(params) {
  if (!params || typeof params !== 'object') return '—';
  const keys = Object.keys(params).sort();
  if (!keys.length) return '—';
  return keys.map((k) => `${k}=${params[k]}`).join(', ');
}

function formatOptSpecs(specs) {
  if (!specs || typeof specs !== 'object') return '';
  const keys = Object.keys(specs).sort();
  if (!keys.length) return '';
  return keys
    .map((k) => {
      const s = specs[k] || {};
      const pct = s.pct != null ? `±${s.pct}%` : '';
      const base = s.base != null ? String(s.base) : '?';
      return `${k}=${base}${pct ? ` (${pct})` : ''}`;
    })
    .join(', ');
}

function formatParamChange(ev) {
  if (ev.event_kind === 'promote' && ev.params_prev && ev.params) {
    const keys = new Set([
      ...Object.keys(ev.params_prev),
      ...Object.keys(ev.params),
    ]);
    const parts = [];
    for (const k of [...keys].sort()) {
      const a = ev.params_prev[k];
      const b = ev.params[k];
      if (a != null && b != null && String(a) !== String(b)) {
        parts.push(`${k}: ${a} → ${b}`);
      } else if (b != null) {
        parts.push(`${k}=${b}`);
      }
    }
    return parts.length ? parts.join(', ') : formatParamMap(ev.params);
  }
  const optLine = formatOptSpecs(ev.opt_specs);
  const baseLine = formatParamMap(ev.params);
  if (optLine && baseLine && optLine !== baseLine) {
    return `${baseLine}; OPT: ${optLine}`;
  }
  return optLine || baseLine;
}

function paramHistorySectionHtml(history) {
  const list = Array.isArray(history) ? history : [];
  const rows = list.map((ev) => {
    const when = ev.bar_dt || ev.created_at || '—';
    const kind =
      ev.event_kind === 'promote'
        ? 'Promote'
        : ev.event_kind === 'snapshot'
          ? 'Снимок'
          : String(ev.event_kind || '—');
    const fin =
      ev.event_kind === 'promote' &&
      (ev.winner_finres != null || ev.champion_finres != null)
        ? `${fmtNum(num(ev.winner_finres), 2)} > ${fmtNum(num(ev.champion_finres), 2)}`
        : '—';
    const formulas = Array.isArray(ev.formulas)
      ? ev.formulas
          .map((f) => (f?.formula ? esc(String(f.formula)) : ''))
          .filter(Boolean)
          .slice(0, 4)
          .join('<br/>')
      : '';
    return `<tr>
      <td class="num">${esc(String(when).slice(0, 19).replace('T', ' '))}</td>
      <td>${esc(kind)}</td>
      <td>${esc(ev.lane || '—')}</td>
      <td>${esc(formatParamChange(ev))}</td>
      <td class="num">${esc(fin)}</td>
    </tr>${
      formulas
        ? `<tr class="formula-row"><td colspan="5" class="muted formulas">${formulas}</td></tr>`
        : ''
    }`;
  });

  if (!rows.length) {
    return `<section>
      <h2>Параметры сигналов / OPT</h2>
      <p class="muted">История OPT не зафиксирована. Текущие сигналы, стопы и все параметры логики — в блоке «Логика: параметры, сигналы и стопы» выше.</p>
    </section>`;
  }

  const note = list.some((h) => h.event_kind === 'promote')
    ? 'История смен баз OPT (promote) и снимки.'
    : 'Оптимизации не было — показан снимок текущих параметров формул.';

  return `<section>
      <h2>Параметры сигналов / OPT</h2>
      <p class="muted" style="margin:0 0 0.6rem">${esc(note)}</p>
      <table class="deals param-hist">
        <thead>
          <tr>
            <th>Время</th><th>Событие</th><th>Ветка</th><th>Параметры</th><th>FinRes</th>
          </tr>
        </thead>
        <tbody>${rows.join('')}</tbody>
      </table>
    </section>`;
}

function buildBacktestReportModel(logic, trades, opts = {}) {
  // Старт бэктеста — test_initial_balance (если задан >0), иначе initial_balance, иначе 1_000_000.
  const testStart = num(logic.test_initial_balance, 0);
  const liveStart = num(logic.initial_balance, 0);
  const initial =
    testStart > 0 ? testStart : liveStart > 0 ? liveStart : 1_000_000;
  const rate = num(logic.base_annual_rate_pct, 7);
  const deals = collectClosedDeals(trades, opts.tradeLots);
  const allDeals = filterSide(deals, 'all');
  const longDeals = filterSide(deals, 'long');
  const shortDeals = filterSide(deals, 'short');
  const sortedByPnl = [...allDeals].sort((a, b) => b.pnl - a.pnl);
  const dateFrom = asDateOnly(opts.backtestRun?.date_from) || '';
  const dateTo =
    asDateOnly(opts.backtestRun?.current_bar_dt) ||
    asDateOnly(opts.backtestRun?.date_to) ||
    '';
  const periodLabel =
    formatDateRangeLabel(
      opts.backtestRun?.date_from,
      opts.backtestRun?.current_bar_dt || opts.backtestRun?.date_to
    ) || '—';

  return {
    generatedAt: new Date().toLocaleString('ru-RU'),
    logicName: logic.name || `Логика #${logic.id}`,
    logicId: Number(logic.id),
    periodLabel,
    dateFrom,
    dateTo,
    runStatus: opts.backtestRun?.status ?? null,
    progressPct:
      opts.backtestRun?.progress_pct != null
        ? num(opts.backtestRun.progress_pct)
        : null,
    params: {
      timeframe: logic.timeframe_label || String(logic.timeframe || ''),
      positionSizePct: num(logic.position_size_pct),
      maxOpenPositions: num(logic.max_open_positions),
      initialBalance: initial,
      commissionPct: num(logic.commission_pct),
      costMethod: logic.cost_method || 'FIFO',
      baseAnnualRatePct: rate,
      inversion: !!logic.inversion,
      cashFundCode: String(logic.cash_fund_code || '').trim() || '—',
      accountType: logic.account_type || '—',
      accountName: logic.account_name || logic.account_code || '—',
    },
    paramHistory: Array.isArray(opts.paramHistory) ? opts.paramHistory : [],
    paperCharts: Array.isArray(opts.paperCharts) ? opts.paperCharts : [],
    // #1028: конфигурация логики — сигналы, стопы и все параметры/галочки.
    signals: Array.isArray(opts.signals) ? opts.signals : [],
    stops: Array.isArray(opts.stops) ? opts.stops : [],
    flags:
      opts.paramsMap && typeof opts.paramsMap === 'object' ? opts.paramsMap : {},
    all: computeSideStats(allDeals, initial, rate, true, num(logic.commission_pct)),
    long: computeSideStats(longDeals, initial, rate, false, num(logic.commission_pct)),
    short: computeSideStats(shortDeals, initial, rate, false, num(logic.commission_pct)),
    equitySvg: equitySparklineSvg(allDeals),
    hourlyOpenCloseSvg: hourlyOpenCloseSvg(trades),
    hourlyExecDelaySvg: hourlyExecDelaySvg(trades),
    weekdayChartsSvg: weekdayChartsSvg(trades, opts.tradeLots),
    closeReasonOutcomeHtml: closeReasonOutcomeHtml(trades),
    avgExecDelaySec: averageExecDelaySec(trades),
    topWins: sortedByPnl.filter((d) => d.pnl > 0).slice(0, 8),
    topLosses: sortedByPnl.filter((d) => d.pnl < 0).slice(-8).reverse(),
    dealCount: allDeals.length,
    allTrades: buildReportTradeLedger(trades, opts.tradeLots),
  };
}

/** #1028: подписи конфигурации логики для отчёта. */
function signalKindRu(kind) {
  return String(kind) === 'counter' ? 'контртренд' : 'тренд';
}

function signalEventRu(event) {
  return String(event) === 'close' ? 'Закрытие' : 'Открытие';
}

function positionSideRu(side) {
  return String(side) === 'short' ? 'Short' : 'Long';
}

function signalActsOnRu(value) {
  switch (String(value || 'security')) {
    case 'base_asset':
      return 'База';
    case 'contango':
      return 'Ряд (фьючерс − база)';
    case 'portfolio':
      return 'Портфель';
    default:
      return 'Бумага';
  }
}

function stopRuleRu(rule) {
  return String(rule) === 'take_profit' ? 'Тейк-профит' : 'Стоп-лосс';
}

function stopScopeRu(scope) {
  switch (String(scope)) {
    case 'security':
      return 'по бумаге';
    case 'security_resume':
      return 'по бумаге и стороне (возобновление)';
    case 'security_inversion':
      return 'по бумаге и стороне (инверсия)';
    case 'portfolio':
      return 'по всему портфелю';
    case 'portfolio_resume':
      return 'по портфелю с обновлением';
    case 'portfolio_ltp_renew':
      return 'линейный TP по портфелю с возобновлением';
    case 'security_ltp_renew':
      return 'линейный TP (устаревший тип)';
    default:
      return String(scope || '—');
  }
}

function flagRu(value) {
  const s = String(value ?? '').trim();
  if (/^(true|1|yes|on|да)$/i.test(s)) return 'вкл';
  if (/^(false|0|no|off|нет)$/i.test(s)) return 'выкл';
  return s || '—';
}

/** #1028: блок «Логика: параметры, сигналы, стопы и галочки». */
function logicConfigSectionHtml(model) {
  const p = model.params || {};
  const rows = model.signals || [];
  const stops = model.stops || [];
  const flags = model.flags && typeof model.flags === 'object' ? model.flags : {};
  const flagKeys = Object.keys(flags).sort();

  const signalRows = rows.length
    ? rows
        .map(
          (s) => `<tr>
        <td>${esc(s.indicator_code || '—')}</td>
        <td>${esc(signalEventRu(s.position_event))}</td>
        <td>${esc(positionSideRu(s.position_side))}</td>
        <td>${esc(signalKindRu(s.signal_kind))}</td>
        <td>${esc(signalActsOnRu(s.signal_acts_on))}</td>
        <td class="formula"><code>${esc(s.formula || '')}</code></td>
        <td>${s.is_active ? 'вкл' : 'выкл'}</td>
      </tr>`
        )
        .join('')
    : '<tr><td colspan="7">Сигналы не найдены</td></tr>';

  const stopRows = stops.length
    ? stops
        .map(
          (s) => `<tr>
        <td>${esc(stopRuleRu(s.rule_kind))}</td>
        <td>${esc(stopScopeRu(s.scope_type))}</td>
        <td class="num">${esc(fmtNum(s.value, 4))} ${esc(
          s.value_unit === 'atr' ? 'ATR' : '%'
        )}</td>
        <td>${s.is_active ? 'вкл' : 'выкл'}</td>
      </tr>`
        )
        .join('')
    : '<tr><td colspan="4">Стопы и тейк-профиты не заданы</td></tr>';

  const flagRows = flagKeys.length
    ? flagKeys
        .map(
          (k) => `<div><dt>${esc(k)}</dt><dd>${esc(flagRu(flags[k]))}</dd></div>`
        )
        .join('')
    : '<div><dt>—</dt><dd>—</dd></div>';

  return `<section>
      <h2>Логика: параметры, сигналы и стопы</h2>
      <dl class="params">
        <div><dt>Название</dt><dd>${esc(model.logicName)}</dd></div>
        <div><dt>ID</dt><dd>#${esc(String(model.logicId))}</dd></div>
        <div><dt>Счёт</dt><dd>${esc(p.accountName || '—')} (${esc(p.accountType || '—')})</dd></div>
        <div><dt>Таймфрейм</dt><dd>${esc(p.timeframe || '—')}</dd></div>
        <div><dt>% позиции</dt><dd>${esc(fmtNum(p.positionSizePct, 2))}</dd></div>
        <div><dt>Макс. позиций</dt><dd>${esc(fmtNum(p.maxOpenPositions, 0))}</dd></div>
        <div><dt>Нач. баланс</dt><dd>${esc(fmtMoney(p.initialBalance))}</dd></div>
        <div><dt>Комиссия %</dt><dd>${esc(fmtNum(p.commissionPct, 4))}</dd></div>
        <div><dt>Учёт</dt><dd>${esc(p.costMethod || '—')}</dd></div>
        <div><dt>Баз. ставка %</dt><dd>${esc(fmtNum(p.baseAnnualRatePct, 2))}</dd></div>
        <div><dt>Инверсия</dt><dd>${p.inversion ? 'вкл' : 'выкл'}</dd></div>
        <div><dt>Ден. фонд</dt><dd>${esc(p.cashFundCode || '—')}</dd></div>
      </dl>
      <h3>Сигналы</h3>
      <table class="deals">
        <thead><tr><th>Индикатор</th><th>Событие</th><th>Сторона</th><th>Тип</th><th>Действие</th><th>Формула</th><th>Вкл</th></tr></thead>
        <tbody>${signalRows}</tbody>
      </table>
      <h3>Стопы и тейк-профиты</h3>
      <table class="deals">
        <thead><tr><th>Правило</th><th>Область</th><th>Значение</th><th>Вкл</th></tr></thead>
        <tbody>${stopRows}</tbody>
      </table>
      <h3>Все параметры и галочки</h3>
      <dl class="params">${flagRows}</dl>
    </section>`;
}


function cellMoney(v) {
  const cls = v > 0 ? 'pos' : v < 0 ? 'neg' : '';
  return `<td class="num ${cls}">${esc(fmtMoney(v))}</td>`;
}

function cellPct(v) {
  if (v == null || !Number.isFinite(v)) return `<td class="num muted">—</td>`;
  const cls = v > 0 ? 'pos' : v < 0 ? 'neg' : '';
  return `<td class="num ${cls}">${esc(fmtPct(v))}</td>`;
}

function cellNum(v, digits = 2) {
  return `<td class="num">${esc(fmtNum(v, digits))}</td>`;
}

function cellText(v) {
  return `<td class="num">${esc(v)}</td>`;
}

function cellBreakeven(v, commissionPct) {
  if (v == null || !Number.isFinite(v)) return `<td class="num muted">—</td>`;
  if (v !== 0 && (v < -0.0001 || commissionPct <= 0)) {
    // Убыточна даже при нулевой (или текущей) комиссии.
    const cls = v >= 0 ? 'pos' : 'neg';
    return `<td class="num ${cls}" title="Логика убыточна даже при комиссии 0%">${esc(fmtNum(v, 4))}%</td>`;
  }
  const cls = v > commissionPct ? 'pos' : v < commissionPct ? 'neg' : '';
  return `<td class="num ${cls}" title="Комиссия, при которой финансовый результат = 0%">${esc(fmtNum(v, 4))}%</td>`;
}

/** Верхняя карточка «Комиссия − безубыток» (безубыточная комиссия в %). */
function breakevenCardHtml(a, commissionPct) {
  const v = a.breakevenCommissionPct;
  let val, cls;
  if (v == null || !Number.isFinite(v)) {
    val = '—';
    cls = '';
  } else if (v !== 0 && (v < -0.0001 || commissionPct <= 0)) {
    val = 'убыточна даже при 0%';
    cls = 'neg';
  } else {
    val = `${fmtNum(v, 4)}%`;
    cls = v > commissionPct ? 'pos' : v < commissionPct ? 'neg' : '';
  }
  return `<div class="card" title="Минимальная комиссия, при которой финансовый результат = 0. При комиссии выше — тест уходит в минус."><div class="lbl">Комиссия − безубыток</div><div class="val ${cls}">${esc(val)}</div></div>`;
}

function metricRow(label, all, long, short) {
  return `<tr><th scope="row">${esc(label)}</th>${all}${long}${short}</tr>`;
}

/** Простая аннуализация % на календарные дни периода теста; null при невалидном окне. */
function annualizedPct(returnPct, dateFrom, dateTo) {
  const r = Number(returnPct);
  if (!Number.isFinite(r) || !dateFrom || !dateTo) return null;
  const fromMs = Date.parse(`${dateFrom}T00:00:00Z`);
  const toMs = Date.parse(`${dateTo}T00:00:00Z`);
  if (!Number.isFinite(fromMs) || !Number.isFinite(toMs) || toMs < fromMs) {
    return null;
  }
  const days = Math.max(1, Math.round((toMs - fromMs) / 86400000) + 1);
  return r * (365 / days);
}

/** % годовых: простая аннуализация общего П\\У % на календарные дни периода. */
function annualPctCardHtml(returnPct, dateFrom, dateTo) {
  const annual = annualizedPct(returnPct, dateFrom, dateTo);
  if (annual == null) {
    return `<div class="card" title="% годовых (простая аннуализация за период теста)"><div class="lbl">% годовых</div><div class="val muted">—</div></div>`;
  }
  const cls = annual >= 0 ? 'pos' : 'neg';
  return `<div class="card" title="П\\У за весь период, приведённый к % годовых (простая аннуализация: return% × 365/дни периода)"><div class="lbl">% годовых</div><div class="val ${cls}">${esc(
    fmtPct(annual)
  )}</div></div>`;
}

/** #1080: подпись операции, как в клиентском shared/logic-trade.ts. */
function tradeOperationLabel(t) {
  const opening = t.side_name === 'Open';
  if (t.action_name === 'Long') return opening ? 'Покупка' : 'Продажа';
  return opening ? 'Продажа (шорт)' : 'Покупка (закрытие шорта)';
}

/** #1080: реестр всех сделок, включая отказы, тень и OPT, в хронологическом порядке. */
function buildReportTradeLedger(trades, tradeLots) {
  return (Array.isArray(trades) ? trades : [])
    .map((t) => {
      const id = Number(t.id) || 0;
      const lots =
        t.side_name === 'Close'
          ? [...(tradeLots?.get(id) ?? [])].sort(
              (a, b) => Number(a.id) - Number(b.id)
            )
          : [];
      const quantity = num(t.quantity);
      const price = num(t.price);
      const finResult =
        t.financial_result != null && Number.isFinite(Number(t.financial_result))
          ? Number(t.financial_result)
          : null;
      return {
        id,
        time: String(t.bar_dt || t.executed_at || t.created_at || ''),
        executedAt: t.executed_at ? String(t.executed_at) : null,
        execDelaySec: tradeExecDelaySec(t),
        security: t.security_prefix || t.security_name || `#${t.security_id}`,
        side: String(t.side_name || ''),
        action: t.action_name === 'Short' ? 'Short' : 'Long',
        operation: tradeOperationLabel(t),
        quantity,
        price,
        amount: quantity * price,
        commission: num(t.commission),
        financialResult: finResult,
        status: String(t.status || ''),
        reason: t.trade_reason ?? null,
        note: t.note ?? null,
        signalKind: t.signal_kind ?? null,
        signalFormula: t.signal_formula ?? null,
        timeframe: t.timeframe_tf ?? null,
        remainingQty: t.remaining_qty != null ? num(t.remaining_qty) : null,
        brokerOrderId: t.broker_order_id ?? null,
        shadow: !!t.is_shadow,
        optLane: t.opt_lane || null,
        lots,
      };
    })
    .sort((a, b) => a.time.localeCompare(b.time) || a.id - b.id);
}

function tradeDt(value) {
  const s = String(value ?? '').replace('T', ' ');
  return s ? s.slice(0, 19) : '—';
}

function allTradesSectionHtml(rows) {
  const head = `<thead><tr>
    <th>#</th><th>Время</th><th>Бумага</th><th>Операция</th><th>Кол-во</th>
    <th>Цена</th><th>Сумма</th><th>Комиссия</th><th>П\\У</th><th>Задержка</th>
    <th>Причина</th><th>Статус</th><th>Сигнал / примечание</th>
  </tr></thead>`;
  if (!rows.length) {
    return `<section>
      <h2>Все сделки</h2>
      <div class="trades-all-wrap"><table class="trades-all">${head}<tbody>
        <tr><td colspan="13" class="muted">Нет сделок</td></tr>
      </tbody></table></div>
    </section>`;
  }
  const body = rows
    .map((r) => {
      const flags = [];
      if (r.shadow) flags.push('shadow');
      if (r.optLane) flags.push(`OPT:${r.optLane}`);
      if (r.side === 'Open' && r.remainingQty != null) {
        flags.push(`ост. ${fmtNum(r.remainingQty, 2)}`);
      }
      const meta = [r.timeframe, r.signalKind, r.signalFormula, r.note]
        .filter((x) => x != null && String(x).trim() !== '')
        .map((x) => String(x).trim())
        .concat(flags);
      const pnlCls =
        r.financialResult == null ? 'muted' : r.financialResult >= 0 ? 'pos' : 'neg';
      const main = `<tr class="tr-main${r.side === 'Close' ? ' tr-close' : ''}">
        <td class="num">${esc(String(r.id))}</td>
        <td class="num" title="Исполнено: ${esc(tradeDt(r.executedAt))}">${esc(
          tradeDt(r.time)
        )}${r.executedAt && String(r.executedAt) !== r.time ? `<span class="muted"> / исп. ${esc(tradeDt(r.executedAt))}</span>` : ''}</td>
        <td>${esc(r.security)}</td>
        <td title="${esc(r.operation)}">${esc(r.side)} · ${esc(r.action)}</td>
        <td class="num">${esc(fmtNum(r.quantity, 4))}</td>
        <td class="num">${esc(fmtNum(r.price, 4))}</td>
        <td class="num">${esc(fmtMoney(r.amount))}</td>
        <td class="num">${esc(fmtMoney(r.commission))}</td>
        <td class="num ${pnlCls}">${
          r.financialResult != null ? esc(fmtMoney(r.financialResult)) : '—'
        }</td>
        <td class="num ${r.execDelaySec != null && r.execDelaySec > EXEC_DELAY_ALERT_SEC ? 'neg' : ''}" title="От закрытия сигнального бара">${
          r.execDelaySec != null ? `${esc(fmtNum(r.execDelaySec, 1))} с` : '—'
        }</td>
        <td>${esc(r.reason || '—')}</td>
        <td>${esc(r.status || '—')}${
          r.brokerOrderId ? ` · ${esc(r.brokerOrderId)}` : ''
        }</td>
        <td class="muted">${esc(meta.join(' · ') || '—')}</td>
      </tr>`;
      const lots = r.lots
        .map((lot) => {
          const openComm = num(lot.open_commission);
          const closeComm = num(lot.close_commission);
          const fin = num(lot.financial_result);
          return `<tr class="tr-lot">
            <td class="num">↳ ${esc(String(lot.id))}</td>
            <td class="num">${esc(tradeDt(lot.open_executed_at || lot.open_bar_dt))}</td>
            <td>лот ${esc(lot.action_name || r.action)} · ${esc(
              lot.cost_method || 'FIFO'
            )}</td>
            <td class="num">откр. #${esc(String(lot.open_trade_id ?? '—'))}</td>
            <td class="num">${esc(fmtNum(num(lot.quantity), 4))}</td>
            <td class="num">${esc(fmtNum(num(lot.open_price), 4))} → ${esc(
              fmtNum(num(lot.close_price), 4)
            )}</td>
            <td class="num">${esc(
              fmtMoney(num(lot.open_amount) + num(lot.close_amount))
            )}</td>
            <td class="num">${esc(fmtMoney(openComm + closeComm))}</td>
            <td class="num ${fin >= 0 ? 'pos' : 'neg'}">${esc(fmtMoney(fin))}</td>
            <td colspan="4" class="muted">комиссия открытия ${esc(
              fmtMoney(openComm)
            )} + закрытия ${esc(fmtMoney(closeComm))}; закрытие ${esc(
              tradeDt(lot.close_executed_at)
            )}</td>
          </tr>`;
        })
        .join('');
      return main + lots;
    })
    .join('');
  return `<section>
    <h2>Все сделки (${rows.length})</h2>
    <div class="trades-all-wrap"><table class="trades-all">${head}<tbody>${body}</tbody></table></div>
    <p class="paper-hint">Хронология всех строк таблицы сделок: открытия, закрытия и отклонённые заявки. У закрытий раскрыты пакеты лотов с комиссиями открытия и закрытия.</p>
  </section>`;
}

function dealRows(deals) {
  if (deals.length === 0) {
    return `<tr><td colspan="6" class="muted">Нет сделок</td></tr>`;
  }
  return deals
    .map(
      (d) => `<tr>
      <td>${esc(d.securityPrefix || d.securityName)}</td>
      <td>${esc(d.action)}</td>
      <td class="num">${esc(String(d.closeDt).slice(0, 19).replace('T', ' '))}</td>
      <td class="num">${esc(fmtNum(d.quantity, 0))}</td>
      <td class="num ${d.pnl >= 0 ? 'pos' : 'neg'}">${esc(fmtMoney(d.pnl))}</td>
      <td class="num">${esc(fmtHold(d.holdMs))}</td>
    </tr>`
    )
    .join('');
}

function renderBacktestReportHtml(model) {
  const a = model.all;
  const l = model.long;
  const s = model.short;
  const pf = (x) => (x.profitFactor > 0 ? fmtNum(x.profitFactor, 3) : '—');

  const rows = [
    metricRow('Чистый П\\У', cellMoney(a.netPnl), cellMoney(l.netPnl), cellMoney(s.netPnl)),
    metricRow('Чистый П\\У %', cellPct(a.netPnlPct), cellPct(l.netPnlPct), cellPct(s.netPnlPct)),
    metricRow(
      '% годовых',
      cellPct(annualizedPct(a.netPnlPct, model.dateFrom, model.dateTo)),
      cellPct(annualizedPct(l.netPnlPct, model.dateFrom, model.dateTo)),
      cellPct(annualizedPct(s.netPnlPct, model.dateFrom, model.dateTo))
    ),
    metricRow(
      'Количество сделок',
      cellNum(a.dealCount, 0),
      cellNum(l.dealCount, 0),
      cellNum(s.dealCount, 0)
    ),
    metricRow(
      'Среднее время удержания',
      cellText(a.avgHoldLabel),
      cellText(l.avgHoldLabel),
      cellText(s.avgHoldLabel)
    ),
    metricRow('Sharpe ratio', cellNum(a.sharpe, 3), cellNum(l.sharpe, 3), cellNum(s.sharpe, 3)),
    metricRow('Profit Factor', cellText(pf(a)), cellText(pf(l)), cellText(pf(s))),
    metricRow('Recovery', cellNum(a.recovery, 3), cellText('—'), cellText('—')),
    metricRow(
      'Pay Off Ratio',
      cellNum(a.payOffRatio, 3),
      cellNum(l.payOffRatio, 3),
      cellNum(s.payOffRatio, 3)
    ),
    `<tr class="sep"><td colspan="4"></td></tr>`,
    metricRow('Сред. П\\У на сделку', cellMoney(a.avgPnl), cellMoney(l.avgPnl), cellMoney(s.avgPnl)),
    `<tr class="sep"><td colspan="4"></td></tr>`,
    metricRow(
      'Прибыльных сделок',
      cellNum(a.winCount, 0),
      cellNum(l.winCount, 0),
      cellNum(s.winCount, 0)
    ),
    metricRow('Прибыльных %', cellPct(a.winPct), cellPct(l.winPct), cellPct(s.winPct)),
    metricRow('Сред. прибыль', cellMoney(a.avgWin), cellMoney(l.avgWin), cellMoney(s.avgWin)),
    metricRow(
      'Максимум подряд (прибыль)',
      cellNum(a.maxWinStreak, 0),
      cellNum(l.maxWinStreak, 0),
      cellNum(s.maxWinStreak, 0)
    ),
    `<tr class="sep"><td colspan="4"></td></tr>`,
    metricRow(
      'Убыточных сделок',
      cellNum(a.lossCount, 0),
      cellNum(l.lossCount, 0),
      cellNum(s.lossCount, 0)
    ),
    metricRow('Убыточных %', cellPct(a.lossPct), cellPct(l.lossPct), cellPct(s.lossPct)),
    metricRow('Сред. убыток', cellMoney(a.avgLoss), cellMoney(l.avgLoss), cellMoney(s.avgLoss)),
    metricRow(
      'Максимум подряд (убыток)',
      cellNum(a.maxLossStreak, 0),
      cellNum(l.maxLossStreak, 0),
      cellNum(s.maxLossStreak, 0)
    ),
    `<tr class="sep"><td colspan="4"></td></tr>`,
    metricRow(
      'Макс просадка % капитал',
      cellPct(a.maxDrawdownPct),
      cellText('—'),
      cellText('—')
    ),
    metricRow(
      'Объём комиссии',
      cellMoney(a.commission),
      cellMoney(l.commission),
      cellMoney(s.commission)
    ),
    metricRow(
      'Комиссия − безубыток',
      cellBreakeven(a.breakevenCommissionPct, model.params.commissionPct),
      cellBreakeven(l.breakevenCommissionPct, model.params.commissionPct),
      cellBreakeven(s.breakevenCommissionPct, model.params.commissionPct)
    ),
  ].join('\n');

  const statusBit = model.runStatus
    ? `<span class="pill">${esc(model.runStatus)}${
        model.progressPct != null ? ` · ${Math.round(model.progressPct)}%` : ''
      }</span>`
    : '';
  const downloadName = buildBacktestReportDownloadName(model);
  const hasPapers = Array.isArray(model.paperCharts) && model.paperCharts.length > 0;
  const papersModule = require('./backtest-report-papers-ui');
  const periodTitle =
    model.periodLabel && model.periodLabel !== '—'
      ? ` — ${model.periodLabel}`
      : '';

  return `<!DOCTYPE html>
<html lang="ru" data-download-name="${esc(downloadName)}">
<head>
  <meta charset="utf-8"/>
  <meta name="viewport" content="width=device-width, initial-scale=1"/>
  <title>Отчёт теста — ${esc(model.logicName)}${esc(periodTitle)}</title>
  <style>
    :root { --ink:#0f172a; --muted:#64748b; --line:#e2e8f0; --panel:#fff; --bg:#f1f5f9; --pos:#15803d; --neg:#b91c1c; }
    * { box-sizing: border-box; }
    body { margin:0; font-family:"Segoe UI","IBM Plex Sans",system-ui,sans-serif; color:var(--ink); background:var(--bg); line-height:1.45; }
    .hero { background:linear-gradient(135deg,#0f172a 0%,#134e4a 55%,#0f766e 100%); color:#f8fafc; padding:1.75rem 2rem 1.5rem; }
    .hero-top { display:flex; flex-wrap:wrap; align-items:flex-start; justify-content:space-between; gap:.75rem 1rem; }
    .hero h1 { margin:0 0 .35rem; font-size:1.55rem; font-weight:700; }
    .hero .sub { color:#cbd5e1; font-size:.92rem; }
    .pill { display:inline-block; margin-left:.5rem; padding:.15rem .55rem; border-radius:999px; background:rgba(255,255,255,.12); font-size:.78rem; }
    .wrap { width:100%; max-width:none; margin:0; padding:1.25rem 1.25rem 2.5rem; }
    .cards { display:grid; grid-template-columns:repeat(auto-fit,minmax(140px,1fr)); gap:.75rem; margin:1rem 0 1.25rem; }
    .card { background:var(--panel); border:1px solid var(--line); border-radius:12px; padding:.85rem 1rem; box-shadow:0 8px 24px rgba(15,23,42,.06); }
    .card .lbl { font-size:.72rem; text-transform:uppercase; letter-spacing:.04em; color:var(--muted); }
    .card .val { font-size:1.25rem; font-weight:700; margin-top:.25rem; font-variant-numeric:tabular-nums; }
    .card .val.pos { color:var(--pos); } .card .val.neg { color:var(--neg); }
    .card .delay-warning { display:block; margin-top:.3rem; font-size:.68rem; line-height:1.25; font-weight:700; color:var(--neg); }
    section { background:var(--panel); border:1px solid var(--line); border-radius:12px; padding:1rem 1.15rem 1.15rem; margin-bottom:1rem; }
    section h2 { margin:0 0 .75rem; font-size:1rem; font-weight:700; }
    .params { display:grid; grid-template-columns:repeat(auto-fit,minmax(180px,1fr)); gap:.55rem 1rem; font-size:.88rem; }
    .params dt { color:var(--muted); font-size:.75rem; } .params dd { margin:.1rem 0 0; font-weight:600; }
    table.stats { width:100%; border-collapse:collapse; font-size:.88rem; }
    table.stats th, table.stats td { padding:.4rem .55rem; border-bottom:1px solid var(--line); text-align:left; }
    table.stats thead th { background:#f8fafc; font-size:.75rem; text-transform:uppercase; letter-spacing:.03em; color:var(--muted); }
    table.stats th[scope="row"] { font-weight:500; color:#334155; width:40%; }
    table.stats td.num { text-align:right; font-variant-numeric:tabular-nums; }
    table.stats .pos { color:var(--pos); font-weight:600; } table.stats .neg { color:var(--neg); font-weight:600; }
    table.stats .muted { color:var(--muted); } table.stats tr.sep td { border:0; height:.55rem; }
    .chart { background:#f8fafc; border-radius:8px; padding:.5rem; border:1px solid var(--line); }
    .empty-chart { color:var(--muted); padding:2rem; text-align:center; }
    table.deals { width:100%; border-collapse:collapse; font-size:.82rem; }
    table.deals th, table.deals td { padding:.35rem .45rem; border-bottom:1px solid var(--line); }
    table.deals th { text-align:left; color:var(--muted); font-size:.72rem; text-transform:uppercase; }
    table.param-hist td.formulas { font-family:ui-monospace,Consolas,monospace; font-size:.72rem; word-break:break-all; }
    table.deals td.formula { font-family:ui-monospace,Consolas,monospace; font-size:.72rem; word-break:break-all; max-width:380px; }
    .trades-all-wrap { max-height:520px; overflow:auto; border:1px solid var(--line); border-radius:8px; }
    table.trades-all { width:100%; border-collapse:collapse; font-size:.76rem; }
    table.trades-all th, table.trades-all td { padding:.3rem .42rem; border-bottom:1px solid var(--line); text-align:left; vertical-align:top; }
    table.trades-all th { color:var(--muted); font-size:.7rem; text-transform:uppercase; position:sticky; top:0; background:var(--panel); z-index:1; }
    table.trades-all td.num { text-align:right; font-variant-numeric:tabular-nums; white-space:nowrap; }
    table.trades-all tr.tr-close td { background:#fcfcfd; }
    table.trades-all tr.tr-lot td { background:#fafafa; color:#475569; font-size:.72rem; }
    table.trades-all .pos { color:var(--pos); font-weight:600; } table.trades-all .neg { color:var(--neg); font-weight:600; }
    .muted { color:var(--muted); }
    .foot { margin-top:1.25rem; font-size:.78rem; color:var(--muted); text-align:center; }
    .btn { display:inline-flex; align-items:center; gap:.45rem; padding:.5rem 1rem; border-radius:9px; border:1px solid var(--line); background:var(--panel); color:var(--ink); font:inherit; font-size:.85rem; font-weight:600; cursor:pointer; box-shadow:0 4px 12px rgba(15,23,42,.05); }
    .btn:hover { border-color:#94a3b8; }
    .btn.primary { background:#0f766e; border-color:#0f766e; color:#fff; }
    .btn.primary:hover { background:#115e59; }
    .hero-top .btn.primary { flex:0 0 auto; background:rgba(255,255,255,.12); border-color:rgba(248,250,252,.4); color:#f8fafc; box-shadow:none; }
    .hero-top .btn.primary:hover { background:rgba(255,255,255,.22); }
    .papers-report { background:var(--panel); border:1px solid var(--line); border-radius:12px; padding:1rem 1.15rem 1.15rem; margin-bottom:1rem; }
    .papers-report>h2 { margin:0 0 .75rem; font-size:1rem; font-weight:700; }
    .paper-report { border:1px solid var(--line); border-radius:10px; margin-bottom:.85rem; overflow:hidden; background:#fff; }
    .paper-report[open] .paper-head { border-bottom:1px solid var(--line); }
    .paper-head { display:flex; flex-wrap:wrap; align-items:center; gap:.35rem 1rem; padding:.7rem .9rem; cursor:pointer; list-style:none; background:#f8fafc; }
    .paper-head::-webkit-details-marker { display:none; }
    .paper-head::before { content:"▸"; color:var(--muted); transition:transform .15s ease; }
    .paper-report[open] .paper-head::before { transform:rotate(90deg); }
    .paper-head-name { font-weight:700; font-size:.92rem; }
    .paper-tf { color:var(--muted); font-weight:500; font-size:.78rem; }
    .paper-meta { margin-left:auto; font-size:.8rem; color:var(--muted); font-variant-numeric:tabular-nums; }
    .paper-meta .pos { color:var(--pos); font-weight:600; } .paper-meta .neg { color:var(--neg); font-weight:600; }
    .paper-body { padding:.85rem .9rem; }
    .paper-body h3 { margin:.9rem 0 .5rem; font-size:.88rem; font-weight:700; }
    .paper-hint { margin:.4rem 0 0; font-size:.78rem; }
    
    
    .pp-btn { border: 1px solid #cbd5e1; background: #fff; color: #334155; border-radius: 6px; padding: 0.2rem 0.45rem; font-size: 0.75rem; cursor: pointer; }
    .pp-btn:hover { background: #f1f5f9; }
    .pp-btn-trade { white-space: nowrap; }
    .pp-playback { margin: 0.5rem 0 0.4rem; padding: 0.45rem 0.6rem; border: 1px solid #dbeafe; background: #f8fafc; border-radius: 8px; }
    .pp-playback-row { display: flex; align-items: center; gap: 0.5rem; flex-wrap: wrap; }
    .pp-playback-label { font-size: 0.75rem; color: #6b7280; font-weight: 600; }
    .pp-playback-slider { flex: 1 1 220px; min-width: 160px; }
    .pp-playback-dt { font-size: 0.78rem; color: #334155; font-variant-numeric: tabular-nums; min-width: 130px; }
    .pp-playback-finres { font-size: 0.82rem; font-weight: 700; font-variant-numeric: tabular-nums; color: #0f172a; }
    .pp-playback-finres.pos { color: #059669; }
    .pp-playback-finres.neg { color: #dc2626; }
    .pp-playback-event { margin-top: 0.35rem; font-size: 0.78rem; min-height: 1.2em; }
    .pp-ev { display: inline-block; padding: 0.15rem 0.45rem; border-radius: 999px; font-weight: 600; margin-right: 0.3rem; }
    .pp-ev-enter { background: #dcfce7; color: #166534; }
    .pp-ev-exit { background: #fee2e2; color: #991b1b; }
    .pp-pnl { font-weight: 800; font-size: 1.08em; padding: 0.05rem 0.35rem; border-radius: 4px; margin-left: 0.15rem; display: inline-block; }
    .pp-pnl-pos { color: #166534; background: #86efac; }
    .pp-pnl-neg { color: #fff; background: #ef4444; box-shadow: 0 0 0 1px #dc2626 inset; }

    .pchart-toolbar { display:flex; align-items:center; justify-content:flex-end; margin-bottom:.45rem; }
    .pchart-toggle { display:inline-flex; align-items:center; gap:.4rem; font-size:.78rem; color:var(--muted); cursor:pointer; user-select:none; }
    .pchart-legend { display:flex; flex-wrap:wrap; align-items:center; gap:.4rem 1rem; margin-top:.5rem; font-size:.76rem; color:#334155; }
    .pl-swatch { display:inline-block; width:.7rem; height:.55rem; border-radius:2px; margin-right:.28rem; vertical-align:baseline; }
    .pl-swatch.thr { background-size:4px 4px; }
    .pl-sep { width:1px; height:.9rem; background:var(--line); }
    table.paper-fifo { width:100%; border-collapse:collapse; font-size:.8rem; }
    table.paper-fifo th, table.paper-fifo td { padding:.42rem .6rem; border-bottom:1px solid var(--line); text-align:left; vertical-align:top; }
    table.paper-fifo th { color:var(--muted); font-size:.7rem; text-transform:uppercase; letter-spacing:.02em; }
    table.paper-fifo td.num { text-align:right; font-variant-numeric:tabular-nums; white-space:nowrap; }
    table.paper-fifo tr.pf-close td { background:#f8fafc; }
    table.paper-fifo tr.pf-src td { color:#475569; padding-top:.15rem; padding-bottom:.15rem; font-size:.76rem; }
    table.paper-fifo .pf-arrow { color:#94a3b8; }
    table.paper-fifo .pos { color:var(--pos); font-weight:600; } table.paper-fifo .neg { color:var(--neg); font-weight:600; }
    .paper-svg { display:block; }
    @media print { .no-print, .pchart-toolbar { display:none !important; } .paper-report { break-inside:auto; } }
  ${hasPapers ? papersModule.css : ''}
  </style>
</head>
<body>
  <header class="hero">
    <div class="hero-top">
      <div>
        <h1>Отчёт тестирования ${statusBit}</h1>
        <div class="sub">${esc(model.logicName)} · #${model.logicId} · период ${esc(model.periodLabel)}</div>
        <div class="sub">Сформирован ${esc(model.generatedAt)} · архив PostgreSQL · метрики как OsEngine Journal → Статистика</div>
      </div>
      <button type="button" class="btn primary no-print" onclick="downloadBacktestReport()" title="Скачать этот отчёт HTML-файлом">Скачать отчёт</button>
    </div>
  </header>
  <div class="wrap">
    <div class="cards">
      <div class="card"><div class="lbl">Чистый П\\У</div><div class="val ${a.netPnl >= 0 ? 'pos' : 'neg'}">${esc(fmtMoney(a.netPnl))}</div></div>
      <div class="card"><div class="lbl">П\\У %</div><div class="val ${a.netPnlPct >= 0 ? 'pos' : 'neg'}">${esc(fmtPct(a.netPnlPct))}</div></div>
      ${annualPctCardHtml(a.netPnlPct, model.dateFrom, model.dateTo)}
      <div class="card"><div class="lbl">Profit Factor</div><div class="val">${esc(pf(a))}</div></div>
      <div class="card"><div class="lbl">Макс. просадка</div><div class="val neg">${esc(a.maxDrawdownPct != null ? fmtPct(a.maxDrawdownPct) : '—')}</div></div>
      ${execDelayCardHtml(model.avgExecDelaySec)}
      <div class="card"><div class="lbl">Прибыльных %</div><div class="val">${esc(fmtPct(a.winPct))}</div></div>
      <div class="card"><div class="lbl">Sharpe</div><div class="val">${esc(fmtNum(a.sharpe, 3))}</div></div>
      <div class="card"><div class="lbl">Recovery</div><div class="val">${esc(fmtNum(a.recovery, 3))}</div></div>
      <div class="card"><div class="lbl">Сделок</div><div class="val">${esc(fmtNum(a.dealCount, 0))}</div></div>
      ${breakevenCardHtml(a, model.params.commissionPct)}
    </div>
    ${logicConfigSectionHtml(model)}
    ${paramHistorySectionHtml(model.paramHistory)}
    <section>
      <h2>Эквити (кумулятивный П\\У)</h2>
      <div class="chart">${model.equitySvg}</div>
    </section>
    <section>
      <h2>Статистика (Все / Лонг / Шорт)</h2>
      <table class="stats">
        <thead><tr><th>Показатель</th><th>Все</th><th>Лонг</th><th>Шорт</th></tr></thead>
        <tbody>${rows}</tbody>
      </table>
    </section>
    <section>
      <h2>Открытия и закрытия по часам</h2>
      <div class="chart">${model.hourlyOpenCloseSvg}</div>
      <h3>Средняя задержка исполнения по часам</h3>
      <div class="chart">${model.hourlyExecDelaySvg}</div>
    </section>

    <section>
      <h2>По дням недели</h2>
      <div class="chart">${model.weekdayChartsSvg}</div>
    </section>
    <section>
      <h2>Причины закрытия: угадали / не угадали</h2>
      <div class="muted" style="margin-bottom:8px">Разбивка закрытых сделок по причине закрытия и финансовому результату.</div>
      ${model.closeReasonOutcomeHtml}
    </section>
    <section>
      <h2>Лучшие сделки</h2>
      <table class="deals">
        <thead><tr><th>Бумага</th><th>Сторона</th><th>Закрытие</th><th>Кол-во</th><th>П\\У</th><th>Удержание</th></tr></thead>
        <tbody>${dealRows(model.topWins)}</tbody>
      </table>
    </section>
    <section>
      <h2>Худшие сделки</h2>
      <table class="deals">
        <thead><tr><th>Бумага</th><th>Сторона</th><th>Закрытие</th><th>Кол-во</th><th>П\\У</th><th>Удержание</th></tr></thead>
        <tbody>${dealRows(model.topLosses)}</tbody>
      </table>
    </section>
    ${paperChartsModule.paperChartsSectionHtml(model.paperCharts)}
    ${allTradesSectionHtml(model.allTrades)}
    <p class="foot">MultiLogic Trade · архив отчёта теста · PostgreSQL</p>
  </div>
  <script>
    
    window.__ppState = window.__ppState || {};
    function reportPaperNormDt(dt) {
      var s = String(dt || '').trim().replace('T', ' ');
      var m = s.match(/^(\d{4}-\d{2}-\d{2})[ T](\d{2}:\d{2})/);
      if (m) return m[1] + ' ' + m[2];
      var ms = Date.parse(String(dt || '').replace(' ', 'T'));
      if (!isFinite(ms)) return s.slice(0, 16);
      var d = new Date(ms);
      var pad = function(n){ return String(n).padStart(2,'0'); };
      return d.getFullYear()+'-'+pad(d.getMonth()+1)+'-'+pad(d.getDate())+' '+pad(d.getHours())+':'+pad(d.getMinutes());
    }
    function reportPaperCloseReason(tradeReason, signalFormula) {
      var reason = String(tradeReason || '').trim();
      var formula = String(signalFormula || '').trim();
      if (reason === 'eod.close' || formula === 'backtest:close') return 'EOD / конец теста (backtest:close)';
      if (/stop.?loss/i.test(reason) || /stop.?loss/i.test(formula)) return 'Стоп-лосс' + (formula ? ': ' + formula : reason ? ': ' + reason : '');
      if (/take.?profit/i.test(reason) || /take.?profit/i.test(formula)) return 'Тейк-профит' + (formula ? ': ' + formula : reason ? ': ' + reason : '');
      if (formula) return 'Сигнал: ' + formula;
      if (reason) return reason;
      return '';
    }
    function reportPaperEventLabel(ev) {
      var isOpen = ev.side === 'Open';
      var cls = isOpen ? 'pp-ev pp-ev-enter' : 'pp-ev pp-ev-exit';
      var label = isOpen ? 'Бац, вошли в сделку' : 'Бац, вышли из сделки';
      var price = (ev.price != null && isFinite(Number(ev.price))) ? ' @ ' + Number(ev.price).toFixed(2) : '';
      var qty = (ev.qty != null && isFinite(Number(ev.qty)) && Number(ev.qty) !== 0) ? ' qty ' + Number(ev.qty) : '';
      var action = ev.action ? ' ' + ev.action : '';
      var reason = (!isOpen && ev.reason) ? ' · ' + ev.reason : '';
      var pnlHtml = '';
      if (!isOpen && ev.pnl != null && isFinite(Number(ev.pnl))) {
        var pnlV = Number(ev.pnl);
        var pnlCls = pnlV >= 0 ? 'pp-pnl pp-pnl-pos' : 'pp-pnl pp-pnl-neg';
        var sign = pnlV > 0 ? '+' : '';
        pnlHtml = ' <span class="' + pnlCls + '">Фин. рез: ' + sign + pnlV.toFixed(2) + '</span>';
      }
      return '<span class="' + cls + '">' + label + action + qty + price + reason + pnlHtml + '</span>';
    }
    function reportPaperGetData(index) {
      var st = window.__ppState[index];
      if (st && st.data) return st.data;
      var dataEl = document.getElementById('ppdata-' + index) || document.getElementById('ppd-' + index);
      if (!dataEl) return null;
      var data;
      try { data = JSON.parse(dataEl.textContent || '{}'); } catch (e) { return null; }
      var points = data.points || [];
      var events = data.events || [];
      if (!points.length && Array.isArray(data.c)) {
        var eqMap = {};
        (data.eq || data.esh || []).forEach(function(p){ if (p && p.length>=2) eqMap[p[0]] = Number(p[1])||0; });
        var lastEq = 0;
        points = data.c.map(function(c){
          var t = c[0]; if (eqMap[t] != null) lastEq = eqMap[t];
          return { dt: reportPaperNormDt(t), eq: lastEq };
        });
        events = (data.mk || []).map(function(m){
          var side = m[1]==='open'?'Open':'Close';
          return { dt: reportPaperNormDt(m[0]), side: side, action: m[3]==='short'?'Short':'Long', qty: 0, price: m[2], pnl: m[5] != null ? Number(m[5]) : null, reason: side === 'Close' ? reportPaperCloseReason(m[6], m[7]) : '' };
        });
      } else {
        points = points.map(function(p){ return { dt: reportPaperNormDt(p.dt), eq: Number(p.eq)||0 }; });
        events = events.map(function(ev){ return Object.assign({}, ev, { dt: reportPaperNormDt(ev.dt) }); });
      }
      var dtToIdx = {};
      points.forEach(function(p, i){ if (p.dt) dtToIdx[p.dt] = i; });
      var eventIndices = [];
      var eventsByIdx = {};
      events.forEach(function(ev){
        var i = dtToIdx[ev.dt];
        if (i == null) return;
        if (!eventsByIdx[i]) { eventsByIdx[i] = []; eventIndices.push(i); }
        eventsByIdx[i].push(ev);
      });
      eventIndices.sort(function(a,b){ return a-b; });
      Object.keys(eventsByIdx).forEach(function(k){
        eventsByIdx[k].sort(function(a,b){ return (a.side === 'Open' ? 0 : 1) - (b.side === 'Open' ? 0 : 1); });
      });
      var out = { points: points, events: events, eventIndices: eventIndices, eventsByIdx: eventsByIdx };
      window.__ppState[index] = Object.assign(window.__ppState[index] || {}, { data: out });
      return out;
    }
    function reportPaperRender(index, idx, opts) {
      opts = opts || {};
      var st = window.__ppState[index] = window.__ppState[index] || {};
      var data = reportPaperGetData(index);
      if (!data || !data.points.length) return;
      idx = Math.max(0, Math.min(idx, data.points.length - 1));
      var prevIdx = st.lastIdx == null ? idx : st.lastIdx;
      st.lastIdx = idx;
      var p = data.points[idx];
      var dtEl = document.getElementById('ppdt-' + index);
      var frEl = document.getElementById('ppfr-' + index);
      var evEl = document.getElementById('ppev-' + index);
      if (dtEl) dtEl.textContent = p.dt || '—';
      if (frEl) {
        var v = Number(p.eq) || 0;
        frEl.textContent = 'П/У: ' + v.toFixed(2);
        frEl.className = 'pp-playback-finres ' + (v >= 0 ? 'pos' : 'neg');
      }
      var chartEl = document.querySelector('[data-pp-index="' + index + '"]');
      if (chartEl) {
        var left = parseFloat(chartEl.getAttribute('data-pp-left') || '0');
        var plotW = parseFloat(chartEl.getAttribute('data-pp-plotw') || '0');
        var n = parseInt(chartEl.getAttribute('data-pp-n') || '1', 10);
        if (plotW > 0) {
          var x = left + (n > 1 ? (idx / (n - 1)) * plotW : plotW / 2);
          ['ppcur-c-' + index, 'ppcur-l-' + index].forEach(function(id) {
            var line = document.getElementById(id);
            if (!line) return;
            line.setAttribute('x1', String(x));
            line.setAttribute('x2', String(x));
            line.style.display = '';
          });
        }
      }
      var lo = Math.min(prevIdx, idx), hi = Math.max(prevIdx, idx);
      var hitIdx = null;
      var hitEvents = null;
      for (var i = lo; i <= hi; i++) {
        if (data.eventsByIdx[i]) { hitIdx = i; hitEvents = data.eventsByIdx[i]; }
      }
      if (opts.forceEventIdx != null && data.eventsByIdx[opts.forceEventIdx]) {
        hitIdx = opts.forceEventIdx; hitEvents = data.eventsByIdx[opts.forceEventIdx];
      }
      var now = Date.now();
      if (hitEvents && hitEvents.length) {
        st.lastEventHtml = '<div class="pp-ev-group">' + hitEvents.map(reportPaperEventLabel).join(' ') + '</div>';
        st.holdUntil = now + 1200;
        if (evEl) evEl.innerHTML = st.lastEventHtml;
      } else if (evEl) {
        if (st.holdUntil && now < st.holdUntil && !st.dragging) {
          evEl.innerHTML = st.lastEventHtml || '';
        } else if (st.dragging) {
          st.holdUntil = 0; st.lastEventHtml = ''; evEl.innerHTML = '';
        } else {
          st.holdUntil = 0; st.lastEventHtml = ''; evEl.innerHTML = '';
        }
      }
    }
    function reportPaperSeek(index, value) {
      reportPaperRender(index, parseInt(value, 10) || 0);
    }
    function reportPaperSetIdx(index, idx, forceEventIdx) {
      var st = window.__ppState[index] = window.__ppState[index] || {};
      st.curIdx = idx;
      reportPaperRender(index, idx, forceEventIdx != null ? { forceEventIdx: forceEventIdx } : undefined);
    }
    function reportPaperSeekToEvent(index, dir) {
      var data = reportPaperGetData(index);
      if (!data) return;
      var st = window.__ppState[index] = window.__ppState[index] || {};
      var cur = st.curIdx != null ? st.curIdx : (data.points.length - 1);
      var evs = data.eventIndices || [];
      if (!evs.length) return;
      var target = null;
      if (dir > 0) { for (var i=0;i<evs.length;i++){ if (evs[i] > cur) { target = evs[i]; break; } } if (target == null) target = evs[evs.length - 1]; }
      else { for (var j=evs.length-1;j>=0;j--){ if (evs[j] < cur) { target = evs[j]; break; } } if (target == null) target = evs[0]; }
      reportPaperSetIdx(index, target, target);
    }
    function reportPaperSeekToEdge(index, dir) {
      var data = reportPaperGetData(index);
      if (!data) return;
      var evs = data.eventIndices || [];
      if (!evs.length) {
        reportPaperSetIdx(index, dir > 0 ? data.points.length - 1 : 0, null);
        return;
      }
      var target = dir > 0 ? evs[evs.length - 1] : evs[0];
      reportPaperSetIdx(index, target, target);
    }
    function initReportPaperPlayback() {
      document.querySelectorAll('[data-pp-playback]').forEach(function(el) {
        var idx = parseInt(el.getAttribute('data-pp-playback') || '', 10);
        if (!isFinite(idx)) return;
        var data = reportPaperGetData(idx);
        var max = data && data.points ? data.points.length - 1 : 0;
        reportPaperSetIdx(idx, max, null);
      });
    }
    if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', initReportPaperPlayback);
    else initReportPaperPlayback();

    function swapReportChart(chartId, lineId, toggleId) {
      var c = document.getElementById(chartId);
      var l = document.getElementById(lineId);
      var t = document.getElementById(toggleId);
      if (!c || !l || !t) return;
      var showCandle = t.checked;
      if (showCandle) { c.style.display = ''; l.style.display = 'none'; }
      else { c.style.display = 'none'; l.style.display = ''; }
    }
    function downloadBacktestReport() {
      var name = document.documentElement.getAttribute('data-download-name') || 'MLT-report.html';
      var html = '<!DOCTYPE html>' + document.documentElement.outerHTML;
      var blob = new Blob([html], { type: 'text/html;charset=utf-8' });
      var url = URL.createObjectURL(blob);
      var a = document.createElement('a');
      a.href = url;
      a.download = name;
      document.body.appendChild(a);
      a.click();
      document.body.removeChild(a);
      setTimeout(function () { URL.revokeObjectURL(url); }, 1000);
    }
${hasPapers ? papersModule.script : ''}
  </script>
</body>
</html>`;
}

module.exports = {
  buildBacktestReportModel,
  renderBacktestReportHtml,
  buildBacktestReportDownloadName,
  collectClosedDeals,
  buildReportTradeLedger,
  computeSideStats,
  hourlyOpenCloseCounts,
  hourlyOpenCloseSvg,
  tradeExecDelaySec,
  averageExecDelaySec,
  hourlyExecDelaySvg,
  weekdayStats,
  weekdayChartsSvg,
  normalizeCloseReasonLabel,
  closeReasonOutcomeStats,
  closeReasonOutcomeHtml,
  execDelayCardHtml,
};
