import { beforeEach, describe, expect, it, vi } from 'vitest';

import { buildFigmaEmbedUrl, isSafeFigmaUrl } from '../figma';
import { computeDiffDisplay } from '../diffCrop';
import { computeFitZoom } from '../fitZoom';
import { formatPercent } from '../format';
import {
  buildDirectComponentUrl,
  buildEmbedUrl,
  parseFlutterMessage,
  resolveBranchBaseUrl,
} from '../iframeBridge';
import { mergeAndDiffComponents } from '../manifestLoader';
import {
  parseUrlState,
  pullRequestUrl,
  resolveViewportDimensions,
  serializeUrlState,
} from '../urlState';
import type { ManifestComponent, MorphixManifest } from '../../types/morphix';

function component(
  id: string,
  overrides: Partial<ManifestComponent> = {},
): ManifestComponent {
  return {
    id,
    title: id,
    description: '',
    category: 'General',
    tags: [],
    sourcePaths: [],
    previewFiles: [],
    stories: [{ id: 'default', name: 'Default' }] as ManifestComponent['stories'],
    ...overrides,
  };
}

function manifest(...components: ManifestComponent[]): MorphixManifest {
  return { schemaVersion: 1, components };
}

describe('formatPercent', () => {
  it('scales the precision with the value', () => {
    expect(formatPercent(undefined)).toBe('0%');
    expect(formatPercent(0)).toBe('0%');
    expect(formatPercent(Number.NaN)).toBe('0%');
    expect(formatPercent(0.123)).toBe('0.12%');
    expect(formatPercent(1.26)).toBe('1.3%');
    expect(formatPercent(12.4)).toBe('12%');
  });
});

describe('figma', () => {
  it('accepts only https figma.com links', () => {
    expect(isSafeFigmaUrl('https://www.figma.com/design/abc')).toBe(true);
    expect(isSafeFigmaUrl('https://figma.com/file/abc')).toBe(true);
    expect(isSafeFigmaUrl('http://www.figma.com/design/abc')).toBe(false);
    expect(isSafeFigmaUrl('https://figma.com.evil.io/x')).toBe(false);
    expect(isSafeFigmaUrl('javascript:alert(1)')).toBe(false);
    expect(isSafeFigmaUrl('')).toBe(false);
    expect(isSafeFigmaUrl(undefined)).toBe(false);
  });

  it('builds an encoded embed url or null', () => {
    const url = buildFigmaEmbedUrl('https://www.figma.com/design/abc?node-id=1-2');
    expect(url).toContain('https://www.figma.com/embed?embed_host=morphix&url=');
    expect(url).toContain(encodeURIComponent('node-id=1-2'));
    expect(buildFigmaEmbedUrl('https://example.com')).toBeNull();
  });
});

describe('computeFitZoom', () => {
  const pane = { width: 1000, height: 800 };

  it('defaults to 100% without a pane or content', () => {
    expect(computeFitZoom(null, [{ width: 100, height: 100 }])).toBe(1);
    expect(computeFitZoom({ width: 0, height: 0 }, [])).toBe(1);
    expect(computeFitZoom(pane, [])).toBe(1);
    expect(computeFitZoom(pane, [{ width: 0, height: 50 }])).toBe(1);
  });

  it('fits the entire page and stage padding without enlarging it', () => {
    const page = { width: 390, height: 844 };
    expect(computeFitZoom({ width: 614, height: 241 }, [], page)).toBeCloseTo(241 / 892);
    expect(computeFitZoom({ width: 900, height: 960 }, [], page)).toBe(1);
  });

  it('fills about half of the pane in 25% steps', () => {
    // raw = min(500/200, 400/100) = 2.5
    expect(computeFitZoom(pane, [{ width: 200, height: 100 }])).toBe(2.5);
    // raw = min(500/180, 400/100) = 2.77 -> 2.75
    expect(computeFitZoom(pane, [{ width: 180, height: 100 }])).toBe(2.75);
  });

  it('uses the largest frame and clamps to 0.5..3', () => {
    expect(
      computeFitZoom(pane, [
        { width: 100, height: 100 },
        { width: 1000, height: 100 },
      ]),
    ).toBe(0.5);
    expect(computeFitZoom(pane, [{ width: 10, height: 10 }])).toBe(3);
  });
});

describe('url state', () => {
  it('parses an empty url as compare with defaults', () => {
    const s = parseUrlState('');
    expect(s.view).toBe('compare');
    expect(s.mode).toBe('side-by-side');
    expect(s.viewport).toBe('mobile');
    expect(s.stageTheme).toBe('light');
    expect(s.zoom).toBe(0);
    expect(s.baseBranch).toBe('main');
  });

  it('opens compare for current and legacy URLs', () => {
    expect(parseUrlState('?compare=1').view).toBe('compare');
    expect(parseUrlState('?base=main&head=feat').view).toBe('compare');
    expect(parseUrlState('?compare=0').view).toBe('compare');
    expect(parseUrlState('?compare=0&base=main').view).toBe('compare');
    expect(parseUrlState('?view=impact&compare=0').view).toBe('impact');
    expect(parseUrlState('?view=graph&compare=0').view).toBe('graph');
    expect(serializeUrlState(parseUrlState('?compare=0'))).toContain('compare=1');
  });

  it('rejects invalid values and clamps numbers', () => {
    const s = parseUrlState(
      '?mode=bogus&vp=huge&scale=99&w=10&h=99999&zoom=fit&bg=neon',
    );
    expect(s.mode).toBe('side-by-side');
    expect(s.viewport).toBe('mobile');
    expect(s.textScale).toBe(3);
    expect(s.customWidth).toBe(240);
    expect(s.customHeight).toBe(1600);
    expect(s.zoom).toBe(0);
    expect(s.background).toBe('surface');
    expect(parseUrlState('?zoom=9').zoom).toBe(4);
  });

  it('validates pr, repo and prUrl', () => {
    const ok = parseUrlState('?pr=12&repo=acme/design-system');
    expect(ok.prNumber).toBe(12);
    expect(ok.repoSlug).toBe('acme/design-system');
    expect(parseUrlState('?repo=not a slug').repoSlug).toBeUndefined();
    expect(parseUrlState('?pr=-3').prNumber).toBeUndefined();
    expect(parseUrlState('?prUrl=http://x.test/pr/1').prUrl).toBeUndefined();
    const azure = parseUrlState(
      '?prUrl=https://dev.azure.com/o/p/_git/r/pullrequest/42',
    );
    expect(azure.prUrl).toContain('pullrequest/42');
    expect(azure.prNumber).toBe(42);
  });

  it('round-trips through serialize and parse', () => {
    const original = parseUrlState(
      '?compare=1&base=main&head=feat&component=ds_button&story=primary' +
        '&mode=curtain&vp=custom&w=500&h=700&rot=1&theme=dark&scale=1.5' +
        '&bg=grid&zoom=2&brand=alt&changed=a,b&vhead=abc123',
    );
    const again = parseUrlState(serializeUrlState(original));
    expect(again).toEqual(original);
  });

  it('omits defaults from the serialized url', () => {
    const query = serializeUrlState(parseUrlState(''));
    expect(query).not.toContain('vp=');
    expect(query).not.toContain('mode=');
    expect(query).not.toContain('theme=');
    expect(query).not.toContain('zoom=');
  });

  it('resolves viewport sizes, honoring rotation', () => {
    const mobile = resolveViewportDimensions(parseUrlState('?vp=mobile'));
    expect(mobile.width).toBe(390);
    expect(mobile.height).toBe(844);
    const rotated = resolveViewportDimensions(parseUrlState('?vp=mobile&rot=1'));
    expect(rotated.width).toBe(844);
    expect(resolveViewportDimensions(parseUrlState('?compare=1'))).toEqual(mobile);
    const auto = serializeUrlState(parseUrlState('?vp=auto'));
    expect(resolveViewportDimensions(parseUrlState(auto)).width).toBeNull();
    const custom = resolveViewportDimensions(parseUrlState('?vp=custom&w=500&h=600'));
    expect(custom.label).toContain('500');
  });

  it('builds the pull request link', () => {
    expect(pullRequestUrl({ prNumber: 3, repoSlug: 'a/b' })).toBe(
      'https://github.com/a/b/pull/3',
    );
    expect(
      pullRequestUrl({ prNumber: 3, repoSlug: 'a/b', prUrl: 'https://x.test/3' }),
    ).toBe('https://x.test/3');
    expect(pullRequestUrl({})).toBeNull();
  });
});

describe('iframe bridge', () => {
  beforeEach(() => {
    vi.stubGlobal('window', {
      location: { href: 'https://studio.test/morphix/index.html' },
    });
  });

  it('resolves the branch base url', () => {
    expect(resolveBranchBaseUrl('feat-x')).toBe('./feat-x/');
    expect(resolveBranchBaseUrl('')).toBe('./main/');
    expect(resolveBranchBaseUrl('a/b')).toBe('./a%2Fb/');
    expect(resolveBranchBaseUrl('x', 'https://cdn.test/p')).toBe('https://cdn.test/p/');
  });

  it('builds the embed url with only the set params', () => {
    const url = new URL(
      buildEmbedUrl({
        branchSlug: 'feat',
        componentId: 'ds_button',
        storyId: 'primary',
        stageTheme: 'dark',
        textScale: 1.5,
        background: 'grid',
        zoom: 0,
        version: 'latest',
        reloadKey: 0,
      }),
    );
    expect(url.pathname).toBe('/morphix/feat/');
    expect(url.searchParams.get('embed')).toBe('1');
    expect(url.searchParams.get('theme')).toBe('dark');
    expect(url.searchParams.get('textScale')).toBe('1.5');
    expect(url.searchParams.has('v')).toBe(false);
    expect(url.searchParams.has('r')).toBe(false);
    expect(url.searchParams.has('brand')).toBe(false);
  });

  it('adds version, brand and reload key when present', () => {
    const url = new URL(
      buildEmbedUrl({
        branchSlug: 'feat',
        componentId: 'c',
        storyId: 's',
        stageTheme: 'light',
        textScale: 1,
        background: 'surface',
        zoom: 2,
        brand: 'alt',
        version: 'abc',
        reloadKey: 3,
      }),
    );
    expect(url.searchParams.get('v')).toBe('abc');
    expect(url.searchParams.get('r')).toBe('3');
    expect(url.searchParams.get('brand')).toBe('alt');
    expect(url.searchParams.get('zoom')).toBe('2');
  });

  it('builds the direct component url without embed params', () => {
    const url = new URL(
      buildDirectComponentUrl({
        branchSlug: 'main',
        componentId: 'c',
        storyId: 's',
        version: 'latest',
      }),
    );
    expect(url.searchParams.get('component')).toBe('c');
    expect(url.searchParams.has('embed')).toBe(false);
  });

  it('parses only well-formed ready messages from Flutter', () => {
    const ready = JSON.stringify({
      source: 'morphix-flutter',
      type: 'ready',
      contentWidth: 320,
      contentHeight: 120,
    });
    expect(parseFlutterMessage(ready)?.contentWidth).toBe(320);
    expect(parseFlutterMessage(JSON.stringify({ source: 'other', type: 'ready' }))).toBeNull();
    expect(parseFlutterMessage('not json')).toBeNull();
    expect(parseFlutterMessage({ source: 'morphix-flutter' })).toBeNull();
  });
});

describe('mergeAndDiffComponents', () => {
  it('classifies added, removed, modified and unchanged', () => {
    const base = manifest(
      component('keep'),
      component('gone'),
      component('retitled', { title: 'Old' }),
      component('flagged'),
    );
    const head = manifest(
      component('keep'),
      component('new'),
      component('retitled', { title: 'New' }),
      component('flagged'),
    );
    const items = mergeAndDiffComponents(base, head, ['flagged']);
    const status = Object.fromEntries(items.map((i) => [i.component.id, i.status]));
    expect(status).toEqual({
      keep: 'unchanged',
      gone: 'removed',
      new: 'added',
      retitled: 'modified',
      flagged: 'modified',
    });
  });

  it('flags a component whose stories changed', () => {
    const base = manifest(component('a'));
    const head = manifest(
      component('a', {
        stories: [
          { id: 'default', name: 'Default' },
          { id: 'extra', name: 'Extra' },
        ] as ManifestComponent['stories'],
      }),
    );
    expect(mergeAndDiffComponents(base, head, [])[0].status).toBe('modified');
  });

  it('marks visual changes from the diff report', () => {
    const base = manifest(component('a'));
    const head = manifest(component('a'));
    const items = mergeAndDiffComponents(base, head, [], {
      schemaVersion: 1,
      components: {
        a: {
          status: 'changed',
          maxDiffPercent: 2,
          changedStories: 1,
          totalStories: 1,
          stories: {},
        },
      },
    } as never);
    expect(items[0].status).toBe('modified');
    expect(items[0].visualDiff?.maxDiffPercent).toBe(2);
  });

  it('attaches capture diagnostics without changing pixel status', () => {
    const base = manifest(component('a'));
    const head = manifest(component('a'));
    const issue = {
      componentId: 'a',
      storyId: 'default',
      theme: 'dark',
      side: 'head' as const,
      reason: 'notReady' as const,
    };
    const [item] = mergeAndDiffComponents(base, head, [], {
      schemaVersion: 1,
      components: {
        a: {
          status: 'unchanged',
          maxDiffPercent: 0,
          changedStories: 0,
          totalStories: 1,
          stories: {},
        },
      },
      captureIssues: [issue],
    } as never);

    expect(item.status).toBe('unchanged');
    expect(item.captureIssues).toEqual([issue]);
  });

  it('sorts changed first, then by title', () => {
    const base = manifest(component('b'), component('a'), component('c'));
    const head = manifest(component('b'), component('a'), component('c'), component('z'));
    const ids = mergeAndDiffComponents(base, head, ['c']).map((i) => i.component.id);
    expect(ids).toEqual(['c', 'z', 'a', 'b']);
  });

  it('handles missing manifests', () => {
    expect(mergeAndDiffComponents(null, null, [])).toEqual([]);
    const onlyHead = mergeAndDiffComponents(null, manifest(component('a')), []);
    expect(onlyHead[0].status).toBe('unchanged');
    expect(onlyHead[0].inBase).toBe(false);
    expect(onlyHead[0].inHead).toBe(true);
  });

  it('marks Head-only components as added when an available Base is empty', () => {
    const emptyBase = manifest();
    const onlyHead = mergeAndDiffComponents(emptyBase, manifest(component('a')), []);
    expect(onlyHead[0].status).toBe('added');
  });
});

describe('computeDiffDisplay', () => {
  it('crops a small component out of a big viewport and keeps the aspect', () => {
    const d = computeDiffDisplay(1200, 760, 2, { x: 500, y: 340, width: 200, height: 80 });
    expect(d.crop.width).toBeLessThan(1200);
    expect(d.crop.x).toBeGreaterThanOrEqual(0);
    expect(d.crop.x + d.crop.width).toBeLessThanOrEqual(1200);
    expect(d.crop.y + d.crop.height).toBeLessThanOrEqual(760);
    // Never magnified past 2x the captured CSS size.
    expect(d.cssWidth).toBeLessThanOrEqual(Math.round((d.crop.width / 2) * 2));
  });

  it('shows the whole image without bbox or when content fills it', () => {
    expect(computeDiffDisplay(600, 380, 1, null).crop).toEqual({ x: 0, y: 0, width: 600, height: 380 });
    const full = computeDiffDisplay(600, 380, 1, { x: 10, y: 10, width: 580, height: 360 });
    expect(full.crop).toEqual({ x: 0, y: 0, width: 600, height: 380 });
  });
});
