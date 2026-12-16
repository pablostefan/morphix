export type StudioView = 'compare' | 'catalog' | 'graph' | 'impact';

export type ImpactSection = 'graph' | 'prs' | 'cuts' | 'analytics' | 'governance' | 'support';

export type CompareMode =
  | 'side-by-side'
  | 'stacked'
  | 'curtain'
  | 'onion'
  | 'blink'
  | 'diff';

export type DiffLayout = 'triptych' | 'heatmap' | 'curtain' | 'blink';

export interface DiffRegion {
  x: number;
  y: number;
  width: number;
  height: number;
  pixels: number;
}

export type ViewportPreset = 'auto' | 'mobile' | 'tablet' | 'desktop' | 'custom';

export type StageTheme = 'light' | 'dark';

export type StageBackground = 'surface' | 'light' | 'dark' | 'grid';

export type StudioTheme = 'dark' | 'light';

export type ComponentDiffStatus = 'modified' | 'added' | 'removed' | 'unchanged';

export const ALL_STORIES_ID = '__all__';

export type KnobType = 'text' | 'boolean' | 'number' | 'options';

export type KnobValue = string | number | boolean;

export type KnobValues = Record<string, KnobValue>;

export interface KnobDescriptor {
  id: string;
  label: string;
  type: KnobType;
  defaultValue: KnobValue;
  value: KnobValue;
  min?: number;
  max?: number;
  step?: number;
  options?: string[];
}

export interface CodeBinding {
  id: string;
  start: number;
  end: number;
  kind: 'string' | 'boolean' | 'integer' | 'decimal' | 'enumeration' | 'callback0' | 'callback1';
}

export interface ManifestStory {
  code?: string;
  codeBindings?: CodeBinding[];
  id: string;
  name: string;
  kind?: 'variant' | 'example' | 'playground';
  defaultDark?: boolean;
  args?: Record<string, string | number | boolean | null>;
}

export interface ManifestComponent {
  className?: string;
  figmaName?: string;
  importUri?: string;
  id: string;
  title: string;
  description: string;
  category: string;
  tags: string[];
  sourcePaths: string[];
  previewFiles: string[];
  figmaUrl?: string;
  /** 'page' for screens; absent for plain components. */
  kind?: 'component' | 'page' | string;
  /** Device size a page is rendered at. */
  viewport?: { width: number; height: number };
  stories: ManifestStory[];
}

export interface ManifestBuildInfo {
  branch?: string;
  branchSlug?: string;
  sha?: string;
  shortSha?: string;
  builtAt?: string;
  teamScope?: string;
  teamSites?: Record<string, string>;
}

export interface MorphixManifest {
  tokens?: { ref: string; category: string; value: string }[];
  schemaVersion: number;
  build?: ManifestBuildInfo;
  components: ManifestComponent[];
}

export interface BranchEntry {
  slug: string;
  branch: string;
  shortSha?: string;
  builtAt?: string;
  componentCount?: number;
}

export interface BranchesIndex {
  generatedAt?: string;
  defaultBranch?: string;
  branches: BranchEntry[];
}

export interface BrandPresetOption {
  id: string;
  name: string;
}

export interface UrlState {
  view: StudioView;
  componentId: string;
  storyId: string;
  baseBranch: string;
  headBranch: string;
  baseVersion: string;
  headVersion: string;
  changedIds: string[];
  mode: CompareMode;
  viewport: ViewportPreset;
  customWidth: number;
  customHeight: number;
  rotated: boolean;
  stageTheme: StageTheme;
  textScale: number;
  background: StageBackground;
  zoom: number;
  brand?: string;
  prNumber?: number;
  repoSlug?: string;
  /** PR / MR link from any CI (Azure DevOps, GitLab); wins over pr+repo. */
  prUrl?: string;
  /** Graph view focus: node id or symbol name (`?symbol=`). `component` also focuses. */
  symbol?: string;
  /** Impact Center sub-section (`?view=impact&section=...`). */
  impactSection?: ImpactSection;
  /** Selected PR number/id inside Impact Center (`?view=impact&section=prs&impactPr=...`). */
  impactPr?: string;
  /** Base / target RC cut slugs inside Impact Center Cuts view. */
  cutFrom?: string;
  cutTo?: string;
  baseUrlOverride?: string;
  headUrlOverride?: string;
  localUrlOverride?: string;
}

export interface ViewportDimensions {
  width: number | null;
  height: number | null;
  label: string;
}

export const VIEWPORT_PRESETS: Record<
  Exclude<ViewportPreset, 'custom'>,
  { label: string; width: number | null; height: number | null }
> = {
  auto: { label: 'Auto', width: null, height: null },
  mobile: { label: 'Mobile', width: 375, height: 667 },
  tablet: { label: 'Tablet', width: 768, height: 1024 },
  desktop: { label: 'Desktop', width: 1280, height: 800 },
};

export interface FrameLoadInfo {
  status: 'loading' | 'ready' | 'timeout' | 'error';
  latencyMs?: number;
  foundInBuild?: boolean;
}

export type VisualDiffStatus = 'changed' | 'unchanged' | 'added' | 'removed';

export interface DiffBoundingBox {
  x: number;
  y: number;
  width: number;
  height: number;
}

export interface VisualDiffVariantReport {
  status: VisualDiffStatus;
  diffPixels: number;
  totalPixels: number;
  diffPercent: number;
  contentDiffPercent?: number;
  contentAreaPixels?: number;
  bbox?: DiffBoundingBox | null;
  regions?: DiffRegion[];
  width: number;
  height: number;
  baseImage?: string;
  headImage?: string;
  diffImage?: string;
}

export interface VisualDiffStoryReport extends VisualDiffVariantReport {
  variants?: Partial<Record<StageTheme, VisualDiffVariantReport>>;
}

export interface VisualDiffComponentReport {
  status: VisualDiffStatus;
  maxDiffPercent: number;
  maxContentDiffPercent?: number;
  changedStories: number;
  totalStories: number;
  stories: Record<string, VisualDiffStoryReport>;
}

export interface CaptureIssue {
  componentId: string;
  storyId: string;
  theme: string;
  side: 'base' | 'head';
  reason: 'renderError' | 'notReady' | 'empty';
}

export interface VisualDiffReport {
  schemaVersion: number;
  generatedAt?: string;
  baseBranch?: string;
  baseSlug?: string;
  baseSha?: string;
  headBranch?: string;
  headSlug?: string;
  headSha?: string;
  viewport?: { width: number; height: number };
  /** Device pixel ratio of the captures; image sizes are viewport x scale. Absent in old reports (1). */
  scale?: number;
  theme?: StageTheme;
  themes?: StageTheme[];
  textScale?: number;
  summary: {
    totalComponents: number;
    changedComponents: number;
    totalStories: number;
    changedStories: number;
    maxDiffPercent: number;
    maxContentDiffPercent?: number;
  };
  components: Record<string, VisualDiffComponentReport>;
  captureIssues?: CaptureIssue[];
}

export interface ReviewAxisSummary {
  enabled: boolean;
  [key: string]: unknown;
}

export interface VisualAxisSummary extends ReviewAxisSummary {
  changedComponents?: number;
  changedStories?: number;
  totalStories?: number;
  maxPercent?: number;
}

export interface FigmaAxisSummary extends ReviewAxisSummary {
  blocking?: number;
  warnings?: number;
}

/** `axes.fuzz` of morphix-review.json (docs/plans/knob-fuzz.md); every counter is optional. */
export interface FuzzAxisSummary extends ReviewAxisSummary {
  components?: number;
  findings?: number;
  overflow?: number;
  layout?: number;
  exception?: number;
  storiesRun?: number;
  casesRun?: number;
  truncated?: boolean;
  failed?: boolean;
  blocking?: number;
}

/** `axes.impact` of morphix-review.json; the G2 counters exist only when the visual diff ran. */
export interface ImpactAxisSummary extends ReviewAxisSummary {
  changed?: number;
  dependents?: number;
  global?: boolean;
  baseAvailable?: boolean;
  visuallyConfirmed?: number;
  visuallySame?: number;
  unverified?: number;
  unexpected?: number;
}

export interface ReviewAxes {
  visual?: VisualAxisSummary;
  impact?: ImpactAxisSummary;
  explain?: ReviewAxisSummary;
  figma?: FigmaAxisSummary;
  fuzz?: FuzzAxisSummary;
}

export interface ComponentVisualReview {
  status: VisualDiffStatus;
  maxContentDiffPercent?: number;
}

export interface ComponentFuzzReview {
  findings: number;
  kinds: string[];
  headline: string;
}

export interface ComponentReview {
  change?: 'added' | 'modified' | 'removed';
  visual?: ComponentVisualReview | null;
  impact?: ComponentImpact | null;
  explain?: Record<string, unknown> | null;
  figma?: Record<string, unknown> | null;
  fuzz?: ComponentFuzzReview | null;
}

export interface MorphixReview {
  schemaVersion: number;
  sha: string;
  baseSha: string;
  axes: ReviewAxes;
  components: Record<string, ComponentReview>;
}

// ---------------------------------------------------------------------------
// Impact graph (docs/plans/impact-graph.md). All files are schemaVersion 1 and
// published next to the preview: morphix-graph/graph.json and impact.json.
// Unknown kinds are kept as strings so additive changes do not break the Studio.
// ---------------------------------------------------------------------------

export type KnownGraphNodeKind =
  | 'widget'
  | 'token'
  | 'theme'
  | 'story'
  | 'symbol'
  | 'file'
  | 'consumer';

export type GraphNodeKind = KnownGraphNodeKind | (string & {});

export interface GraphNode {
  /** `package:<pkg>/<path>#<Name>`, a library URI for files, `morphix:theme` for the ambient theme. */
  id: string;
  kind: GraphNodeKind;
  name: string;
  /** Relative to the analysed package root. */
  file?: string;
  /** Manifest component id (widgets, their State and their stories). */
  component?: string;
  /** Product classification when the catalog lacks this widget. */
  componentKind?: string;
  hash?: string;
  /** Theme or brand: a change reaches everything, reported as one line. */
  global?: boolean;
}

export type KnownGraphEdgeKind = 'uses' | 'extends' | 'token' | 'theme' | 'story';

export type GraphEdgeKind = KnownGraphEdgeKind | (string & {});

/** `from` depends on `to`; impact flows against the edge. */
export interface GraphEdge {
  from: string;
  to: string;
  kind: GraphEdgeKind;
  /** A `Type` used as a value or a widget picked at runtime. */
  uncertain?: boolean;
}

export interface DeprecatedUsage {
  from: string;
  to: string;
  symbol: string;
  package: string;
  module: string;
  file: string;
  line: number;
  column: number;
  introduced?: boolean;
}

export interface MorphixGraph {
  schemaVersion: number;
  sha?: string;
  analyzer?: string;
  package?: string;
  /** Files that failed to resolve: the graph still works but may miss edges. */
  errors?: number;
  deprecatedUsages?: DeprecatedUsage[];
  addedDeprecatedUsageCount?: number;
  analyzedPackages?: string[];
  skippedPackages?: string[];
  nodes: GraphNode[];
  edges: GraphEdge[];
}

export type ImpactChange = 'added' | 'modified' | 'removed' | 'file';

/** `none` (G2): outside the impact set, written only with `visual: 'unexpected'`. */
export type ImpactRole = 'changed' | 'dependent' | 'global' | 'none';

/** G2 cross-check between the structural impact and the pixel diff. */
export type ImpactVisual = 'changed' | 'same' | 'unverified' | 'unexpected';

export interface ImpactChangedSymbol {
  id: string;
  name: string;
  kind: GraphNodeKind;
  change: ImpactChange;
  file?: string;
  component?: string;
}

export interface ImpactDependent {
  id: string;
  name: string;
  kind: GraphNodeKind;
  component?: string;
  depth: number;
  path: string[];
  via: string[];
  uncertain?: boolean;
}

export interface ImpactGlobal {
  id: string;
  name: string;
  reason: 'changed' | 'dependent';
  path: string[];
  components: string[];
  feeders?: string[];
}

/** Same shape as `components.<id>.impact` in morphix-review.json. */
export interface ComponentImpact {
  role: ImpactRole;
  via?: string[];
  path?: string[];
  depth?: number;
  uncertain?: boolean;
  visual?: ImpactVisual;
  /** Only on `changed` components of morphix-review.json: the components that depend on it. */
  dependents?: string[];
}

export interface MorphixImpact {
  schemaVersion: number;
  baseAvailable?: boolean;
  maxDepth?: number;
  changed: ImpactChangedSymbol[];
  dependents: ImpactDependent[];
  globals: ImpactGlobal[];
  components?: Record<string, ComponentImpact>;
}

// ---------------------------------------------------------------------------
// VoiceOver reading (docs/plans/pages-flows-a11y.md, P1-VO). Published next to
// the preview as morphix-a11y/a11y.json (schemaVersion 1). It is a simulation
// from the Flutter semantics tree, not a real VoiceOver run.
// ---------------------------------------------------------------------------

export interface A11yNodeJson {
  label: string;
  value?: string;
  hint?: string;
  flags?: string[];
  actions?: string[];
  /** [left, top, width, height] in the test surface, in logical pixels. */
  rect: [number, number, number, number];
}

export interface A11yFindingJson {
  kind: string;
  message: string;
  /** 1-based reading positions the finding names. */
  positions?: number[];
}

export interface A11yStoryJson {
  component: string;
  story: string;
  textScale: number;
  error?: string;
  reading: string[];
  nodes: A11yNodeJson[];
  findings: A11yFindingJson[];
}

export interface A11yReport {
  /** Locale of generated reading traits. Absent in older reports. */
  readingLocale?: string;
  schemaVersion: number;
  stories: A11yStoryJson[];
  summary?: { stories: number; findings: number; byKind?: Record<string, number> };
}

// ---------------------------------------------------------------------------
// Impact Center (docs/plans/impact-center.md). Published under
// `_morphix/impact/` (static mode) or served by `/v1/impact/*` (api mode).
// ---------------------------------------------------------------------------

export type ImpactRiskLevel = 'low' | 'medium' | 'high';

export type ImpactPrState = 'open' | 'merged' | 'closed';

export interface ImpactRiskResult {
  level: ImpactRiskLevel;
  reasons: string[];
}

export interface ImpactInventoryCounts {
  components: number;
  tokens: number;
  pages: number;
  consumers: number;
}

export interface ImpactInventoryItem {
  id: string;
  title: string;
  package: string;
  kind: string;
  category: string;
  documented: boolean;
  hasPreview: boolean;
  storyCount: number;
  dependentsCount: number;
  graphNodeId?: string;
}

export interface ImpactInventoryToken {
  id: string;
  name: string;
  package: string;
  file: string;
  dependentsCount: number;
}

export interface ImpactInventory {
  schemaVersion: number;
  generatedAt: string;
  branch: string;
  sha: string;
  counts: ImpactInventoryCounts;
  items: ImpactInventoryItem[];
  tokens: ImpactInventoryToken[];
}

export interface ImpactPrSummary {
  changedComponents: number;
  internalImpacted: number;
  pagesImpacted: number;
  tokensChanged: number;
  nonComponentFiles: number;
  visuallyChanged: number;
  a11yFindings: number;
  fuzzFindings: number;
  globalChange: boolean;
}

export interface ImpactPrChangedComponent {
  id: string;
  title: string;
  kind: string;
  category: string;
  change: string;
  impactedCount: number;
  visualStatus?: string;
  maxVisualDiffPercent?: number;
  explainHeadline?: string;
  graphNodeId?: string;
}

export interface ImpactPrDependent {
  id: string;
  title: string;
  kind: string;
  depth: number;
  via: string[];
  chain: string[];
  visualStatus?: string;
  uncertain: boolean;
}

export interface ImpactPrGlobal {
  id: string;
  name: string;
  reason: string;
  components: string[];
  feeders?: string[];
}

export interface ImpactPrDetail {
  schemaVersion: number;
  number: string;
  title: string;
  branch: string;
  branchSlug: string;
  baseBranch: string;
  author: string;
  state: ImpactPrState;
  sha: string;
  baseSha: string;
  prUrl: string;
  updatedAt: string;
  closedAt?: string | null;
  previewAvailable: boolean;
  risk: ImpactRiskResult;
  summary: ImpactPrSummary;
  changedComponents: ImpactPrChangedComponent[];
  impacted: ImpactPrDependent[];
  globals: ImpactPrGlobal[];
  nonComponentFiles: string[];
  externalImpact?: Record<string, unknown> | null;
}

export interface ImpactPrIndexEntry {
  componentNames?: string[];
  number: string;
  title: string;
  branch: string;
  branchSlug: string;
  baseBranch: string;
  author: string;
  state: ImpactPrState;
  sha: string;
  prUrl: string;
  updatedAt: string;
  closedAt?: string | null;
  previewAvailable: boolean;
  risk: ImpactRiskLevel;
  changedCount: number;
  impactedCount: number;
  pagesImpacted: number;
  visuallyChanged: number;
  globalChange: boolean;
}

export interface ImpactInventorySummary {
  sha: string;
  builtAt: string;
  components: number;
  tokens: number;
  pages: number;
  consumers: number;
}

export interface ImpactCutSummary {
  prsCount: number;
  risk: ImpactRiskLevel;
  componentsAdded: number;
  componentsModified: number;
  componentsRemoved: number;
  tokensChanged: number;
  impactedCount: number;
}

export interface ImpactCutIndexEntry {
  historyAvailable?: boolean;
  id: string;
  label: string;
  ref: string;
  refKind: string;
  sha: string;
  createdAt: string;
  previousCutId?: string | null;
  diffFile?: string | null;
  summary?: ImpactCutSummary;
}

export interface ImpactPublicConfig {
  defaultBranch?: string;
  previewsTarget?: string;
  diffScope?: string;
  axes?: {
    graph?: boolean;
    ai?: boolean;
    fuzz?: boolean;
    a11y?: boolean;
    figma?: boolean;
  };
  impactCenter?: {
    enabled?: boolean;
    storage?: 'static' | 'api';
    retentionDays?: number;
    risk?: {
      mediumImpacted?: number;
      highImpacted?: number;
    };
    cuts?: {
      enabled?: boolean;
      refPatterns?: string[];
      maxCuts?: number;
    };
    teams?: {
      enabled?: boolean;
      webhookEnv?: string;
      onPr?: 'always' | 'changed_only' | 'high_risk' | 'never';
      onCut?: boolean;
      maxItems?: number;
    };
  };
}

export interface ImpactIndex {
  schemaVersion: number;
  generatedAt: string;
  title: string;
  teamScope?: string;
  defaultBranch: string;
  retentionDays: number;
  inventory?: ImpactInventorySummary | null;
  prs: ImpactPrIndexEntry[];
  cuts: ImpactCutIndexEntry[];
  config?: ImpactPublicConfig | null;
}

export interface ImpactCutComponentSnapshot {
  id: string;
  title: string;
  kind: string;
  category: string;
  documented: boolean;
  storyCount: number;
  sourcePaths: string[];
  symbolHashes: Record<string, string>;
}

export interface ImpactCutTokenSnapshot {
  id: string;
  name: string;
  file: string;
  hash: string;
}

export interface ImpactCutEdgeSnapshot {
  from: string;
  to: string;
  kind: string;
}

export interface ImpactCutFuzzSnapshot {
  complete: boolean;
  settingsKey: string;
  storiesRun: number;
  casesRun: number;
  stories: Array<{ component: string; story: string; cases: number; coverageKey?: string; findings: Array<{ key: string; kind: string }> }>;
}

export interface ImpactCutFuzzDiff {
  comparison: 'available' | 'partial' | 'unavailable';
  storiesRun: number | null;
  casesRun: number | null;
  findings: Array<{ component: string; story: string; kind: string; status: 'new' | 'existing' | 'resolved' | 'unknown' }>;
}

export interface ImpactCutSnapshot {
  schemaVersion: number;
  id: string;
  label: string;
  ref: string;
  refKind: string;
  sha: string;
  createdAt: string;
  package?: string;
  components: ImpactCutComponentSnapshot[];
  tokens: ImpactCutTokenSnapshot[];
  edges: ImpactCutEdgeSnapshot[];
  fuzz?: ImpactCutFuzzSnapshot;
}

export interface ImpactCutRefMeta {
  id: string;
  label: string;
  ref: string;
  sha: string;
}

export interface ImpactCutDiffSummary {
  commitsCount: number | null;
  prsCount: number | null;
  authorsCount: number | null;
  componentsAdded: number;
  componentsModified: number;
  componentsRemoved: number;
  tokensChanged: number;
  internalImpacted: number;
  pagesImpacted: number;
  globalChange: boolean;
}

export interface ImpactCutDiffPr {
  number: string;
  title: string;
  author: string;
  risk: ImpactRiskLevel;
  changedCount: number;
  impactedCount: number;
  prUrl?: string;
}

export interface ImpactCutDiffComponent {
  id: string;
  title: string;
  kind: string;
  change: 'added' | 'modified' | 'removed';
  impactedCount: number;
  prs: string[];
}

export interface ImpactCutDiffToken {
  name: string;
  change: 'added' | 'modified' | 'removed';
  impactedCount: number;
}

export interface ImpactCutDiffDependent {
  id: string;
  title: string;
  kind: string;
  depth: number;
  via: string[];
  chain: string[];
}

export interface ImpactCutDiff {
  fuzz?: ImpactCutFuzzDiff;
  historyAvailable?: boolean;
  schemaVersion: number;
  generatedAt: string;
  from: ImpactCutRefMeta | null;
  to: ImpactCutRefMeta;
  risk: ImpactRiskResult;
  summary: ImpactCutDiffSummary;
  prs: ImpactCutDiffPr[];
  components: ImpactCutDiffComponent[];
  tokens: ImpactCutDiffToken[];
  impacted: ImpactCutDiffDependent[];
  globals: ImpactPrGlobal[];
  nonComponentFilesCount: number;
}
