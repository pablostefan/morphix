import { describe, expect, it } from 'vitest';
import { compareCutFuzz, normalizeCutFuzzDiff } from '../cutFuzz';
import type { ImpactCutFuzzSnapshot } from '../../types/morphix';

const snapshot = (overrides: Partial<ImpactCutFuzzSnapshot> = {}): ImpactCutFuzzSnapshot => ({
  complete: true, settingsKey: 'same', storiesRun: 1, casesRun: 2,
  stories: [{ component: 'button', story: 'default', coverageKey: 'same', cases: 2, findings: [
    { key: 'kept', kind: 'overflow' }, { key: 'fixed', kind: 'layout' },
  ] }], ...overrides,
});

describe('release visual limits', () => {
  it('compares identity and requires a measured story to resolve', () => {
    const base = snapshot({ storiesRun: 2, casesRun: 3, stories: [...snapshot().stories, { component: 'card', story: 'gone', coverageKey: 'same', cases: 1, findings: [{ key: 'gone', kind: 'layout' }] }] });
    const target = snapshot({ stories: [{ component: 'button', story: 'default', coverageKey: 'same', cases: 2, findings: [{ key: 'kept', kind: 'overflow' }, { key: 'new', kind: 'layout' }] }] });
    expect(compareCutFuzz(base, target)?.findings.map(f => f.status)).toEqual(['existing', 'new', 'resolved']);
    expect(compareCutFuzz(base, snapshot({ storiesRun: 0, casesRun: 0, stories: [] }))?.comparison).toBe('unavailable');
  });
  it('never resolves after dropping or replacing inputs', () => {
    for (const [cases, coverageKey] of [[1, 'same'], [2, 'changed']] as const) {
      const target = snapshot({ casesRun: cases, stories: [{ ...snapshot().stories[0], cases, coverageKey, findings: [] }] });
      expect(compareCutFuzz(snapshot(), target)).toMatchObject({ comparison: 'partial', findings: [] });
    }
  });
  it('preserves uncertainty for missing, mismatched, incomplete and malformed data', () => {
    expect(compareCutFuzz(undefined, undefined)).toBeUndefined();
    for (const base of [undefined, { ...snapshot(), settingsKey: 'other' }, { ...snapshot(), stories: null }]) {
      expect(compareCutFuzz(base, snapshot())).toMatchObject({ comparison: 'unavailable', findings: [{ status: 'unknown' }, { status: 'unknown' }] });
    }
    expect(compareCutFuzz(snapshot({ complete: false }), snapshot())).toMatchObject({ comparison: 'partial', findings: [{ status: 'unknown' }, { status: 'unknown' }] });
    expect(compareCutFuzz(snapshot({ storiesRun: 9 }), snapshot())?.comparison).toBe('unavailable');
    expect(compareCutFuzz(snapshot({ casesRun: 9 }), snapshot())?.comparison).toBe('unavailable');
    expect(compareCutFuzz(snapshot(), null)).toMatchObject({ comparison: 'unavailable', storiesRun: null, casesRun: null, findings: [] });
    expect(normalizeCutFuzzDiff({ comparison: 'partial', storiesRun: 1, casesRun: 2, findings: [{ component: 'x', story: 'y', kind: 'z', status: 'new' }] })).toMatchObject({ comparison: 'unavailable', storiesRun: null });
  });
});
