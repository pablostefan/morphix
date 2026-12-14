import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import {
  DEMO_IMPACT_GRAPH,
  DEMO_IMPACT_INDEX,
  fetchImpactCutDiff,
  DEMO_IMPACT_PRS,
  fetchImpactIndex,
  fetchSupportSnapshot,
  fetchRegressionSnapshot,
  fetchImpactInventory,
  fetchImpactPrDetail,
  loadImpactCenterData,
} from '../impactLoader';
import { blastRadius, resolveFocus } from '../graphLayout';
import { parseUrlState, serializeUrlState } from '../urlState';

describe('urlState impact view', () => {
  it('preserves the support tab in a shared URL', () => {
    const state = parseUrlState('?view=impact&section=support');
    expect(state.impactSection).toBe('support');
    expect(parseUrlState(serializeUrlState(state))).toEqual(state);
  });

  it('parses and serializes ?view=impact with automatic section selection', () => {
    const state = parseUrlState('?view=impact');
    expect(state.view).toBe('impact');
    expect(state.impactSection).toBeUndefined();

    const serialized = serializeUrlState(state);
    const params = new URLSearchParams(serialized);
    expect(params.get('view')).toBe('impact');
    expect(params.has('section')).toBe(false);
    expect(params.has('compare')).toBe(false);
    expect(parseUrlState(serialized)).toEqual(state);
  });

  it('parses and serializes ?view=impact&section=prs&impactPr=42', () => {
    const state = parseUrlState('?view=impact&section=prs&impactPr=42');
    expect(state.view).toBe('impact');
    expect(state.impactSection).toBe('prs');
    expect(state.impactPr).toBe('42');

    const serialized = serializeUrlState(state);
    const params = new URLSearchParams(serialized);
    expect(params.get('view')).toBe('impact');
    expect(params.get('section')).toBe('prs');
    expect(params.get('impactPr')).toBe('42');
    expect(parseUrlState(serialized)).toEqual(state);
  });

  it('parses and serializes ?view=impact&section=cuts&from=rc1&to=rc2', () => {
    const state = parseUrlState('?view=impact&section=cuts&from=rc1&to=rc2');
    expect(state.view).toBe('impact');
    expect(state.impactSection).toBe('cuts');
    expect(state.cutFrom).toBe('rc1');
    expect(state.cutTo).toBe('rc2');

    const serialized = serializeUrlState(state);
    const params = new URLSearchParams(serialized);
    expect(params.get('view')).toBe('impact');
    expect(params.get('section')).toBe('cuts');
    expect(params.get('from')).toBe('rc1');
    expect(params.get('to')).toBe('rc2');
    expect(parseUrlState(serialized)).toEqual(state);
  });

  it('redirects the old settings link to automatic selection', () => {
    const state = parseUrlState('?view=impact&section=settings');
    expect(state.view).toBe('impact');
    expect(state.impactSection).toBeUndefined();

    const serialized = serializeUrlState(state);
    const params = new URLSearchParams(serialized);
    expect(params.get('view')).toBe('impact');
    expect(params.has('section')).toBe(false);
    expect(parseUrlState(serialized)).toEqual(state);
  });

  it('keeps ?view=graph backward-compatible', () => {
    const state = parseUrlState('?view=graph&head=feat-a&symbol=DsSpacing');
    expect(state.view).toBe('graph');
    expect(state.impactSection).toBe('graph');
    expect(state.headBranch).toBe('feat-a');
    expect(state.symbol).toBe('DsSpacing');

    const serialized = serializeUrlState(state);
    const params = new URLSearchParams(serialized);
    expect(params.get('view')).toBe('graph');
    expect(params.has('section')).toBe(false);
    expect(params.has('compare')).toBe(false);
    expect(params.get('symbol')).toBe('DsSpacing');
    expect(parseUrlState(serialized)).toEqual(state);
  });
});

describe('impactLoader', () => {
  it('resolves demo PR, release and token links in the same dependency graph', () => {
    const graph = DEMO_IMPACT_GRAPH;
    const button = resolveFocus(graph, { componentId: 'ds_button' });
    expect(button).toBe(DEMO_IMPACT_PRS['42'].changedComponents[0].graphNodeId);
    const page = resolveFocus(graph, { componentId: 'order_history_page' });
    expect(blastRadius(graph, button!)?.dependents.get(page!)?.depth).toBe(2);
    const token = resolveFocus(graph, { symbol: 'DsSpacing' });
    expect(blastRadius(graph, token!)?.dependents.has(button!)).toBe(true);
  });

  const originalFetch = globalThis.fetch;

  beforeEach(() => {
    vi.stubGlobal('window', {
      location: { href: 'https://studio.test/morphix/index.html' },
    });
  });

  afterEach(() => {
    globalThis.fetch = originalFetch;
    vi.unstubAllGlobals();
    vi.restoreAllMocks();
  });

  it('loadImpactCenterData({ isStandaloneDemo: true }) uses demo only without published data', async () => {
    globalThis.fetch = vi.fn(async () => new Response(null, { status: 404 }));
    const result = await loadImpactCenterData({ isStandaloneDemo: true });
    expect(result.index).toBe(DEMO_IMPACT_INDEX);
    expect(result.isDemo).toBe(true);
    expect(result.source).toBe('demo');
  });

  it('loads support from the scoped site and rejects mismatched teams', async () => {
    globalThis.fetch = vi.fn(async () => Response.json({
      schemaVersion: 1, teamScope: 'checkout', issues: [],
    }));
    expect(await fetchSupportSnapshot('checkout')).toEqual([]);
    expect(globalThis.fetch).toHaveBeenCalledWith(
      'https://studio.test/morphix/_morphix/impact/support.json', { cache: 'no-store' },
    );
    await expect(fetchSupportSnapshot('profile')).rejects.toThrow();
  });

  it('distinguishes missing support data from failed requests', async () => {
    globalThis.fetch = vi.fn(async () => new Response(null, { status: 404 }));
    expect(await fetchSupportSnapshot()).toEqual([]);
    globalThis.fetch = vi.fn(async () => new Response(null, { status: 403 }));
    await expect(fetchSupportSnapshot()).rejects.toThrow();
  });

  it('loads the optional regression snapshot from its sibling URL and validates team scope', async () => {
    const row = {
      issueId: 'issue-1', componentId: 'button', scenario: 'default', fixPr: '12',
      testPath: 'test/components/button_test.dart',
      baseSha: '1111111111111111111111111111111111111111',
      headSha: '2222222222222222222222222222222222222222', before: 'failed', after: 'passed',
    };
    globalThis.fetch = vi.fn(async () => Response.json({ schemaVersion: 1, teamScope: 'checkout', regressions: [row] }));
    expect(await fetchRegressionSnapshot('checkout')).toEqual([row]);
    expect(globalThis.fetch).toHaveBeenCalledWith(
      'https://studio.test/morphix/_morphix/impact/regressions.json', { cache: 'no-store' },
    );
    await expect(fetchRegressionSnapshot('profile')).rejects.toThrow(/teamScope/);
  });

  it('treats a missing optional regression snapshot as empty and propagates other errors', async () => {
    globalThis.fetch = vi.fn(async () => new Response(null, { status: 404 }));
    await expect(fetchRegressionSnapshot()).resolves.toEqual([]);
    globalThis.fetch = vi.fn(async () => new Response(null, { status: 403 }));
    await expect(fetchRegressionSnapshot()).rejects.toThrow();
  });

  it('prefers a published index and skips loading the inventory', async () => {
    globalThis.fetch = vi.fn(async () => Response.json({ schemaVersion: 1, prs: [], cuts: [] }));
    const result = await loadImpactCenterData({ isStandaloneDemo: true });
    expect(result.isDemo).toBe(false);
    expect(globalThis.fetch).toHaveBeenCalledTimes(1);
  });

  it('keeps unavailable Git history distinct from a confirmed empty range', async () => {
    globalThis.fetch = vi.fn(async () => Response.json({
      schemaVersion: 1, from: { id: 'rc2' }, to: { id: 'rc3' },
      historyAvailable: false,
      summary: { commitsCount: 0, authorsCount: 0, prsCount: 0, componentsAdded: 1 },
    }));
    const { diff } = await fetchImpactCutDiff('rc2', 'rc3');
    expect(diff?.summary).toEqual({
      commitsCount: null, authorsCount: null, prsCount: null, componentsAdded: 1,
    });
  });

  it('rejects a different interval and never infers additions from a missing base', async () => {
    globalThis.fetch = vi.fn(async (input) => {
      const url = String(input);
      if (url.includes('/diffs/')) {
        return Response.json({ schemaVersion: 1, from: { id: 'other' }, to: { id: 'rc3' } });
      }
      if (url.endsWith('rc3.json')) return Response.json({ schemaVersion: 1, id: 'rc3' });
      return new Response(null, { status: 404 });
    });
    expect((await fetchImpactCutDiff('rc2', 'rc3')).diff).toBeNull();
    expect(globalThis.fetch).toHaveBeenCalledTimes(3);
  });

  it('fetchImpactIndex, fetchImpactInventory, fetchImpactPrDetail return null on HTTP 404', async () => {
    globalThis.fetch = vi.fn(async () => new Response('Not Found', { status: 404 })) as typeof fetch;

    await expect(fetchImpactIndex()).resolves.toBeNull();
    await expect(fetchImpactInventory()).resolves.toBeNull();
    await expect(fetchImpactPrDetail('42')).resolves.toBeNull();
  });

  it('fetchImpactIndex, fetchImpactInventory, fetchImpactPrDetail return null on unsupported schemaVersion: 2', async () => {
    globalThis.fetch = vi.fn(async (input) => {
      const url = String(input);
      if (url.endsWith('index.json')) {
        return new Response(
          JSON.stringify({ schemaVersion: 2, prs: [], cuts: [] }),
          { status: 200 },
        );
      }
      if (url.endsWith('inventory.json')) {
        return new Response(
          JSON.stringify({ schemaVersion: 2, items: [] }),
          { status: 200 },
        );
      }
      return new Response(
        JSON.stringify({ schemaVersion: 2, number: '42' }),
        { status: 200 },
      );
    }) as typeof fetch;

    await expect(fetchImpactIndex()).resolves.toBeNull();
    await expect(fetchImpactInventory()).resolves.toBeNull();
    await expect(fetchImpactPrDetail('42')).resolves.toBeNull();
  });

  it("fetchImpactPrDetail('42', { isDemo: true }) returns demo PR detail with changedComponents, impacted, and risk", async () => {
    const detail = await fetchImpactPrDetail('42', { isDemo: true });
    expect(detail).toBe(DEMO_IMPACT_PRS['42']);
    expect(detail).not.toBeNull();
    expect(detail!.changedComponents.length).toBeGreaterThan(0);
    expect(detail!.impacted.length).toBeGreaterThan(0);
    expect(detail!.risk).toEqual({
      level: 'high',
      reasons: ['global_change', 'visual_changes'],
    });
  });
});
