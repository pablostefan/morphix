import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { readReviewDraft, draftPrefix } from '../reviewDraft';
import type { MorphixManifest, UrlState } from '../../types/morphix';
import {
  captureReviewInviteToken,
  reviewProgress,
  reviewInviteErrorMessage,
  validateReviewInvite,
  validateReviewPayload,
  type ReviewInvite,
  type ReviewInvitePayload,
  type ReviewThread,
} from '../reviewInvite';
import { defaultFilter, filterThreads, threadActions, threadCounts } from '../reviewThreads';

const state: UrlState = {
  view: 'compare',
  componentId: 'button',
  storyId: 'default',
  baseBranch: 'main',
  headBranch: 'feature',
  baseVersion: 'latest',
  headVersion: 'latest',
  changedIds: [],
  mode: 'side-by-side',
  viewport: 'auto',
  customWidth: 1280,
  customHeight: 800,
  rotated: false,
  stageTheme: 'dark',
  textScale: 1,
  background: 'surface',
  zoom: 1,
  prNumber: 42,
  repoSlug: 'owner/repo',
  baseUrlOverride: 'https://base.example.com/build/',
  headUrlOverride: 'https://head.example.com/build/',
};

const invite: ReviewInvite = {
  repo: 'owner/repo',
  pr: 42,
  headSha: 'head-sha',
  baseSha: 'base-sha',
  baseUrl: 'https://base.example.com/build',
  headUrl: 'https://head.example.com/build/',
  allowComments: false,
  allowApproval: true,
  expiresAt: '2026-12-31T00:00:00.000Z',
  events: [],
};

const baseManifest: MorphixManifest = { schemaVersion: 1, build: { sha: 'base-sha' }, components: [] };
const headManifest: MorphixManifest = { schemaVersion: 1, build: { sha: 'head-sha' }, components: [] };

beforeEach(() => {
  vi.stubGlobal('window', {
    location: {
      origin: 'https://studio.example.com',
      href: 'https://studio.example.com/review?pr=42&vbase=old-base&vhead=old-head#review=secret-token',
      pathname: '/review',
      search: '?pr=42&vbase=old-base&vhead=old-head',
      hash: '#review=secret-token',
    },
    history: { state: { route: 'review' }, replaceState: vi.fn() },
  });
});

afterEach(() => vi.unstubAllGlobals());

describe('review invitation URL handling', () => {
  it('captures the token from the fragment and removes it from the address', () => {
    expect(captureReviewInviteToken()).toBe('secret-token');
    expect(window.history.replaceState).toHaveBeenCalledWith(
      { route: 'review' },
      '',
      '/review?pr=42',
    );
  });

  it('validates the invited repository, PR, preview origins and build SHAs', () => {
    expect(validateReviewInvite(invite, state, baseManifest, headManifest)).toBeNull();
    expect(validateReviewInvite(invite, { ...state, repoSlug: 'other/repo' }, baseManifest, headManifest))
      .toContain('repository');
    expect(validateReviewInvite(invite, { ...state, prNumber: 7 }, baseManifest, headManifest))
      .toContain('pull request');
    expect(validateReviewInvite(invite, state, baseManifest, { ...headManifest, build: { sha: 'stale' } }))
      .toContain('Refresh both previews');
    expect(validateReviewInvite({ ...invite, headUrl: 'https://studio.example.com/build' }, state, baseManifest, headManifest))
      .toContain('separate origin');
    expect(validateReviewInvite({ ...invite, headUrl: 'javascript:alert(1)' }, state, baseManifest, headManifest))
      .toContain('invalid preview URLs');
  });

  it('shows that a stale PR needs a fresh invitation', () => {
    expect(reviewInviteErrorMessage(409))
      .toBe('The preview builds are out of date. Refresh both previews, then reopen this same invitation link.');
    expect(reviewInviteErrorMessage(410))
      .toContain('closed or merged');
    expect(validateReviewInvite(invite, state, baseManifest, { ...headManifest, build: { sha: 'stale' } }))
      .toBe('The preview builds are out of date. Refresh both previews, then reopen this same invitation link.');
  });
});

describe('review invitation payload bounds', () => {
  const payload: ReviewInvitePayload = {
    kind: 'request',
    name: 'Ana',
    text: 'Please adjust the spacing.',
    component: 'button',
    story: 'default',
    side: 'head',
    headSha: 'head-sha',
    baseSha: 'base-sha',
  };

  it('requires a name for requests only', () => {
    expect(validateReviewPayload({ ...payload, name: '  ' })).toContain('name');
    expect(validateReviewPayload({ ...payload, name: undefined })).toContain('name');
    expect(validateReviewPayload({ ...payload, kind: 'reply', name: undefined })).toBeNull();
  });

  it('accepts a marked region that reaches the capture edge', () => {
    expect(validateReviewPayload({
      ...payload,
      region: { x: 0.9, y: 0.9, width: 0.1, height: 0.1 },
    })).toBeNull();
  });

  it('accepts pins on the edge but rejects out-of-bounds pins', () => {
    const region = { x: 0, y: 1, width: 0, height: 0 };
    expect(validateReviewPayload({ ...payload, region })).toBeNull();
    expect(validateReviewPayload({ ...payload, region: { ...region, x: 1.01 } })).not.toBeNull();
    expect(validateReviewPayload({ ...payload, kind: 'approve', region })).not.toBeNull();
  });

  it('rejects regions beyond the edge, one-dimensional regions and oversized messages', () => {
    expect(validateReviewPayload({
      ...payload,
      region: { x: 0.9, y: 0.9, width: 0.1001, height: 0.1 },
    })).toContain('outside the capture');
    expect(validateReviewPayload({
      ...payload,
      region: { x: 0, y: 0, width: 0, height: 0.1 },
    })).toContain('outside the capture');
    expect(validateReviewPayload({ ...payload, text: 'x'.repeat(2001) }))
      .toContain('2,000 characters');
  });

  it('accepts approval-only invites without enabling a comment payload', () => {
    const approvalOnlyInvite = { ...invite, allowComments: false, allowApproval: true };
    expect(approvalOnlyInvite.allowApproval).toBe(true);
    expect(approvalOnlyInvite.allowComments).toBe(false);
    expect(validateReviewPayload({ ...payload, kind: 'approve', text: 'Visually approved.' })).toBeNull();
  });
});

describe('review progress', () => {
  const request = {
    ...invite, id: '1', kind: 'request', component: 'a', story: 'default',
    side: 'base', text: 'More space', createdAt: '2026-12-14',
  } as const;

  it('counts confirmed requests once per target regardless of side, story or manual check', () => {
    const result = reviewProgress(['a', 'b', 'c'], new Set(['a', 'b']), {
      ...invite, events: [
        request, { ...request, id: '2', side: 'head', story: 'other' },
        { ...request, id: '3', kind: 'approve', component: 'c' },
        { ...request, id: '4', component: 'unrelated' },
      ],
    });
    expect(result).toMatchObject({ reviewedCount: 2, requestedCount: 1, manualCount: 1, unreviewedCount: 1 });
  });

  it('requires a fresh decision for old requests and ignores stale events', () => {
    const result = reviewProgress(['a', 'b', 'c', 'd'], new Set(['b']), {
      ...invite, previousRequestComponents: ['a', 'b', 'c'],
      events: [request, { ...request, component: 'c', headSha: 'old' }],
    });
    expect(result.pending).toEqual(new Set(['c']));
    expect(result).toMatchObject({ reviewedCount: 2, pendingCount: 1, unreviewedCount: 1 });
  });
});

describe('review threads', () => {
  const thread = (over: Partial<ReviewThread>): ReviewThread => ({
    id: '1', status: 'open', component: 'button', story: 'default', side: 'head', text: 'x',
    headSha: 'old', baseSha: 'b', stale: false, author: { role: 'reviewer' },
    createdAt: '2026-12-14T10:00:00Z', updatedAt: '2026-12-14T10:00:00Z', messages: [], ...over,
  });

  it('accepts only intact developer drafts for the current request and version', async () => {
    const developer = { ...invite, role: 'developer' as const, allowComments: true };
    const encode = async (extra = {}) => {
      const payload = JSON.stringify({
        repo: invite.repo, pr: invite.pr, headSha: invite.headSha, baseSha: invite.baseSha,
        target: '1', lastId: '1', kind: 'fix', text: 'Correção disponível.', expiresAt: Date.now() + 60_000, ...extra,
      });
      const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(payload));
      return draftPrefix + Array.from(new Uint8Array(digest), b => b.toString(16).padStart(2, '0')).join('') + ':' + payload;
    };
    const raw = await encode();
    expect(await readReviewDraft(raw, developer, thread({}))).toMatchObject({ kind: 'fix', text: 'Correção disponível.' });
    await expect(readReviewDraft(raw.replace('Correção', 'Outra'), developer, thread({}))).rejects.toThrow();
    await expect(readReviewDraft(raw, { ...developer, role: 'reviewer' }, thread({}))).rejects.toThrow();
    await expect(readReviewDraft(raw, developer, thread({ status: 'awaiting' }))).rejects.toThrow();
    expect(await readReviewDraft(await encode({ kind: 'reply' }), developer, thread({ status: 'awaiting' })))
      .toMatchObject({ kind: 'reply' });
    for (const extra of [{ repo: 'other/repo' }, { pr: 43 }, { headSha: 'old' }, { baseSha: 'old' },
      { target: '2' }, { lastId: '2' }, { expiresAt: 1 }, { kind: 'resolve' }, { text: '' }]) {
      await expect(readReviewDraft(await encode(extra), developer, thread({}))).rejects.toThrow();
    }
  });

  it('filters by status, component and accessibility, newest activity first', () => {
    const list = [
      thread({ id: '1' }),
      thread({ id: '2', updatedAt: '2026-12-14T11:00:00Z' }),
      thread({ id: '3', topic: 'a11y' }),
      thread({ id: '4', status: 'awaiting' }),
      thread({ id: '5', component: 'card' }),
    ];
    expect(filterThreads(list, { status: 'open' }).map(t => t.id)).toEqual(['2', '1', '3', '5']);
    expect(filterThreads(list, { status: 'open', a11yOnly: true }).map(t => t.id)).toEqual(['3']);
    expect(filterThreads(list, { status: 'open', component: 'card' }).map(t => t.id)).toEqual(['5']);
    expect(threadCounts(list)).toMatchObject({ open: 4, awaiting: 1, resolved: 0, a11y: 1 });
    expect(defaultFilter([thread({ status: 'awaiting' })])).toBe('awaiting');
  });

  it('chooses the pending status for a component and scopes its counts', () => {
    const list = [
      thread({ id: 'button-open', component: 'button', status: 'open' }),
      thread({ id: 'card-awaiting', component: 'card', status: 'awaiting' }),
      thread({ id: 'card-resolved', component: 'card', status: 'resolved' }),
    ];
    expect(defaultFilter(list, 'button')).toBe('open');
    expect(defaultFilter(list, 'card')).toBe('awaiting');
    expect(threadCounts(list, 'card')).toMatchObject({ open: 0, awaiting: 1, resolved: 1 });
  });

  it('scopes status counts to accessibility requests when that filter is active', () => {
    const list = [
      thread({ id: 'card-visual', component: 'card', status: 'open' }),
      thread({ id: 'card-a11y', component: 'card', status: 'resolved', topic: 'a11y' }),
    ];
    expect(threadCounts(list, 'card')).toMatchObject({ open: 1, resolved: 1, a11y: 1 });
    expect(threadCounts(list, 'card', true)).toMatchObject({ open: 0, resolved: 1, a11y: 1 });
  });

  it('limits actions by role and status', () => {
    expect(threadActions(thread({}), 'developer')).toEqual(['fix']);
    expect(threadActions(thread({ status: 'awaiting' }), 'developer')).toEqual([]);
    expect(threadActions(thread({}), 'reviewer')).toEqual(['resolve']);
    expect(threadActions(thread({ status: 'awaiting' }), 'reviewer')).toEqual(['resolve', 'reopen']);
    expect(threadActions(thread({ status: 'resolved' }), 'reviewer')).toEqual(['reopen']);
  });

  it('keeps a component awaiting re-review only while an old request is unresolved', () => {
    const base = { ...invite, events: [] };
    const open = reviewProgress(['button'], new Set(), { ...base, threads: [thread({ stale: true })] });
    expect(open.pending.has('button')).toBe(true);
    const resolved = reviewProgress(['button'], new Set(), { ...base, threads: [thread({ stale: true, status: 'resolved' })] });
    expect(resolved.pending.has('button')).toBe(false);
  });

  it('allows empty text for fix and resolve only', () => {
    const payload = { text: '', component: 'button', story: 'default', side: 'head', headSha: 'h', baseSha: 'b', target: '1' } as const;
    expect(validateReviewPayload({ ...payload, kind: 'resolve' })).toBeNull();
    expect(validateReviewPayload({ ...payload, kind: 'fix' })).toBeNull();
    expect(validateReviewPayload({ ...payload, kind: 'reply' })).not.toBeNull();
    expect(validateReviewPayload({ ...payload, kind: 'reply', text: 'ok', name: ' ' })).not.toBeNull();
  });
});
