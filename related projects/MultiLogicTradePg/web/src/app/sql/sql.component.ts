import { Component } from '@angular/core';
import { CommonModule } from '@angular/common';
import { FormsModule } from '@angular/forms';
import { HttpErrorResponse } from '@angular/common/http';
import { SqlQueryResult, SqlService } from '../services/sql.service';
import { AppConfigService, apiErrorMessage } from '../services/app-config.service';
import { SqlPreset, SQL_PRESETS } from './sql-presets';

@Component({
  selector: 'app-sql',
  standalone: true,
  imports: [CommonModule, FormsModule],
  templateUrl: './sql.component.html',
  styleUrl: './sql.component.css',
})
export class SqlComponent {
  readonly presets = SQL_PRESETS;

  sqlText = SQL_PRESETS[0].sql;
  maxRows = 200;
  running = false;
  result: SqlQueryResult | null = null;
  error = '';
  selectedPresetId: string = SQL_PRESETS[0].id;

  constructor(
    private readonly sqlService: SqlService,
    private readonly appConfig: AppConfigService
  ) {}

  selectPreset(preset: SqlPreset): void {
    this.selectedPresetId = preset.id;
    this.sqlText = preset.sql;
    this.error = '';
  }

  run(): void {
    if (this.running || !this.sqlText.trim()) return;
    this.running = true;
    this.error = '';
    this.result = null;

    this.sqlService.execute(this.sqlText, this.maxRows).subscribe({
      next: (result) => {
        this.result = result;
        this.running = false;
      },
      error: (err: unknown) => {
        this.error = apiErrorMessage(this.appConfig.apiUrl, err, 'Не удалось выполнить SQL-запрос');
        if (!(err instanceof HttpErrorResponse) || err.status !== 0) {
          this.selectedPresetId = '';
        }
        this.running = false;
      },
    });
  }

  formatCell(value: unknown): string {
    if (value === null || value === undefined) return '—';
    if (typeof value === 'object') {
      try {
        return JSON.stringify(value);
      } catch {
        return String(value);
      }
    }
    return String(value);
  }
}
