import {
  type CompareMode,
  type ImpactSection,
  type StageBackground,
  type StageTheme,
  type StudioView,
  type UrlState,
  type ViewportDimensions,
  type ViewportPreset,
  VIEWPORT_PRESETS,
} from '../types/morphix';

const VALID_MODES = new Set<CompareMode>([
  'side-by-side',
  'stacked',
  'curtain',
  'onion',
  'blink',
  'diff',
]);

const VALID_IMPACT_SECTIONS = new Set<ImpactSection>([
  'graph',
  'prs',
  'cuts',
  'analytics',
  'governance',
  'support',
]);

const DEFAULT_VIEWPORT: ViewportPreset = 'mobile';
const VALID_VIEWPORTS = new Set<ViewportPreset>([
  'auto',
  'mobile',
  'tablet',
  'desktop',
  'custom',
]);

const VALID_BGS = new Set<StageBackground>(['surface', 'light', 'dark', 'grid']);

function clampNumber(value: number, min: number, max: number, fallback: number): number {
  if (!Number.isFinite(value)) return fallback;
  return Math.min(max, Math.max(min, value));
}

export function parseUrlState(search: string): UrlState {
  const params = new URLSearchParams(search);
  const compareParam = params.get('compare');
  const hasCompareContext =
    compareParam === '1' ||
    params.has('base') ||
    params.has('head') ||
    params.has('vbase') ||
    params.has('vhead') ||
    params.has('changed');

  const rawView = params.get('view');
  const view: StudioView =
    rawView === 'graph'
      ? 'graph'
      : rawView === 'impact'
        ? 'impact'
        : compareParam === '0'
          ? 'catalog'
          : compareParam === '1' || hasCompareContext
            ? 'compare'
            : 'catalog';

  const rawSection = params.get('section') as ImpactSection | null;
  const impactSection: ImpactSection | undefined =
    view === 'graph'
      ? 'graph'
      : view === 'impact'
        ? rawSection && VALID_IMPACT_SECTIONS.has(rawSection)
          ? rawSection
          : params.has('impactPr') ? 'prs' : params.has('to') ? 'cuts' : undefined
        : undefined;

  const rawMode = params.get('mode') as CompareMode | null;
  const mode: CompareMode =
    rawMode && VALID_MODES.has(rawMode) ? rawMode : 'side-by-side';

  const rawViewport = params.get('vp') as ViewportPreset | null;
  const viewport: ViewportPreset =
    rawViewport && VALID_VIEWPORTS.has(rawViewport) ? rawViewport : DEFAULT_VIEWPORT;

  const customWidth = clampNumber(
    Number(params.get('w') ?? '390'),
    240,
    1920,
    390,
  );
  const customHeight = clampNumber(
    Number(params.get('h') ?? '700'),
    240,
    1600,
    700,
  );
  const rotated = params.get('rot') === '1';

  const stageTheme: StageTheme =
    params.get('theme')?.toLowerCase() === 'dark' ? 'dark' : 'light';

  const textScale = clampNumber(
    Number(params.get('scale') ?? params.get('textScale') ?? '1'),
    0.5,
    3.0,
    1.0,
  );

  const rawBg = params.get('bg') as StageBackground | null;
  const background: StageBackground =
    rawBg && VALID_BGS.has(rawBg) ? rawBg : 'surface';

  // zoom 0 means "fit to component" (default, omitted from the URL).
  const rawZoom = params.get('zoom');
  const zoom =
    rawZoom === null || rawZoom === 'fit'
      ? 0
      : clampNumber(Number(rawZoom), 0.25, 4.0, 0);

  const changedRaw = params.get('changed') ?? '';
  const changedIds = changedRaw
    .split(',')
    .map((id) => id.trim())
    .filter((id) => id.length > 0);

  const rawPrUrl = params.get('prUrl')?.trim() ?? '';
  const prUrl = /^https:\/\/[^\s"'<>]+$/.test(rawPrUrl) ? rawPrUrl : undefined;
  const prFromUrl = Number(prUrl?.match(/(\d+)\/?$/)?.[1] ?? '');
  const rawPr = Number(params.get('pr') ?? '') || prFromUrl;
  const prNumber =
    Number.isInteger(rawPr) && rawPr > 0 ? rawPr : undefined;
  const rawRepo = params.get('repo')?.trim() ?? '';
  const repoSlug = /^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/.test(rawRepo)
    ? rawRepo
    : undefined;
  const brand = params.get('brand')?.trim() || undefined;
  const impactPr =
    params.get('impactPr')?.trim() ||
    (view === 'impact' && impactSection === 'prs'
      ? params.get('pr')?.trim() || undefined
      : undefined);
  const cutFrom = params.get('from')?.trim() || undefined;
  const cutTo = params.get('to')?.trim() || undefined;

  return {
    view,
    componentId: params.get('component')?.trim() ?? '',
    storyId: params.get('story')?.trim() ?? '',
    symbol: params.get('symbol')?.trim() || undefined,
    impactSection,
    impactPr,
    cutFrom,
    cutTo,
    baseBranch: params.get('base')?.trim() ?? 'main',
    headBranch: params.get('head')?.trim() ?? 'main',
    baseVersion: params.get('vbase')?.trim() ?? 'latest',
    headVersion: params.get('vhead')?.trim() ?? 'latest',
    changedIds,
    mode,
    viewport,
    customWidth,
    customHeight,
    rotated,
    stageTheme,
    textScale,
    background,
    zoom,
    brand,
    prNumber,
    repoSlug,
    prUrl,
    baseUrlOverride: params.get('baseUrl')?.trim() || undefined,
    headUrlOverride: params.get('headUrl')?.trim() || undefined,
    localUrlOverride: params.get('localUrl')?.trim() || undefined,
  };
}

export function serializeUrlState(state: UrlState): string {
  const params = new URLSearchParams();
  if (state.view === 'graph') {
    params.set('view', 'graph');
  } else if (state.view === 'impact') {
    params.set('view', 'impact');
    if (state.impactSection) {
      params.set('section', state.impactSection);
    }
    if (state.impactSection === 'prs' && state.impactPr) {
      params.set('impactPr', state.impactPr);
    }
    if (state.impactSection === 'cuts') {
      if (state.cutFrom) params.set('from', state.cutFrom);
      if (state.cutTo) params.set('to', state.cutTo);
    }
  } else {
    params.set('compare', state.view === 'compare' ? '1' : '0');
  }

  if (state.componentId) params.set('component', state.componentId);
  if (state.storyId) params.set('story', state.storyId);
  if (
    (state.view === 'graph' ||
      (state.view === 'impact' && state.impactSection === 'graph')) &&
    state.symbol
  ) {
    params.set('symbol', state.symbol);
  }

  if (state.view === 'compare') {
    params.set('base', state.baseBranch);
    params.set('head', state.headBranch);
    if (state.baseVersion && state.baseVersion !== 'latest') {
      params.set('vbase', state.baseVersion);
    }
    if (state.headVersion && state.headVersion !== 'latest') {
      params.set('vhead', state.headVersion);
    }
    if (state.changedIds.length > 0) {
      params.set('changed', state.changedIds.join(','));
    }
    if (state.mode !== 'side-by-side') {
      params.set('mode', state.mode);
    }
  } else if (state.view === 'graph' || state.view === 'impact') {
    params.set('base', state.baseBranch);
    params.set('head', state.headBranch);
    if (state.baseVersion && state.baseVersion !== 'latest') {
      params.set('vbase', state.baseVersion);
    }
    if (state.headVersion && state.headVersion !== 'latest') {
      params.set('vhead', state.headVersion);
    }
    if (state.changedIds.length > 0) {
      params.set('changed', state.changedIds.join(','));
    }
  } else {
    params.set('head', state.headBranch);
    if (state.headVersion && state.headVersion !== 'latest') {
      params.set('vhead', state.headVersion);
    }
  }

  if (state.viewport !== DEFAULT_VIEWPORT) {
    params.set('vp', state.viewport);
    if (state.viewport === 'custom') {
      params.set('w', String(Math.round(state.customWidth)));
      params.set('h', String(Math.round(state.customHeight)));
    }
  }
  if (state.rotated) params.set('rot', '1');
  if (state.stageTheme !== 'light') params.set('theme', state.stageTheme);
  if (state.textScale !== 1) params.set('scale', String(state.textScale));
  if (state.background !== 'surface') params.set('bg', state.background);
  if (state.zoom > 0) params.set('zoom', String(state.zoom));
  if (state.brand) params.set('brand', state.brand);
  if (state.prNumber) params.set('pr', String(state.prNumber));
  if (state.repoSlug) params.set('repo', state.repoSlug);
  if (state.prUrl) params.set('prUrl', state.prUrl);

  if (state.baseUrlOverride) params.set('baseUrl', state.baseUrlOverride);
  if (state.headUrlOverride) params.set('headUrl', state.headUrlOverride);
  if (state.localUrlOverride) params.set('localUrl', state.localUrlOverride);

  return `?${params.toString()}`;
}

export function writeUrlState(state: UrlState): void {
  const query = serializeUrlState(state);
  if (window.location.search === query) return;
  const nextUrl = `${window.location.pathname}${query}${window.location.hash}`;
  window.history.replaceState(null, '', nextUrl);
}

export function buildShareUrl(state: UrlState): string {
  const query = serializeUrlState(state);
  return `${window.location.origin}${window.location.pathname}${query}`;
}

export function resolveViewportDimensions(state: UrlState): ViewportDimensions {
  if (state.viewport === 'auto') {
    return { width: null, height: null, label: 'Auto' };
  }

  if (state.viewport === 'custom') {
    const w = state.rotated ? state.customHeight : state.customWidth;
    const h = state.rotated ? state.customWidth : state.customHeight;
    return { width: w, height: h, label: `${Math.round(w)} × ${Math.round(h)}` };
  }

  const preset = VIEWPORT_PRESETS[state.viewport];
  if (!preset.width || !preset.height) {
    return { width: null, height: null, label: preset.label };
  }

  const w = state.rotated ? preset.height : preset.width;
  const h = state.rotated ? preset.width : preset.height;
  return { width: w, height: h, label: `${w} × ${h}` };
}

/** Link to the pull / merge request: GitHub from pr+repo, or any CI's prUrl. */
export function pullRequestUrl(state: {
  prNumber?: number;
  repoSlug?: string;
  prUrl?: string;
}): string | null {
  if (state.prUrl) return state.prUrl;
  if (state.prNumber && state.repoSlug) {
    return `https://github.com/${state.repoSlug}/pull/${state.prNumber}`;
  }
  return null;
}
