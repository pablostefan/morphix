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

describe('teams and deprecations', () => {
  function extended() {
    const input = history();
    const [first, last] = input.reports;
    Object.assign(first.modules[0], { team: 'Checkout', deprecated: 1 });
    Object.assign(last.modules[0], { team: 'Checkout', deprecated: 0 });
    first.findings.push({ module: 'lib', file: 'lib/page.dart', line: 3, column: 1, rule: 'deprecated', value: 'Theme.old' } as never);
    return input;
  }

  it('accepts consistent counts and a stable team', () => {
    const input = extended();
    expect(parseGovernanceHistory(input)).toEqual(input);
  });

  it('rejects invalid counts, identifiers, replacement, availability and team changes', () => {
    const changes = [
      (v: ReturnType<typeof extended>) => Object.assign(v.reports[0].modules[0], { deprecated: 0 }),
      (v: ReturnType<typeof extended>) => Object.assign(v.reports[0].findings[0], { value: 'bad()' }),
      (v: ReturnType<typeof extended>) => Object.assign(v.reports[0].findings[0], { replacement: 'New' }),
      (v: ReturnType<typeof extended>) => delete (v.reports[1].modules[0] as { deprecated?: number }).deprecated,
      (v: ReturnType<typeof extended>) => Object.assign(v.reports[1].modules[0], { team: 'Other' }),
    ];
    for (const change of changes) {
      const input = extended();
      change(input);
      expect(parseGovernanceHistory(input)).toBeNull();
    }
  });
});
