import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

import { fetchGraph, fetchImpact, normalizeGraph } from '../graphLoader';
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

  it('keeps axes.fuzz and components.x.fuzz and accepts a review without them', async () => {
    const withFuzz = {
      ...validReview,
      axes: { ...validReview.axes, fuzz: { enabled: true, findings: 2, overflow: 2, truncated: false } },
      components: {
        x: { change: 'modified', fuzz: { findings: 2, kinds: ['overflow'], headline: 'overflow at 2x text' } },
      },
    };
    vi.stubGlobal('fetch', vi.fn(async () => respond(JSON.stringify(withFuzz))));
    const review = await fetchReview('feat-a', 'latest');
    expect(review?.axes.fuzz?.findings).toBe(2);
    expect(review?.components.x.fuzz?.kinds).toEqual(['overflow']);

    vi.stubGlobal('fetch', vi.fn(async () => respond(JSON.stringify(validReview))));
    const old = await fetchReview('feat-a', 'latest');
    expect(old?.axes.fuzz).toBeUndefined();
    expect(old?.components['ui-button'].fuzz).toBeUndefined();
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

describe('fetchGraph', () => {
  const graph = {
    schemaVersion: 1,
    sha: 'abc',
    package: 'ds',
    errors: 0,
    nodes: [
      { id: 'a', kind: 'widget', name: 'A', component: 'a', hash: 'h' },
      { id: 'a', kind: 'widget', name: 'Duplicate' },
      { id: 'b', kind: 'token', name: 'B', global: true },
      { kind: 'widget', name: 'NoId' },
    ],
    edges: [{ from: 'a', to: 'b', kind: 'token', uncertain: false }, { from: 'a' }],
  };

  it('returns null for a 404, HTML, schemaVersion 2 or missing nodes', async () => {
    vi.stubGlobal('fetch', vi.fn(async () => respond('Not found', false)));
    expect(await fetchGraph('feat-a', 'latest')).toBeNull();
    vi.stubGlobal('fetch', vi.fn(async () => respond('<!doctype html><html></html>')));
    expect(await fetchGraph('feat-a', 'latest')).toBeNull();
    vi.stubGlobal('fetch', vi.fn(async () => respond(JSON.stringify({ ...graph, schemaVersion: 2 }))));
    expect(await fetchGraph('feat-a', 'latest')).toBeNull();
    vi.stubGlobal('fetch', vi.fn(async () => respond(JSON.stringify({ schemaVersion: 1, edges: [] }))));
    expect(await fetchGraph('feat-a', 'latest')).toBeNull();
    vi.stubGlobal('fetch', vi.fn(async () => { throw new Error('offline'); }));
    expect(await fetchGraph('feat-a', 'latest')).toBeNull();
  });

  it('normalizes nodes and edges and builds the versioned URL', async () => {
    const fetchMock = vi.fn(async () => respond(JSON.stringify(graph)));
    vi.stubGlobal('fetch', fetchMock);
    const result = await fetchGraph('feat-a', 'abc123');
    expect(result?.nodes.map((n) => n.name)).toEqual(['A', 'B']);
    expect(result?.nodes[1].global).toBe(true);
    expect(result?.edges).toEqual([{ from: 'a', to: 'b', kind: 'token', uncertain: false }]);
    const url = String((fetchMock.mock.calls[0] as unknown[])[0]);
    expect(url.endsWith('feat-a/morphix-graph/graph.json?v=abc123')).toBe(true);
  });

  it('treats missing edges as none', () => {
    expect(normalizeGraph({ schemaVersion: 1, nodes: [] })).toMatchObject({ nodes: [], edges: [] });
  });

  it('normalizes optional deprecated usage metadata without changing schema v1', () => {
    const result = normalizeGraph({
      schemaVersion: 1,
      nodes: [],
      deprecatedUsages: [
        { from: 'a', to: 'b', symbol: 'OldApi', package: 'ds', module: 'cards', file: 'lib/card.dart', line: 3, column: 7, introduced: true },
        { from: 'invalid' },
      ],
      analyzedPackages: ['ds', 4],
      skippedPackages: ['legacy'],
      addedDeprecatedUsageCount: 2,
    });
    expect(result?.deprecatedUsages).toEqual([
      { from: 'a', to: 'b', symbol: 'OldApi', package: 'ds', module: 'cards', file: 'lib/card.dart', line: 3, column: 7, introduced: true },
    ]);
    expect(result?.analyzedPackages).toEqual(['ds']);
    expect(result?.skippedPackages).toEqual(['legacy']);
    expect(result?.addedDeprecatedUsageCount).toBe(2);
    expect(normalizeGraph({ schemaVersion: 1, nodes: [] })?.deprecatedUsages).toBeUndefined();
  });
});

describe('fetchImpact', () => {
  it('returns null when absent or with another schemaVersion', async () => {
    vi.stubGlobal('fetch', vi.fn(async () => respond('Not found', false)));
    expect(await fetchImpact('feat-a', 'latest')).toBeNull();
    vi.stubGlobal('fetch', vi.fn(async () => respond(JSON.stringify({ schemaVersion: 2 }))));
    expect(await fetchImpact('feat-a', 'latest')).toBeNull();
  });

  it('defaults missing lists to empty', async () => {
    const fetchMock = vi.fn(async () =>
      respond(JSON.stringify({ schemaVersion: 1, changed: [{ id: 'a' }, 3], components: { a: { role: 'changed' } } })),
    );
    vi.stubGlobal('fetch', fetchMock);
    const result = await fetchImpact('feat-a', 'latest');
    expect(result).toMatchObject({ changed: [{ id: 'a' }], dependents: [], globals: [] });
    expect(result?.components?.a.role).toBe('changed');
    const url = String((fetchMock.mock.calls[0] as unknown[])[0]);
    expect(url.endsWith('feat-a/morphix-graph/impact.json')).toBe(true);
  });

  it('normalizes malformed globals, dependents and changed items', async () => {
    const body = {
      schemaVersion: 1,
      changed: [{ id: 'a', name: 'A', kind: 'token', change: 'bogus' }, { name: 'NoId' }],
      globals: [{ id: 'g', name: 'Theme' }, { id: 7, name: 'Bad' }, { id: 'h', components: 'x', feeders: [1, 'f'] }],
      dependents: [
        { id: 'd', via: 'a', path: ['a', 3, 'd'] },
        { id: 'e', name: 'E', depth: 'deep', uncertain: true },
        null,
      ],
    };
    vi.stubGlobal('fetch', vi.fn(async () => respond(JSON.stringify(body))));
    const result = await fetchImpact('feat-a', 'latest');
    expect(result?.changed).toEqual([{ id: 'a', name: 'A', kind: 'token', change: 'modified' }]);
    expect(result?.globals).toEqual([
      { id: 'g', name: 'Theme', reason: 'dependent', path: [], components: [] },
      { id: 'h', name: 'h', reason: 'dependent', path: [], components: [], feeders: ['f'] },
    ]);
    expect(result?.dependents).toEqual([
      { id: 'd', name: 'd', kind: 'symbol', depth: 1, path: ['a', 'd'], via: [] },
      { id: 'e', name: 'E', kind: 'symbol', depth: 1, path: [], via: [], uncertain: true },
    ]);
  });
});
