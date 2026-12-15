import type { ReviewThread, ThreadMessageKind, ThreadStatus } from './reviewInvite';

/** Filters shown in the requests panel. `open` = pending, `awaiting` = fix ready to validate. */
export type ThreadFilter = ThreadStatus;

export interface ThreadQuery {
  status: ThreadFilter;
  component?: string;
  a11yOnly?: boolean;
}

export function threadCounts(threads: ReviewThread[], component?: string, a11yOnly = false) {
  const scoped = threads.filter(thread =>
    (!component || thread.component === component) && (!a11yOnly || thread.topic === 'a11y'));
  return {
    open: scoped.filter(thread => thread.status === 'open').length,
    awaiting: scoped.filter(thread => thread.status === 'awaiting').length,
    resolved: scoped.filter(thread => thread.status === 'resolved').length,
    a11y: scoped.filter(thread => thread.topic === 'a11y').length,
    reopened: scoped.filter(thread => thread.status === 'open' && thread.messages.some(m => m.kind === 'reopen')).length,
  };
}

export function filterThreads(threads: ReviewThread[], query: ThreadQuery): ReviewThread[] {
  return threads
    .filter(thread =>
      thread.status === query.status &&
      (!query.component || thread.component === query.component) &&
      (!query.a11yOnly || thread.topic === 'a11y'))
    // Most recent activity first.
    .sort((a, b) => Date.parse(b.updatedAt) - Date.parse(a.updatedAt));
}

/** Components that have at least one request, for the filter menu. */
export function threadComponents(threads: ReviewThread[]): string[] {
  return [...new Set(threads.map(thread => thread.component))].sort();
}

/** Status to show first: pending if any, else what awaits validation, else resolved. */
export function defaultFilter(threads: ReviewThread[], component?: string): ThreadFilter {
  const counts = threadCounts(threads, component);
  if (counts.open) return 'open';
  if (counts.awaiting) return 'awaiting';
  return counts.resolved ? 'resolved' : 'open';
}

export type ThreadAction = 'fix' | 'resolve' | 'reopen';

/** Actions allowed by role and status; mirrors the review service. */
export function threadActions(thread: ReviewThread, role: 'reviewer' | 'developer'): ThreadAction[] {
  if (role === 'developer') return thread.status === 'open' ? ['fix'] : [];
  if (thread.status === 'open') return ['resolve'];
  if (thread.status === 'awaiting') return ['resolve', 'reopen'];
  return ['reopen'];
}

export function authorLabel(author: ReviewThread['author']): 'name' | 'reviewer' | 'developer' {
  return author.name ? 'name' : author.role;
}

const transitions: Record<string, Partial<Record<ThreadStatus, ThreadStatus>>> = {
  fix: { open: 'awaiting' },
  resolve: { open: 'resolved', awaiting: 'resolved' },
  reopen: { awaiting: 'open', resolved: 'open' },
};

/** Status after an event. Mirrors the review service; a new commit never changes it. */
export function nextStatus(status: ThreadStatus, kind: ThreadMessageKind): ThreadStatus {
  return transitions[kind]?.[status] ?? status;
}
