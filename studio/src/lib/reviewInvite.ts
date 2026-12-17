import type { MorphixManifest, UrlState } from '../types/morphix';
import { resolveBranchBaseUrl } from './iframeBridge';

let inviteToken: string | null = null;
let linkedRequest: string | null = null;

/** Capture the URL fragment before the app router rewrites the address. */
export function captureReviewInviteToken(): string | null {
  const params = new URLSearchParams(window.location.hash.slice(1));
  const token = params.get('review')?.trim() || null;
  if (token) {
    inviteToken = token;
    const search = new URLSearchParams(window.location.search);
    // Deep link to one request. The router drops unknown parameters.
    const request = search.get('request')?.trim() ?? '';
    linkedRequest = /^\d{1,15}$/.test(request) ? request : null;
    search.delete('request');
    // Invitation URLs always load the latest preview builds. A copied version
    // pin can otherwise keep the reviewer on builds that have since changed.
    search.delete('vbase');
    search.delete('vhead');
    const query = search.toString();
    window.history.replaceState(
      window.history.state,
      '',
      `${window.location.pathname}${query ? `?${query}` : ''}`,
    );
  }
  return inviteToken;
}

export function getReviewInviteToken(): string | null {
  return inviteToken;
}

/** Request id from a comment or summary link, captured once at load. */
export function getLinkedReviewRequest(): string | null {
  return linkedRequest;
}

export type ReviewRole = 'reviewer' | 'developer';
export type ThreadStatus = 'open' | 'awaiting' | 'resolved';
export type ThreadMessageKind = 'reply' | 'fix' | 'resolve' | 'reopen';

export interface ReviewAuthor {
  role: ReviewRole;
  /** Typed by the person. Never verified. */
  name?: string;
  by?: string;
}

export interface ReviewThreadMessage {
  id: string;
  kind: ThreadMessageKind;
  text: string;
  author: ReviewAuthor;
  headSha: string;
  baseSha: string;
  createdAt: string;
}

/** A request with its conversation. Survives new commits: the context stays the original. */
export interface ReviewThread {
  id: string;
  status: ThreadStatus;
  component: string;
  story: string;
  side: 'head' | 'base';
  theme?: 'light' | 'dark';
  region?: { x: number; y: number; width: number; height: number };
  topic?: 'a11y';
  text: string;
  headSha: string;
  baseSha: string;
  stale: boolean;
  evidence?: { sha256: string; bytes: number };
  author: ReviewAuthor;
  createdAt: string;
  updatedAt: string;
  messages: ReviewThreadMessage[];
}

export interface ReviewInviteEvent {
  id: string;
  kind: 'request' | 'approve';
  topic?: 'a11y';
  text: string;
  component: string;
  story: string;
  side: 'head' | 'base';
  theme?: 'light' | 'dark';
  region?: { x: number; y: number; width: number; height: number };
  headSha: string;
  baseSha: string;
  createdAt: string;
}

export interface ReviewInvite {
  repo: string;
  pr: number;
  headSha: string;
  baseSha: string;
  baseUrl: string;
  headUrl: string;
  allowComments: boolean;
  allowApproval: boolean;
  expiresAt: string | null;
  events: ReviewInviteEvent[];
  previousRequestComponents?: string[];
  /** Absent on services that predate conversations. */
  threads?: ReviewThread[];
  role?: ReviewRole;
  /** Whether the service keeps the original captures. */
  evidence?: boolean;
}

export interface ReviewInvitePayload {
  kind: 'request' | 'approve' | ThreadMessageKind;
  /** Comment id of the request a reply, fix, resolve or reopen refers to. */
  target?: string;
  lastId?: string;
  topic?: 'a11y';
  /** Capture path in the preview of the chosen side, kept as original evidence. */
  capture?: string;
  /** Optional name typed by the person. */
  name?: string;
  text: string;
  component: string;
  story: string;
  side: 'head' | 'base';
  theme?: 'light' | 'dark';
  region?: { x: number; y: number; width: number; height: number };
  headSha: string;
  baseSha: string;
}

export function reviewApiUrl(): string {
  const url = new URL('/api/review', window.location.origin);
  if (url.origin !== window.location.origin) {
    throw new Error('Review API must use the Studio origin.');
  }
  return url.toString();
}

export function validateReviewInvite(
  invite: ReviewInvite,
  state: UrlState,
  baseManifest: MorphixManifest | null,
  headManifest: MorphixManifest | null,
): string | null {
  if (!baseManifest || !headManifest) return 'The invited builds are not loaded.';
  if (!state.repoSlug || invite.repo.toLowerCase() !== state.repoSlug.toLowerCase()) {
    return 'This review link does not match the selected repository.';
  }
  if (!state.prNumber || invite.pr !== state.prNumber) {
    return 'This review link does not match the selected pull request.';
  }

  const studioOrigin = window.location.origin;
  const resolvedBase = new URL(
    resolveBranchBaseUrl(state.baseBranch, state.baseUrlOverride),
    window.location.href,
  );
  const resolvedHead = new URL(
    resolveBranchBaseUrl(
      state.headBranch,
      state.headUrlOverride || state.localUrlOverride,
    ),
    window.location.href,
  );
  const invitedBase = safeUrl(invite.baseUrl);
  const invitedHead = safeUrl(invite.headUrl);
  if (!invitedBase || !invitedHead) return 'This review link has invalid preview URLs.';
  if (invitedBase.origin === studioOrigin || invitedHead.origin === studioOrigin) {
    return 'Preview builds must be served from a separate origin from the Studio.';
  }
  if (!sameUrl(resolvedBase, invitedBase) || !sameUrl(resolvedHead, invitedHead)) {
    return 'The preview URLs do not match this review link.';
  }

  const headSha = headManifest.build?.sha;
  const baseSha = baseManifest.build?.sha;
  if (!headSha || !baseSha || headSha !== invite.headSha || baseSha !== invite.baseSha) {
    return 'The preview builds are out of date. Refresh both previews, then reopen this same invitation link.';
  }
  return null;
}

export function validateReviewPayload(payload: ReviewInvitePayload): string | null {
  const needsText = ['request', 'reply', 'reopen'].includes(payload.kind);
  if (needsText && !payload.text.trim()) return 'Add a message before sending.';
  if (payload.kind === 'request' && !payload.name?.trim()) return 'Enter your name before sending.';
  if (payload.name !== undefined && (!payload.name.trim() || payload.name.length > 60)) {
    return 'Names can be at most 60 characters.';
  }
  if (payload.text.length > 2000) return 'Messages can be at most 2,000 characters.';
  if (!payload.component || payload.component.length > 200) return 'The component ID is invalid.';
  if (!payload.story || payload.story.length > 200) return 'The story ID is invalid.';
  if (payload.region) {
    const { x, y, width, height } = payload.region;
    if (
      ![x, y, width, height].every(Number.isFinite) ||
      payload.kind !== 'request' || x < 0 || y < 0 ||
      !((width === 0 && height === 0) || (width > 0 && height > 0)) ||
      x + width > 1 || y + height > 1
    ) return 'The marked area is outside the capture.';
  }
  return null;
}

export async function fetchReviewInvite(token: string): Promise<ReviewInvite> {
  const response = await fetch(reviewApiUrl(), {
    headers: { Authorization: `Bearer ${token}` },
    cache: 'no-store',
    redirect: 'error',
  });
  if (!response.ok) throw new ReviewInviteHttpError(response.status);
  return response.json() as Promise<ReviewInvite>;
}

export interface ReviewPostResult {
  id: string;
  /** `stored`, `skipped` (service keeps no captures) or `failed`. */
  evidence?: 'stored' | 'skipped' | 'failed';
  summary?: 'updated' | 'failed' | 'skipped';
}

/** Original capture kept by the service, as a local blob URL. Null when unavailable. */
export async function fetchEvidenceImage(token: string, sha256: string): Promise<string | null> {
  try {
    const response = await fetch(new URL(`/api/evidence/${sha256}`, window.location.origin).toString(), {
      headers: { Authorization: `Bearer ${token}` },
      cache: 'no-store',
      redirect: 'error',
    });
    if (!response.ok || !response.headers.get('content-type')?.startsWith('image/png')) return null;
    return URL.createObjectURL(await response.blob());
  } catch {
    return null;
  }
}

export async function postReviewInvite(
  target: string | Pick<ReviewInvite, 'repo' | 'pr'>,
  payload: ReviewInvitePayload,
): Promise<ReviewPostResult> {
  const invalid = validateReviewPayload(payload);
  if (invalid) throw new Error(invalid);
  const direct = typeof target !== 'string';
  const response = await fetch(reviewApiUrl() + (direct ? '/requests' : ''), {
    method: 'POST',
    headers: {
      ...(!direct ? { Authorization: `Bearer ${target}` } : {}),
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(direct ? { ...payload, repo: target.repo, pr: target.pr } : payload),
    redirect: 'error',
  });
  if (!response.ok) throw new ReviewInviteHttpError(response.status);
  const result = await response.json().catch(() => null);
  if (!result?.id) throw new ReviewInviteHttpError(503);
  return result;
}

export class ReviewInviteHttpError extends Error {
  readonly status: number;

  constructor(status: number) {
    super(`Review invite request failed with status ${status}`);
    this.name = 'ReviewInviteHttpError';
    this.status = status;
  }
}

export function reviewInviteErrorMessage(status: number, direct = false): string {
  if (direct) {
    if ([404, 405, 501, 503].includes(status)) return 'Sending requests is unavailable on this site. Contact the project team.';
    if (status === 409) return 'The previews are out of date. Reopen the latest review link.';
    if (status === 410) return 'This pull request is closed or merged.';
  }
  switch (status) {
    case 401: return 'This review link is invalid or has expired.';
    case 403: return 'This review link does not allow that action.';
    case 409: return 'The preview builds are out of date. Refresh both previews, then reopen this same invitation link.';
    case 410: return 'This review invitation has ended because the pull request was closed or merged.';
    case 404: return 'This request is no longer available. Reload the page.';
    case 422: return 'This request changed in the meantime. Reload the page to see its current status.';
    case 429: return 'Too many review requests. Try again shortly.';
    case 502: return 'The review service is temporarily unavailable.';
    default: return 'Could not connect to the review service.';
  }
}

function safeUrl(value: string): URL | null {
  try {
    const url = new URL(value);
    return url.protocol === 'https:' || url.protocol === 'http:' ? url : null;
  } catch {
    return null;
  }
}

function sameUrl(a: URL, b: URL): boolean {
  const normalizePath = (path: string) => path.replace(/\/+$/, '');
  const normalizeSearch = (url: URL) =>
    [...url.searchParams.entries()].sort(([ak, av], [bk, bv]) =>
      ak.localeCompare(bk) || av.localeCompare(bv),
    ).map(([key, value]) => `${encodeURIComponent(key)}=${encodeURIComponent(value)}`).join('&');
  return a.origin === b.origin &&
    normalizePath(a.pathname) === normalizePath(b.pathname) &&
    normalizeSearch(a) === normalizeSearch(b);
}


export function reviewProgress(targets: string[], manual: Set<string>, invite: ReviewInvite | null) {
  const currentRequests = invite?.events.filter(event =>
    event.kind === 'request' && event.headSha === invite.headSha && event.baseSha === invite.baseSha,
  ) ?? [];
  const requested = new Set(currentRequests.map(event => event.component));
  const reviewedIds = new Set([...manual, ...requested]);
  // With conversations, a component awaits re-review while an older request is still
  // unresolved. A resolved request no longer holds it back.
  const previous = invite?.threads
    ? invite.threads.filter(thread => thread.stale && thread.status !== 'resolved').map(thread => thread.component)
    : invite?.previousRequestComponents;
  const pending = new Set(previous?.filter(id => !reviewedIds.has(id)));
  const requestedCount = targets.filter(id => requested.has(id)).length;
  const reviewedCount = targets.filter(id => reviewedIds.has(id)).length;
  const pendingCount = targets.filter(id => pending.has(id)).length;
  return {
    currentRequests, requested, pending, reviewedIds, reviewedCount, requestedCount, pendingCount,
    total: targets.length,
    unreviewedCount: targets.length - reviewedCount - pendingCount,
    manualCount: reviewedCount - requestedCount,
  };
}
