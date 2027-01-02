import { PriceCandle } from '../models/market.model';

export interface ExportIndicatorInstance {
  uid: string;
  type: string;
  period: number;
  color: string;
  /** POLY: степень полинома, период ATR и множитель ширины канала. */
  degree?: number;
  atrPeriod?: number;
  widthK?: number;
}

export interface ExportTfData {
  tfId: number;
  tf: string;
  sec: number;
  candles: Array<[string, number, number, number, number, number]>; // [dt,o,h,l,c,vol]
}

export interface ExportSecurityData {
  id: number;
  name: string;
  exchangeName: string;
  /** Тикер/префикс биржи (для догрузки свежих свечей в standalone). */
  prefix?: string | null;
  /** stock|futures|bond|other */
  kind?: string | null;
  /** Площадка MOEX для добавленных вручную бумаг (engine/market/board). */
  engine?: string;
  market?: string;
  board?: string;
  timeframes: Array<{ id: number; tf: string; sec: number }>;
  byTf: Record<string, ExportTfData>;
  defaultTfId: number | null;
}

export interface TrainerExportData {
  version: 3;
  exportedAt: string;
  securities: ExportSecurityData[];
  defaultSecurityId: number | null;
  defaultIndicators: ExportIndicatorInstance[];
  defaults: { commissionPct: number; executionDelaySec: number; speedMs: number; signalTpPct?: number; signalSlPct?: number; signalTpAuto?: boolean; signalSlAuto?: boolean; signalTpTrail?: boolean; signalSlTrail?: boolean; depositFraction?: number };
  buildInfo?: { version?: string; build?: number; built?: string; git?: string };
}

export function buildExportTfData(tfId: number, tf: string, sec: number, candles: PriceCandle[]): ExportTfData {
  const compact: Array<[string, number, number, number, number, number]> = candles.map(c => [
    c.dt, +c.open_price, +c.high_price, +c.low_price, +c.close_price, Math.max(0, +(c.volume ?? 0) || 0)
  ]);
  return { tfId, tf, sec, candles: compact };
}

function esc(s: string): string {
  return String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
}

export function buildTrainerExportHtml(data: TrainerExportData): string {
  const json = JSON.stringify(data).replace(/<\//g, '<\\/');
  const first = data.securities[0];
  const title = esc(first ? first.name : 'Тренажёр');
  return `<!doctype html>
<html lang="ru">
<head>
<meta charset="utf-8"/>
<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover"/>
<title>Тренажёр — ${title}${data.securities.length>1 ? ' (+'+(data.securities.length-1)+')' : ''}</title>
<style>
:root{--bg:#f1f5f9;--card:#fff;--border:#e2e8f0;--text:#0f172a;--muted:#64748b;--blue:#2563eb;--green:#16a34a;--red:#dc2626;--purple:#7c3aed}
*{box-sizing:border-box} html,body{height:100%;margin:0} body{font-family:Segoe UI,Arial,sans-serif;background:var(--bg);color:var(--text);overflow:hidden}
.page{padding:4px;max-width:none;margin:0;height:100dvh;min-height:0;display:flex;flex-direction:column;overflow:hidden;box-sizing:border-box}
.card{background:var(--card);border:1px solid var(--border);border-radius:12px}
.top{display:none}
.title{display:none}.sub{display:none}
.header{display:none}
.head-pnl{display:inline-flex;align-items:baseline;gap:4px;padding:4px 10px;border-radius:8px;background:#f8fafc;border:1px solid var(--border);font-variant-numeric:tabular-nums}
.head-pnl .val{font-size:22px;font-weight:900;line-height:1}.head-pnl .pct{font-size:14px;font-weight:800}
.head-pnl .val.pos,.head-pnl .pct.pos{color:#00c853}.head-pnl .val.neg,.head-pnl .pct.neg{color:#ff1744}
.head-pnl.signal-tp,.head-pnl.signal-sl{font-size:28px;padding:5px 12px;border-width:2px;animation:signal-blink .45s steps(2,start) infinite}
.head-pnl.signal-tp{background:rgba(0,200,83,.12);border-color:#00c853;box-shadow:0 0 0 2px rgba(0,200,83,.25),0 0 12px rgba(0,200,83,.35)}
.head-pnl.signal-tp .val,.head-pnl.signal-sl .val{font-size:28px}
.head-pnl.signal-tp .pct,.head-pnl.signal-sl .pct{font-size:16px}
.head-pnl.signal-tp .val,.head-pnl.signal-tp .pct{color:#00e676}
.head-pnl.signal-sl{background:rgba(255,23,68,.10);border-color:#ff1744;box-shadow:0 0 0 2px rgba(255,23,68,.22),0 0 12px rgba(255,23,68,.30)}
.head-pnl.signal-sl .val,.head-pnl.signal-sl .pct{color:#ff1744}
@keyframes signal-blink{to{visibility:hidden}}
.head-price{font-size:11px;color:var(--muted);margin-left:8px;font-weight:600}
.btn{height:34px;padding:0 12px;border:1px solid #cbd5e1;border-radius:8px;background:#fff;font-weight:700;cursor:pointer}.btn:hover:not(:disabled){background:#f8fafc}.btn:disabled{opacity:.45;cursor:default}
.btn-dark{background:#111827;color:#fff;border-color:#111827}
.total{padding:8px 14px;min-width:210px;min-height:0;display:flex;flex-direction:column;justify-content:center}.total .lbl{font-size:11px;color:var(--muted);text-transform:uppercase;font-weight:700}.total .val{font-size:34px;font-weight:900;line-height:1.05}.total .meta{font-size:13px;font-weight:800;padding:0;border:none;display:block;margin-top:2px}
.pos{color:var(--green)}.neg{color:var(--red)}.flat{color:var(--text)}
.bar{display:flex;gap:6px;align-items:end;flex-wrap:wrap;padding:0;margin:6px 0 0;max-width:720px}
.field{display:flex;flex-direction:column;gap:1px;font-size:10px;color:var(--muted);font-weight:700;text-transform:uppercase}
.field select{height:28px;border:1px solid #cbd5e1;border-radius:6px;padding:0 4px;font-size:12px;color:var(--text);background:#fff;max-width:220px}
.speed{display:flex;gap:4px;align-items:center}.speed select{width:96px;height:28px;border:1px solid var(--purple);color:#4c1d95;font-weight:700}
.sbtns{display:flex;flex-direction:column;gap:2px}.sbtn{width:28px;height:13px;border:1px solid var(--purple);background:var(--purple);color:#fff;font-weight:900;font-size:11px;line-height:1;border-radius:4px;padding:0;cursor:pointer}
.actions{display:flex;gap:6px;align-items:stretch;flex-wrap:wrap;padding:10px;border-bottom:1px solid #f1f5f9}
.tca{display:flex;flex-direction:column;align-items:center;justify-content:center;min-width:114px;min-height:64px;padding:6px 12px;border:none;border-radius:10px;cursor:pointer;font-weight:800;line-height:1.1;font-family:inherit}
.tca:disabled{opacity:.45;cursor:default}.tca .main{font-size:20px;font-weight:900}.tca .sub{font-size:11px;opacity:.85;margin-top:2px}
.buy{background:#16a34a;color:#fff}.sell{background:#dc2626;color:#fff}.start{background:#2563eb;color:#fff}.reset{background:#475569;color:#fff}.close-btn{background:#0f172a;color:#fff}
.info{display:flex;flex-direction:column;justify-content:center;padding:6px 12px;border-radius:10px;background:#fff;border:1px solid var(--border);min-width:160px;min-height:64px}
.info .lbl{font-size:11px;color:var(--muted);text-transform:uppercase}.info .val{font-size:24px;font-weight:900;font-variant-numeric:tabular-nums;line-height:1.1}.info .pct{font-size:15px;margin-left:4px;font-weight:900}.info .hold{font-size:12px;color:var(--muted);margin-top:2px}.info .annual{font-size:14px;font-weight:900;margin-top:2px}
.signal-toggles{display:flex;flex-direction:row;gap:3px;align-items:stretch;min-height:64px;flex:0 0 auto}
.signal-toggle-item{display:flex;flex-direction:column;align-items:stretch;gap:0;flex:0 0 56px;width:56px;min-width:56px}
.signal-toggle-btn{display:inline-flex;align-items:center;justify-content:center;gap:2px;flex:1 1 auto;min-height:38px;padding:2px 4px;border:1px solid #cbd5e1;border-radius:8px 8px 0 0;background:#f8fafc;color:#475569;font-family:inherit;font-size:11px;font-weight:800;line-height:1;cursor:pointer;white-space:nowrap}
.signal-toggle-btn:hover{filter:brightness(.98)}
.signal-toggle-btn .signal-toggle-check{font-size:13px;line-height:1}
.signal-toggle-btn.signal-toggle-tp.active{background:rgba(22,163,74,.22);border-color:#16a34a;color:#15803d;box-shadow:inset 0 0 0 1px rgba(22,163,74,.18)}
.signal-toggle-btn.signal-toggle-sl.active{background:rgba(220,38,38,.18);border-color:#dc2626;color:#b91c1c;box-shadow:inset 0 0 0 1px rgba(220,38,38,.14)}
.signal-toggle-pct{width:100%;min-width:0;height:24px;padding:0 2px;border:1px solid #cbd5e1;border-top:none;border-radius:0 0 8px 8px;font-size:12px;font-weight:800;color:#1e293b;text-align:center;background:#fff;font-family:inherit;line-height:1}
.signal-toggle-pct:focus{outline:none;border-color:#94a3b8}
.head-pnl.signal-blink-finres{animation:signal-blink .22s steps(2,start) 3}
.head-pnl.signal-close-text{font-size:14px;padding:4px 10px}
.head-pnl.signal-close-text.signal-close-tp{color:#166534;background:rgba(22,163,74,.14);border-color:rgba(22,163,74,.35)}
.head-pnl.signal-close-text.signal-close-sl{color:#991b1b;background:rgba(220,38,38,.12);border-color:rgba(220,38,38,.32)}
.head-pnl.signal-close-text .val{font-size:14px;font-weight:900}
.chart-card{flex:1 1 0;min-height:0;display:flex;flex-direction:column;overflow:hidden}
.chart-wrap{flex:1 1 0;min-height:120px;height:0;padding:4px 6px;position:static;display:flex;flex-direction:column}.chart-wrap canvas{width:100%;height:100%;display:block;background:#fff;border:1px solid #e2e8f0;border-radius:8px}
.ml-chart-row{display:flex;align-items:stretch;gap:8px;flex:1 1 0;min-height:0;width:100%;overflow:hidden}
.ml-chart-row .ml-split-wrap{flex:1 1 0%;min-width:0;min-height:0;width:auto !important;height:auto !important;max-width:100%}
.ml-side-strip{display:flex;flex:0 0 68px;min-width:0;flex-direction:column;padding:6px 4px;box-sizing:border-box;border:2px solid transparent;border-radius:12px;overflow:hidden;position:relative}
.ml-side-strip-sell{background:rgba(254,226,226,.82);border-color:rgba(220,38,38,.35)}
.ml-side-strip-buy{background:rgba(220,252,231,.82);border-color:rgba(22,163,74,.35)}
.ml-side-strip.ml-trade-zone-close{background:rgba(255,237,213,.92);border-color:rgba(234,88,12,.45)}
.ml-strip-watermark{position:absolute;left:0;right:0;top:6px;text-align:center;font-size:9px;font-weight:900;letter-spacing:.04em;pointer-events:none;user-select:none;writing-mode:vertical-rl;transform:rotate(180deg);margin:0 auto;line-height:1}
.ml-side-strip-sell .ml-strip-watermark{color:rgba(220,38,38,.22)}
.ml-side-strip-buy .ml-strip-watermark{color:rgba(22,163,74,.22)}
.ml-side-strip.ml-trade-zone-close .ml-strip-watermark{color:rgba(234,88,12,.28)}
.ml-strip-btns{position:relative;z-index:1;flex:1 1 auto;min-height:0;display:grid;grid-template-columns:minmax(0,1fr);grid-template-rows:repeat(5,minmax(0,1fr));gap:6px;width:100%;height:100%;padding-top:20px;box-sizing:border-box}
.ml-strip-btns .ml-lev{min-height:0;height:100%;font-size:13px;border-radius:10px;padding:0 2px;touch-action:manipulation}
.ml-lev-busy{opacity:.8;cursor:progress}
.ml-side-strip .ml-zone-label{position:absolute;left:0;right:0;top:4px;text-align:center;font-size:10px;font-weight:900;letter-spacing:.04em;text-transform:uppercase;line-height:1;z-index:2;pointer-events:none;user-select:none}
.ml-side-strip-sell .ml-zone-label{color:#b91c1c}
.ml-side-strip-buy .ml-zone-label{color:#15803d}
.ml-side-strip.ml-trade-zone-close .ml-zone-label{color:#c2410c}
.meta{padding:6px 12px;font-size:12px;color:var(--muted);border-top:1px solid #f1f5f9;display:flex;gap:12px;flex-wrap:wrap;align-items:center}
.chart-meta-bar{position:relative;display:flex;align-items:center;gap:10px;flex-wrap:nowrap;overflow:hidden;transition:background-color .25s ease,color .25s ease,border-color .25s ease}
.chart-meta-bar span,.chart-meta-bar b{color:inherit}
.chart-meta-bar > span:not(.candle-time-badge){white-space:nowrap;flex:0 0 auto}
.candle-time-badge{margin-left:auto;font-size:12px;font-weight:800;line-height:1.2;letter-spacing:.02em;white-space:nowrap;text-shadow:0 1px 1px rgba(0,0,0,.08);flex:0 0 auto;padding-left:8px}
.candle-time-badge:empty{display:none}
.chart-meta-bar.time-at-left .candle-time-badge{order:-1;margin-left:0;margin-right:auto;padding-left:0;padding-right:8px}
@media (max-width:1100px){.chart-meta-bar #markLegend{display:none}}
@media (max-width:760px){.chart-meta-bar > span:nth-child(3),.chart-meta-bar > span:nth-child(4),.chart-meta-bar > span:nth-child(5){display:none}}
.ind-topbar{display:flex;gap:8px;align-items:center;flex-wrap:wrap;padding:8px 10px;border-top:1px solid #f1f5f9;background:#f8fafc}
.ind-topbar-label{font-size:11px;color:#64748b;font-weight:700;text-transform:uppercase;white-space:nowrap}
.ml-menu-toggle{position:absolute;top:8px;right:84px;z-index:20;width:34px;height:34px;border:1px solid #cbd5e1;border-radius:10px;background:rgba(255,255,255,.94);color:#0f172a;font-size:22px;line-height:1;cursor:pointer;box-shadow:0 4px 12px rgba(15,23,42,.12)}
.ml-menu{position:absolute;top:48px;right:84px;z-index:30;width:min(360px,calc(100vw - 24px));max-height:calc(100vh - 80px);overflow:auto;background:#fff;border:1px solid #e2e8f0;border-radius:12px;box-shadow:0 18px 40px rgba(15,23,42,.2);padding:10px;display:none}
.ml-menu.open{display:block}
.ml-menu-head{display:flex;align-items:center;justify-content:space-between;gap:8px;margin-bottom:8px}
.ml-menu-head strong{font-size:14px;color:#0f172a}
.ml-menu-btn{min-height:38px;border:1px solid #cbd5e1;border-radius:8px;background:#fff;color:#0f172a;padding:0 10px;font-size:12px;font-weight:700;cursor:pointer;touch-action:manipulation}
.ml-menu-btn.primary{background:#2563eb;color:#fff;border-color:#2563eb}
.ml-menu-btn.signal-trail-on{background:rgba(124,58,237,.12);border-color:#7c3aed;color:#5b21b6}
.ml-menu-section{margin-top:10px;padding-top:10px;border-top:1px solid #eef2f7}
.ml-menu-title{font-size:11px;color:#64748b;font-weight:800;text-transform:uppercase;margin-bottom:6px}
.ml-menu-row{display:flex;gap:6px;flex-wrap:wrap;align-items:center}
.ml-menu-grid{display:grid;grid-template-columns:1fr 1fr;gap:8px}
.ml-menu-field{display:flex;flex-direction:column;gap:2px;font-size:11px;color:#64748b}
.ml-menu-field input{height:32px;border:1px solid #cbd5e1;border-radius:8px;padding:0 8px;font-size:13px;color:#0f172a}
.ml-menu-note{font-size:12px;color:#64748b;margin-top:4px}
.ml-widget{position:absolute;z-index:12;min-width:118px;max-width:250px;padding:6px 10px;border:1px solid rgba(148,163,184,.55);border-radius:10px;background:rgba(255,255,255,.94);box-shadow:0 6px 16px rgba(15,23,42,.12);cursor:grab;user-select:none;touch-action:none}
.ml-widget:active{cursor:grabbing}
.ml-widget-label{display:block;font-size:10px;font-weight:800;color:#64748b;text-transform:uppercase;line-height:1.1}
.ml-widget-value{display:block;margin-top:2px;font-size:18px;font-weight:900;color:#0f172a;line-height:1.1;font-variant-numeric:tabular-nums;white-space:nowrap}
.ml-widget-value.pos{color:var(--green)}
.ml-widget-value.neg{color:var(--red)}
.ml-widget-value.flat{color:#64748b}
.ml-widget-value.pos-soft{color:rgba(22,163,74,.72)}
.ml-widget-value.neg-soft{color:rgba(220,38,38,.72)}
.ml-widget-sub{display:block;margin-top:2px;font-size:11px;line-height:1.25;color:#64748b;white-space:normal;overflow:visible;text-overflow:clip}
.ml-widget-sub .pos{color:var(--green)}.ml-widget-sub .neg{color:var(--red)}.ml-widget-sub .flat{color:#64748b}
.ml-widget-sub .pos-soft{color:rgba(22,163,74,.68)}.ml-widget-sub .neg-soft{color:rgba(220,38,38,.68)}
.ml-widget-btn{border:1px solid rgba(148,163,184,.55);text-align:left;min-height:68px;padding:8px 12px}
.ml-widget-btn .ml-widget-label{font-size:11px}
.ml-widget-btn .ml-widget-value{font-size:20px}
.ml-widget-btn .ml-widget-sub{font-size:12px}
.ml-widget-paper{padding:0;overflow:hidden;display:flex;flex-direction:row;align-items:stretch;min-width:148px}
.ml-paper-body{display:block;padding:7px 8px;flex:1 1 auto;min-width:0}
.ml-sec-step{display:flex;align-items:center;justify-content:center;width:30px;flex:0 0 30px;font-size:15px;line-height:1;background:transparent;color:#334155;cursor:pointer;user-select:none;touch-action:manipulation}
.ml-sec-step:hover,.ml-sec-step:active{background:rgba(15,23,42,.06);color:#0f172a}
.ml-sec-step-prev{border-right:1px solid rgba(148,163,184,.35)}
.ml-sec-step-next{border-left:1px solid rgba(148,163,184,.35)}
/* Виджеты/меню позиционируются относительно .page, чтобы их можно было
   перетаскивать и на нижний ряд кнопок, а не только на область графика. */
.ml-chart-area{position:static}
.ml-speedbar{display:flex;align-items:center;gap:10px;padding:6px 10px;border-top:1px solid #e2e8f0;background:#f8fafc}
.ml-speed{display:flex;align-items:center;gap:8px;min-width:180px;max-width:320px;flex:1 1 220px}
.ml-speed-label{font-size:11px;font-weight:800;color:#334155;min-width:44px;white-space:nowrap}
.ml-speed input[type=range]{width:100%;accent-color:#2563eb}
.ml-start-btn{height:34px;min-width:128px;padding:0 14px;border:1px solid #2563eb;border-radius:10px;background:#2563eb;color:#fff;font-size:13px;font-weight:900;cursor:pointer;box-shadow:0 4px 10px rgba(37,99,235,.22)}
.ml-start-btn.playing{background:#eab308;border-color:#ca8a04;color:#422006;box-shadow:0 4px 10px rgba(234,179,8,.22)}
.ml-start-btn.paused{background:#16a34a;border-color:#15803d;box-shadow:0 4px 10px rgba(22,163,74,.22)}
.ml-start-btn:disabled{opacity:.45;cursor:default}
.ml-timebar-info{font-size:12px;color:#475569;font-weight:700;margin-left:auto;white-space:nowrap}
.ml-bottom{display:grid;grid-template-columns:minmax(0,1fr) minmax(0,1fr);gap:6px;align-items:stretch;padding:4px 6px;border-top:1px solid #e2e8f0;background:#f8fafc;flex:0 0 auto;min-height:56px}
html.ml-compact-trade .ml-bottom{display:none !important}
.ml-trade-zone{position:relative;display:flex;flex-direction:column;align-items:stretch;min-width:0;min-height:48px;border-radius:10px;overflow:hidden;border:2px solid transparent}
.ml-trade-zone-sell{background:rgba(254,226,226,.72);border-color:rgba(220,38,38,.35)}
.ml-trade-zone-buy{background:rgba(220,252,231,.72);border-color:rgba(22,163,74,.35)}
.ml-trade-zone-close{background:rgba(255,237,213,.88);border-color:rgba(234,88,12,.45);box-shadow:inset 0 0 0 1px rgba(234,88,12,.18)}
.ml-zone-label{position:relative;z-index:2;padding:2px 8px 0 8px;font-size:10px;font-weight:900;letter-spacing:.06em;text-transform:uppercase;line-height:1;pointer-events:none;user-select:none}
.ml-trade-zone-sell .ml-zone-label{color:#b91c1c}
.ml-trade-zone-buy .ml-zone-label{color:#15803d}
.ml-trade-zone-close .ml-zone-label{color:#c2410c}
.ml-trade-watermark{position:absolute;inset:0;display:flex;align-items:center;justify-content:center;font-size:clamp(12px,1.8vw,18px);font-weight:900;letter-spacing:.04em;text-transform:uppercase;pointer-events:none;user-select:none;line-height:1}
.ml-trade-zone-sell .ml-trade-watermark{color:rgba(220,38,38,.10)}
.ml-trade-zone-buy .ml-trade-watermark{color:rgba(22,163,74,.10)}
.ml-trade-zone-close .ml-trade-watermark{color:rgba(234,88,12,.16)}
.ml-side{position:relative;z-index:1;display:grid;grid-template-columns:repeat(5,minmax(0,1fr));gap:3px;align-items:stretch;flex:1 1 auto;min-width:0;padding:3px}
.ml-lev{min-width:0;min-height:26px;padding:1px 2px;border:1px solid transparent;border-radius:7px;font-size:11px;font-weight:900;cursor:pointer;line-height:1;display:flex;align-items:center;justify-content:center;white-space:nowrap;box-shadow:inset 0 0 0 1px rgba(255,255,255,.35)}
.ml-lev:hover:not(:disabled){filter:brightness(.98)}
.ml-lev:disabled{opacity:.45;cursor:default}
.ml-lev-sell{background:#fee2e2;color:#b91c1c;border-color:#ef4444}
.ml-lev-buy{background:#dcfce7;color:#166534;border-color:#22c55e}
.ml-lev-close.ml-lev-sell,.ml-lev-close.ml-lev-buy{background:#ffc9d6;color:#be123c;border-color:#fecdd3;box-shadow:inset 0 0 0 1px rgba(251,113,133,.10)}
.ml-lev-blocked{opacity:.035!important;cursor:default;filter:grayscale(1);box-shadow:none;border-color:#edf2f7!important;background:#fafbfd!important;color:#d7dde5!important}
.ml-picker{position:absolute;z-index:25;min-width:180px;max-width:280px;max-height:260px;overflow:auto;background:#fff;border:1px solid #cbd5e1;border-radius:10px;box-shadow:0 14px 30px rgba(15,23,42,.18);padding:6px;display:none}
.ml-picker.open{display:block}
.ml-picker button{display:block;width:100%;text-align:left;border:none;background:none;padding:8px 8px;border-radius:8px;font-size:13px;color:#0f172a;cursor:pointer}
.ml-picker button:hover{background:#f1f5f9}
.ml-picker button.active{background:#dbeafe;color:#1d4ed8;font-weight:700}
.ml-picker-add{border-top:1px solid #e2e8f0 !important;margin-top:4px;padding-top:10px !important;color:#1d4ed8 !important;font-weight:800 !important;background:#eff6ff !important}
.ml-picker-add:hover{background:#dbeafe !important}
.ml-add-backdrop{position:fixed;inset:0;z-index:40000;background:rgba(15,23,42,.55);display:none;align-items:center;justify-content:center;padding:14px}
.ml-add-backdrop.open{display:flex}
.ml-add-dialog{width:min(460px,100%);max-height:88dvh;overflow:auto;background:#fff;border:1px solid #cbd5e1;border-radius:14px;box-shadow:0 22px 60px rgba(15,23,42,.3);padding:14px 16px;font:13px/1.4 Segoe UI,Arial,sans-serif;color:#0f172a}
.ml-add-head{display:flex;align-items:center;justify-content:space-between;margin-bottom:10px}
.ml-add-head strong{font-size:16px}
.ml-add-close{border:none;background:#f1f5f9;border-radius:8px;width:30px;height:30px;font-size:16px;cursor:pointer}
.ml-add-row{display:flex;gap:6px}
.ml-add-input{flex:1;min-width:0;height:38px;padding:0 10px;border:1px solid #cbd5e1;border-radius:8px;font:inherit;font-weight:700;text-transform:uppercase}
.ml-add-input:focus{outline:none;border-color:#2563eb}
.ml-add-btn{height:38px;padding:0 14px;border:none;border-radius:8px;background:#2563eb;color:#fff;font:inherit;font-weight:800;cursor:pointer;white-space:nowrap}
.ml-add-btn:disabled{opacity:.5;cursor:default}
.ml-add-note{font-size:11px;color:#64748b;margin-top:6px}
.ml-add-status{font-size:12px;color:#1d4ed8;margin-top:8px;min-height:18px;font-weight:700}
.ml-add-status.err{color:#b91c1c}
.ml-add-results{margin-top:8px;max-height:220px;overflow:auto;border:1px solid #e2e8f0;border-radius:8px}
.ml-add-results button{display:block;width:100%;text-align:left;border:none;border-bottom:1px solid #f1f5f9;background:#fff;padding:8px 10px;font:inherit;cursor:pointer}
.ml-add-results button:last-child{border-bottom:none}
.ml-add-results button:hover{background:#eff6ff}
.ml-add-results .code{font-weight:900;color:#1d4ed8;margin-right:8px}
.ml-add-results .meta{font-size:11px;color:#64748b}
.ind-wrap{display:none;border-top:1px solid #f1f5f9;background:#fff}
.ind-wrap.open{display:block}
.ind-wrap-head{display:flex;align-items:center;justify-content:space-between;padding:8px 10px 0 10px;font-size:11px;color:#64748b;font-weight:800;text-transform:uppercase}
@media (max-width:1100px){.ml-bottom{grid-template-columns:1fr 1fr;min-height:auto}.ml-trade-zone-sell{grid-column:1}.ml-trade-zone-buy{grid-column:2}}
@media (max-width:700px){html:not(.ml-rotated):not(.ml-desktop-portrait) .ml-widget-value{font-size:16px}html:not(.ml-rotated):not(.ml-desktop-portrait) .ml-speedbar{flex-wrap:wrap}html:not(.ml-rotated):not(.ml-desktop-portrait) .ml-timebar-info{margin-left:0}html:not(.ml-rotated):not(.ml-desktop-portrait) .ml-lev{min-height:24px;font-size:11px}html:not(.ml-rotated):not(.ml-desktop-portrait) .ml-trade-watermark{font-size:12px}}
@media (orientation:portrait){
  /* Запасной портретный вид на случай, если JS не включил поворот.
     При активном повороте страницы эти переопределения (и фиксация виджетов) не действуют. */
  html:not(.ml-rotated):not(.ml-desktop-portrait) .ml-chart-row{gap:4px}
  html:not(.ml-rotated):not(.ml-desktop-portrait) .ml-side-strip{flex:0 0 56px;padding:5px 3px}
  html:not(.ml-rotated):not(.ml-desktop-portrait) .ml-side-strip .ml-zone-label{font-size:9px;top:4px}
  html:not(.ml-rotated):not(.ml-desktop-portrait) .ml-strip-btns{gap:5px;padding-top:18px}
  html:not(.ml-rotated):not(.ml-desktop-portrait) .ml-strip-btns .ml-lev{font-size:12px;border-radius:8px;padding:0 1px}
  html:not(.ml-rotated):not(.ml-desktop-portrait) .ml-bottom{gap:4px;padding:3px 4px;min-height:auto}
  html:not(.ml-rotated):not(.ml-desktop-portrait) .ml-trade-zone{min-height:38px;padding:3px;border-width:1px}
  html:not(.ml-rotated):not(.ml-desktop-portrait) .ml-trade-zone .ml-side{gap:3px;padding:3px}
  html:not(.ml-rotated):not(.ml-desktop-portrait) .ml-lev{min-height:24px;font-size:11px}
  html:not(.ml-rotated):not(.ml-desktop-portrait) .ml-widget{left:auto !important;right:auto !important;width:calc(50% - 62px) !important;min-width:0 !important;max-width:none !important;padding:5px 7px;border-radius:9px}
  html:not(.ml-rotated):not(.ml-desktop-portrait) #widgetTotal,html:not(.ml-rotated):not(.ml-desktop-portrait) #widgetAnnual{left:62px !important}
  html:not(.ml-rotated):not(.ml-desktop-portrait) #widgetPaper,html:not(.ml-rotated):not(.ml-desktop-portrait) #widgetTf,html:not(.ml-rotated):not(.ml-desktop-portrait) #widgetSecTf{right:60px !important}
  html:not(.ml-rotated):not(.ml-desktop-portrait) #widgetTotal,html:not(.ml-rotated):not(.ml-desktop-portrait) #widgetPaper{top:40px !important}
  html:not(.ml-rotated):not(.ml-desktop-portrait) #widgetAnnual,html:not(.ml-rotated):not(.ml-desktop-portrait) #widgetTf{top:94px !important}
  html:not(.ml-rotated):not(.ml-desktop-portrait) #widgetSecTf{top:148px !important}
  html:not(.ml-rotated):not(.ml-desktop-portrait) .ml-paper-body{padding:4px 5px}
  html:not(.ml-rotated):not(.ml-desktop-portrait) .ml-sec-step{width:26px;flex-basis:26px;font-size:12px}
  html:not(.ml-rotated):not(.ml-desktop-portrait) .ml-widget-label{font-size:9px}
  html:not(.ml-rotated):not(.ml-desktop-portrait) .ml-widget-value{font-size:14px}
  html:not(.ml-rotated):not(.ml-desktop-portrait) .ml-widget-sub{font-size:10px;max-width:none !important;white-space:normal}
  html:not(.ml-rotated):not(.ml-desktop-portrait) .ml-menu-toggle{top:6px;left:62px;right:auto;width:34px;height:34px;font-size:20px}
  html:not(.ml-rotated):not(.ml-desktop-portrait) .ml-menu{top:40px;left:62px;right:auto;width:calc(100% - 124px)}
}
.ind-bar{display:flex;gap:8px;align-items:center;flex-wrap:wrap;padding:8px 10px;border-top:1px solid #f1f5f9}
.ind-bar select,.ind-bar input{height:30px;border:1px solid #cbd5e1;border-radius:6px;padding:0 6px;font-size:12px}
.ind-bar input[type=number]{width:72px}
.ind-chips{display:flex;gap:6px;flex-wrap:wrap;align-items:center}
.ind-chip{position:relative;display:inline-flex;gap:4px;align-items:center;padding:2px 8px;border:1px solid #cbd5e1;border-radius:999px;font-size:12px;background:#fff;cursor:default}
.ind-chip .dot{width:10px;height:10px;border-radius:50%;display:inline-block;flex:0 0 auto}
.ind-chip .abbr{font-weight:700;color:#1e293b;white-space:nowrap}
.ind-chip button{border:none;background:none;color:#64748b;cursor:pointer;font-size:14px;line-height:1;padding:0 0 0 2px}
.ind-chip button:hover{color:#dc2626}
.ind-chip[data-hint]:hover::after{content:attr(data-hint);position:absolute;left:0;top:calc(100% + 6px);z-index:30;background:#1f2937;color:#fff;font-size:12px;font-weight:500;line-height:1.35;padding:8px 10px;border-radius:8px;white-space:pre-line;min-width:180px;max-width:320px;box-shadow:0 8px 24px rgba(0,0,0,.18);pointer-events:none}
.ind-chip[data-hint]:hover::before{content:'';position:absolute;left:14px;top:calc(100% + 2px);border:4px solid transparent;border-bottom-color:#1f2937;z-index:31;pointer-events:none}
.ind-empty-hint{font-size:12px;color:#94a3b8}

@media(max-width:900px){.chart-wrap{height:46vh;min-height:240px}.tca{min-width:92px}.info{min-width:130px}.bar{max-width:100%}}
@keyframes btnFlash3{0%,100%{filter:brightness(1);box-shadow:none}16.6%{filter:brightness(1.8);box-shadow:0 0 0 3px rgba(250,204,21,.7)}33.3%{filter:brightness(1);box-shadow:none}50%{filter:brightness(1.8);box-shadow:0 0 0 3px rgba(250,204,21,.7)}66.6%{filter:brightness(1);box-shadow:none}83.3%{filter:brightness(1.8);box-shadow:0 0 0 3px rgba(250,204,21,.7)}} .btn-flash-3{animation:btnFlash3 1.2s ease-in-out 1;}
.btn-flash-once{animation:btnFlashOnce .26s ease-out 1;box-shadow:0 0 0 3px rgba(255,255,255,.85),0 0 18px rgba(250,204,21,.75)!important;filter:brightness(1.2) saturate(1.1)}
@keyframes btnFlashOnce{0%{transform:scale(1);filter:brightness(1)}35%{transform:scale(.985);filter:brightness(1.35)}100%{transform:scale(1);filter:brightness(1)}}
/* Split-график: две панели и заметная подвижная черта посередине. */
.ml-split-wrap{display:flex;width:100%;height:100%;min-height:0;overflow:hidden}
.ml-split-pane{min-width:0;min-height:0;height:100%;overflow:hidden;position:relative;flex:1 1 0%}
#paneSecondary,.ml-split-divider{display:none}
.ml-split-divider{flex:0 0 12px;width:12px;cursor:col-resize;background:linear-gradient(180deg,#334155,#0f172a);border-left:2px solid #94a3b8;border-right:2px solid #94a3b8;box-shadow:0 0 0 1px rgba(15,23,42,.35),0 2px 8px rgba(15,23,42,.25);position:relative;z-index:4;touch-action:none}
.ml-split-divider-grip{position:absolute;left:1px;right:1px;top:50%;height:44px;transform:translateY(-50%);border-radius:6px;background:repeating-linear-gradient(180deg,transparent 0 4px,#e2e8f0 4px 7px,transparent 7px 11px);opacity:.85;pointer-events:none}
.ml-split-wrap.on .ml-split-divider,.ml-split-wrap.on #paneSecondary{display:block}
.ml-split-label{position:absolute;left:0;right:0;top:0;z-index:2;font-size:11px;font-weight:800;color:#334155;padding:2px 6px;background:rgba(255,255,255,.9);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.ml-split-label.secondary{color:#0f766e}
/* Текущий финрез открытой позиции прямо на графике (в верхней центральной части) */
.ml-chart-pnl{position:absolute;z-index:6;left:50%;top:26px;transform:translateX(-50%);display:none;flex-direction:column;align-items:center;gap:2px;pointer-events:none;user-select:none;text-align:center;white-space:nowrap;max-width:calc(100% - 16px)}
.ml-chart-pnl.open{display:flex}
.ml-chart-pnl-main{font-weight:900;line-height:1.05;font-variant-numeric:tabular-nums;letter-spacing:-.01em;text-shadow:0 1px 0 rgba(255,255,255,.95),0 2px 10px rgba(255,255,255,.92)}
.ml-chart-pnl-main.pos{color:rgba(22,163,74,.86)}
.ml-chart-pnl-main.neg{color:rgba(220,38,38,.86)}
.ml-chart-pnl-main.flat{color:rgba(100,116,139,.72)}
.ml-chart-pnl-sub{font-size:12px;font-weight:800;line-height:1.25;font-variant-numeric:tabular-nums;color:rgba(71,85,105,.76);text-shadow:0 1px 0 rgba(255,255,255,.95),0 1px 6px rgba(255,255,255,.9)}
.ml-chart-pnl-sub:empty{display:none}
.ml-chart-pnl-sub.pos{color:rgba(22,163,74,.8)}
.ml-chart-pnl-sub.neg{color:rgba(220,38,38,.8)}
/* Режим экрана: на мобильных/небольших экранах при высоте больше ширины
   поворачиваем всю страницу на 90°, чтобы график и кнопки выстраивались
   вдоль длинной стороны. На больших не-мобильных мониторах (короткая сторона
   >= 1000 px) разрешаем портретный вид без поворота: боковые полосы
   покупки/продажи скрыты, график занимает всю ширину, нижняя панель видна. */
html.ml-rotated,html.ml-rotated body{width:100dvh;height:100dvw;overflow:hidden}
html.ml-rotated .page{position:fixed;left:0;top:0;width:100dvh;height:100dvw;transform:translateX(100dvw) rotate(90deg);transform-origin:0 0}
html.ml-rotated .chart-wrap{height:0;min-height:0}
html.ml-rotated .ml-menu{width:min(360px,calc(100dvh - 24px));max-height:calc(100dvw - 80px)}
html.ml-desktop-portrait,html.ml-desktop-portrait body{width:100%;height:100dvh;overflow:hidden}
html.ml-desktop-portrait .ml-side-strip{display:none !important}
html.ml-desktop-portrait .ml-chart-row{gap:0}
html.ml-desktop-portrait .ml-bottom{display:grid !important}
</style>
<script>(function(){var w=window.innerWidth||0,h=window.innerHeight||0;var small=Math.min(w,h)<760||Math.max(w,h)<1000;var m=window.matchMedia,fine=m&&m('(pointer: fine)').matches,coarse=m&&m('(pointer: coarse)').matches;var sw=window.screen?window.screen.width:w,sh=window.screen?window.screen.height:h;var mobile=/Android|iPhone|iPod|Mobile/i.test(navigator.userAgent||'');var compact=small||((!fine&&(coarse||navigator.maxTouchPoints>0)||mobile)&&Math.min(sw,sh)<768);var desktopPortrait=h>w&&!compact&&Math.min(w,h)>=1000;if(h>w&&!desktopPortrait)document.documentElement.classList.add('ml-rotated');if(desktopPortrait)document.documentElement.classList.add('ml-desktop-portrait');if(compact)document.documentElement.classList.add('ml-compact-trade')})();</script>
</head>
<body>
<div class="page" id="page">

<div class="card chart-card">
  <div class="ml-chart-area chart-wrap" id="chartArea">
    <button class="ml-menu-toggle" onclick="toggleMenu()" title="Меню">⋮</button>
    <div class="ml-widget ml-widget-total" id="widgetTotal" style="left:84px;top:10px" onpointerdown="startWidgetDrag(event,'widgetTotal')">
      <span class="ml-widget-label">Текущий остаток</span>
      <span class="ml-widget-value flat" id="gTotal">0.00</span>
      <span class="ml-widget-sub" id="gTotalPct"></span>
    </div>
    <div class="ml-widget ml-widget-annual" id="widgetAnnual" style="left:84px;top:84px" onpointerdown="startWidgetDrag(event,'widgetAnnual')">
      <span class="ml-widget-label">% годовых</span>
      <span class="ml-widget-value flat" id="annualWidget">—</span>
      <span class="ml-widget-sub" id="holdWidget">Удерж.: —</span>
    </div>
    <button class="ml-widget ml-widget-btn ml-widget-paper" id="widgetPaper" style="left:214px;top:10px" onpointerdown="startWidgetDrag(event,'widgetPaper')" onclick="onWidgetClick(event,'paper')">
      <span class="ml-sec-step ml-sec-step-prev" onclick="stepSecurity(event,-1)" title="Предыдущая бумага">◀</span>
      <span class="ml-paper-body">
        <span class="ml-widget-label">Бумага</span>
        <span class="ml-widget-value" id="widgetPaperValue">—</span>
        <span class="ml-widget-sub">нажмите для выбора</span>
      </span>
      <span class="ml-sec-step ml-sec-step-next" onclick="stepSecurity(event,1)" title="Следующая бумага">▶</span>
    </button>
    <button class="ml-widget ml-widget-btn" id="widgetTf" style="left:214px;top:84px" onpointerdown="startWidgetDrag(event,'widgetTf')" onclick="onWidgetClick(event,'tf')">
      <span class="ml-widget-label">Таймфрейм</span>
      <span class="ml-widget-value" id="widgetTfValue">—</span>
      <span class="ml-widget-sub">нажмите для выбора</span>
    </button>
    <button class="ml-widget ml-widget-btn" id="widgetSecTf" style="left:214px;top:158px" onpointerdown="startWidgetDrag(event,'widgetSecTf')" onclick="onWidgetClick(event,'secTf')">
      <span class="ml-widget-label">Доп. ТФ</span>
      <span class="ml-widget-value" id="widgetSecTfValue">—</span>
      <span class="ml-widget-sub">нажмите для выбора</span>
    </button>
    <div class="ml-picker" id="paperPicker"></div>
    <div class="ml-picker" id="tfPicker"></div>
    <div class="ml-picker" id="secTfPicker"></div>
    <div class="ml-add-backdrop" id="addSecBackdrop" onclick="onAddSecBackdropClick(event)">
      <div class="ml-add-dialog" role="dialog" aria-label="Добавить бумагу">
        <div class="ml-add-head"><strong>… Добавить бумагу</strong><button type="button" class="ml-add-close" onclick="closeAddSecurityForm()" title="Закрыть">✕</button></div>
        <div class="ml-add-row">
          <input class="ml-add-input" id="addSecCodeInp" type="text" placeholder="Код бумаги (SBER, GAZP, ISIN…)" autocomplete="off" spellcheck="false" onkeydown="onAddSecKey(event)" />
          <button type="button" class="ml-add-btn" id="addSecSearchBtn" onclick="searchAddSecurity()">Найти</button>
        </div>
        <div class="ml-add-note">Поиск по коду, названию или ISIN на MOEX (акции, фьючерсы, облигации, валюта, индексы). Загрузятся свечи за обычный период до текущего момента.</div>
        <div class="ml-add-status" id="addSecStatus"></div>
        <div class="ml-add-results" id="addSecResults" style="display:none"></div>
      </div>
    </div>
    <div class="ml-menu" id="mlMenu">
      <div class="ml-menu-head"><strong>Меню</strong><button class="ml-menu-btn" onclick="toggleMenu(false)">✕</button></div>
      <div class="ml-menu-row"><button class="ml-menu-btn primary" onclick="resetMobileView()">Сброс вида по умолчанию</button></div>
      <div class="ml-menu-note" style="margin-top:4px">Масштаб графика: колесо мыши или щипок двумя пальцами (свести — уменьшить, развести — увеличить); двойной клик — сброс.</div>
      <div class="ml-menu-note" id="menuBuildInfo" style="margin-top:6px;color:#475569"></div>
      <!-- Боевой режим: по умолчанию тренажёр. Кнопка "Бой" переключает на реальную торговлю T-Bank API прямо из HTML. -->
      <div class="ml-menu-row" style="margin-top:8px"><button class="ml-menu-btn" id="battleToggleBtn" onclick="toggleBattleModeUI()">Бой</button></div>
      <div class="ml-menu-section" id="battleSection" style="display:none">
        <div class="ml-menu-title">Боевой режим (T-Bank)</div>
        <div class="ml-menu-note" id="battleModeNote">Работает напрямую с T-Bank Invest API из этого HTML (как в MultiLogicTrade). В обычном режиме ничего не меняется: сделки локальные (симуляция).</div>
        <div class="ml-menu-grid" style="margin-top:8px">
          <label class="ml-menu-field" style="grid-column:1/-1"><span>Токен T-Bank</span><input id="battleTokenInp" type="password" placeholder="Вставьте токен один раз" autocomplete="off" /></label>
          <label class="ml-menu-field" style="grid-column:1/-1"><span>Счёт</span><select id="battleAccountSel"><option value="">— сначала загрузите счета —</option></select></label>
        </div>
        <div class="ml-menu-row" style="margin-top:8px">
          <button class="ml-menu-btn" onclick="battleOpenApiCheck()" title="Открыть T-Bank API в браузере для проверки доступа/сертификата">Проверить доступ</button>
          <button class="ml-menu-btn" onclick="loadBattleAccounts()">Загрузить счета</button>
          <button class="ml-menu-btn primary" id="battleEnterBtn" onclick="enterBattleMode()">Войти в бой</button>
        </div>
        <div class="ml-menu-note" id="battleStatus" style="margin-top:8px;color:#475569;white-space:pre-wrap"></div>
      </div>
      <div class="ml-menu-section">
        <div class="ml-menu-title">Индикаторы / сделки</div>
        <div class="ml-menu-row"><button class="ml-menu-btn" id="indToggleBtn" onclick="toggleIndPanel()">Показать индикаторы</button></div>
        <div class="ml-menu-note" id="menuPosInfo">Позиция: нет</div>
        <div class="ml-menu-note" id="menuTradeInfo">Финрез последней: —</div>
      </div>
      <div class="ml-menu-section">
        <div class="ml-menu-title">Сигналы</div>
        <div class="ml-menu-row" style="margin-bottom:8px">
          <button class="ml-menu-btn" id="signalTpBtn" onclick="toggleSignalAuto('tp')"><span id="signalTpCheck">☐</span> TP авто</button>
                    <input id="signalTpPctInp" type="number" step="0.1" min="0" value="${esc(String(data.defaults.signalTpPct ?? 1))}" onchange="setSignalPct('tp',this.value)" style="width:80px;min-height:38px;border:1px solid #cbd5e1;border-radius:8px;padding:0 8px" title="TP, %" />
        </div>
        <div class="ml-menu-row">
          <button class="ml-menu-btn" id="signalSlBtn" onclick="toggleSignalAuto('sl')"><span id="signalSlCheck">☐</span> SL авто</button>
          <button class="ml-menu-btn signal-trail-on" id="signalSlTrailBtn" onclick="toggleSignalTrail('sl')" title="Трейл SL: подтягивать за ценой только вперёд"><span id="signalSlTrailCheck">☑</span> Трейл</button>
          <input id="signalSlPctInp" type="number" step="0.1" min="0" value="${esc(String(data.defaults.signalSlPct ?? 0.5))}" onchange="setSignalPct('sl',this.value)" style="width:80px;min-height:38px;border:1px solid #cbd5e1;border-radius:8px;padding:0 8px" title="SL, %" />
        </div>
      </div>
      <div class="ml-menu-section">
        <div class="ml-menu-title">Анализ</div>
        <div class="ml-menu-row"><button class="ml-menu-btn" onclick="copyRecentPricesJson()">Скопировать цены + настройки (JSON)</button></div>
        <div class="ml-menu-note" id="copyPricesNote">Последние свечи (1м/5м/10м/1ч/1д) + комиссия, SL/TP, параметры экспорта в буфер для анализа.</div>
      </div>
      <div class="ml-menu-section">
        <div class="ml-menu-title">Параметры</div>
        <div class="ml-menu-grid">
          <label class="ml-menu-field"><span>Комиссия, %</span><input id="commInp" type="number" step="0.01" min="0" value="${data.defaults.commissionPct}" onchange="state.commissionPct=+this.value||0;syncSignalLevels();trailSignalLevels(state.battleMode?(state.battleLastPrice||curPrice()):curPrice());maybeAutoCloseBySignal();render()" /></label>
          <label class="ml-menu-field"><span>Задержка, с</span><input id="delayInp" type="number" step="1" min="0" value="${data.defaults.executionDelaySec}" onchange="state.delaySec=Math.max(0,+this.value||0);render()" /></label>
        </div>
      </div>
      <div class="ml-menu-section">
        <div class="ml-menu-title">Вид</div>
        <div class="ml-menu-row"><button class="ml-menu-btn" id="dirBtn" onclick="toggleDirection()">⇄ Направление графика</button></div>
        <div class="ml-menu-row"><button class="ml-menu-btn" onclick="openSecondaryTfPicker()">Доп. ТФ (split)</button></div>
        <div class="ml-menu-note" id="screenInfo" style="margin-top:6px;color:#475569"></div>
      </div>
    </div>
    <div class="ml-chart-row" id="chartRow">
      <div class="ml-side-strip ml-side-strip-sell" id="sellStrip">
        <div class="ml-zone-label ml-zone-label-sell">Продажа</div>
        <div class="ml-strip-btns" id="sellStripBtns"></div>
      </div>
      <div class="ml-split-wrap" id="splitWrap">
        <div class="ml-split-pane" id="panePrimary">
          <div class="ml-split-label" id="primaryLabel"></div>
          <canvas id="chart"></canvas>
          <div class="ml-chart-pnl" id="chartPnlOverlay" title="Текущий финрез открытой позиции">
            <span class="ml-chart-pnl-main flat" id="curPnlValue">—</span>
            <span class="ml-chart-pnl-sub" id="chartPnlPct"></span>
            <span class="ml-chart-pnl-sub" id="chartPnlHold"></span>
            <span class="ml-chart-pnl-sub" id="chartPnlComm"></span>
          </div>
        </div>
        <div class="ml-split-divider" id="splitDivider" onpointerdown="startSplitDrag(event)" title="Перетащите, чтобы изменить соотношение панелей"><div class="ml-split-divider-grip"></div></div>
        <div class="ml-split-pane" id="paneSecondary">
          <div class="ml-split-label secondary" id="secondaryLabel"></div>
          <canvas id="secondaryChart"></canvas>
        </div>
      </div>
      <div class="ml-side-strip ml-side-strip-buy" id="buyStrip">
        <div class="ml-zone-label ml-zone-label-buy">Покупка</div>
        <div class="ml-strip-btns" id="buyStripBtns"></div>
      </div>
    </div>
  </div>

  <div class="ml-speedbar" id="speedBar">
    <div class="ml-speed">
      <span class="ml-speed-label" id="speedLabel">1с</span>
      <input id="speedRange" type="range" min="0" max="0" value="0" oninput="onSpeedRange(+this.value)" />
    </div>
    <button class="ml-start-btn" id="startBtn" onclick="startPause()">Старт</button>
    <span id="battleModeBadge" style="display:none;align-items:center;justify-content:center;min-height:38px;padding:0 14px;border-radius:999px;background:#ea580c;color:#fff;font-weight:800;letter-spacing:.04em;">БОЕВОЙ РЕЖИМ</span>
    <div class="ml-timebar-info"><span id="simInfo">Сим.: 0м</span> · <span id="posInfoTop">Позиция: нет</span></div>
  </div>
  <div class="ind-wrap" id="indWrap">
    <div class="ind-wrap-head"><span>Индикаторы</span></div>
    <div class="ind-bar">
      <span style="font-size:11px;color:#64748b;font-weight:700;text-transform:uppercase;white-space:nowrap">Индикаторы</span>
      <div class="ind-chips" id="indChips"></div>
      <span style="flex:1"></span>
      <select id="indType"></select>
      <input id="indPeriod" type="number" min="2" max="500" value="20" />
      <input id="indDegree" type="number" min="1" max="3" value="2" style="display:none" title="Степень полинома" />
      <input id="indAtrPeriod" type="number" min="1" max="500" value="20" style="display:none" title="Период ATR" />
      <input id="indK" type="number" min="0" step="0.05" value="2.75" style="display:none" title="Ширина канала, k·ATR" />
      <button class="btn" onclick="addIndicator()">Добавить</button>
    </div>
  </div>
  <div class="ml-bottom">
    <div class="ml-trade-zone ml-trade-zone-sell" id="sellZone">
      <div class="ml-zone-label">Продажа</div>
      <span class="ml-trade-watermark">ПРОДАТЬ</span>
      <div class="ml-side ml-side-sell" id="sellLev"></div>
    </div>
    <div class="ml-trade-zone ml-trade-zone-buy" id="buyZone">
      <div class="ml-zone-label">Покупка</div>
      <span class="ml-trade-watermark">КУПИТЬ</span>
      <div class="ml-side ml-side-buy" id="buyLev"></div>
    </div>
  </div>
</div>
<script>
// Диагностика экспортного HTML: показывает ошибку на экране, чтобы пустой экран не был "тихим".
window.addEventListener('error', function(ev){
  try{
    var msg = (ev && ev.message ? ev.message : 'Unknown error') + (ev && ev.filename ? ' @' + ev.filename + ':' + ev.lineno : '');
    console.error('Export runtime error', ev && ev.error || ev);
    var box = document.getElementById('exportErrorBox');
    if(!box){
      box = document.createElement('div');
      box.id = 'exportErrorBox';
      box.style.cssText = 'position:fixed;left:8px;right:8px;bottom:8px;z-index:99999;background:#fee2e2;color:#991b1b;border:1px solid #ef4444;border-radius:10px;padding:10px;font:12px/1.4 monospace;white-space:pre-wrap;max-height:40vh;overflow:auto';
      document.body.appendChild(box);
    }
    box.textContent = 'Ошибка в экспортном HTML: ' + msg + '\\n' + ((ev && ev.error && ev.error.stack) ? ev.error.stack : '');
  }catch(_e){}
});
window.addEventListener('unhandledrejection', function(ev){
  try{
    var r = ev && ev.reason;
    var msg = (r && (r.stack || r.message)) ? (r.stack || r.message) : String(r);
    console.error('Export unhandled rejection', r);
    var box = document.getElementById('exportErrorBox');
    if(!box){ box = document.createElement('div'); box.id='exportErrorBox'; box.style.cssText='position:fixed;left:8px;right:8px;bottom:8px;z-index:99999;background:#fee2e2;color:#991b1b;border:1px solid #ef4444;border-radius:10px;padding:10px;font:12px/1.4 monospace;white-space:pre-wrap;max-height:40vh;overflow:auto'; document.body.appendChild(box); }
    box.textContent = 'Ошибка в экспортном HTML (promise): ' + msg;
  }catch(_e){}
});

const DATA = ${json};

const SPEEDS=[[20,'Макс'],[50,'0.05с'],[100,'0.1с'],[250,'0.25с'],[500,'0.5с'],[1000,'1с'],[2000,'2с'],[3000,'3с'],[5000,'5с'],[10000,'10с']];
const state={
  secId: DATA.defaultSecurityId || (DATA.securities[0]&&DATA.securities[0].id),
  tfId: null,
  tfKey: null,
  tfKind: 'real',
  baseTfId: null,
  composedTargetSec: 300,
  composedBaseSec: 60,
  composedShift: 0,
  baseVisibleCount: 0,
  speedMs: DATA.defaults.speedMs||1000,
  speedIdx: 0,
  menuOpen: false,
  indOpen: false,
  paperPickerOpen: false,
  tfPickerOpen: false,
  commissionPct: +DATA.defaults.commissionPct||0.05,
  delaySec: Math.max(0,+DATA.defaults.executionDelaySec||0),
  depositFraction: (+DATA.defaults.depositFraction > 0 ? +DATA.defaults.depositFraction : 0.1),
  nominalDeposit: 1000000,
  signalTpPct: DATA.defaults.signalTpPct==null ? 1 : Math.max(0, +DATA.defaults.signalTpPct || 0),
  signalSlPct: DATA.defaults.signalSlPct==null ? 0.5 : Math.max(0, +DATA.defaults.signalSlPct || 0),
  // Дефолтные % из настроек: активные % сбрасываются к ним при открытии/закрытии позиции.
  // Ручное перетаскивание SL/TP меняет активный %, а трейл удерживает его до закрытия/нового открытия.
  signalTpPctSetting: DATA.defaults.signalTpPct==null ? 1 : Math.max(0, +DATA.defaults.signalTpPct || 0),
  signalSlPctSetting: DATA.defaults.signalSlPct==null ? 0.5 : Math.max(0, +DATA.defaults.signalSlPct || 0),
  signalTpAuto: DATA.defaults.signalTpAuto!==false,
  signalSlAuto: DATA.defaults.signalSlAuto!==false,
  signalTpTrail: false, // TP trail disabled by design
  signalSlTrail: DATA.defaults.signalSlTrail!==false,
  latestRefreshBusy: false,
  addSecBusy: false,
  addSecCandidates: [],
  playing:false, started:false, finished:false, timer:null,
  playIndex:0, visibleCount:0,
  playbackStartDt: null,
  position:'flat', entryPrice:null, entryIdx:null, entryWallMs:null, entryDt:null, qty:1, entryCommission:0, stopPrice:null, takePrice:null, stopPriceManual:false, takePriceManual:false,
  trades:[], totalPnlMoney:0, lastPnlMoney:null, lastPnlPct:null, pending:null,
  markers:[],
  indicators: (DATA.defaultIndicators||[]).map(x=>({uid:x.uid,type:x.type,period:+x.period||20,color:x.color||'#2563eb',degree:+x.degree||2,atrPeriod:+x.atrPeriod||20,widthK:x.widthK==null?2.75:+x.widthK})),
  indicatorSeries: [],
  reversed: false,
  // --- Дополнительный таймфрейм (split-график) ---
  secondaryTfKey: '',
  secondaryTfSec: null,
  secondaryVisibleCount: 0,
  secondaryAllCandles: [],
  secondaryIndicatorSeries: [],
  splitRatio: 0.5,
  secTfPickerOpen: false,
  signalCloseFlash: null,
  // ---- Боевой режим (T-Bank) для экспортированного HTML ----
  // По умолчанию режим тренажёра. Боевой режим включается только явно из меню.
  battleMode: false,
  battleBusy: false,
  battleToken: '',
  battleAccounts: [],
  battleAccountId: '',
  battleInstrumentId: null,
  battleQtyLots: 0,
  // Сколько лотов по каждой бумаге тренажёр принял/купил сам: закрываем не больше этого,
  // даже если на счёте T-Bank позиция была докуплена вне тренажёра.
  _battleAcceptedQty: {},
  battleLastPrice: null,
  battlePortfolioBalance: null,
  battleAccountInfo: null,
  _battlePortfolioBalanceAt: 0,
  _battlePollAccount: null,
  _battleInterval: null,
  _battleTfSec: null,
  _battleStartedAt: 0,
};
const LEV_LEVELS = [0.1, 1, 2, 4, 8];
const LEV_SELL = LEV_LEVELS.slice();
const LEV_BUY  = LEV_LEVELS.slice();
function levLabel(l){ return Math.abs(+l - 0.1) < 1e-9 ? '0.1x' : (l + 'x'); }
// Базовый шаг свечи; масштаб (колесо мыши / щипок двумя пальцами) меняет шаг
// и ценовой диапазон, а перетаскивание разделителя по-прежнему меняет только число свечей.
const CANDLE_PX = 7;
const CHART_SIDE_PADS = 64 + 10; // axisPad + sidePad (не зависят от направления графика)
const CHART_ZOOM_MIN = 0.35;
const CHART_ZOOM_MAX = 8;
function clampChartZoom(z){
  const v = Number(z);
  return Number.isFinite(v) ? Math.max(CHART_ZOOM_MIN, Math.min(CHART_ZOOM_MAX, v)) : 1;
}
function chartCandlePx(){ return CANDLE_PX * clampChartZoom(chartGeom.zoom); }
function setChartZoom(z){
  const next = clampChartZoom(z);
  if(Math.abs(next - clampChartZoom(chartGeom.zoom)) < 1e-4) return false;
  chartGeom.zoom = next;
  return true;
}
function chartFitCount(w){
  return Math.max(4, Math.floor(Math.max(1, w - CHART_SIDE_PADS) / chartCandlePx()));
}
const MOBILE_LAYOUT_KEY = 'ml-trainer-export-layout-v1';
let widgetDrag = null;
let suppressWidgetClick = false;
function secData(){ return DATA.securities.find(s=>String(s.id)===String(state.secId)) || DATA.securities[0] || null; }
function secName(){ const s=secData(); return s ? (s.name||('Sec '+s.id)) : '—'; }
function tfOptionsForSec(sec){
  const tfs = sec && Array.isArray(sec.timeframes) ? sec.timeframes.slice().sort((a,b)=>a.sec-b.sec) : [];
  const m1 = tfs.find(t => Number(t.sec)===60 && sec.byTf && sec.byTf[String(t.id)] && (sec.byTf[String(t.id)].candles||[]).length>0);
  const out=[];
  for(const tf of tfs){
    out.push({ kind:'real', key:'real:'+tf.id, tfId:tf.id, sec:Number(tf.sec||0), label:String(tf.tf||('TF '+tf.id)) });
    if(m1 && Number(tf.sec) > 60 && Number(tf.sec) % 60 === 0){
      const ratio=Math.max(1, Math.round(Number(tf.sec||60)/60));
      const maxShifts = Math.min(ratio, 120); // >120 фаз (D1+) подвешивают UI; до H2 покрывается полностью
      for(let shift=0; shift<maxShifts; shift++){
        out.push({ kind:'composed', key:'cmp:'+tf.id+':m1:'+m1.id+':s'+shift, tfId:tf.id, baseTfId:m1.id, sec:Number(tf.sec||0), baseSec:60, shift, label:String(tf.tf||('TF '+tf.id))+' ('+String(m1.tf||'1m')+') ('+shift+')' });
      }
    }
  }
  return out;
}
function currentTfOption(){
  const sec=secData(); const opts=tfOptionsForSec(sec);
  const key = state.tfKey || ('real:'+state.tfId);
  return opts.find(o=>o.key===key) || opts.find(o=>o.kind==='real' && String(o.tfId)===String(state.tfId)) || opts[0] || null;
}
function tfLabel(){ const o=currentTfOption(); if(o) return o.label; const t=tfData(); return t ? (t.tf||('TF '+t.id)) : '—'; }
function isComposedMode(){ return !!(state.tfKind==='composed' && state.baseTfId); }
function composedBaseCandles(){ const sec=secData(); if(!sec||!state.baseTfId) return []; const t=sec.byTf[String(state.baseTfId)]; return t&&Array.isArray(t.candles)?t.candles:[]; }
function aggregateExportCandles(base, targetSec, baseSec, shift){
  if(!Array.isArray(base) || !base.length) return [];
  const ratio=Math.max(1, Math.round((+targetSec||60)/Math.max(1,(+baseSec||60))));
  const bucketMs=(+targetSec||60)*1000;
  const shiftNorm=(( (Math.floor(+shift||0)) % ratio) + ratio) % ratio;
  const shiftMs=shiftNorm * Math.max(1,(+baseSec||60)) * 1000;
  const out=[]; let cur=null; let curBucket=null; let count=0;
  for(const c of base){
    const ms=dtMs(c[0]); if(!Number.isFinite(ms)) continue;
    const shifted = ms - shiftMs;
    const bucket=Math.floor(shifted/bucketMs)*bucketMs;
    if(!cur || bucket!==curBucket || count>=ratio){
      cur=[c[0], +c[1], +c[2], +c[3], +c[4], Math.max(0,+c[5]||0)];
      out.push(cur); curBucket=bucket; count=1;
    } else {
      if(+c[2] > cur[2]) cur[2]=+c[2];
      if(+c[3] < cur[3]) cur[3]=+c[3];
      cur[4]=+c[4];
      cur[5]=(cur[5]||0)+Math.max(0,+c[5]||0);
      cur[0]=c[0];
      count++;
    }
  }
  return out;
}
function secondaryBaseSec(){
  if(isComposedMode()) return Math.max(1, +state.composedBaseSec||60);
  const o=currentTfOption(); return Math.max(1, +(o&&o.sec)||300);
}
function secondaryBaseCandles(){
  if(isComposedMode()) return composedBaseCandles();
  const t=tfData(); return t&&Array.isArray(t.candles)?t.candles:[];
}
function secondaryTfOptionsForSec(sec){
  const tfs = sec && Array.isArray(sec.timeframes) ? sec.timeframes.slice().sort((a,b)=>a.sec-b.sec) : [];
  const base=secondaryBaseSec();
  const out=[]; const seen=new Set();
  for(const tf of tfs){
    const tfSec=Number(tf.sec||0);
    if(tfSec>base && tfSec%base===0 && !seen.has(tfSec)){
      seen.add(tfSec);
      out.push({key:'sec:'+tfSec, sec:tfSec, label:String(tf.tf||('TF '+tf.id))+' (x'+Math.round(tfSec/base)+')'});
    }
  }
  return out;
}
function secondaryAll(){
  if(!state.secondaryTfSec) return [];
  return aggregateExportCandles(secondaryBaseCandles(), state.secondaryTfSec, secondaryBaseSec(), 0);
}
function secondaryCandles(){
  const all=secondaryAll();
  const n=Math.max(0, Math.min(all.length, state.secondaryVisibleCount||0));
  const out=all.slice(0,n).map(c=>c.slice());
  const price=curPrice();
  if(out.length && price!=null) out[out.length-1][4]=price;
  return out;
}
function syncSecondaryVisible(){
  if(!state.secondaryTfSec){ state.secondaryVisibleCount=0; return; }
  const srcCount=isComposedMode() ? (+state.baseVisibleCount||0) : (+state.visibleCount||0);
  const srcSec=isComposedMode() ? Math.max(1,+state.composedBaseSec||60) : secondaryBaseSec();
  const n=Math.floor(srcCount*srcSec/Math.max(1,state.secondaryTfSec));
  state.secondaryVisibleCount=Math.max(0, Math.min(secondaryAll().length, n));
}
function secondaryLabel(){
  if(!state.secondaryTfKey) return '—';
  const o=secondaryTfOptionsForSec(secData()).find(x=>x.key===state.secondaryTfKey);
  return o ? o.label : String(state.secondaryTfKey);
}
function syncSecondarySelection(){
  const opts=secondaryTfOptionsForSec(secData());
  const cur=opts.find(o=>o.key===state.secondaryTfKey);
  if(!cur){ state.secondaryTfKey=''; state.secondaryTfSec=null; }
  else state.secondaryTfSec=cur.sec;
}
function refreshSecondary(){
  syncSecondaryVisible();
  rebuildSecondaryIndicators();
}
function changeSecondaryTf(key){
  const k=String(key||'');
  if(k===String(state.secondaryTfKey||'')) return;
  closePickers();
  if(!k){
    state.secondaryTfKey=''; state.secondaryTfSec=null;
    state.secondaryVisibleCount=0; state.secondaryIndicatorSeries=[];
    render(); return;
  }
  const opt=secondaryTfOptionsForSec(secData()).find(o=>o.key===k);
  if(!opt) return;
  state.secondaryTfKey=opt.key; state.secondaryTfSec=opt.sec;
  refreshSecondary(); render();
}
function openSecondaryTfPicker(){
  state.secTfPickerOpen=true; state.tfPickerOpen=false; state.paperPickerOpen=false; syncPickers();
}
function syncSplit(){
  const wrap=document.getElementById('splitWrap'); if(!wrap) return;
  const on=!!state.secondaryTfSec;
  wrap.classList.toggle('on', on);
  const p=document.getElementById('panePrimary'), q=document.getElementById('paneSecondary'), d=document.getElementById('splitDivider');
  if(p){ p.style.flex = on ? (state.splitRatio+' 1 0%') : '1 1 100%'; p.style.order=state.reversed?'3':'1'; p.style.width = on ? '' : '100%'; }
  if(d){ d.style.order='2'; d.style.display = on ? '' : 'none'; }
  if(q){ q.style.flex=(1-state.splitRatio)+' 1 0%'; q.style.order=state.reversed?'1':'3'; q.style.display = on ? '' : 'none'; }
  const pl=document.getElementById('primaryLabel'), sl=document.getElementById('secondaryLabel');
  if(pl) pl.textContent=tfLabel();
  if(sl) sl.textContent=on?secondaryLabel():'';
  const cw=document.getElementById('secCountWrap'); if(cw) cw.style.display=on?'':'none';
  const cc=document.getElementById('secCount'); if(cc) cc.textContent=state.secondaryVisibleCount+'/'+secondaryAll().length;
}
function startSplitDrag(ev){
  if(!state.secondaryTfSec) return;
  ev.preventDefault(); ev.stopPropagation();
  const wrap=document.getElementById('splitWrap'); if(!wrap) return;
  const startX=localPoint(ev, wrap).x; const start=state.splitRatio;
  const move=e=>{
    state.splitRatio=Math.max(0.2, Math.min(0.8, start+(localPoint(e, wrap).x-startX)/Math.max(1,wrap.clientWidth)));
    syncSplit(); drawChartAll();
  };
  const up=()=>{
    window.removeEventListener('pointermove',move);
    window.removeEventListener('pointerup',up);
    window.removeEventListener('pointercancel',up);
  };
  window.addEventListener('pointermove',move);
  window.addEventListener('pointerup',up);
  window.addEventListener('pointercancel',up);
}
function normalizedDepositFraction(){ const f=+state.depositFraction; if(!Number.isFinite(f)||f<=0) return 0.1; return Math.min(1,f); }
/**
 * Order sizing semantics (agreed 2026-12):
 * - Big Купить/Продать button = base 10% of deposit (depositFraction, default 0.1).
 * - Leverage buttons: 0.1x = 10% deposit (minimum), 1x = 100%, 2x = 200%, ...
 * In battle mode deposit base is real T-Bank account balance; in simulator it's nominalDeposit.
 */
function baseOrderFraction(){ return normalizedDepositFraction(); }
function leveragedFraction(lev){
  if(lev==='base' || lev==null || lev===0) return baseOrderFraction();
  const n=+lev;
  if(!Number.isFinite(n) || n<=0) return baseOrderFraction();
  return n; // 0.1x => 10% депозита (минимальное плечо), 1x => 100%, 8x => 800%
}
function leverageTitle(lev){
  if(lev==='base' || lev==null || lev===0) return 'Базовый вход: ' + Math.round(baseOrderFraction()*100) + '% депозита';
  const n=+lev;
  const pct=Math.round(n*100);
  return 'Размер входа: ' + pct + '% депозита ('+levLabel(n)+')';
}
function canTradeNow(){
  if(curPrice()==null) return false;
  if(state.battleMode) return true; // занятость заявки проверяется в placeBattleOrder, кнопки не отключаются
  return true; // клик по кнопке сам запустит воспроизведение / заменит отложенную заявку
}
function tfData(){ const sec=secData(); return sec ? (sec.byTf[String(state.tfId)] || null) : null; }
function candles(){
  if(isComposedMode()){
    const base=composedBaseCandles();
    const n=Math.max(0, Math.min(base.length, +state.baseVisibleCount||0));
    return aggregateExportCandles(base.slice(0,n), state.composedTargetSec||300, state.composedBaseSec||60, state.composedShift||0);
  }
  const t=tfData(); return t?t.candles:[];
}
function allCandlesForMode(){
  if(isComposedMode()){
    return aggregateExportCandles(composedBaseCandles(), state.composedTargetSec||300, state.composedBaseSec||60, state.composedShift||0);
  }
  const t=tfData(); return t?(t.candles||[]):[];
}
function totalBaseCount(){ return isComposedMode() ? composedBaseCandles().length : ((tfData()&&tfData().candles?tfData().candles.length:0)); }
function curC(){ const c=candles(); return c[state.visibleCount-1]||null; }
function curPrice(){
  if(state.battleMode){
    const lp=Number(state.battleLastPrice);
    if(Number.isFinite(lp) && lp>0) return lp;
  }
  const c=curC(); return c?+c[4]:null;
}
function battleTfInterval(tfSec){
  const s=Number(tfSec)||0;
  if(s<=60) return 'CANDLE_INTERVAL_1_MIN';
  if(s<=120) return 'CANDLE_INTERVAL_2_MIN';
  if(s<=180) return 'CANDLE_INTERVAL_3_MIN';
  if(s<=300) return 'CANDLE_INTERVAL_5_MIN';
  if(s<=600) return 'CANDLE_INTERVAL_10_MIN';
  if(s<=900) return 'CANDLE_INTERVAL_15_MIN';
  if(s<=1800) return 'CANDLE_INTERVAL_30_MIN';
  if(s<=3600) return 'CANDLE_INTERVAL_HOUR';
  if(s<=7200) return 'CANDLE_INTERVAL_2_HOUR';
  if(s<=14400) return 'CANDLE_INTERVAL_4_HOUR';
  if(s<=86400) return 'CANDLE_INTERVAL_DAY';
  if(s<=604800) return 'CANDLE_INTERVAL_WEEK';
  return 'CANDLE_INTERVAL_MONTH';
}
function battleQToNum(q){
  if(q==null) return NaN;
  if(typeof q==='number') return q;
  const units = Number(q.units||0);
  const nano = Number(q.nano||0);
  return units + nano/1e9;
}
function battleIso(ms){ return new Date(ms).toISOString(); }
function battleMoneyValueRub(v){
  if(v==null) return null;
  if(typeof v === 'number') return Number.isFinite(v) ? v : null;
  // T-Bank возвращает quantity (лоты) и суммы как строки int64 — без этого
  // реальная позиция счёта читалась как 0 и не подхватывалась в бою.
  if(typeof v === 'string'){ const s=v.trim(); if(!s) return null; const n=Number(s); return Number.isFinite(n) ? n : null; }
  const units = Number(v.units ?? v.units?.value ?? 0);
  const nano = Number(v.nano ?? 0);
  const n = (Number.isFinite(units)?units:0) + (Number.isFinite(nano)?nano:0)/1e9;
  return Number.isFinite(n) ? n : null;
}
function battleNum(v){ return battleMoneyValueRub(v); }
function battleRubFromMoney(list){
  if(!Array.isArray(list)) return null;
  const rub = list.find(m => String(m.currency||'').toUpperCase()==='RUB') || list[0];
  return battleNum(rub);
}
function battleInfo(){ return state.battleMode && state.battleAccountInfo ? state.battleAccountInfo : null; }
function battleEquity(){
  const info = battleInfo(); if(!info) return null;
  const v = Number.isFinite(info.totalPortfolio) ? info.totalPortfolio
    : Number.isFinite(info.cashRub) ? info.cashRub : info.cashPortfolio;
  return Number.isFinite(v) ? v : null;
}
function battleCash(){
  const info = battleInfo(); if(!info) return null;
  return Number.isFinite(info.cashRub) ? info.cashRub
    : Number.isFinite(info.cashPortfolio) ? info.cashPortfolio
    : Number.isFinite(info.totalPortfolio) ? info.totalPortfolio : null;
}
function battleDayPnl(){
  const info = battleInfo(); if(!info) return 0;
  if(Number.isFinite(info.dayYieldRub)) return info.dayYieldRub;
  const eq = battleEquity();
  if(eq != null && Number.isFinite(info.initialBalance)) return eq - info.initialBalance;
  return 0;
}
function battleInstrumentKey(){
  const sec = secData();
  return String(state.battleAccountId || '') + '|' + String(
    state._battleInstrumentIdUsed || state.battleInstrumentId || state._battleInstrumentFigi ||
    (sec && (sec.name || sec.code)) || ''
  );
}
function battleInstrumentMatch(item, info){
  const uid = state._battleInstrumentIdUsed || state.battleInstrumentId || '';
  const figi = state._battleInstrumentFigi || '';
  const ticker = String(state._battleInstrumentTicker || '').toUpperCase();
  const sec = secData();
  const name = String((sec && (sec.name || sec.code || sec.ticker)) || '').toUpperCase();
  const iUid = String(item?.instrumentUid || item?.instrument_uid || item?.uid || '');
  const iFigi = String(item?.figi || '');
  const iTicker = String(item?.ticker || '').toUpperCase();
  if(uid && iUid && iUid === uid) return true;
  if(figi && iFigi && iFigi === figi) return true;
  if(ticker && iTicker && iTicker === ticker) return true;
  if(name && iTicker && iTicker === name) return true;
  return false;
}
function battleCurrentPosition(info){
  if(!info) return null;
  const pos = (info.positions || []).find(p => battleInstrumentMatch(p, info));
  if(!pos) return null;
  // В T-Bank quantity / quantityLots — число лотов (строка int64 или MoneyValue).
  const qty = battleNum(pos.quantityLots ?? pos.quantity_lots ?? pos.quantity);
  if(!Number.isFinite(qty) || Math.abs(qty) < 1e-9) return null;
  const avgPrice = battleNum(pos.averagePositionPrice ?? pos.average_position_price);
  const curPrice = battleNum(pos.currentPrice ?? pos.current_price);
  let unrealized = battleNum(pos.expectedYield ?? pos.expected_yield);
  if(!Number.isFinite(unrealized) && Number.isFinite(avgPrice) && Number.isFinite(curPrice)){
    const lot = Math.max(1, Number(state._battleInstrumentLot) || 1);
    unrealized = (curPrice - avgPrice) * qty * lot;
  }
  // Дата открытия позиции берётся из реальных операций по счёту, а не из симуляции.
  let openDt = null;
  const ops = (info.operations || []).filter(o => battleInstrumentMatch(o, info))
    .slice().sort((a,b)=>String(a.date||'').localeCompare(String(b.date||'')));
  for(const o of ops){
    const t = String(o.operationType || o.operation_type || '');
    if(/BUY|SELL/.test(t) && o.date){ openDt = o.date; break; }
  }
  const holdMs = openDt && Number.isFinite(Date.parse(openDt)) ? Math.max(0, Date.now() - Date.parse(openDt)) : null;
  return {
    side: qty > 0 ? 'long' : 'short',
    qty: Math.abs(qty),
    avgPrice: Number.isFinite(avgPrice) ? avgPrice : null,
    unrealized: Number.isFinite(unrealized) ? unrealized : 0,
    openDt, holdMs
  };
}
function syncBattleStateFromAccount(){
  const info = battleInfo(); if(!info) return;
  const pos = battleCurrentPosition(info);
  const key = battleInstrumentKey();
  const acc = state._battleAcceptedQty || (state._battleAcceptedQty = {});
  if(pos){
    const qtyLots = Math.max(1, Math.round(pos.qty));
    const known = acc[key];
    if(!known || known.side !== pos.side || !(known.lots > 0)){
      // Позиция уже есть на боевом счёте (в т.ч. набранная партиями) — принимаем её.
      acc[key] = { side: pos.side, lots: qtyLots };
    } else if(qtyLots < known.lots){
      known.lots = qtyLots; // внешнее частичное закрытие уменьшает принятый объём
    }
    state.battleQtyLots = qtyLots;
    state.position = pos.side;
    // Закрываем не больше того, что принял/купил тренажёр, игнорируя докупку вне него.
    state.qty = Math.max(1, Math.min(qtyLots, acc[key].lots));
    state.entryPrice = pos.avgPrice;
    state.entryCommission = 0;
    state.entryDt = pos.openDt;
    state.entryIdx = state.visibleCount > 0 ? state.visibleCount - 1 : null;
  } else {
    delete acc[key];
    state.battleQtyLots = 0;
    state.position = 'flat';
    state.qty = 1;
    state.entryPrice = null;
    state.entryDt = null;
    state.entryIdx = null;
  }
  state.stopPriceManual=false; state.takePriceManual=false;
  syncSignalLevels();
  trailSignalLevels(state.battleLastPrice || curPrice());
}
async function loadBattleAccountInfo(force){
  const accId = state.battleAccountId || ((document.getElementById('battleAccountSel')||{}).value) || battleLoadAccount();
  if(!accId) return null;
  const prev = state.battleAccountInfo;
  const now = Date.now();
  if(!force && prev && prev.accountId === accId && (now - prev.fetchedAt) < 8000) return prev;
  const info = {
    accountId: accId, fetchedAt: now,
    totalPortfolio: prev && prev.accountId === accId ? prev.totalPortfolio : null,
    cashPortfolio: prev && prev.accountId === accId ? prev.cashPortfolio : null,
    cashRub: prev && prev.accountId === accId ? prev.cashRub : null,
    dayYieldRub: prev && prev.accountId === accId ? prev.dayYieldRub : null,
    dayYieldPct: prev && prev.accountId === accId ? prev.dayYieldPct : null,
    expectedYieldPct: prev && prev.accountId === accId ? prev.expectedYieldPct : null,
    initialBalance: prev && prev.accountId === accId ? prev.initialBalance : null,
    positions: prev && prev.accountId === accId ? (prev.positions || []) : [],
    operations: prev && prev.accountId === accId ? (prev.operations || []) : [],
    operationsAt: prev && prev.accountId === accId ? (prev.operationsAt || 0) : 0,
  };
  try{
    const data = await tbankRequest('tinkoff.public.invest.api.contract.v1.OperationsService/GetPortfolio', { accountId: accId, currency: 'RUB' });
    const total = battleNum(data?.totalAmountPortfolio ?? data?.total_amount_portfolio);
    const cash = battleNum(data?.totalAmountCurrencies ?? data?.total_amount_currencies);
    const dayYield = battleNum(data?.dailyYield ?? data?.daily_yield);
    const dayRel = battleNum(data?.dailyYieldRelative ?? data?.daily_yield_relative);
    const expYield = battleNum(data?.expectedYield ?? data?.expected_yield);
    if(Number.isFinite(total)) info.totalPortfolio = total;
    if(Number.isFinite(cash)) info.cashPortfolio = cash;
    if(Number.isFinite(dayYield)) info.dayYieldRub = dayYield;
    if(Number.isFinite(dayRel)) info.dayYieldPct = dayRel;
    if(Number.isFinite(expYield)) info.expectedYieldPct = expYield;
    if(Array.isArray(data?.positions)) info.positions = data.positions;
  }catch(e){ console.warn('battle GetPortfolio', e); }
  try{
    const data = await tbankRequest('tinkoff.public.invest.api.contract.v1.OperationsService/GetWithdrawLimits', { accountId: accId });
    const money = Array.isArray(data?.money) ? data.money : (Array.isArray(data?.moneys) ? data.moneys : []);
    const v = battleRubFromMoney(money);
    if(Number.isFinite(v)) info.cashRub = v;
  }catch(e){ console.warn('battle GetWithdrawLimits', e); }
  // Операции за день нужны для времени открытия реальной позиции; обновляем реже.
  if(force || !info.operationsAt || (now - info.operationsAt) > 60000){
    try{
      const from = new Date(now - 24 * 3600 * 1000).toISOString();
      const to = new Date(now + 60 * 1000).toISOString();
      const data = await tbankRequest('tinkoff.public.invest.api.contract.v1.OperationsService/GetOperations', {
        accountId: accId, from, to, state: 'OPERATION_STATE_EXECUTED'
      });
      if(Array.isArray(data?.operations)) info.operations = data.operations;
      info.operationsAt = now;
    }catch(e){ console.warn('battle GetOperations', e); }
  }
  const equity = Number.isFinite(info.totalPortfolio) ? info.totalPortfolio
    : Number.isFinite(info.cashRub) ? info.cashRub : info.cashPortfolio;
  if(!Number.isFinite(info.initialBalance) && Number.isFinite(equity)) info.initialBalance = equity;
  state.battleAccountInfo = info;
  state.battlePortfolioBalance = Number.isFinite(equity) ? equity : null;
  state._battlePortfolioBalanceAt = info.fetchedAt;
  syncBattleStateFromAccount();
  return info;
}
async function loadBattlePortfolioBalance(force){
  const info = await loadBattleAccountInfo(force);
  return info ? battleEquity() : null;
}
function battleCandleToRow(c){
  if(!c || !c.time) return null;
  const d = new Date(c.time);
  if(Number.isNaN(d.getTime())) return null;
  // Важно: сохраняем локальное время (как в экспортных свечах), а не UTC.
  // Иначе подсветка торговой сессии и метки времени сдвигаются (UTC показывается как локальное).
  const p=n=>String(n).padStart(2,'0');
  const dt = d.getFullYear()+'-'+p(d.getMonth()+1)+'-'+p(d.getDate())+' '+p(d.getHours())+':'+p(d.getMinutes())+':'+p(d.getSeconds());
  const o=battleQToNum(c.open), h=battleQToNum(c.high), l=battleQToNum(c.low), cl=battleQToNum(c.close);
  const v = Number(c.volume||0);
  if(![o,h,l,cl].every(Number.isFinite)) return null;
  return [dt,o,h,l,cl,Number.isFinite(v)?v:0];
}
function battleSetCandles(rows, keepVisibleToEnd){
  const t = tfData();
  if(!t) return;
  t.candles = rows;
  const max = rows.length;
  // В боевом режиме график всегда должен быть заполнен последними свечами;
  // старый visibleCount тренажёра/предыдущего инструмента мог оставаться маленьким.
  if(state.battleMode || keepVisibleToEnd || state.visibleCount > max || state.visibleCount === 0){
    state.visibleCount = max;
  } else {
    state.visibleCount = Math.min(state.visibleCount, max);
  }
  state.playIndex = state.visibleCount;
  // Боевые свечи приходят из T-Bank и не совпадают по датам/длине с экспортными:
  // индикаторы (в т.ч. KELTNER) должны пересчитываться по новым свечам.
  rebuildIndicators();
}
function battleCandleChunkMs(interval){
  if(interval === 'CANDLE_INTERVAL_DAY' || interval === 'CANDLE_INTERVAL_WEEK' || interval === 'CANDLE_INTERVAL_MONTH') return 365*24*3600*1000;
  if(interval === 'CANDLE_INTERVAL_HOUR' || interval === 'CANDLE_INTERVAL_2_HOUR' || interval === 'CANDLE_INTERVAL_4_HOUR') return 7*24*3600*1000;
  return 24*3600*1000; // minute candles: T-Bank limits request period to 1 day
}
async function fetchBattleCandlesRange(instrumentId, interval, fromMs, toMs){
  const out=[];
  const chunkMs = battleCandleChunkMs(interval);
  let cursor = fromMs;
  const end = Math.max(fromMs, toMs);
  let guard = 0;
  while(cursor < end && guard < 60){
    guard++;
    const chunkEnd = Math.min(end, cursor + chunkMs);
    const body = { instrumentId, interval, from: battleIso(cursor), to: battleIso(chunkEnd) };
    const data = await tbankRequest('tinkoff.public.invest.api.contract.v1.MarketDataService/GetCandles', body);
    const raw = Array.isArray(data && data.candles) ? data.candles : [];
    out.push(...raw);
    cursor = chunkEnd;
  }
  return out;
}

async function loadBattleCandles(showStatus){
  if(!state.battleMode) return;
  const sec = secData(); const t = tfData();
  if(!sec || !t){ throw new Error('Не выбрана бумага/таймфрейм.'); }
  // При смене бумаги/таймфрейма в бою сразу убираем старые свечи,
  // чтобы не было иллюзии «живого» графика от предыдущего инструмента.
  if(showStatus && t && Array.isArray(t.candles) && t.candles.length){
    t.candles = [];
    state.visibleCount = 0; state.playIndex = 0;
    rebuildIndicators();
    render();
  }
  const instrumentId = await resolveBattleInstrumentId();
  const tfSec = Number(t.sec || t.tfSec || 300);
  const bars = 220;
  const now = Date.now();
  const fromMs = now - (tfSec * Math.max(bars, 400) * 1000);
  const interval = battleTfInterval(tfSec);
  if(showStatus) battleSetStatus('Загружаю свечи из T-Bank...', false);

  let raw = [];
  try {
    raw = await fetchBattleCandlesRange(instrumentId, interval, fromMs, now + 60*1000);
  } catch(e) {
    const figi = state._battleInstrumentFigi;
    if(figi && figi !== instrumentId){
      raw = await fetchBattleCandlesRange(figi, interval, fromMs, now + 60*1000);
    } else {
      throw e;
    }
  }

  // Fallback: some instruments/accounts return candles by FIGI more reliably.
  if(!raw.length){
    const figi = state._battleInstrumentFigi;
    if(figi && figi !== instrumentId){
      try {
        raw = await fetchBattleCandlesRange(figi, interval, fromMs, now + 60*1000);
      } catch(_) { /* keep empty */ }
    }
  }
  // Fallback for illiquid periods: request a wider window (chunked).
  if(!raw.length){
    const lookbackSec = Math.max(tfSec * 1500, 14 * 24 * 3600);
    const fromWide = now - lookbackSec * 1000;
    try {
      raw = await fetchBattleCandlesRange(instrumentId, interval, fromWide, now + 60*1000);
    } catch(_) { raw = []; }
    if(!raw.length){
      const figi = state._battleInstrumentFigi;
      if(figi && figi !== instrumentId){
        try { raw = await fetchBattleCandlesRange(figi, interval, fromWide, now + 60*1000); } catch(_) { /* keep empty */ }
      }
    }
  }
  // Last fallback: try daily candles for illiquid instruments so battle can still open.
  let usedInterval = interval;
  let usedTfSec = tfSec;
  if(!raw.length && tfSec < 86400){
    const fromDay = now - 365 * 24 * 3600 * 1000;
    try {
      raw = await fetchBattleCandlesRange(instrumentId, 'CANDLE_INTERVAL_DAY', fromDay, now + 60*1000);
      if(raw.length){ usedInterval = 'CANDLE_INTERVAL_DAY'; usedTfSec = 86400; }
    } catch(_) {}
    if(!raw.length){
      const figi = state._battleInstrumentFigi;
      if(figi && figi !== instrumentId){
        try {
          raw = await fetchBattleCandlesRange(figi, 'CANDLE_INTERVAL_DAY', fromDay, now + 60*1000);
          if(raw.length){ usedInterval = 'CANDLE_INTERVAL_DAY'; usedTfSec = 86400; }
        } catch(_) {}
      }
    }
  }
  const rows = raw.map(battleCandleToRow).filter(Boolean).sort((a,b)=>String(a[0]).localeCompare(String(b[0])));
  const dedup = [];
  let lastDt = null;
  for(const r of rows){ if(r[0]===lastDt){ dedup[dedup.length-1]=r; } else { dedup.push(r); lastDt=r[0]; } }
  if(!dedup.length){
    const ticker = state._battleInstrumentTicker || (sec.name || '');
    const idInfo = instrumentId ? (' uid=' + instrumentId) : '';
    const figiInfo = state._battleInstrumentFigi ? (' figi=' + state._battleInstrumentFigi) : '';
    throw new Error('T-Bank не вернул свечи по инструменту ' + ticker + idInfo + figiInfo + ' (interval=' + interval + ', tf=' + tfSec + 's). Проверьте, что это тот тикер в T-Bank, и попробуйте другой таймфрейм (например 1h/1d).');
  }
  battleSetCandles(dedup, true);
  state._battleInterval = usedInterval;
  state._battleTfSec = usedTfSec;
  state.started = true;
  state.playing = false;
  state.finished = false;
  state.playbackStartDt = dedup[0] ? dedup[0][0] : null;
  refreshSecondary();
  render();
  const fallbackNote = (usedInterval !== interval) ? ' ВНИМАНИЕ: для выбранного ТФ свечей нет, загружены дневные свечи.' : '';
  if(showStatus) battleSetStatus('БОЕВОЙ РЕЖИМ. Загружено свечей ' + dedup.length + ' из T-Bank. Торговля активна (Старт не нужен).' + fallbackNote, false);
  return dedup.length;
}
const BATTLE_PRICE_POLL_MS = 5000;
async function loadBattleLastPrice(){
  if(!state.battleMode) return null;
  const instrumentId = await resolveBattleInstrumentId();
  if(!instrumentId) return null;
  let data;
  try {
    data = await tbankRequest('tinkoff.public.invest.api.contract.v1.MarketDataService/GetLastPrices', { instrumentId: [instrumentId] });
  } catch(e) {
    const figi = state._battleInstrumentFigi;
    if(!figi || figi === instrumentId) throw e;
    data = await tbankRequest('tinkoff.public.invest.api.contract.v1.MarketDataService/GetLastPrices', { figi: [figi] });
  }
  const arr = Array.isArray(data && (data.lastPrices || data.last_prices)) ? (data.lastPrices || data.last_prices) : [];
  const hit = arr.find(x => String(x.instrumentId || x.figi || '') === String(instrumentId)) || arr[0];
  const price = battleQToNum(hit && hit.price);
  if(!Number.isFinite(price) || price <= 0) return null;
  state.battleLastPrice = price;
  // Трейл SL/TP в боевом режиме должен двигаться вместе с каждой новой ценой (~5 с),
  // не дожидаясь обновления свечей таймфрейма. Реальные заявки этим не закрываются.
  trailSignalLevels(price);
  return price;
}
// Инкрементальная догрузка последних свечей: в боевом режиме график всегда рисует актуальные свечи T-Bank,
// а не экспортные свечи тренажёра.
async function loadBattleLatestCandles(){
  if(!state.battleMode) return 0;
  const t = tfData(); if(!t) return 0;
  const instrumentId = state._battleInstrumentIdUsed || state.battleInstrumentId || state._battleInstrumentFigi;
  if(!instrumentId) return 0;
  const interval = state._battleInterval || battleTfInterval(Number(t.sec || t.tfSec || 300));
  const tfSec = Math.max(60, Number(state._battleTfSec || t.sec || t.tfSec || 300));
  const now = Date.now();
  const fromMs = now - Math.max(tfSec * 90, 3600) * 1000;
  const raw = await fetchBattleCandlesRange(instrumentId, interval, fromMs, now + 60*1000);
  const tail = raw.map(battleCandleToRow).filter(Boolean).sort((a,b)=>String(a[0]).localeCompare(String(b[0])));
  if(!tail.length) return 0;
  const byDt = new Map();
  for(const r of (Array.isArray(t.candles) ? t.candles : [])){
    if(r && r[0] && r[0] < tail[0][0]) byDt.set(r[0], r);
  }
  for(const r of tail) byDt.set(r[0], r);
  const merged = Array.from(byDt.values()).sort((a,b)=>String(a[0]).localeCompare(String(b[0])));
  battleSetCandles(merged, true);
  refreshSecondary();
  render();
  return merged.length;
}
function stopBattlePoll(){
  if(state._battlePoll){ clearInterval(state._battlePoll); state._battlePoll=null; }
  if(state._battlePricePoll){ clearInterval(state._battlePricePoll); state._battlePricePoll=null; }
  if(state._battlePollAccount){ clearInterval(state._battlePollAccount); state._battlePollAccount=null; }
}
function startBattlePoll(){
  stopBattlePoll();
  if(!state.battleMode) return;
  // Свечи T-Bank обновляются в ритме таймфрейма (~30 с); цена — чаще (раз в ~5 с)
  // и только для финансовых виджетов; остаток и позиция реального счёта — каждые 10 с.
  state._battlePoll = setInterval(()=>{
    if(!state.battleMode || state.battleBusy) return;
    loadBattleLatestCandles().then(n=>{ if(!n) return loadBattleCandles(false); }).catch(e=>console.warn('battle candle poll', e));
  }, 30000);
  state._battlePricePoll = setInterval(()=>{
    if(!state.battleMode || state.battleBusy) return;
    loadBattleLastPrice().then(price=>{
      if(!state.battleMode || price==null) return;
      // loadBattleLastPrice уже подтянула трейл-уровни по новой цене; перерисовываем линии.
      renderFinanceWidgets();
      drawChartAll();
      maybeAutoCloseBySignal();
    }).catch(e=>console.warn('battle price poll', e));
  }, BATTLE_PRICE_POLL_MS);
  state._battlePollAccount = setInterval(()=>{
    if(!state.battleMode || state.battleBusy) return;
    loadBattleAccountInfo(false).then(()=>{ if(state.battleMode) render(); }).catch(e=>console.warn('battle account poll', e));
  }, 10000);
}
function curDt(){ const c=curC(); return c?c[0]:null; }
function fmtMoney(v){ if(v==null||!Number.isFinite(v)) return '—'; const n=+v; return (n>0?'+':'')+n.toFixed(2); }
function fmtBalance(v){ if(v==null||!Number.isFinite(v)) return '—'; return (+v).toLocaleString('ru-RU',{minimumFractionDigits:2,maximumFractionDigits:2}); }
function fmtPct(v){ if(v==null||!Number.isFinite(v)) return '—'; const n=+v; return (n>0?'+':'')+n.toFixed(2)+'%'; }
function esc(s){ return String(s==null?'':s).replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;').replace(/"/g,'&quot;').replace(/'/g,'&#39;'); }
function fmtPrice(v){ const n=+v; if(!Number.isFinite(n)) return '-'; return n.toLocaleString('ru-RU',{minimumFractionDigits:2,maximumFractionDigits:6}); }
function candleTimeOfDayStyle(hour){
  const keys=[[0,15,35,71],[4,22,51,95],[5.5,70,110,170],[7,255,214,102],[12,255,247,178],[17,255,214,102],[19,70,110,170],[21,22,51,95],[24,15,35,71]];
  const h=((hour%24)+24)%24; let a=keys[0],b=keys[keys.length-1];
  for(let i=0;i<keys.length-1;i++){ if(h>=keys[i][0]&&h<=keys[i+1][0]){ a=keys[i]; b=keys[i+1]; break; } }
  const span=b[0]-a[0]||1; const t=Math.max(0,Math.min(1,(h-a[0])/span)); const sm=t*t*(3-2*t);
  const r=Math.round(a[1]+(b[1]-a[1])*sm), g=Math.round(a[2]+(b[2]-a[2])*sm), bl=Math.round(a[3]+(b[3]-a[3])*sm);
  const lum=(0.2126*r+0.7152*g+0.0722*bl)/255;
  return {bg:'rgb('+r+','+g+','+bl+')', color: lum>0.62?'#1e293b':'#f8fafc', border: lum>0.62?'rgba(15,23,42,.18)':'rgba(255,255,255,.22)'};
}
function isTradingSessionDt(dt, tfSecHint){
  // In battle mode candles are real (T-Bank) - do not tint by MOEX session schedule.
  if(state.battleMode) return true;
  const d = new Date(String(dt).replace(' ','T'));
  if(Number.isNaN(d.getTime())) return true;
  const day = d.getDay(); // 0 Sun, 6 Sat
  if(day===0 || day===6) return false;
  const minutes = d.getHours()*60 + d.getMinutes() + d.getSeconds()/60;
  // Daily/weekly/month candles (MOEX ISS etc.) often come at 00:00:00.
  // Intraday MOEX candles do not use midnight; midnight on a weekday means a daily+ candle.
  const secTf = Number(tfSecHint) || ((typeof tfData==='function' && tfData() && +tfData().sec) ? (+tfData().sec) : 0);
  const isMidnight = d.getHours()===0 && d.getMinutes()===0 && d.getSeconds()===0;
  if(isMidnight && secTf >= 86400) return true;
  if(isMidnight && secTf === 0) return true;
  // MOEX equity intraday main session: 10:00-18:40 MSK. Non-trading shown as light gray.
  return minutes >= 10*60 && minutes < 18*60 + 40;
}
function updateCandleTimeBadge(){
  const el=document.getElementById('candleTimeBadge');
  const bar=document.getElementById('chartMetaBar');
  if(!el) return;
  const c=candles(); const i=state.visibleCount-1;
  if(!c.length||i<0||i>=c.length){
    el.textContent='';
    if(bar){ bar.style.backgroundColor=''; bar.style.color=''; bar.style.borderColor=''; bar.classList.toggle('time-at-left', !!state.reversed); }
    return;
  }
  const dt=c[i][0]; const d=new Date(dt);
  if(Number.isNaN(d.getTime())){
    el.textContent=String(dt);
    if(bar){ bar.style.backgroundColor=''; bar.style.color=''; bar.style.borderColor=''; bar.classList.toggle('time-at-left', !!state.reversed); }
    return;
  }
  const hh=String(d.getHours()).padStart(2,'0'), mm=String(d.getMinutes()).padStart(2,'0');
  const dd=String(d.getDate()).padStart(2,'0'), mo=String(d.getMonth()+1).padStart(2,'0');
  const simEl=simElapsedStr();
  el.textContent=dd+'.'+mo+' '+hh+':'+mm + (simEl && simEl!=='-' ? ' · '+simEl : '');
  const st=candleTimeOfDayStyle(d.getHours()+d.getMinutes()/60+d.getSeconds()/3600);
  if(bar){ bar.style.backgroundColor=st.bg; bar.style.color=st.color; bar.style.borderColor=st.border; bar.classList.toggle('time-at-left', !!state.reversed); }
}
function fmtHold(ms,bars){ const hasBars=Number.isFinite(bars)&&bars>=0; const hasMs=ms!=null&&Number.isFinite(ms)&&ms>=0; if(!hasBars && !hasMs) return '—'; let t=''; if(hasMs){ const s=Math.floor(ms/1000); if(s<60) t=s+' сек'; else { const m=Math.floor(s/60); if(m<60) t=m+' мин '+(s%60)+' сек'; else { const h=Math.floor(m/60); if(h<24) t=h+' ч '+(m%60)+' мин'; else { const d=Math.floor(h/24); t=d+' д '+(h%24)+' ч'; } } } }
  if(hasBars && t) return bars+' св. · '+t;
  if(hasBars) return bars+' св.';
  return t; }

function simElapsedStr(){
  const cur=curDt(); const start=state.playbackStartDt;
  if(!start||!cur) return '-';
  const ms=dtMs(cur)-dtMs(start);
  if(!Number.isFinite(ms)||ms<0) return '-';
  return fmtHold(ms, NaN);
}
function pnlClass(v){ return v>0?'pos':v<0?'neg':'flat'; }
function pnlWidgetScale(value, mode){
  const abs = Math.abs(Number(value));
  if(!Number.isFinite(abs) || abs<=0) return 1;
  const ref = mode==='pct' ? 30 : Math.max(1, (+DATA.deposit||100000) * 0.2);
  const t = Math.max(0, Math.min(1, abs / ref));
  return 1 + t * 0.5;
}
function applyPnlWidgetStyle(el, value, mode){
  if(!el) return;
  const s = pnlWidgetScale(value, mode);
  el.style.fontSize = (18*s).toFixed(0)+'px';
  el.style.paddingTop = (2 + (s-1)*8).toFixed(0)+'px';
  el.style.paddingBottom = (2 + (s-1)*8).toFixed(0)+'px';
  el.style.lineHeight = '1.05';
}
// Рост крупного финреза на графике ограничен 2× от базового размера.
function chartPnlScale(value){
  const abs = Math.abs(Number(value));
  if(!Number.isFinite(abs) || abs<=0) return 1;
  const base = depositBase();
  const ref = Math.max(1, (Number.isFinite(base) && base>0 ? base : (+DATA.deposit||100000)) * 0.2);
  return 1 + Math.min(1, abs / ref);
}
function chartPnlBaseFont(){
  const w = window.innerWidth || 1000, h = window.innerHeight || 1000;
  return Math.min(w, h) < 700 ? 22 : 30;
}
function dtMs(dt){ const t=Date.parse(String(dt).replace(' ','T')); return Number.isFinite(t)?t:NaN; }
function depositBase(){
  // В боевом режиме база расчётов — реальный остаток счёта, а не фейковый миллион тренажёра.
  if(state.battleMode){
    const info=battleInfo();
    const base=(info && Number.isFinite(info.initialBalance) && info.initialBalance>0) ? info.initialBalance : battleEquity();
    return Number.isFinite(base) && base>0 ? base : null;
  }
  const b=Number(state.nominalDeposit); return Number.isFinite(b)&&b>0?b:1000000;
}
function commission(price,qty){ return price*qty*(Math.max(0,state.commissionPct)/100); }
// Комиссия продажи/закрытия по цене выхода — вторая часть двойной комиссии тренажёра
// (первая — state.entryCommission при покупке/открытии).
function exitCommission(price){ return commission(price, state.qty); }
function unrealizedMoney(){
  if(state.battleMode){
    const pos=battleCurrentPosition(battleInfo());
    return pos ? pos.unrealized : 0;
  }
  if(state.position==='flat'||state.entryPrice==null) return 0; const p=curPrice(); if(p==null) return 0; const dir=state.position==='long'?1:-1; const gross=(p-state.entryPrice)*dir*state.qty; return gross - (state.entryCommission||0) - exitCommission(p);
}
function unrealizedPct(){ const pnl=unrealizedMoney(); const base=depositBase(); if(!base) return 0; return (pnl/base)*100; }
function totalPnlMoney(){
  if(state.battleMode) return battleDayPnl();
  return state.trades.reduce((s,t)=>s+t.pnlMoney,0) + (state.position!=='flat'?unrealizedMoney():0);
}
function totalPnlPct(){ const base=depositBase(); if(!Number.isFinite(base)||base<=0) return null; return (totalPnlMoney()/base)*100; }
function holdMsBetween(openDt,closeDt){ const a=dtMs(openDt), b=dtMs(closeDt); if(!Number.isFinite(a)||!Number.isFinite(b)) return null; return Math.max(0,b-a); }
function holdBarsBetween(openIdx,closeIdx){ if(!Number.isFinite(openIdx)||!Number.isFinite(closeIdx)) return null; return Math.max(0, Math.round(closeIdx-openIdx)); }
function currentHoldMs(){ if(state.position==='flat'||state.entryDt==null) return null; return holdMsBetween(state.entryDt, curDt()); }
function currentHoldBars(){ if(state.position==='flat'||state.entryIdx==null) return null; return holdBarsBetween(state.entryIdx, Math.max(0,state.visibleCount-1)); }
function avgHoldMs(){ const holds=state.trades.map(t=>t.holdMs).filter(x=>Number.isFinite(x)&&x>=0); if(!holds.length) return null; return holds.reduce((a,b)=>a+b,0)/holds.length; }
function avgHoldBars(){ const bars=state.trades.map(t=>t.holdBars).filter(x=>Number.isFinite(x)&&x>=0); if(!bars.length) return null; return Math.round(bars.reduce((a,b)=>a+b,0)/bars.length); }
function lastTradeHold(){ for(let i=state.trades.length-1;i>=0;i--){ const t=state.trades[i]; if(Number.isFinite(t.holdMs)&&t.holdMs>=0) return t; } return null; }
function annualPct(){
  if(state.battleMode){
    const info=battleInfo();
    if(info && Number.isFinite(info.dayYieldPct)) return info.dayYieldPct * 365;
    const pct=totalPnlPct(); if(pct==null) return null;
    const start = state._battleStartedAt || info && info.fetchedAt || Date.now();
    const days = Math.max(1/24, (Date.now() - start)/86400000);
    return (pct/days)*365;
  }
  const pct=totalPnlPct(); if(pct==null) return null;
  const c=candles(); if(!c.length) return null;
  const start = state.playbackStartDt ? dtMs(state.playbackStartDt)
    : (state.trades.length ? dtMs(state.trades[0].openDt) : NaN);
  const end = dtMs(curDt());
  if(!Number.isFinite(start)||!Number.isFinite(end)||end<=start) return null;
  const days=(end-start)/86400000; if(days<=0) return null;
  return (pct/days)*365;
}


const IND_DEFS=[
  {code:'SMA',name:'SMA - Простое скользящее среднее',period:20,onPrice:true,hasPeriod:true,desc:'Сглаживает цену, показывает средний уровень за период. Сам по себе не даёт сигналов перекупленности/перепроданности.'},
  {code:'EMA',name:'EMA - Экспоненциальное среднее',period:20,onPrice:true,hasPeriod:true,desc:'Сглаживает цену с большим весом последних свечей. Быстрее SMA реагирует на изменения, но зон перекупленности/перепроданности не даёт.'},
  {code:'WMA',name:'WMA - Взвешенное среднее',period:20,onPrice:true,hasPeriod:true,desc:'Скользящая средняя с линейным весом к новым ценам. Реагирует быстрее SMA, но сам по себе не показывает перекупленность/перепроданность.'},
  {code:'HMA',name:'HMA - Среднее Халла',period:20,onPrice:true,hasPeriod:true,desc:'Быстрая и сглаженная средняя Халла. Хорошо показывает направление тренда с меньшим запаздыванием, но не даёт зон перекупленности.'},
  {code:'BB',name:'BB - Полосы Боллинджера',period:20,onPrice:true,hasPeriod:true,desc:'Полосы волатильности вокруг SMA. У верхней полосы — возможна перекупленность, у нижней — перепроданность; сужение полос означает низкую волатильность.'},
  {code:'DONCHIAN',name:'Donchian - Канал Дончиана',period:20,onPrice:true,hasPeriod:true,desc:'Канал максимумов и минимумов за период. Пробой верхней границы указывает на силу роста, нижней — на силу падения; внутри канала — диапазон.'},
  {code:'KELTNER',name:'Keltner - каналы Келтнера',period:20,onPrice:true,hasPeriod:true,desc:'Каналы волатильности: EMA + 2*ATR. Средняя линия - EMA, границы расширяются от ATR. Серия SLOPE показывает наклон средней линии в градусах (-90..90) и выводится отдельным подграфиком.'},
  {code:'POLY',name:'POLY - Полиномиальная регрессия',period:20,onPrice:true,hasPeriod:true,hasDegree:true,degree:2,hasAtrPeriod:true,atrPeriod:20,hasWidthK:true,widthK:2.75,desc:'МНК-полином степени 1/2/3 по close на последнем баре окна. Mid — значение полинома в конце окна, границы — Mid ± k·ATR, SLOPE — средний наклон средней линии за period баров в градусах (-90..90, как у KELTNER), C — коэффициент старшей степени.'},
  {code:'TRIG',name:'TRIG - Trigonometric (Fourier) regression',period:20,onPrice:true,hasPeriod:true,hasDegree:true,degree:2,hasAtrPeriod:true,atrPeriod:20,hasWidthK:true,widthK:2.0,desc:'Trigonometric (truncated Fourier series) approximation of close over lookback window. degree=1..5 harmonics. Mid = Fourier value at window end, Upper/Lower = Mid +/- k*ATR, SLOPE = average slope over period bars in degrees (like KELTNER/POLY), C = amplitude of last harmonic.'},
  {code:'VWAP',name:'VWAP - Средняя по объёму',period:1,onPrice:true,hasPeriod:false,desc:'Средняя цена с учётом объёма. Выше VWAP — перевес покупателей, ниже — продавцов; часто используется как ориентир справедливой цены.'},
  {code:'RSI',name:'RSI - Индекс относительной силы',period:14,onPrice:false,hasPeriod:true,desc:'Импульс в диапазоне 0–100. Обычно выше 70 — перекупленность, ниже 30 — перепроданность; середина диапазона — нейтральная зона.'},
  {code:'MACD',name:'MACD - Схождение/расхождение',period:12,onPrice:false,hasPeriod:true,desc:'Разница быстрых и медленных EMA. Пересечение линии MACD с сигнальной или нулём показывает смену импульса; гистограмма отражает его силу.'},
  {code:'STOCH',name:'Stoch - Стохастик',period:14,onPrice:false,hasPeriod:true,desc:'Положение цены в диапазоне 0–100. Обычно выше 80 — перекупленность, ниже 20 — перепроданность; пересечение %K и %D даёт дополнительный сигнал.'},
  {code:'ATR',name:'ATR - Средний истинный диапазон',period:14,onPrice:false,hasPeriod:true,desc:'Показывает среднюю волатильность, но не направление цены. Рост ATR — рынок стал активнее; полезен для оценки стопов и размера позиции.'},
  {code:'CCI',name:'CCI - Индекс товарного канала',period:20,onPrice:false,hasPeriod:true,desc:'Отклонение цены от средней. Обычно выше +100 — сильный рост/возможная перекупленность, ниже −100 — сильное падение/возможная перепроданность.'},
  {code:'ADX',name:'ADX - Индекс направленного движения',period:14,onPrice:false,hasPeriod:true,desc:'Показывает силу тренда (0–100), но не его направление. Обычно выше 25 — тренд сильный, ниже 20 — флет/слабый тренд.'},
  {code:'ROC',name:'ROC - Скорость изменения',period:12,onPrice:false,hasPeriod:true,desc:'Показывает скорость изменения цены в %. Выше 0 — цена выросла относительно N свечей назад, ниже 0 — снизилась; резкие значения = сильный импульс.'},
  {code:'OBV',name:'OBV - Балансовый объём',period:1,onPrice:false,hasPeriod:false,desc:'Накопленный объём по направлению цены. Рост OBV подтверждает рост цены; расхождение OBV и цены может предупреждать о возможном развороте.'},
  {code:'MFI',name:'MFI - Индекс денежного потока',period:14,onPrice:false,hasPeriod:true,desc:'Денежный поток в диапазоне 0–100 с учётом объёма. Обычно выше 80 — перекупленность, ниже 20 — перепроданность.'},
];
const IND_PALETTE=['#2563eb','#f59e0b','#8b5cf6','#06b6d4','#22c55e','#ef4444','#3b82f6','#ec4899','#14b8a6','#84cc16'];
let indColorIdx=(DATA.defaultIndicators||[]).length;
function shiftColor(hex,amount){ const m=/^#?([a-f\d]{2})([a-f\d]{2})([a-f\d]{2})$/i.exec(hex||''); if(!m) return hex||'#2563eb'; const clamp=n=>Math.max(0,Math.min(255,n)); const r=clamp(parseInt(m[1],16)+amount); const g=clamp(parseInt(m[2],16)+amount); const b=clamp(parseInt(m[3],16)+amount); return '#'+r.toString(16).padStart(2,'0')+g.toString(16).padStart(2,'0')+b.toString(16).padStart(2,'0'); }
let indSourceCandles=null;
function indCandles(){ return indSourceCandles || candles(); }
function candleCloses(){ return indCandles().map(c=>+c[4]); }
function smaArr(closes,period){ const out=new Array(closes.length).fill(null); let sum=0; for(let i=0;i<closes.length;i++){ sum+=closes[i]; if(i>=period) sum-=closes[i-period]; if(i>=period-1) out[i]=sum/period; } return out; }
function emaArr(closes,period){ const out=new Array(closes.length).fill(null); if(closes.length<period) return out; const k=2/(period+1); let ema=0; for(let i=0;i<period;i++) ema+=closes[i]; ema/=period; out[period-1]=ema; for(let i=period;i<closes.length;i++){ ema=closes[i]*k+ema*(1-k); out[i]=ema; } return out; }
function wmaArr(closes,period){ const out=new Array(closes.length).fill(null); const denom=period*(period+1)/2; for(let i=period-1;i<closes.length;i++){ let sum=0; for(let j=0;j<period;j++) sum+=closes[i-period+1+j]*(j+1); out[i]=sum/denom; } return out; }
function hmaArr(closes,period){ const n2=Math.max(2,Math.floor(period/2)); const sqN=Math.max(2,Math.round(Math.sqrt(period))); const wmaN=wmaArr(closes,period); const wmaN2=wmaArr(closes,n2); const diff=new Array(closes.length).fill(null); for(let i=0;i<closes.length;i++){ if(wmaN[i]!=null && wmaN2[i]!=null) diff[i]=2*wmaN2[i]-wmaN[i]; } const out=new Array(closes.length).fill(null); const denom=sqN*(sqN+1)/2; for(let i=sqN-1;i<diff.length;i++){ let ok=true,sum=0; for(let j=0;j<sqN;j++){ const v=diff[i-sqN+1+j]; if(v==null){ok=false;break;} sum+=v*(j+1); } if(ok) out[i]=sum/denom; } return out; }
function vwapArr(){ const c=indCandles(); const out=new Array(c.length).fill(null); let cumPV=0,cumV=0; for(let i=0;i<c.length;i++){ const tp=(+c[i][2]+ +c[i][3]+ +c[i][4])/3; const vol=Math.max(0,+c[i][5]||0); cumPV+=tp*vol; cumV+=vol; if(cumV>0) out[i]=cumPV/cumV; } return out; }
function bbArr(closes,period,mult){ const mid=smaArr(closes,period); const upper=new Array(closes.length).fill(null); const lower=new Array(closes.length).fill(null); for(let i=period-1;i<closes.length;i++){ let sumSq=0; const mean=mid[i]; if(mean==null) continue; for(let j=i-period+1;j<=i;j++){ const d=closes[j]-mean; sumSq+=d*d; } const std=Math.sqrt(sumSq/period); upper[i]=mean+mult*std; lower[i]=mean-mult*std; } return {middle:mid,upper,lower}; }
function donchArr(period){ const c=indCandles(); const upper=new Array(c.length).fill(null), lower=new Array(c.length).fill(null), middle=new Array(c.length).fill(null); for(let i=period-1;i<c.length;i++){ let hi=-Infinity,lo=Infinity; for(let j=i-period+1;j<=i;j++){ hi=Math.max(hi,+c[j][2]); lo=Math.min(lo,+c[j][3]); } upper[i]=hi; lower[i]=lo; middle[i]=(hi+lo)/2; } return {middle,upper,lower}; }
function keltnerArr(period,mult,atrPeriod){ const closes=candleCloses(); const mid=emaArr(closes,period); const atr=atrArr(atrPeriod||period); const m=mult==null?2:mult; const upper=new Array(closes.length).fill(null), lower=new Array(closes.length).fill(null), slope=new Array(closes.length).fill(null); for(let i=0;i<closes.length;i++){ if(mid[i]==null||atr[i]==null) continue; upper[i]=mid[i]+m*atr[i]; lower[i]=mid[i]-m*atr[i]; const j=i-period; if(j>=0 && mid[j]!=null && atr[i]!==0){ slope[i]=Math.atan2(mid[i]-mid[j], period*atr[i])*180/Math.PI; } } return {middle:mid,upper,lower,slope}; }
function polyInv(src){ const n=src.length; const a=src.map((row,i)=>row.concat(Array.from({length:n},(_,j)=>i===j?1:0))); for(let col=0;col<n;col++){ let piv=col; for(let row=col+1;row<n;row++) if(Math.abs(a[row][col])>Math.abs(a[piv][col])) piv=row; if(Math.abs(a[piv][col])<1e-12) return null; const t=a[col]; a[col]=a[piv]; a[piv]=t; const pv=a[col][col]; for(let cc=0;cc<2*n;cc++) a[col][cc]/=pv; for(let row=0;row<n;row++){ if(row===col) continue; const f=a[row][col]; if(f===0) continue; for(let cc=0;cc<2*n;cc++) a[row][cc]-=f*a[col][cc]; } } return a.map(row=>row.slice(n)); }
function polyAtr(period){ const c=indCandles(); const out=new Array(c.length).fill(null); const lp=Math.max(1,Math.floor(period)||1); if(c.length<2) return out; let atr=0; for(let i=1;i<c.length;i++){ const tr=Math.max(+c[i][2]-+c[i][3], Math.abs(+c[i][2]-+c[i-1][4]), Math.abs(+c[i][3]-+c[i-1][4])); if(lp===1){ atr=tr; } else if(i<lp){ atr+=tr; if(i===lp-1) atr/=lp; } else { atr=(atr*(lp-1)+tr)/lp; } if(i>=lp-1) out[i]=atr; } return out; }
function polyArr(degree,period,atrPeriod,widthK){ const closes=candleCloses(); const d=Math.max(1,Math.min(3,Math.round(+degree||2))); const n=Math.max(d+1,Math.floor(+period||20)); const ap=Math.max(1,Math.floor(+atrPeriod||20)); const k=Math.max(0,widthK==null?2.75:+widthK); const m=d+1; const center=(n-1)/2; const xs=new Array(n); for(let j=0;j<n;j++) xs[j]=j-center; const mat=[]; for(let r=0;r<m;r++){ const row=new Array(m).fill(0); for(let cc=0;cc<m;cc++){ let s=0; for(let j=0;j<n;j++) s+=Math.pow(xs[j],r+cc); row[cc]=s; } mat.push(row); } const inv=polyInv(mat); const middle=new Array(closes.length).fill(null), upper=new Array(closes.length).fill(null), lower=new Array(closes.length).fill(null), slope=new Array(closes.length).fill(null), c=new Array(closes.length).fill(null); if(!inv) return {middle,upper,lower,slope,c}; const atr=polyAtr(ap); const powEnd=[]; powEnd[0]=1; for(let p=1;p<m;p++) powEnd[p]=powEnd[p-1]*xs[n-1]; const rhs=new Array(m).fill(0), coef=new Array(m).fill(0); const calcStart=Math.max(n,ap)-1; const midAt=new Array(closes.length).fill(null); for(let i=calcStart;i<closes.length;i++){ if(atr[i]==null) continue; const winStart=i-n+1; for(let p=0;p<m;p++){ let s=0; for(let j=0;j<n;j++) s+=Math.pow(xs[j],p)*closes[winStart+j]; rhs[p]=s; } for(let p=0;p<m;p++){ let s=0; for(let q=0;q<m;q++) s+=inv[p][q]*rhs[q]; coef[p]=s; } let yHat=0; for(let p=0;p<m;p++) yHat+=coef[p]*powEnd[p]; midAt[i]=yHat; middle[i]=yHat; upper[i]=yHat+k*atr[i]; lower[i]=yHat-k*atr[i]; c[i]=coef[d]; const j=i-n; if(j>=calcStart&&midAt[j]!=null&&atr[i]!==0) slope[i]=Math.atan2(yHat-midAt[j],n*atr[i])*180/Math.PI; } return {middle,upper,lower,slope,c}; }
function polyLabel(ind){ return 'POLY('+(+ind.degree||2)+','+(+ind.period||20)+',atr'+(+ind.atrPeriod||20)+',k'+(ind.widthK==null?2.75:+ind.widthK)+')'; }
function trigArr(degree,period,atrPeriod,widthK){ const closes=candleCloses(); const d=Math.max(1,Math.min(5,Math.round(+degree||2))); const n=Math.max(d*2+1,Math.floor(+period||20)); const ap=Math.max(1,Math.floor(+atrPeriod||20)); const k=Math.max(0,widthK==null?2.0:+widthK); const middle=new Array(closes.length).fill(null), upper=new Array(closes.length).fill(null), lower=new Array(closes.length).fill(null), slope=new Array(closes.length).fill(null), cOut=new Array(closes.length).fill(null); const atr=polyAtr(ap); const midAt=new Array(closes.length).fill(null); const calcStart=Math.max(n,ap)-1; for(let i=calcStart;i<closes.length;i++){ if(atr[i]==null) continue; const winStart=i-n+1; let a0=0; for(let j=0;j<n;j++) a0+=closes[winStart+j]; a0/=n; let yHat=a0, top=0; for(let h=1;h<=d;h++){ let ak=0,bk=0; for(let j=0;j<n;j++){ const y=closes[winStart+j]; const arg=2*Math.PI*h*j/n; ak+=y*Math.cos(arg); bk+=y*Math.sin(arg); } ak=2*ak/n; bk=2*bk/n; const argEnd=2*Math.PI*h*(n-1)/n; yHat+=ak*Math.cos(argEnd)+bk*Math.sin(argEnd); if(h===d) top=Math.sqrt(ak*ak+bk*bk); } midAt[i]=yHat; middle[i]=yHat; upper[i]=yHat+k*atr[i]; lower[i]=yHat-k*atr[i]; cOut[i]=top; const j=i-n; if(j>=calcStart&&midAt[j]!=null&&atr[i]!==0) slope[i]=Math.atan2(yHat-midAt[j],n*atr[i])*180/Math.PI; } return {middle,upper,lower,slope,c:cOut}; }
function trigLabel(ind){ return 'TRIG('+(+ind.degree||2)+','+(+ind.period||20)+',atr'+(+ind.atrPeriod||20)+',k'+(ind.widthK==null?2.0:+ind.widthK)+')'; }
function rsiArr(closes,period){ const out=new Array(closes.length).fill(null); if(closes.length<period+1) return out; let gain=0,loss=0; for(let i=1;i<=period;i++){ const diff=closes[i]-closes[i-1]; if(diff>=0) gain+=diff; else loss-=diff; } gain/=period; loss/=period; const rsi=(g,l)=>l===0?100:100-100/(1+g/l); out[period]=rsi(gain,loss); for(let i=period+1;i<closes.length;i++){ const diff=closes[i]-closes[i-1]; const g=diff>0?diff:0; const l=diff<0?-diff:0; gain=(gain*(period-1)+g)/period; loss=(loss*(period-1)+l)/period; out[i]=rsi(gain,loss); } return out; }
function emaFromArr(values,period){ const out=new Array(values.length).fill(null); const idx=[]; for(let i=0;i<values.length;i++) if(values[i]!=null) idx.push(i); if(idx.length<period) return out; const k=2/(period+1); let ema=0; for(let i=0;i<period;i++) ema+=values[idx[i]]; ema/=period; out[idx[period-1]]=ema; for(let i=period;i<idx.length;i++){ ema=values[idx[i]]*k+ema*(1-k); out[idx[i]]=ema; } return out; }
function smaFromArr(values,period){ const out=new Array(values.length).fill(null); const idx=[]; for(let i=0;i<values.length;i++) if(values[i]!=null) idx.push(i); let sum=0; for(let i=0;i<idx.length;i++){ sum+=values[idx[i]]; if(i>=period) sum-=values[idx[i-period]]; if(i>=period-1) out[idx[i]]=sum/period; } return out; }
function macdArr(closes,fast,slow,signal){ const ef=emaArr(closes,fast), es=emaArr(closes,slow); const macd=new Array(closes.length).fill(null); for(let i=0;i<closes.length;i++){ if(ef[i]!=null && es[i]!=null) macd[i]=ef[i]-es[i]; } const sig=emaFromArr(macd,signal); const hist=new Array(closes.length).fill(null); for(let i=0;i<closes.length;i++){ if(macd[i]!=null && sig[i]!=null) hist[i]=macd[i]-sig[i]; } return {macd,signal:sig,hist}; }
function stochArr(period,dPeriod,smooth){ const c=indCandles(); const rawK=new Array(c.length).fill(null); for(let i=period-1;i<c.length;i++){ let hi=-Infinity,lo=Infinity; for(let j=i-period+1;j<=i;j++){ hi=Math.max(hi,+c[j][2]); lo=Math.min(lo,+c[j][3]); } const denom=hi-lo; rawK[i]=denom===0?50:((+c[i][4]-lo)/denom)*100; } const k=smooth>1?smaFromArr(rawK,smooth):rawK; const d=smaFromArr(k,Math.max(2,dPeriod)); return {k,d}; }
function atrArr(period){ const c=indCandles(); const tr=new Array(c.length).fill(null); for(let i=1;i<c.length;i++){ const prev=+c[i-1][4]; tr[i]=Math.max(+c[i][2]-+c[i][3], Math.abs(+c[i][2]-prev), Math.abs(+c[i][3]-prev)); } const out=new Array(c.length).fill(null); const idx=[]; for(let i=0;i<tr.length;i++) if(tr[i]!=null) idx.push(i); if(idx.length<period) return out; let atr=0; for(let i=0;i<period;i++) atr+=tr[idx[i]]; atr/=period; out[idx[period-1]]=atr; for(let i=period;i<idx.length;i++){ atr=(atr*(period-1)+tr[idx[i]])/period; out[idx[i]]=atr; } return out; }
function cciArr(period){ const c=indCandles(); const out=new Array(c.length).fill(null); for(let i=period-1;i<c.length;i++){ let sum=0; const tps=[]; for(let j=i-period+1;j<=i;j++){ const tp=(+c[j][2]+ +c[j][3]+ +c[j][4])/3; tps.push(tp); sum+=tp; } const mean=sum/period; let md=0; for(const tp of tps) md+=Math.abs(tp-mean); md/=period; const tp=tps[tps.length-1]; out[i]=md===0?0:(tp-mean)/(0.015*md); } return out; }
function adxArr(period){ const c=indCandles(); const n=c.length; const out={adx:new Array(n).fill(null),pdi:new Array(n).fill(null),mdi:new Array(n).fill(null)}; if(n<period+2) return out; const trs=[],plusDm=[],minusDm=[],dts=[]; for(let i=1;i<n;i++){ const up=+c[i][2]-+c[i-1][2]; const dn=+c[i-1][3]-+c[i][3]; plusDm.push(up>dn&&up>0?up:0); minusDm.push(dn>up&&dn>0?dn:0); trs.push(Math.max(+c[i][2]-+c[i][3], Math.abs(+c[i][2]-+c[i-1][4]), Math.abs(+c[i][3]-+c[i-1][4]))); dts.push(i); } const rma=(arr,per)=>{ const res=[]; let sum=0; for(let i=0;i<arr.length;i++){ if(i<per){ sum+=arr[i]; if(i===per-1){ sum/=per; res.push(sum); } continue; } sum=(sum*(per-1)+arr[i])/per; res.push(sum); } return res; }; const atr=rma(trs,period), pDm=rma(plusDm,period), mDm=rma(minusDm,period); const offset=period-1; const dx=[],pdi=[],mdi=[],pdiIdx=[]; for(let i=0;i<atr.length;i++){ const a=atr[i]; const pv=a===0?0:(100*pDm[i])/a; const mv=a===0?0:(100*mDm[i])/a; const sum=pv+mv; dx.push(sum===0?0:(100*Math.abs(pv-mv))/sum); const idx=dts[i+offset]; pdi.push(pv); mdi.push(mv); pdiIdx.push(idx); } const adxVals=rma(dx,period); const adxOff=period-1; for(let i=0;i<pdi.length;i++){ out.pdi[pdiIdx[i]]=pdi[i]; out.mdi[pdiIdx[i]]=mdi[i]; } for(let i=0;i<adxVals.length;i++){ out.adx[pdiIdx[i+adxOff]]=adxVals[i]; } return out; }
function rocArr(closes,period){ const out=new Array(closes.length).fill(null); for(let i=period;i<closes.length;i++){ const prev=closes[i-period]; if(prev!==0) out[i]=((closes[i]-prev)/prev)*100; } return out; }
function obvArr(){ const c=indCandles(); const out=new Array(c.length).fill(null); if(!c.length) return out; let obv=0; out[0]=0; for(let i=1;i<c.length;i++){ const vol=Math.max(0,+c[i][5]||0); if(+c[i][4]>+c[i-1][4]) obv+=vol; else if(+c[i][4]<+c[i-1][4]) obv-=vol; out[i]=obv; } return out; }
function mfiArr(period){ const c=indCandles(); const out=new Array(c.length).fill(null); if(c.length<period+1) return out; const tp=i=>(+c[i][2]+ +c[i][3]+ +c[i][4])/3; for(let i=period;i<c.length;i++){ let pos=0,neg=0; for(let j=i-period+1;j<=i;j++){ const t=tp(j), pt=tp(j-1); const flow=t*Math.max(0,+c[j][5]||0); if(t>pt) pos+=flow; else if(t<pt) neg+=flow; } out[i]=neg===0?100:100-100/(1+pos/neg); } return out; }

function computeIndicators(source){
  indSourceCandles=source||null;
  const closes=candleCloses();
  const out=[];
  for(const ind of state.indicators){
    const def=IND_DEFS.find(d=>d.code===ind.type)||IND_DEFS[0];
    const onPrice=!!def.onPrice;
    const period=Math.max(2, Math.floor(+ind.period||def.period||20));
    const label=ind.type==='POLY' ? polyLabel(ind) : ind.type==='TRIG' ? trigLabel(ind) : (def.hasPeriod? (ind.type+'('+period+')') : ind.type);
    const mk=(lineCode,lineName,color,values,on_price_scale)=>({uid:ind.uid,lineCode,lineName,color,values,onPrice:on_price_scale!==undefined?on_price_scale:onPrice,description:def.desc||'',indLabel:label});
    switch(ind.type){
      case 'SMA': out.push(mk('VALUE',label,ind.color,smaArr(closes,period))); break;
      case 'EMA': out.push(mk('VALUE',label,ind.color,emaArr(closes,period))); break;
      case 'WMA': out.push(mk('VALUE',label,ind.color,wmaArr(closes,period))); break;
      case 'HMA': out.push(mk('VALUE',label,ind.color,hmaArr(closes,period))); break;
      case 'VWAP': out.push(mk('VALUE',label,ind.color,vwapArr())); break;
      case 'BB': { const b=bbArr(closes,period,2); out.push(mk('MIDDLE',label+' Mid',ind.color,b.middle)); out.push(mk('UPPER',label+' Upper',shiftColor(ind.color,40),b.upper)); out.push(mk('LOWER',label+' Lower',shiftColor(ind.color,-40),b.lower)); break; }
      case 'DONCHIAN': { const d=donchArr(period); out.push(mk('MIDDLE',label+' Mid',ind.color,d.middle)); out.push(mk('UPPER',label+' Upper',shiftColor(ind.color,40),d.upper)); out.push(mk('LOWER',label+' Lower',shiftColor(ind.color,-40),d.lower)); break; }
      case 'KELTNER': { const k=keltnerArr(period,2,period); out.push(mk('MIDDLE',label+' Mid',ind.color,k.middle)); out.push(mk('UPPER',label+' Upper',shiftColor(ind.color,40),k.upper)); out.push(mk('LOWER',label+' Lower',shiftColor(ind.color,-40),k.lower)); out.push(mk('SLOPE',label+' Slope','#7c3aed',k.slope,false)); break; }
      case 'POLY': { const p=polyArr(ind.degree,period,ind.atrPeriod,ind.widthK); out.push(mk('MIDDLE',label+' Mid',ind.color,p.middle)); out.push(mk('UPPER',label+' Upper',shiftColor(ind.color,40),p.upper)); out.push(mk('LOWER',label+' Lower',shiftColor(ind.color,-40),p.lower)); out.push(mk('SLOPE',label+' Slope','#7c3aed',p.slope,false)); out.push(mk('C',label+' C','#0f766e',p.c,false)); break; }
      case 'TRIG': { const p=trigArr(ind.degree,period,ind.atrPeriod,ind.widthK); out.push(mk('MIDDLE',label+' Mid',ind.color,p.middle)); out.push(mk('UPPER',label+' Upper',shiftColor(ind.color,40),p.upper)); out.push(mk('LOWER',label+' Lower',shiftColor(ind.color,-40),p.lower)); out.push(mk('SLOPE',label+' Slope','#7c3aed',p.slope,false)); out.push(mk('C',label+' C','#0f766e',p.c,false)); break; }
      case 'RSI': out.push(mk('VALUE',label,ind.color,rsiArr(closes,period),false)); break;
      case 'MACD': { const m=macdArr(closes,period,26,9); out.push(mk('MACD',label+' MACD',ind.color,m.macd,false)); out.push(mk('SIGNAL',label+' Signal',shiftColor(ind.color,60),m.signal,false)); out.push(mk('HIST',label+' Hist',shiftColor(ind.color,-60),m.hist,false)); break; }
      case 'STOCH': { const st=stochArr(period,3,3); out.push(mk('K',label+' %K',ind.color,st.k,false)); out.push(mk('D',label+' %D',shiftColor(ind.color,60),st.d,false)); break; }
      case 'ATR': out.push(mk('VALUE',label,ind.color,atrArr(period),false)); break;
      case 'CCI': out.push(mk('VALUE',label,ind.color,cciArr(period),false)); break;
      case 'ADX': { const a=adxArr(period); out.push(mk('ADX',label+' ADX',ind.color,a.adx,false)); out.push(mk('PDI',label+' +DI',shiftColor(ind.color,60),a.pdi,false)); out.push(mk('MDI',label+' -DI',shiftColor(ind.color,-60),a.mdi,false)); break; }
      case 'ROC': out.push(mk('VALUE',label,ind.color,rocArr(closes,period),false)); break;
      case 'OBV': out.push(mk('VALUE',label,ind.color,obvArr(),false)); break;
      case 'MFI': out.push(mk('VALUE',label,ind.color,mfiArr(period),false)); break;
    }
  }
  indSourceCandles=null;
  return out;
}
function rebuildSecondaryIndicators(){
  if(!state.secondaryTfSec){ state.secondaryIndicatorSeries=[]; return; }
  state.secondaryIndicatorSeries=computeIndicators(secondaryCandles());
}
function rebuildIndicators(){
  state.indicatorSeries=computeIndicators(null);
  renderIndicatorChips();
  rebuildSecondaryIndicators();
}

function renderIndicatorChips(){
  const el=document.getElementById('indChips'); if(!el) return;
  el.innerHTML='';
  if(!state.indicators.length){
    const empty=document.createElement('span'); empty.className='ind-empty-hint'; empty.textContent='Нет индикаторов'; el.appendChild(empty); return;
  }
  for(const ind of state.indicators){
    const def=IND_DEFS.find(d=>d.code===ind.type);
    const label=ind.type==='POLY' ? polyLabel(ind) : ind.type==='TRIG' ? trigLabel(ind) : (def&&def.hasPeriod? (ind.type+'('+ind.period+')') : ind.type);
    const hint=def ? (def.name+'\\n'+(def.desc||'')) : ind.type;
    const chip=document.createElement('span'); chip.className='ind-chip'; chip.dataset.hint=hint; chip.style.borderColor=ind.color;
    chip.innerHTML='<span class="dot" style="background:'+ind.color+'"></span><span class="abbr">'+label+'</span>';
    const btn=document.createElement('button'); btn.type='button'; btn.textContent='×'; btn.title='Убрать индикатор'; btn.onclick=(e)=>{ e.stopPropagation(); removeIndicator(ind.uid); };
    chip.appendChild(btn); el.appendChild(chip);
  }
}

function addIndicator(){
  const type=document.getElementById('indType').value;
  const def=IND_DEFS.find(d=>d.code===type)||IND_DEFS[0];
  const period=def.hasPeriod ? Math.max(2, Math.min(500, Math.floor(+document.getElementById('indPeriod').value||def.period))) : def.period;
  const color=IND_PALETTE[indColorIdx % IND_PALETTE.length]; indColorIdx++;
  const ind={uid:'ind-'+type+'-'+Date.now()+'-'+Math.random().toString(36).slice(2,7), type, period, color};
  if(def.hasDegree) ind.degree=Math.max(1,Math.min(3,Math.round(+document.getElementById('indDegree').value||def.degree||2)));
  if(def.hasAtrPeriod) ind.atrPeriod=Math.max(1,Math.min(500,Math.floor(+document.getElementById('indAtrPeriod').value||def.atrPeriod||period)));
  if(def.hasWidthK){ const k=+document.getElementById('indK').value; ind.widthK=Number.isFinite(k)&&k>=0?k:(def.widthK==null?2.75:def.widthK); }
  state.indicators.push(ind);
  rebuildIndicators(); render();
}

function removeIndicator(uid){
  state.indicators=state.indicators.filter(i=>i.uid!==uid);
  rebuildIndicators(); render();
}

function toggleMenu(force){
  state.menuOpen = typeof force === 'boolean' ? force : !state.menuOpen;
  const m=document.getElementById('mlMenu'); if(m) m.classList.toggle('open', !!state.menuOpen);
}

async function copyTextToClipboard(text){
  if(navigator.clipboard && navigator.clipboard.writeText){
    try { await navigator.clipboard.writeText(text); return true; } catch(_e) {}
  }
  try {
    const ta=document.createElement('textarea');
    ta.value=String(text??'');
    ta.setAttribute('readonly','');
    ta.style.position='fixed'; ta.style.left='-9999px'; ta.style.top='0'; ta.style.opacity='0';
    document.body.appendChild(ta);
    ta.focus(); ta.select(); ta.setSelectionRange(0, ta.value.length);
    const ok=document.execCommand('copy');
    document.body.removeChild(ta);
    return !!ok;
  } catch(_e) {
    return false;
  }
}

function candleRowsForExport(arr, maxRows, fromMs){
  const rows = Array.isArray(arr) ? arr : [];
  const out = [];
  for(let i=rows.length-1;i>=0;i--){
    const r = rows[i];
    if(!Array.isArray(r) || r.length < 5) continue;
    const dt = String(r[0]||'');
    const ts = Date.parse(String(dt).replace(' ','T'));
    if(Number.isFinite(fromMs) && Number.isFinite(ts) && ts < fromMs) break;
    const o=+r[1], h=+r[2], l=+r[3], c=+r[4], v=+(r[5]??0);
    if(!Number.isFinite(o)||!Number.isFinite(h)||!Number.isFinite(l)||!Number.isFinite(c)) continue;
    out.push({ dt, o, h, l, c, v: Number.isFinite(v)?v:0 });
    if(out.length >= maxRows) break;
  }
  out.reverse();
  return out;
}

async function copyRecentPricesJson(){
  const note = document.getElementById('copyPricesNote');
  const setNote = (msg, ok)=>{
    if(!note) return;
    note.textContent = msg;
    note.style.color = ok===true ? '#166534' : ok===false ? '#b91c1c' : '#475569';
  };
  try {
    const sec = (typeof secData==='function') ? secData() : null;
    if(!sec){ setNote('Нет выбранной бумаги.', false); return; }
    const tfs = Array.isArray(sec.timeframes) ? sec.timeframes.slice() : [];
    const bySec = (sec.byTf && typeof sec.byTf==='object') ? sec.byTf : {};
    const tfCandles = (tfId)=>{
      const node = bySec[String(tfId)];
      if(Array.isArray(node)) return node;
      if(node && Array.isArray(node.candles)) return node.candles;
      return [];
    };
    const findTf = (secWanted)=>{
      // exact or nearest among real TFs
      let best=null, bestDiff=Infinity;
      for(const tf of tfs){
        const s=+tf.sec||0; if(s<=0) continue;
        const arr = tfCandles(tf.id);
        if(!arr.length) continue;
        const diff=Math.abs(s-secWanted);
        const penalty = s===secWanted ? 0 : (s%secWanted===0 || secWanted%s===0 ? 1 : 1000) + diff;
        if(penalty < bestDiff){ bestDiff=penalty; best={tf, sec:s, candles:arr}; }
      }
      return best;
    };

    // Determine "now"/latest anchor from 1m if present, else selected tf.
    const tf1 = findTf(60);
    const anchorArr = (tf1 && tf1.candles) || ((typeof allCandlesForMode==='function') ? allCandlesForMode() : []) || ((typeof candles==='function') ? candles() : []) || [];
    const lastRow = anchorArr.length ? anchorArr[anchorArr.length-1] : null;
    const lastDtStr = lastRow && lastRow[0] ? String(lastRow[0]) : null;
    const lastTs = lastDtStr ? Date.parse(String(lastDtStr).replace(' ','T')) : NaN;
    const hasLast = Number.isFinite(lastTs);
    const dayMs = 24*3600*1000;

    const plan = [
      { key:'1m',  wantSec:60,    days:3,   maxRows:5000,  note:'последние минуты (~2-3 дня)' },
      { key:'5m',  wantSec:300,   days:10,  maxRows:5000,  note:'5 минут (~10 дней)' },
      { key:'10m', wantSec:600,   days:20,  maxRows:5000,  note:'10 минут (~20 дней)' },
      { key:'1h',  wantSec:3600,  days:45,  maxRows:4000,  note:'час (~45 дней)' },
      { key:'1d',  wantSec:86400, days:365, maxRows:2000,  note:'день (~1 год)' }
    ];

    const tfsOut = [];
    for(const p of plan){
      const found = findTf(p.wantSec);
      if(!found) continue;
      const fromMs = hasLast ? (lastTs - p.days*dayMs) : undefined;
      const rows = candleRowsForExport(found.candles, p.maxRows, fromMs);
      if(!rows.length) continue;
      tfsOut.push({
        timeframe: p.key,
        timeframe_sec: found.sec,
        timeframe_name: String((found.tf&&found.tf.tf) || p.key),
        range_days: p.days,
        candles_count: rows.length,
        from_dt: rows[0].dt,
        to_dt: rows[rows.length-1].dt,
        candles: rows
      });
    }

    // Fallback 1: any TFs present in sec.byTf but not matched by plan
    if(!tfsOut.length){
      for(const tf of tfs){
        const s=+tf.sec||0; const arr=tfCandles(tf.id);
        if(!arr.length) continue;
        const fromMs = hasLast ? (lastTs - 365*dayMs) : undefined;
        const rows = candleRowsForExport(arr, 5000, fromMs);
        if(!rows.length) continue;
        tfsOut.push({
          timeframe: String(tf.tf||('tf_'+s)),
          timeframe_sec: s,
          timeframe_name: String(tf.tf||('TF '+tf.id)),
          range_days: null,
          candles_count: rows.length,
          from_dt: rows[0].dt,
          to_dt: rows[rows.length-1].dt,
          candles: rows
        });
      }
    }

    // Fallback 2: current TF candles (composed/custom runtime source)
    if(!tfsOut.length){
      const cur = (typeof allCandlesForMode==='function') ? allCandlesForMode() : ((typeof candles==='function') ? candles() : []);
      const secNow = (typeof tfData==='function' && tfData()) ? tfData() : null;
      const last = cur.length ? cur[cur.length-1] : null;
      const ts = last && last[0] ? Date.parse(String(last[0]).replace(' ','T')) : NaN;
      const fromMs = Number.isFinite(ts) ? (ts - 30*dayMs) : undefined;
      const rows = candleRowsForExport(cur, 8000, fromMs);
      if(rows.length){
        tfsOut.push({
          timeframe: String((secNow&&secNow.tf)||'current'),
          timeframe_sec: +(secNow&&secNow.sec||0),
          timeframe_name: String((secNow&&secNow.tf)||'current'),
          range_days: 30,
          candles_count: rows.length,
          from_dt: rows[0].dt,
          to_dt: rows[rows.length-1].dt,
          candles: rows
        });
      }
    }

    if(!tfsOut.length){
      const dbg = {
        sec: sec ? (sec.name||sec.id) : null,
        tfs: tfs.length,
        byTfKeys: Object.keys(bySec||{}).length,
        curCandles: (typeof allCandlesForMode==='function' && allCandlesForMode()) ? allCandlesForMode().length : null
      };
      setNote('Нет доступных свечей для выгрузки (загрузите данные/выберите бумагу). diag=' + JSON.stringify(dbg), false);
      return;
    }

    const DATA_OBJ = (typeof DATA!=='undefined' && DATA) ? DATA : {};
    const defaults = (DATA_OBJ.defaults && typeof DATA_OBJ.defaults==='object') ? DATA_OBJ.defaults : {};
    const st = (typeof state==='object' && state) ? state : {};
    const asNum = (v, fb)=> (v==null || v==='' || !Number.isFinite(+v)) ? fb : +v;
    const defNum = (k)=> (defaults[k]==null || defaults[k]==='') ? null : (Number.isFinite(+defaults[k]) ? +defaults[k] : null);
    const defBool = (k)=> defaults[k]==null ? null : (defaults[k]===false ? false : (defaults[k]===true ? true : !!defaults[k]));
    const expectedDefaultKeys = ['commissionPct','executionDelaySec','speedMs','signalTpPct','signalSlPct','signalTpAuto','signalSlAuto','signalTpTrail','signalSlTrail','depositFraction'];
    const missingFromDefaults = expectedDefaultKeys.filter(k=>defaults[k]===undefined || defaults[k]===null);

    const strategySettings = {
      // Эффективные значения в экспортном HTML (могли быть изменены в меню)
      commission_pct: asNum(st.commissionPct, 0.05),
      commission_note: 'Комиссия взимается при входе и при выходе (2 стороны), % от суммы сделки.',
      stop_loss_pct: asNum(st.signalSlPct, 0.5),
      stop_loss_pct_setting: asNum(st.signalSlPctSetting, 0.5),
      stop_loss_auto: st.signalSlAuto!==false,
      stop_loss_trail: st.signalSlTrail!==false,
      stop_loss_manual_override: !!st.stopPriceManual,
      take_profit_pct: asNum(st.signalTpPct, 1),
      take_profit_pct_setting: asNum(st.signalTpPctSetting, 1),
      take_profit_auto: st.signalTpAuto!==false,
      take_profit_trail: false, // TP trail отключён по дизайну
      take_profit_manual_override: !!st.takePriceManual,
      execution_delay_sec: asNum(st.delaySec, 0),
      playback_speed_ms: asNum(st.speedMs, 1000),
      deposit_fraction: asNum(st.depositFraction, 0.1),
      nominal_deposit: asNum(st.nominalDeposit, 1000000),
      // Значения, переданные из настроек тренажёра при генерации HTML (null = отсутствуют)
      export_defaults: {
        commission_pct: defNum('commissionPct'),
        execution_delay_sec: defNum('executionDelaySec'),
        speed_ms: defNum('speedMs'),
        stop_loss_pct: defNum('signalSlPct'),
        take_profit_pct: defNum('signalTpPct'),
        stop_loss_auto: defBool('signalSlAuto'),
        take_profit_auto: defBool('signalTpAuto'),
        stop_loss_trail: defBool('signalSlTrail'),
        take_profit_trail: defBool('signalTpTrail'),
        deposit_fraction: defNum('depositFraction')
      },
      missing_from_export_defaults: missingFromDefaults,
      html_fallbacks_for_missing: {
        commission_pct: 0.05, stop_loss_pct: 0.5, take_profit_pct: 1,
        deposit_fraction: 0.1, execution_delay_sec: 0, speed_ms: 1000
      },
      source_note: 'effective_* = текущие значения в экспортном HTML (могли быть изменены в меню); export_defaults = переданные при экспорте настройки тренажёра; null = поле отсутствует в DATA.defaults и использован fallback HTML.'
    };

    const exportContext = {
      version: DATA_OBJ.version ?? 3,
      build_info: DATA_OBJ.buildInfo || null,
      selected_security_id: st.secId ?? null,
      selected_timeframe: {
        tf_id: st.tfId ?? null,
        tf_key: st.tfKey ?? null,
        tf_kind: st.tfKind ?? null,
        composed: st.tfKind==='composed' || st.tfKind==='cmp',
        composed_target_sec: st.composedTargetSec ?? null,
        composed_base_sec: st.composedBaseSec ?? null,
        composed_shift: st.composedShift ?? null
      },
      secondary_timeframe: {
        key: st.secondaryTfKey || null,
        sec: st.secondaryTfSec ?? null,
        split_ratio: st.splitRatio ?? null
      },
      chart_reversed: !!st.reversed,
      battle_mode: !!st.battleMode,
      indicators: Array.isArray(st.indicators) ? st.indicators.map(x=>({
        uid: x.uid ?? null, type: x.type ?? null, period: x.period ?? null,
        degree: x.degree ?? null, atr_period: x.atrPeriod ?? null, width_k: x.widthK ?? null
      })) : []
    };

    const positionSnapshot = {
      position: st.position || 'flat',
      entry_price: st.entryPrice ?? null,
      stop_price: st.stopPrice ?? null,
      take_price: st.takePrice ?? null,
      qty: st.qty ?? null,
      total_pnl_money: st.totalPnlMoney ?? null,
      trades_count: Array.isArray(st.trades) ? st.trades.length : 0
    };

    const payload = {
      type: 'multilogic_trainer_prices',
      exported_at: new Date().toISOString(),
      source_exported_at: DATA_OBJ.exportedAt || null,
      security: {
        id: sec.id ?? null,
        name: String(sec.name || sec.secCode || ('Sec ' + (sec.id??''))),
        sec_code: sec.secCode ?? sec.code ?? null,
        class_code: sec.classCode ?? null,
        exchange: sec.exchangeName ?? null
      },
      anchor_last_candle_dt: lastDtStr,
      note: 'Последние актуальные свечи + настройки стратегии/экспорта для анализа входа и направления. 1m=основной (пара дней), 5m/10m/1h/1d для старшего контекста.',
      strategy_settings: strategySettings,
      export_context: exportContext,
      current_session: positionSnapshot,
      timeframes: tfsOut
    };

    const json = JSON.stringify(payload);
    const ok = await copyTextToClipboard(json);
    if(ok){
      const total = tfsOut.reduce((s,x)=>s+(+x.candles_count||0),0);
      setNote('Скопировано в буфер: ' + tfsOut.map(x=>x.timeframe+'='+x.candles_count).join(', ') + ' (всего ' + total + ' свечей).', true);
    } else {
      setNote('Не удалось скопировать в буфер (браузер запретил clipboard).', false);
      try { console.log('prices-json', payload); } catch(_e) {}
    }
  } catch(e) {
    setNote('Ошибка выгрузки: ' + (e && e.message ? e.message : e), false);
  }
}

// =========================
// Боевой режим (T-Bank) для экспортированного HTML
// ВАЖНО ДЛЯ ЧЕЛОВЕКА:
// - Это отдельный режим поверх того же тренажёра.
// - В обычном режиме ничего не меняется: сделки симулируются локально.
// - Работает прямо из HTML через fetch (как в MultiLogicTrade). Если браузер/CORS блокирует запрос,
//   показываем понятную ошибку и НЕ ломаем тренажёр.
// - Токен не пишем в текстовый файл. Сохраняем локально в localStorage браузера в обфусцированном виде
//   (base64 от encodeURIComponent), чтобы не хранить plain-text и не спрашивать повторно.
// =========================
const BATTLE_TOKEN_KEY = 'mlt_export_tbank_token_v1';
const BATTLE_ACCOUNT_KEY = 'mlt_export_tbank_account_v1';
const BATTLE_API_BASES = [
  // As in working MultiLogicTrade: direct browser fetch to T-Bank Invest REST (API allows browser CORS).
  'https://invest-public-api.tinkoff.ru/rest/',
  'https://invest-public-api.tbank.ru/rest/',
  'https://invest-public-api.t-invest.ru/rest/'
];

function battleSetStatus(msg, isErr, asHtml){ const el = document.getElementById('battleStatus');
  if(el){
    if(asHtml) el.innerHTML = msg || '';
    else el.textContent = msg || '';
    el.style.color = isErr ? '#b91c1c' : '#475569';
  }
  // Ошибки показываем сразу (открываем меню/секцию боя). Обычные статусы не открываем меню,
  // иначе оно будет выскакивать после каждой покупки.
  if(msg && isErr){
    state._battleSectionOpen = true;
    state.menuOpen = true;
    const sec = document.getElementById('battleSection');
    const menu = document.getElementById('mlMenu');
    if(menu) menu.classList.add('open');
    if(sec) sec.style.display = 'block';
  }
  try { console.log('[BATTLE]', isErr ? 'ERR' : 'OK', msg); } catch(_) {}
}

function battleOpenApiCheck(){
  const urls = (typeof BATTLE_API_BASES !== 'undefined' ? BATTLE_API_BASES : [
    'https://invest-public-api.tbank.ru/rest/',
    'https://invest-public-api.tinkoff.ru/rest/'
  ]).map(u => { const base = String(u); return (base.endsWith('/') ? base.slice(0, -1) : base) + '/tinkoff.public.invest.api.contract.v1.UsersService/GetAccounts'; });
  let opened = false;
  for(const u of urls){
    try {
      const w = window.open(u, '_blank', 'noopener');
      if(w){ opened = true; break; }
    } catch(_e) {}
  }
  const links = urls.map(u => '<a href="' + u.replace(/"/g,'&quot;') + '" target="_blank" rel="noopener">' + u.replace(/</g,'&lt;') + '</a>').join('<br>');
  const manual = opened
    ? 'Открыта страница проверки T-Bank API. Если браузер пишет «Подключение не защищено» — нажмите «Дополнительно» → «Перейти на сайт (небезопасно)», затем вернитесь в экспорт и нажмите «Загрузить счета».'
    : 'Браузер заблокировал открытие окна. Откройте ссылку вручную, примите предупреждение сертификата/доступа, затем вернитесь и нажмите «Загрузить счета»:<br>' + links;
  battleSetStatus(manual, false, true);
}

function battleEncodeToken(token){
  try { return btoa(unescape(encodeURIComponent(String(token||'')))); } catch(_) { return String(token||''); }
}
function battleDecodeToken(v){
  try { return decodeURIComponent(escape(atob(String(v||'')))); } catch(_) { return String(v||''); }
}
function battleSaveToken(token){
  try { localStorage.setItem(BATTLE_TOKEN_KEY, battleEncodeToken(token)); } catch(_) {}
}
function battleLoadToken(){
  try { const v = localStorage.getItem(BATTLE_TOKEN_KEY); return v ? battleDecodeToken(v) : ''; } catch(_) { return ''; }
}
function battleSaveAccount(id){
  try { localStorage.setItem(BATTLE_ACCOUNT_KEY, String(id||'')); } catch(_) {}
}
function battleLoadAccount(){
  try { return localStorage.getItem(BATTLE_ACCOUNT_KEY) || ''; } catch(_) { return ''; }
}

async function tbankRequest(methodPath, body){
  const token = (state.battleToken || battleLoadToken() || '').trim();
  if(!token) throw new Error('Нет токена T-Bank. Введите токен в меню.');
  let lastErr = null;
  const hostErrors = [];
  for(const base of BATTLE_API_BASES){
    try{
      const r = await fetch(base + methodPath, {
        method:'POST',
        headers:{ 'Content-Type':'application/json', 'Authorization':'Bearer ' + token },
        body: JSON.stringify(body||{})
      });
      const txt = await r.text();
      let data = null;
      try { data = txt ? JSON.parse(txt) : null; } catch(_) { data = { raw: txt }; }
      if(!r.ok){
        const msg = (data && (data.message || data.description || data.code || data.raw)) || ('HTTP ' + r.status);
        throw new Error(msg);
      }
      return data;
    }catch(e){
      lastErr = e;
      const host = String(base).split('//').slice(1).join('//').split('/')[0] || String(base);
      const emsg = (e && e.message) ? e.message : String(e);
      hostErrors.push(host + ': ' + emsg);
      // Auth/validation error: do not switch host, show immediately.
      if(!(e instanceof TypeError)) throw e;
    }
  }
  const detail = hostErrors.length ? (' [' + hostErrors.join(' | ') + ']') : '';
  const baseMsg = (lastErr && lastErr.message) ? lastErr.message : 'Не удалось выполнить запрос к T-Bank API.';
  const hint = (lastErr instanceof TypeError)
    ? ' Браузер не смог подключиться к T-Bank API (часто это TLS/сертификат, VPN/антивирус или блокировка домена). Нажмите «Проверить доступ», откройте страницу API и примите предупреждение сертификата в этом же браузере, затем повторите. Токен при этом может быть верным.'
    : '';
  const err = new Error(baseMsg + detail + hint);
  err.name = (lastErr && lastErr.name) ? lastErr.name : 'TBankNetworkError';
  throw err;
}

function battleSyncUI(){
  const btn = document.getElementById('battleToggleBtn');
  if(btn) btn.textContent = state.battleMode ? 'Выключить бой' : 'Бой';
  const enterBtn = document.getElementById('battleEnterBtn');
  if(enterBtn) enterBtn.textContent = state.battleMode ? 'Выйти из боя' : 'Войти в бой';
  const sec = document.getElementById('battleSection');
  if(sec) sec.style.display = (state._battleSectionOpen ? 'block' : 'none');
  const layout = document.querySelector('.ml-layout');
  if(layout) layout.style.borderTop = state.battleMode ? '4px solid #f97316' : '';
  const subTitle = document.getElementById('subTitle');
  if(subTitle && state.battleMode) subTitle.textContent = (state.security?.name || '') + ' · БОЙ (T-Bank) · сделки реальные';
  else if(subTitle && !state.battleMode){ const secD=secData(); if(secD) subTitle.textContent = secD.name + ' · ' + (secD.exchangeName||'') + ' · экспорт ' + DATA.exportedAt.slice(0,19).replace('T',' '); }
}

function toggleBattleModeUI(){
  if(state.battleMode){
    exitBattleMode();
    return;
  }
  state._battleSectionOpen = !state._battleSectionOpen;
  if(state._battleSectionOpen){
    const inp = document.getElementById('battleTokenInp');
    const saved = battleLoadToken();
    if(inp && !inp.value && saved) inp.value = saved;
    const sel = document.getElementById('battleAccountSel');
    const savedAcc = battleLoadAccount();
    if(sel && savedAcc && !sel.value) sel.value = savedAcc;
    battleSetStatus('Введите токен (один раз) и нажмите «Загрузить счета».', false);
  }
  battleSyncUI();
}

async function enterBattleMode(){
  try{
    if(state.battleMode){
      exitBattleMode();
      return;
    }
    const inp = document.getElementById('battleTokenInp');
    const token = (inp && inp.value ? inp.value : '').trim() || battleLoadToken();
    if(!token){ battleSetStatus('Введите токен T-Bank для входа в бой.', true); return; }
    state.battleToken = token;
    const sel = document.getElementById('battleAccountSel');
    const accId = sel && sel.value ? sel.value : battleLoadAccount();
    if(!accId){ battleSetStatus('Выберите счёт (сначала загрузите счета).', true); return; }
    state.battleAccountId = accId;
    if(!state.battleAccounts.length){
      await loadBattleAccounts();
      if(!state.battleAccounts.length) return;
    }
    battleSaveToken(token);
    battleSaveAccount(accId);
    state.battleAccountInfo = null;
    state.battlePortfolioBalance = null;
    state.battleInstrumentId = null;
    state._battleInstrumentCandidates = null;
    state._battleStartedAt = Date.now();
    // Save trainer state so we can restore it on exit.
    state._trainerSnapshot = {
      candles: JSON.parse(JSON.stringify((tfData() && tfData().candles) || [])),
      visibleCount: state.visibleCount,
      playIndex: state.playIndex,
      started: state.started,
      playing: state.playing,
      finished: state.finished,
      position: state.position,
      entryPrice: state.entryPrice,
      entryIndex: state.entryIndex,
      qty: state.qty,
      entryExec: state.entryExec,
      stopPrice: state.stopPrice,
      takePrice: state.takePrice,
      equity: state.equity,
      realizedPnl: state.realizedPnl,
      trades: JSON.parse(JSON.stringify(state.trades||[])),
      markers: JSON.parse(JSON.stringify(state.markers||[])),
      markToMarket: state.markToMarket,
      playbackStartDt: state.playbackStartDt,
      playbackStartMs: state.playbackStartMs,
      secId: state.secId,
      tfId: state.tfId
    };
    // Clear trainer trading session before real battle.
    stopTimer();
    state.playing=false; state.started=false; state.finished=false;
    state.position='flat'; state.entryPrice=null; state.entryIdx=null; state.entryWallMs=null; state.entryDt=null; state.qty=1; state.entryCommission=0;
    state.stopPrice=null; state.takePrice=null; state.stopPriceManual=false; state.takePriceManual=false; state.pending=null;
    state.trades=[]; state.markers=[]; state.realizedPnl=0; state.markToMarket=0;
    // Сбрасываем экспортные свечи, чтобы старый график тренажёра не оставался на экране,
    // пока загружаются реальные боевые свечи T-Bank.
    if(tfData()) tfData().candles = [];
    state.visibleCount = 0; state.playIndex = 0;
    rebuildIndicators();
    state.battleMode = true;
    state._battleSectionOpen = true;
    battleSetStatus('Боевой режим включён. Загружаю счёт и реальные свечи T-Bank...', false);
    battleSyncUI();
    render();
    // Сначала определяем uid/figi текущей бумаги, чтобы принудительный опрос счёта
    // смог подхватить уже открытую по ней позицию T-Bank.
    await resolveBattleInstrumentId().catch(()=>null);
    await loadBattleAccountInfo(true).catch(()=>null);
    await loadBattleCandles(true);
    state.battleLastPrice = null;
    await loadBattleLastPrice().catch(e=>console.warn('battle last price', e));
    startBattlePoll();
    render();
  }catch(e){
    console.error('enter battle error', e);
    state.battleMode = false;
    stopBattlePoll();
    state.battleAccountInfo = null;
    state.battlePortfolioBalance = null;
    // Restore trainer snapshot on failed battle entry.
    const snap = state._trainerSnapshot;
    if(snap && (snap.secId === state.secId) && (snap.tfId === state.tfId)){
      const t = tfData();
      if(t && Array.isArray(snap.candles) && snap.candles.length) t.candles = snap.candles;
      state.visibleCount = snap.visibleCount;
      state.playIndex = snap.playIndex;
      state.started = snap.started;
      state.playing = snap.playing;
      state.finished = snap.finished;
      state.position = snap.position;
      state.entryPrice = snap.entryPrice;
      state.entryIndex = snap.entryIndex;
      state.qty = snap.qty;
      state.entryExec = snap.entryExec;
      state.stopPrice = snap.stopPrice;
      state.takePrice = snap.takePrice;
      state.equity = snap.equity;
      state.realizedPnl = snap.realizedPnl;
      state.trades = snap.trades || [];
      state.markers = snap.markers || [];
      state.markToMarket = snap.markToMarket;
      state.playbackStartDt = snap.playbackStartDt;
      state.playbackStartMs = snap.playbackStartMs;
    }
    state._trainerSnapshot = null;
    rebuildIndicators();
    battleSyncUI();
    render();
    const emsg = (e && e.message) ? e.message : String(e);
    const isFetch = (e && e.name === 'TypeError') || /failed to fetch/i.test(emsg);
    const hint = isFetch
      ? ' Браузер не смог подключиться к T-Bank API. Нажмите «Проверить доступ», откройте страницу API и примите предупреждение сертификата/доступа в этом же браузере (или проверьте VPN/антивирус/блокировку invest-public-api.*). Токен может быть верным.'
      : '';
    battleSetStatus('Не удалось войти в боевой режим: ' + emsg + hint, true);
  }
}

function exitBattleMode(){
  state.battleMode = false;
  state.battleLastPrice = null;
  stopBattlePoll();
  state.battleAccountInfo = null;
  state.battlePortfolioBalance = null;
  state._battleInterval = null;
  // Restore trainer snapshot if available.
  const snap = state._trainerSnapshot;
  if(snap && (snap.secId === state.secId) && (snap.tfId === state.tfId)){
    const t = tfData();
    if(t && Array.isArray(snap.candles) && snap.candles.length) t.candles = snap.candles;
    state.visibleCount = snap.visibleCount;
    state.playIndex = snap.playIndex;
    state.started = snap.started;
    state.playing = snap.playing;
    state.finished = snap.finished;
    state.position = snap.position;
    state.entryPrice = snap.entryPrice;
    state.entryIndex = snap.entryIndex;
    state.qty = snap.qty;
    state.entryExec = snap.entryExec;
    state.stopPrice = snap.stopPrice;
    state.takePrice = snap.takePrice;
    state.equity = snap.equity;
    state.realizedPnl = snap.realizedPnl;
    state.trades = snap.trades || [];
    state.markers = snap.markers || [];
    state.markToMarket = snap.markToMarket;
    state.playbackStartDt = snap.playbackStartDt;
    state.playbackStartMs = snap.playbackStartMs;
  }
  state._trainerSnapshot = null;
  rebuildIndicators();
  battleSetStatus('Боевой режим выключен. Возврат в режим тренажёра.', false);
  battleSyncUI();
  render();
}

async function loadBattleAccounts(){
  try{
    const inp = document.getElementById('battleTokenInp');
    const token = (inp && inp.value ? inp.value : '').trim() || battleLoadToken();
    if(!token){ battleSetStatus('Введите токен T-Bank.', true); return; }
    state.battleToken = token;
    battleSetStatus('Загружаю счета...', false);
    const data = await tbankRequest('tinkoff.public.invest.api.contract.v1.UsersService/GetAccounts', {});
    const accounts = Array.isArray(data && data.accounts) ? data.accounts : [];
    state.battleAccounts = accounts.map(a => ({ id: a.id || a.accountId || '', name: a.name || a.id || 'Счёт', status: a.status || '' }));
    const sel = document.getElementById('battleAccountSel');
    if(sel){
      sel.innerHTML = '<option value="">— выберите счёт —</option>' + state.battleAccounts.map(a =>
        '<option value="'+String(a.id).replace(/"/g,'&quot;')+'">'+esc(a.name||a.id)+' ('+esc(a.id)+')</option>'
      ).join('');
      const saved = battleLoadAccount();
      if(saved && state.battleAccounts.some(a=>String(a.id)===String(saved))) sel.value = saved;
    }
    if(!state.battleAccounts.length){ battleSetStatus('Счета не найдены. Проверьте токен и права доступа.', true); return; }
    battleSaveToken(token);
    battleSetStatus('Счета загружены. Можно войти в бой.', false);
  }catch(e){
    console.error('battle load accounts error', e);
    const emsg = (e && e.message) ? e.message : String(e);
    const isFetch = (e && e.name === 'TypeError') || /failed to fetch/i.test(emsg);
    const hint = isFetch
      ? ' Браузер не смог подключиться к T-Bank API. Нажмите «Проверить доступ», откройте страницу API и примите предупреждение сертификата/доступа в этом же браузере (или проверьте VPN/антивирус/блокировку invest-public-api.*). Токен при этом может быть верным.'
      : ' Проверьте токен/права и выбранный счёт.';
    battleSetStatus('Ошибка T-Bank: ' + emsg + hint, true);
  }
}

function battleInstField(inst, ...keys){
  if(!inst) return undefined;
  for(const k of keys){ if(inst[k] !== undefined && inst[k] !== null) return inst[k]; }
  return undefined;
}
function battleInstApiOk(inst){
  const v = battleInstField(inst, 'apiTradeAvailableFlag', 'api_trade_available_flag');
  return v === undefined ? null : !!v;
}
function battleScoreInstrument(inst, queryU){
  let score = 0;
  const ticker = String(inst.ticker||'').toUpperCase();
  const cc = String(battleInstField(inst,'classCode','class_code')||'').toUpperCase();
  const kind = String(battleInstField(inst,'instrumentType','instrument_type','instrumentKind','instrument_kind')||'').toUpperCase();
  const apiOk = battleInstApiOk(inst);
  if(apiOk === true) score += 400;
  if(apiOk === false) score -= 400; // sandbox/недоступен для торговли через API
  const tests = battleInstField(inst,'requiredTests','required_tests');
  if(Array.isArray(tests) && tests.length) score -= 250; // требуются тесты Т-Банка для сделок
  const expire = Date.parse(String(inst.expireDate || inst.expire_date || ''));
  if(Number.isFinite(expire) && expire < Date.now()) score -= 500;
  if(ticker === queryU) score += 120;
  else if(queryU && ticker.startsWith(queryU)) score += 40;
  if(cc === 'TQBR') score += 80;
  else if(cc === 'TQTF' || cc === 'TQIF' || cc === 'SPBMX') score += 20;
  if(kind.includes('SHARE')) score += 30;
  if(inst.uid) score += 5;
  return score;
}
function battleInstrumentHint(emsg, inst){
  const s = String(emsg || '');
  if(/failed to fetch|networkerror/i.test(s)) return ' Проверьте доступ к T-Bank API («Проверить доступ», сертификат/VPN).';
  if(/insufficient|недостаточно|funds|money/i.test(s)) return ' Пополните счёт или уменьшите плечо/долю входа.';
  if(/required.?test|test|запрещ|forbidden|denied|access|доступ|недоступ|not available|api/i.test(s))
    return ' У этой бумаги может быть отключена торговля через API или не пройдены обязательные тесты Т-Банка (см. брокерское приложение). api=' + (battleInstApiOk(inst) === false ? 'НЕТ' : '?');
  if(/instrument|uid|figi|not found|не найден/i.test(s)) return ' Идентификатор инструмента (uid/figi) не подходит — перебираем альтернативные варианты.';
  if(/orderid|already exists|дубл/i.test(s)) return ' Повторная заявка с тем же orderId — повторите операцию.';
  return '';
}
function battleInstrumentLabel(inst){
  const src = inst || {};
  const t = src._battleInstrumentTicker || state._battleInstrumentTicker || src.ticker || '';
  const uid = src._battleInstrumentIdUsed || state._battleInstrumentIdUsed || state.battleInstrumentId || src.uid || '';
  const figi = src._battleInstrumentFigi || state._battleInstrumentFigi || src.figi || '';
  const cc = src._battleInstrumentClassCode || state._battleInstrumentClassCode || battleInstField(src,'classCode','class_code') || '';
  const api = (typeof src._battleInstrumentApiOk !== 'undefined') ? src._battleInstrumentApiOk : state._battleInstrumentApiOk;
  const apiStr = api === true ? 'api=да' : (api === false ? 'api=НЕТ' : 'api=?');
  return [t, cc ? ('class='+cc) : '', figi ? ('figi='+figi) : '', uid ? ('uid='+uid) : '', apiStr].filter(Boolean).join(' ');
}

async function resolveBattleInstrumentId(){
  const sec = secData();
  if(!sec) throw new Error('Не выбрана бумага.');
  const query = String(sec.name || sec.code || sec.ticker || '').trim();
  if(!query) throw new Error('У бумаги нет тикера/имени для поиска в T-Bank.');
  const cacheKey = query.toUpperCase();
  if(state.battleInstrumentId && state._battleInstrumentQuery === cacheKey && Array.isArray(state._battleInstrumentCandidates) && state._battleInstrumentCandidates.length) return state.battleInstrumentId;
  const data = await tbankRequest('tinkoff.public.invest.api.contract.v1.InstrumentsService/FindInstrument', { query: query });
  let instruments = Array.isArray(data && data.instruments) ? data.instruments : [];
  const queryU = cacheKey;
  if(!instruments.length){
    try {
      const by = await tbankRequest('tinkoff.public.invest.api.contract.v1.InstrumentsService/GetInstrumentBy', {
        idType: 'INSTRUMENT_ID_TYPE_TICKER', id: query, classCode: 'TQBR'
      });
      if(by && by.instrument) instruments = [by.instrument];
    } catch(_) { /* keep empty */ }
  }
  const exactTicker = instruments.filter(x => String(x.ticker||'').toUpperCase() === queryU);
  const pool = (exactTicker.length ? exactTicker : instruments).slice().sort((a,b)=>battleScoreInstrument(b,queryU)-battleScoreInstrument(a,queryU));
  const exact = pool[0] || null;
  if(!exact || !(exact.uid || exact.figi)){
    throw new Error('Инструмент не найден в T-Bank по запросу: ' + query);
  }

  // Build candidate list (prefer api-ok/share/TQBR), keep unique ids.
  const enriched = [];
  const seen = new Set();
  for(const cand of pool.slice(0, 12)){
    const key = String(cand.uid || cand.figi || '');
    if(!key || seen.has(key)) continue;
    seen.add(key);
    let full = cand;
    try {
      const by = await tbankRequest('tinkoff.public.invest.api.contract.v1.InstrumentsService/GetInstrumentBy', {
        idType: cand.uid ? 'INSTRUMENT_ID_TYPE_UID' : 'INSTRUMENT_ID_TYPE_FIGI',
        id: cand.uid || cand.figi,
        classCode: battleInstField(cand,'classCode','class_code') || ''
      });
      if(by && by.instrument) full = { ...cand, ...by.instrument };
    } catch(_) { /* use FindInstrument result */ }
    enriched.push(full);
  }
  if(!enriched.length) enriched.push(exact);
  enriched.sort((a,b)=>battleScoreInstrument(b,queryU)-battleScoreInstrument(a,queryU));
  // Если есть инструменты с доступом к API, ставим их первыми; остальные оставляем как запасные/для диагностики.
  const tradeable = enriched.filter(x => battleInstApiOk(x) !== false);
  const ordered = tradeable.length ? tradeable.concat(enriched.filter(x => battleInstApiOk(x) === false)) : enriched;
  const pick = ordered[0];
  state.battleInstrumentCandidates = ordered;
  state._battleInstrumentCandidates = ordered;
  state.battleInstrumentId = pick.uid || pick.figi;
  state._battleInstrumentIdUsed = state.battleInstrumentId;
  state._battleInstrumentFigi = pick.figi || null;
  state._battleInstrumentQuery = cacheKey;
  state._battleInstrumentLot = Math.max(1, Number(battleInstField(pick,'lot') || pick.lot) || 1);
  state._battleInstrumentTicker = pick.ticker || query;
  state._battleInstrumentClassCode = String(battleInstField(pick,'classCode','class_code') || '');
  state._battleInstrumentApiOk = battleInstApiOk(pick);
  return state.battleInstrumentId;
}

async function placeBattleOrder(side, leverage){
  // buy  -> ORDER_DIRECTION_BUY
  // sell -> ORDER_DIRECTION_SELL
  if(state.battleBusy) { battleSetStatus('Заявка уже отправляется, подождите...', false); return; }
  const p = curPrice();
  if(p==null){ battleSetStatus('Нет текущей цены для сделки. Дождитесь загрузки свечей.', true); return; }
  const accId = state.battleAccountId || ((document.getElementById('battleAccountSel')||{}).value) || battleLoadAccount();
  if(!accId){ battleSetStatus('Не выбран счёт T-Bank. Откройте Меню -> Бой, загрузите счета и выберите счёт.', true); return; }
  state.battleAccountId = accId;
  const posBefore = state.position;
  let orderApplied = false;
  state.battleBusy = true;
  battleSetStatus('Отправляю заявку в T-Bank...', false);
  renderLeverageButtons();
  try{
    await resolveBattleInstrumentId();
    const candidates = (Array.isArray(state._battleInstrumentCandidates) && state._battleInstrumentCandidates.length)
      ? state._battleInstrumentCandidates
      : [{ uid: state.battleInstrumentId, figi: state._battleInstrumentFigi, ticker: state._battleInstrumentTicker, classCode: state._battleInstrumentClassCode, apiTradeAvailableFlag: state._battleInstrumentApiOk }];

    const isClose = (state.position === 'long' || state.position === 'short');
    let direction;
    let action;
    if(isClose){
      direction = (state.position === 'long') ? 'ORDER_DIRECTION_SELL' : 'ORDER_DIRECTION_BUY';
      action = 'close';
    } else {
      direction = (side === 'long') ? 'ORDER_DIRECTION_BUY' : 'ORDER_DIRECTION_SELL';
      action = 'open';
    }

    let battleBalance = null;
    if(action !== 'close'){
      await loadBattleAccountInfo(true);
      battleBalance = battleCash();
      if(!(Number.isFinite(battleBalance) && battleBalance > 0)){
        throw new Error('Не удалось получить остаток счёта T-Bank. Проверьте доступ токена к портфелю/лимитам и повторите.');
      }
    }

    // Перебираем все доступные варианты инструмента и оба идентификатора (uid / figi):
    // у части бумаг API принимает только uid, у части — только figi, а FindInstrument
    // может вернуть несколько инструментов с одинаковым тикером в разных классах.
    const apiCandidates = candidates.filter(c => battleInstApiOk(c) !== false);
    const pool = apiCandidates.length ? apiCandidates : candidates;
    const attempts = [];
    const seenIds = new Set();
    for(const cand of pool){
      const ids = [];
      if(cand.uid) ids.push(cand.uid);
      if(cand.figi && cand.figi !== cand.uid) ids.push(cand.figi);
      for(const id of ids){
        const key = String(id);
        if(seenIds.has(key)) continue;
        seenIds.add(key);
        attempts.push({ cand, id });
      }
    }

    const errors = [];
    let res = null;
    let used = null;
    const baseOrderId = String(Date.now()) + '-' + Math.random().toString(16).slice(2);
    for(let i=0; i<attempts.length; i++){
      const { cand, id: instrumentId } = attempts[i];
      const lot = Math.max(1, Number(battleInstField(cand,'lot') || state._battleInstrumentLot) || 1);
      let qtyLots;
      if(action === 'close'){
        // В боевом режиме state.qty — принятые/купленные тренажёром лоты
        // (не делим на lot повторно и не закрываем докупку вне тренажёра).
        const maxLots = Math.max(1, Math.round(Number(state.battleQtyLots) || Number(state.qty) || 1));
        qtyLots = Math.max(1, Math.min(maxLots, Math.round(Number(state.qty) || 0)));
      } else {
        const frac = leveragedFraction(leverage);
        const qtyUnits = Math.floor((Number(battleBalance) * frac) / p);
        qtyLots = Math.floor(qtyUnits / lot);
        if(!(qtyLots > 0)){
          const need = (p * lot).toFixed(2);
          const levText = (leverage === 0 || leverage === 'base') ? 'база ' + Math.round(baseOrderFraction()*100) + '%' : levLabel(leverage);
          throw new Error('Недостаточно средств для минимального лота. Остаток: ' + Number(battleBalance).toFixed(2) + ' ₽, цена: ' + p + ', лот: ' + lot + ', нужно минимум ~' + need + ' ₽ на 1 лот (выбрано ' + levText + ', доля ' + Math.round(frac*100) + '%).');
        }
      }
      const body = {
        accountId: accId,
        instrumentId: instrumentId,
        quantity: String(qtyLots),
        direction: direction,
        orderType: 'ORDER_TYPE_MARKET',
        orderId: baseOrderId + '-' + i
      };
      try {
        res = await tbankRequest('tinkoff.public.invest.api.contract.v1.OrdersService/PostOrder', body);
        used = { ...cand, _usedLot: lot, _usedQtyLots: qtyLots, _usedInstrumentId: instrumentId };
        break;
      } catch(e) {
        const msg = String((e && e.message) || e || '');
        const line = String(cand.ticker || state._battleInstrumentTicker || '') + ' [' + instrumentId + ']: ' + msg;
        if(!errors.includes(line)) errors.push(line);
        // Сетевая ошибка (TLS/сертификат/блокировка) одинакова для всех вариантов — не делаем лишние запросы.
        if(e && (e.name === 'TypeError' || e.name === 'TBankNetworkError')) break;
      }
    }

    if(!res){
      const firstMsg = errors.length ? errors.slice(0, 3).join(' | ') : ('Не найден доступный для API инструмент. ' + battleInstrumentLabel());
      const err = new Error(firstMsg);
      err.battleHint = battleInstrumentHint(firstMsg, pool[0]);
      throw err;
    }

    // Remember actually used instrument.
    if(used){
      state.battleInstrumentId = used._usedInstrumentId || state.battleInstrumentId;
      state._battleInstrumentIdUsed = state.battleInstrumentId;
      state._battleInstrumentFigi = used.figi || state._battleInstrumentFigi;
      state._battleInstrumentTicker = used.ticker || state._battleInstrumentTicker;
      state._battleInstrumentClassCode = String(battleInstField(used,'classCode','class_code') || state._battleInstrumentClassCode || '');
      state._battleInstrumentApiOk = battleInstApiOk(used);
      state._battleInstrumentLot = Math.max(1, Number(battleInstField(used,'lot') || used._usedLot || 1));
    }

    const dt = curDt() || new Date().toISOString();
    const usedLot = Math.max(1, Number(used && used._usedLot) || state._battleInstrumentLot || 1);
    const usedQtyLots = Math.max(1, Number(used && used._usedQtyLots) || 1);
    // Учитываем только тот объём, который открыл/принял тренажёр.
    const accQty = state._battleAcceptedQty || (state._battleAcceptedQty = {});
    const accKey = battleInstrumentKey();
    if(action === 'open'){
      accQty[accKey] = { side, lots: usedQtyLots };
    } else if(accQty[accKey] && accQty[accKey].side === posBefore){
      accQty[accKey].lots = Math.max(0, accQty[accKey].lots - usedQtyLots);
      if(!(accQty[accKey].lots > 0)) delete accQty[accKey];
    }
    // Позиция, остаток и финрез после сделки берём из реального счёта, а не из симуляции.
    state.markers.push({ idx: Math.max(0,state.visibleCount-1), dt, price: p, side: (action==='close' ? (state.position==='long'?'sell':'buy') : (side==='long'?'buy':'sell')), kind: action, pnlPct: 0 });
    await loadBattleAccountInfo(true).catch(()=>null);
    const usedPrice = (p * usedLot * usedQtyLots);
    const balTxt = (Number.isFinite(battleEquity()) && battleEquity()>0) ? (' остаток ' + Number(battleEquity()).toFixed(2) + ' ₽') : '';
    battleSetStatus('Заявка T-Bank отправлена: ' + direction.replace('ORDER_DIRECTION_','') + ', лотов=' + usedQtyLots + ' x lot ' + usedLot + ' (~' + usedPrice.toFixed(2) + ' ₽)' + balTxt + ' (' + battleInstrumentLabel(used||{}) + ').', false);
    render();
    return res;
  }catch(e){
    console.error('battle order error', e);
    // Заявка отклонена: возвращаем кнопки и состояние в состояние фактической позиции,
    // чтобы не было рассинхрона «кнопки на закрытие, а позиции нет».
    if(!orderApplied){
      state.position = posBefore;
      if(state.battleAccountInfo) syncBattleStateFromAccount();
    }
    // Сбрасываем кэш инструмента, чтобы следующая попытка заново определила его в T-Bank.
    state.battleInstrumentId = null;
    state._battleInstrumentCandidates = null;
    state._battleInstrumentQuery = '';
    state._battleInstrumentIdUsed = null;
    const emsg = (e && e.message) ? e.message : String(e);
    const hint = (e && e.battleHint) ? e.battleHint : battleInstrumentHint(emsg);
    const isFetch = (e && e.name === 'TypeError') || /failed to fetch/i.test(emsg);
    const netHint = isFetch ? ' Нажмите «Проверить доступ» и примите предупреждение сертификата/доступа в этом браузере.' : '';
    battleSetStatus('Ошибка заявки T-Bank (заявка отклонена): ' + emsg + ' [' + battleInstrumentLabel() + ']' + hint + ' Кнопки возвращены в исходное состояние.' + netHint, true);
  }finally{
    state.battleBusy = false;
    renderLeverageButtons();
    renderFinanceWidgets();
  }
}

function toggleIndPanel(){
  state.indOpen = !state.indOpen;
  const w=document.getElementById('indWrap'); if(w) w.classList.toggle('open', !!state.indOpen);
  const b=document.getElementById('indToggleBtn'); if(b) b.textContent = state.indOpen ? 'Скрыть индикаторы' : 'Показать индикаторы';
}
function closePickers(){ state.paperPickerOpen=false; state.tfPickerOpen=false; state.secTfPickerOpen=false; syncPickers(); }
function syncPickers(){
  const pp=document.getElementById('paperPicker');
  const tp=document.getElementById('tfPicker');
  const pv=document.getElementById('widgetPaperValue');
  const tv=document.getElementById('widgetTfValue');
  if(pv) pv.textContent = secName();
  if(tv) tv.textContent = tfLabel();
  const sv=document.getElementById('widgetSecTfValue');
  if(sv) sv.textContent = secondaryLabel();
  if(pp){
    pp.classList.toggle('open', !!state.paperPickerOpen);
    const list = Array.isArray(DATA.securities) ? DATA.securities : [];
    pp.innerHTML = (list.length ? list.map(sec => '<button type="button" class="'+(String(sec.id)===String(state.secId)?'active':'')+'" onclick="changeSec('+sec.id+')">'+esc(sec.name||('Sec '+sec.id))+'</button>').join('') : '<div style="padding:8px;color:#64748b;font-size:12px">Нет бумаг в экспорте</div>')
      + '<button type="button" class="ml-picker-add" onclick="openAddSecurityForm()">… Добавить бумагу</button>';
    positionPicker(pp, document.getElementById('widgetPaper'));
  }
  if(tp){
    const sec=secData();
    const opts = tfOptionsForSec(sec);
    tp.classList.toggle('open', !!state.tfPickerOpen);
    tp.innerHTML = opts.length ? opts.map(o => '<button type="button" class="'+(String(o.key)===String(state.tfKey)?'active':'')+'" onclick="changeTf(&quot;'+o.key+'&quot;)">'+esc(o.label)+'</button>').join('') : '<div style="padding:8px;color:#64748b;font-size:12px">Нет таймфреймов</div>';
    positionPicker(tp, document.getElementById('widgetTf'));
  }
  const sp=document.getElementById('secTfPicker');
  if(sp){
    const opts=secondaryTfOptionsForSec(secData());
    sp.classList.toggle('open', !!state.secTfPickerOpen);
    sp.innerHTML = opts.length
      ? '<div class="ml-picker-title">Доп. ТФ (кратный базовому)</div><button type="button" class="'+(!state.secondaryTfKey?'active':'')+'" onclick="changeSecondaryTf(&quot;&quot;)">Не выбран</button>'+opts.map(o => '<button type="button" class="'+(String(o.key)===String(state.secondaryTfKey)?'active':'')+'" onclick="changeSecondaryTf(&quot;'+o.key+'&quot;)">'+esc(o.label)+'</button>').join('')
      : '<div style="padding:8px;color:#64748b;font-size:12px">Нет кратных таймфреймов</div>';
    positionPicker(sp, document.getElementById('widgetSecTf'));
  }
}
function positionPicker(picker, anchor){
  if(!picker || !anchor) return;
  const area=document.getElementById('page'); if(!area) return;
  const left=Math.max(8, Math.min(Math.max(8, area.clientWidth-picker.offsetWidth-8), anchor.offsetLeft));
  const top=Math.max(8, Math.min(Math.max(8, area.clientHeight-picker.offsetHeight-8), anchor.offsetTop+anchor.offsetHeight+6));
  picker.style.left = left + 'px';
  picker.style.top = top + 'px';
}
function onWidgetClick(ev, kind){
  if(suppressWidgetClick){ ev.preventDefault(); ev.stopPropagation(); return; }
  if(kind==='paper'){ state.paperPickerOpen=!state.paperPickerOpen; state.tfPickerOpen=false; state.secTfPickerOpen=false; }
  if(kind==='tf'){ state.tfPickerOpen=!state.tfPickerOpen; state.paperPickerOpen=false; state.secTfPickerOpen=false; }
  if(kind==='secTf'){ state.secTfPickerOpen=!state.secTfPickerOpen; state.tfPickerOpen=false; state.paperPickerOpen=false; }
  syncPickers();
}
const WIDGET_IDS=['widgetTotal','widgetAnnual','widgetPaper','widgetTf','widgetSecTf'];
function isRotatedLayout(){ return document.documentElement.classList.contains('ml-rotated'); }
function syncScreenOrientation(){
  const portraitViewport = window.innerHeight > window.innerWidth;
  const desktopPortrait = portraitViewport && isDesktopPortraitAllowed();
  const rotated = portraitViewport && !desktopPortrait;
  document.documentElement.classList.toggle('ml-rotated', rotated);
  document.documentElement.classList.toggle('ml-desktop-portrait', desktopPortrait);
  return rotated;
}
// На небольших экранах (по фактическим размерам окна, без определения типа устройства)
// нижний ряд кнопок покупки/продажи скрыт: покупка/продажа доступны в боковых полосах,
// а вся освободившаяся область отдаётся графику.
// Нижний ряд показываем только на планшетах и крупнее; любой телефон, включая
// самый большой, считается компактным экраном.
// Важно: на телефоне браузер может раздувать layout viewport (innerWidth/innerHeight)
// до «десктопных» размеров (режим «версия для ПК», масштаб, WebView), поэтому
// дополнительно смотрим физический размер экрана (screen) у устройств без мыши.
// Планшет начинается с 768 px по короткой стороне (iPad mini 768x1024).
const COMPACT_SHORT_SIDE_PX = 760;
const COMPACT_LONG_SIDE_PX = 1000;
const PHONE_SCREEN_SHORT_SIDE_PX = 768;
// Портретный режим без поворота разрешён только на крупных не-мобильных экранах:
// короткая сторона окна не меньше COMPACT_LONG_SIDE_PX (1000 px), т.е. монитор
// от ~1080p в портретной ориентации; телефоны/планшеты и маленькие окна
// по-прежнему поворачиваются на 90°.
const DESKTOP_PORTRAIT_MIN_SIDE_PX = 1000;
function isCompactTradeScreen(){
  const w = window.innerWidth || document.documentElement.clientWidth;
  const h = window.innerHeight || document.documentElement.clientHeight;
  const smallViewport = Math.min(w, h) < COMPACT_SHORT_SIDE_PX || Math.max(w, h) < COMPACT_LONG_SIDE_PX;
  const fine = window.matchMedia ? window.matchMedia('(pointer: fine)').matches : false;
  const coarse = window.matchMedia ? window.matchMedia('(pointer: coarse)').matches : false;
  const sw = window.screen ? window.screen.width : w;
  const sh = window.screen ? window.screen.height : h;
  // Резерв для телефона с подключённой мышью (тогда pointer: fine может стать true):
  // физический экран всё равно меньше планшета.
  const mobileUa = /Android|iPhone|iPod|Mobile/i.test(navigator.userAgent || '');
  const phoneScreen = ((!fine && (coarse || navigator.maxTouchPoints > 0)) || mobileUa) && Math.min(sw, sh) < PHONE_SCREEN_SHORT_SIDE_PX;
  return smallViewport || phoneScreen;
}
function isDesktopPortraitAllowed(){
  if(isCompactTradeScreen()) return false;
  const w = window.innerWidth || document.documentElement.clientWidth;
  const h = window.innerHeight || document.documentElement.clientHeight;
  return Math.min(w, h) >= DESKTOP_PORTRAIT_MIN_SIDE_PX;
}
function syncCompactTradeLayout(){
  const compact = isCompactTradeScreen();
  document.documentElement.classList.toggle('ml-compact-trade', compact);
  const info=document.getElementById('screenInfo');
  if(info){
    const w=window.innerWidth||document.documentElement.clientWidth;
    const h=window.innerHeight||document.documentElement.clientHeight;
    const sw=window.screen?window.screen.width:w, sh=window.screen?window.screen.height:h;
    info.textContent='Экран: '+sw+'×'+sh+' · окно: '+w+'×'+h+' · нижний ряд: '+(compact?'скрыт':'показан');
  }
  return compact;
}
/** Локальные координаты указателя внутри элемента с учётом поворота страницы на 90°. */
function localPoint(ev, el){
  const r=el.getBoundingClientRect();
  if(isRotatedLayout()){
    // .page повёрнут по часовой стрелке и сдвинут на 100dvw:
    // локальная X = clientY - top, локальная Y = right - clientX.
    return { x: ev.clientY - r.top, y: r.right - ev.clientX };
  }
  return { x: ev.clientX - r.left, y: ev.clientY - r.top };
}
function clampWidgetsToArea(){
  // Координаты виджетов считаются от .page, поэтому они могут заходить и на нижний ряд кнопок.
  const area=document.getElementById('page'); if(!area) return;
  const maxW=Math.max(0, area.clientWidth), maxH=Math.max(0, area.clientHeight);
  WIDGET_IDS.forEach(id=>{
    const el=document.getElementById(id); if(!el) return;
    const left=Math.min(Math.max(0, maxW-el.offsetWidth), Math.max(0, el.offsetLeft));
    const top=Math.min(Math.max(0, maxH-el.offsetHeight), Math.max(0, el.offsetTop));
    el.style.left=left+'px'; el.style.top=top+'px'; el.style.right='auto'; el.style.bottom='auto';
  });
}
function resetMobileView(){
  WIDGET_IDS.forEach(id=>{
    const el=document.getElementById(id); if(!el) return;
    el.style.left=''; el.style.top=''; el.style.right=''; el.style.bottom='';
  });
  const wTotal=document.getElementById('widgetTotal'); if(wTotal){ wTotal.style.left='84px'; wTotal.style.top='10px'; }
  const wAnnual=document.getElementById('widgetAnnual'); if(wAnnual){ wAnnual.style.left='84px'; wAnnual.style.top='84px'; }
  const wPaper=document.getElementById('widgetPaper'); if(wPaper){ wPaper.style.left='214px'; wPaper.style.top='10px'; }
  const wTf=document.getElementById('widgetTf'); if(wTf){ wTf.style.left='214px'; wTf.style.top='84px'; }
  const wSec=document.getElementById('widgetSecTf'); if(wSec){ wSec.style.left='214px'; wSec.style.top='158px'; }
  state.paperPickerOpen=false; state.tfPickerOpen=false; state.menuOpen=false;
  chartGeom.zoom=1; chartGeom.panPx=0;
  try{ localStorage.removeItem(MOBILE_LAYOUT_KEY); }catch(_){ }
  clampWidgetsToArea();
  toggleMenu(false); syncPickers();
}
function applySavedWidgetPositions(){
  try{
    const raw=localStorage.getItem(MOBILE_LAYOUT_KEY); if(!raw) return;
    const pos=JSON.parse(raw); if(!pos || typeof pos!=='object') return;
    const area=document.getElementById('page');
    WIDGET_IDS.forEach(id=>{
      const p=pos[id]; const el=document.getElementById(id);
      if(!p || !el || typeof p.left!=='number' || typeof p.top!=='number') return;
      const maxLeft=area?Math.max(0,area.clientWidth-el.offsetWidth):Math.max(0,p.left);
      const maxTop=area?Math.max(0,area.clientHeight-el.offsetHeight):Math.max(0,p.top);
      el.style.left=Math.min(maxLeft,Math.max(0,p.left))+'px';
      el.style.top=Math.min(maxTop,Math.max(0,p.top))+'px';
      el.style.right='auto'; el.style.bottom='auto';
    });
  }catch(_){ }
}
function persistWidgetPositions(){
  try{
    const pos={};
    WIDGET_IDS.forEach(id=>{
      const el=document.getElementById(id); if(!el) return;
      pos[id]={left:Math.max(0,Math.round(el.offsetLeft)), top:Math.max(0,Math.round(el.offsetTop))};
    });
    localStorage.setItem(MOBILE_LAYOUT_KEY, JSON.stringify(pos));
  }catch(_){ }
}
function startWidgetDrag(ev, id){
  if(ev.button!==undefined && ev.button!==0) return;
  if(ev.target && ev.target.closest && ev.target.closest('.ml-sec-step')) return;
  const el=document.getElementById(id); const area=document.getElementById('page');
  if(!el||!area) return;
  const pe=localPoint(ev, el), pa=localPoint(ev, area);
  widgetDrag={id:(ev.pointerId!==undefined?ev.pointerId:'mouse'), el, area, offsetX:pe.x, offsetY:pe.y, startX:pa.x, startY:pa.y, moved:false};
  try{ el.setPointerCapture(ev.pointerId); }catch(_){ }
}
function onWidgetDragMove(ev){
  if(!widgetDrag) return;
  const pid=(ev.pointerId!==undefined?ev.pointerId:'mouse');
  if(pid!==widgetDrag.id) return;
  const p=localPoint(ev, widgetDrag.area);
  const dx=p.x-widgetDrag.startX, dy=p.y-widgetDrag.startY;
  if(!widgetDrag.moved && Math.abs(dx)+Math.abs(dy) < 4) return;
  widgetDrag.moved=true;
  const maxLeft=Math.max(0, widgetDrag.area.clientWidth-widgetDrag.el.offsetWidth);
  const maxTop=Math.max(0, widgetDrag.area.clientHeight-widgetDrag.el.offsetHeight);
  const left=Math.min(maxLeft, Math.max(0, p.x-widgetDrag.offsetX));
  const top=Math.min(maxTop, Math.max(0, p.y-widgetDrag.offsetY));
  widgetDrag.el.style.left=left+'px'; widgetDrag.el.style.top=top+'px'; widgetDrag.el.style.right='auto'; widgetDrag.el.style.bottom='auto';
}
function onWidgetDragEnd(ev){
  if(!widgetDrag) return;
  const pid=(ev.pointerId!==undefined?ev.pointerId:'mouse');
  if(pid!==widgetDrag.id) return;
  if(widgetDrag.moved){ persistWidgetPositions(); suppressWidgetClick=true; setTimeout(()=>{ suppressWidgetClick=false; }, 0); }
  widgetDrag=null;
}
function renderLeverageButtons(){
  const can = canTradeNow();
  const busy = !!state.battleBusy && state.battleMode;
  const buyIsClose = !busy && state.position==='long';
  const sellIsClose = !busy && state.position==='short';
  ['sellZone','sellStrip'].forEach(id=>{
    const el=document.getElementById(id); if(el) el.classList.toggle('ml-trade-zone-close', sellIsClose);
  });
  ['buyZone','buyStrip'].forEach(id=>{
    const el=document.getElementById(id); if(el) el.classList.toggle('ml-trade-zone-close', buyIsClose);
  });
  // Кнопки создаются один раз и затем только обновляются на месте: пересоздание DOM
  // на каждом тике/опросе цены съедало клик между pointerdown и pointerup.
  const syncLev = (id, levels, side, isClose)=>{
    const el=document.getElementById(id); if(!el) return;
    if(el.querySelectorAll('.ml-lev').length !== levels.length){
      el.innerHTML = levels.map(l=>'<button type="button" class="ml-lev" onclick="'+(isClose?'closeAllPositions()':(side+'('+l+')'))+'">'+levLabel(l)+'</button>').join('');
    }
    Array.from(el.querySelectorAll('.ml-lev')).forEach((btn, i)=>{
      const l=levels[i];
      const disBusy = busy;
      const dis = disBusy || (isClose ? !can : (state.position==='flat' ? !can : true));
      // Неактивные кнопки при открытой позиции делаем очень бледными;
      // кнопки закрытия остаются ярко-оранжевыми.
      const blocked = dis && !isClose && !busy;
      const cls='ml-lev ml-lev-'+side+(isClose?' ml-lev-close':'')+(busy?' ml-lev-busy':'')+(blocked?' ml-lev-blocked':'');
      // Пока заявка уходит в T-Bank, не переключаем кнопки на «закрытие»:
      // позиция ещё не подтверждена, а при отказе кнопки должны вернуться в исходный вид.
      const effClose = busy ? false : isClose;
      const action = effClose ? 'closeAllPositions()' : (side+'('+l+')');
      const label = busy ? '⏳' : levLabel(l);
      const title = busy ? 'Заявка отправляется в T-Bank...' : (effClose ? 'Закрыть позицию' : leverageTitle(l));
      if(btn.className!==cls) btn.className=cls;
      if(btn.disabled!==dis) btn.disabled=dis;
      if(btn.getAttribute('onclick')!==action) btn.setAttribute('onclick', action);
      if(btn.getAttribute('title')!==title) btn.setAttribute('title', title);
      if(btn.textContent!==label) btn.textContent=label;
    });
  };
  // Снизу: минимальное плечо ближе к центру, максимальное — у краёв (симметрично).
  // Сбоку: максимальное плечо сверху, минимальное снизу.
  syncLev('sellLev', LEV_SELL.slice().reverse(), 'sell', sellIsClose);
  syncLev('buyLev', LEV_BUY, 'buy', buyIsClose);
  syncLev('sellStripBtns', LEV_SELL.slice().reverse(), 'sell', sellIsClose);
  syncLev('buyStripBtns', LEV_BUY.slice().reverse(), 'buy', buyIsClose);
}

const chartScrub = { active:false, pointerId:-1, lastX:0, lastY:0 };
// Геометрия основной ценовой панели — нужна для отрисовки и перетаскивания линий SL/TP.
// zoom: 1 = обычный масштаб; >1 = приближение (крупнее свечи), <1 = отдаление.
const chartGeom = { left:10, priceTop:10, priceH:100, maxP:1, minP:0, cw:1, panPx:0, zoom:1 };
const chartHover = { active:false, idx:-1, x:0, y:0 };
const chartDrawGeom = { left:10, cw:1, top:10, bottom:100, start:0, count:0, xStep:1, rev:false, canvasId:'chart' };
const chartPointers = new Map();
const chartPinch = { active:false, startDist:0, startZoom:1 };
function chartPinchDist(){
  const pts = Array.from(chartPointers.values());
  return pts.length >= 2 ? Math.max(1, Math.hypot(pts[0].x-pts[1].x, pts[0].y-pts[1].y)) : 0;
}
const signalDrag = { active:false, pointerId:-1, kind:null };
const signalLabelBoxes = { sl:null, tp:null };
const SIGNAL_HIT_PX = 12;
function activeSignalLevels(){
  if(state.position==='flat' || state.entryPrice==null) return [];
  const out=[];
  if(state.signalSlAuto && state.stopPrice!=null && +state.stopPrice>0) out.push({kind:'sl', price:+state.stopPrice});
  if(state.signalTpAuto && state.takePrice!=null && +state.takePrice>0) out.push({kind:'tp', price:+state.takePrice});
  return out;
}
function chartYForPrice(p){ return chartGeom.priceTop + (chartGeom.maxP-p)/(chartGeom.maxP-chartGeom.minP)*chartGeom.priceH; }
function chartPriceForY(y){ return chartGeom.maxP - (y-chartGeom.priceTop)/chartGeom.priceH*(chartGeom.maxP-chartGeom.minP); }
function hitSignalTrailBox(x,y){
  const b=signalLabelBoxes['sl'];
  if(!b || !b.checkBox) return null;
  const cb=b.checkBox;
  if(x>=cb.x && x<=cb.x+cb.w && y>=cb.y && y<=cb.y+cb.h) return 'sl';
  return null;
}
function hitSignalLine(y){
  let best=null, bestD=SIGNAL_HIT_PX;
  for(const lv of activeSignalLevels()){
    const d=Math.abs(chartYForPrice(lv.price)-y);
    if(d<=bestD){ bestD=d; best=lv.kind; }
  }
  return best;
}
function onChartPointerDown(e){
  // Линии SL/TP перетаскиваются мышью/пальцем прямо по графику (приоритет над перемоткой).
  if(!state.battleMode && e.button!=null && e.button!==0) return;
  if(!state.battleMode && e.currentTarget){
    chartPointers.set(e.pointerId, localPoint(e, e.currentTarget));
    // Щипок двумя пальцами: сведение уменьшает масштаб, разведение увеличивает.
    if(chartPointers.size>=2){
      chartPinch.active=true;
      chartPinch.startDist=chartPinchDist();
      chartPinch.startZoom=clampChartZoom(chartGeom.zoom);
      chartScrub.active=false; signalDrag.active=false;
      try{ e.currentTarget.setPointerCapture(e.pointerId); }catch(err){}
      e.preventDefault(); e.stopPropagation();
      return;
    }
  }
  // Галочка Trail на метке SL/TP работает и в боевом режиме (только переключает трейл).
  {
    const p=localPoint(e, e.currentTarget);
    const trailHit=hitSignalTrailBox(p.x, p.y);
    if(trailHit){
      toggleSignalTrail(trailHit);
      try{ e.currentTarget.setPointerCapture(e.pointerId); }catch(err){}
      e.preventDefault(); e.stopPropagation();
      return;
    }
  }
  if(!state.battleMode){
    const p=localPoint(e, e.currentTarget);
    const hit=hitSignalLine(p.y);
    if(hit && p.x>=chartGeom.left && p.x<=chartGeom.left+chartGeom.cw){
      signalDrag.active=true; signalDrag.pointerId=e.pointerId; signalDrag.kind=hit;
      chartScrub.active=false;
      try{ e.currentTarget.setPointerCapture(e.pointerId); }catch(err){}
      e.preventDefault(); e.stopPropagation();
      return;
    }
  }
  // Перемотка графика перетаскиванием доступна сразу, до нажатия «Старт»;
  // в боевом режиме график всегда показывает последние свечи T-Bank.
  if(state.battleMode) return;
  clearChartHover(false);
  const p=localPoint(e, e.currentTarget);
  chartScrub.active=true; chartScrub.pointerId=e.pointerId; chartScrub.lastX=p.x; chartScrub.lastY=p.y;
  try{ e.currentTarget.setPointerCapture(e.pointerId); }catch(err){}
}
function updateChartHoverFromEvent(e){
  if(!e || chartScrub.active || signalDrag.active || chartPinch.active) { clearChartHover(false); return; }
  const canvas=document.getElementById('chart');
  if(!canvas) { clearChartHover(false); return; }
  const p=localPoint(e, canvas);
  const g=chartDrawGeom;
  if(!g || g.canvasId!=='chart' || g.count<=0){ clearChartHover(false); return; }
  const x=p.x, y=p.y;
  // Only show hint over chart drawing area (price pane region).
  if(x < g.left || x > g.left + g.cw || y < g.top || y > g.bottom){ clearChartHover(false); return; }
  const rel = (x - g.left) / Math.max(1e-9, g.xStep);
  let iLocal = Math.floor(rel);
  iLocal = Math.max(0, Math.min(g.count-1, iLocal));
  const idx = g.rev ? (g.start + (g.count-1 - iLocal)) : (g.start + iLocal);
  if(chartHover.active && chartHover.idx===idx) return;
  chartHover.active=true; chartHover.idx=idx; chartHover.x=x; chartHover.y=y;
  drawChartAll();
}
function clearChartHover(redraw){
  if(!chartHover.active){ return; }
  chartHover.active=false; chartHover.idx=-1;
  if(redraw!==false) drawChartAll();
}

function onChartPointerMove(e){
  const canvas=document.getElementById('chart');
  if(e && e.currentTarget && chartPointers.has(e.pointerId)){
    chartPointers.set(e.pointerId, localPoint(e, e.currentTarget));
  }
  if(chartPinch.active){
    if(chartPointers.size<2) return;
    const dist=chartPinchDist();
    if(dist>0 && setChartZoom(chartPinch.startZoom * (dist / chartPinch.startDist))) render();
    if(e && e.preventDefault) e.preventDefault();
    return;
  }
  if(signalDrag.active){
    if(e.pointerId!==signalDrag.pointerId) return;
    if(state.position==='flat'){
      signalDrag.active=false; signalDrag.kind=null;
      try{ canvas.releasePointerCapture(e.pointerId); }catch(err){}
      render();
      return;
    }
    const p=localPoint(e, canvas);
    const price=chartPriceForY(p.y);
    if(Number.isFinite(price) && price>0){
      // Only manual drag changes signal price.
      applyManualSignalDrag(signalDrag.kind, price);
      maybeAutoCloseBySignal();
      if(state.position==='flat'){
        signalDrag.active=false; signalDrag.kind=null;
        try{ canvas.releasePointerCapture(e.pointerId); }catch(err){}
      }
      render();
    }
    return;
  }
  if(canvas){
    const p=localPoint(e, canvas);
    canvas.style.cursor = hitSignalTrailBox(p.x,p.y) ? 'pointer' : (!state.battleMode && hitSignalLine(p.y) ? 'ns-resize' : (chartScrub.active ? 'grabbing' : 'crosshair'));
  }
  if(!chartScrub.active){
    updateChartHoverFromEvent(e);
    return;
  }
  clearChartHover(false);
  if(e.pointerId!==chartScrub.pointerId) return;
  const w = canvas ? Math.max(1, canvas.clientWidth) : 1;
  const p=localPoint(e, canvas||e.currentTarget);
  const dx = p.x - chartScrub.lastX;
  const dy = p.y - chartScrub.lastY;
  let changed = false;
  const pxPerBar = Math.max(1, (w - CHART_SIDE_PADS) / Math.max(1, chartFitCount(w)));
  const whole = Math.trunc(dx / pxPerBar);
  if(whole !== 0){
    const delta = -whole; // drag right => назад, drag left => вперёд
    chartScrub.lastX += whole * pxPerBar;
    if(isComposedMode()){
      const base=composedBaseCandles();
      const ratio=Math.max(1, Math.round((state.composedTargetSec||300)/Math.max(1,(state.composedBaseSec||60))));
      const deltaBase = Math.trunc(delta * ratio) || (delta>0?1:-1);
      const nextBase = Math.max(0, Math.min(base.length, (state.baseVisibleCount||0) + deltaBase));
      if(nextBase !== state.baseVisibleCount){
        state.baseVisibleCount = nextBase;
        const agg=candles(); state.visibleCount=agg.length; state.playIndex=state.visibleCount;
        refreshSecondary();
        maybeExecutePending(); maybeAutoCloseBySignal();
        trailSignalLevels(curPrice());
        if(state.baseVisibleCount>=base.length){ state.finished=true; state.playing=false; stopTimer(); }
        else if(state.finished){ state.finished=false; }
        changed = true;
      }
    } else {
      const t=tfData(); const max = t ? (t.candles||[]).length : 0;
      const next = Math.max(0, Math.min(max, state.visibleCount + delta));
      if(next !== state.visibleCount){
        state.visibleCount = next;
        state.playIndex = state.visibleCount;
        refreshSecondary();
        const c=t?t.candles:[];
        if(state.position!=='flat' && c[state.visibleCount-1]) maybeAutoCloseBySignal(c[state.visibleCount-1]);
        trailSignalLevels(curPrice());
        changed = true;
      }
    }
  }
  // Вертикальный свайп/перетаскивание сдвигает ценовую ось, чтобы SL/TP за краем экрана были видны.
  if(Math.abs(dy) >= 1){
    chartGeom.panPx = (Number(chartGeom.panPx)||0) + dy;
    chartScrub.lastY = p.y;
    changed = true;
  }
  if(changed) render();
}
function onChartPointerUp(e){
  if(e && e.pointerId!=null) chartPointers.delete(e.pointerId);
  if(chartPinch.active){
    if(chartPointers.size>=2){
      // Один из пальцев отпустили, но два ещё остались — продолжаем щипок без скачка масштаба.
      chartPinch.startDist=chartPinchDist();
      chartPinch.startZoom=clampChartZoom(chartGeom.zoom);
      return;
    }
    chartPinch.active=false;
    chartScrub.active=false; chartScrub.pointerId=-1;
    signalDrag.active=false; signalDrag.pointerId=-1; signalDrag.kind=null;
    return;
  }
  if(signalDrag.active){
    if(e && e.pointerId!=null && e.pointerId!==signalDrag.pointerId) return;
    signalDrag.active=false; signalDrag.pointerId=-1; signalDrag.kind=null;
    try{ const cv=document.getElementById('chart'); if(cv) cv.releasePointerCapture(e.pointerId); }catch(err){}
    maybeAutoCloseBySignal();
    render();
    return;
  }
  if(!chartScrub.active) return;
  if(e && e.pointerId!=null && e.pointerId!==chartScrub.pointerId) return;
  chartScrub.active=false; chartScrub.pointerId=-1;
  try{ const cv=document.getElementById('chart'); if(cv) cv.releasePointerCapture(e.pointerId); }catch(err){}
}
// Масштаб колесом мыши: вверх (deltaY<0) — приблизить, вниз — отдалить.
function onChartWheel(e){
  if(state.battleMode) return;
  if(e && e.preventDefault) e.preventDefault();
  const scale = e && e.deltaMode===1 ? 16 : (e && e.deltaMode===2 ? 100 : 1);
  const dy = (Number(e && e.deltaY)||0) * scale;
  if(!dy) return;
  const factor = Math.max(0.55, Math.min(1.8, Math.exp(-dy / 500)));
  if(setChartZoom(clampChartZoom(chartGeom.zoom) * factor)) render();
}
function onChartDoubleClick(){
  if(state.battleMode) return;
  chartGeom.zoom=1; chartGeom.panPx=0;
  render();
}

function init(){
  const indType=document.getElementById('indType');
  IND_DEFS.forEach(d=>{ const o=document.createElement('option'); o.value=d.code; o.textContent=d.name; indType.appendChild(o); });
  indType.addEventListener('change', ()=>{ const d=IND_DEFS.find(x=>x.code===indType.value)||IND_DEFS[0]; document.getElementById('indPeriod').value=String(d.period); document.getElementById('indPeriod').style.display=d.hasPeriod?'':'none'; document.getElementById('indDegree').style.display=d.hasDegree?'':'none'; document.getElementById('indAtrPeriod').style.display=d.hasAtrPeriod?'':'none'; document.getElementById('indK').style.display=d.hasWidthK?'':'none'; if(d.hasDegree) document.getElementById('indDegree').value=String(d.degree||2); if(d.hasAtrPeriod) document.getElementById('indAtrPeriod').value=String(d.atrPeriod||d.period); if(d.hasWidthK) document.getElementById('indK').value=String(d.widthK==null?2.75:d.widthK); });
  indType.dispatchEvent(new Event('change'));
  const sr=document.getElementById('speedRange'); if(sr){ sr.max=String(SPEEDS.length-1); sr.value=String(Math.max(0,SPEEDS.findIndex(x=>x[0]===state.speedMs))); }
  setSpeed(state.speedMs);
  syncScreenOrientation();
  syncCompactTradeLayout();
  applySavedWidgetPositions();
  clampWidgetsToArea();
  const redrawAll = ()=>{ syncScreenOrientation(); syncCompactTradeLayout(); clampWidgetsToArea(); drawChartAll(); syncPickers(); };
  window.addEventListener('resize', redrawAll);
  window.addEventListener('orientationchange', ()=> setTimeout(redrawAll, 80));
  if(window.visualViewport) window.visualViewport.addEventListener('resize', redrawAll);
  window.addEventListener('pointermove', onWidgetDragMove);
  window.addEventListener('pointerup', onWidgetDragEnd);
  window.addEventListener('pointercancel', onWidgetDragEnd);
  const chart=document.getElementById('chart');
  if(chart){
    chart.style.touchAction='none';
    chart.addEventListener('pointerdown', onChartPointerDown);
    chart.addEventListener('pointermove', onChartPointerMove);
    chart.addEventListener('pointerup', onChartPointerUp);
    chart.addEventListener('pointercancel', onChartPointerUp);
    chart.addEventListener('pointerleave', (e)=>{ clearChartHover(); onChartPointerUp(e); });
    chart.addEventListener('wheel', onChartWheel, { passive:false });
    chart.addEventListener('dblclick', onChartDoubleClick);
  }
  const secondaryChart=document.getElementById('secondaryChart');
  if(secondaryChart){
    secondaryChart.style.touchAction='none';
    secondaryChart.addEventListener('wheel', onChartWheel, { passive:false });
    secondaryChart.addEventListener('dblclick', onChartDoubleClick);
  }
  applySecurity(true);
}

function applySecurity(resetTf){
  const sec=secData(); if(!sec) return;
  state.secId=sec.id;
  if(resetTf || !sec.byTf[String(state.tfId)]) state.tfId = sec.defaultTfId || (sec.timeframes[0]&&sec.timeframes[0].id);
  const opts=tfOptionsForSec(sec);
  let opt = opts.find(o=>o.key===state.tfKey);
  if(!opt || resetTf) opt = opts.find(o=>o.kind==='real' && String(o.tfId)===String(state.tfId)) || opts[0] || null;
  if(opt){
    state.tfKey = opt.key;
    state.tfKind = opt.kind;
    state.tfId = opt.tfId;
    state.baseTfId = opt.kind==='composed' ? opt.baseTfId : null;
    state.composedTargetSec = opt.sec || 300;
    state.composedBaseSec = opt.baseSec || 60;
    state.composedShift = opt.kind === 'composed' ? (+opt.shift || 0) : 0;
  }
  const subTitle=document.getElementById('subTitle'); if(subTitle) subTitle.textContent = sec.name + ' - ' + (sec.exchangeName||'');
  syncSecondarySelection();
  syncPickers();
  resetForTf();
}

function resetForTf(){
  stopTimer();
  chartGeom.panPx = 0;
  chartGeom.zoom = 1;
  if(isComposedMode()){
    const base=composedBaseCandles();
    const ratio=Math.max(1, Math.round((state.composedTargetSec||300)/Math.max(1,(state.composedBaseSec||60))));
    const warmupBase = Math.min(Math.max(ratio*20, Math.floor(base.length*0.15)), Math.max(1, base.length));
    state.baseVisibleCount = warmupBase;
    const agg = candles();
    state.visibleCount = agg.length;
    state.playIndex = state.visibleCount;
  } else {
    const c=allCandlesForMode();
    const warmupRaw=Math.min(200, Math.max(20, Math.floor(c.length*0.15)));
    const warmup=c.length>0 ? Math.min(c.length, warmupRaw) : 0;
    state.playIndex=warmup;
    state.visibleCount=state.playIndex;
    state.baseVisibleCount=0;
  }
  state.playing=false; state.started=false; state.finished=false;
  state.playbackStartDt=null;
  state.position='flat'; state.entryPrice=null; state.entryIdx=null; state.entryWallMs=null; state.entryDt=null; state.qty=1; state.entryCommission=0;
  state.stopPrice=null; state.takePrice=null;
  state.trades=[]; state.totalPnlMoney=0; state.lastPnlMoney=null; state.lastPnlPct=null; state.pending=null; state.markers=[];
  state.signalCloseFlash=null;
  syncSecondarySelection();
  refreshSecondary();
  rebuildIndicators();
  render();
}

async function changeSec(secId){
  if(+secId===+state.secId) return;
  state.secId=+secId; closePickers();
  if(state.battleMode){
    // При смене бумаги в боевом режиме сбрасываем ВСЕ атрибуты предыдущего инструмента,
    // определяем uid/figi новой бумаги и принудительно обновляем счёт T-Bank,
    // чтобы подхватить уже открытую позицию именно по выбранной бумаге.
    state.battleLastPrice = null;
    state.battleInstrumentId = null;
    state._battleInstrumentCandidates = null;
    state._battleInstrumentQuery = '';
    state._battleInstrumentIdUsed = null;
    state._battleInstrumentFigi = null;
    state._battleInstrumentTicker = null;
    state._battleInstrumentClassCode = '';
    state._battleInstrumentApiOk = null;
    state._battleInstrumentLot = 1;
    state._battleInterval = null;
    state.position='flat'; state.entryPrice=null; state.entryIdx=null; state.entryDt=null;
    state.qty=1; state.battleQtyLots=0; state.entryCommission=0;
    state.stopPrice=null; state.takePrice=null; state.stopPriceManual=false; state.takePriceManual=false;
    const t=tfData(); if(t){ t.candles=[]; }
    state.visibleCount=0; state.playIndex=0;
    syncBattleStateFromAccount();
    render();
    if(isComposedMode()){ battleSetStatus('Составной TF (M5 из M1) в боевом режиме использует симуляцию на загруженных свечах.', false); return; }
    try{
      await resolveBattleInstrumentId().catch(()=>null);
      await loadBattleAccountInfo(true);
      await loadBattleCandles(true);
      await loadBattleLastPrice();
      render();
    }catch(e){ console.error(e); battleSetStatus('Ошибка загрузки данных T-Bank: '+((e&&e.message)||e), true); }
  } else {
    applySecurity(true);
  }
}
function stepSecurity(ev, dir){
  ev.preventDefault(); ev.stopPropagation();
  const list = Array.isArray(DATA.securities) ? DATA.securities : [];
  if(list.length < 2) return;
  const idx = list.findIndex(s => String(s.id) === String(state.secId));
  const next = idx < 0 ? 0 : (idx + dir + list.length) % list.length;
  changeSec(list[next].id);
}

// ---- Добавление новой бумаги по коду (MOEX ISS, в браузере напрямую) ----
function addSecSetStatus(msg, isErr){
  const el=document.getElementById('addSecStatus');
  if(el){ el.textContent=msg||''; el.classList.toggle('err', !!isErr); }
}
function openAddSecurityForm(){
  const bd=document.getElementById('addSecBackdrop'); if(bd) bd.classList.add('open');
  state.paperPickerOpen=false; syncPickers();
  addSecSetStatus('', false);
  const inp=document.getElementById('addSecCodeInp');
  if(inp){ try{ inp.focus(); inp.select(); }catch(_e){} }
}
function closeAddSecurityForm(){
  const bd=document.getElementById('addSecBackdrop'); if(bd) bd.classList.remove('open');
  state.addSecBusy=false;
  const btn=document.getElementById('addSecSearchBtn'); if(btn) btn.disabled=false;
}
function onAddSecBackdropClick(ev){
  if(ev && ev.target===ev.currentTarget) closeAddSecurityForm();
}
function onAddSecKey(ev){
  if(ev && (ev.key==='Enter' || ev.keyCode===13)){ ev.preventDefault(); void searchAddSecurity(); }
}
async function addSecJson(url){
  const resp=await fetch(url, { cache:'no-store' });
  if(!resp.ok) throw new Error('MOEX ISS: HTTP '+resp.status);
  return resp.json();
}
function addSecKindOf(c, board){
  const market=String((board && board.market) || '').toLowerCase();
  const group=String((c && c.group) || '').toLowerCase();
  if(market==='forts' || group.indexOf('futures')>=0) return 'futures';
  if(market==='bonds' || group.indexOf('bond')>=0) return 'bond';
  return 'stock';
}
async function addSecResolveBoard(c){
  if(c && c.engine && c.market && c.board) return { engine:String(c.engine), market:String(c.market), board:String(c.board) };
  const fallback=moexBoardForSec({ kind:addSecKindOf(c, null) });
  try{
    const u='https://iss.moex.com/iss/securities/'+encodeURIComponent(c.secid)+'.json?iss.meta=off&boards.columns=boardid,engine,market,is_traded';
    const j=await addSecJson(u);
    const b=(j && j.boards) || {};
    const cols=b.columns||[];
    const iBd=cols.indexOf('boardid'), iEn=cols.indexOf('engine'), iMk=cols.indexOf('market'), iTr=cols.indexOf('is_traded');
    const list=(b.data||[]).map(r=>({ board:String(r[iBd]||''), engine:String(r[iEn]||''), market:String(r[iMk]||''), traded:+(r[iTr]||0) }))
      .filter(x=>x.board && x.engine && x.market && x.traded===1);
    if(!list.length) return fallback;
    const rank=(x)=> (x.board==='TQBR'?0:x.board==='RFUD'?1:x.board==='TQCB'?2:x.board==='CETS'?3:4);
    list.sort((a,b)=>rank(a)-rank(b) || a.board.localeCompare(b.board));
    return (c.board && list.find(x=>x.board===c.board)) || list[0];
  }catch(_e){ return fallback; }
}
function addSecIntervalForTfSec(sec){
  const s=Math.max(1, Math.round(+sec||60));
  if(s<=60) return 1;
  if(s<=600) return 10;
  if(s<=3600) return 60;
  if(s<=259200) return 24;
  if(s<=1814400) return 7;
  return 31;
}
function addSecDateStr(daysAgo){
  return new Date(Date.now() - Math.max(0, daysAgo)*86400000).toISOString().slice(0,10);
}
async function addSecFetchCandles(board, secid, interval, daysBack, maxRows){
  const from=addSecDateStr(daysBack), till=addSecDateStr(-1);
  const byDt=new Map();
  const maxPages=Math.min(45, Math.ceil(Math.max(1, maxRows)/500)+2);
  for(let start=0, pages=0; pages<maxPages; pages++){
    const u='https://iss.moex.com/iss/engines/'+board.engine+'/markets/'+board.market+'/boards/'+board.board+'/securities/'+encodeURIComponent(secid)+'/candles.json?from='+from+'&till='+till+'&interval='+interval+'&iss.meta=off&start='+start;
    const j=await addSecJson(u);
    const c=(j && j.candles) || {};
    const cols=c.columns||[], rows=c.data||[];
    const ix=(n)=>cols.indexOf(n);
    const iO=ix('open'), iH=ix('high'), iL=ix('low'), iC=ix('close'), iV=ix('volume'), iB=ix('begin');
    if(iB<0 || iC<0 || !rows.length) break;
    for(const r of rows){
      const dt=String(r[iB]||'').replace('T',' ').slice(0,19);
      const cl=+(r[iC]);
      if(!dt || !Number.isFinite(cl) || cl<=0) continue;
      const o=+(r[iO]??cl), h=+(r[iH]??cl), l=+(r[iL]??cl), v=Math.max(0, +(r[iV]??0)||0);
      byDt.set(dt, [dt, Number.isFinite(o)?o:cl, Number.isFinite(h)?h:cl, Number.isFinite(l)?l:cl, cl, v]);
    }
    if(rows.length<500 || byDt.size>=maxRows) break;
    start+=rows.length;
  }
  return Array.from(byDt.values()).sort((a,b)=>String(a[0]).localeCompare(String(b[0])));
}
function addSecResample(base, targetSec, cap){
  if(!Array.isArray(base) || !base.length) return [];
  if(targetSec<=60) return base.slice(-Math.max(1, cap));
  const bucketMs=targetSec*1000;
  const out=[]; let cur=null, curBucket=-1;
  for(const c of base){
    const ms=dtMs(c[0]); if(!Number.isFinite(ms)) continue;
    const bucket=Math.floor(ms/bucketMs)*bucketMs;
    if(!cur || bucket!==curBucket){
      if(cur) out.push(cur);
      curBucket=bucket;
      const bdt=new Date(bucket).toISOString().replace('T',' ').slice(0,19);
      cur=[bdt, +c[1], +c[2], +c[3], +c[4], Math.max(0,+c[5]||0)];
    } else {
      if(+c[2]>cur[2]) cur[2]=+c[2];
      if(+c[3]<cur[3]) cur[3]=+c[3];
      cur[4]=+c[4];
      cur[5]=Math.max(0,+c[5]||0) + Math.max(0,+cur[5]||0);
    }
  }
  if(cur) out.push(cur);
  return out.length>cap ? out.slice(out.length-cap) : out;
}
function addSecAggregateYear(monthly, cap){
  const byYear=new Map();
  for(const c of monthly){
    const y=String(c[0]).slice(0,4);
    const prev=byYear.get(y);
    if(!prev) byYear.set(y,[y+'-01-01 00:00:00',+c[1],+c[2],+c[3],+c[4],Math.max(0,+c[5]||0)]);
    else{
      if(+c[2]>prev[2]) prev[2]=+c[2];
      if(+c[3]<prev[3]) prev[3]=+c[3];
      prev[4]=+c[4];
      prev[5]+=Math.max(0,+c[5]||0);
    }
  }
  const out=Array.from(byYear.values()).sort((a,b)=>String(a[0]).localeCompare(String(b[0])));
  return out.length>cap ? out.slice(out.length-cap) : out;
}
async function addSecFuturesCandidates(raw){
  const u='https://iss.moex.com/iss/engines/futures/markets/forts/securities.json?iss.meta=off&securities.columns=SECID,BOARDID,SHORTNAME,SECNAME,SECTYPE&limit=5000';
  const j=await addSecJson(u);
  const blk=(j && j.securities) || {};
  const cols=blk.columns||[];
  const ix=(n)=>cols.indexOf(n);
  const iS=ix('SECID'), iB=ix('BOARDID'), iSh=ix('SHORTNAME'), iN=ix('SECNAME'), iT=ix('SECTYPE');
  const up=raw.toUpperCase();
  return (blk.data||[]).map(r=>({
    secid:String(r[iS]||''), board:String(r[iB]||'RFUD'), shortname:String(r[iSh]||''),
    name:String(r[iN]||''), type:String(r[iT]||''), group:'futures', traded:1,
    engine:'futures', market:'forts',
  })).filter(c=>c.secid && (c.secid.toUpperCase().indexOf(up)>=0 || c.shortname.toUpperCase().indexOf(up)>=0));
}
async function runAddSecLoad(c){
  state.addSecBusy=true;
  const btn=document.getElementById('addSecSearchBtn'); if(btn) btn.disabled=true;
  try{ await loadAddedSecurity(c); }
  finally{ state.addSecBusy=false; if(btn) btn.disabled=false; }
}
function chooseAddSecurity(idx){
  const c=(state.addSecCandidates||[])[+idx];
  if(!c || state.addSecBusy) return;
  void runAddSecLoad(c);
}
async function searchAddSecurity(){
  const inp=document.getElementById('addSecCodeInp');
  const results=document.getElementById('addSecResults');
  const btn=document.getElementById('addSecSearchBtn');
  const raw=String(inp?inp.value:'').trim();
  if(!raw){ addSecSetStatus('Введите код бумаги', true); if(results) results.style.display='none'; return; }
  if(state.addSecBusy) return;
  state.addSecBusy=true; if(btn) btn.disabled=true;
  addSecSetStatus('Поиск: '+raw+' …', false);
  if(results){ results.style.display='none'; results.innerHTML=''; }
  const up=raw.toUpperCase();
  try{
    const u='https://iss.moex.com/iss/securities.json?q='+encodeURIComponent(raw)+'&iss.meta=off&securities.columns=secid,shortname,name,primary_boardid,type,group,is_traded&limit=50';
    const j=await addSecJson(u);
    const blk=(j && j.securities) || {};
    const cols=blk.columns||[];
    const ix=(n)=>cols.indexOf(n);
    const iS=ix('secid'), iSh=ix('shortname'), iN=ix('name'), iB=ix('primary_boardid'), iT=ix('type'), iG=ix('group'), iTr=ix('is_traded');
    const parse=(r)=>({ secid:String(r[iS]||''), shortname:String(r[iSh]||''), name:String(r[iN]||''), board:String(r[iB]||''), type:String(r[iT]||''), group:String(r[iG]||''), traded:+(r[iTr]||0) });
    const all=(blk.data||[]).map(parse).filter(c=>c.secid);
    let cands=all.filter(c=>c.traded===1);
    if(!cands.length) cands=all;
    const rank=(c)=>{
      const s=c.secid.toUpperCase(), sh=c.shortname.toUpperCase();
      if(s===up) return 0;
      if(sh===up) return 1;
      if(s.indexOf(up)===0) return 2;
      if(sh.indexOf(up)===0) return 3;
      return 4;
    };
    // Фьючерсы не всегда присутствуют в общем поиске ISS — добавляем их отдельно.
    if(!cands.some(c=>String(c.secid).toUpperCase()===up)){
      try{ cands=cands.concat(await addSecFuturesCandidates(raw)); }catch(_e){}
    }
    cands.sort((a,b)=>rank(a)-rank(b) || a.secid.localeCompare(b.secid));
    cands=cands.slice(0,12);
    state.addSecCandidates=cands;
    if(!cands.length){
      addSecSetStatus('Бумага «'+raw+'» не найдена на MOEX. Укажите тикер, ISIN или короткое название.', true);
      return;
    }
    const exact=cands.find(c=>String(c.secid).toUpperCase()===up);
    if(exact){
      addSecSetStatus('Найдена '+exact.secid+' · '+exact.shortname+'. Загрузка свечей…', false);
      await runAddSecLoad(exact);
      return;
    }
    addSecSetStatus('Найдено '+cands.length+'. Выберите бумагу:', false);
    if(results){
      results.innerHTML=cands.map((c,i)=>'<button type="button" onclick="chooseAddSecurity('+i+')"><span class="code">'+esc(c.secid)+'</span>'+esc(c.shortname||c.name||'')+'<span class="meta"> · '+esc(c.board||'')+' · '+esc(c.group||c.type||'')+'</span></button>').join('');
      results.style.display='block';
    }
  }catch(e){
    addSecSetStatus('Ошибка поиска на MOEX: '+((e && e.message) || e)+'. Проверьте доступ к iss.moex.com', true);
  }finally{
    state.addSecBusy=false; if(btn) btn.disabled=false;
  }
}
async function loadAddedSecurity(cand){
  addSecSetStatus('Загрузка свечей '+cand.secid+' …', false);
  const board=await addSecResolveBoard(cand);
  const kind=addSecKindOf(cand, board);
  // Базовые минутные свечи до текущего момента, как при формировании экспорта (до 20000 M1).
  let base=[];
  try{ base=await addSecFetchCandles(board, cand.secid, 1, 180, 20000); }catch(_e){}
  if(!base.length){
    try{ base=await addSecFetchCandles(board, cand.secid, 10, 365, 20000); }catch(_e){}
  }
  if(!base.length){
    addSecSetStatus('По '+cand.secid+' ('+board.board+') нет свечей на MOEX. Попробуйте другой код.', true);
    return;
  }
  const ref=Array.isArray(DATA.securities) && DATA.securities[0] ? DATA.securities[0] : null;
  const refTfs=(ref && Array.isArray(ref.timeframes) && ref.timeframes.length)
    ? ref.timeframes.slice().sort((a,b)=>+a.sec-+b.sec)
    : [{id:1,tf:'M1',sec:60},{id:4,tf:'M5',sec:300},{id:15,tf:'D1',sec:86400}];
  const caps={};
  for(const tf of refTfs) caps[String(tf.id)]=Math.max(260, Math.round((1200*300)/Math.max(1,+tf.sec||60)));
  // Прямые свечи MOEX для крупных ТФ: по одному запросу на каждый интервал (60/24/7/31).
  const byInterval=new Map();
  for(const tf of refTfs){
    const s=+tf.sec||60;
    if(s<3600) continue;
    const iv=addSecIntervalForTfSec(s);
    byInterval.set(iv, Math.max(byInterval.get(iv)||0, caps[String(tf.id)]||260));
  }
  const direct=new Map();
  for(const [iv, cap] of byInterval.entries()){
    const secPerBar = iv===60 ? 3600 : iv===24 ? 86400 : iv===7 ? 604800 : 2592000;
    const days=Math.min(7300, Math.max(60, Math.ceil(cap * secPerBar * 3 / 86400)));
    try{ direct.set(iv, await addSecFetchCandles(board, cand.secid, iv, days, cap)); }
    catch(_e){ direct.set(iv, []); }
  }
  const byTf={}, included=[];
  for(const tf of refTfs){
    const cap=caps[String(tf.id)]||260;
    const s=+tf.sec||60;
    let arr=[];
    if(s===60){ arr=base; }
    else if(s<3600){
      arr=addSecResample(base, s, cap);
      if(!arr.length){
        try{ arr=await addSecFetchCandles(board, cand.secid, 10, 365, cap); }catch(_e){}
      }
    } else {
      const iv=addSecIntervalForTfSec(s);
      const d=direct.get(iv)||[];
      if(s>=31536000){ arr=addSecAggregateYear(d, cap); }
      else if(d.length){ arr=d; }
      else { arr=addSecResample(base, s, cap); }
    }
    if(arr.length>cap) arr=arr.slice(arr.length-cap);
    if(arr.length){
      byTf[String(tf.id)]={ tfId:tf.id, tf:tf.tf, sec:s, candles:arr };
      included.push({ id:tf.id, tf:tf.tf, sec:s });
    }
  }
  if(!included.length){
    addSecSetStatus('Не удалось загрузить свечи по '+cand.secid+'.', true);
    return;
  }
  const nextId=DATA.securities.reduce((m,s)=>Math.max(m, +s.id||0), 0)+1;
  const name=cand.shortname ? (cand.secid+' · '+cand.shortname) : cand.secid;
  const defaultId=(ref && included.some(t=>t.id===ref.defaultTfId))
    ? ref.defaultTfId
    : (included.find(t=>+t.sec===60) || included[0]).id;
  const sec={
    id:nextId, name, exchangeName:'MOEX', prefix:cand.secid, kind,
    engine:board.engine, market:board.market, board:board.board,
    timeframes:included, byTf, defaultTfId:defaultId,
  };
  DATA.securities.push(sec);
  closeAddSecurityForm();
  addSecSetStatus('', false);
  const res=document.getElementById('addSecResults'); if(res){ res.innerHTML=''; res.style.display='none'; }
  if(typeof changeSec==='function'){ await changeSec(nextId); }
  else { applySecurity(true); }
}

async function changeTf(tfKey){
  const key = String(tfKey);
  if(key===String(state.tfKey)) return;
  const sec=secData(); const opts=tfOptionsForSec(sec);
  const opt = opts.find(o=>o.key===key) || opts.find(o=>o.kind==='real' && String(o.tfId)===key);
  if(!opt) return;
  state.tfKey = opt.key; state.tfKind = opt.kind; state.tfId = opt.tfId;
  state.baseTfId = opt.kind==='composed' ? opt.baseTfId : null;
  state.composedTargetSec = opt.sec || 300; state.composedBaseSec = opt.baseSec || 60;
  state.composedShift = opt.kind === 'composed' ? (+opt.shift || 0) : 0;
  syncSecondarySelection();
  closePickers();
  if(state.battleMode){
    stopTimer();
    state.position='flat'; state.entryPrice=null; state.entryIdx=null; state.entryWallMs=null; state.entryDt=null; state.qty=1; state.entryCommission=0;
    state.stopPrice=null; state.takePrice=null; state.stopPriceManual=false; state.takePriceManual=false;
    state.trades=[]; state.totalPnlMoney=0; state.lastPnlMoney=null; state.lastPnlPct=null; state.pending=null; state.markers=[];
    state.finished=false; state.playing=false; state.started=false;
    state._battleInterval = null;
    const t=tfData(); if(t){ t.candles=[]; } state.visibleCount=0; state.playIndex=0; state.baseVisibleCount=0;
    syncBattleStateFromAccount();
    syncPickers(); render();
    if(isComposedMode()){ battleSetStatus('Составной TF (M5 из M1) в боевом режиме использует симуляцию на загруженных свечах.', false); return; }
    state.battleLastPrice = null;
    try{
      await resolveBattleInstrumentId().catch(()=>null);
      await loadBattleAccountInfo(true);
      await loadBattleCandles(true);
      await loadBattleLastPrice();
      render();
    }catch(e){ console.error(e); battleSetStatus('Ошибка загрузки данных T-Bank: '+((e&&e.message)||e), true); }
    return;
  }
  resetForTf(); syncPickers(); render();
}

function setSpeed(ms){
  state.speedMs=+ms;
  const idx=SPEEDS.findIndex(x=>x[0]===state.speedMs);
  state.speedIdx = idx>=0 ? idx : Math.max(0,SPEEDS.findIndex(x=>x[0]===1000));
  const r=document.getElementById('speedRange'); if(r){ r.max=String(SPEEDS.length-1); r.value=String(state.speedIdx); }
  const lbl=document.getElementById('speedLabel'); if(lbl){ lbl.textContent=(SPEEDS[state.speedIdx]||SPEEDS[5]||[1000,'1с'])[1]; }
  if(state.playing){ stopTimer(); startTimer(); }
}
function onSpeedRange(idx){ idx=Math.max(0,Math.min(SPEEDS.length-1,+idx||0)); setSpeed(SPEEDS[idx][0]); 
  try{
    const t=battleLoadToken(); if(t){ state.battleToken=t; const inp=document.getElementById('battleTokenInp'); if(inp) inp.value=t; }
    const a=battleLoadAccount(); if(a){ state.battleAccountId=a; const sel=document.getElementById('battleAccountSel'); if(sel) sel.value=a; }
    battleSyncUI();
  }catch(_e){ /* не ломаем экспорт */ }
  render(); }
function toggleDirection(){ state.reversed=!state.reversed; render(); }
function toggleSignalAuto(kind){
  if(kind==='tp'){ state.signalTpAuto=!state.signalTpAuto; state.takePriceManual=false; }
  else if(kind==='sl'){ state.signalSlAuto=!state.signalSlAuto; state.stopPriceManual=false; }
  else return;
  syncSignalLevels();
  trailSignalLevels(state.battleMode ? (state.battleLastPrice || curPrice()) : curPrice());
  maybeAutoCloseBySignal();
  render();
}
function toggleSignalTrail(kind){
  // TP trail disabled by design (no UI, no trailing logic).
  if(kind==='tp'){ state.signalTpTrail=false; return; }
  if(kind!=='sl') return;
  state.signalSlTrail=!state.signalSlTrail;
  // Turning trail on pulls level forward only.
  trailSignalLevels(state.battleMode ? (state.battleLastPrice || curPrice()) : curPrice());
  render();
}

function startTimer(){ stopTimer(); state.timer=setInterval(tick, state.speedMs); }
function stopTimer(){ if(state.timer){ clearInterval(state.timer); state.timer=null; } }

function moexIntervalForSec(tfSec){
  const s=Math.max(1, Math.round(+tfSec||60));
  if(s<=60) return 1;
  if(s<=600) return 10;
  if(s<=3600) return 60;
  if(s<=86400) return 24;
  if(s<=1814400) return 7;
  return 31;
}
function moexBoardForSec(sec){
  const kind=String((sec&&sec.kind)||'').toLowerCase();
  if(kind==='futures') return {engine:'futures', market:'forts', board:'RFUD'};
  if(kind==='bond') return {engine:'stock', market:'bonds', board:'TQCB'};
  return {engine:'stock', market:'shares', board:'TQBR'};
}
async function refreshLatestCandlesForCurrentTf(){
  if(state.battleMode || state.latestRefreshBusy) return 0;
  const sec = (typeof secData==='function' ? secData() : null);
  // В составном ТФ (M5 из M1) догружаем базовый ТФ.
  const useComposed = (typeof isComposedMode==='function') && isComposedMode();
  const t = useComposed
    ? (sec && state.baseTfId ? (sec.byTf[String(state.baseTfId)] || null) : null)
    : ((typeof tfData==='function' ? tfData() : null));
  const tfSec = useComposed ? Math.max(60, +state.composedBaseSec || 60) : Math.max(60, +(t && t.sec) || 60);
  if(!sec || !t) return 0;
  const prefix = String(sec.prefix||'').trim();
  if(!prefix) return 0;
  const exch = String(sec.exchangeName||'').toUpperCase();
  if(exch && !exch.includes('MOEX')) return 0;
  const cArr = Array.isArray(t.candles) ? t.candles : [];
  const last = cArr.length ? cArr[cArr.length-1] : null;
  const lastDtStr = last && last[0] ? String(last[0]).replace(' ','T') : null;
  const lastDt = lastDtStr ? new Date(lastDtStr.length===19 ? lastDtStr+'Z' : lastDtStr) : null;
  if(!lastDt || !Number.isFinite(lastDt.getTime())) return 0;
  // Догружаем свечи от последней имеющейся до текущего момента.
  const from = new Date(lastDt.getTime() - tfSec*1000);
  const till = new Date(Date.now() + 24*3600*1000);
  const interval = moexIntervalForSec(tfSec);
  const bm = (sec.engine && sec.market && sec.board)
    ? { engine:sec.engine, market:sec.market, board:sec.board }
    : moexBoardForSec(sec);
  state.latestRefreshBusy = true;
  try {
    let start = 0;
    const byDt = new Map();
    for(const r of cArr){ if(r && r[0]) byDt.set(String(r[0]), r); }
    for(let guard=0; guard<20; guard++){
      const u = 'https://iss.moex.com/iss/engines/' + bm.engine + '/markets/' + bm.market + '/boards/' + bm.board + '/securities/' + encodeURIComponent(prefix) + '/candles.json?from=' + encodeURIComponent(from.toISOString().slice(0,10)) + '&till=' + encodeURIComponent(till.toISOString().slice(0,10)) + '&interval=' + interval + '&start=' + start;
      const resp = await fetch(u, { cache:'no-store' });
      if(!resp.ok) break;
      const j = await resp.json();
      const cols = (j && j.candles && j.candles.columns) || [];
      const data = (j && j.candles && j.candles.data) || [];
      const idx = (name)=>cols.indexOf(name);
      const iBegin=idx('begin'), iO=idx('open'), iH=idx('high'), iL=idx('low'), iC=idx('close'), iV=idx('volume');
      if(iBegin<0 || iC<0) break;
      for(const row of data){
        const dtRaw = String(row[iBegin]||'').replace('T',' ').slice(0,19);
        if(!dtRaw) continue;
        if(dtRaw < String(last[0]).slice(0,19)) continue;
        const o=+(row[iO]??row[iC]); const h=+(row[iH]??row[iC]); const l=+(row[iL]??row[iC]); const c=+(row[iC]); const v=Math.max(0, +(row[iV]??0)||0);
        if(!Number.isFinite(c) || c<=0) continue;
        byDt.set(dtRaw, [dtRaw,o,h,l,c,v]);
      }
      if(!Array.isArray(data) || data.length < 500) break;
      start += data.length;
    }
    const merged = Array.from(byDt.values()).sort((a,b)=>String(a[0]).localeCompare(String(b[0])));
    if(merged.length > cArr.length){
      t.candles = merged;
      const tfKey = useComposed ? String(state.baseTfId) : String(state.tfId);
      if(sec && sec.byTf) sec.byTf[tfKey] = t;
      if(typeof refreshSecondary === 'function') refreshSecondary();
      render();
      return merged.length - cArr.length;
    }
    return 0;
  } catch(_e){
    return 0;
  } finally {
    state.latestRefreshBusy = false;
  }
}

function startPause(){
  if(state.battleMode){ return; }
  const needLatestRefresh = !state.battleMode;
  if(!state.started){
    state.started=true; state.playing=true;
    if(!state.playbackStartDt) state.playbackStartDt = curDt() || (candles()[0] && candles()[0][0]) || null;
    startTimer(); render();
    if(needLatestRefresh) { void refreshLatestCandlesForCurrentTf().then(n=>{ if(n>0 && state.playing) render(); }).catch(()=>{}); }
    return;
  }
  if(state.finished){
    resetForTf(); state.started=true; state.playing=true;
    state.playbackStartDt = curDt() || (candles()[0] && candles()[0][0]) || null;
    startTimer(); render();
    if(needLatestRefresh) { void refreshLatestCandlesForCurrentTf().then(n=>{ if(n>0 && state.playing) render(); }).catch(()=>{}); }
    return;
  }
  state.playing=!state.playing;
  if(state.playing) {
    startTimer();
    if(needLatestRefresh) { void refreshLatestCandlesForCurrentTf().then(n=>{ if(n>0 && state.playing) render(); }).catch(()=>{}); }
  } else {
    stopTimer();
  }
  render();
}

function resetBlock(){ resetForTf(); }
function closeAllPositions(){ 
  if(state.position==='flat') return;
  if(state.battleMode){
    if(state.battleBusy){ battleSetStatus('Заявка уже отправляется, подождите...', false); return; }
    if(curPrice()==null){ battleSetStatus('Нет текущей цены для закрытия.', true); return; }
    const side = state.position==='long' ? 'short' : 'long';
    void placeBattleOrder(side, 'base');
    return;
  }
  // Закрытие всегда немедленное: отложенный close мог зависнуть на паузе/финале,
  // а кнопка оставаться неотзывчивой.
  closeOpenPositionNow();
}

function tick(){
  if(!state.playing) return;
  if(isComposedMode()){
    const base=composedBaseCandles();
    if(state.baseVisibleCount>=base.length){ state.playing=false; state.finished=true; stopTimer(); render(); return; }
    state.baseVisibleCount++;
    const agg=candles();
    state.visibleCount = agg.length;
    state.playIndex = state.visibleCount;
    refreshSecondary();
    maybeExecutePending();
    maybeAutoCloseBySignal();
    trailSignalLevels(curPrice());
    if(state.baseVisibleCount>=base.length){ state.playing=false; state.finished=true; stopTimer(); }
    render();
    return;
  }
  const c=allCandlesForMode();
  if(state.visibleCount>=c.length){ state.playing=false; state.finished=true; stopTimer(); render(); return; }
  state.visibleCount++;
  state.playIndex = state.visibleCount;
  refreshSecondary();
  maybeExecutePending();
  maybeAutoCloseBySignal();
  trailSignalLevels(curPrice());
  if(state.visibleCount>=c.length){ state.playing=false; state.finished=true; stopTimer(); }
  render();
}

function nearestForwardPrice(fromDt){
  const c=candles(); const from=dtMs(fromDt);
  for(let i=0;i<c.length;i++){ const ms=dtMs(c[i][0]); if(Number.isFinite(ms)&&ms>=from) return +c[i][4]; }
  return curPrice();
}

function scheduleOrder(side, action, leverage){
  const dt=curDt(), price=curPrice(); if(dt==null||price==null) return;
  const delayMs=Math.max(0,state.delaySec*1000);
  // 'base' must stay 'base' (10% депозита), а не превращаться в 1 (100% / 10x базы).
  const lev=(leverage==='base'||leverage==null||leverage==='') ? 'base' : (+leverage||'base');
  if(delayMs<=0){ executeOrder(side,action,dt,price,lev); render(); return; }
  state.pending={side,action,leverage:lev,executeAtMs:dtMs(dt)+delayMs,requestedDt:dt};
  render();
}

function maybeExecutePending(){
  const p=state.pending; if(!p) return;
  const curMs=dtMs(curDt()); if(!Number.isFinite(curMs) || curMs < p.executeAtMs) return;
  state.pending=null;
  const execDt = new Date(p.executeAtMs).toISOString();
  const price = nearestForwardPrice(execDt);
  const dt = curDt() || p.requestedDt;
  if(price==null) return;
  executeOrder(p.side,p.action,dt,price,p.leverage);
}

function executeOrder(side,action,dt,price,leverage){
  // В боевом режиме сделки только реальные (placeBattleOrder -> PostOrder), симуляция запрещена.
  if(state.battleMode) return;
  if(action==='close'){
    if(state.position==='flat'||state.entryPrice==null) return;
    playTradeSound('close');
    const dir=state.position==='long'?1:-1;
    const gross=(price-state.entryPrice)*dir*state.qty;
    const net=gross - (state.entryCommission||0) - exitCommission(price); // двойная комиссия: покупка + продажа
    const base=depositBase();
    const pnlPct = base>0 ? (net/base)*100 : 0;
    const holdMs = holdMsBetween(state.entryDt||dt, dt) ?? 0;
    const holdBars = holdBarsBetween(state.entryIdx, Math.max(0,state.visibleCount-1)) ?? 0;
    state.trades.push({pnlMoney:net,pnlPct,holdMs,holdBars,openPrice:state.entryPrice,openDt:state.entryDt||dt,closeDt:dt,closePrice:price,side:state.position});
    state.markers.push({idx:Math.max(0,state.visibleCount-1), dt, price, side: state.position==='long'?'sell':'buy', kind:'close', pnlPct});
    state.position='flat'; state.entryPrice=null; state.entryIdx=null; state.entryWallMs=null; state.entryDt=null; state.qty=1; state.entryCommission=0;
    state.stopPrice=null; state.takePrice=null; state.stopPriceManual=false; state.takePriceManual=false;
    resetSignalPctsToSettings();
    state.pending=null;
    signalDrag.active=false; signalDrag.pointerId=-1; signalDrag.kind=null;
    state.lastPnlMoney=net; state.lastPnlPct=pnlPct;
  } else {
    if(state.position!=='flat') return;
    playTradeSound(side==='long'?'buy':'sell');
    const frac = leveragedFraction(leverage == null ? 'base' : leverage);
    const qty=Math.max(1, Math.floor((state.nominalDeposit * frac) / price)); const comm=commission(price,qty);
    state.position=side; state.entryPrice=price; state.entryIdx=state.visibleCount-1; state.entryWallMs=Date.now(); state.qty=qty; state.entryCommission=comm; state.entryDt=dt;
    state.stopPriceManual=false; state.takePriceManual=false;
    resetSignalPctsToSettings();
    syncSignalLevels();
    state.markers.push({idx:Math.max(0,state.visibleCount-1), dt, price, side: side==='long'?'buy':'sell', kind:'open'});
    state.lastPnlMoney=null; state.lastPnlPct=null;
  }
}

function closeOpenPositionNow(){
  if(state.position==='flat') return;
  const dt=curDt(), p=curPrice();
  if(dt==null||p==null) return;
  state.pending=null;
  executeOrder(state.position==='long'?'short':'long','close',dt,p,1);
  render();
}

function buy(leverage){
  const levArg = (leverage === undefined || leverage === null || leverage === '') ? 'base' : leverage;
  if(state.battleMode){
    if(state.battleBusy){ battleSetStatus('Заявка уже отправляется, подождите...', false); return; }
    const p=curPrice();
    if(p==null){ battleSetStatus('Нет текущей цены. Дождитесь загрузки свечей T-Bank.', true); return; }
    flashTradeBtnOnce('buy');
    void placeBattleOrder('long', levArg);
    return;
  }
  const p=curPrice();
  if(p==null) return;
  flashTradeBtnOnce('buy');
  // Любая кнопка при открытой позиции закрывает её без задержки.
  if(state.position!=='flat'){ closeOpenPositionNow(); return; }
  if(!state.started) startPause();
  // Новая заявка заменяет ещё не исполненную отложенную заявку, а не игнорируется.
  state.pending=null;
  scheduleOrder('long','open',levArg);
}

function sell(leverage){
  const levArg = (leverage === undefined || leverage === null || leverage === '') ? 'base' : leverage;
  if(state.battleMode){
    if(state.battleBusy){ battleSetStatus('Заявка уже отправляется, подождите...', false); return; }
    const p=curPrice();
    if(p==null){ battleSetStatus('Нет текущей цены. Дождитесь загрузки свечей T-Bank.', true); return; }
    flashTradeBtnOnce('sell');
    void placeBattleOrder('short', levArg);
    return;
  }
  const p=curPrice();
  if(p==null) return;
  flashTradeBtnOnce('sell');
  if(state.position!=='flat'){ closeOpenPositionNow(); return; }
  if(!state.started) startPause();
  state.pending=null;
  scheduleOrder('short','open',levArg);
}

function playTradeSound(kind){
  try{
    const Ctx = window.AudioContext || window.webkitAudioContext;
    if(!Ctx) return;
    const ctx = new Ctx();
    const osc = ctx.createOscillator();
    const gain = ctx.createGain();
    osc.type='sine';
    osc.frequency.value = kind==='buy' ? 880 : kind==='sell' ? 520 : 660;
    // Низкие тона на мобильных динамиках воспринимаются тише: компенсируем
    // громкость, чтобы покупка, продажа и закрытие звучали примерно одинаково.
    const peak = kind==='buy' ? 0.07 : kind==='sell' ? 0.135 : 0.10;
    gain.gain.setValueAtTime(0.0001, ctx.currentTime);
    gain.gain.exponentialRampToValueAtTime(peak, ctx.currentTime + 0.01);
    gain.gain.exponentialRampToValueAtTime(0.0001, ctx.currentTime + 0.14);
    osc.connect(gain); gain.connect(ctx.destination);
    osc.start(); osc.stop(ctx.currentTime + 0.15);
    osc.onended = ()=>{ try{ ctx.close(); }catch(e){} };
  }catch(e){}
}
function flashTradeBtnOnce(which){
  const btn = document.getElementById(which==='buy'?'buyBtn':'sellBtn');
  if(!btn) return;
  btn.classList.remove('btn-flash-once');
  void btn.offsetWidth;
  btn.classList.add('btn-flash-once');
  setTimeout(()=>btn.classList.remove('btn-flash-once'), 260);
}
function flashTradeBtn(which){
  const btn = document.getElementById(which==='buy'?'buyBtn':'sellBtn');
  if(!btn) return;
  btn.classList.remove('btn-flash-3');
  void btn.offsetWidth;
  btn.classList.add('btn-flash-3');
  setTimeout(()=>btn.classList.remove('btn-flash-3'), 1400);
}
function signalLimitPrice(targetPct){
  if(state.position==='flat' || state.entryPrice==null) return null;
  const entry=+state.entryPrice;
  const dir=state.position==='long'?1:-1;
  const qty=Math.max(1, Number(state.qty)||1);
  const cRate=Math.max(0, Number(state.commissionPct)||0)/100;
  if(state.battleMode){
    const halfC=cRate/2;
    const denom=dir-halfC;
    if(Math.abs(denom)<1e-12) return null;
    const ec=Math.max(0, Number(state.entryCommission)||0)/qty;
    return (entry*(targetPct/100+dir+halfC)+ec)/denom;
  }
  const denom=dir-cRate;
  if(Math.abs(denom)<1e-12) return null;
  return entry*(targetPct/100+dir+cRate)/denom;
}
// Цена безубытка с учётом комиссии покупки + продажи (двойной комиссии).
// Зелёная зона начинается только при чистом профите выше этой цены.
function signalBreakevenPrice(){
  return signalLimitPrice(0);
}
// Уровень трейла с сохранением процента от текущей цены (с той же поправкой на комиссию,
// что и у уровней от цены входа).
function signalTrailPrice(targetPct, refPrice){
  const ref=+refPrice;
  if(!Number.isFinite(ref) || ref<=0 || state.position==='flat') return null;
  const dir=state.position==='long'?1:-1;
  const cRate=Math.max(0, Number(state.commissionPct)||0)/100;
  const c=state.battleMode ? cRate/2 : cRate;
  const denom=dir-c;
  if(Math.abs(denom)<1e-12) return null;
  return ref*(targetPct/100+dir+c)/denom;
}
// Трейл SL/TP: на каждой новой цене уровень подтягивается только вперёд
// (для long — вверх, для short — вниз) с сохранением заданного процента, никогда не назад.
// Управляется галочками «☑ Trail» прямо на метках линий SL и TP.
function trailSignalLevels(price){
  if(state.position==='flat' || state.entryPrice==null) return false;
  const p=+price;
  if(!Number.isFinite(p) || p<=0) return false;
  const dir=state.position==='long'?1:-1;
  let changed=false;
  if(state.signalSlAuto && state.signalSlTrail && state.signalSlPct>0){
    const cand=signalTrailPrice(-state.signalSlPct, p);
    if(cand!=null && cand>0 && (state.stopPrice==null || dir*(cand-state.stopPrice)>1e-9)){
      state.stopPrice=cand; changed=true;
    }
  }
  // TP trail отключён намеренно: TP фиксируется по сохранённому %/ручной цене.
  // (state.signalTpTrail игнорируется)
  return changed;
}
// Цены SL/TP пересчитываются при открытии позиции, изменении %, комиссии или авто-флагов.
// При ручном перетаскивании линии state.stopPrice/takePrice задаются напрямую и не пересчитываются.
function syncSignalLevels(){
  const prevPos=state.position, prevEntry=state.entryPrice;
  const prevSl=state.stopPrice, prevTp=state.takePrice;
  if(state.position==='flat' || state.entryPrice==null){
    state.stopPrice=null; state.takePrice=null; state.stopPriceManual=false; state.takePriceManual=false; return;
  }
  const samePos = prevPos===state.position && prevEntry===state.entryPrice;
  const dir=state.position==='long'?1:-1;

  if(!state.stopPriceManual){
    if(samePos && state.signalSlTrail && prevSl!=null && state.signalSlPct>0){
      // Трейл/ручной drag: сохраняем текущий уровень и %; движение только вперёд делает trailSignalLevels().
      state.stopPrice = prevSl;
    } else {
      const sl = state.signalSlAuto && state.signalSlPct>0 ? signalLimitPrice(-state.signalSlPct) : null;
      state.stopPrice = (sl!=null && Number.isFinite(sl) && sl>0) ? sl : null;
    }
  }
  if(!state.takePriceManual){
    if(false && samePos && state.signalTpTrail && prevTp!=null && state.signalTpPct>0){
      state.takePrice = prevTp;
    } else {
      const tp = state.signalTpAuto && state.signalTpPct>0 ? signalLimitPrice(state.signalTpPct) : null;
      state.takePrice = (tp!=null && Number.isFinite(tp) && tp>0) ? tp : null;
    }
  }
  // Страховка: не откатывать назад.
  if(samePos){
    if(state.signalSlTrail && !state.stopPriceManual && prevSl!=null && state.stopPrice!=null && dir*(prevSl-state.stopPrice)>1e-9) state.stopPrice=prevSl;
    // TP trail disabled: no forward-only trail lock.
  }
}
function signalPctFromPrice(price){
  if(state.battleMode || state.position==='flat' || state.entryPrice==null || !(price>0)) return null;
  const entry=+state.entryPrice, dir=state.position==='long'?1:-1;
  const cRate=Math.max(0, Number(state.commissionPct)||0)/100;
  const denom=dir-cRate;
  if(Math.abs(denom)<1e-12) return null;
  return Math.max(0, Math.abs(((price*denom/entry)-dir-cRate)*100));
}
function resetSignalPctsToSettings(){
  state.signalTpPct = Math.max(0, +state.signalTpPctSetting || 0);
  state.signalSlPct = Math.max(0, +state.signalSlPctSetting || 0);
}
function applyManualSignalDrag(kind, price){
  if(state.position==='flat' || !Number.isFinite(+price) || !(+price>0)) return;
  const p=+price;
  if(state.battleMode){
    // В бою: ручная цена фиксируется напрямую.
    if(kind==='sl'){ state.stopPrice = p; state.stopPriceManual = true; }
    else if(kind==='tp'){ state.takePrice = p; state.takePriceManual = true; }
    return;
  }
  const pct = signalPctFromPrice(p);
  if(kind==='sl'){
    if(pct!=null) state.signalSlPct = pct; // ручной drag запоминает %
    state.stopPrice = p;
    // При трейле: % сохранён, ручной уровень принят; дальше trailSignalLevels() двигает только вперёд.
    // При выключенном трейле: фиксируем вручную.
    state.stopPriceManual = !state.signalSlTrail;
  } else if(kind==='tp'){
    if(pct!=null) state.signalTpPct = pct;
    state.takePrice = p;
    state.takePriceManual = true; // TP trail отключён: ручная цена фиксируется
  }
}
function setSignalPct(kind, value){
  const v=Math.max(0, +value||0);
  if(kind==='tp'){ state.signalTpPct=v; state.signalTpPctSetting=v; state.takePriceManual=false; }
  else if(kind==='sl'){ state.signalSlPct=v; state.signalSlPctSetting=v; state.stopPriceManual=false; }
  else return;
  syncSignalLevels();
  maybeAutoCloseBySignal();
  trailSignalLevels(state.battleMode ? (state.battleLastPrice || curPrice()) : curPrice());
  render();
}
function maybeAutoCloseBySignal(){
  if(state.battleMode || state.position==='flat' || state.pending) return;
  if(state.stopPrice==null && state.takePrice==null) syncSignalLevels();
  const p=curPrice(); if(p==null) return;
  const dt=curDt(); if(dt==null) return;
  const dir=state.position==='long'?1:-1;
  const sl=state.signalSlAuto ? state.stopPrice : null;
  const tp=state.signalTpAuto ? state.takePrice : null;
  // Срабатывание при пересечении ценой линии SL/TP (включая перетаскивание линии через цену).
  const slHit = sl!=null && sl>0 && (dir>0 ? p<=sl : p>=sl);
  const tpHit = tp!=null && tp>0 && (dir>0 ? p>=tp : p<=tp);
  if(!slHit && !tpHit) return;
  const kind = slHit ? 'sl' : 'tp';
  const flashText = kind==='sl' ? 'Сработал стоп-лосс' : 'Сработал тейк-профит';
  const flash = { kind, text: flashText, phase:'blink', until: Date.now()+1800 };
  state.signalCloseFlash = flash;
  setTimeout(()=>{ if(state.signalCloseFlash===flash){ state.signalCloseFlash={...flash, phase:'text'}; render(); } }, 650);
  setTimeout(()=>{ if(state.signalCloseFlash && state.signalCloseFlash.text===flashText && state.signalCloseFlash.phase==='text'){ state.signalCloseFlash=null; render(); } }, 1850);
  flashTradeBtn(state.position==='long'?'buy':'sell');
  executeOrder(state.position==='long'?'short':'long','close',dt,p);
}

// Обновляет только финансовые виджеты (остаток, % годовых, удержание, цену, меню)
// и текущий финрез на графике без перерисовки графика/свечей — при частом опросе цены в бою.
function renderFinanceWidgets(){
  const totalMoney=totalPnlMoney();
  const totalPct=totalPnlPct();
  const annual=annualPct();
  const annualSoft=annual>0?'pos-soft':annual<0?'neg-soft':'flat';
  const initialBalance=depositBase();
  const balance=state.battleMode ? (battleEquity() ?? initialBalance ?? 0) : (initialBalance||0)+totalMoney;
  const balanceDelta=state.battleMode ? totalMoney : balance-(initialBalance||0);
  const gTotal=document.getElementById('gTotal');
  if(gTotal){ gTotal.textContent=fmtBalance(balance); gTotal.className='ml-widget-value '+pnlClass(balanceDelta); applyPnlWidgetStyle(gTotal, balanceDelta, 'money'); }
  const gTotalPct=document.getElementById('gTotalPct');
  if(gTotalPct){
    gTotalPct.innerHTML = '<span class="'+pnlClass(totalMoney)+'">Финрез '+fmtMoney(totalMoney)+'</span> · <span class="'+annualSoft+'">% годовых '+fmtPct(annual)+'</span>';
    gTotalPct.className = 'ml-widget-sub';
  }
  // Текущий финрез открытой позиции показывается крупно прямо на графике;
  // после закрытия позиции оверлей скрывается — остаётся только общий % годовых.
  const battlePos = state.battleMode ? battleCurrentPosition(battleInfo()) : null;
  const showUnreal = state.battleMode ? !!battlePos : state.position!=='flat';
  const curPnl = state.battleMode
    ? (battlePos ? battlePos.unrealized : null)
    : (showUnreal ? unrealizedMoney() : null);
  const chartPnlOverlay=document.getElementById('chartPnlOverlay');
  if(chartPnlOverlay) chartPnlOverlay.classList.toggle('open', showUnreal);
  const curPnlEl=document.getElementById('curPnlValue');
  if(curPnlEl){
    curPnlEl.textContent = showUnreal && curPnl!=null ? fmtMoney(curPnl) : '—';
    curPnlEl.className='ml-chart-pnl-main '+pnlClass(curPnl);
    curPnlEl.style.fontSize = showUnreal && curPnl!=null
      ? Math.round(chartPnlBaseFont()*chartPnlScale(curPnl))+'px' : '';
  }
  const chartPnlPct=document.getElementById('chartPnlPct');
  if(chartPnlPct){
    // Процент депозита по текущей сделке (не годовых).
    const curPct=showUnreal ? unrealizedPct() : null;
    chartPnlPct.textContent = showUnreal && Number.isFinite(curPct) ? fmtPct(curPct)+' депозита' : '';
    chartPnlPct.className='ml-chart-pnl-sub '+(showUnreal?pnlClass(curPct):'');
  }
  const annualWidget=document.getElementById('annualWidget');
  if(annualWidget){ annualWidget.textContent = annual==null ? '—' : fmtPct(annual); annualWidget.className='ml-widget-value '+annualSoft; annualWidget.style.fontSize=''; }
  const holdWidget=document.getElementById('holdWidget');
  const lastH = lastTradeHold();
  const curHoldMs = state.battleMode ? (battlePos ? battlePos.holdMs : null)
    : (showUnreal ? currentHoldMs() : (lastH ? lastH.holdMs : null));
  const curHoldBars = state.battleMode ? null
    : (showUnreal ? currentHoldBars() : (lastH ? lastH.holdBars : null));
  if(holdWidget){ holdWidget.textContent = 'Удерж.: ' + (curHoldMs==null ? '—' : fmtHold(curHoldMs, curHoldBars)); }
  const chartPnlHold=document.getElementById('chartPnlHold');
  if(chartPnlHold){
    chartPnlHold.textContent = showUnreal ? ('Удерж.: ' + (curHoldMs==null ? '—' : fmtHold(curHoldMs, curHoldBars))) : '';
  }
  const chartPnlComm=document.getElementById('chartPnlComm');
  if(chartPnlComm){
    const px = curPrice();
    const comm = (!state.battleMode && showUnreal && px!=null)
      ? ((state.entryCommission||0) + exitCommission(px)) : null;
    chartPnlComm.textContent = comm!=null && Number.isFinite(comm) ? ('Комиссия: '+fmtBalance(comm)) : '';
  }

  const curPriceEl=document.getElementById('curPrice'); if(curPriceEl) curPriceEl.textContent=fmtPrice(curPrice());
  const posInfoTop=document.getElementById('posInfoTop');
  if(posInfoTop){
    posInfoTop.textContent = state.position==='flat' ? 'Позиция: нет' : ('Позиция: ' + (state.position==='long'?'LONG':'SHORT') + ' · ' + fmtPrice(state.entryPrice));
  }
  const closeAllBtn=document.getElementById('closeAllBtn');
  if(closeAllBtn){
    const hasPos = state.position!=='flat';
    const u = hasPos ? unrealizedMoney() : 0;
    const unrealText = (u==null ? '-' : fmtMoney(u));
    closeAllBtn.disabled = !canTradeNow() || !hasPos;
    closeAllBtn.classList.toggle('ml-close-all-open', hasPos);
    closeAllBtn.textContent = hasPos ? unrealText : '✕ Закр. все';
    closeAllBtn.title = hasPos ? 'Закрыть позицию' : 'Закрыть все позиции';
    closeAllBtn.style.background = hasPos ? ((u??0) >= 0 ? 'linear-gradient(180deg,#16a34a 0%,#166534 100%)' : 'linear-gradient(180deg,#dc2626 0%,#991b1b 100%)') : '';
    closeAllBtn.style.borderColor = hasPos ? ((u??0) >= 0 ? '#16a34a' : '#dc2626') : '';
    closeAllBtn.style.color = hasPos ? '#fff' : '';
  }
  const menuTrade=document.getElementById('menuTradeInfo');
  if(menuTrade){
    const lp=state.lastPnlMoney; const lpp=state.lastPnlPct;
    menuTrade.textContent = (lp==null && lpp==null) ? 'Финрез последней: —' : ('Финрез последней: ' + fmtMoney(lp) + (lpp==null?'':' ('+fmtPct(lpp)+')'));
  }
}
function render(){
  // В боевом режиме график всегда показывает самые свежие свечи T-Bank.
  if(state.battleMode){
    const live=candles();
    if(state.visibleCount !== live.length){ state.visibleCount=live.length; state.playIndex=state.visibleCount; }
    refreshSecondary();
  }
  renderFinanceWidgets();
  const hasPrice = curPrice()!=null;
  const menuInfo=document.getElementById('menuPosInfo');
  if(menuInfo && !hasPrice){ menuInfo.textContent = (DATA.securities&&DATA.securities.length? 'Нет данных свечей для выбранного ТФ' : 'В экспорте нет данных/свечей'); }
const startBtn=document.getElementById('startBtn');
  const speedSel=document.getElementById('speedSel');
  const battleBadge=document.getElementById('battleModeBadge');
  if(state.battleMode){
    if(startBtn){ startBtn.style.display='none'; }
    if(speedSel){ speedSel.style.display='none'; speedSel.disabled=true; }
    if(battleBadge){ battleBadge.style.display='inline-flex'; battleBadge.textContent='БОЕВОЙ РЕЖИМ'; }
  } else {
    if(startBtn){
      startBtn.style.display='';
      startBtn.disabled=false;
      startBtn.classList.toggle('playing', !!state.started && !!state.playing && !state.finished);
      startBtn.classList.toggle('paused', !!state.started && !state.playing && !state.finished);
      startBtn.textContent = !state.started ? 'Старт' : (state.finished ? 'Сначала' : (state.playing ? 'Пауза' : 'Продолжить'));
    }
    if(speedSel){ speedSel.style.display=''; speedSel.disabled=false; }
    if(battleBadge){ battleBadge.style.display='none'; }
  }

  const simEl = simElapsedStr();
  const simInfo=document.getElementById('simInfo'); if(simInfo) simInfo.textContent = 'Сим.: ' + (simEl && simEl !== '-' ? simEl : '0м');

  const pEl=document.getElementById('pending');
  if(pEl){
    if(state.pending){ const levLabel = (state.pending.leverage==='base'||state.pending.leverage===0)?('10%'):((state.pending.leverage||1)+'x'); pEl.style.display='block'; pEl.textContent='Отложенное исполнение: '+(state.pending.action==='close'?'закрытие':'открытие')+' '+(state.pending.side==='long'?'лонг':'шорт')+' · '+levLabel+' ...'; }
    else { pEl.style.display='none'; pEl.textContent=''; }
  }

  const tpBtn=document.getElementById('signalTpBtn'); const slBtn=document.getElementById('signalSlBtn');
  if(tpBtn){ tpBtn.classList.toggle('active', !!state.signalTpAuto); const c=tpBtn.querySelector('#signalTpCheck') || tpBtn.querySelector('span'); if(c && c.id==='signalTpCheck') c.textContent=state.signalTpAuto?'☑':'☐'; }
  if(slBtn){ slBtn.classList.toggle('active', !!state.signalSlAuto); const c=slBtn.querySelector('#signalSlCheck') || slBtn.querySelector('span'); if(c && c.id==='signalSlCheck') c.textContent=state.signalSlAuto?'☑':'☐'; }
  const slTrailBtn=document.getElementById('signalSlTrailBtn');
  if(slTrailBtn){ slTrailBtn.classList.toggle('signal-trail-on', !!state.signalSlTrail); const c=slTrailBtn.querySelector('#signalSlTrailCheck'); if(c) c.textContent=state.signalSlTrail?'☑':'☐'; }

  const tpInp=document.getElementById('signalTpPctInp'); if(tpInp && document.activeElement!==tpInp) tpInp.value=String(state.signalTpPct);
  const slInp=document.getElementById('signalSlPctInp'); if(slInp && document.activeElement!==slInp) slInp.value=String(state.signalSlPct);

  const noDataWarn=document.getElementById('noDataWarn');
  const hasAnySec = Array.isArray(DATA.securities) && DATA.securities.length>0;
  const hasCandles = candles().length>0;
  if(noDataWarn){
    if(!hasAnySec){ noDataWarn.style.display='block'; noDataWarn.textContent='В экспорте нет бумаг. Проверьте выбор бумаг при экспорте.'; }
    else if(!hasCandles){ noDataWarn.style.display='block'; noDataWarn.textContent='Нет свечей для '+secName()+' / '+tfLabel()+'. Проверьте, что по бумаге загружены цены.'; }
    else { noDataWarn.style.display='none'; noDataWarn.textContent=''; }
  }
  const menuPos=document.getElementById('menuPosInfo');
  if(menuPos){ menuPos.textContent = !hasAnySec ? 'В экспорте нет бумаг' : (!hasCandles ? 'Нет свечей по выбранному ТФ' : (state.position==='flat' ? 'Позиция: нет' : ('Позиция: ' + (state.position==='long'?'LONG':'SHORT') + ' · вход ' + fmtPrice(state.entryPrice)))); }

  const menuBuild=document.getElementById('menuBuildInfo');
  if(menuBuild){
    const bi = (DATA && DATA.buildInfo) ? DATA.buildInfo : {};
    const ver = String(bi.version || '').trim();
    const bld = (bi.build!=null && bi.build!=='') ? String(bi.build).trim() : '';
    const built = String(bi.built || '').trim();
    const git = String(bi.git || '').trim();
    const parts = [];
    if(ver) parts.push('v'+ver);
    if(bld) parts.push('build '+bld);
    if(built) parts.push(built);
    if(git) parts.push('git '+git);
    menuBuild.textContent = parts.length ? ('\u0421\u0431\u043e\u0440\u043a\u0430 \u044d\u043a\u0441\u043f\u043e\u0440\u0442\u0430: ' + parts.join(' \u00b7 ')) : '\u0421\u0431\u043e\u0440\u043a\u0430 \u044d\u043a\u0441\u043f\u043e\u0440\u0442\u0430: \u2014';
  }
  const cCount=document.getElementById('cCount'); if(cCount) cCount.textContent=state.visibleCount+'/'+allCandlesForMode().length;
  updateCandleTimeBadge();
  renderLeverageButtons();
  syncPickers();
  drawChartAll();
}

function drawSecondaryChart(){
  if(!state.secondaryTfSec) return;
  drawChart({canvasId:'secondaryChart', all:secondaryAll(), n:state.secondaryVisibleCount,
    series:state.secondaryIndicatorSeries, reversed:!state.reversed, mono:true, noMarkers:true});
}
function drawChartAll(){
  syncSplit();
  drawChart();
  drawSecondaryChart();
}
function drawChart(cfg){
  const canvas=document.getElementById(cfg&&cfg.canvasId?cfg.canvasId:'chart'); if(!canvas) return;
  const wrap=canvas.parentElement; const dpr=Math.max(1,window.devicePixelRatio||1);
  const W=Math.max(300, Math.floor(wrap.clientWidth-2));
  const H=Math.max(260, Math.floor(wrap.clientHeight-2));
  if(canvas.width!==W*dpr||canvas.height!==H*dpr){ canvas.width=W*dpr; canvas.height=H*dpr; canvas.style.width=W+'px'; canvas.style.height=H+'px'; }
  const ctx=canvas.getContext('2d'); ctx.setTransform(dpr,0,0,dpr,0,0);
  const all=cfg&&cfg.all?cfg.all:allCandlesForMode(); const n=cfg?cfg.n:state.visibleCount;
  const rev=cfg&&cfg.reversed!=null?cfg.reversed:state.reversed;
  const series=cfg&&cfg.series?cfg.series:state.indicatorSeries;
  const markers=cfg&&cfg.noMarkers?[]:state.markers;
  ctx.clearRect(0,0,W,H); ctx.fillStyle='#ffffff'; ctx.fillRect(0,0,W,H);
  if(!all.length||n<=0){ ctx.fillStyle='#64748b'; ctx.fillText('Нет данных',20,30); return; }
  // Пока свечей меньше, чем помещается, они растягиваются как раньше; дальше шаг остаётся фиксированным.
  const windowSize=Math.min(n, chartFitCount(W));
  const start=Math.max(0,n-windowSize);
  const slice=all.slice(start,n);
  const axisPad=64, sidePad=10;
  const left = rev ? axisPad : sidePad;
  const right = rev ? sidePad : axisPad;
  const topPad=10, bottomPad=20;
  const cw=W-left-right;
  const xStep=cw/Math.max(1,slice.length);
  const xIdx=i=>rev?(slice.length-1-i):i;
  const xAt=i=>left+xIdx(i)*xStep+xStep/2;

  const onPriceSeries = series.filter(s=>s.onPrice);
  const offPriceGroups = [];
  const offByUid = new Map();
  for(const s of series){ if(s.onPrice) continue; if(!offByUid.has(s.uid)) offByUid.set(s.uid, []); offByUid.get(s.uid).push(s); }
  for(const [uid, arr] of offByUid) offPriceGroups.push({uid, series:arr});

  const nPanes = offPriceGroups.length;
  const gap = nPanes ? 4 : 0;
  const gapsTotal = gap * nPanes;
  const availH = H - topPad - bottomPad;
  const minPriceH = 110;
  const minPaneH = 32;
  let paneH = 0;
  if (nPanes > 0) {
    const maxForPanes = Math.max(0, availH - minPriceH - gapsTotal);
    const desired = Math.floor(availH * 0.36);
    const panesTotal = Math.min(maxForPanes, Math.max(minPaneH * nPanes, desired));
    paneH = Math.max(minPaneH, Math.floor(panesTotal / nPanes));
    if (paneH * nPanes > maxForPanes) paneH = Math.max(minPaneH, Math.floor(maxForPanes / nPanes));
  }
  const panesTotalH = paneH * nPanes;
  const priceTop = topPad;
  const priceH = Math.max(80, availH - panesTotalH - gapsTotal);
  const priceBottom = priceTop + priceH;

  // price y range: шкала строится по свечам; значения индикаторов/маркеров учитываются,
  // только если они рядом с диапазоном цен. Иначе чужая/сбойная серия прижимает цену к низу.
  let minP=Infinity,maxP=-Infinity;
  for(const c of slice){ if(+c[3]<minP) minP=+c[3]; if(+c[2]>maxP) maxP=+c[2]; }
  if(!Number.isFinite(minP)||!Number.isFinite(maxP)||minP===maxP){ minP-=1; maxP+=1; }
  const candleSpan=Math.max(maxP-minP, Math.abs(maxP)*1e-6, 1e-9);
  const lowLimit=minP-candleSpan, highLimit=maxP+candleSpan;
  const nearPrice=v=>v!=null && Number.isFinite(v) && v>=lowLimit && v<=highLimit;
  for(const s of onPriceSeries){ const v=s.values; for(let i=start;i<n;i++){ const val=v[i]; if(nearPrice(val)){ if(val<minP) minP=val; if(val>maxP) maxP=val; } } }
  for(const m of markers){ if(m.idx>=start && m.idx<n && nearPrice(m.price)){ if(m.price<minP) minP=m.price; if(m.price>maxP) maxP=m.price; } }
  const signalLevels = !cfg ? activeSignalLevels() : [];
  for(const lv of signalLevels){ if(nearPrice(lv.price)){ if(lv.price<minP) minP=lv.price; if(lv.price>maxP) maxP=lv.price; } }
  const pad=(maxP-minP)*0.06; minP-=pad; maxP+=pad;
  // Масштаб графика (колесо/щипок) сжимает или растягивает ценовой диапазон вокруг середины.
  const zoom = clampChartZoom(chartGeom.zoom);
  if(zoom!==1){ const mid=(maxP+minP)/2, half=(maxP-minP)/(2*zoom); minP=mid-half; maxP=mid+half; }
  // Вертикальный панораминг: свайп/перетаскивание сдвигает окно цен (чтобы видеть SL/TP за краем).
  const panPx = (!cfg ? (Number(chartGeom.panPx)||0) : 0);
  const panPrice = panPx * ((maxP-minP) / Math.max(1, priceH));
  minP += panPrice; maxP += panPrice;
  const yPrice=p=>priceTop+(maxP-p)/(maxP-minP)*priceH;
  if(!cfg){ chartGeom.left=left; chartGeom.priceTop=priceTop; chartGeom.priceH=priceH; chartGeom.maxP=maxP; chartGeom.minP=minP; chartGeom.cw=cw; }
  const _chartId = (cfg&&cfg.canvasId)?cfg.canvasId:'chart';
  chartDrawGeom.canvasId=_chartId; chartDrawGeom.left=left; chartDrawGeom.cw=cw; chartDrawGeom.top=priceTop; chartDrawGeom.bottom=priceBottom; chartDrawGeom.start=start; chartDrawGeom.count=slice.length; chartDrawGeom.xStep=xStep; chartDrawGeom.rev=rev;

  // non-trading session background (sharp per-candle boundaries, MOEX 10:00-18:40 weekdays)
  ctx.fillStyle='#cfd6df';
  const tfSecHint = (cfg&&cfg.tfSecHint)?(+cfg.tfSecHint||0)
    : ((typeof isComposedMode==='function' && isComposedMode()) ? (+state.composedTargetSec||+state.composedBaseSec||0)
    : ((typeof tfData==='function'&&tfData()&&+tfData().sec)?(+tfData().sec):0));
  for(let i=0;i<slice.length;i++){
    if(isTradingSessionDt(slice[i][0], tfSecHint)) continue;
    const x0 = left + xIdx(i)*xStep;
    ctx.fillRect(x0, priceTop, xStep, priceH);
  }

  // grid
  ctx.strokeStyle='#e2e8f0'; ctx.lineWidth=1;
  for(let g=0;g<=4;g++){ const y=priceTop+priceH*g/4; ctx.beginPath(); ctx.moveTo(left,y); ctx.lineTo(W-right,y); ctx.stroke(); const pv=maxP-(maxP-minP)*g/4; ctx.fillStyle='#0f172a'; ctx.font='bold 12px Segoe UI,Arial'; if(state.reversed){ ctx.textAlign='right'; ctx.fillText(fmtPrice(pv), left-4, y+4); } else { ctx.textAlign='left'; ctx.fillText(fmtPrice(pv), W-right+4, y+4); } ctx.textAlign='left'; }

  // Зоны от цены входа и безубытка с учётом ДВОЙНОЙ комиссии (покупка + продажа 1 штуки):
  // безубыток = цена, при закрытии по которой чистая П/У равна 0 после комиссии входа и выхода.
  // Бледно-розовый коридор вход ↔ безубыток (ширина = 2 комиссии) показывается при открытой позиции
  // ВСЕГДА, даже если SL/TP не заданы; от входа до SL — насыщенный розовый (реальный убыток),
  // от безубытка до TP — бледно-зелёный (чистый профиль).
  const breakeven=!cfg ? signalBreakevenPrice() : null;
  if(!cfg && state.position!=='flat' && state.entryPrice!=null && breakeven!=null){
    const yBe=yPrice(breakeven), yEntry=yPrice(state.entryPrice);
    const paleTop=Math.max(priceTop, Math.min(priceBottom, Math.min(yBe,yEntry)));
    const paleBot=Math.min(priceBottom, Math.max(priceTop, Math.max(yBe,yEntry)));
    if(paleBot>paleTop){ ctx.fillStyle='rgba(251,113,133,0.06)'; ctx.fillRect(left,paleTop,cw,paleBot-paleTop); }
  }
  if(signalLevels.length && breakeven!=null){
    const yBe=yPrice(breakeven), dir=state.position==='long'?1:-1;
    const yEntry=state.entryPrice!=null ? yPrice(state.entryPrice) : yBe;
    let profTop=Infinity, profBot=-Infinity, lossTop=Infinity, lossBot=-Infinity;
    for(const lv of signalLevels){
      const yLine=yPrice(lv.price);
      const isProfit = dir>0 ? lv.price>breakeven : lv.price<breakeven;
      const isRealLoss = dir>0 ? (state.entryPrice!=null && lv.price<state.entryPrice) : (state.entryPrice!=null && lv.price>state.entryPrice);
      const edge = isProfit ? yBe : yEntry;
      const y0=Math.max(priceTop, Math.min(priceBottom, Math.min(edge,yLine)));
      const y1=Math.min(priceBottom, Math.max(priceTop, Math.max(edge,yLine)));
      if(isProfit){ profTop=Math.min(profTop,y0); profBot=Math.max(profBot,y1); }
      else if(isRealLoss){ lossTop=Math.min(lossTop,y0); lossBot=Math.max(lossBot,y1); }
    }
    if(profBot>profTop){ ctx.fillStyle='rgba(34,197,94,0.13)'; ctx.fillRect(left,profTop,cw,profBot-profTop); }
    if(lossBot>lossTop){ ctx.fillStyle='rgba(251,113,133,0.14)'; ctx.fillRect(left,lossTop,cw,lossBot-lossTop); }
  }

  // Не рисовать выбросы индикаторов/маркеров поверх тулбара и подграфиков.
  ctx.save();
  ctx.beginPath(); ctx.rect(left, priceTop, cw, priceH); ctx.clip();

  // candles
  const bodyW=Math.max(1, Math.min(12*zoom, xStep*0.62));
  for(let i=0;i<slice.length;i++){
    const c=slice[i]; const o=+c[1],h=+c[2],l=+c[3],cl=+c[4]; const x=xAt(i);
    const up=cl>=o;
    const mono=!!(cfg&&cfg.mono);
    ctx.strokeStyle=mono?'#111827':(up?'#16a34a':'#dc2626');
    ctx.fillStyle=mono?(up?'#ffffff':'#111827'):(up?'#16a34a':'#dc2626');
    ctx.beginPath(); ctx.moveTo(x,yPrice(h)); ctx.lineTo(x,yPrice(l)); ctx.stroke();
    const y1=yPrice(o), y2=yPrice(cl); const tB=Math.min(y1,y2), bh=Math.max(1,Math.abs(y2-y1));
    const bx=x-bodyW/2;
    ctx.fillRect(bx, tB, bodyW, bh);
    if(mono && up){ ctx.lineWidth=1; ctx.strokeRect(bx, tB, bodyW, bh); }
  }

  // on-price indicators
  for(const s of onPriceSeries){
    ctx.strokeStyle=s.color; ctx.lineWidth=1.5; ctx.beginPath(); let started=false;
    for(let i=start;i<n;i++){ const v=s.values[i]; if(v==null) continue; const x=xAt(i-start), y=yPrice(v); if(!started){ ctx.moveTo(x,y); started=true; } else ctx.lineTo(x,y); }
    if(started) ctx.stroke();
  }

    // battle mode subtle tint (no watermark text)
  if(!cfg && state.battleMode){
    ctx.save();
    ctx.fillStyle='rgba(249,115,22,0.04)';
    ctx.fillRect(left, priceTop, cw, priceH);
    ctx.restore();
  }

  // trade markers
  for(const m of markers){
    if(m.idx<start || m.idx>=n) continue;
    const i=m.idx-start; const x=xAt(i); const y=yPrice(m.price);
    const isBuy=m.side==='buy'; const color=isBuy?'#16a34a':'#dc2626';
    ctx.save(); ctx.strokeStyle=isBuy?'rgba(22,163,74,0.35)':'rgba(220,38,38,0.35)'; ctx.lineWidth=1; ctx.setLineDash([4,4]);
    ctx.beginPath(); ctx.moveTo(x,priceTop); ctx.lineTo(x,priceBottom); ctx.stroke(); ctx.restore();
    ctx.fillStyle=color; ctx.strokeStyle='#fff'; ctx.lineWidth=1.5; const sz=6;
    if(m.kind==='open'){
      ctx.beginPath(); if(isBuy){ ctx.moveTo(x,y-sz); ctx.lineTo(x-sz,y+sz); ctx.lineTo(x+sz,y+sz); } else { ctx.moveTo(x,y+sz); ctx.lineTo(x-sz,y-sz); ctx.lineTo(x+sz,y-sz); } ctx.closePath(); ctx.fill(); ctx.stroke();
    } else {
      ctx.beginPath(); ctx.moveTo(x,y-sz); ctx.lineTo(x+sz,y); ctx.lineTo(x,y+sz); ctx.lineTo(x-sz,y); ctx.closePath(); ctx.fill(); ctx.stroke();
      if(m.pnlPct!=null){ ctx.fillStyle=color; ctx.font='bold 11px Segoe UI,Arial'; ctx.fillText((m.pnlPct>0?'+':'')+m.pnlPct.toFixed(1)+'%', x+8, isBuy?y-2:y+10); }
    }
  }

  // Линия входа (более жирная пунктирная, синяя) + линия безубытка с двойной комиссией
  // (тонкая короткая пунктирная, оранжевая): цена, по которой закрытие 1 штуки, купленной/проданной
  // по цене входа, даст нулевой финрез после комиссии покупки и комиссии продажи.
  if(!cfg && state.position!=='flat' && state.entryPrice!=null){
    const entry=+state.entryPrice, dir=state.position==='long'?1:-1;
    const yEntryLine=yPrice(entry);
    ctx.save();
    ctx.strokeStyle='#1d4ed8'; ctx.lineWidth=2.2; ctx.setLineDash([7,4]);
    ctx.beginPath(); ctx.moveTo(left,yEntryLine); ctx.lineTo(W-right,yEntryLine); ctx.stroke();
    ctx.setLineDash([]);
    const be=signalBreakevenPrice();
    let yBeLine=null;
    if(be!=null){
      yBeLine=yPrice(be);
      const yBeCrisp=Math.round(yBeLine)+0.5; // 1px без размытия по полупикселю
      ctx.strokeStyle='#d97706'; ctx.lineWidth=1; ctx.setLineDash([2,3]);
      ctx.beginPath(); ctx.moveTo(left,yBeCrisp); ctx.lineTo(W-right,yBeCrisp); ctx.stroke();
      ctx.setLineDash([]);
    }
    // Подписи справа внутри графика: слева метки SL/TP, справа за графиком — последняя цена.
    const tag=(text,y,color,bg)=>{
      ctx.font='bold 10px Segoe UI,Arial';
      const bw=ctx.measureText(text).width+10, bh=16;
      const by=Math.max(priceTop+2, Math.min(priceBottom-bh-2, y-bh/2));
      const bx=W-right-6-bw;
      ctx.fillStyle=bg; ctx.strokeStyle=color; ctx.lineWidth=1;
      if(ctx.roundRect){ ctx.beginPath(); ctx.roundRect(bx,by,bw,bh,4); ctx.fill(); ctx.stroke(); }
      else { ctx.fillRect(bx,by,bw,bh); ctx.strokeRect(bx,by,bw,bh); }
      ctx.fillStyle=color; ctx.textAlign='left'; ctx.textBaseline='middle';
      ctx.fillText(text, bx+5, by+bh/2);
    };
    let yEntryTag=yEntryLine, yBeTag=yBeLine;
    if(yBeTag!=null && Math.abs(yEntryTag-yBeTag)<18){
      // При малой комиссии линии почти совпадают — разводим только подписи, не линии.
      if(yEntryTag<=yBeTag){ yEntryTag=Math.max(priceTop+8, yEntryTag-9); yBeTag=Math.min(priceBottom-8, yBeTag+9); }
      else { yEntryTag=Math.min(priceBottom-8, yEntryTag+9); yBeTag=Math.max(priceTop+8, yBeTag-9); }
    }
    tag('Вход '+fmtPrice(entry), yEntryTag, '#1d4ed8', 'rgba(239,246,255,0.96)');
    if(be!=null && yBeTag!=null){
      const shiftPct=(be-entry)/entry*100*dir;
      tag('0% '+fmtPrice(be)+' (+'+shiftPct.toFixed(2)+'% 2×ком.)', yBeTag, '#b45309', 'rgba(255,251,235,0.96)');
    }
    ctx.restore();
  }

  // Линии SL/TP с метками цены срабатывания (тянутся vertically мышью/пальцем).
  // В метке есть маленькая галочка Trail: тап по галочке/слову Trail включает/выключает трейл,
  // а перетаскивание за остальную часть метки двигает линию SL/TP.
  signalLabelBoxes.sl=null; signalLabelBoxes.tp=null;
  for(const lv of signalLevels){
    const y=yPrice(lv.price);
    if(y<priceTop-1 || y>priceBottom+1) continue;
    const isSL=lv.kind==='sl';
    const trailOn = isSL ? !!state.signalSlTrail : false; // TP trail disabled
    const color=isSL?'#e11d48':'#15803d';
    ctx.save();
    ctx.strokeStyle=color; ctx.lineWidth=1.6; ctx.setLineDash([6,4]);
    ctx.beginPath(); ctx.moveTo(left,y); ctx.lineTo(W-right,y); ctx.stroke();
    ctx.setLineDash([]);
    const prefix=(isSL?'SL ':'TP ')+fmtPrice(lv.price)+(isSL?'  ':'');
    const trailText=isSL ? ((trailOn?'☑':'☐')+' Trail') : '';
    ctx.font='bold 10px Segoe UI,Arial';
    const prefixW=ctx.measureText(prefix).width;
    const trailW=isSL ? ctx.measureText(trailText).width : 0;
    const bw=prefixW+trailW+(isSL?16:12), bh=22;
    const lx=left+6, ly=Math.max(priceTop+2, Math.min(priceBottom-bh-2, y-bh/2));
    ctx.fillStyle=isSL?'rgba(255,241,242,0.96)':'rgba(240,253,244,0.96)';
    ctx.strokeStyle=(isSL && trailOn)?'#7c3aed':color; ctx.lineWidth=(isSL && trailOn)?1.6:1;
    if(ctx.roundRect){ ctx.beginPath(); ctx.roundRect(lx,ly,bw,bh,6); ctx.fill(); ctx.stroke(); }
    else { ctx.fillRect(lx,ly,bw,bh); ctx.strokeRect(lx,ly,bw,bh); }
    ctx.fillStyle=color; ctx.textAlign='left'; ctx.textBaseline='middle';
    ctx.fillText(prefix, lx+8, ly+bh/2);
    let cb=null;
    if(isSL){
      const cbPad=4;
      cb={x:lx+7+prefixW-cbPad,y:ly+2,w:trailW+cbPad*2,h:bh-4};
      ctx.fillStyle=trailOn?'rgba(124,58,237,.10)':'rgba(148,163,184,.10)';
      if(ctx.roundRect){ ctx.beginPath(); ctx.roundRect(cb.x,cb.y,cb.w,cb.h,4); ctx.fill(); }
      else { ctx.fillRect(cb.x,cb.y,cb.w,cb.h); }
      ctx.fillStyle=trailOn?'#6d28d9':'#64748b';
      ctx.fillText(trailText, lx+8+prefixW, ly+bh/2);
    }
    signalLabelBoxes[lv.kind]={x:lx,y:ly,w:bw,h:bh,checkBox:cb};
    ctx.restore();
  }
  ctx.restore();
  // last price
  const last=slice[slice.length-1]; if(last){ const y=yPrice(last[4]); ctx.strokeStyle='#64748b'; ctx.setLineDash([2,3]); ctx.beginPath(); ctx.moveTo(left,y); ctx.lineTo(W-right,y); ctx.stroke(); ctx.setLineDash([]); ctx.fillStyle='#111827'; ctx.font='bold 11px Segoe UI,Arial'; if(state.reversed){ ctx.fillRect(0,y-8,left-2,16); ctx.fillStyle='#fff'; ctx.textAlign='right'; ctx.fillText(fmtPrice(last[4]), left-4, y+4); ctx.textAlign='left'; } else { ctx.fillRect(W-right,y-8,64,16); ctx.fillStyle='#fff'; ctx.textAlign='left'; ctx.fillText(fmtPrice(last[4]), W-right+3, y+4); } }

  // on-price indicators: no on-chart labels/watermarks; hint is on the chip toolbar.

  // off-price panes
  let paneTop = priceBottom + gap;
  for(const g of offPriceGroups){
    const pTop=paneTop, pH=paneH, pBottom=pTop+pH;
    ctx.fillStyle='#fafafa'; ctx.fillRect(left,pTop,cw,pH);
    // non-trading session shading in indicator panes
    ctx.fillStyle='#cfd6df';
    for(let i=0;i<slice.length;i++){
      if(isTradingSessionDt(slice[i][0], tfSecHint)) continue;
      const x0 = left + xIdx(i)*xStep;
      ctx.fillRect(x0, pTop, xStep, pH);
    }
    ctx.strokeStyle='#e2e8f0'; ctx.strokeRect(left,pTop,cw,pH);
    // range
    let mn=Infinity,mx=-Infinity;
    for(const s of g.series){ for(let i=start;i<n;i++){ const v=s.values[i]; if(v!=null){ if(v<mn) mn=v; if(v>mx) mx=v; } } }
    if(!Number.isFinite(mn)||!Number.isFinite(mx)){ paneTop += pH+gap; continue; }
    if(mn===mx){ mn-=1; mx+=1; }
    const pp=(mx-mn)*0.08; mn-=pp; mx+=pp;
    const yP=v=>pTop+(mx-v)/(mx-mn)*pH;
    // grid
    ctx.strokeStyle='#eef2f7'; ctx.lineWidth=1;
    for(let k=0;k<=2;k++){ const yy=pTop+pH*k/2; ctx.beginPath(); ctx.moveTo(left,yy); ctx.lineTo(W-right,yy); ctx.stroke(); }
    // zero line if in range
    if(mn<0 && mx>0){ ctx.strokeStyle='#cbd5e1'; ctx.setLineDash([3,3]); ctx.beginPath(); ctx.moveTo(left,yP(0)); ctx.lineTo(W-right,yP(0)); ctx.stroke(); ctx.setLineDash([]); }
    // watermark hint
    const wm = (g.series[0] && (g.series[0].description || g.series[0].indLabel || g.series[0].lineName)) || '';
    if (wm) {
      ctx.save();
      ctx.fillStyle = 'rgba(71,85,105,0.24)';
      ctx.textAlign = 'center';
      ctx.textBaseline = 'middle';
      const maxW = Math.max(40, cw - 24);
      let fontSize = Math.max(18, Math.floor(pH * 0.34));
      const lh = 1.25;
      const words = wm.split(/\s+/).filter(Boolean);
      const wrap = (fs) => { ctx.font = 'bold ' + fs + 'px Segoe UI,Arial'; const lines=[]; let line=''; for (const w of words) { const test=line?line+' '+w:w; if (ctx.measureText(test).width<=maxW || !line) line=test; else { lines.push(line); line=w; } } if(line) lines.push(line); return lines; };
      let lines = wrap(fontSize);
      while (lines.length * fontSize * lh > pH * 0.86 && fontSize > 11) { fontSize -= 1; lines = wrap(fontSize); }
      ctx.font = 'bold ' + fontSize + 'px Segoe UI,Arial';
      const totalH = lines.length * fontSize * lh;
      let wy = pTop + pH / 2 - totalH / 2 + (fontSize * lh) / 2;
      const wcx = left + cw / 2;
      for (const ln of lines) { ctx.fillText(ln, wcx, wy, maxW); wy += fontSize * lh; }
      ctx.restore();
    }
    // series
    for(const s of g.series){ ctx.strokeStyle=s.color; ctx.lineWidth=1.4; ctx.beginPath(); let st=false; for(let i=start;i<n;i++){ const v=s.values[i]; if(v==null) continue; const x=xAt(i-start), y=yP(v); if(!st){ ctx.moveTo(x,y); st=true; } else ctx.lineTo(x,y); } if(st) ctx.stroke(); }
    // labels
    ctx.fillStyle='#0f172a'; ctx.font='bold 11px Segoe UI,Arial';
    if(rev){ ctx.textAlign='right'; ctx.fillText(fmtPrice(mx), left-4, pTop+10); ctx.fillText(fmtPrice(mn), left-4, pBottom-3); }
    else { ctx.textAlign='left'; ctx.fillText(fmtPrice(mx), W-right+4, pTop+10); ctx.fillText(fmtPrice(mn), W-right+4, pBottom-3); }
    ctx.textAlign='left';
    let plx=left+4, ply=pTop+11; for(const s of g.series){ ctx.fillStyle=s.color; ctx.fillRect(plx,ply-3,8,3); ctx.fillStyle='#334155'; ctx.font='10px Segoe UI,Arial'; ctx.fillText(s.lineName, plx+11, ply+1); plx += ctx.measureText(s.lineName).width + 22; if(plx>W-right-30){ plx=left+4; ply+=12; } }
    paneTop += pH + gap;
  }
  // Hover hint: crosshair + tooltip with candle datetime/O/H/L/C.
  if(!cfg && chartHover.active && chartHover.idx>=start && chartHover.idx<n){
    const hi = chartHover.idx-start;
    const hc = slice[hi];
    if(hc){
      const hx = xAt(hi);
      const hy = yPrice(+hc[4]);
      ctx.save();
      ctx.strokeStyle='rgba(15,23,42,.28)'; ctx.lineWidth=1; ctx.setLineDash([4,3]);
      ctx.beginPath(); ctx.moveTo(hx, priceTop); ctx.lineTo(hx, priceBottom); ctx.stroke();
      ctx.beginPath(); ctx.moveTo(left, hy); ctx.lineTo(W-right, hy); ctx.stroke();
      ctx.setLineDash([]);
      const dt = String(hc[0]||'');
      const o=+hc[1], h=+hc[2], l=+hc[3], c=+hc[4];
      const lines = [dt, 'O: '+fmtPrice(o)+'  H: '+fmtPrice(h), 'L: '+fmtPrice(l)+'  C: '+fmtPrice(c)];
      ctx.font='12px Segoe UI,Arial';
      let bw=0; for(const ln of lines){ bw=Math.max(bw, ctx.measureText(ln).width); }
      bw += 14; const bh = lines.length*16 + 10;
      let bx = hx + 10; let by = Math.max(priceTop+4, hy - bh - 8);
      if(bx + bw > W-right-2) bx = hx - bw - 10;
      if(bx < left+2) bx = left+2;
      if(by < priceTop+2) by = priceTop+2;
      ctx.fillStyle='rgba(255,255,255,.96)'; ctx.strokeStyle='rgba(100,116,139,.55)'; ctx.lineWidth=1;
      if(ctx.roundRect){ ctx.beginPath(); ctx.roundRect(bx,by,bw,bh,6); ctx.fill(); ctx.stroke(); }
      else { ctx.fillRect(bx,by,bw,bh); ctx.strokeRect(bx,by,bw,bh); }
      ctx.fillStyle='#0f172a'; ctx.textAlign='left'; ctx.textBaseline='top';
      for(let li=0; li<lines.length; li++){
        ctx.fillStyle = li===0 ? '#334155' : '#0f172a';
        if(li===3){ ctx.fillStyle = c>=o ? '#166534' : '#b91c1c'; }
        ctx.fillText(lines[li], bx+7, by+5+li*16);
      }
      ctx.restore();
    }
  }
}


init();
<\/script>
</body>
</html>`;
}