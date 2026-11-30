import { Injectable } from '@angular/core';
import { HttpClient } from '@angular/common/http';
import { Observable } from 'rxjs';
import { AppConfigService } from './app-config.service';

export interface SqlQueryResult {
  ok: boolean;
  columns: string[];
  rows: unknown[][];
  rowCount: number;
  truncated: boolean;
  durationMs: number;
  maxRows: number;
}

@Injectable({ providedIn: 'root' })
export class SqlService {
  constructor(
    private readonly http: HttpClient,
    private readonly appConfig: AppConfigService
  ) {}

  execute(sql: string, maxRows: number): Observable<SqlQueryResult> {
    return this.http.post<SqlQueryResult>(`${this.appConfig.apiUrl}/sql/query`, {
      sql,
      maxRows,
    });
  }
}
