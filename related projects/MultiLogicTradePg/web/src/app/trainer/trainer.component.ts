import {
  ChangeDetectionStrategy,
  ChangeDetectorRef,
  Component,
  OnDestroy,
  OnInit,
  inject,
} from '@angular/core';
import { CommonModule } from '@angular/common';
import { FormsModule } from '@angular/forms';
import { firstValueFrom, forkJoin } from 'rxjs';
import { ExchangeRow } from '../models/lookup.model';
import { PriceCandle, SecurityRow, TimeframeRow } from '../models/market.model';
import { ReferencesService } from '../services/references.service';
import { SecuritiesService } from '../services/securities.service';
import { assetUrl } from '../shared/asset-url';
import {
  ExportIndicatorInstance,
  ExportSecurityData,
  TrainerExportData,
  buildExportTfData,
  buildTrainerExportHtml,
} from './trainer-export';

type SecurityKind = 'stock' | 'futures' | 'other' | 'bond';

interface SecurityOption {
  id: number;
  name: string;
  kind: SecurityKind;
  prefix: string | null;
}

interface SecurityGroup {
  key: SecurityKind;
  label: string;
  items: SecurityOption[];
  expanded: boolean;
}

const GROUP_DEFS: Array<{ key: SecurityKind; label: string }> = [
  { key: 'stock', label: 'Акции' },
  { key: 'futures', label: 'Фьючерсы' },
  { key: 'other', label: 'Валюта / Золото / Другое' },
  { key: 'bond', label: 'Облигации' },
];

@Component({
  selector: 'app-trainer',
  standalone: true,
  imports: [CommonModule, FormsModule],
  templateUrl: './trainer.component.html',
  styleUrl: './trainer.component.css',
  changeDetection: ChangeDetectionStrategy.OnPush,
})
export class TrainerComponent implements OnInit, OnDestroy {
  private readonly securitiesApi = inject(SecuritiesService);
  private readonly refsApi = inject(ReferencesService);
  private readonly cdr = inject(ChangeDetectorRef);

  exchanges: ExchangeRow[] = [];
  exchangeId: number | null = null;
  timeframes: TimeframeRow[] = [];
  timeframeId: number | null = null;
  groups: SecurityGroup[] = [];
  options: SecurityOption[] = [];
  private optionById = new Map<number, SecurityOption>();
  securitiesLoading = false;

  selectedIds = new Set<number>();
  readonly speedOptions = [
    { label: 'Макс (0.02 сек)', value: 20 },
    { label: '0.05 сек', value: 50 },
    { label: '0.1 сек', value: 100 },
    { label: '0.25 сек', value: 250 },
    { label: '0.5 сек', value: 500 },
    { label: '1 сек', value: 1000 },
    { label: '2 сек', value: 2000 },
    { label: '3 сек', value: 3000 },
  ];

  commissionPct = 0.05;
  executionDelaySec = 30;
  depositPct = 10;
  speedMs = 1000;
  signalTpPct = 1;
  signalSlPct = 0.5;

  exporting = false;
  exportStatus = '';
  exportProgress = 0;
  apkDownloading = false;
  loadingError: string | null = null;
  private exportCancelled = false;
  private exportCancelRejectors: Array<(err: Error) => void> = [];
  private statusTimer: ReturnType<typeof setTimeout> | null = null;

  get selectedCount(): number {
    return this.selectedIds.size;
  }

  ngOnInit(): void {
    this.loadLookups();
  }

  ngOnDestroy(): void {
    this.cancelExport();
    if (this.statusTimer) clearTimeout(this.statusTimer);
  }

  private loadLookups(): void {
    forkJoin({
      exchanges: this.refsApi.getExchanges(),
      timeframes: this.securitiesApi.getTimeframes(),
    }).subscribe({
      next: ({ exchanges, timeframes }) => {
        this.exchanges = exchanges ?? [];
        this.timeframes = (timeframes ?? []).slice().sort((a, b) => a.sec - b.sec);
        this.exchangeId = this.exchanges.find((e: any) => e.is_active)?.id ?? this.exchanges[0]?.id ?? null;
        this.timeframeId = this.timeframes.find(t => t.sec === 60)?.id ?? this.timeframes[0]?.id ?? null;
        this.cdr.markForCheck();
        this.loadSecurities();
      },
      error: (err) => {
        console.error('Trainer export lookups load error', err);
        this.loadingError = 'Не удалось загрузить биржи и таймфреймы';
        this.cdr.markForCheck();
      },
    });
  }

  private loadSecurities(): void {
    if (this.exchangeId == null) return;
    this.securitiesLoading = true;
    this.loadingError = null;
    this.cdr.markForCheck();
    const kinds = GROUP_DEFS.map(g => g.key);
    forkJoin(kinds.map(kind => this.securitiesApi.getSecurities(this.exchangeId!, kind))).subscribe({
      next: (lists) => {
        const seen = new Set<number>();
        const byKind = new Map<SecurityKind, SecurityOption[]>();
        for (let i = 0; i < kinds.length; i++) {
          const kind = kinds[i];
          const items: SecurityOption[] = [];
          for (const sec of (lists[i] ?? [])) {
            if (sec?.id == null || seen.has(sec.id)) continue;
            const name = this.cleanSecurityName(sec.name) || this.cleanSecurityName((sec as any).prefix) || `#${sec.id}`;
            seen.add(sec.id);
            items.push({ id: sec.id, name, kind, prefix: (sec as any).prefix ?? null });
          }
          items.sort((a, b) => a.name.localeCompare(b.name, 'ru'));
          byKind.set(kind, items);
        }
        this.groups = GROUP_DEFS.map((g, i) => ({
          key: g.key,
          label: g.label,
          items: byKind.get(g.key) ?? [],
          expanded: i === 0,
        }));
        this.options = this.groups.flatMap(g => g.items);
        this.optionById = new Map(this.options.map(o => [o.id, o]));
        const kept = Array.from(this.selectedIds).filter(id => this.optionById.has(id));
        this.selectedIds = new Set(kept);
        this.securitiesLoading = false;
        this.cdr.markForCheck();
      },
      error: (err) => {
        console.error('Trainer export securities load error', err);
        this.loadingError = 'Не удалось загрузить список бумаг';
        this.securitiesLoading = false;
        this.cdr.markForCheck();
      },
    });
  }

  onExchangeChange(): void {
    this.selectedIds = new Set();
    this.groups = [];
    this.options = [];
    this.optionById = new Map();
    this.loadSecurities();
  }

  toggleGroup(group: SecurityGroup): void {
    group.expanded = !group.expanded;
    this.cdr.markForCheck();
  }

  expandAll(expanded: boolean): void {
    for (const g of this.groups) g.expanded = expanded;
    this.cdr.markForCheck();
  }

  groupSelectedCount(group: SecurityGroup): number {
    let n = 0;
    for (const item of group.items) if (this.selectedIds.has(item.id)) n++;
    return n;
  }

  groupAllSelected(group: SecurityGroup): boolean {
    return group.items.length > 0 && group.items.every(o => this.selectedIds.has(o.id));
  }

  toggleGroupSelectAll(group: SecurityGroup, checked: boolean): void {
    const next = new Set(this.selectedIds);
    for (const item of group.items) {
      if (checked) next.add(item.id); else next.delete(item.id);
    }
    this.selectedIds = next;
    this.cdr.markForCheck();
  }

  allSelected(): boolean {
    return this.options.length > 0 && this.options.every(o => this.selectedIds.has(o.id));
  }

  toggleSelectAll(): void {
    this.selectedIds = this.allSelected() ? new Set() : new Set(this.options.map(o => o.id));
    this.cdr.markForCheck();
  }

  toggleSecurity(id: number, checked: boolean): void {
    const next = new Set(this.selectedIds);
    if (checked) next.add(id); else next.delete(id);
    this.selectedIds = next;
    this.cdr.markForCheck();
  }

  /** Приводит имя бумаги к читаемому виду: отбрасывает пустые значения и голые ID. */
  private cleanSecurityName(name: unknown): string {
    const s = String(name ?? '').trim();
    if (!s) return '';
    if (/^\d+$/.test(s)) return '';
    if (/^Инструмент\s+\d+$/i.test(s)) return '';
    return s;
  }

  cancelExport(): void {
    if (!this.exporting) return;
    this.exportCancelled = true;
    this.exportStatus = 'Отмена…';
    const err = new Error('EXPORT_CANCELLED');
    for (const fn of this.exportCancelRejectors.splice(0)) {
      try { fn(err); } catch { /* ignore */ }
    }
    this.cdr.markForCheck();
  }

  private throwIfExportCancelled(): void {
    if (this.exportCancelled) throw new Error('EXPORT_CANCELLED');
  }

  private guardExport<T>(p: Promise<T>): Promise<T> {
    this.throwIfExportCancelled();
    return new Promise<T>((resolve, reject) => {
      let done = false;
      const rej = (e: any) => {
        if (done) return;
        done = true;
        this.exportCancelRejectors = this.exportCancelRejectors.filter(x => x !== rej);
        reject(e);
      };
      this.exportCancelRejectors.push(rej);
      p.then(
        v => { if (done) return; done = true; this.exportCancelRejectors = this.exportCancelRejectors.filter(x => x !== rej); resolve(v); },
        e => { if (done) return; done = true; this.exportCancelRejectors = this.exportCancelRejectors.filter(x => x !== rej); reject(e); },
      );
    });
  }

  private async cancellableSleep(ms: number): Promise<void> {
    const step = 250;
    let remaining = ms;
    while (remaining > 0) {
      this.throwIfExportCancelled();
      await this.guardExport(new Promise<void>(r => setTimeout(r, Math.min(step, remaining))));
      remaining -= step;
    }
  }

  /** Скачивает APK-оболочку для Android (WebView + foreground-сервис + wake lock). */
  async downloadTrainerApk(): Promise<void> {
    if (this.apkDownloading) return;
    this.apkDownloading = true;
    this.loadingError = null;
    this.cdr.markForCheck();
    try {
      const url = new URL('assets/apk/multilogic-trainer.apk', document.baseURI).toString();
      const response = await fetch(url, { cache: 'no-store' });
      if (!response.ok) throw new Error(`HTTP ${response.status}`);
      const blob = await response.blob();
      const objectUrl = URL.createObjectURL(blob);
      const a = document.createElement('a');
      a.href = objectUrl;
      a.download = 'MultiLogicTrainer.apk';
      document.body.appendChild(a);
      a.click();
      a.remove();
      setTimeout(() => URL.revokeObjectURL(objectUrl), 5000);
      this.showStatus('APK для Android скачан');
    } catch (err) {
      console.error('Trainer APK download error', err);
      this.loadingError = 'Не удалось скачать APK для Android';
    } finally {
      this.apkDownloading = false;
      this.cdr.markForCheck();
    }
  }

  async exportTrainerHtml(): Promise<void> {
    if (this.exporting) return;
    const targetIds = Array.from(this.selectedIds).filter(id => this.optionById.has(id));
    if (targetIds.length === 0) { this.loadingError = 'Выберите хотя бы одну бумагу для экспорта'; this.cdr.markForCheck(); return; }
    if (!this.timeframes.length) { this.loadingError = 'Нет таймфреймов для экспорта'; this.cdr.markForCheck(); return; }

    this.exporting = true;
    this.exportCancelled = false;
    this.exportCancelRejectors = [];
    this.exportProgress = 0;
    this.exportStatus = 'Подготовка…';
    this.loadingError = null;
    if (this.statusTimer) clearTimeout(this.statusTimer);
    this.cdr.markForCheck();

    try {
      const PRICE_PAGE = 500; // /api/prices отдаёт максимум 500 строк за запрос
      const MIN_BASE_CAP = 6000; // достаточно для ~1200 5m-свечей
      const tfs = this.timeframes.slice().sort((a, b) => b.sec - a.sec);
      const securities: ExportSecurityData[] = [];
      const exchangeName = this.exchanges.find(e => e.id === this.exchangeId)?.name ?? '';
      const baseTf = this.timeframes.find(t => t.sec === 60) ?? this.timeframes[0] ?? null;
      const canUseBase = !!baseTf && baseTf.sec === 60;

      for (let si = 0; si < targetIds.length; si++) {
        this.throwIfExportCancelled();
        const secId = targetIds[si];
        const secName = this.optionById.get(secId)?.name ?? `#${secId}`;
        const byTf: ExportSecurityData['byTf'] = {};
        const includedTfs: ExportSecurityData['timeframes'] = [];
        const secBaseProgress = (si / Math.max(1, targetIds.length)) * 100;
        const secSlice = 100 / Math.max(1, targetIds.length);
        let baseCandles: PriceCandle[] = [];

        if (canUseBase && baseTf) {
          const maxBaseCap = Math.min(20000, Math.max(...tfs.map(tf => Math.max(260, Math.round((1200 * 300) / Math.max(1, tf.sec))) * Math.max(1, Math.round(tf.sec / 60)))));
          this.exportStatus = `${secName}: 1m загрузка...${targetIds.length > 1 ? ` [${si + 1}/${targetIds.length}]` : ''}`;
          this.cdr.markForCheck();
          try {
            let before: string | undefined = undefined;
            while (baseCandles.length < maxBaseCap) {
              this.throwIfExportCancelled();
              const batch: PriceCandle[] = await this.guardExport(firstValueFrom(this.securitiesApi.getPrices(secId, baseTf.id, PRICE_PAGE, before))) ?? [];
              const rows: PriceCandle[] = batch.map(normalizeCandle);
              if (!rows.length) break;
              rows.sort((a, b) => dtToMs(a.dt) - dtToMs(b.dt));
              const firstDt = rows[0].dt;
              if (before && firstDt === before) break;
              const existing = new Set(baseCandles.map(c => c.dt));
              const merged = rows.filter(r => !existing.has(r.dt)).concat(baseCandles);
              merged.sort((a, b) => dtToMs(a.dt) - dtToMs(b.dt));
              baseCandles = merged;
              before = firstDt;
              this.exportProgress = Math.round(secBaseProgress + secSlice * 0.6 * Math.min(1, baseCandles.length / Math.max(1, MIN_BASE_CAP)));
              this.cdr.markForCheck();
              if (rows.length < PRICE_PAGE) break;
            }
          } catch (e) {
            console.warn('Export: failed to load 1m base', secId, e);
          }
          this.exportProgress = Math.round(secBaseProgress + secSlice * 0.6);
          this.cdr.markForCheck();
        }

        for (let i = 0; i < tfs.length; i++) {
          this.throwIfExportCancelled();
          const tf = tfs[i];
          this.exportStatus = `${secName}: ${tf.tf} сборка (${i + 1}/${tfs.length})${targetIds.length > 1 ? ` [${si + 1}/${targetIds.length}]` : ''}`;
          this.cdr.markForCheck();
          await this.cancellableSleep(0);
          const cap = Math.max(260, Math.round((1200 * 300) / Math.max(1, tf.sec)));
          let candles: PriceCandle[] = [];

          if (canUseBase && baseCandles.length > 0 && tf.sec >= 60 && tf.sec % 60 === 0) {
            const resampled = tf.sec === 60 ? baseCandles.slice() : resampleCandles(baseCandles, tf.sec);
            candles = resampled.length > cap ? resampled.slice(resampled.length - cap) : resampled;
          }

          if (candles.length === 0) {
            try {
              let before: string | undefined = undefined;
              while (candles.length < cap) {
                this.throwIfExportCancelled();
                const batch: PriceCandle[] = await this.guardExport(firstValueFrom(this.securitiesApi.getPrices(secId, tf.id, PRICE_PAGE, before))) ?? [];
                const rows: PriceCandle[] = batch.map(normalizeCandle);
                if (!rows.length) break;
                rows.sort((a, b) => dtToMs(a.dt) - dtToMs(b.dt));
                const firstDt = rows[0].dt;
                if (before && firstDt === before) break;
                const existing = new Set(candles.map(c => c.dt));
                const merged = rows.filter(r => !existing.has(r.dt)).concat(candles);
                merged.sort((a, b) => dtToMs(a.dt) - dtToMs(b.dt));
                candles = merged;
                before = firstDt;
                if (rows.length < PRICE_PAGE) break;
              }
            } catch (e) {
              console.warn('Export: failed to load prices', secId, tf.tf, e);
            }
            if (candles.length > cap) candles = candles.slice(candles.length - cap);
          }

          if (candles.length > 0) {
            this.exportStatus = `${secName}: ${tf.tf} (${i + 1}/${tfs.length})${targetIds.length > 1 ? ` [${si + 1}/${targetIds.length}]` : ''}`;
            this.cdr.markForCheck();
            await this.cancellableSleep(0);
            byTf[String(tf.id)] = buildExportTfData(tf.id, tf.tf, tf.sec, candles);
            includedTfs.push({ id: tf.id, tf: tf.tf, sec: tf.sec });
          }
          this.exportProgress = Math.round(secBaseProgress + secSlice * (0.6 + 0.4 * ((i + 1) / Math.max(1, tfs.length))));
        }

        const tfsMeta = tfs.map(tf => ({ id: tf.id, tf: tf.tf, sec: tf.sec }));
        const usableTfs = includedTfs.length > 0 ? includedTfs : tfsMeta;
        const defaultTfId = this.timeframeId ?? this.timeframes[0]?.id ?? null;
        const secOpt = this.optionById.get(secId);
        securities.push({
          id: secId, name: secName, exchangeName,
          prefix: secOpt?.prefix ?? null,
          kind: secOpt?.kind ?? null,
          timeframes: usableTfs, byTf,
          defaultTfId: usableTfs.some(t => t.id === defaultTfId) ? defaultTfId : (usableTfs[0]?.id ?? null),
        });
      }

      if (!securities.length || securities.every(s => Object.keys(s.byTf).length === 0)) {
        this.loadingError = 'Нет загруженных цен для экспорта выбранных бумаг';
        return;
      }

      this.exportStatus = 'Сборка HTML…';
      this.cdr.markForCheck();
      await this.cancellableSleep(0);

      let buildInfo: { version?: string; build?: number; built?: string; git?: string } | undefined;
      try {
        const resp = await this.guardExport(fetch(assetUrl('assets/version.json')));
        if (resp && resp.ok) {
          const vi: any = await resp.json();
          buildInfo = {
            version: vi?.version != null ? String(vi.version) : undefined,
            build: vi?.build != null && !Number.isNaN(Number(vi.build)) ? Number(vi.build) : undefined,
            built: vi?.built != null ? String(vi.built) : undefined,
            git: vi?.git != null ? String(vi.git) : undefined,
          };
        }
      } catch {
        // version.json may be unavailable in dev; export still works without build stamp
      }

      const defaultIndicators: ExportIndicatorInstance[] = [
        { uid: 'ind-KELTNER-20-0', type: 'KELTNER', period: 20, color: '#2563eb' },
      ];
      const depositFraction = Number(this.depositPct) > 0 ? Number(this.depositPct) / 100 : 0.1;
      const data: TrainerExportData = {
        version: 3,
        exportedAt: new Date().toISOString(),
        securities,
        defaultSecurityId: securities[0].id,
        defaultIndicators,
        defaults: {
          commissionPct: Number(this.commissionPct) || 0,
          executionDelaySec: Math.max(0, Math.floor(Number(this.executionDelaySec) || 0)),
          speedMs: Number(this.speedMs) || 1000,
          signalTpPct: Number(this.signalTpPct) || 0,
          signalSlPct: Number(this.signalSlPct) || 0,
          signalTpAuto: true,
          signalSlAuto: true,
          signalTpTrail: false,
          signalSlTrail: true,
          depositFraction,
        },
        buildInfo,
      };

      const html = buildTrainerExportHtml(data);
      const blob = new Blob([html], { type: 'text/html;charset=utf-8' });
      const url = URL.createObjectURL(blob);
      const a = document.createElement('a');
      const safe = (securities.length === 1 ? securities[0].name : `trainer_${securities.length}_securities`).replace(/[^\w\u0400-\u04FF.-]+/g, '_').slice(0, 60);
      a.href = url;
      a.download = `trainer_${safe}.html`;
      document.body.appendChild(a);
      a.click();
      a.remove();
      setTimeout(() => URL.revokeObjectURL(url), 5000);
      this.showStatus(`Готово: ${securities.length} бум., ${securities.reduce((n, s) => n + s.timeframes.length, 0)} ТФ`);
    } catch (err: any) {
      if (err?.message === 'EXPORT_CANCELLED') {
        this.showStatus('Экспорт отменён');
      } else {
        console.error('Trainer export error', err);
        this.loadingError = err?.message || 'Ошибка экспорта тренажёра';
      }
    } finally {
      this.exportCancelRejectors = [];
      this.exporting = false;
      this.exportProgress = 0;
      this.exportCancelled = false;
      this.cdr.markForCheck();
    }
  }

  private showStatus(text: string): void {
    this.exportStatus = text;
    if (this.statusTimer) clearTimeout(this.statusTimer);
    this.statusTimer = setTimeout(() => {
      if (!this.exporting) { this.exportStatus = ''; this.cdr.markForCheck(); }
    }, 5000);
  }
}

function toNum(v: unknown): number {
  const n = typeof v === 'number' ? v : Number(v);
  return Number.isFinite(n) ? n : 0;
}

function normalizeCandle(c: PriceCandle): PriceCandle {
  return {
    ...c,
    open_price: toNum(c.open_price),
    high_price: toNum(c.high_price),
    low_price: toNum(c.low_price),
    close_price: toNum(c.close_price),
    volume: toNum(c.volume),
  };
}

function resampleCandles(base: PriceCandle[], tfSec: number): PriceCandle[] {
  if (tfSec <= 60 || base.length === 0) return base.slice();
  const bucketMs = tfSec * 1000;
  const out: PriceCandle[] = [];
  let cur: PriceCandle | null = null;
  let curBucket = -1;
  for (const c of base) {
    const ms = dtToMs(c.dt);
    if (!ms) continue;
    const bucket = Math.floor(ms / bucketMs) * bucketMs;
    if (!cur || bucket !== curBucket) {
      if (cur) out.push(cur);
      curBucket = bucket;
      cur = {
        ...c,
        dt: new Date(bucket).toISOString(),
        open_price: c.open_price,
        high_price: c.high_price,
        low_price: c.low_price,
        close_price: c.close_price,
        volume: c.volume ?? 0,
      };
    } else {
      if (c.high_price > cur.high_price) cur.high_price = c.high_price;
      if (c.low_price < cur.low_price) cur.low_price = c.low_price;
      cur.close_price = c.close_price;
      cur.volume = (cur.volume ?? 0) + (c.volume ?? 0);
      cur.dt = c.dt;
    }
  }
  if (cur) out.push(cur);
  return out;
}

function dtToMs(dt: string): number {
  const t = Date.parse(String(dt).replace(' ', 'T'));
  return Number.isFinite(t) ? t : 0;
}
