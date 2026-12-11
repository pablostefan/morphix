import { useT } from '../lib/i18n';
import React, { useEffect, useRef, useState } from 'react';
import {
  computeFitZoom,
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
  onSelectStory: (storyId: string) => void;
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

function formatDiffBadge(value: number): string {
  if (!Number.isFinite(value) || value === 0) return '0%';
  if (value >= 10) return `${value.toFixed(0)}%`;
  if (value >= 1) return `${value.toFixed(1)}%`;
  return `${value.toFixed(2)}%`;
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
  blinkShowHead,
  knobValues,
  onKnobsDiscovered,
  onInvalidKnobs,
  onBaseKnobsDiscovered,
  onBrandsDiscovered,
  onToggleBlink,
  onEffectiveZoomChange,
  onSelectStory,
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
  const [diffSourceByKey, setDiffSourceByKey] = useState<
    Record<string, 'snapshot' | 'live'>
  >({});
  const [diffLayout, setDiffLayout] = useState<DiffLayout>('triptych');
  const [liveContrastBoost, setLiveContrastBoost] = useState<1 | 2 | 4>(2);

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
    startW: 375,
    height: 667,
  });

  const dims = resolveViewportDimensions(urlState);

  const [measurePaneRef, paneSize] = useElementSize<HTMLDivElement>();
  const { sizes: contentSizes, report: reportContentSize } = useContentSizes(
    `${component?.id ?? ''}::${storyId}`,
  );
  const fitZoom =
    storyId === ALL_STORIES_ID
      ? 1
      : computeFitZoom(
          dims.width && dims.height
            ? { width: dims.width, height: dims.height }
            : paneSize,
          Object.values(contentSizes),
        );
  const effectiveZoom = urlState.zoom > 0 ? urlState.zoom : fitZoom;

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
    dims.width && dims.height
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
      className={`viewport-frame-wrapper ${dims.width ? '' : 'auto-fill'}`}
      style={frameBoxStyle}
    >
      <PreviewFrame
        role={role}
        branchSlug={branchSlug}
        overrideUrl={overrideUrl}
        version={version}
        reloadKey={reloadKey}
        isStandaloneDemo={isStandaloneDemo}
        componentId={component.id}
        storyId={effectiveStoryId}
        stageTheme={urlState.stageTheme}
        textScale={urlState.textScale}
        background={urlState.background}
        zoom={effectiveZoom}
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

  const isSplitGridMode =
    urlState.mode === 'side-by-side' || urlState.mode === 'stacked';

  const componentDiff = diffReport?.components?.[component.id];
  const storyDiff =
    effectiveStoryId !== ALL_STORIES_ID
      ? componentDiff?.stories?.[effectiveStoryId]
      : undefined;
  const themeVariant = storyDiff?.variants?.[urlState.stageTheme];
  const activeSnapshot = themeVariant ?? storyDiff;
  const hasSnapshot =
    effectiveStoryId !== ALL_STORIES_ID &&
    Boolean(
      activeSnapshot &&
        (activeSnapshot.diffImage ||
          activeSnapshot.baseImage ||
          activeSnapshot.headImage),
    );
  const diffKey = `${component.id}::${effectiveStoryId}`;
  const effectiveDiffSource: 'snapshot' | 'live' =
    hasSnapshot && (diffSourceByKey[diffKey] ?? 'snapshot') === 'snapshot'
      ? 'snapshot'
      : 'live';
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

  return (
    <div className="stage-canvas-area">
      {draggingKind && <div className="drag-shield" />}

      <div className="stage-context-bar">
        <div className="stage-context-left">
          <span className="stage-comp-title">{component.title}</span>
          {component.description && (
            <span className="stage-comp-desc">{component.description}</span>
          )}
        </div>

        {component.stories.length > 0 && (
          <div className="story-chips-inline" role="tablist" aria-label={t('Stories')}>
            {component.stories.map((story) => {
              const active = story.id === effectiveStoryId;
              const chipDiff = componentDiff?.stories?.[story.id];
              const chipVariant = chipDiff?.variants?.[urlState.stageTheme];
              const chipPrimaryPct =
                chipVariant?.contentDiffPercent ??
                chipDiff?.contentDiffPercent ??
                chipVariant?.diffPercent ??
                chipDiff?.diffPercent ??
                0;
              const chipViewportPct =
                chipVariant?.diffPercent ?? chipDiff?.diffPercent ?? 0;
              const showChipDiff =
                (chipVariant?.status ?? chipDiff?.status) === 'changed' &&
                chipPrimaryPct > 0;
              return (
                <button
                  key={story.id}
                  id={`story-chip-${story.id}`}
                  type="button"
                  role="tab"
                  aria-selected={active}
                  className={`story-chip-btn ${active ? 'active' : ''}`}
                  title={
                    showChipDiff && chipDiff?.contentDiffPercent !== undefined
                      ? t('Component: {c}% · Screen: {s}%', { c: chipPrimaryPct.toFixed(1), s: chipViewportPct.toFixed(2) })
                      : undefined
                  }
                  onClick={() => onSelectStory(story.id)}
                >
                  <span>{story.name}</span>
                  {showChipDiff && (
                    <span className="story-diff-chip-pct">
                      {formatDiffBadge(chipPrimaryPct)}
                    </span>
                  )}
                </button>
              );
            })}
            {component.stories.length > 1 && (
              <button
                id="story-chip-__all__"
                type="button"
                role="tab"
                aria-selected={effectiveStoryId === ALL_STORIES_ID}
                className={`story-chip-btn ${effectiveStoryId === ALL_STORIES_ID ? 'active' : ''}`}
                onClick={() => onSelectStory(ALL_STORIES_ID)}
              >
                All ({component.stories.length})
              </button>
            )}
          </div>
        )}
      </div>

      {isSplitGridMode ? (
        <div className={`panes-grid ${urlState.mode}`}>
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
                      className="story-chip-btn"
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
                  <StatusPill info={baseInfo} />
                  <StatusPill info={headInfo} />
                </div>
              </>
            )}
            {urlState.mode === 'diff' && (() => {
              const effectiveDiffStatus =
                activeSnapshot?.status ?? componentDiff?.status ?? 'unchanged';
              const meta = diffStatusMeta(effectiveDiffStatus);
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
                    <div className="segmented" aria-label={t('Diff source')}>
                      <button
                        id="diff-source-snapshot"
                        type="button"
                        className={`seg-btn ${effectiveDiffSource === 'snapshot' ? 'active' : ''}`}
                        disabled={!hasSnapshot}
                        title={
                          hasSnapshot
                            ? 'Snapshots captured and compared in CI'
                            : t('CI saved no snapshot for this story')
                        }
                        onClick={() =>
                          setDiffSourceByKey((prev) => ({
                            ...prev,
                            [diffKey]: 'snapshot',
                          }))
                        }
                      >
                        {t('CI snapshot')}
                      </button>
                      <button
                        id="diff-source-live"
                        type="button"
                        className={`seg-btn ${effectiveDiffSource === 'live' ? 'active' : ''}`}
                        title={t('Live difference of Base and Head using CSS blend modes')}
                        onClick={() =>
                          setDiffSourceByKey((prev) => ({
                            ...prev,
                            [diffKey]: 'live',
                          }))
                        }
                      >
                        {t('Live')}
                      </button>
                    </div>

                    {effectiveDiffSource === 'snapshot' && hasSnapshot && (
                      <>
                        <span
                          className="overlay-controls-divider"
                          aria-hidden="true"
                        />
                        <div className="diff-inline-metrics">
                          <span className={`diff-status-pill ${meta.className}`}>
                            {t(meta.label)}
                          </span>
                          <span
                            className="diff-metric-pct"
                            id="pixel-diff-percent"
                          >
                            {formatMetricPercent(primaryDiffPct)}
                          </span>
                          {hasContentPct && (
                            <span className="diff-metric-sub">{t('of the component')}</span>
                          )}
                          {activeSnapshot && (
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
                          {diffReport?.viewport && (
                            <span className="diff-metric-meta">
                              {diffReport.viewport.width}×
                              {diffReport.viewport.height}
                              {activeSnapshotTheme
                                ? ` · ${activeSnapshotTheme}`
                                : ''}
                            </span>
                          )}
                        </div>
                      </>
                    )}
                  </div>

                  {effectiveDiffSource === 'snapshot' && hasSnapshot && (
                    <div className="toolbar-group">
                      <div
                        className="segmented"
                        role="tablist"
                        aria-label={t('Snapshot diff layout')}
                      >
                        <button
                          id="diff-layout-triptych"
                          type="button"
                          role="tab"
                          aria-selected={diffLayout === 'triptych'}
                          className={`seg-btn ${diffLayout === 'triptych' ? 'active' : ''}`}
                          onClick={() => setDiffLayout('triptych')}
                        >
                          <Columns3 size={13} />
                          {t('Triptych')}
                        </button>
                        <button
                          id="diff-layout-heatmap"
                          type="button"
                          role="tab"
                          aria-selected={diffLayout === 'heatmap'}
                          className={`seg-btn ${diffLayout === 'heatmap' ? 'active' : ''}`}
                          onClick={() => setDiffLayout('heatmap')}
                        >
                          <Flame size={13} />
                          {t('Heatmap')}
                        </button>
                        <button
                          id="diff-layout-curtain"
                          type="button"
                          role="tab"
                          aria-selected={diffLayout === 'curtain'}
                          className={`seg-btn ${diffLayout === 'curtain' ? 'active' : ''}`}
                          onClick={() => setDiffLayout('curtain')}
                        >
                          <MoveHorizontal size={13} />
                          {t('Swipe')}
                        </button>
                        <button
                          id="diff-layout-blink"
                          type="button"
                          role="tab"
                          aria-selected={diffLayout === 'blink'}
                          className={`seg-btn ${diffLayout === 'blink' ? 'active' : ''}`}
                          onClick={() => setDiffLayout('blink')}
                        >
                          <Eye size={13} />
                          {t('Blink')}
                        </button>
                      </div>
                    </div>
                  )}

                  {effectiveDiffSource === 'live' && (
                    <div className="toolbar-group">
                      <div
                        className="segmented"
                        aria-label={t('Live diff contrast')}
                      >
                        {([1, 2, 4] as const).map((boost) => (
                          <button
                            key={boost}
                            id={`live-diff-boost-${boost}`}
                            type="button"
                            className={`seg-btn ${liveContrastBoost === boost ? 'active' : ''}`}
                            onClick={() => setLiveContrastBoost(boost)}
                          >
                            {boost}x
                          </button>
                        ))}
                      </div>
                      <span className="live-diff-legend">
                        {t('Black = identical · Color = different')}
                      </span>
                      <StatusPill info={baseInfo} />
                      <StatusPill info={headInfo} />
                    </div>
                  )}
                </>
              );
            })()}
          </div>

          {urlState.mode === 'diff' &&
          effectiveDiffSource === 'snapshot' &&
          hasSnapshot ? (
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
                headBranch={urlState.headBranch}
                headUrlOverride={urlState.headUrlOverride}
                headVersion={urlState.headVersion}
                scale={diffReport?.scale}
                isDefaultStageState={snapshotMatchesStage}
                onSwitchToLiveDiff={() =>
                  setDiffSourceByKey((prev) => ({
                    ...prev,
                    [diffKey]: 'live',
                  }))
                }
              />
            </div>
          ) : (
            <div className="overlay-stage-well" ref={measurePaneRef}>
              <div
                ref={curtainContainerRef}
                className={`viewport-frame-wrapper ${dims.width ? '' : 'auto-fill'}`}
                style={frameBoxStyle}
              >
                <div
                  className={`overlay-stack ${urlState.mode === 'diff' ? 'live-diff' : ''}`}
                  style={
                    urlState.mode === 'diff' && liveContrastBoost > 1
                      ? { filter: `contrast(${liveContrastBoost})` }
                      : undefined
                  }
                >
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
                      componentId={component.id}
                      storyId={effectiveStoryId}
                      stageTheme={urlState.stageTheme}
                      textScale={urlState.textScale}
                      background={urlState.background}
                      zoom={effectiveZoom}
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
                          : urlState.mode === 'diff'
                            ? {
                                mixBlendMode: 'difference',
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
                      componentId={component.id}
                      storyId={effectiveStoryId}
                      stageTheme={urlState.stageTheme}
                      textScale={urlState.textScale}
                      background={urlState.background}
                      zoom={effectiveZoom}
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
                      <span className="overlay-corner-tag base">BASE</span>
                      <span className="overlay-corner-tag head">HEAD</span>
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
                        ? `HEAD · ${urlState.headBranch}`
                        : `BASE · ${urlState.baseBranch}`}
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
