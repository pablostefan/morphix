import { hasSnapshotImages } from '../lib/manifestLoader';
import { useT } from '../lib/i18n';
import React, { useEffect, useRef, useState } from 'react';
import {
  computeFitZoom,
  fitDevice,
  useContentSizes,
  useElementSize,
} from '../lib/fitZoom';
import {
  Columns3,
  Copy,
  ExternalLink,
  Eye,
  Flame,
  MoveHorizontal,
  Play,
  Square,
} from 'lucide-react';
import { buildDirectComponentUrl } from '../lib/iframeBridge';
import { captureViewport } from '../lib/captureViewport';
import { resolveViewportDimensions } from '../lib/urlState';
import {
  ALL_STORIES_ID,
  type BrandPresetOption,
  type DiffLayout,
  type FrameLoadInfo,
  type KnobDescriptor,
  type KnobValues,
  type ManifestComponent,
  type UrlState,
  type VisualDiffReport,
} from '../types/morphix';
import { PixelDiffView } from './PixelDiffView';
import { PreviewFrame } from './PreviewFrame';

interface CompareStageProps {
  component: ManifestComponent | null;
  storyId: string;
  urlState: UrlState;
  diffReport: VisualDiffReport | null;
  reloadKey: number;
  isStandaloneDemo: boolean;
  restrictTopNavigation?: boolean;
  headOnlyReason?:
    | 'base-unavailable'
    | 'new-component'
    | 'new-step'
    | 'removed-step'
    | null;
  inspectorOpen?: boolean;
  blinkShowHead: boolean;
  knobValues: KnobValues;
  onKnobsDiscovered: (
    componentId: string,
    storyId: string,
    knobs: KnobDescriptor[],
  ) => void;
  onBrandsDiscovered?: (brands: BrandPresetOption[]) => void;
  onInvalidKnobs?: (message: string, revertKnobs?: KnobValues) => void;
  onBaseKnobsDiscovered?: (
    componentId: string,
    storyId: string,
    knobs: KnobDescriptor[],
  ) => void;
  onToggleBlink: () => void;
  onEffectiveZoomChange: (zoom: number) => void;
  onResizeCustomViewport: (width: number, height: number) => void;
  onCopyText: (text: string, label: string) => void;
  onRetryFrames: () => void;
}

function StatusPill({ info }: { info: FrameLoadInfo }) {
  const t = useT();
  if (info.status === 'ready') {
    return (
      <span className="status-pill ready">
        ● {t('Ready')}{info.latencyMs ? ` ${info.latencyMs}ms` : ''}
      </span>
    );
  }
  if (info.status === 'timeout') {
    return <span className="status-pill timeout">● {t('No response')}</span>;
  }
  return <span className="status-pill loading">● {t('Loading')}</span>;
}

function formatMetricPercent(value: number): string {
  if (!Number.isFinite(value) || value === 0) return '0.00%';
  if (value >= 10) return `${value.toFixed(1)}%`;
  return `${value.toFixed(2)}%`;
}

function diffStatusMeta(status?: string): { label: string; className: string } {
  switch (status) {
    case 'changed':
      return { label: 'Visual change', className: 'changed' };
    case 'added':
      return { label: 'Added', className: 'added' };
    case 'removed':
      return { label: 'Removed', className: 'removed' };
    default:
      return { label: 'Identical', className: 'unchanged' };
  }
}

export const CompareStage: React.FC<CompareStageProps> = ({
  component,
  storyId,
  urlState,
  diffReport,
  reloadKey,
  isStandaloneDemo,
  restrictTopNavigation,
  headOnlyReason = null,
  inspectorOpen = true,
  blinkShowHead,
  knobValues,
  onKnobsDiscovered,
  onInvalidKnobs,
  onBaseKnobsDiscovered,
  onBrandsDiscovered,
  onToggleBlink,
  onEffectiveZoomChange,
  onResizeCustomViewport,
  onCopyText,
  onRetryFrames,
}) => {
  const t = useT();
  const [baseInfo, setBaseInfo] = useState<FrameLoadInfo>({ status: 'loading' });
  const [headInfo, setHeadInfo] = useState<FrameLoadInfo>({ status: 'loading' });

  const [curtainPercent, setCurtainPercent] = useState(50);
  const [onionOpacity, setOnionOpacity] = useState(50);
  const [autoBlink, setAutoBlink] = useState(false);
  const [diffLayout, setDiffLayout] = useState<DiffLayout>('triptych');

  const [draggingKind, setDraggingKind] = useState<'curtain' | 'resize' | null>(
    null,
  );
  const curtainContainerRef = useRef<HTMLDivElement | null>(null);
  const resizeStartRef = useRef<{
    startX: number;
    startW: number;
    height: number;
  }>({
    startX: 0,
    startW: 390,
    height: 844,
  });

  const dims = resolveViewportDimensions(urlState);

  const [measurePaneRef, paneSize] = useElementSize<HTMLDivElement>();
  const { sizes: contentSizes, report: reportContentSize } = useContentSizes(
    `${component?.id ?? ''}::${storyId}`,
  );
  const mobile = urlState.viewport === 'mobile';
  const allStories = storyId === ALL_STORIES_ID;
  const nativePage = allStories ? undefined : component?.viewport;
  const viewport = dims.width && dims.height ? { width: dims.width, height: dims.height } : undefined;
  const page = nativePage ?? (mobile ? viewport : undefined);
  const fitZoom = mobile && page
    ? fitDevice(paneSize, page)
    : allStories
      ? 1
      : computeFitZoom(viewport ?? paneSize, Object.values(contentSizes), nativePage);
  const effectiveZoom = urlState.zoom > 0 ? urlState.zoom : fitZoom;
  const pageFrame = page && { ...page, scale: effectiveZoom, keepPadding: !nativePage };

  useEffect(() => {
    onEffectiveZoomChange(effectiveZoom);
  }, [effectiveZoom, onEffectiveZoomChange]);

  useEffect(() => {
    if (!autoBlink || urlState.mode !== 'blink') return;
    const timer = window.setInterval(() => {
      onToggleBlink();
    }, 850);
    return () => window.clearInterval(timer);
  }, [autoBlink, urlState.mode, onToggleBlink]);

  useEffect(() => {
    if (!draggingKind) return;

    const onPointerMove = (e: PointerEvent) => {
      if (draggingKind === 'curtain' && curtainContainerRef.current) {
        const rect = curtainContainerRef.current.getBoundingClientRect();
        if (rect.width <= 0) return;
        const pct = ((e.clientX - rect.left) / rect.width) * 100;
        setCurtainPercent(Math.max(0, Math.min(100, Math.round(pct))));
      } else if (draggingKind === 'resize') {
        const dx = e.clientX - resizeStartRef.current.startX;
        const nextW = Math.max(
          260,
          Math.min(1440, Math.round(resizeStartRef.current.startW + dx * 2)),
        );
        onResizeCustomViewport(nextW, resizeStartRef.current.height);
      }
    };

    const onPointerUp = () => setDraggingKind(null);

    window.addEventListener('pointermove', onPointerMove);
    window.addEventListener('pointerup', onPointerUp);
    window.addEventListener('pointercancel', onPointerUp);
    return () => {
      window.removeEventListener('pointermove', onPointerMove);
      window.removeEventListener('pointerup', onPointerUp);
      window.removeEventListener('pointercancel', onPointerUp);
    };
  }, [draggingKind, onResizeCustomViewport]);

  if (!component) {
    return (
      <div className="stage-canvas-area">
        <div
          style={{
            margin: 'auto',
            textAlign: 'center',
            color: 'var(--text-secondary)',
            fontSize: 13,
          }}
        >
          {t('No components found in the manifest.')}
        </div>
      </div>
    );
  }

  const effectiveStoryId = storyId || component.stories[0]?.id || 'default';
  const baseDirectUrl = buildDirectComponentUrl({
    branchSlug: urlState.baseBranch,
    overrideUrl: urlState.baseUrlOverride,
    componentId: component.id,
    storyId: effectiveStoryId,
    version: urlState.baseVersion,
  });
  const headDirectUrl = buildDirectComponentUrl({
    branchSlug: urlState.headBranch,
    overrideUrl: urlState.headUrlOverride,
    componentId: component.id,
    storyId: effectiveStoryId,
    version: urlState.headVersion,
  });

  const frameBoxStyle: React.CSSProperties =
    !mobile && dims.width && dims.height
      ? { width: `${dims.width}px`, height: `${dims.height}px`, flexShrink: 0 }
      : {};

  const startResizeDrag = (e: React.PointerEvent<HTMLDivElement>) => {
    e.preventDefault();
    const wrapper = e.currentTarget.parentElement;
    const rect = wrapper?.getBoundingClientRect();
    resizeStartRef.current = {
      startX: e.clientX,
      startW: dims.width ?? Math.round(rect?.width ?? 420),
      height: dims.height ?? Math.round(rect?.height ?? 560),
    };
    setDraggingKind('resize');
  };

  const renderViewportWrapper = (
    role: 'base' | 'head',
    branchSlug: string,
    overrideUrl: string | undefined,
    version: string,
    loadInfo: FrameLoadInfo,
    onLoadInfoChange: (info: FrameLoadInfo) => void,
    reportMetadata: boolean,
  ) => (
    <div
      className={`viewport-frame-wrapper ${!mobile && dims.width ? '' : 'auto-fill'}`}
      style={frameBoxStyle}
    >
      <PreviewFrame
        role={role}
        branchSlug={branchSlug}
        overrideUrl={overrideUrl}
        version={version}
        reloadKey={reloadKey}
        isStandaloneDemo={isStandaloneDemo}
        restrictTopNavigation={restrictTopNavigation}
        componentId={component.id}
        storyId={effectiveStoryId}
        stageTheme={urlState.stageTheme}
        textScale={urlState.textScale}
        background={urlState.background}
        zoom={page ? 1 : effectiveZoom}
        pageFrame={pageFrame}
        brand={urlState.brand}
        knobValues={knobValues}
        loadInfo={loadInfo}
        onLoadInfoChange={onLoadInfoChange}
        onKnobsDiscovered={
          reportMetadata
            ? (knobs) =>
                onKnobsDiscovered(component.id, effectiveStoryId, knobs)
            : undefined
        }
        onBrandsDiscovered={reportMetadata ? onBrandsDiscovered : undefined}
        onInvalidKnobs={reportMetadata ? onInvalidKnobs : undefined}
        onContentSize={(w, h) => reportContentSize(role, w, h)}
        onRetry={onRetryFrames}
      />
      <div
        className="viewport-resize-handle"
        title={t('Drag to resize both viewports')}
        onPointerDown={startResizeDrag}
      />
    </div>
  );

  const componentDiff = diffReport?.components?.[component.id];
  const storyDiff =
    effectiveStoryId !== ALL_STORIES_ID
      ? componentDiff?.stories?.[effectiveStoryId]
      : undefined;
  const themeVariant = storyDiff?.variants?.[urlState.stageTheme];
  const activeSnapshot = themeVariant ?? storyDiff;
  const capturedSize = captureViewport(diffReport, themeVariant, storyDiff, component.viewport);
  const activeCaptureIssues = (diffReport?.captureIssues ?? []).filter(
    (issue) =>
      issue.componentId === component.id &&
      issue.storyId === effectiveStoryId &&
      issue.theme === (themeVariant ? urlState.stageTheme : diffReport?.theme ?? urlState.stageTheme),
  );
  const hasSnapshot = hasSnapshotImages(activeSnapshot);
  const missingSnapshot = urlState.mode === 'diff' && !hasSnapshot;
  const isSplitGridMode =
    urlState.mode === 'side-by-side' || urlState.mode === 'stacked' || missingSnapshot;
  const snapshotThemeMatched =
    Boolean(themeVariant) ||
    urlState.stageTheme === (diffReport?.theme ?? 'light');
  const snapshotTextScaleMatched =
    urlState.textScale === (diffReport?.textScale ?? 1);
  const snapshotMatchesStage =
    snapshotThemeMatched &&
    snapshotTextScaleMatched &&
    (urlState.zoom <= 0 || urlState.zoom === 1) &&
    urlState.background === 'surface' &&
    !urlState.brand &&
    Object.keys(knobValues).length === 0;
  const isRemovedStep = headOnlyReason === 'removed-step';
  const onlyRole = isRemovedStep ? 'base' : 'head';
  const onlyBranch = isRemovedStep ? urlState.baseBranch : urlState.headBranch;
  const onlyOverrideUrl = isRemovedStep
    ? urlState.baseUrlOverride
    : urlState.headUrlOverride;
  const onlyVersion = isRemovedStep ? urlState.baseVersion : urlState.headVersion;
  const onlyLoadInfo = isRemovedStep ? baseInfo : headInfo;
  const setOnlyLoadInfo = isRemovedStep ? setBaseInfo : setHeadInfo;

  return (
    <div className="stage-canvas-area">
      {draggingKind && <div className="drag-shield" />}

      {!headOnlyReason && missingSnapshot && (
        <div className="diff-info-banner" role="status">
          {t('No CI images are available for this example. Showing the interactive previews side by side.')}
        </div>
      )}
      {headOnlyReason ? (
        <>
          <div className="diff-info-banner" role="status">
            {headOnlyReason === 'new-component'
              ? inspectorOpen
                ? t('This component is new in Head and has no Base preview. Showing its preview and properties.')
                : t('This component is new in Head and has no Base preview.')
              : headOnlyReason === 'new-step'
                ? inspectorOpen
                  ? t('This step is new in Head and has no Base preview. Showing its preview and properties.')
                  : t('This step is new in Head and has no Base preview.')
                : headOnlyReason === 'removed-step'
                  ? inspectorOpen
                    ? t('This step was removed from Head and has no Head preview. Showing its Base preview and properties.')
                    : t('This step was removed from Head and has no Head preview. Showing its Base preview.')
                  : inspectorOpen
                    ? t('The Base manifest is unavailable. Showing the Head preview and component properties without a comparison.')
                    : t('The Base manifest is unavailable. Showing the Head preview without a comparison.')}
          </div>
          <div className="head-only-stage">
            <section
              className="compare-pane"
              aria-label={t(isRemovedStep ? 'Base pane' : 'Head pane')}
            >
              <div className="pane-header">
                <div className="pane-header-left">
                  <span className={`pane-role-tag ${onlyRole}`}>{t(isRemovedStep ? 'Base' : 'Head')}</span>
                  <span className="pane-branch-name">{onlyBranch}</span>
                  {onlyVersion !== 'latest' && (
                    <span className="sha-chip">{onlyVersion.slice(0, 7)}</span>
                  )}
                </div>
                <div className="pane-header-right"><StatusPill info={onlyLoadInfo} /></div>
              </div>
              <div className="pane-stage-body" ref={measurePaneRef}>
                {renderViewportWrapper(
                  onlyRole,
                  onlyBranch,
                  onlyOverrideUrl,
                  onlyVersion,
                  onlyLoadInfo,
                  setOnlyLoadInfo,
                  !isRemovedStep,
                )}
              </div>
            </section>
          </div>
        </>
      ) : isSplitGridMode ? (
        <div className={`panes-grid ${missingSnapshot ? 'side-by-side' : urlState.mode}`}>
          <section className="compare-pane" aria-label={t('Before pane')}>
            <div className="pane-header">
              <div className="pane-header-left">
                <span className="pane-role-tag base">{t('Before')}</span>
                <span className="pane-branch-name">{urlState.baseBranch}</span>
                {urlState.baseVersion !== 'latest' && (
                  <span className="sha-chip">
                    {urlState.baseVersion.slice(0, 7)}
                  </span>
                )}
              </div>
              <div className="pane-header-right">
                <StatusPill info={baseInfo} />
                <a
                  className="icon-btn ghost"
                  href={baseDirectUrl}
                  target="_blank"
                  rel="noreferrer"
                  title={t('Open Before in a new tab')}
                  aria-label={t('Open Before in a new tab')}
                >
                  <ExternalLink size={13} />
                </a>
                <button
                  type="button"
                  className="icon-btn ghost"
                  title={t('Copy Before URL')}
                  aria-label={t('Copy Before URL')}
                  onClick={() => onCopyText(baseDirectUrl, 'Before URL copied')}
                >
                  <Copy size={13} />
                </button>
              </div>
            </div>
            <div className="pane-stage-body" ref={measurePaneRef}>
              {renderViewportWrapper(
                'base',
                urlState.baseBranch,
                urlState.baseUrlOverride,
                urlState.baseVersion,
                baseInfo,
                setBaseInfo,
                false,
              )}
            </div>
          </section>

          <section className="compare-pane" aria-label={t('After pane')}>
            <div className="pane-header">
              <div className="pane-header-left">
                <span className="pane-role-tag head">{t('After')}</span>
                <span className="pane-branch-name">{urlState.headBranch}</span>
                {urlState.headVersion !== 'latest' && (
                  <span className="sha-chip">
                    {urlState.headVersion.slice(0, 7)}
                  </span>
                )}
              </div>
              <div className="pane-header-right">
                <StatusPill info={headInfo} />
                <a
                  className="icon-btn ghost"
                  href={headDirectUrl}
                  target="_blank"
                  rel="noreferrer"
                  title={t('Open After in a new tab')}
                  aria-label={t('Open After in a new tab')}
                >
                  <ExternalLink size={13} />
                </a>
                <button
                  type="button"
                  className="icon-btn ghost"
                  title={t('Copy After URL')}
                  aria-label={t('Copy After URL')}
                  onClick={() => onCopyText(headDirectUrl, 'After URL copied')}
                >
                  <Copy size={13} />
                </button>
              </div>
            </div>
            <div className="pane-stage-body">
              {renderViewportWrapper(
                'head',
                urlState.headBranch,
                urlState.headUrlOverride,
                urlState.headVersion,
                headInfo,
                setHeadInfo,
                true,
              )}
            </div>
          </section>
        </div>
      ) : (
        <section className="overlay-stage-shell" aria-label={t('Overlay inspection')}>
          <div className="overlay-controls-bar">
            {urlState.mode === 'curtain' && (
              <>
                <div className="overlay-slider-group">
                  <span className="pane-role-tag base">{t('Before')}</span>
                  <input
                    id="curtain-slider"
                    type="range"
                    min={0}
                    max={100}
                    value={curtainPercent}
                    aria-label={t('Swipe position')}
                    className="overlay-range"
                    onChange={(e) => setCurtainPercent(Number(e.target.value))}
                  />
                  <span className="pane-role-tag head">{t('After')}</span>
                  <span className="vp-readout">{curtainPercent}%</span>
                </div>
                <div className="toolbar-group">
                  {[0, 50, 100].map((val) => (
                    <button
                      key={val}
                      type="button"
                      className={`story-chip-btn ${curtainPercent === val ? 'active' : ''}`}
                      onClick={() => setCurtainPercent(val)}
                    >
                      {val}%
                    </button>
                  ))}
                </div>
              </>
            )}

            {urlState.mode === 'onion' && (
              <>
                <div className="overlay-slider-group">
                  <span className="pane-role-tag base">{t('Before')}</span>
                  <input
                    id="onion-slider"
                    type="range"
                    min={0}
                    max={100}
                    value={onionOpacity}
                    aria-label={t('Head opacity')}
                    className="overlay-range"
                    onChange={(e) => setOnionOpacity(Number(e.target.value))}
                  />
                  <span className="pane-role-tag head">{t('After')}</span>
                  <span className="vp-readout">{onionOpacity}%</span>
                </div>
                <div className="toolbar-group">
                  <button
                    type="button"
                    className="story-chip-btn"
                    onClick={() => setOnionOpacity(0)}
                  >
                    {t('Before 0%')}
                  </button>
                  <button
                    type="button"
                    className="story-chip-btn"
                    onClick={() => setOnionOpacity(50)}
                  >
                    50%
                  </button>
                  <button
                    type="button"
                    className="story-chip-btn"
                    onClick={() => setOnionOpacity(100)}
                  >
                    {t('After 100%')}
                  </button>
                </div>
              </>
            )}

            {urlState.mode === 'blink' && (
              <>
                <div className="toolbar-group">
                  <span
                    className={`pane-role-tag ${blinkShowHead ? 'head' : 'base'}`}
                  >
                    {t('Showing {x}', { x: blinkShowHead ? t('After') : t('Before') })}
                  </span>
                  <button
                    id="blink-toggle-btn"
                    type="button"
                    className="action-btn primary"
                    onClick={onToggleBlink}
                  >
                    {t('Toggle A/B (Space)')}
                  </button>
                  <button
                    id="auto-blink-btn"
                    type="button"
                    className="action-btn"
                    onClick={() => setAutoBlink((prev) => !prev)}
                  >
                    {autoBlink ? <Square size={12} /> : <Play size={12} />}
                    {autoBlink ? t('Stop') : t('Auto-toggle')}
                  </button>
                </div>
                <div className="toolbar-group">
                  <span className="pane-role-tag base">{t('Base')}</span>
                  <StatusPill info={baseInfo} />
                  <span className="pane-role-tag head">{t('Head')}</span>
                  <StatusPill info={headInfo} />
                </div>
              </>
            )}
            {urlState.mode === 'diff' && (() => {
              const effectiveDiffStatus =
                activeSnapshot?.status ?? componentDiff?.status ?? 'unchanged';
              const meta = activeCaptureIssues.length > 0
                ? { label: 'Capture issue', className: 'removed' }
                : diffStatusMeta(effectiveDiffStatus);
              const primaryDiffPct =
                activeSnapshot?.contentDiffPercent ??
                activeSnapshot?.diffPercent ??
                componentDiff?.maxContentDiffPercent ??
                componentDiff?.maxDiffPercent ??
                0;
              const hasContentPct =
                activeSnapshot?.contentDiffPercent !== undefined ||
                componentDiff?.maxContentDiffPercent !== undefined;
              const viewportDiffPct =
                activeSnapshot?.diffPercent ?? componentDiff?.maxDiffPercent ?? 0;
              const activeSnapshotTheme = themeVariant
                ? urlState.stageTheme
                : diffReport?.theme;

              return (
                <>
                  <div className="toolbar-group">
                        <div className="diff-inline-metrics">
                          <span className={`diff-status-pill ${meta.className}`}>
                            {t(meta.label)}
                          </span>
                          <span
                            className="diff-metric-pct"
                            id="pixel-diff-percent"
                          >
                            {activeCaptureIssues.length > 0 ? '—' : formatMetricPercent(primaryDiffPct)}
                          </span>
                          {hasContentPct && activeCaptureIssues.length === 0 && (
                            <span className="diff-metric-sub">{t('of the component')}</span>
                          )}
                          {activeSnapshot && activeCaptureIssues.length === 0 && (
                            <span
                              className="diff-metric-meta"
                              title={t('{a} of {b} pixels changed', { a: activeSnapshot.diffPixels.toLocaleString('pt-BR'), b: activeSnapshot.totalPixels.toLocaleString('pt-BR') }) + (activeSnapshot.contentAreaPixels ? ' ' + t('(component area: {n} px)', { n: activeSnapshot.contentAreaPixels.toLocaleString('pt-BR') }) : '')}
                            >
                              {hasContentPct
                                ? t('{p} of screen · ', { p: formatMetricPercent(viewportDiffPct) })
                                : ''}
                              {activeSnapshot.diffPixels.toLocaleString('en-US')} px
                            </span>
                          )}
                          {capturedSize && (
                            <span className="diff-metric-meta">
                              {capturedSize.width}×
                              {capturedSize.height}
                              {activeSnapshotTheme
                                ? ` · ${activeSnapshotTheme === 'dark' ? t('Dark') : t('Light')}`
                                : ''}
                            </span>
                          )}
                        </div>
                  </div>

                  <span className="diff-source-description">{t('Images generated by CI to compare before and after.')}</span>

                  {hasSnapshot && (
                    <div className="toolbar-group">
                      <div
                        className="segmented"
                        role="tablist"
                        aria-label={t('Snapshot diff layout')}
                      >
                        <button
                          id="diff-layout-triptych"
                          title={t('Triptych')}
                          aria-label={t('Triptych')}
                          type="button"
                          role="tab"
                          aria-selected={diffLayout === 'triptych'}
                          className={`seg-btn ${diffLayout === 'triptych' ? 'active' : ''}`}
                          onClick={() => setDiffLayout('triptych')}
                        >
                          <Columns3 size={13} />
                          <span className="seg-label">{t('Triptych')}</span>
                        </button>
                        <button
                          id="diff-layout-heatmap"
                          title={t('Heatmap')}
                          aria-label={t('Heatmap')}
                          type="button"
                          role="tab"
                          aria-selected={diffLayout === 'heatmap'}
                          className={`seg-btn ${diffLayout === 'heatmap' ? 'active' : ''}`}
                          onClick={() => setDiffLayout('heatmap')}
                        >
                          <Flame size={13} />
                          <span className="seg-label">{t('Heatmap')}</span>
                        </button>
                        <button
                          id="diff-layout-curtain"
                          title={t('Swipe')}
                          aria-label={t('Swipe')}
                          type="button"
                          role="tab"
                          aria-selected={diffLayout === 'curtain'}
                          className={`seg-btn ${diffLayout === 'curtain' ? 'active' : ''}`}
                          onClick={() => setDiffLayout('curtain')}
                        >
                          <MoveHorizontal size={13} />
                          <span className="seg-label">{t('Swipe')}</span>
                        </button>
                        <button
                          id="diff-layout-blink"
                          title={t('Blink')}
                          aria-label={t('Blink')}
                          type="button"
                          role="tab"
                          aria-selected={diffLayout === 'blink'}
                          className={`seg-btn ${diffLayout === 'blink' ? 'active' : ''}`}
                          onClick={() => setDiffLayout('blink')}
                        >
                          <Eye size={13} />
                          <span className="seg-label">{t('Blink')}</span>
                        </button>
                      </div>
                    </div>
                  )}

                </>
              );
            })()}
          </div>

          {urlState.mode === 'diff' ? (
            <div className="overlay-stage-well" ref={measurePaneRef}>
              <PixelDiffView
                component={component}
                storyId={effectiveStoryId}
                activeTheme={urlState.stageTheme}
                availableThemes={diffReport?.themes}
                layout={diffLayout}
                onChangeLayout={setDiffLayout}
                storyDiff={activeSnapshot}
                componentDiff={componentDiff}
                captureIssues={activeCaptureIssues}
                headBranch={urlState.headBranch}
                headUrlOverride={urlState.headUrlOverride}
                headVersion={urlState.headVersion}
                scale={diffReport?.scale}
                isDefaultStageState={snapshotMatchesStage}
              />
            </div>
          ) : (
            <div className="overlay-stage-well" ref={measurePaneRef}>
              <div
                ref={curtainContainerRef}
                className={`viewport-frame-wrapper ${!mobile && dims.width ? '' : 'auto-fill'}`}
                style={frameBoxStyle}
              >
                <div className="overlay-stack">
                  <div
                    className="overlay-layer"
                    style={{
                      pointerEvents:
                        urlState.mode === 'blink' && blinkShowHead
                          ? 'none'
                          : 'auto',
                    }}
                  >
                    <PreviewFrame
                      role="base"
                      branchSlug={urlState.baseBranch}
                      overrideUrl={urlState.baseUrlOverride}
                      version={urlState.baseVersion}
                      reloadKey={reloadKey}
                      isStandaloneDemo={isStandaloneDemo}
                      restrictTopNavigation={restrictTopNavigation}
                      componentId={component.id}
                      storyId={effectiveStoryId}
                      stageTheme={urlState.stageTheme}
                      textScale={urlState.textScale}
                      background={urlState.background}
                      zoom={page ? 1 : effectiveZoom}
                      pageFrame={pageFrame}
                      brand={urlState.brand}
                      knobValues={knobValues}
                      loadInfo={baseInfo}
                      onLoadInfoChange={setBaseInfo}
                      onKnobsDiscovered={(knobs) =>
                        onBaseKnobsDiscovered?.(
                          component.id,
                          effectiveStoryId,
                          knobs,
                        )
                      }
                      onContentSize={(w, h) => reportContentSize('base', w, h)}
                      onRetry={onRetryFrames}
                    />
                  </div>

                  <div
                    className="overlay-layer"
                    style={
                      urlState.mode === 'curtain'
                        ? {
                            clipPath: `inset(0 0 0 ${curtainPercent}%)`,
                            pointerEvents:
                              draggingKind === 'curtain' ? 'none' : 'auto',
                          }
                        : urlState.mode === 'onion'
                          ? {
                              opacity: onionOpacity / 100,
                              pointerEvents: 'none',
                            }
                          : {
                                opacity: blinkShowHead ? 1 : 0,
                                visibility: blinkShowHead ? 'visible' : 'hidden',
                                pointerEvents: blinkShowHead ? 'auto' : 'none',
                              }
                    }
                  >
                    <PreviewFrame
                      role="head"
                      branchSlug={urlState.headBranch}
                      overrideUrl={urlState.headUrlOverride}
                      version={urlState.headVersion}
                      reloadKey={reloadKey}
                      isStandaloneDemo={isStandaloneDemo}
                      restrictTopNavigation={restrictTopNavigation}
                      componentId={component.id}
                      storyId={effectiveStoryId}
                      stageTheme={urlState.stageTheme}
                      textScale={urlState.textScale}
                      background={urlState.background}
                      zoom={page ? 1 : effectiveZoom}
                      pageFrame={pageFrame}
                      brand={urlState.brand}
                      knobValues={knobValues}
                      loadInfo={headInfo}
                      onLoadInfoChange={setHeadInfo}
                      onKnobsDiscovered={(knobs) =>
                        onKnobsDiscovered(component.id, effectiveStoryId, knobs)
                      }
                      onBrandsDiscovered={onBrandsDiscovered}
                      onInvalidKnobs={onInvalidKnobs}
                      onContentSize={(w, h) => reportContentSize('head', w, h)}
                      onRetry={onRetryFrames}
                    />
                  </div>

                  {urlState.mode === 'curtain' && (
                    <>
                      <span className="overlay-corner-tag base">{t('Before')}</span>
                      <span className="overlay-corner-tag head">{t('After')}</span>
                      <div
                        className="curtain-divider"
                        style={{ left: `${curtainPercent}%` }}
                        onPointerDown={(e) => {
                          e.preventDefault();
                          setDraggingKind('curtain');
                        }}
                      >
                        <div className="curtain-handle" title={t('Drag to compare')}>
                          <MoveHorizontal size={14} />
                        </div>
                      </div>
                    </>
                  )}

                  {urlState.mode === 'blink' && (
                    <span
                      className={`overlay-corner-tag ${blinkShowHead ? 'head' : 'base'}`}
                      style={
                        blinkShowHead
                          ? { right: 10, left: 'auto' }
                          : { left: 10, right: 'auto' }
                      }
                    >
                      {blinkShowHead
                        ? `${t('After')} · ${urlState.headBranch}`
                        : `${t('Before')} · ${urlState.baseBranch}`}
                    </span>
                  )}
                </div>
              </div>
            </div>
          )}
        </section>
      )}
    </div>
  );
};
