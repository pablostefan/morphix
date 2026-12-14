export interface SupportIssue {
  id: string;
  componentId: string;
  scenario: string;
  status: 'pending' | 'confirmed' | 'excluded';
  url?: string;
  fixPr?: string;
  cutId?: string;
}

export interface RegressionEvidence {
  issueId: string;
  componentId: string;
  scenario: string;
  fixPr: string;
  testPath: string;
  baseSha: string;
  headSha: string;
  before: 'failed';
  after: 'passed';
}

export interface SupportFile {
  issues: SupportIssue[];
  regressions: RegressionEvidence[];
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

function requiredString(value: unknown, field: string): string {
  if (typeof value !== 'string' || value.trim().length === 0) {
    throw new Error(`Invalid support payload: ${field} must be a non-empty string`);
  }
  return value;
}

function parseIssue(value: unknown, index: number): SupportIssue {
  const prefix = `issues[${index}]`;
  if (!isRecord(value)) {
    throw new Error(`Invalid support payload: ${prefix} must be an object`);
  }

  const id = requiredString(value.id, `${prefix}.id`).trim();
  const componentId = requiredString(value.componentId, `${prefix}.componentId`).trim();
  const scenario = requiredString(value.scenario, `${prefix}.scenario`);
  if (value.status !== 'pending' && value.status !== 'confirmed' && value.status !== 'excluded') {
    throw new Error(`Invalid support payload: ${prefix}.status is invalid`);
  }

  const issue: SupportIssue = { id, componentId, scenario, status: value.status };

  if (value.url !== undefined) {
    const url = requiredString(value.url, `${prefix}.url`);
    let parsedUrl: URL;
    try {
      parsedUrl = new URL(url);
    } catch {
      throw new Error(`Invalid support payload: ${prefix}.url must be an HTTPS URL`);
    }
    if (parsedUrl.protocol !== 'https:' || parsedUrl.username || parsedUrl.password) {
      throw new Error(`Invalid support payload: ${prefix}.url must be an HTTPS URL without credentials`);
    }
    issue.url = url;
  }

  if (value.fixPr !== undefined) {
    const fixPr = requiredString(value.fixPr, `${prefix}.fixPr`);
    if (!/^[1-9]\d*$/.test(fixPr)) {
      throw new Error(`Invalid support payload: ${prefix}.fixPr must be a positive number string`);
    }
    issue.fixPr = fixPr;
  }

  if (value.cutId !== undefined) {
    issue.cutId = requiredString(value.cutId, `${prefix}.cutId`).trim();
  }

  if (issue.cutId !== undefined && issue.fixPr === undefined) {
    throw new Error(`Invalid support payload: ${prefix}.cutId requires fixPr`);
  }
  if ((issue.fixPr !== undefined || issue.cutId !== undefined) && issue.status !== 'confirmed') {
    throw new Error(`Invalid support payload: ${prefix}.fixPr and cutId require confirmed status`);
  }

  return issue;
}

export function parseSupport(input: unknown, teamScope?: string): SupportIssue[] {
  if (!isRecord(input) || input.schemaVersion !== 1 || !Array.isArray(input.issues)) {
    throw new Error('Invalid support payload: expected schemaVersion 1 and an issues array');
  }

  if (input.teamScope !== undefined && typeof input.teamScope !== 'string') {
    throw new Error('Invalid support payload: teamScope must be a string');
  }
  if (input.teamScope !== teamScope) {
    throw new Error('Invalid support payload: teamScope does not match');
  }

  const issues = input.issues.map(parseIssue);
  const ids = new Set<string>();
  for (const issue of issues) {
    if (ids.has(issue.id)) {
      throw new Error(`Invalid support payload: duplicate issue id ${issue.id}`);
    }
    ids.add(issue.id);
  }
  return issues;
}

function parseRegression(value: unknown, index: number): RegressionEvidence {
  const prefix = `regressions[${index}]`;
  if (!isRecord(value)) throw new Error(`Invalid regression payload: ${prefix} must be an object`);
  const fields = ['issueId', 'componentId', 'scenario', 'fixPr', 'testPath', 'baseSha', 'headSha'] as const;
  const parsed = Object.fromEntries(fields.map((field) => [field, field === 'scenario'
    ? requiredString(value[field], `${prefix}.${field}`)
    : requiredString(value[field], `${prefix}.${field}`).trim()])) as
    Pick<RegressionEvidence, typeof fields[number]>;
  if (!/^[1-9]\d*$/.test(parsed.fixPr)) throw new Error(`Invalid regression payload: ${prefix}.fixPr must be a positive number string`);
  if (!/^test\/(?:[a-zA-Z0-9_-]+\/)*[a-zA-Z0-9_-]+_test\.dart$/.test(parsed.testPath)) {
    throw new Error(`Invalid regression payload: ${prefix}.testPath must be a relative test path`);
  }
  if (!/^[a-f0-9]{40}$/.test(parsed.baseSha) || !/^[a-f0-9]{40}$/.test(parsed.headSha) || parsed.baseSha === parsed.headSha) {
    throw new Error(`Invalid regression payload: ${prefix} must contain distinct 40-character git SHAs`);
  }
  if (value.before !== 'failed' || value.after !== 'passed') {
    throw new Error(`Invalid regression payload: ${prefix} must transition from failed to passed`);
  }
  return { ...parsed, before: 'failed', after: 'passed' };
}

export function parseSupportFile(input: unknown, teamScope?: string): SupportFile {
  const issues = parseSupport(input, teamScope);
  if (!isRecord(input)) throw new Error('Invalid support payload');
  return { issues, regressions: parseRegressionList(input.regressions) };
}

function parseRegressionList(value: unknown): RegressionEvidence[] {
  if (value === undefined) return [];
  if (!Array.isArray(value)) throw new Error('Invalid regression payload: regressions must be an array');
  const regressions = value.map(parseRegression);
  const ids = new Set<string>();
  for (const regression of regressions) {
    if (ids.has(regression.issueId)) throw new Error(`Invalid regression payload: duplicate issue id ${regression.issueId}`);
    ids.add(regression.issueId);
  }
  return regressions;
}

export function parseRegressionSnapshot(input: unknown, teamScope?: string): RegressionEvidence[] {
  if (!isRecord(input) || input.schemaVersion !== 1) {
    throw new Error('Invalid regression payload: expected schemaVersion 1');
  }
  if (input.teamScope !== undefined && typeof input.teamScope !== 'string') {
    throw new Error('Invalid regression payload: teamScope must be a string');
  }
  if (input.teamScope !== teamScope) throw new Error('Invalid regression payload: teamScope does not match');
  return parseRegressionList(input.regressions);
}

export function findRegressionEvidence(
  issue: SupportIssue,
  regressions: RegressionEvidence[],
): RegressionEvidence | undefined {
  if (issue.status !== 'confirmed') return undefined;
  return regressions.find((evidence) => evidence.issueId === issue.id &&
    evidence.componentId === issue.componentId && evidence.scenario === issue.scenario && evidence.fixPr === issue.fixPr);
}

export function summarizeSupport(issues: SupportIssue[]): {
  confirmed: number;
  byComponent: Map<string, number>;
  byCut: Map<string, number>;
} {
  const summary = {
    confirmed: 0,
    byComponent: new Map<string, number>(),
    byCut: new Map<string, number>(),
  };

  for (const issue of issues) {
    if (issue.status !== 'confirmed') continue;
    summary.confirmed += 1;
    summary.byComponent.set(issue.componentId, (summary.byComponent.get(issue.componentId) ?? 0) + 1);
    if (issue.cutId !== undefined) {
      summary.byCut.set(issue.cutId, (summary.byCut.get(issue.cutId) ?? 0) + 1);
    }
  }

  return summary;
}
