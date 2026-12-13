import type {
  ImpactIndex,
  ImpactInventory,
  ImpactPrDetail,
} from '../types/morphix';
import { fetchJsonSafe } from './manifestLoader';

export interface ImpactCenterData {
  index: ImpactIndex | null;
  inventory: ImpactInventory | null;
  isDemo: boolean;
  source: 'static' | 'api' | 'demo';
}

export const DEMO_IMPACT_INVENTORY: ImpactInventory = {
  schemaVersion: 1,
  generatedAt: '2026-12-13T18:30:00Z',
  branch: 'main',
  sha: 'e85cb84',
  counts: {
    components: 8,
    tokens: 3,
    pages: 2,
    consumers: 0,
  },
  items: [
    {
      id: 'ds_button',
      title: 'DsButton',
      package: 'morphix_ds_playground',
      kind: 'component',
      category: 'Actions',
      documented: true,
      hasPreview: true,
      storyCount: 5,
      dependentsCount: 4,
      graphNodeId: 'package:morphix_ds_playground/src/widgets/ds_button.dart#DsButton',
    },
    {
      id: 'ds_badge',
      title: 'DsBadge',
      package: 'morphix_ds_playground',
      kind: 'component',
      category: 'Display',
      documented: true,
      hasPreview: true,
      storyCount: 4,
      dependentsCount: 2,
      graphNodeId: 'package:morphix_ds_playground/src/widgets/ds_badge.dart#DsBadge',
    },
    {
      id: 'ds_card',
      title: 'DsCard',
      package: 'morphix_ds_playground',
      kind: 'component',
      category: 'Display',
      documented: true,
      hasPreview: true,
      storyCount: 3,
      dependentsCount: 2,
      graphNodeId: 'package:morphix_ds_playground/src/widgets/ds_card.dart#DsCard',
    },
    {
      id: 'ds_banner',
      title: 'DsBanner',
      package: 'morphix_ds_playground',
      kind: 'component',
      category: 'Feedback',
      documented: false,
      hasPreview: true,
      storyCount: 2,
      dependentsCount: 1,
      graphNodeId: 'package:morphix_ds_playground/src/widgets/ds_banner.dart#DsBanner',
    },
    {
      id: 'ds_avatar',
      title: 'DsAvatar',
      package: 'morphix_ds_playground',
      kind: 'component',
      category: 'Display',
      documented: true,
      hasPreview: false,
      storyCount: 0,
      dependentsCount: 1,
      graphNodeId: 'package:morphix_ds_playground/src/widgets/ds_avatar.dart#DsAvatar',
    },
    {
      id: 'ds_notice',
      title: 'DsNotice',
      package: 'morphix_ds_playground',
      kind: 'component',
      category: 'Feedback',
      documented: false,
      hasPreview: true,
      storyCount: 2,
      dependentsCount: 0,
      graphNodeId: 'package:morphix_ds_playground/src/widgets/ds_notice.dart#DsNotice',
    },
    {
      id: 'ds_text_field',
      title: 'DsTextField',
      package: 'morphix_ds_playground',
      kind: 'component',
      category: 'Inputs',
      documented: true,
      hasPreview: true,
      storyCount: 3,
      dependentsCount: 1,
      graphNodeId: 'package:morphix_ds_playground/src/widgets/ds_text_field.dart#DsTextField',
    },
    {
      id: 'ds_icon_button',
      title: 'DsIconButton',
      package: 'morphix_ds_playground',
      kind: 'component',
      category: 'Actions',
      documented: false,
      hasPreview: false,
      storyCount: 0,
      dependentsCount: 0,
    },
    {
      id: 'order_history_page',
      title: 'OrderHistoryPage',
      package: 'morphix_ds_playground',
      kind: 'page',
      category: 'Pages',
      documented: true,
      hasPreview: true,
      storyCount: 2,
      dependentsCount: 0,
      graphNodeId: 'package:morphix_ds_playground/src/pages/order_history_page.dart#OrderHistoryPage',
    },
    {
      id: 'signup_flow',
      title: 'SignupFlow',
      package: 'morphix_ds_playground',
      kind: 'page',
      category: 'Flows',
      documented: false,
      hasPreview: true,
      storyCount: 1,
      dependentsCount: 0,
      graphNodeId: 'package:morphix_ds_playground/src/flows/signup_flow.dart#SignupFlow',
    },
  ],
  tokens: [
    {
      id: 'package:morphix_ds_playground/src/tokens/ds_spacing.dart#DsSpacing',
      name: 'DsSpacing',
      package: 'morphix_ds_playground',
      file: 'lib/src/tokens/ds_spacing.dart',
      dependentsCount: 6,
    },
    {
      id: 'package:morphix_ds_playground/src/tokens/ds_radius.dart#DsRadius',
      name: 'DsRadius',
      package: 'morphix_ds_playground',
      file: 'lib/src/tokens/ds_radius.dart',
      dependentsCount: 4,
    },
    {
      id: 'package:morphix_ds_playground/src/tokens/ds_colors.dart#DsColors',
      name: 'DsColors',
      package: 'morphix_ds_playground',
      file: 'lib/src/tokens/ds_colors.dart',
      dependentsCount: 8,
    },
  ],
};

export const DEMO_IMPACT_PRS: Record<string, ImpactPrDetail> = {
  '42': {
    schemaVersion: 1,
    number: '42',
    title: 'feat(button): refine primary CTA padding and radius tokens',
    branch: 'feat/button-refresh',
    branchSlug: 'feat-button-refresh',
    baseBranch: 'main',
    author: 'pablostefan',
    state: 'open',
    sha: 'c8718b3',
    baseSha: 'e85cb84',
    prUrl: 'https://github.com/pablostefan/morphix-ds-playground/pull/42',
    updatedAt: '2026-12-13T17:45:00Z',
    closedAt: null,
    previewAvailable: true,
    risk: {
      level: 'high',
      reasons: ['global_change', 'visual_changes'],
    },
    summary: {
      changedComponents: 2,
      internalImpacted: 4,
      pagesImpacted: 2,
      tokensChanged: 1,
      nonComponentFiles: 3,
      visuallyChanged: 3,
      a11yFindings: 0,
      fuzzFindings: 0,
      globalChange: true,
    },
    changedComponents: [
      {
        id: 'ds_button',
        title: 'DsButton',
        kind: 'component',
        category: 'Actions',
        change: 'modified',
        impactedCount: 3,
        visualStatus: 'changed',
        maxVisualDiffPercent: 4.23,
        explainHeadline: 'Horizontal padding 16 → 20 and radius 8 → 12 in ds_button.dart:41',
        graphNodeId: 'package:morphix_ds_playground/src/widgets/ds_button.dart#DsButton',
      },
      {
        id: 'ds_banner',
        title: 'DsBanner',
        kind: 'component',
        category: 'Feedback',
        change: 'modified',
        impactedCount: 1,
        visualStatus: 'changed',
        maxVisualDiffPercent: 1.85,
        explainHeadline: 'Updated CTA slot alignment in ds_banner.dart:64',
        graphNodeId: 'package:morphix_ds_playground/src/widgets/ds_banner.dart#DsBanner',
      },
    ],
    impacted: [
      {
        id: 'ds_card',
        title: 'DsCard',
        kind: 'component',
        depth: 1,
        via: ['ds_button'],
        chain: ['DsCard', 'DsButton'],
        visualStatus: 'changed',
        uncertain: false,
      },
      {
        id: 'order_history_page',
        title: 'OrderHistoryPage',
        kind: 'page',
        depth: 2,
        via: ['ds_button'],
        chain: ['OrderHistoryPage', 'DsCard', 'DsButton'],
        visualStatus: 'changed',
        uncertain: false,
      },
      {
        id: 'signup_flow',
        title: 'SignupFlow',
        kind: 'page',
        depth: 1,
        via: ['ds_button'],
        chain: ['SignupFlow', 'DsButton'],
        visualStatus: 'same',
        uncertain: false,
      },
      {
        id: 'ds_notice',
        title: 'DsNotice',
        kind: 'component',
        depth: 1,
        via: ['ds_banner'],
        chain: ['DsNotice', 'DsBanner'],
        visualStatus: 'unverified',
        uncertain: true,
      },
    ],
    globals: [
      {
        id: 'morphix:theme',
        name: 'DsTheme',
        reason: 'dependent',
        components: ['ds_badge', 'ds_button', 'ds_card'],
        feeders: ['DsSpacing'],
      },
    ],
    nonComponentFiles: [
      'lib/src/tokens/ds_spacing.dart',
      'test/ds_button_test.dart',
      'docs/changelog.md',
    ],
    externalImpact: null,
  },
  '41': {
    schemaVersion: 1,
    number: '41',
    title: 'fix(badge): improve dark mode contrast on warning pill',
    branch: 'fix/badge-dark-contrast',
    branchSlug: 'fix-badge-dark-contrast',
    baseBranch: 'main',
    author: 'ana-silva',
    state: 'open',
    sha: '9a21f4e',
    baseSha: 'e85cb84',
    prUrl: 'https://github.com/pablostefan/morphix-ds-playground/pull/41',
    updatedAt: '2026-12-12T15:10:00Z',
    closedAt: null,
    previewAvailable: true,
    risk: {
      level: 'medium',
      reasons: ['changed_components', 'visual_changes'],
    },
    summary: {
      changedComponents: 1,
      internalImpacted: 1,
      pagesImpacted: 1,
      tokensChanged: 0,
      nonComponentFiles: 1,
      visuallyChanged: 1,
      a11yFindings: 0,
      fuzzFindings: 0,
      globalChange: false,
    },
    changedComponents: [
      {
        id: 'ds_badge',
        title: 'DsBadge',
        kind: 'component',
        category: 'Display',
        change: 'modified',
        impactedCount: 1,
        visualStatus: 'changed',
        maxVisualDiffPercent: 2.1,
        explainHeadline: 'Warning foreground contrast raised to 5.4:1 in ds_badge.dart:29',
        graphNodeId: 'package:morphix_ds_playground/src/widgets/ds_badge.dart#DsBadge',
      },
    ],
    impacted: [
      {
        id: 'order_history_page',
        title: 'OrderHistoryPage',
        kind: 'page',
        depth: 1,
        via: ['ds_badge'],
        chain: ['OrderHistoryPage', 'DsBadge'],
        visualStatus: 'same',
        uncertain: false,
      },
    ],
    globals: [],
    nonComponentFiles: ['test/ds_badge_test.dart'],
    externalImpact: null,
  },
  '39': {
    schemaVersion: 1,
    number: '39',
    title: 'docs: add migration notes for DsTextField formatter',
    branch: 'docs/text-field-notes',
    branchSlug: 'docs-text-field-notes',
    baseBranch: 'main',
    author: 'carlos-lima',
    state: 'merged',
    sha: '5f04a1b',
    baseSha: '12c9a3d',
    prUrl: 'https://github.com/pablostefan/morphix-ds-playground/pull/39',
    updatedAt: '2026-12-10T11:20:00Z',
    closedAt: '2026-12-10T12:00:00Z',
    previewAvailable: false,
    risk: {
      level: 'low',
      reasons: [],
    },
    summary: {
      changedComponents: 0,
      internalImpacted: 0,
      pagesImpacted: 0,
      tokensChanged: 0,
      nonComponentFiles: 2,
      visuallyChanged: 0,
      a11yFindings: 0,
      fuzzFindings: 0,
      globalChange: false,
    },
    changedComponents: [],
    impacted: [],
    globals: [],
    nonComponentFiles: ['README.md', 'docs/text_field.md'],
    externalImpact: null,
  },
};

export const DEMO_IMPACT_INDEX: ImpactIndex = {
  schemaVersion: 1,
  generatedAt: '2026-12-13T18:30:00Z',
  title: 'Morphix DS Playground',
  defaultBranch: 'main',
  retentionDays: 90,
  inventory: {
    sha: DEMO_IMPACT_INVENTORY.sha,
    builtAt: DEMO_IMPACT_INVENTORY.generatedAt,
    components: DEMO_IMPACT_INVENTORY.counts.components,
    tokens: DEMO_IMPACT_INVENTORY.counts.tokens,
    pages: DEMO_IMPACT_INVENTORY.counts.pages,
    consumers: DEMO_IMPACT_INVENTORY.counts.consumers,
  },
  prs: Object.values(DEMO_IMPACT_PRS).map((pr) => ({
    number: pr.number,
    title: pr.title,
    branch: pr.branch,
    branchSlug: pr.branchSlug,
    baseBranch: pr.baseBranch,
    author: pr.author,
    state: pr.state,
    sha: pr.sha,
    prUrl: pr.prUrl,
    updatedAt: pr.updatedAt,
    closedAt: pr.closedAt,
    previewAvailable: pr.previewAvailable,
    risk: pr.risk.level,
    changedCount: pr.summary.changedComponents,
    impactedCount: pr.summary.internalImpacted,
    pagesImpacted: pr.summary.pagesImpacted,
    visuallyChanged: pr.summary.visuallyChanged,
    globalChange: pr.summary.globalChange,
  })),
  cuts: [
    {
      id: 'v1-4-0-rc-2',
      label: 'v1.4.0-rc.2',
      ref: 'v1.4.0-rc.2',
      refKind: 'tag',
      sha: 'c8718b3',
      createdAt: '2026-12-13T18:00:00Z',
      previousCutId: 'v1-4-0-rc-1',
      diffFile: 'diffs/v1-4-0-rc-1__v1-4-0-rc-2.json',
      summary: {
        prsCount: 3,
        risk: 'high',
        componentsAdded: 1,
        componentsModified: 3,
        componentsRemoved: 0,
        tokensChanged: 1,
        impactedCount: 5,
      },
    },
    {
      id: 'v1-4-0-rc-1',
      label: 'v1.4.0-rc.1',
      ref: 'v1.4.0-rc.1',
      refKind: 'tag',
      sha: 'e85cb84',
      createdAt: '2026-12-06T14:00:00Z',
      previousCutId: null,
      diffFile: null,
      summary: {
        prsCount: 2,
        risk: 'medium',
        componentsAdded: 0,
        componentsModified: 2,
        componentsRemoved: 0,
        tokensChanged: 0,
        impactedCount: 2,
      },
    },
  ],
  config: {
    defaultBranch: 'main',
    previewsTarget: 'ghPages',
    diffScope: 'affected',
    axes: {
      graph: true,
      ai: true,
      fuzz: true,
      a11y: true,
      figma: false,
    },
    impactCenter: {
      enabled: true,
      storage: 'static',
      retentionDays: 90,
      risk: {
        mediumImpacted: 5,
        highImpacted: 25,
      },
      cuts: {
        enabled: true,
        refPatterns: ['v*-rc.*', 'rc/*', 'release/*'],
        maxCuts: 30,
      },
      teams: {
        enabled: true,
        webhookEnv: 'MORPHIX_TEAMS_WEBHOOK',
        onPr: 'always',
        onCut: true,
        maxItems: 8,
      },
    },
  },
};

function impactBaseUrl(apiUrl?: string): string {
  if (apiUrl && apiUrl.trim().length > 0) {
    return `${apiUrl.replace(/\/+$/, '')}/v1/impact`;
  }
  return new URL('_morphix/impact', window.location.href).toString().replace(/\/+$/, '');
}

function safeId(raw: string): string {
  return raw.replace(/[^A-Za-z0-9._-]/g, '_');
}

export async function fetchImpactIndex(apiUrl?: string): Promise<ImpactIndex | null> {
  const base = impactBaseUrl(apiUrl);
  const url = apiUrl ? `${base}/index` : `${base}/index.json`;
  const parsed = await fetchJsonSafe<ImpactIndex>(url);
  if (
    !parsed ||
    parsed.schemaVersion !== 1 ||
    !Array.isArray(parsed.prs) ||
    !Array.isArray(parsed.cuts)
  ) {
    return null;
  }
  return parsed;
}

export async function fetchImpactInventory(
  apiUrl?: string,
): Promise<ImpactInventory | null> {
  const base = impactBaseUrl(apiUrl);
  const url = apiUrl ? `${base}/inventory` : `${base}/inventory.json`;
  const parsed = await fetchJsonSafe<ImpactInventory>(url);
  if (!parsed || parsed.schemaVersion !== 1 || !Array.isArray(parsed.items)) {
    return null;
  }
  return parsed;
}

export async function fetchImpactPrDetail(
  prNumber: string,
  options?: { apiUrl?: string; isDemo?: boolean },
): Promise<ImpactPrDetail | null> {
  if (options?.isDemo) {
    return DEMO_IMPACT_PRS[prNumber] ?? null;
  }
  const base = impactBaseUrl(options?.apiUrl);
  const encoded = options?.apiUrl
    ? encodeURIComponent(prNumber)
    : `${safeId(prNumber)}.json`;
  const url = `${base}/prs/${encoded}`;
  const parsed = await fetchJsonSafe<ImpactPrDetail>(url);
  if (!parsed || parsed.schemaVersion !== 1 || !parsed.number) {
    return null;
  }
  return parsed;
}

export async function loadImpactCenterData(options?: {
  isStandaloneDemo?: boolean;
  apiUrl?: string;
}): Promise<ImpactCenterData> {
  if (options?.isStandaloneDemo) {
    return {
      index: DEMO_IMPACT_INDEX,
      inventory: DEMO_IMPACT_INVENTORY,
      isDemo: true,
      source: 'demo',
    };
  }
  const [index, inventory] = await Promise.all([
    fetchImpactIndex(options?.apiUrl),
    fetchImpactInventory(options?.apiUrl),
  ]);
  return {
    index,
    inventory,
    isDemo: false,
    source: options?.apiUrl ? 'api' : 'static',
  };
}
