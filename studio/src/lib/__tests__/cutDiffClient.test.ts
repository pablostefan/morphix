import { describe, expect, it } from 'vitest';
import type {
  ImpactCutComponentSnapshot,
  ImpactCutSnapshot,
  ImpactCutTokenSnapshot,
} from '../../types/morphix';
import { computeCutDiffClient } from '../cutDiffClient';
import { exportCutDiffCsv, exportCutDiffMarkdown } from '../impactExport';

function makeComponent(
  overrides: Partial<ImpactCutComponentSnapshot> & { id: string },
): ImpactCutComponentSnapshot {
  return {
    title: overrides.id,
    kind: 'component',
    category: 'General',
    documented: true,
    storyCount: 2,
    sourcePaths: [`lib/src/${overrides.id}.dart`],
    symbolHashes: { [overrides.id]: 'hash-1' },
    ...overrides,
  };
}

function makeToken(
  overrides: Partial<ImpactCutTokenSnapshot> & { name: string },
): ImpactCutTokenSnapshot {
  return {
    id: `package:ds/tokens.dart#${overrides.name}`,
    file: 'lib/src/tokens.dart',
    hash: 'tok-1',
    ...overrides,
  };
}

function makeSnapshot(
  overrides: Partial<ImpactCutSnapshot> = {},
): ImpactCutSnapshot {
  return {
    schemaVersion: 1,
    id: 'v1-0-0-rc-1',
    label: 'v1.0.0-rc.1',
    ref: 'v1.0.0-rc.1',
    refKind: 'tag',
    sha: 'aaa1111',
    createdAt: '2026-12-01T10:00:00Z',
    package: 'ds',
    components: [],
    tokens: [],
    edges: [],
    ...overrides,
  };
}

describe('computeCutDiffClient', () => {
  it('compares and exports visual limits for arbitrary releases', () => {
    const fuzz = { complete: true, settingsKey: 'same', storiesRun: 1, casesRun: 1,
      stories: [{ component: 'button', story: 'default', coverageKey: 'same', cases: 1, findings: [{ key: 'one', kind: 'overflow' }] }] };
    const diff = computeCutDiffClient(makeSnapshot({ fuzz: { ...fuzz, stories: [{ ...fuzz.stories[0], findings: [] }] } }), makeSnapshot({ fuzz }));
    expect(diff.fuzz?.findings[0].status).toBe('new');
    expect(exportCutDiffMarkdown(diff)).toContain('| new | button | default | overflow |');
    expect(exportCutDiffCsv(diff)).toContain('visual_limits,new,button,default,overflow');
  });

  it('detects added, modified (symbolHashes or storyCount), and removed components', () => {
    const from = makeSnapshot({
      id: 'rc-1',
      label: 'v1.0.0-rc.1',
      ref: 'v1.0.0-rc.1',
      sha: '1111111',
      components: [
        makeComponent({
          id: 'ds_button',
          title: 'DsButton',
          symbolHashes: { DsButton: 'h1', _State: 's1' },
          storyCount: 3,
        }),
        makeComponent({
          id: 'ds_badge',
          title: 'DsBadge',
          symbolHashes: { DsBadge: 'b1' },
          storyCount: 2,
        }),
        makeComponent({
          id: 'ds_unchanged',
          title: 'DsUnchanged',
          symbolHashes: { A: '1', B: '2' },
          storyCount: 1,
        }),
        makeComponent({
          id: 'ds_legacy',
          title: 'DsLegacy',
        }),
      ],
    });

    const to = makeSnapshot({
      id: 'rc-2',
      label: 'v1.0.0-rc.2',
      ref: 'v1.0.0-rc.2',
      sha: '2222222',
      components: [
        makeComponent({
          id: 'ds_button',
          title: 'DsButton',
          symbolHashes: { DsButton: 'h2', _State: 's1' },
          storyCount: 3,
        }),
        makeComponent({
          id: 'ds_badge',
          title: 'DsBadge',
          symbolHashes: { DsBadge: 'b1' },
          storyCount: 4,
        }),
        makeComponent({
          id: 'ds_unchanged',
          title: 'DsUnchanged',
          // Reordered keys with identical values should not be flagged as modified.
          symbolHashes: { B: '2', A: '1' },
          storyCount: 1,
        }),
        makeComponent({
          id: 'ds_chip',
          title: 'DsChip',
        }),
      ],
    });

    const diff = computeCutDiffClient(from, to);

    expect(diff.schemaVersion).toBe(1);
    expect(diff.from).toEqual({
      id: 'rc-1',
      label: 'v1.0.0-rc.1',
      ref: 'v1.0.0-rc.1',
      sha: '1111111',
    });
    expect(diff.to).toEqual({
      id: 'rc-2',
      label: 'v1.0.0-rc.2',
      ref: 'v1.0.0-rc.2',
      sha: '2222222',
    });

    expect(diff.components).toEqual([
      { id: 'ds_badge', title: 'DsBadge', kind: 'component', change: 'modified', impactedCount: 0, prs: [] },
      { id: 'ds_button', title: 'DsButton', kind: 'component', change: 'modified', impactedCount: 0, prs: [] },
      { id: 'ds_chip', title: 'DsChip', kind: 'component', change: 'added', impactedCount: 0, prs: [] },
      { id: 'ds_legacy', title: 'DsLegacy', kind: 'component', change: 'removed', impactedCount: 0, prs: [] },
    ]);

    expect(diff.summary.componentsAdded).toBe(1);
    expect(diff.summary.componentsModified).toBe(2);
    expect(diff.summary.componentsRemoved).toBe(1);
    expect(diff.risk).toEqual({
      level: 'high',
      reasons: ['removed_components'],
    });
  });

  it('detects added, modified, and removed tokens and propagates blast radius by token name or id', () => {
    const from = makeSnapshot({
      components: [
        makeComponent({ id: 'ds_button', title: 'DsButton' }),
        makeComponent({ id: 'ds_card', title: 'DsCard' }),
      ],
      tokens: [
        makeToken({ name: 'DsSpacing', hash: 't1' }),
        makeToken({ name: 'DsElevation', hash: 'e1' }),
        makeToken({ name: 'DsOldToken', hash: 'o1' }),
      ],
    });

    const to = makeSnapshot({
      components: [
        makeComponent({ id: 'ds_button', title: 'DsButton' }),
        makeComponent({ id: 'ds_card', title: 'DsCard' }),
      ],
      tokens: [
        makeToken({ name: 'DsSpacing', hash: 't2' }),
        makeToken({ name: 'DsElevation', hash: 'e1' }),
        makeToken({
          id: 'package:ds/tokens.dart#DsRadius',
          name: 'DsRadius',
          hash: 'r1',
        }),
      ],
      edges: [
        { from: 'ds_button', to: 'DsSpacing', kind: 'token' },
        { from: 'ds_card', to: 'package:ds/tokens.dart#DsRadius', kind: 'token' },
      ],
    });

    const diff = computeCutDiffClient(from, to);

    expect(diff.tokens).toEqual([
      { name: 'DsOldToken', change: 'removed', impactedCount: 0 },
      { name: 'DsRadius', change: 'added', impactedCount: 1 },
      { name: 'DsSpacing', change: 'modified', impactedCount: 1 },
    ]);
    expect(diff.summary.tokensChanged).toBe(3);
    expect(diff.summary.internalImpacted).toBe(2);
    expect(diff.impacted).toEqual([
      {
        id: 'ds_button',
        title: 'DsButton',
        kind: 'component',
        depth: 1,
        via: ['DsSpacing'],
        chain: ['DsButton', 'DsSpacing'],
      },
      {
        id: 'ds_card',
        title: 'DsCard',
        kind: 'component',
        depth: 1,
        via: ['DsRadius'],
        chain: ['DsCard', 'DsRadius'],
      },
    ]);
    expect(diff.risk).toEqual({
      level: 'medium',
      reasons: ['tokens_changed'],
    });
  });

  it('computes transitive BFS blast radius up to depth 3, deduplicates, excludes changed components, and counts pages', () => {
    const from = makeSnapshot({
      components: [
        makeComponent({ id: 'ds_icon', title: 'DsIcon', symbolHashes: { DsIcon: '1' } }),
        makeComponent({ id: 'ds_button', title: 'DsButton', symbolHashes: { DsButton: '1' } }),
        makeComponent({ id: 'ds_card', title: 'DsCard' }),
        makeComponent({ id: 'ds_section', title: 'DsSection' }),
        makeComponent({ id: 'checkout_page', title: 'CheckoutPage', kind: 'page' }),
        makeComponent({ id: 'app_shell', title: 'AppShell', kind: 'page' }),
      ],
    });

    const to = makeSnapshot({
      components: [
        makeComponent({ id: 'ds_icon', title: 'DsIcon', symbolHashes: { DsIcon: '2' } }),
        makeComponent({ id: 'ds_button', title: 'DsButton', symbolHashes: { DsButton: '2' } }),
        makeComponent({ id: 'ds_card', title: 'DsCard' }),
        makeComponent({ id: 'ds_section', title: 'DsSection' }),
        makeComponent({ id: 'checkout_page', title: 'CheckoutPage', kind: 'page' }),
        makeComponent({ id: 'app_shell', title: 'AppShell', kind: 'page' }),
      ],
      edges: [
        // ds_button also changed directly -> excluded from impacted, still traversed
        { from: 'ds_button', to: 'ds_icon', kind: 'uses' },
        { from: 'ds_card', to: 'ds_button', kind: 'uses' },
        { from: 'ds_section', to: 'ds_card', kind: 'uses' },
        { from: 'checkout_page', to: 'ds_section', kind: 'uses' },
        // app_shell is depth 4 from ds_button (via checkout_page), should NOT be reached
        { from: 'app_shell', to: 'checkout_page', kind: 'uses' },
      ],
    });

    const diff = computeCutDiffClient(from, to);

    // From ds_icon: ds_button (changed, depth 1) -> ds_card (depth 2) -> ds_section (depth 3).
    // From ds_button: ds_card (depth 1) -> ds_section (depth 2) -> checkout_page (depth 3).
    // Shortest depth is kept for ds_card (1) and ds_section (2), and via contains both seeds.
    expect(diff.impacted).toEqual([
      {
        id: 'ds_card',
        title: 'DsCard',
        kind: 'component',
        depth: 1,
        via: ['ds_button', 'ds_icon'],
        chain: ['DsCard', 'DsButton'],
      },
      {
        id: 'ds_section',
        title: 'DsSection',
        kind: 'component',
        depth: 2,
        via: ['ds_button', 'ds_icon'],
        chain: ['DsSection', 'DsCard', 'DsButton'],
      },
      {
        id: 'checkout_page',
        title: 'CheckoutPage',
        kind: 'page',
        depth: 3,
        via: ['ds_button'],
        chain: ['CheckoutPage', 'DsSection', 'DsCard', 'DsButton'],
      },
    ]);

    expect(diff.components).toEqual([
      { id: 'ds_button', title: 'DsButton', kind: 'component', change: 'modified', impactedCount: 3, prs: [] },
      { id: 'ds_icon', title: 'DsIcon', kind: 'component', change: 'modified', impactedCount: 2, prs: [] },
    ]);
    expect(diff.summary.internalImpacted).toBe(3);
    expect(diff.summary.pagesImpacted).toBe(1);
  });

  it('classifies low, medium, and high risk using configurable thresholds', () => {
    const base = makeSnapshot({
      components: [
        makeComponent({ id: 'core', title: 'Core' }),
        makeComponent({ id: 'dep_a', title: 'DepA' }),
        makeComponent({ id: 'dep_b', title: 'DepB' }),
        makeComponent({ id: 'dep_c', title: 'DepC' }),
      ],
    });

    // No changes -> low
    const lowDiff = computeCutDiffClient(base, makeSnapshot({ components: base.components }));
    expect(lowDiff.risk).toEqual({ level: 'low', reasons: [] });

    // Modified core with 3 dependents and mediumImpacted=2, highImpacted=5 -> medium
    const withChanges = makeSnapshot({
      components: [
        makeComponent({ id: 'core', title: 'Core', symbolHashes: { Core: 'v2' } }),
        makeComponent({ id: 'dep_a', title: 'DepA' }),
        makeComponent({ id: 'dep_b', title: 'DepB' }),
        makeComponent({ id: 'dep_c', title: 'DepC' }),
      ],
      edges: [
        { from: 'dep_a', to: 'core', kind: 'uses' },
        { from: 'dep_b', to: 'core', kind: 'uses' },
        { from: 'dep_c', to: 'core', kind: 'uses' },
      ],
    });

    const mediumDiff = computeCutDiffClient(base, withChanges, {
      mediumImpacted: 2,
      highImpacted: 5,
    });
    expect(mediumDiff.risk).toEqual({
      level: 'medium',
      reasons: ['impacted_medium_threshold', 'changed_components'],
    });

    // Same diff with highImpacted=3 -> high
    const highDiff = computeCutDiffClient(base, withChanges, {
      mediumImpacted: 2,
      highImpacted: 3,
    });
    expect(highDiff.risk).toEqual({
      level: 'high',
      reasons: ['impacted_high_threshold'],
    });
  });

  it('handles from === null (first cut) by marking all components and tokens as added', () => {
    const firstCut = makeSnapshot({
      id: 'v1-0-0-rc-1',
      label: 'v1.0.0-rc.1',
      ref: 'v1.0.0-rc.1',
      sha: 'abc1234',
      components: [
        makeComponent({ id: 'ds_button', title: 'DsButton' }),
        makeComponent({ id: 'home_page', title: 'HomePage', kind: 'page' }),
      ],
      tokens: [makeToken({ name: 'DsColors', hash: 'c1' })],
      edges: [
        { from: 'home_page', to: 'ds_button', kind: 'uses' },
        { from: 'ds_button', to: 'DsColors', kind: 'token' },
      ],
    });

    const diff = computeCutDiffClient(null, firstCut);

    expect(diff.from).toBeNull();
    expect(diff.to).toEqual({
      id: 'v1-0-0-rc-1',
      label: 'v1.0.0-rc.1',
      ref: 'v1.0.0-rc.1',
      sha: 'abc1234',
    });
    expect(diff.components).toEqual([
      { id: 'ds_button', title: 'DsButton', kind: 'component', change: 'added', impactedCount: 0, prs: [] },
      { id: 'home_page', title: 'HomePage', kind: 'page', change: 'added', impactedCount: 0, prs: [] },
    ]);
    expect(diff.tokens).toEqual([
      { name: 'DsColors', change: 'added', impactedCount: 0 },
    ]);
    expect(diff.impacted).toEqual([]);
    expect(diff.summary).toEqual({
      commitsCount: null,
      prsCount: null,
      authorsCount: null,
      componentsAdded: 2,
      componentsModified: 0,
      componentsRemoved: 0,
      tokensChanged: 1,
      internalImpacted: 0,
      pagesImpacted: 1,
      globalChange: false,
    });
    expect(diff.risk).toEqual({
      level: 'medium',
      reasons: ['changed_components', 'tokens_changed'],
    });
  });
});
