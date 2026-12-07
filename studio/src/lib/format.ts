export function formatPercent(value: number | undefined): string {
  if (value === undefined || !Number.isFinite(value) || value === 0) {
    return '0%';
  }
  if (value >= 10) return `${value.toFixed(0)}%`;
  if (value >= 1) return `${value.toFixed(1)}%`;
  return `${value.toFixed(2)}%`;
}
