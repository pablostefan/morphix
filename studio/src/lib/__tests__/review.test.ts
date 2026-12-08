import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

import { fetchReview, loadStudioData } from '../manifestLoader';

const validReview = {
  schemaVersion: 1,
  sha: 'abc123',
  baseSha: 'def456',
  axes: { visual: { enabled: true, changedComponents: 1 } },
  components: { 'ui-button': { change: 'modified', visual: { status: 'changed' } } },
};

function respond(body: string, ok = true) {
  return { ok, text: async () => body };
}

beforeEach(() => {
  vi.stubGlobal('window', { location: { href: 'https://cdn.example.com/ds/', search: '' } });
});

afterEach(() => {
  vi.unstubAllGlobals();
});

describe('fetchReview', () => {
  it('returns null for a 404', async () => {
    vi.stubGlobal('fetch', vi.fn(async () => respond('Not found', false)));
    expect(await fetchReview('feat-a', 'latest')).toBeNull();
  });

  it('returns null for an HTML SPA fallback', async () => {
    vi.stubGlobal('fetch', vi.fn(async () => respond('<!doctype html><html></html>')));
    expect(await fetchReview('feat-a', 'latest')).toBeNull();
  });

  it('returns null for schemaVersion 2', async () => {
    vi.stubGlobal(
      'fetch',
      vi.fn(async () => respond(JSON.stringify({ ...validReview, schemaVersion: 2 }))),
    );
    expect(await fetchReview('feat-a', 'latest')).toBeNull();
  });

  it('returns null when axes or components are missing', async () => {
    vi.stubGlobal(
      'fetch',
      vi.fn(async () => respond(JSON.stringify({ schemaVersion: 1, sha: 'a', baseSha: 'b' }))),
    );
    expect(await fetchReview('feat-a', 'latest')).toBeNull();
  });

  it('returns null when fetch rejects', async () => {
    vi.stubGlobal('fetch', vi.fn(async () => { throw new Error('offline'); }));
    expect(await fetchReview('feat-a', 'latest')).toBeNull();
  });

  it('returns the review and builds the versioned URL', async () => {
    const fetchMock = vi.fn(async () => respond(JSON.stringify(validReview)));
    vi.stubGlobal('fetch', fetchMock);
    expect(await fetchReview('feat-a', 'abc123')).toEqual(validReview);
    const url = String((fetchMock.mock.calls[0] as unknown[])[0]);
    expect(url.endsWith('feat-a/morphix-review.json?v=abc123')).toBe(true);
  });
});

describe('loadStudioData review', () => {
  it('yields review null when morphix-review.json is missing', async () => {
    const manifest = { schemaVersion: 1, build: {}, components: [] };
    vi.stubGlobal(
      'fetch',
      vi.fn(async (url: string) =>
        url.includes('morphix_manifest.json')
          ? respond(JSON.stringify(manifest))
          : respond('Not found', false),
      ),
    );
    const result = await loadStudioData({
      baseBranch: 'main',
      headBranch: 'feat-a',
      baseVersion: 'latest',
      headVersion: 'latest',
      baseUrlOverride: '',
      headUrlOverride: '',
      localUrlOverride: '',
    });
    expect(result.isStandaloneDemo).toBe(false);
    expect(result.review).toBeNull();
    expect(result.diffReport).toBeNull();
  });
});
