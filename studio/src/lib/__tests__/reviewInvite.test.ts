import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import type { MorphixManifest, UrlState } from '../../types/morphix';
import {
  captureReviewInviteToken,
  reviewProgress,
  reviewInviteErrorMessage,
  validateReviewInvite,
  validateReviewPayload,
  type ReviewInvite,
  type ReviewInvitePayload,
} from '../reviewInvite';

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
    text: 'Please adjust the spacing.',
    component: 'button',
    story: 'default',
    side: 'head',
    headSha: 'head-sha',
    baseSha: 'base-sha',
  };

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
