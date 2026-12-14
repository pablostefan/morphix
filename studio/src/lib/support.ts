export interface SupportIssue {
  id: string;
  componentId: string;
  scenario: string;
  status: 'pending' | 'confirmed' | 'excluded';
  url?: string;
  fixPr?: string;
  cutId?: string;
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
