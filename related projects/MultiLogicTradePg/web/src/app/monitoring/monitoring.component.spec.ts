import { TestBed } from '@angular/core/testing';
import { HttpErrorResponse } from '@angular/common/http';
import { of, throwError } from 'rxjs';
import { MonitoringComponent } from './monitoring.component';
import {
  ErrorLogRow,
  MonitoringHangs,
  MonitoringService,
  MonitoringSummary,
  formatErrorShort,
} from '../services/monitoring.service';
import { AppConfigService } from '../services/app-config.service';

function row(id: number, level: 'warning' | 'error' | 'fatal', message: string): ErrorLogRow {
  return {
    id,
    created_at: new Date(2026, 9, 12, 14, 0, id).toISOString(),
    level,
    source: 'api',
    category: 'http',
    code: `HTTP_${level === 'error' ? 500 : 404}`,
    message,
    detail: null,
    endpoint: '/api/terminal/trades',
    http_status: level === 'error' ? 500 : 404,
    method: 'GET',
    trace_id: null,
    logic_id: null,
    security_id: null,
    context: null,
  };
}

function summary(latestCritical: ErrorLogRow | null): MonitoringSummary {
  return {
    windowHours: 24,
    counts: { warning: 0, error: latestCritical ? 1 : 0, fatal: 0, total: latestCritical ? 1 : 0 },
    latestCritical,
    latestWarning: null,
    latestPing: null,
  };
}

describe('MonitoringComponent (#989)', () => {
  let errors: ErrorLogRow[];
  let stats: { minutes: number; total: number; rows: Array<{ ts: string; count: number }> };
  let summaryData: MonitoringSummary;
  let serviceStub: {
    getErrors: jasmine.Spy;
    getStats: jasmine.Spy;
    getSummary: jasmine.Spy;
    getDelayAlerts: jasmine.Spy;
    getHangs: jasmine.Spy;
    getSessions: jasmine.Spy;
    terminateSession: jasmine.Spy;
    ping: jasmine.Spy;
    connectPostgres: jasmine.Spy;
    notifyRefresh: jasmine.Spy;
  };

  beforeEach(() => {
    errors = [];
    stats = { minutes: 60, total: 0, rows: [] };
    summaryData = summary(null);
    serviceStub = {
      getErrors: jasmine.createSpy('getErrors').and.callFake(() => of({ rows: errors })),
      getStats: jasmine.createSpy('getStats').and.callFake(() => of(stats)),
      getSummary: jasmine.createSpy('getSummary').and.callFake(() => of(summaryData)),
      getDelayAlerts: jasmine
        .createSpy('getDelayAlerts')
        .and.callFake(() => of({ threshold_sec: 30, window_hours: 24, rows: [] })),
      getHangs: jasmine
        .createSpy('getHangs')
        .and.callFake(() => of({ thresholdSec: 30, dbActive: [], recent: [] } as MonitoringHangs)),
      getSessions: jasmine
        .createSpy('getSessions')
        .and.callFake(() => of({ rows: [], now: new Date().toISOString() })),
      terminateSession: jasmine
        .createSpy('terminateSession')
        .and.callFake(() => of({ ok: true, pid: 1, terminated: true })),
      ping: jasmine.createSpy('ping').and.returnValue(
        of({ ok: true, checkedAt: new Date().toISOString(), checks: [] })
      ),
      connectPostgres: jasmine.createSpy('connectPostgres'),
      notifyRefresh: jasmine.createSpy('notifyRefresh'),
    };

    TestBed.configureTestingModule({
      imports: [MonitoringComponent],
      providers: [
        { provide: MonitoringService, useValue: serviceStub },
        { provide: AppConfigService, useValue: { apiUrl: 'http://localhost:3000/api' } },
      ],
    });
  });

  it('показывает ошибки из API, свежие сверху (порядок как от сервера)', () => {
    errors = [row(5, 'error', 'Свежая ошибка'), row(1, 'warning', 'Старая')];
    const fixture = TestBed.createComponent(MonitoringComponent);
    fixture.detectChanges();

    const c = fixture.componentInstance;
    expect(serviceStub.getErrors).toHaveBeenCalled();
    expect(c.errors.length).toBe(2);
    expect(c.visibleErrors[0].id).toBe(5);
    const text = (fixture.nativeElement as HTMLElement).textContent || '';
    expect(text).toContain('Свежая ошибка');
  });

  it('фильтр по уровню оставляет только выбранный уровень', () => {
    errors = [row(3, 'error', 'ошибка'), row(2, 'warning', 'предупреждение'), row(1, 'fatal', 'критично')];
    const fixture = TestBed.createComponent(MonitoringComponent);
    fixture.detectChanges();

    const c = fixture.componentInstance;
    c.levelFilter = 'error';
    fixture.detectChanges();
    expect(c.visibleErrors.map((e) => e.id)).toEqual([3]);
  });

  it('график получает точки по минутам из stats', () => {
    stats = {
      minutes: 60,
      total: 4,
      rows: [
        { ts: '2026-10-12T13:59:00.000Z', count: 1 },
        { ts: '2026-10-12T14:00:00.000Z', count: 3 },
      ],
    };
    const fixture = TestBed.createComponent(MonitoringComponent);
    fixture.detectChanges();

    const c = fixture.componentInstance;
    expect(c.chartTotal).toBe(4);
    expect(c.chartPoints.length).toBe(2);
    expect(c.chartPoints[1].count).toBe(3);
  });

  it('при сбое API показывает сообщение, но не падает', () => {
    serviceStub.getErrors.and.returnValue(throwError(() => new HttpErrorResponse({ status: 500 })));
    const fixture = TestBed.createComponent(MonitoringComponent);
    fixture.detectChanges();

    const c = fixture.componentInstance;
    expect(c.loadError).toBeTruthy();
    expect(c.errors.length).toBe(0);
  });

  it('formatErrorShort: код + сообщение без хвоста «→ HTTP xxx»', () => {
    expect(formatErrorShort(row(1, 'error', 'POST /api/prices/refresh → HTTP 502'))).toBe(
      'HTTP 500: POST /api/prices/refresh'
    );
    expect(formatErrorShort(null)).toBe('');
  });

  it('заголовок показывает последнюю критичную ошибку в скобках (сводка)', () => {
    summaryData = summary(row(9, 'error', 'POST /api/prices/refresh → HTTP 502'));
    const fixture = TestBed.createComponent(MonitoringComponent);
    fixture.detectChanges();

    const c = fixture.componentInstance;
    expect(serviceStub.getSummary).toHaveBeenCalled();
    expect(c.criticalText).toBe('HTTP 500: POST /api/prices/refresh');
    const text = (fixture.nativeElement as HTMLElement).textContent || '';
    expect(text).toContain('(HTTP 500: POST /api/prices/refresh)');
  });

  it('без критичных ошибок заголовок без текста в скобках', () => {
    summaryData = summary(null);
    const fixture = TestBed.createComponent(MonitoringComponent);
    fixture.detectChanges();

    const c = fixture.componentInstance;
    expect(c.criticalText).toBe('');
    const text = (fixture.nativeElement as HTMLElement).textContent || '';
    expect(text).not.toContain('(HTTP');
  });

  it('уровень success подписывается как «успех»', () => {
    const fixture = TestBed.createComponent(MonitoringComponent);
    fixture.detectChanges();
    expect(fixture.componentInstance.levelLabel('success')).toBe('успех');
  });

  it('«Пинг» проверяет сервисы, рисует результаты и просит обновить «свет»', () => {
    serviceStub.ping.and.returnValue(
      of({
        ok: false,
        checkedAt: new Date(2026, 9, 18, 11, 0, 0).toISOString(),
        checks: [
          { key: 'postgresql', label: 'PostgreSQL', severity: 'error' as const, ok: true, latencyMs: 3, detail: 'OK' },
          { key: 'moex', label: 'MOEX ISS', severity: 'warning' as const, ok: false, latencyMs: 5001, detail: 'HTTP 502' },
        ],
      })
    );
    const fixture = TestBed.createComponent(MonitoringComponent);
    fixture.detectChanges();

    const c = fixture.componentInstance;
    c.runPing();
    fixture.detectChanges();

    expect(serviceStub.ping).toHaveBeenCalled();
    expect(c.pingRunning).toBe(false);
    expect(c.pingResult?.checks.length).toBe(2);
    expect(c.pingCheckClass(true)).toBe('ping-ok');
    expect(c.pingCheckClass(false)).toBe('ping-fail');
    expect(serviceStub.notifyRefresh).toHaveBeenCalled();
    const text = (fixture.nativeElement as HTMLElement).textContent || '';
    expect(text).toContain('PostgreSQL');
    expect(text).toContain('MOEX ISS');
  });

  it('ошибка запроса «Пинг» показывается, но не роняет страницу', () => {
    serviceStub.ping.and.returnValue(throwError(() => new HttpErrorResponse({ status: 500 })));
    const fixture = TestBed.createComponent(MonitoringComponent);
    fixture.detectChanges();

    const c = fixture.componentInstance;
    c.runPing();
    fixture.detectChanges();

    expect(c.pingRunning).toBe(false);
    expect(c.pingError).toBeTruthy();
    expect(c.pingResult).toBeNull();
  });

  it('при потере связи показывает яркую плашку «НЕТ ПОДКЛЮЧЕНИЯ К PostgreSQL» и кнопку', () => {
    serviceStub.getErrors.and.returnValue(throwError(() => new HttpErrorResponse({ status: 500 })));
    const fixture = TestBed.createComponent(MonitoringComponent);
    fixture.detectChanges();

    const c = fixture.componentInstance;
    expect(c.pgDisconnected).toBeTrue();
    const el = fixture.nativeElement as HTMLElement;
    expect(el.querySelector('.pg-down-banner')).toBeTruthy();
    expect(el.textContent).toContain('НЕТ ПОДКЛЮЧЕНИЯ К PostgreSQL');
    const btn = el.querySelector('.pg-connect-btn') as HTMLButtonElement | null;
    expect(btn?.textContent).toContain('Попробовать подключиться');
  });

  it('«Попробовать подключиться» запрашивает пароль (по умолчанию 111) и вызывает API', () => {
    serviceStub.getErrors.and.returnValue(throwError(() => new HttpErrorResponse({ status: 500 })));
    serviceStub.connectPostgres.and.returnValue(
      of({ ok: true, host: 'localhost', port: 5432, databaseExists: true, envUpdated: true })
    );
    const fixture = TestBed.createComponent(MonitoringComponent);
    fixture.detectChanges();

    const c = fixture.componentInstance;
    expect(c.pgPassword).toBe('111');
    c.openPgConnect();
    fixture.detectChanges();

    const el = fixture.nativeElement as HTMLElement;
    expect(el.querySelector('input[type="password"]')).toBeTruthy();
    expect(el.textContent).toContain('Подключиться');

    c.submitPgConnect();
    fixture.detectChanges();

    expect(serviceStub.connectPostgres).toHaveBeenCalledWith('111', undefined);
    expect(c.pgConnectOpen).toBeFalse();
    expect(c.pgConnectSuccess).toContain('localhost:5432');
    expect(serviceStub.notifyRefresh).toHaveBeenCalled();
  });

  it('ошибка подключения к PostgreSQL отображается в диалоге', () => {
    serviceStub.connectPostgres.and.returnValue(
      throwError(() => new HttpErrorResponse({ status: 503, error: { error: 'ECONNREFUSED' } }))
    );
    const fixture = TestBed.createComponent(MonitoringComponent);
    fixture.detectChanges();

    const c = fixture.componentInstance;
    c.openPgConnect();
    c.submitPgConnect();
    fixture.detectChanges();

    expect(c.pgConnectRunning).toBeFalse();
    expect(c.pgConnectOpen).toBeTrue();
    expect(c.pgConnectError).toContain('ECONNREFUSED');
    expect((fixture.nativeElement as HTMLElement).textContent).toContain('ECONNREFUSED');
  });
});
