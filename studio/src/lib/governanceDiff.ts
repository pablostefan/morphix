import type { GovernanceFinding, GovernanceReport } from './governanceReport';

type DiffEntry = { finding: GovernanceFinding; status: 'new' | 'resolved' | 'existing' };
const identity = (f: GovernanceFinding) => JSON.stringify([f.module, f.file, f.rule, f.value, f.replacement ?? null]);
const position = (f: GovernanceFinding) => JSON.stringify([identity(f), f.line, f.column]);

/** Match exact positions before absorbing line shifts, preserving duplicate counts. */
export function governanceDiff(base: GovernanceReport, head: GovernanceReport): DiffEntry[] {
  const used = new Set<number>();
  const matched = new Set<number>();
  const positions = new Map<string, number[]>();
  const identities = new Map<string, number[]>();
  for (let index = base.findings.length - 1; index >= 0; index--) { const finding = base.findings[index];
    for (const [map, key] of [[positions, position(finding)], [identities, identity(finding)]] as const) {
      const indices = map.get(key) ?? [];
      indices.push(index);
      map.set(key, indices);
    }
  }
  const consume = (map: Map<string, number[]>, key: string): boolean => {
    const indices = map.get(key);
    while (indices?.length) {
      const index = indices.pop()!;
      if (!used.has(index)) {
        used.add(index);
        return true;
      }
    }
    return false;
  };
  head.findings.forEach((finding, index) => {
    if (consume(positions, position(finding))) matched.add(index);
  });
  head.findings.forEach((finding, index) => {
    if (!matched.has(index) && consume(identities, identity(finding))) matched.add(index);
  });
  return [
    ...head.findings.map((finding, index): DiffEntry => ({ finding, status: matched.has(index) ? 'existing' : 'new' })),
    ...base.findings.filter((_, index) => !used.has(index)).map((finding): DiffEntry => ({ finding, status: 'resolved' })),
  ];
}
