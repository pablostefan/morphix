import type {
  BranchesIndex,
  ComponentDiffStatus,
  GraphEdge,
  GraphNode,
  ManifestComponent,
  MorphixGraph,
  MorphixImpact,
  MorphixManifest,
  MorphixReview,
  UrlState,
  VisualDiffComponentReport,
  VisualDiffReport,
} from '../types/morphix';
import { resolveBranchBaseUrl } from './iframeBridge';

export interface ComponentWithDiff {
  component: ManifestComponent;
  status: ComponentDiffStatus;
  inBase: boolean;
  inHead: boolean;
  visualDiff?: VisualDiffComponentReport;
}

export interface StudioLoadResult {
  isStandaloneDemo: boolean;
  branchesIndex: BranchesIndex;
  baseManifest: MorphixManifest | null;
  headManifest: MorphixManifest | null;
  diffReport: VisualDiffReport | null;
  review: MorphixReview | null;
  resolvedBaseBranch: string;
  resolvedHeadBranch: string;
}

export const DEMO_BASE_MANIFEST: MorphixManifest = {
  schemaVersion: 1,
  build: {
    branch: 'main',
    branchSlug: 'main',
    shortSha: '25d8cedb874f',
  },
  components: [
    {
      id: 'ds_button',
      title: 'DS Button',
      description:
        'Primary action button of the design system, with variants and states.',
      category: 'Actions',
      tags: ['button', 'cta', 'actions'],
      sourcePaths: ['morphix_design_system/lib/src/widgets/actions/ds_button.dart'],
      previewFiles: ['morphix_design_system/lib/src/widgets/ds_button_stories.dart'],
      stories: [
        { id: 'primary', name: 'Primary', defaultDark: false },
        { id: 'secondary', name: 'Secondary', defaultDark: false },
        { id: 'danger', name: 'Danger', defaultDark: false },
        { id: 'disabled', name: 'Disabled', defaultDark: false },
        { id: 'loading', name: 'Loading', defaultDark: false },
        { id: 'playground', name: 'Playground', defaultDark: false },
      ],
    },
    {
      id: 'ds_badge',
      title: 'DS Badge',
      description: 'Semantic badge that highlights a short status in cards and lists.',
      category: 'Feedback',
      tags: ['badge', 'pill', 'status'],
      sourcePaths: ['morphix_design_system/lib/src/widgets/feedback/ds_badge.dart'],
      previewFiles: [],
      stories: [
        { id: 'neutral', name: 'Neutral', defaultDark: false },
        { id: 'success', name: 'Success', defaultDark: false },
        { id: 'warning', name: 'Warning', defaultDark: false },
        { id: 'error', name: 'Error', defaultDark: false },
        { id: 'playground', name: 'Playground', defaultDark: false },
      ],
    },
  ],
};

export const DEMO_HEAD_MANIFEST: MorphixManifest = {
  schemaVersion: 1,
  build: {
    branch: 'feat/button-refresh',
    branchSlug: 'feat-button-refresh',
    shortSha: 'c8718b3f9a12',
  },
  components: DEMO_BASE_MANIFEST.components,
};

async function fetchJsonSafe<T>(url: string): Promise<T | null> {
  try {
    const response = await fetch(url, { cache: 'no-store' });
    if (!response.ok) return null;
    const text = await response.text();
    const trimmed = text.trim();
    if (!trimmed.startsWith('{') && !trimmed.startsWith('[')) {
      return null;
    }
    return JSON.parse(trimmed) as T;
  } catch {
    return null;
  }
}

async function fetchManifest(
  branchSlug: string,
  version: string,
  overrideUrl?: string,
): Promise<MorphixManifest | null> {
  const baseUrl = resolveBranchBaseUrl(branchSlug, overrideUrl);
  const manifestUrl = new URL('morphix_manifest.json', new URL(baseUrl, window.location.href));
  if (version && version !== 'latest') {
    manifestUrl.searchParams.set('v', version);
  }
  const parsed = await fetchJsonSafe<MorphixManifest>(manifestUrl.toString());
  if (!parsed || parsed.schemaVersion !== 1 || !Array.isArray(parsed.components)) {
    return null;
  }
  return parsed;
}

async function fetchVisualDiffReport(
  headBranchSlug: string,
  headVersion: string,
  expectedBaseSlug: string,
  overrideUrl?: string,
): Promise<VisualDiffReport | null> {
  const baseUrl = resolveBranchBaseUrl(headBranchSlug, overrideUrl);
  const reportUrl = new URL(
    'morphix-diff/report.json',
    new URL(baseUrl, window.location.href),
  );
  if (headVersion && headVersion !== 'latest') {
    reportUrl.searchParams.set('v', headVersion);
  }
  const parsed = await fetchJsonSafe<VisualDiffReport>(reportUrl.toString());
  if (
    !parsed ||
    parsed.schemaVersion !== 1 ||
    typeof parsed.components !== 'object' ||
    parsed.components === null
  ) {
    return null;
  }
  if (parsed.baseSlug && parsed.baseSlug !== expectedBaseSlug) {
    return null;
  }
  return parsed;
}

export async function fetchReview(
  headBranchSlug: string,
  headVersion: string,
  overrideUrl?: string,
): Promise<MorphixReview | null> {
  const baseUrl = resolveBranchBaseUrl(headBranchSlug, overrideUrl);
  const reviewUrl = new URL('morphix-review.json', new URL(baseUrl, window.location.href));
  if (headVersion && headVersion !== 'latest') {
    reviewUrl.searchParams.set('v', headVersion);
  }
  const parsed = await fetchJsonSafe<MorphixReview>(reviewUrl.toString());
  if (
    !parsed ||
    parsed.schemaVersion !== 1 ||
    typeof parsed.axes !== 'object' ||
    parsed.axes === null ||
    typeof parsed.components !== 'object' ||
    parsed.components === null
  ) {
    return null;
  }
  return parsed;
}

function previewFileUrl(
  branchSlug: string,
  version: string,
  path: string,
  overrideUrl?: string,
): string {
  const baseUrl = resolveBranchBaseUrl(branchSlug, overrideUrl);
  const url = new URL(path, new URL(baseUrl, window.location.href));
  if (version && version !== 'latest') {
    url.searchParams.set('v', version);
  }
  return url.toString();
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

/**
 * Validates and normalizes a parsed graph.json. Returns null when the file is not
 * a schemaVersion 1 graph with a `nodes` array. Invalid nodes/edges are dropped,
 * duplicate node ids keep the first entry and a missing `edges` means no edges.
 */
export function normalizeGraph(raw: unknown): MorphixGraph | null {
  if (!isRecord(raw) || raw.schemaVersion !== 1 || !Array.isArray(raw.nodes)) {
    return null;
  }
  const seen = new Set<string>();
  const nodes: GraphNode[] = [];
  for (const item of raw.nodes) {
    if (!isRecord(item) || typeof item.id !== 'string' || item.id === '') continue;
    if (seen.has(item.id)) continue;
    seen.add(item.id);
    const node: GraphNode = {
      id: item.id,
      kind: typeof item.kind === 'string' ? item.kind : 'symbol',
      name: typeof item.name === 'string' && item.name ? item.name : item.id,
    };
    if (typeof item.file === 'string') node.file = item.file;
    if (typeof item.component === 'string') node.component = item.component;
    if (typeof item.hash === 'string') node.hash = item.hash;
    if (item.global === true) node.global = true;
    nodes.push(node);
  }
  const edges: GraphEdge[] = [];
  for (const item of Array.isArray(raw.edges) ? raw.edges : []) {
    if (!isRecord(item) || typeof item.from !== 'string' || typeof item.to !== 'string') {
      continue;
    }
    edges.push({
      from: item.from,
      to: item.to,
      kind: typeof item.kind === 'string' ? item.kind : 'uses',
      uncertain: item.uncertain === true,
    });
  }
  return {
    schemaVersion: 1,
    sha: typeof raw.sha === 'string' ? raw.sha : undefined,
    analyzer: typeof raw.analyzer === 'string' ? raw.analyzer : undefined,
    package: typeof raw.package === 'string' ? raw.package : undefined,
    errors: typeof raw.errors === 'number' ? raw.errors : undefined,
    nodes,
    edges,
  };
}

/** `morphix-graph/graph.json` of a branch preview; null when absent (old preview, graph off) or invalid. */
export async function fetchGraph(
  branchSlug: string,
  version: string,
  overrideUrl?: string,
): Promise<MorphixGraph | null> {
  const parsed = await fetchJsonSafe<unknown>(
    previewFileUrl(branchSlug, version, 'morphix-graph/graph.json', overrideUrl),
  );
  return normalizeGraph(parsed);
}

/** `morphix-graph/impact.json` of a PR preview; null when absent or invalid. Missing lists become empty. */
export async function fetchImpact(
  branchSlug: string,
  version: string,
  overrideUrl?: string,
): Promise<MorphixImpact | null> {
  const parsed = await fetchJsonSafe<unknown>(
    previewFileUrl(branchSlug, version, 'morphix-graph/impact.json', overrideUrl),
  );
  if (!isRecord(parsed) || parsed.schemaVersion !== 1) return null;
  const list = <T,>(value: unknown): T[] =>
    Array.isArray(value) ? (value.filter(isRecord) as T[]) : [];
  return {
    schemaVersion: 1,
    baseAvailable: typeof parsed.baseAvailable === 'boolean' ? parsed.baseAvailable : undefined,
    maxDepth: typeof parsed.maxDepth === 'number' ? parsed.maxDepth : undefined,
    changed: list(parsed.changed),
    dependents: list(parsed.dependents),
    globals: list(parsed.globals),
    components: isRecord(parsed.components)
      ? (parsed.components as MorphixImpact['components'])
      : undefined,
  };
}

export async function loadStudioData(
  state: Pick<
    UrlState,
    | 'baseBranch'
    | 'headBranch'
    | 'baseVersion'
    | 'headVersion'
    | 'baseUrlOverride'
    | 'headUrlOverride'
    | 'localUrlOverride'
  >,
): Promise<StudioLoadResult> {
  const branchesRaw = await fetchJsonSafe<BranchesIndex>(
    new URL('./morphix-branches.json', window.location.href).toString(),
  );

  const hasExplicitOverrides = Boolean(
    state.baseUrlOverride || state.headUrlOverride || state.localUrlOverride,
  );

  const branches = branchesRaw?.branches ?? [];
  const defaultBranch = branchesRaw?.defaultBranch || 'main';
  const resolvedBaseBranch =
    state.baseBranch ||
    (branches.find((b) => b.slug === defaultBranch)?.slug ??
      branches[0]?.slug ??
      'main');

  let resolvedHeadBranch = state.headBranch;
  if (!resolvedHeadBranch || (resolvedHeadBranch === 'main' && !window.location.search.includes('head='))) {
    const candidate = branches.find((b) => b.slug !== resolvedBaseBranch);
    resolvedHeadBranch = candidate?.slug ?? resolvedBaseBranch;
  }

  const headOverride = state.headUrlOverride || state.localUrlOverride;

  const [baseManifest, headManifest, diffReport, review] = await Promise.all([
    fetchManifest(resolvedBaseBranch, state.baseVersion, state.baseUrlOverride),
    fetchManifest(resolvedHeadBranch, state.headVersion, headOverride),
    fetchVisualDiffReport(
      resolvedHeadBranch,
      state.headVersion,
      resolvedBaseBranch,
      headOverride,
    ),
    fetchReview(resolvedHeadBranch, state.headVersion, headOverride),
  ]);

  if (!baseManifest && !headManifest && !hasExplicitOverrides) {
    const demoBase = state.baseBranch || 'main';
    const demoHead =
      state.headBranch && state.headBranch !== 'main'
        ? state.headBranch
        : 'feat-button-refresh';

    return {
      isStandaloneDemo: true,
      branchesIndex: {
        defaultBranch: 'main',
        branches: [
          {
            slug: demoBase,
            branch: demoBase,
            shortSha: state.baseVersion !== 'latest' ? state.baseVersion : '25d8cedb874f',
            componentCount: DEMO_BASE_MANIFEST.components.length,
          },
          {
            slug: demoHead,
            branch: demoHead === 'feat-button-refresh' ? 'feat/button-refresh' : demoHead,
            shortSha: state.headVersion !== 'latest' ? state.headVersion : 'c8718b3f9a12',
            componentCount: DEMO_HEAD_MANIFEST.components.length,
          },
        ],
      },
      baseManifest: DEMO_BASE_MANIFEST,
      headManifest: DEMO_HEAD_MANIFEST,
      diffReport: null,
      review: null,
      resolvedBaseBranch: demoBase,
      resolvedHeadBranch: demoHead,
    };
  }

  const fallbackBranches = [...branches];
  if (!fallbackBranches.some((b) => b.slug === resolvedBaseBranch)) {
    fallbackBranches.push({
      slug: resolvedBaseBranch,
      branch: baseManifest?.build?.branch ?? resolvedBaseBranch,
      shortSha: baseManifest?.build?.shortSha ?? state.baseVersion,
      componentCount: baseManifest?.components.length,
    });
  }
  if (!fallbackBranches.some((b) => b.slug === resolvedHeadBranch)) {
    fallbackBranches.push({
      slug: resolvedHeadBranch,
      branch: headManifest?.build?.branch ?? resolvedHeadBranch,
      shortSha: headManifest?.build?.shortSha ?? state.headVersion,
      componentCount: headManifest?.components.length,
    });
  }

  return {
    isStandaloneDemo: false,
    branchesIndex: {
      generatedAt: branchesRaw?.generatedAt,
      defaultBranch,
      branches: fallbackBranches,
    },
    baseManifest,
    headManifest,
    diffReport,
    review,
    resolvedBaseBranch,
    resolvedHeadBranch,
  };
}

export function mergeAndDiffComponents(
  baseManifest: MorphixManifest | null,
  headManifest: MorphixManifest | null,
  changedIds: string[],
  diffReport?: VisualDiffReport | null,
): ComponentWithDiff[] {
  const baseById = new Map<string, ManifestComponent>();
  const headById = new Map<string, ManifestComponent>();

  for (const c of baseManifest?.components ?? []) {
    baseById.set(c.id, c);
  }
  for (const c of headManifest?.components ?? []) {
    headById.set(c.id, c);
  }

  const allIds = new Set<string>([...headById.keys(), ...baseById.keys()]);
  const changedSet = new Set<string>(changedIds);

  const items: ComponentWithDiff[] = [];
  for (const id of allIds) {
    const baseComp = baseById.get(id);
    const headComp = headById.get(id);
    const component = headComp ?? baseComp!;
    const visualDiff = diffReport?.components?.[id];

    let status: ComponentDiffStatus = 'unchanged';
    if (baseComp && headComp) {
      const storiesChanged =
        JSON.stringify(baseComp.stories) !== JSON.stringify(headComp.stories) ||
        baseComp.title !== headComp.title ||
        baseComp.description !== headComp.description;
      const visuallyChanged = visualDiff?.status === 'changed';
      if (changedSet.has(id) || storiesChanged || visuallyChanged) {
        status = 'modified';
      }
    } else if (!baseComp && headComp) {
      status = 'added';
    } else if (baseComp && !headComp) {
      status = 'removed';
    }

    items.push({
      component,
      status,
      inBase: Boolean(baseComp),
      inHead: Boolean(headComp),
      visualDiff,
    });
  }

  // Sort changed/added/removed first, then alphabetically by title.
  const rank = (s: ComponentDiffStatus): number => {
    switch (s) {
      case 'modified':
        return 0;
      case 'added':
        return 1;
      case 'removed':
        return 2;
      case 'unchanged':
        return 3;
    }
  };

  items.sort((a, b) => {
    const r = rank(a.status) - rank(b.status);
    if (r !== 0) return r;
    return a.component.title.localeCompare(b.component.title);
  });

  return items;
}
