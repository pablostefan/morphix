import React, { useEffect, useRef, useState } from 'react';
import {
  Columns3,
  Copy,
  ExternalLink,
  Flame,
  MoveHorizontal,
  Play,
  Square,
} from 'lucide-react';
import { isSafeFigmaUrl } from '../lib/figma';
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
  figmaOpen: boolean;
  knobValues: KnobValues;
  onKnobsDiscovered: (
    componentId: string,
    storyId: string,
    knobs: KnobDescriptor[],
  ) => void;
  onBrandsDiscovered?: (brands: BrandPresetOption[]) => void;
  onToggleBlink: () => void;
  onToggleFigma: () => void;
  onSelectStory: (storyId: string) => void;
  onResizeCustomViewport: (width: number, height: number) => void;
  onCopyText: (text: string, label: string) => void;
  onRetryFrames: () => void;
}

function StatusPill({ info }: { info: FrameLoadInfo }) {
  if (info.status === 'ready') {
    return (
      <span className="status-pill ready">
        ● Ready{info.latencyMs ? ` ${info.latencyMs}ms` : ''}
      </span>
    );
  }
  if (info.status === 'timeout') {
    return <span className="status-pill timeout">● Sem resposta</span>;
  }
  return <span className="status-pill loading">● Carregando</span>;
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
      return { label: 'Alteração visual', className: 'changed' };
    case 'added':
      return { label: 'Novo', className: 'added' };
    case 'removed':
      return { label: 'Removido', className: 'removed' };
    default:
      return { label: 'Idêntico', className: 'unchanged' };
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
  figmaOpen,
  knobValues,
  onKnobsDiscovered,
  onBrandsDiscovered,
  onToggleBlink,
  onToggleFigma,
  onSelectStory,
  onResizeCustomViewport,
  onCopyText,
  onRetryFrames,
}) => {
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
          Nenhum componente encontrado no manifesto.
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
        zoom={urlState.zoom}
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
        onRetry={onRetryFrames}
      />
      <div
        className="viewport-resize-handle"
        title="Arrastar para redimensionar ambos os viewports"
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
    urlState.zoom === 1 &&
    urlState.background === 'surface' &&
    !urlState.brand &&
    Object.keys(knobValues).length === 0;

  const figmaIcon = (
    <svg
      width="13"
      height="13"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="2"
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
    >
      <path d="M5 5.5A3.5 3.5 0 0 1 8.5 2H12v7H8.5A3.5 3.5 0 0 1 5 5.5z" />
      <path d="M12 2h3.5a3.5 3.5 0 1 1 0 7H12V2z" />
      <path d="M12 12.5a3.5 3.5 0 1 1 7 0 3.5 3.5 0 1 1-7 0z" />
      <path d="M5 19.5A3.5 3.5 0 0 1 8.5 16H12v3.5a3.5 3.5 0 1 1-7 0z" />
      <path d="M5 12.5A3.5 3.5 0 0 1 8.5 9H12v7H8.5A3.5 3.5 0 0 1 5 12.5z" />
    </svg>
  );

  return (
    <div className="stage-canvas-area">
      {draggingKind && <div className="drag-shield" />}

      <div className="stage-context-bar">
        <div className="stage-context-left">
          <span className="stage-comp-title">{component.title}</span>
          {component.description && (
            <span className="stage-comp-desc">{component.description}</span>
          )}
          {component.figmaUrl &&
            (isSafeFigmaUrl(component.figmaUrl) ? (
              <button
                id="figma-design-link"
                type="button"
                className={`action-btn ${figmaOpen ? 'primary' : ''}`}
                title="Abrir ou fechar especificação Figma ao lado"
                aria-pressed={figmaOpen}
                onClick={onToggleFigma}
              >
                {figmaIcon}
                Figma
              </button>
            ) : (
              <a
                id="figma-design-link"
                className="action-btn"
                href={component.figmaUrl}
                target="_blank"
                rel="noreferrer"
                title="Abrir especificação no Figma"
              >
                {figmaIcon}
                Figma
              </a>
            ))}
        </div>

        {component.stories.length > 0 && (
          <div className="story-chips-inline" role="tablist" aria-label="Stories">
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
                      ? `Componente: ${chipPrimaryPct.toFixed(1)}% · Tela: ${chipViewportPct.toFixed(2)}%`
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
                Todas ({component.stories.length})
              </button>
            )}
          </div>
        )}
      </div>

      {isSplitGridMode ? (
        <div className={`panes-grid ${urlState.mode}`}>
          <section className="compare-pane" aria-label="Painel Base">
            <div className="pane-header">
              <div className="pane-header-left">
                <span className="pane-role-tag base">Base</span>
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
                  title="Abrir Base em nova aba"
                  aria-label="Abrir Base em nova aba"
                >
                  <ExternalLink size={13} />
                </a>
                <button
                  type="button"
                  className="icon-btn ghost"
                  title="Copiar URL da Base"
                  aria-label="Copiar URL da Base"
                  onClick={() => onCopyText(baseDirectUrl, 'URL da Base copiada')}
                >
                  <Copy size={13} />
                </button>
              </div>
            </div>
            <div className="pane-stage-body">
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

          <section className="compare-pane" aria-label="Painel Head">
            <div className="pane-header">
              <div className="pane-header-left">
                <span className="pane-role-tag head">Head</span>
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
                  title="Abrir Head em nova aba"
                  aria-label="Abrir Head em nova aba"
                >
                  <ExternalLink size={13} />
                </a>
                <button
                  type="button"
                  className="icon-btn ghost"
                  title="Copiar URL da Head"
                  aria-label="Copiar URL da Head"
                  onClick={() => onCopyText(headDirectUrl, 'URL da Head copiada')}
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
        <section className="overlay-stage-shell" aria-label="Inspeção sobreposta">
          <div className="overlay-controls-bar">
            {urlState.mode === 'curtain' && (
              <>
                <div className="overlay-slider-group">
                  <span className="pane-role-tag base">Base</span>
                  <input
                    id="curtain-slider"
                    type="range"
                    min={0}
                    max={100}
                    value={curtainPercent}
                    aria-label="Posição da cortina"
                    className="overlay-range"
                    onChange={(e) => setCurtainPercent(Number(e.target.value))}
                  />
                  <span className="pane-role-tag head">Head</span>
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
                  <span className="pane-role-tag base">Base</span>
                  <input
                    id="onion-slider"
                    type="range"
                    min={0}
                    max={100}
                    value={onionOpacity}
                    aria-label="Opacidade da Head"
                    className="overlay-range"
                    onChange={(e) => setOnionOpacity(Number(e.target.value))}
                  />
                  <span className="pane-role-tag head">Head</span>
                  <span className="vp-readout">{onionOpacity}%</span>
                </div>
                <div className="toolbar-group">
                  <button
                    type="button"
                    className="story-chip-btn"
                    onClick={() => setOnionOpacity(0)}
                  >
                    Base 0%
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
                    Head 100%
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
                    Exibindo: {blinkShowHead ? 'Head' : 'Base'}
                  </span>
                  <button
                    id="blink-toggle-btn"
                    type="button"
                    className="action-btn primary"
                    onClick={onToggleBlink}
                  >
                    Alternar A/B (Espaço)
                  </button>
                  <button
                    id="auto-blink-btn"
                    type="button"
                    className="action-btn"
                    onClick={() => setAutoBlink((prev) => !prev)}
                  >
                    {autoBlink ? <Square size={12} /> : <Play size={12} />}
                    {autoBlink ? 'Parar auto' : 'Auto-alternar'}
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
                    <div className="segmented" aria-label="Origem do Diff">
                      <button
                        id="diff-source-snapshot"
                        type="button"
                        className={`seg-btn ${effectiveDiffSource === 'snapshot' ? 'active' : ''}`}
                        disabled={!hasSnapshot}
                        title={
                          hasSnapshot
                            ? 'Snapshots capturados e comparados pelo CI'
                            : 'Nenhum snapshot salvo pelo CI para esta story'
                        }
                        onClick={() =>
                          setDiffSourceByKey((prev) => ({
                            ...prev,
                            [diffKey]: 'snapshot',
                          }))
                        }
                      >
                        Snapshot CI
                      </button>
                      <button
                        id="diff-source-live"
                        type="button"
                        className={`seg-btn ${effectiveDiffSource === 'live' ? 'active' : ''}`}
                        title="Diferença ao vivo via CSS mix-blend-mode sobre Base e Head"
                        onClick={() =>
                          setDiffSourceByKey((prev) => ({
                            ...prev,
                            [diffKey]: 'live',
                          }))
                        }
                      >
                        Live Diff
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
                            {meta.label}
                          </span>
                          <span
                            className="diff-metric-pct"
                            id="pixel-diff-percent"
                          >
                            {formatMetricPercent(primaryDiffPct)}
                          </span>
                          {hasContentPct && (
                            <span className="diff-metric-sub">do componente</span>
                          )}
                          {activeSnapshot && (
                            <span
                              className="diff-metric-meta"
                              title={`${activeSnapshot.diffPixels.toLocaleString('pt-BR')} de ${activeSnapshot.totalPixels.toLocaleString('pt-BR')} pixels alterados${activeSnapshot.contentAreaPixels ? ` (área do componente: ${activeSnapshot.contentAreaPixels.toLocaleString('pt-BR')} px)` : ''}`}
                            >
                              {hasContentPct
                                ? `${formatMetricPercent(viewportDiffPct)} da tela · `
                                : ''}
                              {activeSnapshot.diffPixels.toLocaleString('pt-BR')} px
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
                        aria-label="Visualização do Snapshot Diff"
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
                          Tríptico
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
                          Heatmap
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
                          Comparar
                        </button>
                      </div>
                    </div>
                  )}

                  {effectiveDiffSource === 'live' && (
                    <div className="toolbar-group">
                      <div
                        className="segmented"
                        aria-label="Contraste do Live Diff"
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
                        Preto = idêntico · Colorido = diferença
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
            <div className="overlay-stage-well">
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
            <div className="overlay-stage-well">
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
                      zoom={urlState.zoom}
                      brand={urlState.brand}
                      knobValues={knobValues}
                      loadInfo={baseInfo}
                      onLoadInfoChange={setBaseInfo}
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
                      zoom={urlState.zoom}
                      brand={urlState.brand}
                      knobValues={knobValues}
                      loadInfo={headInfo}
                      onLoadInfoChange={setHeadInfo}
                      onKnobsDiscovered={(knobs) =>
                        onKnobsDiscovered(component.id, effectiveStoryId, knobs)
                      }
                      onBrandsDiscovered={onBrandsDiscovered}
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
                        <div className="curtain-handle" title="Arraste para comparar">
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
