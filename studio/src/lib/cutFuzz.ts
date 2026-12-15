import type { ImpactCutFuzzDiff, ImpactCutFuzzSnapshot } from '../types/morphix';

const count = (value: unknown): value is number => Number.isSafeInteger(value) && (value as number) >= 0;
const record = (value: unknown): value is Record<string, unknown> => value !== null && typeof value === 'object' && !Array.isArray(value);
const nonempty = (value: unknown): value is string => typeof value === 'string' && value.trim().length > 0;

export function validCutFuzzSnapshot(value: unknown): value is ImpactCutFuzzSnapshot {
  if (!record(value) || typeof value.complete !== 'boolean' || !nonempty(value.settingsKey) ||
      !count(value.storiesRun) || !count(value.casesRun) || !Array.isArray(value.stories)) return false;
  const stories = new Set<string>();
  let cases = 0;
  for (const story of value.stories) {
    if (!record(story) || !nonempty(story.component) || !nonempty(story.story) || !count(story.cases) || !Array.isArray(story.findings)) return false;
    if (value.complete && (story.cases === 0 || !nonempty(story.coverageKey))) return false;
    cases += story.cases;
    const id = JSON.stringify([story.component, story.story]);
    if (stories.has(id)) return false;
    stories.add(id);
    const findings = new Set<string>();
    for (const finding of story.findings) {
      if (!record(finding) || !nonempty(finding.key) || !['overflow', 'layout', 'exception'].includes(finding.kind as string) || findings.has(finding.key)) return false;
      findings.add(finding.key);
    }
  }
  return value.storiesRun === value.stories.length && value.casesRun === cases &&
    (!value.complete || (value.storiesRun > 0 && value.casesRun > 0));
}

export function normalizeCutFuzzDiff(value: unknown): ImpactCutFuzzDiff | undefined {
  if (value === undefined) return undefined;
  if (record(value) && ['available', 'partial', 'unavailable'].includes(value.comparison as string) &&
      count(value.storiesRun) && count(value.casesRun) &&
      (value.comparison !== 'available' || (value.storiesRun > 0 && value.casesRun >= value.storiesRun)) && Array.isArray(value.findings) &&
      value.findings.every((f: unknown) => record(f) && nonempty(f.component) && nonempty(f.story) && ['overflow', 'layout', 'exception'].includes(f.kind as string) &&
        ['new', 'existing', 'resolved', 'unknown'].includes(f.status as string) &&
        (value.comparison === 'available' ? f.status !== 'unknown' : f.status === 'unknown'))) return value as unknown as ImpactCutFuzzDiff;
  return { comparison: 'unavailable', storiesRun: null, casesRun: null, findings: [] };
}

export function compareCutFuzz(base: unknown, target: unknown): ImpactCutFuzzDiff | undefined {
  if (base === undefined && target === undefined) return undefined;
  const from = validCutFuzzSnapshot(base) ? base : null;
  const to = validCutFuzzSnapshot(target) ? target : null;
  const changedCoverage = to?.stories.some(story => {
    const prior = from?.stories.find(s => s.component === story.component && s.story === story.story);
    return prior && (prior.cases !== story.cases || prior.coverageKey !== story.coverageKey);
  });
  const comparison = !from || !to || from.settingsKey !== to.settingsKey ? 'unavailable' :
    !from.complete || !to.complete || changedCoverage ? 'partial' : 'available';
  const key = (component: string, story: string, finding: string) => JSON.stringify([component, story, finding]);
  const previous = new Map<string, { component: string; story: string; kind: string }>();
  for (const story of from?.stories ?? []) for (const finding of story.findings)
    previous.set(key(story.component, story.story, finding.key), { component: story.component, story: story.story, kind: finding.kind });
  const current = new Set<string>();
  const findings: ImpactCutFuzzDiff['findings'] = [];
  for (const story of to?.stories ?? []) for (const finding of story.findings) {
    const id = key(story.component, story.story, finding.key);
    current.add(id);
    findings.push({ component: story.component, story: story.story, kind: finding.kind,
      status: comparison === 'available' ? (previous.has(id) ? 'existing' : 'new') : 'unknown' });
  }
  if (comparison === 'available') for (const [id, finding] of previous) {
    if (!current.has(id) && to?.stories.some(s => s.component === finding.component && s.story === finding.story && s.cases > 0))
      findings.push({ ...finding, status: 'resolved' });
  }
  return { comparison, storiesRun: to?.storiesRun ?? null, casesRun: to?.casesRun ?? null, findings };
}
