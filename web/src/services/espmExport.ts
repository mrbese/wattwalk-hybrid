/**
 * Generates EPA Portfolio Manager (ESPM) property CSV and per-meter TSV clipboard exports
 * with spreadsheet formula-injection neutralization and excluded sewer/fire filtering.
 */

import type { EBEWEBuilding } from '../types/ebewe';

function neutralizeFormulaPrefix(s: string): string {
  return /^[=+\-@\t\r]/.test(s) ? `'${s}` : s;
}

function csvEscape(value: string | number): string {
  const raw = typeof value === 'number' ? String(value) : neutralizeFormulaPrefix(String(value));
  if (raw.includes(',') || raw.includes('"') || raw.includes('\n') || raw.includes('\r')) {
    return `"${raw.replace(/"/g, '""')}"`;
  }
  return raw;
}

function tsvCell(value: string): string {
  const clean = value.replace(/[\t\r\n]+/g, ' ').trim();
  return neutralizeFormulaPrefix(clean);
}

export function buildPropertyCSV(building: EBEWEBuilding): string {
  const headers = [
    'Property Name',
    'Address 1',
    'City',
    'State',
    'Postal Code',
    'Country',
    'Primary Function',
    'Year Built',
    'ESPM Gross Floor Area (sq ft)',
    'CBC Gross Floor Area (sq ft)',
    'Occupancy (%)',
    'Los Angeles Building ID',
  ];
  const row = [
    csvEscape(building.buildingName),
    csvEscape(building.address),
    'Los Angeles',
    'CA',
    csvEscape(building.postalCode),
    'US',
    csvEscape(building.primaryType),
    building.yearBuilt,
    building.espmGrossSqFt,
    building.cbcGrossSqFt,
    building.occupancyPercent,
    csvEscape(building.normalizedBuildingID),
  ];
  return `${headers.join(',')}\n${row.join(',')}\n`;
}

export function buildMeterTSVs(
  building: EBEWEBuilding
): Array<{ title: string; rowCount: number; tsv: string }> {
  const active = building.billEntries.filter((b) => !b.isExcludedSewerOrFire);
  const groups = new Map<string, typeof active>();
  for (const row of active) {
    const key = `${row.provider} | ${row.meterNumber} (${row.unit})`;
    const list = groups.get(key) ?? [];
    list.push(row);
    groups.set(key, list);
  }
  return Array.from(groups.entries()).map(([title, rows]) => {
    const sorted = [...rows].sort((a, b) => a.startDate.localeCompare(b.startDate));
    const lines = [
      'Start Date\tEnd Date\tUsage\tCost\tEstimation',
      ...sorted.map(
        (r) =>
          `${tsvCell(r.startDate)}\t${tsvCell(r.endDate)}\t${r.usage.toFixed(2)}\t${r.costUSD.toFixed(2)}\t${r.isEstimated ? 'Yes' : 'No'}`
      ),
    ];
    return { title, rowCount: sorted.length, tsv: lines.join('\n') };
  });
}

export function downloadCSV(filename: string, content: string): void {
  const safeName = filename.replace(/[^a-zA-Z0-9._-]/g, '_');
  const blob = new Blob([content], { type: 'text/csv;charset=utf-8;' });
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url;
  a.download = safeName;
  a.click();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}
