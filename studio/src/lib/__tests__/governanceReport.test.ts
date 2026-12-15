import { describe, expect, it } from 'vitest';
import { parseGovernanceHistory } from '../governanceReport';

function history() {
  const module = { path: 'lib', files: 1, usages: 1, candidates: 0 };
  const first = {
    schemaVersion: 1,
    scope: '',
    policyHash: 'a'.repeat(64),
    label: 'rc1',
    modules: [module],
    findings: [],
  };
  const last = {
    ...first,
    label: 'rc2',
    baseLabel: 'rc1',
    modules: [{ ...module, usages: 0, candidates: 1, delta: { usages: -1, candidates: 1 } }],
    findings: [
      {
        module: 'lib',
        file: 'lib/page.dart',
        line: 2,
        column: 1,
        rule: 'equivalent',
        value: 'Card',
        replacement: 'DsCard',
      },
    ],
  };
  return { schemaVersion: 1, reports: [first, last] as const };
}

describe('governance history', () => {
  it('accepts a default scope and a negative usage delta', () => {
    expect(parseGovernanceHistory(history())).toEqual(history());
  });
  it('rejects mismatched baselines, totals and findings', () => {
    for (const change of [
      { baseLabel: 'rc0' },
      { label: 'rc1' },
      { policyHash: 'b'.repeat(64) },
      { scope: 'other' },
      { findings: [] },
      { modules: [] },
    ]) {
      const input = history();
      Object.assign(input.reports[1], change);
      expect(parseGovernanceHistory(input)).toBeNull();
    }
    const input = history();
    input.reports[1].modules[0].delta.usages = 0;
    expect(parseGovernanceHistory(input)).toBeNull();
  });
});
