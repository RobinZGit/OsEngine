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
    expect(html).not.toContain('id="widgetCurrent"');
    expect(html).toContain('id="chartPnlOverlay"');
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
    expect(html).toContain("const redrawAll = ()=>{ syncScreenOrientation(); syncCompactTradeLayout(); clampWidgetsToArea(); drawChartAll(); syncPickers(); };");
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
    expect(html).toContain('html:not(.ml-rotated):not(.ml-desktop-portrait) .ml-widget{left:auto !important');
    expect(html).toContain('const startX=localPoint(ev, wrap).x');
    expect(html).toContain('const dx = p.x - chartScrub.lastX;');
    expect(html).toContain('chartGeom.panPx = (Number(chartGeom.panPx)||0) + dy;');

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

  it('steps to previous/next security with wrap-around from the paper widget strips', async () => {
    const mk = (id: number, name: string) => ({
      id, name, exchangeName: 'MOEX', defaultTfId: 10,
      timeframes: [{ id: 10, tf: '5m', sec: 300 }],
      byTf: { '10': buildExportTfData(10, '5m', 300, mkCandles(30, Date.UTC(2026, 0, 1) + id * 86400000, 300000)) },
    });
    const data: TrainerExportData = {
      version: 3, exportedAt: '2026-12-24T12:00:00.000Z',
      defaultSecurityId: 1,
      defaultIndicators: [],
      defaults: { commissionPct: 0.03, executionDelaySec: 0, speedMs: 1000 },
      securities: [mk(1, 'SEC1'), mk(2, 'SEC2'), mk(3, 'SEC3')],
    };
    const html = buildTrainerExportHtml(data);
    expect(html).toContain('class="ml-sec-step ml-sec-step-prev" onclick="stepSecurity(event,-1)" title="Предыдущая бумага">◀<');
    expect(html).toContain('class="ml-sec-step ml-sec-step-next" onclick="stepSecurity(event,1)" title="Следующая бумага">▶<');
    expect(html).toContain('function stepSecurity(ev, dir){');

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
      const doc = win.document;
      const prev = doc.querySelector('.ml-sec-step-prev') as HTMLElement;
      const next = doc.querySelector('.ml-sec-step-next') as HTMLElement;
      const body = doc.querySelector('.ml-paper-body') as HTMLElement;
      const paper = doc.getElementById('widgetPaperValue');
      expect(paper.textContent).toBe('SEC1');
      // Полосы слева и справа от содержимого виджета.
      expect(prev.offsetLeft + prev.offsetWidth).toBeLessThanOrEqual(body.offsetLeft);
      expect(next.offsetLeft).toBeGreaterThanOrEqual(body.offsetLeft + body.offsetWidth);

      // Влево с первой бумаги → последняя.
      prev.click();
      expect(win.eval('state.secId')).toBe(3);
      expect(paper.textContent).toBe('SEC3');
      // Вправо с последней → первая.
      next.click();
      expect(win.eval('state.secId')).toBe(1);
      expect(paper.textContent).toBe('SEC1');
      // Вправо → вторая, влево → первая.
      next.click();
      expect(win.eval('state.secId')).toBe(2);
      expect(paper.textContent).toBe('SEC2');
      prev.click();
      expect(win.eval('state.secId')).toBe(1);
      expect(doc.getElementById('paperPicker').classList.contains('open')).toBeFalse();
    } finally {
      iframe.remove();
      jasmine.DEFAULT_TIMEOUT_INTERVAL = prevTimeout;
    }
  }, 20000);

  it('puts min leverage near the center at the bottom and max leverage on top in side strips', async () => {
    const data: TrainerExportData = {
      version: 3, exportedAt: '2026-12-24T12:00:00.000Z',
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
      const doc = iframe.contentWindow!.document;
      const labels = (id: string) =>
        Array.from(doc.querySelectorAll('#' + id + ' .ml-lev')).map(b => (b.textContent || '').trim());
      // Снизу: продажа слева (минимум у центра), покупка справа (минимум у центра).
      expect(labels('sellLev')).toEqual(['8x', '4x', '2x', '1x', '0.1x']);
      expect(labels('buyLev')).toEqual(['0.1x', '1x', '2x', '4x', '8x']);
      // Сбоку: максимум сверху, минимум снизу.
      expect(labels('sellStripBtns')).toEqual(['8x', '4x', '2x', '1x', '0.1x']);
      expect(labels('buyStripBtns')).toEqual(['8x', '4x', '2x', '1x', '0.1x']);
    } finally {
      iframe.remove();
      jasmine.DEFAULT_TIMEOUT_INTERVAL = prevTimeout;
    }
  }, 20000);

  it('polls battle price every 5 seconds and refreshes finance widgets without touching candles', async () => {
    const data: TrainerExportData = {
      version: 3, exportedAt: '2026-12-24T12:00:00.000Z',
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
    expect(html).toContain('BATTLE_PRICE_POLL_MS = 5000');
    expect(html).toContain('MarketDataService/GetLastPrices');
    expect(html).toContain('renderFinanceWidgets();');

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
      const doc = win.document;
      const st = win.eval('state');
      st.battleMode = true;
      st.battleLastPrice = null;
      st.position = 'long';
      st.entryPrice = 100;
      st.qty = 1;
      st.entryCommission = 0;
      // В боевом режиме финансовые виджеты берут данные реального счёта T-Bank.
      st.battleAccountInfo = {
        accountId: 'acc-1', fetchedAt: Date.now(),
        initialBalance: 1000000, totalPortfolio: 1000050.45, cashRub: 1000000,
        positions: [{
          figi: 'FIGI1', instrumentUid: 'uid-1', ticker: 'SEC1',
          quantity: { units: 1, nano: 0 },
          averagePositionPrice: { units: 100, nano: 0 },
          currentPrice: { units: 150, nano: 500000000 },
          expectedYield: { units: 50, nano: 450000000 },
        }],
        operations: [],
      };
      const candlesBefore = JSON.stringify(win.candles());
      let chartDraws = 0;
      win.drawChartAll = () => { chartDraws++; };
      win.resolveBattleInstrumentId = async () => 'uid-1';
      let requestedMethod = '';
      win.tbankRequest = async (methodPath: string) => {
        requestedMethod = methodPath;
        return { lastPrices: [{ instrumentId: 'uid-1', price: { units: 150, nano: 500000000 } }] };
      };

      const price = await win.loadBattleLastPrice();
      expect(requestedMethod).toContain('GetLastPrices');
      expect(price).toBeCloseTo(150.5, 6);
      expect(win.curPrice()).toBeCloseTo(150.5, 6);
      win.renderFinanceWidgets();

      expect((doc.getElementById('curPnlValue') as HTMLElement).textContent).toBe('+50.45');
      expect((doc.getElementById('gTotal') as HTMLElement).textContent!.replace(/\u00a0/g, ' ')).toContain('1 000 050,45');
      expect((doc.getElementById('gTotalPct') as HTMLElement).textContent).toContain('% годовых');
      expect(JSON.stringify(win.candles())).toBe(candlesBefore);
      expect(chartDraws).toBe(0);
    } finally {
      iframe.remove();
      jasmine.DEFAULT_TIMEOUT_INTERVAL = prevTimeout;
    }
  }, 20000);

  it('shows a pending icon during a battle order and restores buttons when the order is rejected', async () => {
    const data: TrainerExportData = {
      version: 3, exportedAt: '2026-12-24T12:00:00.000Z',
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
      const doc = win.document;
      const st = win.eval('state');
      st.battleMode = true;
      st.battleAccountId = 'acc-1';
      st._battleInstrumentCandidates = [{ uid: 'uid-1', figi: 'FIGI1', lot: 1, apiTradeAvailableFlag: true }];
      win.resolveBattleInstrumentId = async () => 'uid-1';
      let rejectPost: ((e: Error) => void) | null = null;
      win.tbankRequest = (method: string) => {
        if (method.indexOf('PostOrder') >= 0) {
          // Ветка перебирает uid/figi: первый вызов держим в полёте, чтобы увидеть ⏳,
          // последующие отклоняем сразу.
          if (!rejectPost) return new Promise((_resolve, reject) => { rejectPost = reject; });
          return Promise.reject(new Error('Заявка отклонена биржой'));
        }
        return Promise.resolve({ totalAmountPortfolio: { units: 100000, nano: 0 }, totalAmountCurrencies: { units: 100000, nano: 0 } });
      };
      win.render();

      const buyBtn = doc.querySelector('#buyLev .ml-lev') as HTMLElement;
      expect(buyBtn.textContent).toBe('0.1x');
      expect(buyBtn.getAttribute('onclick')).toBe('buy(0.1)');
      buyBtn.click();
      // Даём асинхронной цепочке (инструмент → баланс → PostOrder) дойти до отправки заявки.
      await new Promise(r => setTimeout(r, 0));
      expect(st.battleBusy).toBeTrue();
      expect(rejectPost).toBeTruthy();
      expect(buyBtn.textContent).toBe('⏳');
      expect(buyBtn.classList.contains('ml-lev-busy')).toBeTrue();
      expect(buyBtn.getAttribute('onclick')).toBe('buy(0.1)');

      rejectPost!(new Error('Заявка отклонена биржой'));
      await new Promise(r => setTimeout(r, 10));
      expect(st.battleBusy).toBeFalse();
      expect(st.position).toBe('flat');
      expect(buyBtn.textContent).toBe('0.1x');
      expect(buyBtn.classList.contains('ml-lev-busy')).toBeFalse();
      expect(buyBtn.getAttribute('onclick')).toBe('buy(0.1)');
      expect((doc.getElementById('battleStatus') as HTMLElement).textContent).toContain('отклонена');
    } finally {
      iframe.remove();
      jasmine.DEFAULT_TIMEOUT_INTERVAL = prevTimeout;
    }
  }, 20000);

  it('hides the bottom trade row on small screens by viewport size and gives the space to the chart', async () => {
    const data: TrainerExportData = {
      version: 3, exportedAt: '2026-12-24T12:00:00.000Z',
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
    expect(html).toContain('html.ml-compact-trade .ml-bottom{display:none !important}');
    const prevTimeout = jasmine.DEFAULT_TIMEOUT_INTERVAL;
    jasmine.DEFAULT_TIMEOUT_INTERVAL = 15000;
    const iframe = document.createElement('iframe');
    iframe.style.width = '390px';
    iframe.style.height = '844px';
    document.body.appendChild(iframe);
    try {
      await new Promise<void>((resolve, reject) => {
        iframe.onload = () => resolve();
        iframe.onerror = (e) => reject(e);
        iframe.srcdoc = html;
      });
      const win = iframe.contentWindow as any;
      const doc = win.document;
      expect(doc.documentElement.classList.contains('ml-compact-trade')).toBeTrue();
      expect((doc.getElementById('sellLev') as HTMLElement).offsetHeight).toBe(0);
      expect((doc.getElementById('chartRow') as HTMLElement).offsetHeight).toBeGreaterThan(300);
      // Блок «Старт» и ползунок скорости остаются на месте.
      expect((doc.getElementById('speedBar') as HTMLElement).offsetHeight).toBeGreaterThan(0);
      // Боковые полосы покупки/продажи остаются доступными.
      expect((doc.getElementById('buyStripBtns') as HTMLElement).offsetHeight).toBeGreaterThan(0);

      // Даже самый большой телефон считается небольшим экраном.
      for (const [pw, ph] of [[440, 956], [956, 440], [600, 1000]]) {
        iframe.style.width = pw + 'px';
        iframe.style.height = ph + 'px';
        win.syncCompactTradeLayout();
        expect(doc.documentElement.classList.contains('ml-compact-trade')).toBeTrue();
        expect((doc.getElementById('sellLev') as HTMLElement).offsetHeight).toBe(0);
      }
      // Планшет (768x1024 и крупнее) уже показывает нижний ряд кнопок.
      iframe.style.width = '1024px';
      iframe.style.height = '768px';
      win.syncCompactTradeLayout();
      win.drawChartAll();
      expect(doc.documentElement.classList.contains('ml-compact-trade')).toBeFalse();
      expect((doc.getElementById('sellLev') as HTMLElement).offsetHeight).toBeGreaterThan(0);
    } finally {
      iframe.remove();
      jasmine.DEFAULT_TIMEOUT_INTERVAL = prevTimeout;
    }
  }, 20000);

  it('keeps trade button nodes stable across renders and responds immediately to open/close clicks', async () => {
    const data: TrainerExportData = {
      version: 3, exportedAt: '2026-12-24T12:00:00.000Z',
      defaultSecurityId: 1,
      defaultIndicators: [],
      defaults: { commissionPct: 0.03, executionDelaySec: 30, speedMs: 1000 },
      securities: [{
        id: 1, name: 'SEC1', exchangeName: 'MOEX', defaultTfId: 10,
        timeframes: [{ id: 10, tf: '5m', sec: 300 }],
        byTf: { '10': buildExportTfData(10, '5m', 300, mkCandles(30, Date.UTC(2026, 0, 1), 300000)) },
      }],
    };
    const html = buildTrainerExportHtml(data);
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
      const doc = win.document;
      const st = win.eval('state');
      st.delaySec = 30;

      const buyBtn = doc.querySelector('#buyLev .ml-lev') as HTMLElement;
      const sellBtn = doc.querySelector('#sellLev .ml-lev:last-child') as HTMLElement;
      const stripBuyBtn = doc.querySelector('#buyStripBtns .ml-lev') as HTMLElement;
      expect(buyBtn).toBeTruthy();
      expect(sellBtn).toBeTruthy();
      expect(stripBuyBtn).toBeTruthy();

      // Клик до «Старт» сам запускает воспроизведение и ставит заявку.
      buyBtn.click();
      expect(st.started).toBeTrue();
      expect(st.pending).toBeTruthy();
      expect(st.pending.side).toBe('long');

      // Повторные render() (тик, опрос цены) не пересоздают кнопки — клик не теряется.
      for (let i = 0; i < 6; i++) win.render();
      expect(doc.querySelector('#buyLev .ml-lev')).toBe(buyBtn);
      expect(doc.querySelector('#sellLev .ml-lev:last-child')).toBe(sellBtn);
      expect(doc.querySelector('#buyStripBtns .ml-lev')).toBe(stripBuyBtn);

      // Пока отложенная заявка не исполнена, новый клик заменяет её, а не игнорируется.
      sellBtn.click();
      expect(st.pending.side).toBe('short');
      st.pending.executeAtMs = 0;
      win.maybeExecutePending();
      expect(st.position).toBe('short');

      // При открытой позиции клик по любой кнопке закрывает её сразу, без задержки.
      win.render();
      expect(doc.querySelector('#sellLev .ml-lev:last-child')).toBe(sellBtn);
      expect(sellBtn.getAttribute('onclick')).toBe('closeAllPositions()');
      sellBtn.click();
      expect(st.position).toBe('flat');
      expect(st.pending).toBeNull();
      expect(st.trades.length).toBe(1);

      // Открыть и закрыть на паузе (когда тики не идут) тоже работает сразу.
      sellBtn.click();
      st.pending.executeAtMs = 0;
      win.maybeExecutePending();
      expect(st.position).toBe('short');
      st.playing = false;
      win.render();
      sellBtn.click();
      expect(st.position).toBe('flat');
      expect(st.trades.length).toBe(2);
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
      // На экране 400x800 нижний ряд скрыт компактным режимом; здесь проверяем именно
      // компактный ряд кнопок при отключённом авто-скрытии (compact проверяется отдельным тестом).
      doc.documentElement.classList.remove('ml-compact-trade');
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

  it('scrubs chart by dragging candles before Start is pressed', async () => {
    const candles = mkCandles(60, Date.UTC(2026, 0, 1), 300000);
    const data: TrainerExportData = {
      version: 3, exportedAt: '2026-12-25T12:00:00.000Z',
      defaultSecurityId: 1, defaultIndicators: [],
      defaults: { commissionPct: 0.03, executionDelaySec: 0, speedMs: 1000 },
      securities: [{
        id: 1, name: 'SEC1', exchangeName: 'MOEX', defaultTfId: 10,
        timeframes: [{ id: 10, tf: '5m', sec: 300 }],
        byTf: { '10': buildExportTfData(10, '5m', 300, candles) },
      }],
    };
    const html = buildTrainerExportHtml(data);
    const prevTimeout = jasmine.DEFAULT_TIMEOUT_INTERVAL;
    jasmine.DEFAULT_TIMEOUT_INTERVAL = 15000;
    const iframe = document.createElement('iframe');
    iframe.style.width = '1200px'; iframe.style.height = '800px';
    document.body.appendChild(iframe);
    try {
      await new Promise<void>((resolve, reject) => {
        iframe.onload = () => resolve();
        iframe.onerror = (e) => reject(e);
        iframe.srcdoc = html;
      });
      const win = iframe.contentWindow as any;
      const doc = win.document;
      const st = win.eval('state');
      expect(st.started).toBeFalse();
      expect(st.playing).toBeFalse();
      const initial = st.visibleCount;
      expect(initial).toBeGreaterThan(0);
      expect(initial).toBeLessThan(candles.length);

      const canvas = doc.getElementById('chart') as HTMLCanvasElement;
      const r = canvas.getBoundingClientRect();
      const pxPerBar = (canvas.clientWidth - 74) / win.chartFitCount(canvas.clientWidth);
      const x = r.left + canvas.clientWidth / 2;
      const y = r.top + canvas.clientHeight / 2;
      const fire = (type: string, cx: number) => canvas.dispatchEvent(new win.PointerEvent(type, {
        bubbles: true, pointerId: 1, button: 0, clientX: cx, clientY: y,
      }));

      // Перетаскивание влево перематывает вперёд по свечам уже до нажатия «Старт».
      const left = x - Math.ceil(pxPerBar * 3);
      fire('pointerdown', x);
      fire('pointermove', left);
      fire('pointerup', left);
      expect(st.visibleCount).toBe(initial + 3);
      expect(st.started).toBeFalse();
      expect(st.playing).toBeFalse();

      // Перетаскивание вправо перематывает назад.
      const right = left + Math.ceil(pxPerBar * 2);
      fire('pointerdown', left);
      fire('pointermove', right);
      fire('pointerup', right);
      expect(st.visibleCount).toBe(initial + 1);
    } finally {
      iframe.remove();
      jasmine.DEFAULT_TIMEOUT_INTERVAL = prevTimeout;
    }
  }, 20000);

  it('equalizes buy/sell sound loudness and fades non-working buttons when a position is open', async () => {
    const data: TrainerExportData = {
      version: 3, exportedAt: '2026-12-25T12:00:00.000Z',
      defaultSecurityId: 1, defaultIndicators: [],
      defaults: { commissionPct: 0.03, executionDelaySec: 0, speedMs: 1000 },
      securities: [{
        id: 1, name: 'SEC1', exchangeName: 'MOEX', defaultTfId: 10,
        timeframes: [{ id: 10, tf: '5m', sec: 300 }],
        byTf: { '10': buildExportTfData(10, '5m', 300, mkCandles(30, Date.UTC(2026, 0, 1), 300000)) },
      }],
    };
    const html = buildTrainerExportHtml(data);
    expect(html).toContain('.ml-lev-blocked{opacity:.035!important');
    expect(html).toContain('.ml-lev-close.ml-lev-sell,.ml-lev-close.ml-lev-buy{background:#ffc9d6');
    const prevTimeout = jasmine.DEFAULT_TIMEOUT_INTERVAL;
    jasmine.DEFAULT_TIMEOUT_INTERVAL = 15000;
    const iframe = document.createElement('iframe');
    iframe.style.width = '1024px'; iframe.style.height = '768px';
    document.body.appendChild(iframe);
    try {
      await new Promise<void>((resolve, reject) => {
        iframe.onload = () => resolve();
        iframe.onerror = (e) => reject(e);
        iframe.srcdoc = html;
      });
      const win = iframe.contentWindow as any;
      const doc = win.document;
      const st = win.eval('state');

      // Громкость продажи (520 Гц) и закрытия (660 Гц) компенсируется
      // относительно покупки (880 Гц), чтобы звучали примерно одинаково.
      const peaks: number[] = [];
      win.AudioContext = class {
        currentTime = 0;
        destination = {};
        createOscillator() { return { type: '', frequency: { value: 0 }, connect() {}, start() {}, stop() {}, onended: null }; }
        createGain() { return { gain: { setValueAtTime() {}, exponentialRampToValueAtTime(v: number) { peaks.push(v); } }, connect() {} }; }
        close() {}
      };
      win.playTradeSound('buy');
      win.playTradeSound('sell');
      win.playTradeSound('close');
      expect(peaks[0]).toBeCloseTo(0.07, 4);
      expect(peaks[2]).toBeGreaterThan(peaks[0]);
      expect(peaks[4]).toBeGreaterThan(peaks[0]);
      expect(peaks[4]).toBeLessThan(peaks[2]);

      st.position = 'long'; st.entryPrice = 100; st.entryIdx = 0; st.qty = 1;
      win.render();
      const buy = doc.querySelector('#buyLev .ml-lev') as HTMLButtonElement;
      const sell = doc.querySelector('#sellLev .ml-lev') as HTMLButtonElement;
      // При лонге кнопки покупки закрывают позицию и остаются оранжевыми,
      // а неработающие кнопки продажи становятся очень бледными.
      expect(buy.classList.contains('ml-lev-close')).toBeTrue();
      expect(buy.classList.contains('ml-lev-blocked')).toBeFalse();
      expect(sell.disabled).toBeTrue();
      expect(sell.classList.contains('ml-lev-blocked')).toBeTrue();
      expect(win.getComputedStyle(sell).opacity).toBe('0.035');

      st.position = 'short';
      win.render();
      expect(sell.classList.contains('ml-lev-close')).toBeTrue();
      expect(buy.classList.contains('ml-lev-blocked')).toBeTrue();
    } finally {
      iframe.remove();
      jasmine.DEFAULT_TIMEOUT_INTERVAL = prevTimeout;
    }
  }, 20000);

  it('hides the bottom row on a phone when the browser inflates its viewport', async () => {
    const data: TrainerExportData = {
      version: 3, exportedAt: '2026-12-25T12:00:00.000Z',
      defaultSecurityId: 1, defaultIndicators: [],
      defaults: { commissionPct: 0.03, executionDelaySec: 0, speedMs: 1000 },
      securities: [{
        id: 1, name: 'SEC1', exchangeName: 'MOEX', defaultTfId: 10,
        timeframes: [{ id: 10, tf: '5m', sec: 300 }],
        byTf: { '10': buildExportTfData(10, '5m', 300, mkCandles(30, Date.UTC(2026, 0, 1), 300000)) },
      }],
    };
    const html = buildTrainerExportHtml(data);
    const prevTimeout = jasmine.DEFAULT_TIMEOUT_INTERVAL;
    jasmine.DEFAULT_TIMEOUT_INTERVAL = 15000;
    const iframe = document.createElement('iframe');
    iframe.style.width = '1200px'; iframe.style.height = '900px';
    document.body.appendChild(iframe);
    try {
      await new Promise<void>((resolve, reject) => {
        iframe.onload = () => resolve();
        iframe.onerror = (e) => reject(e);
        iframe.srcdoc = html;
      });
      const win = iframe.contentWindow as any;
      const doc = win.document;
      // Браузер телефона в «версии для ПК» даёт большой layout viewport (980x1400),
      // но физический экран телефона — 412x915, без мыши (pointer: coarse).
      const setDevice = (sw: number, sh: number, coarse: boolean) => {
        Object.defineProperty(win, 'screen', { configurable: true, value: { width: sw, height: sh } });
        win.matchMedia = (q: string) => ({
          matches: q === '(pointer: coarse)' ? coarse : q === '(pointer: fine)' ? !coarse : false,
          addEventListener() {}, removeEventListener() {},
        });
      };
      setDevice(412, 915, true);
      win.syncCompactTradeLayout();
      expect(doc.documentElement.classList.contains('ml-compact-trade')).toBeTrue();
      expect((doc.getElementById('sellLev') as HTMLElement).offsetHeight).toBe(0);
      expect((doc.getElementById('speedBar') as HTMLElement).offsetHeight).toBeGreaterThan(0);

      // Планшет 768x1024 с сенсорным экраном — нижний ряд показываем.
      setDevice(768, 1024, true);
      win.syncCompactTradeLayout();
      expect(doc.documentElement.classList.contains('ml-compact-trade')).toBeFalse();
      expect((doc.getElementById('sellLev') as HTMLElement).offsetHeight).toBeGreaterThan(0);
    } finally {
      iframe.remove();
      jasmine.DEFAULT_TIMEOUT_INTERVAL = prevTimeout;
    }
  }, 20000);

  it('defaults commission to 0.05% when export data has no commission', async () => {
    const data: TrainerExportData = {
      version: 3, exportedAt: '2026-12-25T12:00:00.000Z',
      defaultSecurityId: 1, defaultIndicators: [],
      defaults: { commissionPct: 0, executionDelaySec: 0, speedMs: 1000 },
      securities: [{
        id: 1, name: 'SEC1', exchangeName: 'MOEX', defaultTfId: 10,
        timeframes: [{ id: 10, tf: '5m', sec: 300 }],
        byTf: { '10': buildExportTfData(10, '5m', 300, mkCandles(30, Date.UTC(2026, 0, 1), 300000)) },
      }],
    };
    const html = buildTrainerExportHtml(data);
    const iframe = document.createElement('iframe');
    document.body.appendChild(iframe);
    try {
      await new Promise<void>((resolve, reject) => {
        iframe.onload = () => resolve();
        iframe.onerror = (e) => reject(e);
        iframe.srcdoc = html;
      });
      const win = iframe.contentWindow as any;
      expect(win.eval('state.commissionPct')).toBe(0.05);
      expect(win.commission(100, 10)).toBeCloseTo(0.5, 6);
    } finally {
      iframe.remove();
    }
  });

  function makeSlTpData(overrides: Partial<TrainerExportData['defaults']> = {}): TrainerExportData {
    const candles = Array.from({ length: 60 }, (_, i) => {
      const base = 100 + i * 0.2;
      return {
        dt: new Date(Date.UTC(2026, 0, 1) + i * 300000).toISOString().slice(0, 19).replace('T', ' '),
        open_price: base, high_price: base + 0.3, low_price: base - 0.3, close_price: base, volume: 1000,
      };
    });
    return {
      version: 3, exportedAt: '2026-12-26T10:00:00.000Z',
      defaultSecurityId: 1, defaultIndicators: [],
      defaults: { commissionPct: 0.05, executionDelaySec: 0, speedMs: 1000, ...overrides },
      securities: [{
        id: 1, name: 'SEC1', exchangeName: 'MOEX', defaultTfId: 10,
        timeframes: [{ id: 10, tf: '5m', sec: 300 }],
        byTf: { '10': buildExportTfData(10, '5m', 300, candles) },
      }],
    };
  }

  async function loadExportInIframe(html: string): Promise<{ iframe: HTMLIFrameElement; win: any }> {
    const iframe = document.createElement('iframe');
    iframe.style.width = '900px';
    iframe.style.height = '700px';
    document.body.appendChild(iframe);
    await new Promise<void>((resolve, reject) => {
      iframe.onload = () => resolve();
      iframe.onerror = (e) => reject(e);
      iframe.srcdoc = html;
    });
    return { iframe, win: iframe.contentWindow as any };
  }

  function yForPrice(win: any, price: number): number {
    return win.eval('chartGeom.priceTop + (chartGeom.maxP - ' + price + ')/(chartGeom.maxP - chartGeom.minP)*chartGeom.priceH') as number;
  }

  function dispatchSignalDrag(win: any, kind: 'sl' | 'tp', targetPrice: number): void {
    const canvas = win.document.getElementById('chart') as HTMLCanvasElement;
    const r = canvas.getBoundingClientRect();
    const g = win.eval('chartGeom');
    const startPrice = win.eval('state.' + (kind === 'sl' ? 'stopPrice' : 'takePrice')) as number;
    const x = r.left + g.left + 30;
    const ev = (type: string, price: number) => new win.PointerEvent(type, {
      bubbles: true, cancelable: true, pointerId: 1, button: 0,
      clientX: x, clientY: r.top + yForPrice(win, price),
    });
    canvas.dispatchEvent(ev('pointerdown', startPrice));
    canvas.dispatchEvent(ev('pointermove', targetPrice));
    canvas.dispatchEvent(ev('pointerup', targetPrice));
  }

  // Считаем пиксели точного оттенка заливки зоны по строке (вне меток SL/TP слева),
  // чтобы свечи, сетка и фон сессии не мешали проверке.
  function countZonePixels(win: any, price: number, kind: 'pink' | 'pale' | 'green'): number {
    const canvas = win.document.getElementById('chart') as HTMLCanvasElement;
    const ctx = canvas.getContext('2d')!;
    const dpr = win.devicePixelRatio || 1;
    const y = Math.round(yForPrice(win, price) * dpr);
    const g = win.eval('chartGeom');
    const x0 = Math.round((g.left + 100) * dpr);
    const w = Math.max(1, Math.round((g.cw - 100) * dpr));
    const data = ctx.getImageData(x0, y, w, 1).data;
    // Заливка поверх белого фона и поверх серого фона неторговой сессии (#cfd6df).
    const targets = kind === 'pink' ? [[254, 235, 238], [212, 199, 210]]
      : kind === 'pale' ? [[255, 246, 248], [210, 208, 218]]
      : [[224, 248, 234], [184, 212, 206]];
    let count = 0;
    for (let i = 0; i < data.length; i += 4) {
      if (targets.some(t => Math.abs(data[i] - t[0]) <= 4 && Math.abs(data[i + 1] - t[1]) <= 4 && Math.abs(data[i + 2] - t[2]) <= 4)) count++;
    }
    return count;
  }

  // Пиксели цвета пунктирной линии по заданной цене (вне подписей слева/справа).
  function countLinePixels(win: any, price: number, rgb: [number, number, number]): number {
    const canvas = win.document.getElementById('chart') as HTMLCanvasElement;
    const ctx = canvas.getContext('2d')!;
    const dpr = win.devicePixelRatio || 1;
    const g = win.eval('chartGeom');
    const y = Math.round(yForPrice(win, price) * dpr);
    const x0 = Math.round((g.left + 100) * dpr);
    const w = Math.max(1, Math.round((g.cw - 130) * dpr));
    let count = 0;
    for (let dy = -2; dy <= 2; dy++) {
      const data = ctx.getImageData(x0, y + dy, w, 1).data;
      for (let i = 0; i < data.length; i += 4) {
        if (Math.abs(data[i] - rgb[0]) <= 6 && Math.abs(data[i + 1] - rgb[1]) <= 6 && Math.abs(data[i + 2] - rgb[2]) <= 6) count++;
      }
    }
    return count;
  }

  it('defaults SL to 0.5% and TP to 1% with auto-close enabled', async () => {
    const { iframe, win } = await loadExportInIframe(buildTrainerExportHtml(makeSlTpData()));
    try {
      expect(win.eval('state.signalSlPct')).toBe(0.5);
      expect(win.eval('state.signalTpPct')).toBe(1);
      expect(win.eval('state.signalSlAuto')).toBeTrue();
      expect(win.eval('state.signalTpAuto')).toBeTrue();
      expect((win.document.getElementById('signalSlPctInp') as HTMLInputElement).value).toBe('0.5');
      expect((win.document.getElementById('signalTpPctInp') as HTMLInputElement).value).toBe('1');
    } finally {
      iframe.remove();
    }
  });

  it('draws pink SL loss zone below entry and green TP profit zone above entry for a long', async () => {
    const { iframe, win } = await loadExportInIframe(buildTrainerExportHtml(makeSlTpData()));
    try {
      win.eval('state.visibleCount=30; state.playIndex=30; render(); executeOrder("long","open",curDt(),curPrice(),1); render();');
      const entry = win.eval('state.entryPrice') as number;
      const sl = win.eval('state.stopPrice') as number;
      const tp = win.eval('state.takePrice') as number;
      expect(sl).toBeLessThan(entry);
      expect(tp).toBeGreaterThan(entry);
      expect(win.eval('activeSignalLevels().map(x=>x.kind).join(",")')).toBe('sl,tp');
      expect(countZonePixels(win, (entry + sl) / 2, 'pink')).toBeGreaterThan(20); // розовая зона убытка
      expect(countZonePixels(win, (entry + tp) / 2, 'green')).toBeGreaterThan(20); // зелёная зона прибыли
    } finally {
      iframe.remove();
    }
  });

  it('recolors the zone when dragging SL into the profit area and closes when the line crosses price', async () => {
    const { iframe, win } = await loadExportInIframe(buildTrainerExportHtml(makeSlTpData({ signalTpPct: 20 })));
    try {
      win.eval('state.visibleCount=30; state.playIndex=30; render(); executeOrder("long","open",curDt(),curPrice(),1); state.visibleCount=40; render();');
      const entry = win.eval('state.entryPrice') as number;
      const price = win.eval('curPrice()') as number;
      expect(price).toBeGreaterThan(entry);
      const mid = (entry + price) / 2;
      dispatchSignalDrag(win, 'sl', mid);
      expect(win.eval('state.position')).toBe('long');
      expect(win.eval('state.stopPrice')).toBeCloseTo(mid, 0);
      expect(countZonePixels(win, (entry + mid) / 2, 'green')).toBeGreaterThan(20); // SL зашёл в прибыль — зона перекрасилась в зелёный
      dispatchSignalDrag(win, 'sl', price + 0.3); // пересекло линию цены
      expect(win.eval('state.position')).toBe('flat');
      expect(win.eval('state.trades.length')).toBe(1);
    } finally {
      iframe.remove();
    }
  });

  it('resets SL/TP percent to defaults on position close and next open (manual drag only changes current position %)', async () => {
    const { iframe, win } = await loadExportInIframe(buildTrainerExportHtml(makeSlTpData()));
    try {
      win.eval('state.visibleCount=30; state.playIndex=30; render(); executeOrder("long","open",curDt(),curPrice(),8); state.visibleCount=40; render();');
      const price = win.eval('curPrice()') as number;
      dispatchSignalDrag(win, 'sl', price + 0.3); // close by SL after manual drag
      expect(win.eval('state.position')).toBe('flat');
      // after close percent resets to settings defaults (0.5/1)
      expect(win.eval('state.signalSlPct')).toBe(0.5);
      expect(win.eval('state.signalTpPct')).toBe(1);
      win.eval('executeOrder("long","open",curDt(),curPrice(),8);');
      const entry = win.eval('state.entryPrice') as number;
      const sl = win.eval('state.stopPrice') as number;
      expect(win.eval('state.stopPriceManual')).toBeFalse();
      expect(win.eval('state.signalSlPct')).toBe(0.5);
      expect(sl).toBeLessThan(entry);
      expect((entry - sl) / entry * 100).toBeCloseTo(0.5, 0);
    } finally {
      iframe.remove();
    }
  });

  it('recolors the TP zone into the loss area and triggers when TP crosses price', async () => {
    const { iframe, win } = await loadExportInIframe(buildTrainerExportHtml(makeSlTpData({ signalSlPct: 20 })));
    try {
      win.eval('state.visibleCount=30; state.playIndex=30; render(); executeOrder("short","open",curDt(),curPrice(),1); state.visibleCount=40; render();');
      const entry = win.eval('state.entryPrice') as number;
      const price = win.eval('curPrice()') as number;
      expect(price).toBeGreaterThan(entry); // шорт в убытке
      const mid = (entry + price) / 2;
      dispatchSignalDrag(win, 'tp', mid); // TP выше входа, но ниже цены — в зоне убытка
      expect(win.eval('state.position')).toBe('short');
      expect(countZonePixels(win, (entry + mid) / 2, 'pink')).toBeGreaterThan(20);
      dispatchSignalDrag(win, 'tp', price + 0.3); // пересекло линию цены
      expect(win.eval('state.position')).toBe('flat');
      expect(win.eval('state.trades.length')).toBe(1);
    } finally {
      iframe.remove();
    }
  });

  it('enables SL trail by default and keeps TP trail disabled (no TP trail UI)', async () => {
    const { iframe, win } = await loadExportInIframe(buildTrainerExportHtml(makeSlTpData()));
    try {
      expect(win.eval('state.signalSlTrail')).toBeTrue();
      expect(win.eval('state.signalTpTrail')).toBeFalse();
      expect((win.document.getElementById('signalSlTrailCheck') as HTMLElement).textContent).toBe('☑');
      expect(win.document.getElementById('signalTpTrailBtn')).toBeNull();
      win.eval("toggleSignalTrail('sl')");
      expect(win.eval('state.signalSlTrail')).toBeFalse();
      expect((win.document.getElementById('signalSlTrailCheck') as HTMLElement).textContent).toBe('☐');
      win.eval("toggleSignalTrail('tp')");
      expect(win.eval('state.signalTpTrail')).toBeFalse();
    } finally {
      iframe.remove();
    }
  });

  it('shows Trail checkbox on SL label only: tap toggles SL trail, dragging label moves line (TP has no trail)', async () => {
    const { iframe, win } = await loadExportInIframe(buildTrainerExportHtml(makeSlTpData()));
    try {
      win.eval('state.visibleCount=30; state.playIndex=30; render(); executeOrder("long","open",curDt(),curPrice(),1); render();');
      const canvas = win.document.getElementById('chart') as HTMLCanvasElement;
      const r = canvas.getBoundingClientRect();
      const ev = (type: string, x: number, y: number) => new win.PointerEvent(type, {
        bubbles: true, cancelable: true, pointerId: 1, button: 0, clientX: r.left + x, clientY: r.top + y,
      });

      const tpCb = win.eval('signalLabelBoxes.tp.checkBox');
      expect(tpCb).toBeNull();
      expect(win.eval('state.signalTpTrail')).toBeFalse();

      const cb = win.eval('signalLabelBoxes.sl.checkBox');
      const slBefore = win.eval('state.stopPrice') as number;
      const tpBefore = win.eval('state.takePrice') as number;
      const cx = cb.x + cb.w / 2;
      const cy = cb.y + cb.h / 2;
      canvas.dispatchEvent(ev('pointerdown', cx, cy));
      canvas.dispatchEvent(ev('pointerup', cx, cy));
      expect(win.eval('state.signalSlTrail')).toBeFalse();
      expect(win.eval('state.stopPrice')).toBe(slBefore);
      expect(win.eval('state.takePrice')).toBe(tpBefore);

      // Перетаскивание за длинную часть метки (цена) двигает линию SL.
      const b = win.eval('signalLabelBoxes.sl');
      const slBefore2 = win.eval('state.stopPrice') as number;
      const x = b.x + 2, y = b.y + b.h / 2;
      canvas.dispatchEvent(ev('pointerdown', x, y));
      canvas.dispatchEvent(ev('pointermove', x, y - 25));
      canvas.dispatchEvent(ev('pointerup', x, y - 25));
      expect(win.eval('state.stopPrice')).toBeGreaterThan(slBefore2);
    } finally {
      iframe.remove();
    }
  });

  it('trails SL when scrubbing the chart forward in trainer mode (not only during playback)', async () => {
    const { iframe, win } = await loadExportInIframe(buildTrainerExportHtml(makeSlTpData({ signalSlPct: 1, signalTpPct: 20 })));
    try {
      win.eval('state.visibleCount=30; state.playIndex=30; state.signalSlPct=1; state.signalTpPct=20; state.signalSlPctSetting=1; state.signalTpPctSetting=20; render(); executeOrder("long","open",curDt(),curPrice(),1);');
      const sl0 = win.eval('state.stopPrice') as number;
      const canvas = win.document.getElementById('chart') as HTMLCanvasElement;
      const r = canvas.getBoundingClientRect();
      const g = win.eval('chartGeom');
      const x = r.left + g.left + 40;
      const y = r.top + g.priceTop + 5;
      const ev = (type: string, clientX: number) => new win.PointerEvent(type, {
        bubbles: true, cancelable: true, pointerId: 1, button: 0, clientX, clientY: y,
      });
      canvas.dispatchEvent(ev('pointerdown', x));
      canvas.dispatchEvent(ev('pointermove', x - 60));
      canvas.dispatchEvent(ev('pointerup', x - 60));
      expect(win.eval('state.position')).toBe('long');
      expect(win.eval('curPrice()')).toBeGreaterThan(win.eval('state.entryPrice'));
      expect(win.eval('state.stopPrice')).toBeGreaterThan(sl0);
    } finally {
      iframe.remove();
    }
  });

  it('trails SL forward with price but never trails TP (TP stays fixed by %), and SL stops when trail is off', async () => {
    const { iframe, win } = await loadExportInIframe(buildTrainerExportHtml(makeSlTpData({ signalSlPct: 1, signalTpPct: 3 })));
    try {
      win.eval('state.visibleCount=30; state.playIndex=30; state.signalSlPct=1; state.signalTpPct=3; state.signalSlPctSetting=1; state.signalTpPctSetting=3; render(); executeOrder("long","open",curDt(),curPrice(),1);');
      const entry = win.eval('state.entryPrice') as number;
      const sl0 = win.eval('state.stopPrice') as number;
      const tp0 = win.eval('state.takePrice') as number;
      const c = (win.eval('state.commissionPct') as number) / 100;
      const expected = (p: number, pct: number) => p * (pct / 100 + 1 + c) / (1 - c);

      win.eval('state.playing=true; tick(); tick(); tick();');
      const up = win.eval('curPrice()') as number;
      expect(up).toBeGreaterThan(entry);
      expect(win.eval('state.stopPrice')).toBeCloseTo(expected(up, -1), 6);
      expect(win.eval('state.takePrice')).toBeCloseTo(tp0, 6); // TP not trailed
      expect(win.eval('state.stopPrice')).toBeGreaterThan(sl0);
      const slHigh = win.eval('state.stopPrice') as number;
      const tpFixed = win.eval('state.takePrice') as number;

      win.trailSignalLevels(entry); // price moved back - levels must not roll back
      expect(win.eval('state.stopPrice')).toBe(slHigh);
      expect(win.eval('state.takePrice')).toBe(tpFixed);

      win.eval("toggleSignalTrail('sl')");
      win.trailSignalLevels(up + 2);
      expect(win.eval('state.stopPrice')).toBe(slHigh);
      expect(win.eval('state.takePrice')).toBe(tpFixed);
    } finally {
      iframe.remove();
    }
  });

  it('trails SL/TP on each battle last price poll without rolling back on account sync', async () => {
    const { iframe, win } = await loadExportInIframe(buildTrainerExportHtml(makeSlTpData()));
    try {
      const st = win.eval('state');
      st.battleMode = true;
      st.battleLastPrice = null;
      st.position = 'long';
      st.entryPrice = 100;
      st.qty = 1;
      st.entryCommission = 0;
      win.syncSignalLevels();
      const sl0 = st.stopPrice as number;
      const tp0 = st.takePrice as number;
      const candlesBefore = JSON.stringify(win.candles());

      let last = 120;
      win.resolveBattleInstrumentId = async () => 'uid-1';
      win.tbankRequest = async () => ({ lastPrices: [{ instrumentId: 'uid-1', price: { units: last, nano: 0 } }] });
      await win.loadBattleLastPrice();
      expect(st.stopPrice).toBeGreaterThan(sl0);
      expect(st.takePrice).toBeCloseTo(tp0, 6); // TP trail disabled: TP stays fixed
      expect(JSON.stringify(win.candles())).toBe(candlesBefore);
      const slHigh = st.stopPrice as number;
      const tpFixed = st.takePrice as number;

      last = 105; // откат цены и периодический пересчёт от счёта не сдвигают стоп назад
      await win.loadBattleLastPrice();
      win.syncSignalLevels();
      expect(st.stopPrice).toBe(slHigh);
      expect(st.takePrice).toBeCloseTo(tpFixed, 6);
    } finally {
      iframe.remove();
    }
  });

  it('starts the green zone only above the double-commission breakeven for both long and short', async () => {
    for (const side of ['long', 'short'] as const) {
      const { iframe, win } = await loadExportInIframe(buildTrainerExportHtml(makeSlTpData({ commissionPct: 0.5, signalSlPct: 2 })));
      try {
        win.eval(`state.visibleCount=30; state.playIndex=30; render(); executeOrder("${side}","open",curDt(),curPrice(),1); state.visibleCount=60; state.playIndex=60; render();`);
        const entry = win.eval('state.entryPrice') as number;
        const be = win.eval('signalBreakevenPrice()') as number;
        const c = 0.005;
        expect(be).toBeCloseTo(side === 'long' ? entry * (1 + c) / (1 - c) : entry * (1 - c) / (1 + c), 6);
        const sl = win.eval('state.stopPrice') as number;
        const tp = win.eval('state.takePrice') as number;
        // Коридор комиссии (вход ↔ безубыток) — более бледный розовый;
        // реальный убыток (вход ↔ SL) — обычный розовый; выше безубытка — зелёный.
        expect(countZonePixels(win, (entry + be) / 2, 'pale')).toBeGreaterThan(20);
        expect(countZonePixels(win, (entry + sl) / 2, 'pink')).toBeGreaterThan(20);
        expect(countZonePixels(win, side === 'long' ? (be + tp) / 2 : (tp + be) / 2, 'green')).toBeGreaterThan(20);
      } finally {
        iframe.remove();
      }
    }
  });

  it('deducts both buy and sell commissions in trainer financial result (long and short)', async () => {
    for (const side of ['long', 'short'] as const) {
      const { iframe, win } = await loadExportInIframe(buildTrainerExportHtml(makeSlTpData({ commissionPct: 0.5 })));
      try {
        win.eval(`state.visibleCount=30; state.playIndex=30; render(); executeOrder("${side}","open",curDt(),curPrice(),1);`);
        const entry = win.eval('state.entryPrice') as number;
        const qty = win.eval('state.qty') as number;
        const entryComm = win.eval('state.entryCommission') as number;
        const c = 0.005;
        expect(entryComm).toBeCloseTo(entry * qty * c, 6);

        // Цена безубытка с двойной комиссией даёт нулевой финрез при закрытии 1 штуки
        const be = win.eval('signalBreakevenPrice()') as number;
        expect(be).toBeCloseTo(side === 'long' ? entry * (1 + c) / (1 - c) : entry * (1 - c) / (1 + c), 6);
        win.candles()[29][4] = be;
        expect(win.unrealizedMoney()).toBeCloseTo(0, 6);

        const exitPrice = side === 'long' ? entry * 1.02 : entry * 0.98;
        const gross = (exitPrice - entry) * (side === 'long' ? 1 : -1) * qty;
        const expectedNet = gross - entryComm - exitPrice * qty * c;
        win.candles()[29][4] = exitPrice;
        win.render();
        expect(win.unrealizedMoney()).toBeCloseTo(expectedNet, 5);
        expect(win.document.getElementById('curPnlValue')!.textContent).toBe(win.fmtMoney(expectedNet));
        win.executeOrder(side, 'close', '2026-01-01 02:30:00', exitPrice, 1);
        expect(win.eval('state.trades[0].pnlMoney')).toBeCloseTo(expectedNet, 5);
      } finally {
        iframe.remove();
      }
    }
  });

  it('shows the double-commission pale band and entry/breakeven dashed lines even without SL/TP', async () => {
    for (const side of ['long', 'short'] as const) {
      const { iframe, win } = await loadExportInIframe(buildTrainerExportHtml(makeSlTpData({
        commissionPct: 0.5, signalSlAuto: false, signalTpAuto: false,
      })));
      try {
        win.eval(`state.visibleCount=30; state.playIndex=30; render(); executeOrder("${side}","open",curDt(),curPrice(),1); state.visibleCount=60; state.playIndex=60; render();`);
        expect(win.eval('activeSignalLevels().length')).toBe(0);
        const entry = win.eval('state.entryPrice') as number;
        const be = win.eval('signalBreakevenPrice()') as number;
        const c = 0.005;
        expect(be).toBeCloseTo(side === 'long' ? entry * (1 + c) / (1 - c) : entry * (1 - c) / (1 + c), 6);
        // Коридор вход ↔ безубыток = двойная комиссия, рисуется без линий SL/TP
        expect(countZonePixels(win, (entry + be) / 2, 'pale')).toBeGreaterThan(20);
        // Жирная синяя пунктирная линия входа и тонкая оранжевая линия безубытка
        expect(countLinePixels(win, entry, [29, 78, 216])).toBeGreaterThan(10);
        expect(countLinePixels(win, be, [217, 119, 6])).toBeGreaterThan(5);
      } finally {
        iframe.remove();
      }
    }
  });

  it('allows desktop portrait without rotation, hiding side strips and keeping the bottom panel', async () => {
    const html = buildTrainerExportHtml(makeSlTpData());
    expect(html).toContain('html.ml-desktop-portrait .ml-side-strip{display:none !important}');
    expect(html).toContain('var desktopPortrait=h>w&&!compact&&Math.min(w,h)>=1000;');
    const iframe = document.createElement('iframe');
    iframe.style.width = '1200px';
    iframe.style.height = '1600px';
    document.body.appendChild(iframe);
    try {
      await new Promise<void>((resolve, reject) => {
        iframe.onload = () => resolve();
        iframe.onerror = (e) => reject(e);
        iframe.srcdoc = html;
      });
      const win = iframe.contentWindow as any;
      const doc = win.document;
      expect(win.innerWidth).toBeLessThan(win.innerHeight);
      expect(doc.documentElement.classList.contains('ml-desktop-portrait')).toBeTrue();
      expect(doc.documentElement.classList.contains('ml-rotated')).toBeFalse();
      expect(doc.documentElement.classList.contains('ml-compact-trade')).toBeFalse();
      expect(win.getComputedStyle(doc.getElementById('sellStrip')).display).toBe('none');
      expect(win.getComputedStyle(doc.getElementById('buyStrip')).display).toBe('none');
      expect(win.getComputedStyle(doc.querySelector('.ml-bottom')).display).toBe('grid');
      const chartRow = doc.getElementById('chartRow') as HTMLElement;
      const splitWrap = doc.getElementById('splitWrap') as HTMLElement;
      expect(splitWrap.offsetWidth).toBe(chartRow.clientWidth);

      // Узкий портрет (телефон/маленькое окно) по-прежнему поворачивается на 90°.
      iframe.style.width = '400px';
      iframe.style.height = '800px';
      win.dispatchEvent(new Event('resize'));
      expect(doc.documentElement.classList.contains('ml-rotated')).toBeTrue();
      expect(doc.documentElement.classList.contains('ml-desktop-portrait')).toBeFalse();
    } finally {
      iframe.remove();
    }
  }, 20000);

  it('zooms chart with pinch and mouse wheel, and resets zoom on double click', async () => {
    const { iframe, win } = await loadExportInIframe(buildTrainerExportHtml(makeSlTpData()));
    try {
      const canvas = win.document.getElementById('chart') as HTMLCanvasElement;
      const r = canvas.getBoundingClientRect();
      const cx = r.left + canvas.clientWidth / 2;
      const cy = r.top + canvas.clientHeight / 2;
      const firePinch = (type: string, id: number, dx: number) => canvas.dispatchEvent(new win.PointerEvent(type, {
        bubbles: true, cancelable: true, pointerId: id, button: 0, clientX: cx + dx, clientY: cy,
      }));
      const fit0 = win.chartFitCount(canvas.clientWidth);
      expect(win.eval('chartGeom.zoom')).toBe(1);

      // Разводим пальцы: масштаб увеличивается, свечей в той же ширине помещается меньше.
      firePinch('pointerdown', 11, -40);
      firePinch('pointerdown', 12, 40);
      firePinch('pointermove', 11, -100);
      firePinch('pointermove', 12, 100);
      firePinch('pointerup', 11, -100);
      firePinch('pointerup', 12, 100);
      expect(win.eval('chartGeom.zoom')).toBeGreaterThan(1.5);
      expect(win.chartFitCount(canvas.clientWidth)).toBeLessThan(fit0);

      // Сводим пальцы: масштаб уменьшается.
      firePinch('pointerdown', 13, -100);
      firePinch('pointerdown', 14, 100);
      firePinch('pointermove', 13, -20);
      firePinch('pointermove', 14, 20);
      firePinch('pointerup', 13, -20);
      firePinch('pointerup', 14, 20);
      const zOut = win.eval('chartGeom.zoom') as number;
      expect(zOut).toBeLessThan(1);
      expect(win.chartFitCount(canvas.clientWidth)).toBeGreaterThan(fit0);

      // Колесо мыши: вверх приближает, вниз отдаляет.
      canvas.dispatchEvent(new win.WheelEvent('wheel', { bubbles: true, cancelable: true, deltaY: -200 }));
      expect(win.eval('chartGeom.zoom')).toBeGreaterThan(zOut);
      canvas.dispatchEvent(new win.WheelEvent('wheel', { bubbles: true, cancelable: true, deltaY: 400 }));
      expect(win.eval('chartGeom.zoom')).toBeLessThan(zOut + 0.01);

      canvas.dispatchEvent(new win.MouseEvent('dblclick', { bubbles: true }));
      expect(win.eval('chartGeom.zoom')).toBe(1);
    } finally {
      iframe.remove();
    }
  });

  it('0.1x leverage uses 10% of deposit for both long and short in simulator', async () => {
    const { iframe, win } = await loadExportInIframe(buildTrainerExportHtml(makeSlTpData()));
    try {
      win.eval('state.visibleCount=30; state.playIndex=30; render();');
      const price = win.eval('curPrice()') as number;
      const expected = Math.floor((1000000 * 0.1) / price);
      expect(win.eval('leveragedFraction(0.1)')).toBe(0.1);
      expect(win.eval('leverageTitle(0.1)')).toContain('10%');

      win.executeOrder('long', 'open', win.curDt(), price, 0.1);
      expect(win.eval('state.position')).toBe('long');
      expect(win.eval('state.qty')).toBe(expected);
      win.executeOrder('short', 'close', win.curDt(), price, 1);

      win.scheduleOrder('short', 'open', 0.1);
      expect(win.eval('state.position')).toBe('short');
      expect(win.eval('state.qty')).toBe(expected);
      win.executeOrder('long', 'close', win.curDt(), price, 1);

      // Отложенная заявка не должна превращать 'base' / 0.1x в 100% депозита.
      win.eval('state.delaySec=2;');
      (win as any).buy(0.1);
      expect(win.eval('state.pending.leverage')).toBe(0.1);
      (win as any).buy('base');
      expect(win.eval('state.pending.leverage')).toBe('base');
    } finally {
      iframe.remove();
    }
  });

  it('0.1x leverage sends 10% of battle cash for both long and short', async () => {
    const q = (v: number) => ({ units: Math.floor(v), nano: Math.round((v - Math.floor(v)) * 1e9) });
    const instrument = { uid: 'alrs-uid', figi: 'ALRSFIGI', ticker: 'ALRS', lot: 10, classCode: 'TQBR', apiTradeAvailableFlag: true };
    const candles = Array.from({ length: 10 }, (_, i) => ({
      time: new Date(Date.UTC(2026, 11, 23, 10, 0) + i * 300000).toISOString(),
      open: q(100), high: q(101), low: q(99), close: q(100), volume: 100,
    }));
    const orders: any[] = [];
    const { iframe, win } = await loadExportInIframe(buildTrainerExportHtml(makeSlTpData()));
    try {
      win.tbankRequest = async (methodPath: string, body?: any) => {
        if (methodPath.includes('FindInstrument')) return { instruments: [instrument] };
        if (methodPath.includes('GetInstrumentBy')) return { instrument };
        if (methodPath.includes('GetCandles')) return { candles };
        if (methodPath.includes('GetPortfolio')) return {
          totalAmountPortfolio: q(200000), totalAmountCurrencies: q(84500),
          positions: [],
        };
        if (methodPath.includes('GetWithdrawLimits')) return { money: [{ currency: 'RUB', ...q(84500) }] };
        if (methodPath.includes('GetLastPrices')) return { lastPrices: [{ instrumentId: instrument.uid, price: q(100) }] };
        if (methodPath.includes('PostOrder')) { orders.push(body); return { orderId: 'ok-' + orders.length }; }
        return {};
      };
      const st = win.eval('state');
      st.battleToken = 'stub';
      st.battleAccountId = 'acc-1';
      st.battleMode = true;
      st.secId = 1;
      await win.loadBattleAccountInfo(true);
      await win.loadBattleCandles(true);
      await win.loadBattleLastPrice();

      const expectedLots = Math.floor(Math.floor(84500 * 0.1 / 100) / 10);
      expect(expectedLots).toBe(8);
      await win.placeBattleOrder('long', 0.1);
      expect(orders[0].direction).toBe('ORDER_DIRECTION_BUY');
      expect(Number(orders[0].quantity)).toBe(expectedLots);

      // После подтверждения позиции счётом снова открываем в другую сторону.
      st.position = 'flat';
      await win.placeBattleOrder('short', 0.1);
      expect(orders[1].direction).toBe('ORDER_DIRECTION_SELL');
      expect(Number(orders[1].quantity)).toBe(expectedLots);
    } finally {
      iframe.remove();
    }
  });

  it('picks up existing battle position on security change, blocks opening and closes no more than accepted lots', async () => {
    const q = (v: number) => ({ units: Math.floor(v), nano: Math.round((v - Math.floor(v)) * 1e9) });
    const inst1 = { uid: 'sec1-uid', figi: 'SEC1FIGI', ticker: 'SEC1', lot: 1, classCode: 'TQBR', apiTradeAvailableFlag: true };
    const inst2 = { uid: 'sec2-uid', figi: 'SEC2FIGI', ticker: 'SEC2', lot: 2, classCode: 'TQBR', apiTradeAvailableFlag: true };
    const candles = Array.from({ length: 10 }, (_, i) => ({
      time: new Date(Date.UTC(2026, 11, 23, 10, 0) + i * 300000).toISOString(),
      open: q(100), high: q(101), low: q(99), close: q(100), volume: 100,
    }));
    const orders: any[] = [];
    const data = makeSlTpData();
    data.securities.push({
      id: 2, name: 'SEC2', exchangeName: 'MOEX', defaultTfId: 10,
      timeframes: [{ id: 10, tf: '5m', sec: 300 }],
      byTf: data.securities[0].byTf,
    });
    const { iframe, win } = await loadExportInIframe(buildTrainerExportHtml(data));
    try {
      win.tbankRequest = async (methodPath: string, body: any) => {
        if (methodPath.includes('FindInstrument')) {
          return { instruments: [String(body?.query || '').toUpperCase() === 'SEC2' ? inst2 : inst1] };
        }
        if (methodPath.includes('GetInstrumentBy')) {
          return { instrument: String(body?.id || '') === inst2.uid ? inst2 : inst1 };
        }
        if (methodPath.includes('GetCandles')) return { candles };
        if (methodPath.includes('GetPortfolio')) return {
          totalAmountPortfolio: q(200000), totalAmountCurrencies: q(100000),
          positions: [{
            figi: inst2.figi, instrumentUid: inst2.uid, ticker: 'SEC2',
            quantity: '12', averagePositionPrice: q(100), currentPrice: q(112), expectedYield: q(144),
          }],
        };
        if (methodPath.includes('GetWithdrawLimits')) return { money: [{ currency: 'RUB', ...q(100000) }] };
        if (methodPath.includes('GetLastPrices')) return { lastPrices: [{ instrumentId: inst2.uid, price: q(112) }] };
        if (methodPath.includes('PostOrder')) { orders.push(body); return { orderId: 'ok-' + orders.length }; }
        return {};
      };
      const st = win.eval('state');
      const doc = win.document;
      st.battleToken = 'stub';
      st.battleAccountId = 'acc-1';
      st.battleMode = true;
      st.secId = 1;
      await win.loadBattleAccountInfo(true);
      expect(st.position).toBe('flat');

      await win.changeSec(2);
      expect(st.position).toBe('long');
      expect(st.qty).toBe(12);
      expect(st.battleQtyLots).toBe(12);
      expect(st.entryPrice).toBe(100);
      expect(win.unrealizedMoney()).toBe(144);
      expect((doc.getElementById('curPnlValue') as HTMLElement).textContent).toContain('+144.00');
      const buyBtns = Array.from(doc.querySelectorAll('#buyLev .ml-lev')) as HTMLButtonElement[];
      expect(buyBtns.length).toBeGreaterThan(0);
      expect(buyBtns.every(b => b.getAttribute('onclick') === 'closeAllPositions()')).toBeTrue();
      const sellBtns = Array.from(doc.querySelectorAll('#sellLev .ml-lev')) as HTMLButtonElement[];
      expect(sellBtns.every(b => b.disabled)).toBeTrue();

      // Докупка 7 лотов вне тренажёра не должна закрываться им: закрываем только принятые 5 лотов.
      const key = win.eval('battleInstrumentKey()') as string;
      win.eval('state._battleAcceptedQty[' + JSON.stringify(key) + '].lots = 5; window.syncBattleStateFromAccount(); render();');
      expect(st.qty).toBe(5);
      // closeAllPositions() вызывает placeBattleOrder('long'|'short', 'base') для закрытия.
      await win.placeBattleOrder('long', 'base');
      expect(orders.length).toBe(1);
      expect(orders[0].direction).toBe('ORDER_DIRECTION_SELL');
      expect(Number(orders[0].quantity)).toBe(5);
    } finally {
      iframe.remove();
    }
  });

  it('shows current position PnL on the chart area (scaled up to 2x) and hides it when flat', async () => {
    const { iframe, win } = await loadExportInIframe(
      buildTrainerExportHtml(makeSlTpData({ commissionPct: 0.5, signalSlAuto: false, signalTpAuto: false }))
    );
    try {
      const doc = win.document;
      const overlay = doc.getElementById('chartPnlOverlay') as HTMLElement;
      const main = doc.getElementById('curPnlValue') as HTMLElement;
      const pct = doc.getElementById('chartPnlPct') as HTMLElement;
      const hold = doc.getElementById('chartPnlHold') as HTMLElement;
      const comm = doc.getElementById('chartPnlComm') as HTMLElement;
      const annual = doc.getElementById('annualWidget') as HTMLElement;

      expect(doc.getElementById('widgetCurrent')).toBeNull();
      expect(overlay.classList.contains('open')).toBeFalse();
      expect(main.textContent).toBe('—');
      expect(pct.textContent).toBe('');
      expect(hold.textContent).toBe('');
      expect(comm.textContent).toBe('');

      win.eval('state.nominalDeposit=1000; state.visibleCount=30; state.playIndex=30; render(); executeOrder("long","open",curDt(),curPrice(),1); render();');
      expect(overlay.classList.contains('open')).toBeTrue();
      const baseFont = win.chartPnlBaseFont() as number;
      const fontAtOpen = parseFloat(main.style.fontSize);
      expect(fontAtOpen).toBeGreaterThanOrEqual(baseFont);
      expect(fontAtOpen).toBeLessThanOrEqual(baseFont * 2);
      expect(main.textContent).toBe(win.fmtMoney(win.unrealizedMoney()));
      expect(main.className).toContain('ml-chart-pnl-main');
      expect(pct.textContent).toBe(win.fmtPct(win.unrealizedPct()) + ' депозита');
      expect(hold.textContent).toContain('Удерж.:');
      expect(comm.textContent).toContain('Комиссия:');
      expect(annual.className).toMatch(/ml-widget-value (pos-soft|neg-soft|flat)/);
      expect(annual.style.fontSize).toBe('');

      // Рост |финреза| увеличивает шрифт, но не более чем в 2 раза от базового.
      win.eval('candles()[29][4]=120; render();');
      const fontAfterGain = parseFloat(main.style.fontSize);
      expect(fontAfterGain).toBeGreaterThan(fontAtOpen);
      expect(fontAfterGain).toBeLessThanOrEqual(baseFont * 2);
      expect(main.className).toContain('pos');
      win.eval('candles()[29][4]=500; render();');
      expect(parseFloat(main.style.fontSize)).toBe(baseFont * 2);

      // Время удержания меняется по мере движения по свечам.
      const holdBefore = hold.textContent;
      win.eval('state.visibleCount=40; state.playIndex=40; render();');
      expect(hold.textContent).not.toBe(holdBefore);

      // После закрытия оверлей пропадает, остаётся только общий % годовых.
      win.eval('executeOrder("long","close",curDt(),curPrice(),1); render();');
      expect(overlay.classList.contains('open')).toBeFalse();
      expect(main.textContent).toBe('—');
      expect(pct.textContent).toBe('');
      expect(hold.textContent).toBe('');
      expect(comm.textContent).toBe('');
      expect(annual.textContent).not.toBe('—');
    } finally {
      iframe.remove();
    }
  });

  it('offers "… Добавить бумагу" as the last row of the security picker with a ticker form', async () => {
    const html = buildTrainerExportHtml(makeSlTpData());
    expect(html).toContain('… Добавить бумагу');
    expect(html).toContain('id="addSecBackdrop"');
    expect(html).toContain('id="addSecCodeInp"');
    expect(html).toContain('function searchAddSecurity()');
    expect(html).toContain('function loadAddedSecurity(cand)');
    expect(html).toContain('https://iss.moex.com/iss/securities.json?q=');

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
      (doc.getElementById('widgetPaper') as HTMLElement).click();
      const picker = doc.getElementById('paperPicker');
      expect(picker.classList.contains('open')).toBeTrue();
      const rows = Array.from(picker.querySelectorAll('button')) as HTMLButtonElement[];
      expect(rows[rows.length - 1].textContent).toBe('… Добавить бумагу');
      expect(rows[rows.length - 1].classList.contains('ml-picker-add')).toBeTrue();

      rows[rows.length - 1].click();
      expect(doc.getElementById('addSecBackdrop').classList.contains('open')).toBeTrue();
      expect(picker.classList.contains('open')).toBeFalse();
      win.fetch = async () => { throw new Error('network unavailable'); };
      (doc.getElementById('addSecCodeInp') as HTMLInputElement).value = 'SBER';
      (doc.getElementById('addSecSearchBtn') as HTMLElement).click();
      for (let i = 0; i < 40 && !String((doc.getElementById('addSecStatus') as HTMLElement).textContent).includes('iss.moex.com'); i++) {
        await new Promise(r => setTimeout(r, 10));
      }
      // Без доступа к MOEX показываем понятную ошибку, экспорт не ломается.
      expect((doc.getElementById('addSecStatus') as HTMLElement).textContent).toContain('iss.moex.com');
      win.closeAddSecurityForm();
      expect(doc.getElementById('addSecBackdrop').classList.contains('open')).toBeFalse();
    } finally {
      iframe.remove();
    }
  }, 20000);

  it('finds a ticker on MOEX, loads candles up to now and trades the added security like a built-in one', async () => {
    const base = makeSlTpData();
    const data: TrainerExportData = {
      ...base,
      securities: [{
        id: 1, name: 'SEC1', exchangeName: 'MOEX', defaultTfId: 1,
        timeframes: [{ id: 1, tf: 'M1', sec: 60 }, { id: 4, tf: 'M5', sec: 300 }, { id: 15, tf: 'D1', sec: 86400 }],
        byTf: {
          '1': buildExportTfData(1, 'M1', 60, mkCandles(40, Date.UTC(2026, 0, 1), 60000)),
          '4': buildExportTfData(4, 'M5', 300, mkCandles(20, Date.UTC(2026, 0, 1), 300000)),
          '15': buildExportTfData(15, 'D1', 86400, mkCandles(10, Date.UTC(2026, 0, 1), 86400000)),
        },
      }],
      defaultSecurityId: 1,
    };
    const html = buildTrainerExportHtml(data);
    const cols = ['open', 'close', 'high', 'low', 'volume', 'begin'];
    const rowsFor = (iv: number, start: number, count: number) =>
      Array.from({ length: count }, (_, i) => {
        const k = start + i;
        const ms = Date.UTC(2026, 10, 1) + k * (iv === 1 ? 60000 : 86400000);
        const dt = new Date(ms).toISOString().slice(0, 19).replace('T', ' ');
        const p = 100 + (k % 50) * 0.5;
        return [p, p + 0.2, p + 0.4, p - 0.4, 1000, dt];
      });
    const urls: string[] = [];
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
      win.fetch = async (url: string) => {
        const u = String(url);
        urls.push(u);
        let payload: any = {};
        if (u.indexOf('/iss/securities.json') >= 0) {
          payload = {
            securities: {
              columns: ['secid', 'shortname', 'name', 'primary_boardid', 'type', 'group', 'is_traded'],
              data: [
                ['SBERP', 'Сбербанк-п', 'Сбербанк России ПАО ап', 'TQBR', 'preferred_share', 'stock_shares', 1],
                ['SBER', 'Сбербанк', 'Сбербанк России ПАО ао', 'TQBR', 'common_share', 'stock_shares', 1],
              ],
            },
          };
        } else if (u.indexOf('/iss/securities/SBER.json') >= 0) {
          payload = {
            boards: { columns: ['boardid', 'engine', 'market', 'is_traded'], data: [['TQBR', 'stock', 'shares', 1]] },
          };
        } else if (u.indexOf('/candles.json') >= 0) {
          const iv = Number((u.match(/[?&]interval=(\d+)/) || [])[1] || 1);
          const start = Number((u.match(/[?&]start=(\d+)/) || [])[1] || 0);
          const count = iv === 1 ? (start === 0 ? 500 : 120) : 40;
          payload = { candles: { columns: cols, data: rowsFor(iv, start, count) } };
        }
        return { ok: true, status: 200, json: async () => payload };
      };

      (doc.getElementById('widgetPaper') as HTMLElement).click();
      (doc.querySelector('#paperPicker .ml-picker-add') as HTMLElement).click();
      (doc.getElementById('addSecCodeInp') as HTMLInputElement).value = 'SBER';
      (doc.getElementById('addSecSearchBtn') as HTMLElement).click();
      // Ждём завершения асинхронного поиска и загрузки свечей.
      for (let i = 0; i < 60 && win.eval('DATA.securities.length') < 2; i++) {
        await new Promise(r => setTimeout(r, 20));
      }

      const st = win.eval('state');
      const secs = win.eval('DATA.securities');
      expect(secs.length).toBe(2);
      const added = secs[1];
      expect(added.id).toBe(2);
      expect(added.prefix).toBe('SBER');
      expect(added.exchangeName).toBe('MOEX');
      expect(added.engine).toBe('stock');
      expect(added.board).toBe('TQBR');
      expect(added.name).toContain('SBER');
      expect(added.byTf['1'].candles.length).toBe(620);
      expect(added.byTf['4'].candles.length).toBeGreaterThan(50);
      expect(added.byTf['15'].candles.length).toBe(40);
      expect(st.secId).toBe(2);
      expect(doc.getElementById('widgetPaperValue').textContent).toContain('SBER');
      expect(doc.getElementById('addSecBackdrop').classList.contains('open')).toBeFalse();
      expect(urls.some(u => u.indexOf('/candles.json') >= 0 && u.indexOf('interval=1') >= 0 && u.indexOf('start=500') >= 0)).toBeTrue();
      expect(urls.some(u => u.indexOf('interval=24') >= 0)).toBeTrue();

      // Добавленная бумага участвует в обычной навигации и симуляции сделок.
      (doc.querySelector('.ml-sec-step-next') as HTMLElement).click();
      expect(win.eval('state.secId')).toBe(1);
      (doc.querySelector('.ml-sec-step-prev') as HTMLElement).click();
      expect(win.eval('state.secId')).toBe(2);
      st.delaySec = 0;
      (doc.querySelector('#buyLev .ml-lev') as HTMLElement).click();
      expect(win.eval('state.position')).toBe('long');
      (doc.querySelector('#buyLev .ml-lev') as HTMLElement).click();
      expect(win.eval('state.position')).toBe('flat');
      expect(win.eval('state.trades.length')).toBe(1);
    } finally {
      iframe.remove();
    }
  }, 20000);

  it('resolves MOEX futures tickers from the FORTS board', async () => {
    const html = buildTrainerExportHtml(makeSlTpData());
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
      win.fetch = async (url: string) => ({
        ok: true, status: 200,
        json: async () => ({
          securities: {
            columns: ['SECID', 'BOARDID', 'SHORTNAME', 'SECNAME', 'SECTYPE'],
            data: [
              ['GZH7', 'RFUD', 'GAZR-3.27', 'Фьючерс на акции Газпром', 'GZ'],
              ['GZM7', 'RFUD', 'GAZR-6.27', 'Фьючерс на акции Газпром', 'GZ'],
              ['SBER', 'RFUD', 'SBER-3.27', 'Фьючерс на акции Сбербанк', 'SR'],
            ],
          },
        }),
      });
      const cands = await win.addSecFuturesCandidates('GZ');
      expect(cands.length).toBe(2);
      expect(cands[0].secid).toBe('GZH7');
      expect(cands[0].group).toBe('futures');
      const board = await win.addSecResolveBoard(cands[0]);
      expect(board).toEqual({ engine: 'futures', market: 'forts', board: 'RFUD' });
    } finally {
      iframe.remove();
    }
  }, 20000);

  it('copyRecentPricesJson puts strategy settings and export context into clipboard JSON', async () => {
    const data = makeSlTpData({ commissionPct: 0.07, signalSlPct: 1.2, signalTpPct: 2.5, executionDelaySec: 3 });
    const { iframe, win } = await loadExportInIframe(buildTrainerExportHtml(data));
    try {
      let captured = '';
      Object.defineProperty(win.navigator, 'clipboard', {
        configurable: true,
        value: { writeText: async (text: string) => { captured = text; } },
      });
      await win.copyRecentPricesJson();
      expect(captured).toBeTruthy();
      const payload = JSON.parse(captured);
      expect(payload.security.name).toBeTruthy();
      expect(payload.timeframes.length).toBeGreaterThan(0);
      expect(payload.strategy_settings.commission_pct).toBe(0.07);
      expect(payload.strategy_settings.stop_loss_pct).toBe(1.2);
      expect(payload.strategy_settings.take_profit_pct).toBe(2.5);
      expect(payload.strategy_settings.execution_delay_sec).toBe(3);
      expect(payload.strategy_settings.export_defaults.commission_pct).toBe(0.07);
      expect(payload.strategy_settings.export_defaults.stop_loss_pct).toBe(1.2);
      expect(payload.strategy_settings.export_defaults.take_profit_pct).toBe(2.5);
      expect(Array.isArray(payload.strategy_settings.missing_from_export_defaults)).toBeTrue();
      expect(Array.isArray(payload.export_context.indicators)).toBeTrue();
      expect(payload.current_session.position).toBe('flat');
    } finally {
      iframe.remove();
    }
  }, 20000);
});
