import type { ImpactRiskLevel } from '../types/morphix';
import type { SupportIssue } from './support';

type Target = { id: string; title: string; kind: string };
type Dependency = Target & { depth: number; via: string[]; chain: string[]; uncertain?: boolean };
type Report = { globals: { name: string }[]; impacted: Dependency[] } & (
  | { changedComponents: (Target & { change: string })[] }
  | { components: (Target & { change: string })[]; tokens: { name: string }[] }
);

export interface Recommendation extends Target {
  priority: ImpactRiskLevel;
  change?: string;
  dependency?: Dependency;
  issues: SupportIssue[];
  journey: boolean;
  global?: boolean;
}

const rank = { high: 0, medium: 1, low: 2 };

export function buildTestPlan(report: Report, issues: SupportIssue[]): Recommendation[] {
  const confirmed = new Map<string, SupportIssue[]>();
  for (const issue of issues) {
    if (issue.status !== 'confirmed') continue;
    const list = confirmed.get(issue.componentId) ?? [];
    list.push(issue);
    confirmed.set(issue.componentId, list);
  }

  const direct = 'changedComponents' in report ? report.changedComponents : report.components;
  const dependencies = new Map(report.impacted.map((item) => [item.id, item]));
  const targets = new Map<string, Target & { change?: string }>(dependencies);
  for (const item of direct) targets.set(item.id, item);

  const plan: Recommendation[] = [];
  for (const [id, target] of targets) {
    const dependency = dependencies.get(id);
    const history = confirmed.get(id) ?? [];
    const journey = ['page', 'screen', 'flow'].includes(target.kind);
    const high = journey || target.change === 'removed' || history.length > 0;
    const indirect = dependency && (dependency.uncertain || dependency.depth > 1);
    plan.push({
      id, title: target.title, kind: target.kind, change: target.change, dependency,
      issues: history, journey,
      priority: high ? 'high' : !target.change && indirect ? 'low' : 'medium',
    });
  }

  const names = new Set(report.globals.map((item) => item.name));
  if ('tokens' in report) for (const token of report.tokens) names.add(token.name);
  for (const name of names) {
    plan.push({
      id: 'global:' + name, title: name, kind: 'global', global: true,
      priority: 'high', issues: [], journey: false,
    });
  }
  return plan.sort((a, b) => rank[a.priority] - rank[b.priority] ||
    (a.id < b.id ? -1 : a.id > b.id ? 1 : 0));
}
