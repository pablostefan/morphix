import { describe, expect, it } from 'vitest';
import { governanceDiff } from '../governanceDiff';
import type { GovernanceFinding, GovernanceReport } from '../governanceReport';

const finding = (line: number, overrides: Partial<GovernanceFinding> = {}): GovernanceFinding => ({
  module: 'app', file: 'lib/a.dart', line, column: 1, rule: 'color', value: 'red', ...overrides,
});
const report = (findings: GovernanceFinding[]): GovernanceReport => ({
  schemaVersion: 1, scope: 'app', label: 'rc', policyHash: 'hash', modules: [], findings,
});

describe('governanceDiff', () => {
  it('matches exact positions before shifts and preserves head locations', () => {
    const shifted = finding(20);
    const exact = finding(10);
    expect(governanceDiff(report([finding(10)]), report([shifted, exact]))).toEqual([
      { finding: shifted, status: 'new' }, { finding: exact, status: 'existing' },
    ]);
    expect(governanceDiff(report([finding(10)]), report([shifted]))).toEqual([
      { finding: shifted, status: 'existing' },
    ]);
  });
  it('counts duplicates and reports excess on either side', () => {
    const a = finding(1), b = finding(2);
    expect(governanceDiff(report([a, a]), report([b, b, b]))).toEqual([
      { finding: b, status: 'existing' }, { finding: b, status: 'existing' }, { finding: b, status: 'new' },
    ]);
    expect(governanceDiff(report([a, a]), report([b]))).toEqual([
      { finding: b, status: 'existing' }, { finding: a, status: 'resolved' },
    ]);
  });
  it('treats each identity field as significant', () => {
    const original = finding(1);
    for (const changed of [finding(1, { module: 'other' }), finding(1, { file: 'other' }),
      finding(1, { rule: 'spacing' }), finding(1, { value: 'blue' }), finding(1, { replacement: 'token' })]) {
      expect(governanceDiff(report([original]), report([changed]))).toEqual([
        { finding: changed, status: 'new' }, { finding: original, status: 'resolved' },
      ]);
    }
  });
});
