export type AnalyticsProblem =
  | 'missingEvent'
  | 'duplicateEvent'
  | 'unexpectedEvent'
  | 'missingProperty'
  | 'wrongValue'
  | 'forbiddenProperty';

export interface AnalyticsIssue {
  problem: AnalyticsProblem;
  step?: string;
  event?: string;
  property?: string;
}

export interface AnalyticsScenarioReport {
  id: string;
  expectedEvents: number;
  observedEvents: number;
  passed: boolean;
  issues: AnalyticsIssue[];
}

export interface AnalyticsReport {
  schemaVersion: 1;
  passed: boolean;
  scenarios: AnalyticsScenarioReport[];
}

const issueKeys = {
  missingEvent: ['problem', 'step', 'event'],
  duplicateEvent: ['problem', 'step', 'event'],
  unexpectedEvent: ['problem'],
  missingProperty: ['problem', 'step', 'event', 'property'],
  wrongValue: ['problem', 'step', 'event', 'property'],
  forbiddenProperty: ['problem', 'step', 'event'],
} satisfies Record<AnalyticsProblem, string[]>;

const scenarioIdPattern = /^[a-zA-Z0-9_.-]+$/;

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

function hasExactKeys(value: Record<string, unknown>, keys: string[]): boolean {
  return Object.keys(value).length === keys.length && keys.every((key) => Object.hasOwn(value, key));
}

function isIssue(value: unknown): value is AnalyticsIssue {
  if (!isRecord(value) || typeof value.problem !== 'string' || !Object.hasOwn(issueKeys, value.problem)) {
    return false;
  }
  return hasExactKeys(value, issueKeys[value.problem as AnalyticsProblem]) &&
    Object.values(value).every((name) => typeof name === 'string' && name.trim().length > 0);
}

function parseScenario(value: unknown): AnalyticsScenarioReport | null {
  if (
    !isRecord(value) ||
    !hasExactKeys(value, [
      'id',
      'expectedEvents',
      'observedEvents',
      'passed',
      'issues',
    ]) ||
    typeof value.id !== 'string' ||
    !scenarioIdPattern.test(value.id) ||
    typeof value.expectedEvents !== 'number' ||
    !Number.isSafeInteger(value.expectedEvents) ||
    value.expectedEvents < 1 ||
    typeof value.observedEvents !== 'number' ||
    !Number.isSafeInteger(value.observedEvents) ||
    value.observedEvents < 0 ||
    value.observedEvents > value.expectedEvents ||
    typeof value.passed !== 'boolean' ||
    !Array.isArray(value.issues)
  ) {
    return null;
  }

  const issues = value.issues;
  if (!issues.every(isIssue)) return null;
  if (value.passed !== (issues.length === 0)) return null;
  if (value.passed && value.observedEvents !== value.expectedEvents) return null;

  return {
    id: value.id,
    expectedEvents: value.expectedEvents,
    observedEvents: value.observedEvents,
    passed: value.passed,
    issues,
  };
}

export function parseAnalyticsReport(input: unknown): AnalyticsReport | null {
  if (
    !isRecord(input) ||
    !hasExactKeys(input, ['schemaVersion', 'passed', 'scenarios']) ||
    input.schemaVersion !== 1 ||
    typeof input.passed !== 'boolean' ||
    !Array.isArray(input.scenarios) ||
    input.scenarios.length === 0
  ) {
    return null;
  }

  const scenarios: AnalyticsScenarioReport[] = [];
  const ids = new Set<string>();
  for (const item of input.scenarios) {
    const scenario = parseScenario(item);
    if (!scenario || ids.has(scenario.id)) return null;
    ids.add(scenario.id);
    scenarios.push(scenario);
  }

  if (input.passed !== scenarios.every((scenario) => scenario.passed)) return null;
  return { schemaVersion: 1, passed: input.passed, scenarios };
}
