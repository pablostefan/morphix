interface Finding {
  kind: 'overflow' | 'layout' | 'exception';
  message: string;
  location?: string;
  cases: number;
  status?: 'new' | 'existing' | 'unknown';
  example: { label: string; width: number; textScale: number };
}

interface Story {
  cases: number;
  invalid: number;
  skippedCases?: number;
  findings: Finding[];
}

export interface FuzzReport {
  done: boolean;
  truncated: boolean;
  comparison?: 'available' | 'partial' | 'unavailable';
  components: Record<string, { stories: Record<string, Story> }>;
}

function record(value: unknown): value is Record<string, unknown> {
  return !!value && typeof value === 'object' && !Array.isArray(value);
}

function count(value: unknown): value is number {
  return typeof value === 'number' && Number.isSafeInteger(value) && value >= 0;
}

function positive(value: unknown) {
  return typeof value === 'number' && Number.isFinite(value) && value > 0;
}

function finding(item: unknown): item is Finding {
  return record(item) && typeof item.kind === 'string' && ['overflow', 'layout', 'exception'].includes(item.kind)
    && typeof item.message === 'string'
    && (item.location === undefined || typeof item.location === 'string')
    && count(item.cases) && item.cases > 0 && record(item.example)
    && typeof item.example.label === 'string' && positive(item.example.width) && positive(item.example.textScale)
    && (item.status === undefined || item.status === 'new' || item.status === 'existing' || item.status === 'unknown');
}

function isFuzzReport(data: unknown): data is FuzzReport {
  if (!record(data) || data.schemaVersion !== 1 || !record(data.components)
    || typeof data.done !== 'boolean' || typeof data.truncated !== 'boolean'
    || (data.comparison !== undefined && data.comparison !== 'available'
      && data.comparison !== 'partial' && data.comparison !== 'unavailable')) return false;
  for (const component of Object.values(data.components)) {
    if (!record(component) || !record(component.stories)) return false;
    for (const story of Object.values(component.stories)) {
      if (!record(story) || !count(story.cases) || !count(story.invalid) || story.invalid > story.cases
        || (story.skippedCases !== undefined && !count(story.skippedCases))
        || !Array.isArray(story.findings) || !story.findings.every(finding)) return false;
    }
  }
  return true;
}

export function parseFuzzReport(data: unknown): FuzzReport | null {
  return isFuzzReport(data) ? data : null;
}
