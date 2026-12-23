import { ComponentFixture, TestBed } from '@angular/core/testing';
import { of } from 'rxjs';
import { calcPoly, TrainerComponent } from './trainer.component';
import { PriceCandle } from '../models/market.model';
import { SecuritiesService } from '../services/securities.service';
import { ReferencesService } from '../services/references.service';
import { TrainerService } from '../services/trainer.service';
import { MonitoringService } from '../services/monitoring.service';
import { TerminalStateService } from '../services/terminal-state.service';
import { LogicsService } from '../services/logics.service';

describe('TrainerComponent', () => {
  let fixture: ComponentFixture<TrainerComponent>;
  let component: TrainerComponent;

  beforeEach(async () => {
    await TestBed.configureTestingModule({
      imports: [TrainerComponent],
      providers: [
        {
          provide: SecuritiesService,
          useValue: {
            getExchanges: () => of([]), getSecurities: () => of([]), getTimeframes: () => of([]),
            getPrices: () => of([]), getLastPrices: () => of({ prices: [] }),
            refreshPrices: () => of({ ok: true }), loadPrices: () => of({ ok: true }),
          },
        },
        { provide: ReferencesService, useValue: { getLookups: () => of([]) } },
        { provide: TrainerService, useValue: { saveSession: () => of({ ok: true }), saveTrades: () => of({ ok: true }), getSessionHistory: () => of([]), getSessionTrades: () => of([]), getStats: () => of({}) } },
        { provide: MonitoringService, useValue: { reportClientEvent: () => of({ ok: true }) } },
        { provide: TerminalStateService, useValue: { getAccounts: () => of([]) } },
        { provide: LogicsService, useValue: { getLogics: () => of([]), getLogicIndicatorSignals: () => of([]), getLogicStops: () => of([]) } },
      ],
    }).compileComponents();

    fixture = TestBed.createComponent(TrainerComponent);
    component = fixture.componentInstance;
    spyOn(component, 'ngOnInit').and.stub();
  });

  it('reloads started blocks when timeframe changes', async () => {
    const startSpy = spyOn(component, 'startBlock').and.returnValue(Promise.resolve());
    component.timeframeId = 1;
    component.blocks = [
      { id: 'b1', securityId: 10, securityName: 'SBER', started: true } as any,
      { id: 'b2', securityId: 20, securityName: 'GAZP', started: true } as any,
    ];

    component.onTimeframeChange(2);

    expect(component.timeframeId).toBe(2);
    expect(startSpy).toHaveBeenCalledTimes(2);
    expect(startSpy.calls.argsFor(0)[0].id).toBe('b1');
    expect(startSpy.calls.argsFor(1)[0].id).toBe('b2');
  });

  it('plays a sound on open and close of a position', () => {
    const sound = spyOn(component as any, 'playTradeSound');
    const dt = '2026-01-01T00:00:00.000Z';
    const b: any = {
      position: 'flat', entryPrice: null, entryDt: null, trades: [], tradeMarkers: [],
      totalPnl: 0, positionQty: 1, entryCommission: 0, visibleCandles: [],
    };
    (component as any).openPosition(b, 'long', 100, dt);
    expect(sound).toHaveBeenCalledWith('buy');
    (component as any).closePosition(b, 110, '2026-01-01T00:05:00.000Z');
    expect(sound).toHaveBeenCalledWith('close');
    expect(b.position).toBe('flat');
  });

  it('does nothing when timeframe is unchanged', () => {
    const startSpy = spyOn(component, 'startBlock').and.returnValue(Promise.resolve());
    component.timeframeId = 5;
    component.blocks = [{ id: 'b1' } as any];

    component.onTimeframeChange(5);

    expect(startSpy).not.toHaveBeenCalled();
  });

  it('rebuilds indicators when battle candles are resynced without new bars', async () => {
    const older: PriceCandle = {
      dt: '2026-01-01 10:00:00', open_price: 100, high_price: 101, low_price: 99, close_price: 100, volume: 10,
    };
    const newer: PriceCandle = {
      dt: '2026-01-01 10:05:00', open_price: 101, high_price: 102, low_price: 100, close_price: 101, volume: 10,
    };
    const secApi = TestBed.inject(SecuritiesService);
    spyOn(secApi, 'getPrices').and.returnValue(of([older]));

    component.battleMode = true;
    component.timeframeId = 1;
    component.timeframes = [{ id: 1, sec: 300 }] as any;
    component.blocks = [{
      id: 'b1', securityId: 10, securityName: 'SBER', started: true, loading: false,
      allCandles: [newer], visibleCandles: [], playIndex: 1,
      composed: null, baseAllCandles: [], indicators: [], indicatorSeries: [],
      trades: [], position: 'flat', pendingOrder: null,
    } as any];
    const rebuildSpy = spyOn(component, 'rebuildIndicators').and.stub();
    const internals = component as unknown as {
      battleLiveBusy: boolean;
      pollLiveCandles(): Promise<void>;
      maybeAutoCloseBySignal(b: unknown): void;
      maybeAutoTradeByLogicSignals(b: unknown): void;
    };
    internals.battleLiveBusy = false;
    spyOn(internals, 'maybeAutoCloseBySignal').and.stub();
    spyOn(internals, 'maybeAutoTradeByLogicSignals').and.stub();

    await internals.pollLiveCandles();

    expect(rebuildSpy).toHaveBeenCalledTimes(1);
  });

  it('offers only timeframe multiples of the selected base', () => {
    component.timeframes = [
      { id: 1, sec: 60, tf: '1m' },
      { id: 2, sec: 300, tf: '5m' },
      { id: 3, sec: 180, tf: '3m' },
      { id: 4, sec: 900, tf: '15m' },
    ] as any;
    component.timeframeId = 2;
    (component as any).rebuildTfOptions();
    component.selectedTfKey = 'real:2';
    (component as any).rebuildSecondaryTfOptions();

    expect(component.secondaryTfOptions.map((o) => o.key)).toEqual(['sec:900']);
    component.onSecondaryTfChange('sec:900');
    expect(component.selectedSecondaryTfSec).toBe(900);
    component.onSecondaryTfChange('');
    expect(component.selectedSecondaryTfSec).toBeNull();
  });

  it('uses M1 as the base for composed M5 when building secondary options', () => {
    component.timeframes = [
      { id: 1, sec: 60, tf: '1m' },
      { id: 2, sec: 300, tf: '5m' },
      { id: 3, sec: 180, tf: '3m' },
      { id: 4, sec: 900, tf: '15m' },
    ] as any;
    (component as any).rebuildTfOptions();
    const composed = component.tfOptions.find((o) => o.kind === 'composed' && o.targetSec === 300 && o.shift === 0)!;
    component.selectedTfKey = composed.key;
    (component as any).rebuildSecondaryTfOptions();

    expect(component.secondaryTfOptions.map((o) => o.sec)).toEqual([180, 300, 900]);
  });

  it('keeps both charts non-empty when scrubbing the secondary timeframe past the start', () => {
    const candles: PriceCandle[] = Array.from({ length: 100 }, (_, i) => ({
      dt: `2026-01-01 10:${String(i).padStart(2, '0')}:00`,
      open_price: 100, high_price: 101, low_price: 99, close_price: 100, volume: 10,
    }));
    component.battleMode = false;
    component.timeframes = [{ id: 1, sec: 60, tf: '1m' }] as any;
    component.timeframeId = 1;
    component.tfOptions = [{ kind: 'real', key: 'real:1', id: 1, sec: 60, label: '1m' }];
    component.selectedTfKey = 'real:1';
    const b = {
      id: 'b1', started: true, playing: false, finished: false, hasPlayed: true,
      securityId: 10, securityName: 'SBER', loading: false, loadingError: null,
      allCandles: candles, visibleCandles: candles.slice(0, 40), baseAllCandles: [], composed: null,
      secondaryTfSec: 300, secondaryAllCandles: [], secondaryVisibleCandles: [], secondaryIndicatorSeries: [],
      splitRatio: 0.5, splitSwap: false, playIndex: 40,
      indicators: [], indicatorSeries: [], trades: [], position: 'flat', pendingOrder: null,
    } as any;
    component.blocks = [b];
    spyOn(component, 'rebuildIndicators').and.stub();
    spyOn(component as any, 'tryExecutePendingOrder').and.stub();
    spyOn(component as any, 'maybeAutoCloseBySignal').and.stub();
    spyOn(component as any, 'maybeAutoTradeByLogicSignals').and.stub();

    component.onSecondaryChartScrub(b, -100);

    expect(b.playIndex).toBeGreaterThanOrEqual(5);
    expect(b.visibleCandles.length).toBeGreaterThan(0);
  });

  it('calcPoly reproduces a quadratic close series and its channel', () => {
    const candles: PriceCandle[] = Array.from({ length: 60 }, (_, i) => {
      const close = 100 + 2 * i + 0.5 * i * i;
      return {
        dt: `2026-01-01 00:${String(i).padStart(2, '0')}:00`,
        open_price: close, high_price: close + 3, low_price: close - 3, close_price: close, volume: 100,
      };
    });
    const p = calcPoly(candles, 2, 20, 20, 2.75);
    const last = candles[candles.length - 1].dt;
    const mid = p.middle.find(x => x.dt === last)!;
    const c = p.c.find(x => x.dt === last)!;
    const slope = p.slope.find(x => x.dt === last)!;
    const upper = p.upper.find(x => x.dt === last)!;
    const lower = p.lower.find(x => x.dt === last)!;
    expect(mid.value).toBeCloseTo(candles[candles.length - 1].close_price, 6);
    expect(c.value).toBeCloseTo(0.5, 6);
    expect(Number.isFinite(slope.value)).toBe(true);
    expect(slope.value).toBeGreaterThan(0);
    expect(upper.value).toBeGreaterThan(mid.value);
    expect(lower.value).toBeLessThan(mid.value);
  });

  it('calcPoly slope is the Keltner-style angle of the middle line', () => {
    const candles: PriceCandle[] = Array.from({ length: 80 }, (_, i) => {
      const close = 100 + i;
      return {
        dt: `2026-01-01 00:${String(i).padStart(2, '0')}:00`,
        open_price: close, high_price: close + 3, low_price: close - 3, close_price: close, volume: 100,
      };
    });
    // ATR(1) = TR = 6 на каждом баре, поэтому наклон считается по чистому ATR.
    const p = calcPoly(candles, 1, 20, 1, 2.75);
    const last = candles[candles.length - 1].dt;
    const slope = p.slope.find(x => x.dt === last)!;
    // Линейный ряд: Mid(i) - Mid(i-20) = 20; ATR = 6.
    const expected = Math.atan2(20, 20 * 6) * 180 / Math.PI;
    expect(slope.value).toBeCloseTo(expected, 6);
    // Точки SLOPE появляются только когда Mid[i-period] уже посчитан.
    expect(p.slope.length).toBe(p.middle.length - 20);
  });

  it('never falls back to a bare security id as its name', () => {
    component.blocks = [{ id: 'b1', securityId: 42, securityName: 'SBER' } as any];
    expect(component.securityDisplayName(42)).toBe('SBER');
    expect(component.securityDisplayName(777)).toBe('#777');
  });

  it('downloads the Android APK from assets', async () => {
    const blob = new Blob(['apk-bytes'], { type: 'application/vnd.android.package-archive' });
    const fetchSpy = spyOn(window, 'fetch').and.returnValue(
      Promise.resolve({ ok: true, status: 200, blob: () => Promise.resolve(blob) } as any)
    );
    spyOn(URL, 'createObjectURL').and.returnValue('blob:trainer-apk');
    spyOn(URL, 'revokeObjectURL').and.stub();
    const clickSpy = spyOn(HTMLAnchorElement.prototype, 'click').and.stub();

    await component.downloadTrainerApk();

    expect(fetchSpy).toHaveBeenCalled();
    expect(String(fetchSpy.calls.mostRecent().args[0])).toContain('assets/apk/multilogic-trainer.apk');
    expect(clickSpy).toHaveBeenCalled();
    expect(component.apkDownloading).toBeFalse();
    expect(component.exportStatus).toContain('APK');
  });

  it('scales order qty by leverage (0.1x=10%, 1x=100%, 2x=200%, 4x=400%, 8x=800% deposit)', () => {
    component.depositFraction = 0.1;
    const block: any = { visibleCandles: [{ close_price: 100 }], allCandles: [{ close_price: 100 }] };
    expect(component.orderQty(block, 'base')).toBe(1000); // 1_000_000 * 0.1 / 100
    expect(component.orderQty(block, 0.1)).toBe(1000);
    expect(component.orderQty(block, 1)).toBe(10000);
    expect(component.orderQty(block, 2)).toBe(20000);
    expect(component.orderQty(block, 4)).toBe(40000);
    expect(component.orderQty(block, 8)).toBe(80000);
    expect(component.leverageLabel(0.1)).toBe('0.1x');
  });

  it('closeAllPositions closes open positions in offline blocks', async () => {
    component.battleMode = false;
    component.blocks = [
      { id: 'a', position: 'long', pendingOrder: { side: 'long' }, visibleCandles: [{ dt: '2026-01-01 00:00:00', close_price: 100 }], allCandles: [{ close_price: 100 }], trades: [], totalPnl: 0, lastPnl: null, lastPnlPct: null, lastAnnualPct: null, tradeMarkers: [], signalMarkers: [], entryPrice: 90, entryDt: '2025-12-31 00:00:00', entryVisibleIndex: 0, entryWallMs: Date.now() - 1000, positionQty: 10, entryCommission: 0, executionDelaySumSec: 0, executionDelayCount: 0, playbackStartDt: '2025-12-01 00:00:00' } as any,
      { id: 'b', position: 'flat', pendingOrder: { side: 'short' }, visibleCandles: [{ dt: '2026-01-01 00:00:00', close_price: 100 }], allCandles: [{ close_price: 100 }], trades: [] } as any,
    ];

    await component.closeAllPositions();

    expect(component.blocks[0].position).toBe('flat');
    expect(component.blocks[0].pendingOrder).toBeNull();
    expect(component.blocks[0].trades.length).toBe(1);
    expect(component.blocks[1].pendingOrder).toBeNull();
  });

    it('resets mobile layout view to defaults', () => {
    component.blocks = [{ id: 'a' } as any, { id: 'b' } as any];
    component.activeBlockId = 'b';
    component.mobileMenuOpen = true;
    component.mobileDetailsOpen = true;
    component.mobileBlockPickerOpen = true;
    component.mobileTfPickerOpen = true;
    component.widgetPos = { total: { x: 40, y: 30 }, annual: { x: 10, y: 10 }, paper: { x: 1, y: 2 }, tf: { x: 3, y: 4 }, current: { x: 5, y: 6 }, final: { x: 7, y: 8 } };

    component.resetMobileView();

    expect(component.activeBlockId).toBe('a');
    expect(component.widgetPos.total).toEqual({ x: 7, y: 8 });
    expect(component.widgetPos.annual).toEqual({ x: 7, y: 26 });
    expect(component.widgetPos.paper).toEqual({ x: 62, y: 8 });
    expect(component.widgetPos.tf).toEqual({ x: 62, y: 26 });
    expect(component.widgetPos.current).toEqual({ x: 7, y: 44 });
    expect(component.widgetPos.final).toEqual({ x: 62, y: 44 });
    expect(component.mobileMenuOpen).toBeFalse();
    expect(component.mobileDetailsOpen).toBeFalse();
    expect(component.mobileBlockPickerOpen).toBeFalse();
    expect(component.mobileTfPickerOpen).toBeFalse();
  });
});
