import { parseFuzzReport, type FuzzReport } from './fuzzReport';
import type {
  A11yReport,
  BranchesIndex,
  ComponentDiffStatus,
  CaptureIssue,
  ManifestComponent,
  MorphixManifest,
  MorphixReview,
  UrlState,
  VisualDiffComponentReport,
  VisualDiffReport,
  VisualDiffVariantReport,
} from '../types/morphix';
import { resolveBranchBaseUrl } from './iframeBridge';

export function hasSnapshotImages(snapshot?: VisualDiffVariantReport): boolean {
  return Boolean(snapshot?.diffImage || snapshot?.baseImage || snapshot?.headImage);
}

export interface ComponentWithDiff {
  component: ManifestComponent;
  status: ComponentDiffStatus;
  inBase: boolean;
  inHead: boolean;
  visualDiff?: VisualDiffComponentReport;
  captureIssues?: CaptureIssue[];
}

export interface StudioLoadResult {
  isStandaloneDemo: boolean;
  branchesIndex: BranchesIndex;
  baseManifest: MorphixManifest | null;
  headManifest: MorphixManifest | null;
  diffReport: VisualDiffReport | null;
  fuzz: FuzzReport | null;
  review: MorphixReview | null;
  a11yHead: A11yReport | null;
  a11yBase: A11yReport | null;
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
        { id: 'primary', name: 'Primary', kind: 'variant', defaultDark: false },
        { id: 'secondary', name: 'Secondary', kind: 'variant', defaultDark: false },
        { id: 'danger', name: 'Danger', kind: 'variant', defaultDark: false },
        { id: 'disabled', name: 'Disabled', kind: 'variant', defaultDark: false },
        { id: 'loading', name: 'Loading', kind: 'variant', defaultDark: false },
        { id: 'playground', name: 'Playground', kind: 'playground', defaultDark: false },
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
        { id: 'neutral', name: 'Neutral', kind: 'variant', defaultDark: false },
        { id: 'success', name: 'Success', kind: 'variant', defaultDark: false },
        { id: 'warning', name: 'Warning', kind: 'variant', defaultDark: false },
        { id: 'error', name: 'Error', kind: 'variant', defaultDark: false },
        { id: 'playground', name: 'Playground', kind: 'playground', defaultDark: false },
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
  components: DEMO_BASE_MANIFEST.components.map(component => component.id === 'ds_button'
    ? { ...component, description: 'Updated primary action button with variants and states.' }
    : component),
};

export function previewFileUrl(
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

export async function fetchJsonSafe<T>(url: string): Promise<T | null> {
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

export async function fetchManifest(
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

export async function fetchA11yReport(
  branchSlug: string,
  version: string,
  overrideUrl?: string,
): Promise<A11yReport | null> {
  const baseUrl = resolveBranchBaseUrl(branchSlug, overrideUrl);
  const url = new URL('morphix-a11y/a11y.json', new URL(baseUrl, window.location.href));
  if (version && version !== 'latest') {
    url.searchParams.set('v', version);
  }
  const parsed = await fetchJsonSafe<A11yReport>(url.toString());
  if (!parsed || parsed.schemaVersion !== 1 || !Array.isArray(parsed.stories)) {
    return null;
  }
  return parsed;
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
  const skipHeadReports = resolvedHeadBranch === defaultBranch && !headOverride;

  const [baseManifest, headManifest, diffReport, review, a11yHead, a11yBase] = await Promise.all([
    fetchManifest(resolvedBaseBranch, state.baseVersion, state.baseUrlOverride),
    fetchManifest(resolvedHeadBranch, state.headVersion, headOverride),
    skipHeadReports
      ? Promise.resolve(null)
      : fetchVisualDiffReport(
          resolvedHeadBranch,
          state.headVersion,
          resolvedBaseBranch,
          headOverride,
        ),
    skipHeadReports
      ? Promise.resolve(null)
      : fetchReview(resolvedHeadBranch, state.headVersion, headOverride),
    fetchA11yReport(resolvedHeadBranch, state.headVersion, headOverride),
    fetchA11yReport(resolvedBaseBranch, state.baseVersion, state.baseUrlOverride),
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
      fuzz: null,
      review: null,
      a11yHead: null,
      a11yBase: null,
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
    fuzz: review?.axes.fuzz?.enabled && !review.axes.fuzz.failed
      ? parseFuzzReport(await fetchJsonSafe(previewFileUrl(
          resolvedHeadBranch, state.headVersion, 'morphix-fuzz/fuzz.json', headOverride,
        )))
      : null,
    a11yHead,
    a11yBase,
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
    const captureIssues = diffReport?.captureIssues?.filter(
      (issue) => issue.componentId === id,
    );

    let status: ComponentDiffStatus = 'unchanged';
    if (!baseManifest) {
      // Without a base manifest, presence in Head does not establish that a
      // component is new; there is no comparison baseline.
      status = 'unchanged';
    } else if (baseComp && headComp) {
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
      captureIssues,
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
