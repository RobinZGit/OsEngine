import { buildExportTfData, buildTrainerExportHtml, TrainerExportData } from './trainer-export';
import { PriceCandle } from '../models/market.model';

function mkCandles(n: number, startMs: number, stepMs: number): PriceCandle[] {
  return Array.from({ length: n }, (_, i) => {
    const dt = new Date(startMs + i * stepMs).toISOString().slice(0, 19).replace('T', ' ');
    const base = 100 + i * 0.1;
    return {
      dt,
      open_price: base,
      high_price: base + 1,
      low_price: base - 1,
      close_price: base + 0.5,
      volume: 1000 + i,
    };
  });
}

describe('trainer-export', () => {
  it('buildExportTfData compacts candles', () => {
    const candles = mkCandles(3, Date.UTC(2026, 0, 1), 300000);
    const tf = buildExportTfData(10, '5m', 300, candles);
    expect(tf.tfId).toBe(10);
    expect(tf.candles.length).toBe(3);
    expect(tf.candles[0].length).toBe(6);
    expect(tf.candles[0][0]).toBe(candles[0].dt);
  });

  it('buildTrainerExportHtml embeds data for 2 securities and all their TF candles', () => {
    const sec1Candles5m = mkCandles(300, Date.UTC(2026, 0, 1), 300000);
    const sec1Candles1h = mkCandles(300, Date.UTC(2026, 0, 1), 3600000);
    const sec2Candles5m = mkCandles(250, Date.UTC(2026, 1, 1), 300000);
    const sec2Candles1h = mkCandles(250, Date.UTC(2026, 1, 1), 3600000);

    const data: TrainerExportData = {
      version: 3,
      exportedAt: '2026-11-25T12:00:00.000Z',
      defaultSecurityId: 1,
      defaultIndicators: [
        { uid: 'i1', type: 'SMA', period: 9, color: '#2563eb' },
      ],
      defaults: { commissionPct: 0.03, executionDelaySec: 0, speedMs: 1000, signalTpPct: 0.4, signalSlPct: 0.2, signalTpAuto: false, signalSlAuto: false, depositFraction: 0.1 },
      buildInfo: { version: '1.0.999', build: 999, built: '2026-12-09 12:00:00', git: 'abc12345' },
      securities: [
        {
          id: 1, name: 'SEC1', exchangeName: 'MOEX',
          defaultTfId: 10,
          timeframes: [{ id: 10, tf: '5m', sec: 300 }, { id: 20, tf: '1H', sec: 3600 }],
          byTf: {
            '10': buildExportTfData(10, '5m', 300, sec1Candles5m),
            '20': buildExportTfData(20, '1H', 3600, sec1Candles1h),
          },
        },
        {
          id: 2, name: 'SEC2', exchangeName: 'MOEX',
          defaultTfId: 10,
          timeframes: [{ id: 10, tf: '5m', sec: 300 }, { id: 20, tf: '1H', sec: 3600 }],
          byTf: {
            '10': buildExportTfData(10, '5m', 300, sec2Candles5m),
            '20': buildExportTfData(20, '1H', 3600, sec2Candles1h),
          },
        },
      ],
    };

    const html = buildTrainerExportHtml(data);
    expect(html).toContain('SEC1');
    expect(html).toContain('SEC2');

    const m = html.match(/const DATA = (\{.*\});\n/);
    expect(m).toBeTruthy();
    const embedded = JSON.parse(m![1]) as TrainerExportData;
    expect(embedded.securities.length).toBe(2);
    expect(embedded.buildInfo?.version).toBe('1.0.999');
    expect(embedded.buildInfo?.build).toBe(999);
    expect(html).toContain('menuBuildInfo');
    expect(html).toContain('"build":999');
    for (const sec of embedded.securities) {
      for (const tf of sec.timeframes) {
        const tfData = sec.byTf[String(tf.id)];
        expect(tfData).toBeTruthy();
        expect(tfData.candles.length).toBeGreaterThan(0);
        expect(tfData.candles[0].length).toBe(6);
      }
    }
  });

  it('embeds POLY indicator with its parameters and keeps Russian UI labels', () => {
    const candles = mkCandles(60, Date.UTC(2026, 0, 1), 300000);
    const data: TrainerExportData = {
      version: 3, exportedAt: '2026-11-25T12:00:00.000Z',
      defaultSecurityId: 1,
      defaultIndicators: [{ uid: 'p', type: 'POLY', period: 20, color: '#2563eb', degree: 2, atrPeriod: 20, widthK: 2.75 }],
      defaults: { commissionPct: 0.03, executionDelaySec: 0, speedMs: 1000 },
      securities: [{
        id: 1, name: 'Сбербанк', exchangeName: 'MOEX', defaultTfId: 10,
        timeframes: [{ id: 10, tf: 'M1', sec: 60 }],
        byTf: { '10': buildExportTfData(10, 'M1', 60, candles) },
      }],
    };
    const html = buildTrainerExportHtml(data);
    expect(html).toContain("code:'POLY'");
    expect(html).toContain('Комиссия, %');
    expect(html).toContain('Ширина канала');
    expect(html).not.toContain('?????');
    const m = html.match(/const DATA = (\{.*\});\n/);
    expect(m).toBeTruthy();
    const embedded = JSON.parse(m![1]) as TrainerExportData;
    expect(embedded.defaultIndicators[0]).toEqual(data.defaultIndicators[0]);
  });

  it('embedded runtime initializes second security with visible candles', () => {
    const mk = (id: number, name: string) => ({
      id, name, exchangeName: 'MOEX', defaultTfId: 10,
      timeframes: [{ id: 10, tf: '5m', sec: 300 }],
      byTf: { '10': buildExportTfData(10, '5m', 300, mkCandles(300, Date.UTC(2026, 0, 1) + id * 86400000, 300000)) },
    });
    const data: TrainerExportData = {
      version: 3, exportedAt: '2026-11-25T12:00:00.000Z',
      defaultSecurityId: 1,
      defaultIndicators: [],
      defaults: { commissionPct: 0.03, executionDelaySec: 0, speedMs: 1000, signalTpPct: 0.4, signalSlPct: 0.2, signalTpAuto: false, signalSlAuto: false, depositFraction: 0.1 },
      securities: [mk(1, 'SEC1'), mk(2, 'SEC2')],
    };
    const html = buildTrainerExportHtml(data);
    const m = html.match(/const DATA = (\{.*\});\n/);
    expect(m).toBeTruthy();
    const embedded = JSON.parse(m![1]) as TrainerExportData;
    // simulate the export runtime logic for second security
    const sec = embedded.securities.find(s => s.id === 2)!;
    expect(sec).toBeTruthy();
    const tf = sec.byTf[String(sec.defaultTfId)];
    expect(tf.candles.length).toBe(300);
  });

  it('defines every inline event handler referenced by the exported HTML', () => {
    const data: TrainerExportData = {
      version: 3, exportedAt: '2026-11-25T12:00:00.000Z',
      defaultSecurityId: 1,
      defaultIndicators: [],
      defaults: { commissionPct: 0.03, executionDelaySec: 0, speedMs: 1000 },
      securities: [{
        id: 1, name: 'SEC1', exchangeName: 'MOEX', defaultTfId: 10,
        timeframes: [{ id: 10, tf: '5m', sec: 300 }],
        byTf: { '10': buildExportTfData(10, '5m', 300, mkCandles(30, Date.UTC(2026, 0, 1), 300000)) },
      }],
    };
    const html = buildTrainerExportHtml(data);
    const referenced = new Set<string>();
    for (const attr of html.matchAll(/\bon[a-z]+\s*=\s*"([^"]*)"/g)) {
      for (const call of attr[1].matchAll(/([A-Za-z_$][\w$]*)\s*\(/g)) referenced.add(call[1]);
    }
    const missing = [...referenced].filter((name) =>
      !new RegExp(`function\\s+${name}\\s*\\(`).test(html) &&
      !new RegExp(`(?:const|let|var)\\s+${name}\\s*=`).test(html)
    );
    expect(missing).toEqual([]);
    expect(referenced.has('toggleSignalAuto')).toBeTrue();
    expect(html).toContain('id="widgetCurrent"');
    expect(html).toContain('id="curPnlValue"');
    for (const fn of ['toggleSignalAuto', 'signalLimitPrice', 'maybeAutoCloseBySignal', 'executeOrder', 'unrealizedPct']) {
      expect(new RegExp(`function\\s+${fn}\\s*\\(`).test(html)).withContext(fn).toBeTrue();
    }
  });

  it('exports secondary timeframe picker and split chart with monochrome candles', () => {
    const sec1Candles = mkCandles(40, Date.UTC(2026, 0, 1), 60000);
    const data: TrainerExportData = {
      version: 3, exportedAt: '2026-12-20T12:00:00.000Z',
      defaultSecurityId: 1,
      defaultIndicators: [],
      defaults: { commissionPct: 0.03, executionDelaySec: 0, speedMs: 1000 },
      securities: [{
        id: 1, name: 'SEC1', exchangeName: 'MOEX', defaultTfId: 2,
        timeframes: [{ id: 1, tf: '1m', sec: 60 }, { id: 2, tf: '5m', sec: 300 }, { id: 3, tf: '15m', sec: 900 }],
        byTf: {
          '1': buildExportTfData(1, '1m', 60, sec1Candles),
          '2': buildExportTfData(2, '5m', 300, mkCandles(20, Date.UTC(2026, 0, 1), 300000)),
          '3': buildExportTfData(3, '15m', 900, mkCandles(10, Date.UTC(2026, 0, 1), 900000)),
        },
      }],
    };
    const html = buildTrainerExportHtml(data);

    expect(html).toContain('id="widgetSecTf"');
    expect(html).toContain('id="secTfPicker"');
    expect(html).toContain('id="splitWrap"');
    expect(html).toContain('id="secondaryChart"');
    for (const fn of ['changeSecondaryTf', 'openSecondaryTfPicker', 'startSplitDrag', 'secondaryTfOptionsForSec', 'drawSecondaryChart']) {
      expect(new RegExp(`function\\s+${fn}\\s*\\(`).test(html)).withContext(fn).toBeTrue();
    }
    expect(html).toContain('mono:true');
    expect(html).toContain('ml-split-divider');
    expect(html).toContain('id="chartRow"');
    expect(html).toContain('id="sellStripBtns"');
    expect(html).toContain('id="buyStripBtns"');
    expect(html).toContain('>Продажа<');
    expect(html).toContain('>Покупка<');
    expect(html).not.toContain('id="closeAllBtn"');
  });

  it('keeps candle step fixed when the split divider is dragged', () => {
    const data: TrainerExportData = {
      version: 3, exportedAt: '2026-12-21T12:00:00.000Z',
      defaultSecurityId: 1,
      defaultIndicators: [],
      defaults: { commissionPct: 0.03, executionDelaySec: 0, speedMs: 1000 },
      securities: [{
        id: 1, name: 'SEC1', exchangeName: 'MOEX', defaultTfId: 1,
        timeframes: [{ id: 1, tf: '1m', sec: 60 }],
        byTf: { '1': buildExportTfData(1, '1m', 60, mkCandles(200, Date.UTC(2026, 0, 1), 60000)) },
      }],
    };
    const html = buildTrainerExportHtml(data);

    // Шаг свечи фиксирован, число видимых свечей зависит от ширины панели.
    expect(html).toContain('const CANDLE_PX = 7');
    expect(html).toContain('function chartFitCount');
    expect(html).toContain('const windowSize=Math.min(n, chartFitCount(W))');
    expect(html).not.toContain('const windowSize=140');
    expect(html).toContain("window.addEventListener('resize', redrawAll);");
    expect(html).toContain("const redrawAll = ()=>{ syncScreenOrientation(); clampWidgetsToArea(); drawChartAll(); syncPickers(); };");
  });

  it('plays a sound on both open and close execution', () => {
    const data: TrainerExportData = {
      version: 3, exportedAt: '2026-12-21T12:00:00.000Z',
      defaultSecurityId: 1,
      defaultIndicators: [],
      defaults: { commissionPct: 0.03, executionDelaySec: 0, speedMs: 1000 },
      securities: [{
        id: 1, name: 'SEC1', exchangeName: 'MOEX', defaultTfId: 10,
        timeframes: [{ id: 10, tf: '5m', sec: 300 }],
        byTf: { '10': buildExportTfData(10, '5m', 300, mkCandles(30, Date.UTC(2026, 0, 1), 300000)) },
      }],
    };
    const html = buildTrainerExportHtml(data);
    expect(html).toContain("playTradeSound('close');");
    expect(html).toContain("playTradeSound(side==='long'?'buy':'sell');");
    expect(html).toContain("kind==='buy' ? 880 : kind==='sell' ? 520 : 660");
  });

  it('recomputes KELTNER on battle candles and keeps price scale free of outliers (АЛРОСА simulation)', async () => {
    const exportCandles = mkCandles(60, Date.UTC(2026, 0, 1), 300000);
    const data: TrainerExportData = {
      version: 3, exportedAt: '2026-12-21T12:00:00.000Z',
      defaultSecurityId: 1,
      defaultIndicators: [{ uid: 'k1', type: 'KELTNER', period: 20, color: '#2563eb' }],
      defaults: { commissionPct: 0.03, executionDelaySec: 0, speedMs: 1000 },
      securities: [{
        id: 1, name: 'АЛРОСА', exchangeName: 'MOEX', defaultTfId: 10,
        timeframes: [{ id: 10, tf: '5m', sec: 300 }],
        byTf: { '10': buildExportTfData(10, '5m', 300, exportCandles) },
      }],
    };
    const html = buildTrainerExportHtml(data);
    const q = (v: number) => ({ units: Math.floor(v), nano: Math.round((v - Math.floor(v)) * 1e9) });
    const battleCandles = Array.from({ length: 220 }, (_, i) => {
      const p = 1050 + Math.sin(i / 7) * 25 + i * 0.2;
      return {
        time: new Date(Date.UTC(2026, 11, 22, 10, 0) + i * 300000).toISOString(),
        open: q(p - 2), high: q(p + 4), low: q(p - 5), close: q(p + 1), volume: 1000,
      };
    });

    const prevTimeout = jasmine.DEFAULT_TIMEOUT_INTERVAL;
    jasmine.DEFAULT_TIMEOUT_INTERVAL = 15000;
    const iframe = document.createElement('iframe');
    iframe.style.width = '900px';
    iframe.style.height = '600px';
    document.body.appendChild(iframe);
    try {
      await new Promise<void>((resolve, reject) => {
        iframe.onload = () => resolve();
        iframe.onerror = (e) => reject(e);
        iframe.srcdoc = html;
      });
      const win = iframe.contentWindow as any;
      expect(win).toBeTruthy();
      const instrument = { uid: 'alrs-uid', figi: 'BBG004730JJ5', ticker: 'ALRS', lot: 10, classCode: 'TQBR', apiOk: true };
      win.tbankRequest = async (methodPath: string) => {
        if (methodPath.includes('FindInstrument')) return { instruments: [instrument] };
        if (methodPath.includes('GetInstrumentBy')) return { instrument };
        if (methodPath.includes('GetCandles')) return { candles: battleCandles };
        return {};
      };
      const st = win.eval('state');
      st.battleToken = 'stub-token';
      st.battleAccountId = 'stub-account';
      st.battleMode = true;
      await win.loadBattleCandles(true);

      const candles = win.candles();
      expect(candles.length).toBe(220);
      const mid = st.indicatorSeries.find((s: any) => s.lineCode === 'MIDDLE');
      expect(mid).toBeTruthy();
      expect(mid.values.length).toBe(candles.length);
      const lastMid = mid.values[mid.values.length - 1];
      expect(Number.isFinite(lastMid)).toBeTrue();
      expect(lastMid).toBeGreaterThan(950);
      expect(lastMid).toBeLessThan(1250);

      // Выброс в одной из линий не должен растягивать ценовую шкалу.
      const upper = st.indicatorSeries.find((s: any) => s.lineCode === 'UPPER');
      upper.values[upper.values.length - 1] = 1000000;
      const labels: string[] = [];
      const origGetContext = win.HTMLCanvasElement.prototype.getContext;
      win.HTMLCanvasElement.prototype.getContext = function (...args: any[]) {
        const ctx = origGetContext.apply(this, args);
        if (ctx && !ctx.__mlPatched) {
          ctx.__mlPatched = true;
          const origFillText = ctx.fillText.bind(ctx);
          ctx.fillText = (text: string, ...rest: any[]) => {
            labels.push(String(text));
            return origFillText(text, ...rest);
          };
        }
        return ctx;
      };
      try { win.render(); } finally { win.HTMLCanvasElement.prototype.getContext = origGetContext; }
      const prices = labels
        .map(s => Number(String(s).replace(/\s/g, '').replace(',', '.').replace(/[^\d.-]/g, '')))
        .filter(n => Number.isFinite(n) && n > 500 && n < 5000);
      expect(prices.length).toBeGreaterThan(0);
      expect(Math.max(...prices)).toBeLessThan(1500);
    } finally {
      iframe.remove();
      jasmine.DEFAULT_TIMEOUT_INTERVAL = prevTimeout;
    }
  }, 20000);

  it('rotates portrait layout along the long side and keeps widgets draggable', async () => {
    const data: TrainerExportData = {
      version: 3, exportedAt: '2026-12-23T12:00:00.000Z',
      defaultSecurityId: 1,
      defaultIndicators: [],
      defaults: { commissionPct: 0.03, executionDelaySec: 0, speedMs: 1000 },
      securities: [{
        id: 1, name: 'SEC1', exchangeName: 'MOEX', defaultTfId: 10,
        timeframes: [{ id: 10, tf: '5m', sec: 300 }],
        byTf: { '10': buildExportTfData(10, '5m', 300, mkCandles(30, Date.UTC(2026, 0, 1), 300000)) },
      }],
    };
    const html = buildTrainerExportHtml(data);
    expect(html).toContain('html.ml-rotated .page{position:fixed;left:0;top:0;width:100dvh;height:100dvw;transform:translateX(100dvw) rotate(90deg);transform-origin:0 0}');
    expect(html).toContain('html:not(.ml-rotated) .ml-widget{left:auto !important');
    expect(html).toContain('const startX=localPoint(ev, wrap).x');
    expect(html).toContain('const dx = localPoint(e, canvas).x - chartScrub.lastX;');

    const prevTimeout = jasmine.DEFAULT_TIMEOUT_INTERVAL;
    jasmine.DEFAULT_TIMEOUT_INTERVAL = 15000;
    const iframe = document.createElement('iframe');
    iframe.style.width = '400px';
    iframe.style.height = '800px';
    document.body.appendChild(iframe);
    try {
      await new Promise<void>((resolve, reject) => {
        iframe.onload = () => resolve();
        iframe.onerror = (e) => reject(e);
        iframe.srcdoc = html;
      });
      const win = iframe.contentWindow as any;
      const doc = win.document;
      expect(doc.documentElement.classList.contains('ml-rotated')).toBeTrue();

      const page = doc.getElementById('page');
      const el = doc.getElementById('widgetTotal');
      // В повёрнутом на 90° по часовой стрелке экране:
      // физический X = ar.right - логический Y, физический Y = ar.top + логический X.
      const ar = page.getBoundingClientRect();
      const startLeft = el.offsetLeft, startTop = el.offsetTop;
      const px = ar.right - (startTop + el.offsetHeight / 2);
      const py = ar.top + (startLeft + el.offsetWidth / 2);
      win.startWidgetDrag({ button: 0, pointerId: 7, clientX: px, clientY: py }, 'widgetTotal');
      win.onWidgetDragMove({ pointerId: 7, clientX: px - 20, clientY: py + 40 });
      win.onWidgetDragEnd({ pointerId: 7 });
      expect(el.offsetLeft).toBe(startLeft + 40);
      expect(el.offsetTop).toBe(startTop + 20);

      // Альбом: поворот отключается, перетаскивание остаётся обычным.
      iframe.style.width = '800px';
      iframe.style.height = '400px';
      void win.innerWidth;
      win.dispatchEvent(new Event('resize'));
      expect(doc.documentElement.classList.contains('ml-rotated')).toBeFalse();
      const ar2 = page.getBoundingClientRect();
      const l2 = el.offsetLeft, t2 = el.offsetTop;
      const px2 = ar2.left + l2 + el.offsetWidth / 2;
      const py2 = ar2.top + t2 + el.offsetHeight / 2;
      win.startWidgetDrag({ button: 0, pointerId: 8, clientX: px2, clientY: py2 }, 'widgetTotal');
      win.onWidgetDragMove({ pointerId: 8, clientX: px2 - 15, clientY: py2 + 10 });
      win.onWidgetDragEnd({ pointerId: 8 });
      expect(el.offsetLeft).toBe(l2 - 15);
      expect(el.offsetTop).toBe(t2 + 10);
    } finally {
      iframe.remove();
      jasmine.DEFAULT_TIMEOUT_INTERVAL = prevTimeout;
    }
  }, 20000);

  it('keeps the bottom button row compact and lets widgets drag onto it', async () => {
    const data: TrainerExportData = {
      version: 3, exportedAt: '2026-12-23T12:00:00.000Z',
      defaultSecurityId: 1,
      defaultIndicators: [],
      defaults: { commissionPct: 0.03, executionDelaySec: 0, speedMs: 1000 },
      securities: [{
        id: 1, name: 'SEC1', exchangeName: 'MOEX', defaultTfId: 10,
        timeframes: [{ id: 10, tf: '5m', sec: 300 }],
        byTf: { '10': buildExportTfData(10, '5m', 300, mkCandles(30, Date.UTC(2026, 0, 1), 300000)) },
      }],
    };
    const html = buildTrainerExportHtml(data);
    expect(html).toContain('.ml-bottom{display:grid;grid-template-columns:minmax(0,1fr) minmax(0,1fr);gap:6px;align-items:stretch;padding:4px 6px;border-top:1px solid #e2e8f0;background:#f8fafc;flex:0 0 auto;min-height:56px}');
    expect(html).toContain('.ml-lev{min-width:0;min-height:26px;');

    const prevTimeout = jasmine.DEFAULT_TIMEOUT_INTERVAL;
    jasmine.DEFAULT_TIMEOUT_INTERVAL = 15000;
    const iframe = document.createElement('iframe');
    iframe.style.width = '400px';
    iframe.style.height = '800px';
    document.body.appendChild(iframe);
    try {
      await new Promise<void>((resolve, reject) => {
        iframe.onload = () => resolve();
        iframe.onerror = (e) => reject(e);
        iframe.srcdoc = html;
      });
      const win = iframe.contentWindow as any;
      const doc = win.document;
      const page = doc.getElementById('page');
      const bottom = doc.querySelector('.ml-bottom') as HTMLElement;
      const lev = doc.querySelector('.ml-bottom .ml-lev') as HTMLElement;
      // Логическая высота (без учёта поворота) нижнего ряда кнопок уменьшена примерно вдвое.
      expect(bottom.offsetHeight).toBeLessThan(60);
      expect(lev.offsetHeight).toBeLessThan(32);

      const logicalCenter = (node: HTMLElement) => {
        let x = node.offsetWidth / 2, y = node.offsetHeight / 2, cur: HTMLElement | null = node;
        while (cur && cur !== page) {
          x += cur.offsetLeft;
          y += cur.offsetTop;
          cur = cur.offsetParent as HTMLElement | null;
        }
        return { x, y };
      };
      const toPhysical = (p: { x: number; y: number }) => {
        const pr = page.getBoundingClientRect();
        return doc.documentElement.classList.contains('ml-rotated')
          ? { clientX: pr.right - p.y, clientY: pr.top + p.x }
          : { clientX: pr.left + p.x, clientY: pr.top + p.y };
      };

      const el = doc.getElementById('widgetTotal') as HTMLElement;
      const from = toPhysical(logicalCenter(el));
      const to = toPhysical(logicalCenter(bottom));
      win.startWidgetDrag({ button: 0, pointerId: 11, clientX: from.clientX, clientY: from.clientY }, 'widgetTotal');
      win.onWidgetDragMove({ pointerId: 11, clientX: to.clientX, clientY: to.clientY });
      win.onWidgetDragEnd({ pointerId: 11 });

      const targetLogical = logicalCenter(bottom);
      expect(el.offsetTop + el.offsetHeight / 2).toBeCloseTo(targetLogical.y, 0);
      // Виджет поверх кнопок: попадание указателя в эту точку находит виджет, а не кнопку.
      const hit = doc.elementFromPoint(to.clientX, to.clientY);
      expect(el === hit || el.contains(hit)).toBeTrue();
    } finally {
      iframe.remove();
      jasmine.DEFAULT_TIMEOUT_INTERVAL = prevTimeout;
    }
  }, 20000);

  it('battle mode takes balance, PnL and annual widgets from real T-Bank account', async () => {
    const exportCandles = mkCandles(30, Date.UTC(2026, 0, 1), 300000);
    const data: TrainerExportData = {
      version: 3, exportedAt: '2026-12-23T12:00:00.000Z',
      defaultSecurityId: 1, defaultIndicators: [],
      defaults: { commissionPct: 0.03, executionDelaySec: 0, speedMs: 1000 },
      securities: [{
        id: 1, name: 'ALRS', exchangeName: 'MOEX', defaultTfId: 10,
        timeframes: [{ id: 10, tf: '5m', sec: 300 }],
        byTf: { '10': buildExportTfData(10, '5m', 300, exportCandles) },
      }],
    };
    const html = buildTrainerExportHtml(data);
    const q = (v: number) => ({ units: Math.floor(v), nano: Math.round((v - Math.floor(v)) * 1e9) });
    const instrument = { uid: 'alrs-uid-1', figi: 'BBG004730JJ5', ticker: 'ALRS', lot: 10, classCode: 'TQBR', apiTradeAvailableFlag: true };
    let candles = Array.from({ length: 20 }, (_, i) => ({
      time: new Date(Date.UTC(2026, 11, 23, 10, 0) + i * 300000).toISOString(),
      open: q(100 + i), high: q(101 + i), low: q(99 + i), close: q(100.5 + i), volume: 100,
    }));
    const prevTimeout = jasmine.DEFAULT_TIMEOUT_INTERVAL;
    jasmine.DEFAULT_TIMEOUT_INTERVAL = 15000;
    const iframe = document.createElement('iframe');
    iframe.style.width = '900px'; iframe.style.height = '600px';
    document.body.appendChild(iframe);
    try {
      await new Promise<void>((resolve, reject) => {
        iframe.onload = () => resolve();
        iframe.onerror = (e) => reject(e);
        iframe.srcdoc = html;
      });
      const win = iframe.contentWindow as any;
      const doc = win.document;
      win.tbankRequest = async (methodPath: string) => {
        if (methodPath.includes('FindInstrument')) return { instruments: [instrument] };
        if (methodPath.includes('GetInstrumentBy')) return { instrument };
        if (methodPath.includes('GetCandles')) return { candles };
        if (methodPath.includes('GetPortfolio')) return {
          totalAmountPortfolio: q(124500),
          totalAmountCurrencies: q(84500),
          dailyYield: q(1250),
          dailyYieldRelative: q(1.01),
          positions: [{
            figi: instrument.figi, instrumentUid: instrument.uid, ticker: 'ALRS',
            quantity: q(10), averagePositionPrice: q(100), currentPrice: q(112), expectedYield: q(120),
          }],
        };
        if (methodPath.includes('GetWithdrawLimits')) return { money: [{ currency: 'RUB', ...q(84500) }] };
        if (methodPath.includes('GetOperations')) return { operations: [{ operationType: 'OPERATION_TYPE_BUY', date: '2026-12-23T10:00:00Z', instrumentUid: instrument.uid }] };
        if (methodPath.includes('PostOrder')) return { orderId: 'ok' };
        return {};
      };
      const st = win.eval('state');
      st.battleToken = 'stub-token';
      st.battleAccountId = 'stub-account';
      st.battleMode = true;
      st._battleStartedAt = Date.now() - 3600000;
      await win.loadBattleAccountInfo(true);
      await win.loadBattleCandles(true);

      expect(win.depositBase()).toBeCloseTo(124500, 1);
      const gTotal = doc.getElementById('gTotal').textContent.replace(/\u00a0/g, ' ');
      expect(gTotal).toContain('124 500,00');
      expect(gTotal).not.toContain('1 000 000');
      expect(doc.getElementById('gTotalPct').textContent).toContain('+1250.00');
      expect(doc.getElementById('annualWidget').textContent).toBe('+368.65%');
      expect(doc.getElementById('curPnlValue').textContent).toContain('+120.00');
      expect(doc.getElementById('holdWidget').textContent).not.toBe('Удерж.: —');
      expect(st.position).toBe('long');
      expect(st.qty).toBe(10);

      // Реальное время: новая свеча T-Bank сразу перерисовывается и становится последней.
      candles = candles.concat([{
        time: new Date(Date.UTC(2026, 11, 23, 10, 0) + 20 * 300000).toISOString(),
        open: q(130), high: q(135), low: q(129), close: q(133.75), volume: 250,
      }]);
      await win.loadBattleLatestCandles();
      expect(win.curPrice()).toBeCloseTo(133.75, 4);
      expect(st.visibleCount).toBe(win.candles().length);
      expect(st.playing).toBeFalse();
    } finally {
      iframe.remove();
      jasmine.DEFAULT_TIMEOUT_INTERVAL = prevTimeout;
    }
  }, 20000);

  it('battle order falls back between uid and figi and clears broken instrument cache on error', async () => {
    const exportCandles = mkCandles(30, Date.UTC(2026, 0, 1), 300000);
    const data: TrainerExportData = {
      version: 3, exportedAt: '2026-12-23T12:00:00.000Z',
      defaultSecurityId: 1, defaultIndicators: [],
      defaults: { commissionPct: 0.03, executionDelaySec: 0, speedMs: 1000 },
      securities: [{
        id: 1, name: 'SBER', exchangeName: 'MOEX', defaultTfId: 10,
        timeframes: [{ id: 10, tf: '5m', sec: 300 }],
        byTf: { '10': buildExportTfData(10, '5m', 300, exportCandles) },
      }],
    };
    const html = buildTrainerExportHtml(data);
    const q = (v: number) => ({ units: Math.floor(v), nano: Math.round((v - Math.floor(v)) * 1e9) });
    const instrument = { uid: '1f99a-bad-uid', figi: 'BBG004730N88', ticker: 'SBER', lot: 10, classCode: 'TQBR', apiTradeAvailableFlag: true };
    const candles = Array.from({ length: 20 }, (_, i) => ({
      time: new Date(Date.UTC(2026, 11, 23, 10, 0) + i * 300000).toISOString(),
      open: q(300 + i), high: q(301 + i), low: q(299 + i), close: q(300.5 + i), volume: 100,
    }));
    let failAll = false;
    const orderIds: string[] = [];
    const prevTimeout = jasmine.DEFAULT_TIMEOUT_INTERVAL;
    jasmine.DEFAULT_TIMEOUT_INTERVAL = 15000;
    const iframe = document.createElement('iframe');
    iframe.style.width = '900px'; iframe.style.height = '600px';
    document.body.appendChild(iframe);
    try {
      await new Promise<void>((resolve, reject) => {
        iframe.onload = () => resolve();
        iframe.onerror = (e) => reject(e);
        iframe.srcdoc = html;
      });
      const win = iframe.contentWindow as any;
      const doc = win.document;
      win.tbankRequest = async (methodPath: string, body: any) => {
        if (methodPath.includes('FindInstrument')) return { instruments: [instrument] };
        if (methodPath.includes('GetInstrumentBy')) return { instrument };
        if (methodPath.includes('GetCandles')) return { candles };
        if (methodPath.includes('GetPortfolio')) return {
          totalAmountPortfolio: q(200000), totalAmountCurrencies: q(200000),
          positions: [],
        };
        if (methodPath.includes('GetWithdrawLimits')) return { money: [{ currency: 'RUB', ...q(200000) }] };
        if (methodPath.includes('GetOperations')) return { operations: [] };
        if (methodPath.includes('PostOrder')) {
          orderIds.push(body.orderId);
          if (failAll || body.instrumentId === instrument.uid) {
            throw new Error('Forbidden: сделки по инструменту uid=' + instrument.uid + ' недоступны');
          }
          return { orderId: body.orderId, executionState: 'EXECUTION_STATE_COMPLETED' };
        }
        return {};
      };
      const st = win.eval('state');
      st.battleToken = 'stub-token';
      st.battleAccountId = 'stub-account';
      st.battleMode = true;
      await win.loadBattleAccountInfo(true);
      await win.loadBattleCandles(true);

      await win.placeBattleOrder('long', 'base');
      expect(orderIds.length).toBe(2);
      expect(orderIds[0]).not.toBe(orderIds[1]);
      expect(st._battleInstrumentIdUsed).toBe(instrument.figi);
      expect(doc.getElementById('battleStatus').textContent).toContain('Заявка T-Bank отправлена');
      // Симуляция не должна портить расчёты боевого счёта фейковым депозитом/сделками.
      expect(st.trades.length).toBe(0);
      expect(win.depositBase()).toBeCloseTo(200000, 1);

      failAll = true;
      await win.placeBattleOrder('long', 'base');
      expect(doc.getElementById('battleStatus').textContent).toContain('Ошибка заявки T-Bank');
      expect(doc.getElementById('battleStatus').textContent).toContain('тесты');
      expect(st.battleInstrumentId).toBeNull();
    } finally {
      iframe.remove();
      jasmine.DEFAULT_TIMEOUT_INTERVAL = prevTimeout;
    }
  }, 20000);
});
