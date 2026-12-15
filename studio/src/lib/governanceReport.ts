export type GovernanceRule = 'color' | 'spacing' | 'style' | 'equivalent' | 'deprecated';
export interface GovernanceModule {
  path: string;
  files: number;
  usages: number;
  candidates: number;
  team?: string;
  deprecated?: number;
  delta?: { usages: number; candidates: number };
}
export interface GovernanceFinding {
  module: string;
  file: string;
  line: number;
  column: number;
  rule: GovernanceRule;
  value: string;
  replacement?: string;
}
export interface GovernanceReport {
  schemaVersion: 1;
  scope: string;
  label: string;
  policyHash: string;
  baseLabel?: string;
  modules: GovernanceModule[];
  findings: GovernanceFinding[];
}
export interface GovernanceHistory {
  schemaVersion: 1;
  reports: GovernanceReport[];
}
const obj = (v: unknown): v is Record<string, unknown> =>
  v !== null && typeof v === 'object' && !Array.isArray(v);
const str = (v: unknown): v is string => typeof v === 'string' && v.trim().length > 0;
const int = (v: unknown): v is number => Number.isSafeInteger(v);
const count = (v: unknown): v is number => int(v) && v >= 0;
const pos = (v: unknown): v is number => int(v) && v > 0;
const rules = new Set(['color', 'spacing', 'style', 'equivalent', 'deprecated']);
function isReport(v: unknown): v is GovernanceReport {
  if (
    !obj(v) ||
    v.schemaVersion !== 1 ||
    typeof v.scope !== 'string' ||
    !str(v.label) ||
    !str(v.policyHash) ||
    !/^[a-f0-9]{64}$/.test(v.policyHash) ||
    (v.baseLabel !== undefined && !str(v.baseLabel)) ||
    !Array.isArray(v.modules) ||
    !v.modules.length ||
    !Array.isArray(v.findings)
  )
    return false;
  const paths = new Set<string>();
  for (const m of v.modules) {
    if (
      !obj(m) ||
      !str(m.path) ||
      paths.has(m.path) ||
      !count(m.files) ||
      !count(m.usages) ||
      !count(m.candidates) ||
      (m.team !== undefined && !str(m.team)) ||
      (m.deprecated !== undefined && !count(m.deprecated))
    )
      return false;
    if (m.delta !== undefined && (!obj(m.delta) || !int(m.delta.usages) || !int(m.delta.candidates)))
      return false;
    if ((m.delta !== undefined) !== (v.baseLabel !== undefined)) return false;
    paths.add(m.path);
  }
  const hasDeprecated = v.modules[0].deprecated !== undefined;
  if (!v.modules.every((m) => (m.deprecated !== undefined) === hasDeprecated)) return false;
  const valid = v.findings.every(
    (f: unknown) =>
      obj(f) &&
      str(f.module) &&
      paths.has(f.module) &&
      str(f.file) &&
      pos(f.line) &&
      pos(f.column) &&
      str(f.rule) &&
      rules.has(f.rule) &&
      str(f.value) &&
      (f.rule !== 'deprecated' || (hasDeprecated && /^[A-Za-z_$][A-Za-z0-9_$]*(\.[A-Za-z_$][A-Za-z0-9_$]*)?$/.test(f.value))) &&
      (f.rule === 'equivalent' ? str(f.replacement) : f.replacement === undefined),
  );
  if (!valid) return false;
  const counts = new Map<string, number>();
  const deprecated = new Map<string, number>();
  for (const f of v.findings) {
    if (f.rule === 'equivalent') counts.set(f.module, (counts.get(f.module) ?? 0) + 1);
    if (f.rule === 'deprecated') deprecated.set(f.module, (deprecated.get(f.module) ?? 0) + 1);
  }
  return v.modules.every((m) => m.candidates === (counts.get(m.path) ?? 0) &&
    (!hasDeprecated || m.deprecated === (deprecated.get(m.path) ?? 0)));
}
export function parseGovernanceHistory(input: unknown): GovernanceHistory | null {
  if (
    !obj(input) ||
    input.schemaVersion !== 1 ||
    !Array.isArray(input.reports) ||
    !input.reports.length ||
    !input.reports.every(isReport)
  )
    return null;
  const reports: GovernanceReport[] = input.reports;
  const labels = new Set<string>();
  for (let i = 0; i < reports.length; i++) {
    const report = reports[i],
      previous = reports[i - 1];
    if (labels.has(report.label)) return null;
    labels.add(report.label);
    if (!previous) {
      if (report.baseLabel !== undefined) return null;
      continue;
    }
    if (
      report.baseLabel !== previous.label ||
      report.scope !== previous.scope ||
      report.policyHash !== previous.policyHash ||
      report.modules.length !== previous.modules.length
    )
      return null;
    const baseline = new Map(previous.modules.map((m) => [m.path, m]));
    for (const module of report.modules) {
      const old = baseline.get(module.path);
      if (
        !old ||
        old.team !== module.team ||
        (old.deprecated === undefined) !== (module.deprecated === undefined) ||
        !module.delta ||
        module.delta.usages !== module.usages - old.usages ||
        module.delta.candidates !== module.candidates - old.candidates
      )
        return null;
    }
  }
  return input as unknown as GovernanceHistory;
}
