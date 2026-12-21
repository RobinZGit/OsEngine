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
    expect(html).toContain('Свечи:');
    expect(html).toContain('Комиссия:');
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
  });
});
