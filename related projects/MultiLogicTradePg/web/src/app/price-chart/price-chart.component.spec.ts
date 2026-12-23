import { ComponentFixture, TestBed } from '@angular/core/testing';
import { PriceChartComponent } from './price-chart.component';
import { TechLogService } from '../services/tech-log.service';

describe('PriceChartComponent', () => {
  let fixture: ComponentFixture<PriceChartComponent>;
  let component: PriceChartComponent;

  beforeEach(async () => {
    await TestBed.configureTestingModule({
      imports: [PriceChartComponent],
      providers: [
        {
          provide: TechLogService,
          useValue: {
            enabled: false,
            event: jasmine.createSpy('event'),
            threadKey: () => 'sec:0:chart',
          },
        },
      ],
    }).compileComponents();

    fixture = TestBed.createComponent(PriceChartComponent);
    component = fixture.componentInstance;
    fixture.detectChanges();
  });

  it('shows error text when error is set', () => {
    component.loading = false;
    component.candles = [];
    component.error = 'Нет свечей — нажмите «Загрузить цены»';
    component.ngOnChanges({
      error: {
        currentValue: component.error,
        previousValue: null,
        firstChange: true,
        isFirstChange: () => true,
      },
    });
    fixture.detectChanges();
    expect(component.error).toContain('Загрузить цены');
  });

  it('does not emit loadOlder when there are no candles', () => {
    const spy = jasmine.createSpy('loadOlder');
    component.loadOlder.subscribe(spy);
    component.candles = [];
    component.loading = false;

    const event = new PointerEvent('pointerdown', { clientX: 100 });
    component.onPointerDown(event);

    expect(spy).not.toHaveBeenCalled();
  });

  it('allows scrub gesture on an empty chart so it can be dragged back', () => {
    component.scrubMode = true;
    component.candles = [];
    component.loading = false;
    const spy = jasmine.createSpy('scrubBy');
    component.scrubBy.subscribe(spy);

    component.onPointerDown({
      clientX: 100, pointerId: 1, target: { setPointerCapture: () => undefined },
    } as unknown as PointerEvent);
    component.onPointerMove({ clientX: 121, pointerId: 1 } as unknown as PointerEvent);

    expect(spy).toHaveBeenCalled();
  });

  it('reverses scrub direction on a reversed chart', () => {
    component.scrubMode = true;
    component.chartReversed = true;
    component.loading = false;
    component.candles = [
      { dt: '2026-01-01T10:00:00', open_price: 1, high_price: 1, low_price: 1, close_price: 1, volume: 1 },
      { dt: '2026-01-01T10:15:00', open_price: 2, high_price: 2, low_price: 2, close_price: 2, volume: 1 },
    ];
    const spy = jasmine.createSpy('scrubBy');
    component.scrubBy.subscribe(spy);

    component.onPointerDown({
      clientX: 100, pointerId: 1, target: { setPointerCapture: () => undefined },
    } as unknown as PointerEvent);
    component.onPointerMove({ clientX: 121, pointerId: 1 } as unknown as PointerEvent);

    expect(spy.calls.mostRecent().args[0]).toBeGreaterThan(0);
  });

  it('emits recalcIndicators with visible range', () => {
    const spy = jasmine.createSpy('recalc');
    component.recalcIndicators.subscribe(spy);
    component.candles = [
      { dt: '2026-01-01T10:00:00', open_price: 1, high_price: 1, low_price: 1, close_price: 1, volume: 1 },
      { dt: '2026-01-01T10:15:00', open_price: 2, high_price: 2, low_price: 2, close_price: 2, volume: 1 },
    ];
    component.ngOnChanges({
      candles: {
        currentValue: component.candles,
        previousValue: [],
        firstChange: true,
        isFirstChange: () => true,
      },
    });
    component.onRecalcClick(new Event('click'));
    expect(spy).toHaveBeenCalled();
    expect(spy.calls.mostRecent().args[0].count).toBeGreaterThan(0);
  });

  it('opens and closes fullscreen', () => {
    component.openFullscreen();
    expect(component.fullscreen).toBeTrue();
    component.closeFullscreen();
    expect(component.fullscreen).toBeFalse();
  });

  it('pointerleave without drag does not emit visibleRangeChange', () => {
    const spy = jasmine.createSpy('visibleRangeChange');
    component.visibleRangeChange.subscribe(spy);
    component.candles = [
      { dt: '2026-01-01T10:00:00', open_price: 1, high_price: 1, low_price: 1, close_price: 1, volume: 1 },
    ];
    component.onPointerLeave(new PointerEvent('pointerleave'));
    expect(spy).not.toHaveBeenCalled();
  });

  it('allows pan while loadingOlder (initial load still blocks)', () => {
    component.candles = [
      { dt: '2026-01-01T10:00:00', open_price: 1, high_price: 1, low_price: 1, close_price: 1, volume: 1 },
    ];
    component.loading = false;
    component.loadingOlder = true;

    const down = new PointerEvent('pointerdown', { clientX: 50, pointerId: 1 });
    Object.defineProperty(down, 'target', {
      value: { setPointerCapture: () => {}, releasePointerCapture: () => {} },
    });
    component.onPointerDown(down);
    expect((component as unknown as { dragging: boolean }).dragging).toBeTrue();

    (component as unknown as { dragging: boolean }).dragging = false;
    component.loading = true;
    component.loadingOlder = false;
    component.onPointerDown(down);
    expect((component as unknown as { dragging: boolean }).dragging).toBeFalse();
  });

  it('backtest overlays do not block pan', () => {
    component.candles = [
      { dt: '2026-01-01T10:00:00', open_price: 1, high_price: 1, low_price: 1, close_price: 1, volume: 1 },
      { dt: '2026-01-01T10:15:00', open_price: 2, high_price: 2, low_price: 2, close_price: 2, volume: 1 },
    ];
    component.loading = false;
    component.tradeMarkers = [
      { dt: '2026-01-01T10:00:00', price: 1, kind: 'open', side: 'long' },
    ];
    component.shadedRanges = [
      { startDt: '2026-01-01T10:00:00', endDt: '2026-01-01T10:15:00', kind: 'inverted' },
    ];

    const down = new PointerEvent('pointerdown', { clientX: 40, pointerId: 1 });
    Object.defineProperty(down, 'target', {
      value: { setPointerCapture: () => {}, releasePointerCapture: () => {} },
    });
    component.onPointerDown(down);
    expect((component as unknown as { dragging: boolean }).dragging).toBeTrue();
  });

  it('anchors zero on price scale for PACC', () => {
    component.indicatorSeries = [
      {
        indicator_code: 'PACC',
        line_code: 'VALUE',
        line_name: 'Ускорение цены',
        color: '#2563eb',
        on_price_scale: true,
        is_threshold: false,
        points: [{ dt: '2026-01-01T10:00:00', value: 0.1 }],
      },
    ];
    expect((component as unknown as { priceScaleAnchorsZero(): boolean }).priceScaleAnchorsZero()).toBeTrue();
  });

  it('ignores out-of-range price indicator values when scaling candles', () => {
    const mk = (dt: string, price: number) => ({
      dt,
      open_price: price,
      high_price: price + 1,
      low_price: price - 1,
      close_price: price,
      volume: 1,
    });
    component.viewMode = 'candles';
    component.candles = [
      mk('2026-01-01 10:00:00', 100),
      mk('2026-01-01 10:15:00', 102),
    ];
    component.indicatorSeries = [
      {
        indicator_code: 'KELTNER',
        line_code: 'UPPER',
        line_name: 'Keltner Upper',
        color: '#2563eb',
        on_price_scale: true,
        is_threshold: false,
        points: [{ dt: '2026-01-01 10:15:00', value: 1_000_000 }],
      },
    ];
    component.ngOnChanges({
      indicatorSeries: {
        currentValue: component.indicatorSeries,
        previousValue: [],
        firstChange: true,
        isFirstChange: () => true,
      },
    });

    const bounds = (component as unknown as {
      priceScaleBounds(visible: typeof component.candles): { min: number; max: number };
    }).priceScaleBounds(component.candles);

    expect(bounds.min).toBeGreaterThan(90);
    expect(bounds.max).toBeLessThan(200);
  });

  it('gotoPrevTrade / gotoNextTrade jump by tradeMarkers', () => {
    const mk = (dt: string, price: number) => ({
      dt,
      open_price: price,
      high_price: price,
      low_price: price,
      close_price: price,
      volume: 1,
    });
    component.candles = [
      mk('2026-01-01T10:00:00', 1),
      mk('2026-01-01T10:15:00', 1),
      mk('2026-01-01T10:30:00', 1),
      mk('2026-01-01T10:45:00', 1),
      mk('2026-01-01T11:00:00', 1),
      mk('2026-01-01T11:15:00', 1),
    ];
    component.tradeMarkers = [
      { dt: '2026-01-01T10:00:00', price: 1, kind: 'open', side: 'long' },
      { dt: '2026-01-01T10:45:00', price: 1, kind: 'close', side: 'long' },
      { dt: '2026-01-01T11:15:00', price: 1, kind: 'open', side: 'short' },
    ];
    (component as unknown as { viewStart: number }).viewStart = 3;
    component.gotoNextTrade(new Event('click'));
    const vs1 = (component as unknown as { viewStart: number }).viewStart;
    expect(vs1).toBeGreaterThanOrEqual(0);
    component.gotoPrevTrade(new Event('click'));
    const vs2 = (component as unknown as { viewStart: number }).viewStart;
    expect(vs2).toBeGreaterThanOrEqual(0);
  });

  it('trade marker outside visible window is not pinned to last candle', () => {
    component.candles = [
      { dt: '2026-01-01T10:00:00', open_price: 1, high_price: 1, low_price: 1, close_price: 1, volume: 1 },
      { dt: '2026-01-01T10:15:00', open_price: 2, high_price: 2, low_price: 2, close_price: 2, volume: 1 },
      { dt: '2026-01-01T10:30:00', open_price: 3, high_price: 3, low_price: 3, close_price: 3, volume: 1 },
      { dt: '2026-01-01T10:45:00', open_price: 4, high_price: 4, low_price: 4, close_price: 4, volume: 1 },
    ];
    // Окно только на первых двух свечах
    (component as unknown as { viewStart: number }).viewStart = 0;
    spyOn(component as unknown as { viewCount: () => number }, 'viewCount').and.returnValue(2);
    const visible = component.candles.slice(0, 2);
    const idx = (
      component as unknown as {
        indexInVisible: (v: typeof visible, dt: string) => number;
      }
    ).indexInVisible(visible, '2026-01-01T10:45:00');
    // Сделка на 10:45 вне окна → не рисовать (раньше прилипало к последней visible)
    expect(idx).toBe(-1);
    const idxIn = (
      component as unknown as {
        indexInVisible: (v: typeof visible, dt: string) => number;
      }
    ).indexInVisible(visible, '2026-01-01T10:15:00');
    expect(idxIn).toBe(1);
  });

  it('draws a horizontal line at the trade execution price next to the vertical band', () => {
    const mk = (dt: string, price: number) => ({
      dt,
      open_price: price,
      high_price: price,
      low_price: price,
      close_price: price,
      volume: 1,
    });
    component.candles = [
      mk('2026-01-01T10:00:00', 100),
      mk('2026-01-01T10:15:00', 101),
      mk('2026-01-01T10:30:00', 102),
      mk('2026-01-01T10:45:00', 103),
    ];
    component.tradeMarkers = [{ dt: '2026-01-01T10:15:00', price: 99.5, kind: 'open', side: 'long' }];
    (component as unknown as { viewStart: number }).viewStart = 0;

    const segments: Array<{ x1: number; y1: number; x2: number; y2: number }> = [];
    let cur: { x: number; y: number } | null = null;
    const ctx = {
      strokeStyle: '',
      fillStyle: '',
      globalAlpha: 1,
      lineWidth: 1,
      font: '',
      textAlign: 'left',
      setLineDash: () => {},
      beginPath: () => {
        cur = null;
      },
      moveTo: (x: number, y: number) => {
        cur = { x, y };
      },
      lineTo: (x: number, y: number) => {
        if (cur) segments.push({ x1: cur.x, y1: cur.y, x2: x, y2: y });
        cur = null;
      },
      stroke: () => {},
      fill: () => {},
      closePath: () => {},
      fillText: () => {},
      strokeText: () => {},
      measureText: () => ({ width: 10 }),
    } as unknown as CanvasRenderingContext2D;

    const priceY = (v: number) => 500 - v; // yScale: чем выше цена, тем выше линия
    (component as unknown as {
      drawTradeMarkers: (
        c: CanvasRenderingContext2D,
        v: unknown[],
        y: (v: number) => number,
        l: number,
        cw: number,
        pt: number,
        pb: number
      ) => void;
    }).drawTradeMarkers(ctx, component.candles, priceY, 10, 20, 0, 400);

    const left = 10;
    const candleWidth = 20;
    const right = left + component.candles.length * candleWidth;
    const tradeY = priceY(99.5);

    // Вертикальная полоса по времени сделки
    const verticals = segments.filter((s) => s.y1 === 0 && s.y2 === 400);
    expect(verticals.length).toBe(1);

    // Горизонтальная черта по цене исполнения — на всю ширину графика
    const horizontals = segments.filter((s) => s.y1 === tradeY && s.y2 === tradeY);
    expect(horizontals.length).toBe(1);
    expect(horizontals[0].x1).toBe(left);
    expect(horizontals[0].x2).toBe(right);
  });

  it('fxInBar places marker at its own time inside the bar', () => {
    const fxInBar = (PriceChartComponent as unknown as {
      fxInBar: (d: string, s: string, e: string) => number;
    }).fxInBar;
    // 15:26:04 внутри бара 15:15–15:30 → ~73.8% ширины бара (не центр).
    expect(fxInBar('2026-09-21 15:26:04', '2026-09-21 15:15:00', '2026-09-21 15:30:00')).toBeCloseTo(
      0.738,
      2
    );
    // Ровно в начале бара → левый край, ровно за границей → правый (clamp).
    expect(fxInBar('2026-09-21 15:15:00', '2026-09-21 15:15:00', '2026-09-21 15:30:00')).toBe(0);
    expect(fxInBar('2026-09-21 15:31:00', '2026-09-21 15:15:00', '2026-09-21 15:30:00')).toBe(1);
  });

  it('followLast keeps view at end when candles are appended during playback', () => {
    spyOn(component as unknown as { viewCount: () => number }, 'viewCount').and.returnValue(3);
    component.followLast = true;
    const mk = (i: number) => ({
      dt: `2026-01-01T10:${String(i).padStart(2, '0')}:00`,
      open_price: i, high_price: i + 1, low_price: i - 1, close_price: i, volume: 1,
    });
    component.candles = [mk(0), mk(1), mk(2), mk(3), mk(4)];
    component.ngOnChanges({
      candles: { currentValue: component.candles, previousValue: [], firstChange: true, isFirstChange: () => true },
    });
    expect((component as unknown as { viewStart: number }).viewStart).toBe(2);

    component.candles = [...component.candles, mk(5), mk(6)];
    component.ngOnChanges({
      candles: { currentValue: component.candles, previousValue: [mk(0)], firstChange: false, isFirstChange: () => false },
    });
    expect((component as unknown as { viewStart: number }).viewStart).toBe(4);
    const visible = component.candles.slice(4, 7);
    expect(visible[visible.length - 1].dt).toContain('10:06:00');
  });
});
