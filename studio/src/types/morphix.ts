export type StudioView = 'compare' | 'catalog';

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

export interface ManifestStory {
  id: string;
  name: string;
  defaultDark?: boolean;
  args?: Record<string, string | number | boolean | null>;
}

export interface ManifestComponent {
  id: string;
  title: string;
  description: string;
  category: string;
  tags: string[];
  sourcePaths: string[];
  previewFiles: string[];
  figmaUrl?: string;
  stories: ManifestStory[];
}

export interface ManifestBuildInfo {
  branch?: string;
  branchSlug?: string;
  sha?: string;
  shortSha?: string;
  builtAt?: string;
}

export interface MorphixManifest {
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

export interface ReviewAxes {
  visual?: VisualAxisSummary;
  impact?: ReviewAxisSummary;
  explain?: ReviewAxisSummary;
  figma?: FigmaAxisSummary;
}

export interface ComponentVisualReview {
  status: VisualDiffStatus;
  maxContentDiffPercent?: number;
}

export interface ComponentReview {
  change?: 'added' | 'modified' | 'removed';
  visual?: ComponentVisualReview | null;
  impact?: Record<string, unknown> | null;
  explain?: Record<string, unknown> | null;
  figma?: Record<string, unknown> | null;
}

export interface MorphixReview {
  schemaVersion: number;
  sha: string;
  baseSha: string;
  axes: ReviewAxes;
  components: Record<string, ComponentReview>;
}
