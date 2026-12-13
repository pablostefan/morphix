import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import {
  DEMO_IMPACT_INDEX,
  DEMO_IMPACT_INVENTORY,
  DEMO_IMPACT_PRS,
  fetchImpactIndex,
  fetchImpactInventory,
  fetchImpactPrDetail,
  loadImpactCenterData,
} from '../impactLoader';
import { parseUrlState, serializeUrlState } from '../urlState';

describe('urlState impact view', () => {
  it('parses and serializes ?view=impact defaulting to overview section', () => {
    const state = parseUrlState('?view=impact');
    expect(state.view).toBe('impact');
    expect(state.impactSection).toBe('overview');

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

  it('parses and serializes ?view=impact&section=settings', () => {
    const state = parseUrlState('?view=impact&section=settings');
    expect(state.view).toBe('impact');
    expect(state.impactSection).toBe('settings');

    const serialized = serializeUrlState(state);
    const params = new URLSearchParams(serialized);
    expect(params.get('view')).toBe('impact');
    expect(params.get('section')).toBe('settings');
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

  it('loadImpactCenterData({ isStandaloneDemo: true }) returns demo index and inventory', async () => {
    const result = await loadImpactCenterData({ isStandaloneDemo: true });
    expect(result.index).toBe(DEMO_IMPACT_INDEX);
    expect(result.inventory).toBe(DEMO_IMPACT_INVENTORY);
    expect(result.isDemo).toBe(true);
    expect(result.source).toBe('demo');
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
