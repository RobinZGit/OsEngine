import { ComponentFixture, TestBed } from '@angular/core/testing';
import { of } from 'rxjs';
import { TrainerComponent } from './trainer.component';
import { ReferencesService } from '../services/references.service';
import { SecuritiesService } from '../services/securities.service';

describe('TrainerComponent (export-only)', () => {
  let fixture: ComponentFixture<TrainerComponent>;
  let component: TrainerComponent;
  let secApi: jasmine.SpyObj<SecuritiesService>;
  let refsApi: jasmine.SpyObj<ReferencesService>;

  beforeEach(async () => {
    secApi = jasmine.createSpyObj<SecuritiesService>('SecuritiesService', [
      'getTimeframes', 'getSecurities', 'getPrices',
    ]);
    refsApi = jasmine.createSpyObj<ReferencesService>('ReferencesService', ['getExchanges']);
    refsApi.getExchanges.and.returnValue(of([{ id: 1, name: 'МосБиржа' } as any]));
    secApi.getTimeframes.and.returnValue(of([{ id: 2, tf: '5m', sec: 300 }, { id: 1, tf: '1m', sec: 60 }] as any));
    secApi.getSecurities.and.callFake((_exchangeId: number, kind: string) => {
      const data: Record<string, any[]> = {
        stock: [{ id: 10, name: 'Сбербанк' }, { id: 11, name: 'Газпром' }],
        futures: [{ id: 20, name: 'RTS-6.26' }],
        other: [{ id: 30, name: 'USD/RUB' }],
        bond: [{ id: 40, name: 'ОФЗ 26238' }],
      };
      return of(data[kind] ?? []);
    });
    secApi.getPrices.and.returnValue(of([]));

    await TestBed.configureTestingModule({
      imports: [TrainerComponent],
      providers: [
        { provide: SecuritiesService, useValue: secApi },
        { provide: ReferencesService, useValue: refsApi },
      ],
    }).compileComponents();

    fixture = TestBed.createComponent(TrainerComponent);
    component = fixture.componentInstance;
    fixture.detectChanges();
  });

  it('loads exchanges, timeframes and securities grouped by kind', () => {
    expect(component.exchanges.length).toBe(1);
    expect(component.timeframes.map(t => t.id)).toEqual([1, 2]);
    expect(component.groups.map(g => g.label)).toEqual([
      'Акции', 'Фьючерсы', 'Валюта / Золото / Другое', 'Облигации',
    ]);
    expect(component.groups[0].items.map(s => s.name)).toEqual(['Газпром', 'Сбербанк']);
    expect(component.options.length).toBe(5);
    expect(component.groups[0].expanded).toBeTrue();
    expect(component.groups[1].expanded).toBeFalse();
  });

  it('selects and clears a whole group with its "Выбрать все" checkbox', () => {
    const stocks = component.groups[0];
    component.toggleGroupSelectAll(stocks, true);
    expect(component.selectedCount).toBe(2);
    expect(component.groupAllSelected(stocks)).toBeTrue();
    expect(component.groupSelectedCount(stocks)).toBe(2);

    component.toggleGroupSelectAll(stocks, false);
    expect(component.selectedCount).toBe(0);
    expect(component.groupAllSelected(stocks)).toBeFalse();
  });

  it('toggles individual securities and the global select-all', () => {
    component.toggleSecurity(10, true);
    expect(component.selectedCount).toBe(1);
    expect(component.selectedIds.has(10)).toBeTrue();
    component.toggleSecurity(10, false);
    expect(component.selectedCount).toBe(0);

    component.toggleSelectAll();
    expect(component.selectedCount).toBe(component.options.length);
    expect(component.allSelected()).toBeTrue();
    component.toggleSelectAll();
    expect(component.selectedCount).toBe(0);
  });

  it('expands and collapses groups', () => {
    component.expandAll(true);
    expect(component.groups.every(g => g.expanded)).toBeTrue();
    component.expandAll(false);
    expect(component.groups.every(g => g.expanded)).toBeFalse();
    component.toggleGroup(component.groups[1]);
    expect(component.groups[1].expanded).toBeTrue();
  });

  it('drops bare numeric names and falls back to #id', () => {
    expect(component['cleanSecurityName']('')).toBe('');
    expect(component['cleanSecurityName']('12345')).toBe('');
    expect(component['cleanSecurityName']('Инструмент 42')).toBe('');
    expect(component['cleanSecurityName']('АЛРОСА')).toBe('АЛРОСА');
  });

  it('does not keep stale selection when the exchange changes', () => {
    component.toggleSecurity(10, true);
    component.onExchangeChange();
    expect(component.selectedCount).toBe(0);
    expect(secApi.getSecurities).toHaveBeenCalledTimes(8);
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

  it('builds and downloads a standalone export HTML for selected securities', async () => {
    secApi.getPrices.and.callFake((_secId: number, tfId: number) =>
      of(Array.from({ length: 10 }, (_, i) => ({
        dt: `2026-01-01 10:${String(i).padStart(2, '0')}:00`,
        open_price: 100 + i, high_price: 102 + i, low_price: 99 + i,
        close_price: 101 + i, volume: 1000,
      }))) as any
    );
    const buildSpy = spyOn(window, 'fetch').and.returnValue(
      Promise.resolve({ ok: false, status: 404 } as any)
    );
    let capturedBlob: Blob | null = null;
    const createUrlSpy = spyOn(URL, 'createObjectURL').and.callFake((blob: Blob | MediaSource) => {
      capturedBlob = blob as Blob;
      return 'blob:trainer-html';
    });
    spyOn(URL, 'revokeObjectURL').and.stub();
    const clickSpy = spyOn(HTMLAnchorElement.prototype, 'click').and.stub();

    component.toggleSecurity(10, true);
    await component.exportTrainerHtml();

    expect(buildSpy).toHaveBeenCalled();
    expect(createUrlSpy).toHaveBeenCalled();
    expect(clickSpy).toHaveBeenCalled();
    expect(component.exporting).toBeFalse();
    expect(component.loadingError).toBeNull();
    expect(capturedBlob).toBeTruthy();
    const downloadedHtml = await capturedBlob!.text();
    expect(downloadedHtml).toContain('Сбербанк');
    expect(downloadedHtml).toContain('const DATA = ');
    expect(downloadedHtml).toContain('"signalTpAuto":true');
    expect(downloadedHtml).toContain('"signalSlAuto":true');
    expect(downloadedHtml).toContain('"signalTpTrail":false');
    expect(downloadedHtml).toContain('"signalSlTrail":true');
    expect(downloadedHtml.length).toBeGreaterThan(1000);
  });

  it('keeps the export button above the securities picker and omits redundant auto TP/SL checkboxes', () => {
    const el = fixture.nativeElement as HTMLElement;
    expect(el.textContent).not.toContain('Авто TP');
    expect(el.textContent).not.toContain('Авто SL');
    const exportBtn = el.querySelector('.action-card .btn-primary')!;
    const picker = el.querySelector('.picker-card')!;
    expect(exportBtn).toBeTruthy();
    expect(picker).toBeTruthy();
    expect(exportBtn.compareDocumentPosition(picker) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
  });

  it('requires at least one selected security to export', async () => {
    const clickSpy = spyOn(HTMLAnchorElement.prototype, 'click').and.stub();
    await component.exportTrainerHtml();
    expect(clickSpy).not.toHaveBeenCalled();
    expect(component.loadingError).toContain('Выберите хотя бы одну бумагу');
  });
});
