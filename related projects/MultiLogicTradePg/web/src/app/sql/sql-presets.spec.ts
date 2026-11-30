import { SQL_PRESETS } from './sql-presets';

describe('SQL presets', () => {
  it('содержат проверку счёта FAKE 1 и баланса логики первым пунктом', () => {
    expect(SQL_PRESETS.length).toBeGreaterThan(9);
    const first = SQL_PRESETS[0];
    expect(first.title).toContain('FAKE 1');
    expect(first.sql).toContain('terminal_cash');
    expect(first.sql).toContain('current_balance');
  });

  it('состоят из одного читающего оператора', () => {
    for (const preset of SQL_PRESETS) {
      expect(/^\s*(SELECT|WITH|EXPLAIN)\b/i.test(preset.sql)).toBeTrue();
      expect(preset.sql.trim().endsWith(';')).toBeFalse();
      expect(preset.sql).not.toContain(';');
    }
  });

  it('не содержат команд изменения данных и ANALYZE', () => {
    const forbidden = /\b(INSERT|UPDATE|DELETE|DROP|ALTER|CREATE|TRUNCATE|ANALYZE|GRANT|COPY|SET)\b/i;
    for (const preset of SQL_PRESETS) {
      expect(forbidden.test(preset.sql)).toBeFalse();
    }
  });
});
