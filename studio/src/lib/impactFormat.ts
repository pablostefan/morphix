import type { ImpactPrState, ImpactRiskLevel } from '../types/morphix';

export function formatRelativeDate(iso: string): string {
  if (!iso) return '—';
  const parsed = Date.parse(iso);
  if (Number.isNaN(parsed)) return iso;
  const diffHours = Math.max(0, Math.round((Date.now() - parsed) / 3600000));
  if (diffHours < 1) return '<1h';
  if (diffHours < 24) return `${diffHours}h`;
  const days = Math.round(diffHours / 24);
  return `${days}d`;
}

export function riskTone(
  level: ImpactRiskLevel,
): 'danger' | 'warning' | 'success' {
  if (level === 'high') return 'danger';
  if (level === 'medium') return 'warning';
  return 'success';
}

export function riskLabelKey(level: ImpactRiskLevel): string {
  if (level === 'high') return 'High';
  if (level === 'medium') return 'Medium';
  return 'Low';
}

export function prStateTone(state: ImpactPrState): 'info' | 'success' | 'muted' {
  if (state === 'open') return 'info';
  if (state === 'merged') return 'success';
  return 'muted';
}
