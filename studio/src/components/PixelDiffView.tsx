import { useT } from '../lib/i18n';
import React, { useEffect, useRef, useState } from 'react';
import { MoveHorizontal, Pause, Play, Sparkles } from 'lucide-react';
import { computeDiffDisplay, type DiffDisplay } from '../lib/diffCrop';
import { resolveBranchBaseUrl } from '../lib/iframeBridge';
import type {
  DiffLayout,
  DiffRegion,
  ManifestComponent,
  StageTheme,
  VisualDiffComponentReport,
  VisualDiffVariantReport,
} from '../types/morphix';

interface PixelDiffViewProps {
  component: ManifestComponent;
  storyId: string;
  activeTheme: StageTheme;
  availableThemes?: StageTheme[];
  layout: DiffLayout;
  onChangeLayout: (layout: DiffLayout) => void;
  storyDiff?: VisualDiffVariantReport;
  componentDiff?: VisualDiffComponentReport;
  headBranch: string;
  headUrlOverride?: string;
  headVersion: string;
  /** Device pixel ratio of the captures (1 when the report predates it). */
  scale?: number;
  isDefaultStageState: boolean;
  onSwitchToLiveDiff: () => void;
}

/** Frame that shows only the cropped part of a capture, at its display size. */
function cropFrameStyle(d: DiffDisplay, zoom = 1): React.CSSProperties {
  return {
    width: '100%',
    maxWidth: Math.round(d.cssWidth * zoom),
    aspectRatio: `${d.crop.width} / ${d.crop.height}`,
  };
}

/** Positions the full capture inside the frame so only the crop shows. */
function cropImgStyle(
  d: DiffDisplay,
  imgW: number,
  imgH: number,
): React.CSSProperties {
  return {
    position: 'absolute',
    width: `${(imgW / d.crop.width) * 100}%`,
    height: `${(imgH / d.crop.height) * 100}%`,
    left: `${(-d.crop.x / d.crop.width) * 100}%`,
    top: `${(-d.crop.y / d.crop.height) * 100}%`,
    maxWidth: 'none',
  };
}

function formatPercent(value: number): string {
  if (!Number.isFinite(value) || value === 0) return '0.00%';
  if (value >= 10) return `${value.toFixed(1)}%`;
  return `${value.toFixed(2)}%`;
}

export const PixelDiffView: React.FC<PixelDiffViewProps> = ({
  component,
  storyId,
  activeTheme,
  availableThemes,
  layout,
  onChangeLayout,
  storyDiff,
  componentDiff,
  headBranch,
  headUrlOverride,
  headVersion,
  scale = 1,
  isDefaultStageState,
  onSwitchToLiveDiff,
}) => {
  const t = useT();
  const [curtainPercent, setCurtainPercent] = useState(50);
  const [draggingCurtain, setDraggingCurtain] = useState(false);
  const curtainRef = useRef<HTMLDivElement | null>(null);
  const [selection, setSelection] = useState<{ key: string; index: number } | null>(null);
  const storyKey = `${component.id}/${storyId}`;
  const selectedRegion = selection && selection.key === storyKey ? selection.index : null;
  const setSelectedRegion = (index: number | null) =>
    setSelection(index === null ? null : { key: storyKey, index });
  const [blinkHead, setBlinkHead] = useState(true);
  const [blinkPlaying, setBlinkPlaying] = useState(true);
  const [snapshotZoom, setSnapshotZoom] = useState<1 | 1.5 | 2>(1);

  useEffect(() => {
    if (layout !== 'blink' || !blinkPlaying) return;
    const id = window.setInterval(() => setBlinkHead((v) => !v), 800);
    return () => window.clearInterval(id);
  }, [layout, blinkPlaying]);


  const resolveAssetUrl = (relativePath?: string): string | null => {
    if (!relativePath) return null;
    const baseUrl = resolveBranchBaseUrl(headBranch, headUrlOverride);
    const url = new URL(relativePath, new URL(baseUrl, window.location.href));
    if (headVersion && headVersion !== 'latest') {
      url.searchParams.set('v', headVersion);
    }
    return url.toString();
  };

  const baseUrl = resolveAssetUrl(storyDiff?.baseImage);
  const headUrl = resolveAssetUrl(storyDiff?.headImage);
  const diffUrl = resolveAssetUrl(storyDiff?.diffImage);

  const effectiveStatus = storyDiff?.status ?? componentDiff?.status ?? 'unchanged';
  const primaryPercent =
    storyDiff?.contentDiffPercent ??
    storyDiff?.diffPercent ??
    componentDiff?.maxContentDiffPercent ??
    componentDiff?.maxDiffPercent ??
    0;
  const regions: DiffRegion[] = storyDiff?.regions ?? [];
  const imgW = storyDiff?.width || 1;
  const imgH = storyDiff?.height || 1;
  const display = computeDiffDisplay(imgW, imgH, scale, storyDiff?.bbox);
  const pixelated = display.cssWidth * snapshotZoom > display.crop.width;
  const zoomClass = pixelated ? ' diff-img-pixelated' : '';
  const canCompareCurtain = Boolean(baseUrl && headUrl);
  const capturedThemesLabel = (
    availableThemes && availableThemes.length > 0 ? availableThemes : [activeTheme]
  )
    .map((th) => (th === 'dark' ? t('Dark') : t('Light')))
    .join(' + ');

  const updateCurtainFromClientX = (clientX: number) => {
    const el = curtainRef.current;
    if (!el) return;
    const rect = el.getBoundingClientRect();
    if (rect.width <= 0) return;
    const pct = ((clientX - rect.left) / rect.width) * 100;
    setCurtainPercent(Math.max(0, Math.min(100, Math.round(pct))));
  };

  return (
    <div className="pixel-diff-shell" id="pixel-diff-view">
      {!isDefaultStageState && (
        <div className="diff-info-banner">
          <div className="diff-info-banner-text">
            <Sparkles size={14} />
            <span>
              CI captured these snapshots in {capturedThemesLabel} at text 1.0× and
              zoom 100%. To inspect the current theme, scale, brand or props ({activeTheme}), switch to Live.
            </span>
          </div>
          <button
            id="switch-to-live-diff-btn"
            type="button"
            className="action-btn primary"
            onClick={onSwitchToLiveDiff}
          >
            {t('Switch to Live')}
          </button>
        </div>
      )}

      {layout === 'triptych' && (
        <div className="diff-triptych">
          <div
            className={`diff-card ${canCompareCurtain ? 'clickable' : ''}`}
            title={
              canCompareCurtain
                ? t('Click to swipe between Base and Head')
                : undefined
            }
            onClick={() => {
              if (canCompareCurtain) onChangeLayout('curtain');
            }}
          >
            <div className="diff-card-header">
              <span className="pane-role-tag base">{t('Base')}</span>
              <span className="diff-card-sub">
                {component.id} / {storyId}
              </span>
            </div>
            <div className="diff-card-img-wrap">
              {baseUrl ? (
                <img
                  id="pixel-diff-img-base"
                  src={baseUrl}
                  alt={`Base ${component.title} (${storyId})`}
                  className="diff-card-img"
                />
              ) : (
                <div className="diff-card-empty">
                  {effectiveStatus === 'added'
                    ? t('Component or story added in Head')
                    : t('No Base image saved for this story')}
                </div>
              )}
            </div>
          </div>

          <div
            className={`diff-card highlight ${diffUrl ? 'clickable' : ''}`}
            title={diffUrl ? t('Click to enlarge the heatmap') : undefined}
            onClick={() => {
              if (diffUrl) onChangeLayout('heatmap');
            }}
          >
            <div className="diff-card-header">
              <span className="diff-status-pill changed">{t('Heatmap Diff')}</span>
              <span className="diff-card-sub">{formatPercent(primaryPercent)}</span>
            </div>
            <div className="diff-card-img-wrap">
              {diffUrl ? (
                <img
                  id="pixel-diff-img-heatmap"
                  src={diffUrl}
                  alt={`Heatmap diff ${component.title} (${storyId})`}
                  className="diff-card-img"
                />
              ) : (
                <div className="diff-card-empty">
                  {effectiveStatus === 'unchanged'
                    ? '0% difference, no heatmap needed'
                    : t('No heatmap for an added or removed story')}
                </div>
              )}
            </div>
          </div>

          <div
            className={`diff-card ${canCompareCurtain ? 'clickable' : ''}`}
            title={
              canCompareCurtain
                ? t('Click to swipe between Base and Head')
                : undefined
            }
            onClick={() => {
              if (canCompareCurtain) onChangeLayout('curtain');
            }}
          >
            <div className="diff-card-header">
              <span className="pane-role-tag head">{t('Head')}</span>
              <span className="diff-card-sub">
                {component.id} / {storyId}
              </span>
            </div>
            <div className="diff-card-img-wrap">
              {headUrl ? (
                <img
                  id="pixel-diff-img-head"
                  src={headUrl}
                  alt={`Head ${component.title} (${storyId})`}
                  className="diff-card-img"
                />
              ) : (
                <div className="diff-card-empty">
                  {effectiveStatus === 'removed'
                    ? t('Component or story removed in Head')
                    : t('No Head image saved for this story')}
                </div>
              )}
            </div>
          </div>
        </div>
      )}

      {layout === 'heatmap' && (
        <div className="diff-heatmap-single">
          {diffUrl ? (
            <div className="diff-card highlight" style={{ maxWidth: 820, width: '100%' }}>
              <div className="diff-card-header">
                <span className="diff-status-pill changed">{t('Heatmap Pixel Diff')}</span>
                <span className="diff-card-sub">
                  {formatPercent(primaryPercent)} · {component.id}/{storyId}
                </span>
              </div>
              <div className="diff-card-img-wrap large">
                <div className="diff-region-frame">
                  <img
                    id="pixel-diff-img-heatmap-large"
                    src={diffUrl}
                    alt={`Heatmap ${component.title} (${storyId})`}
                    className="diff-card-img"
                  />
                  {regions.map((r, i) => (
                    <button
                      key={`${r.x}-${r.y}`}
                      type="button"
                      className={`diff-region-box ${selectedRegion === i ? 'active' : ''}`}
                      aria-label={`Region ${i + 1}`}
                      title={`Region ${i + 1}: ${Math.round(r.width / scale)}×${Math.round(r.height / scale)}px`}
                      style={{
                        left: `${((r.x - 4 * scale) / imgW) * 100}%`,
                        top: `${((r.y - 4 * scale) / imgH) * 100}%`,
                        width: `${((r.width + 8 * scale) / imgW) * 100}%`,
                        height: `${((r.height + 8 * scale) / imgH) * 100}%`,
                      }}
                      onClick={() => setSelectedRegion(selectedRegion === i ? null : i)}
                    >
                      <span className="diff-region-num">{i + 1}</span>
                    </button>
                  ))}
                </div>
              </div>
              {regions.length > 0 && (
                <div className="diff-region-panel">
                  {selectedRegion === null ? (
                    <span className="diff-card-sub">
                      {regions.length} changed region{regions.length === 1 ? '' : 's'}. Click a box for the before/after.
                    </span>
                  ) : (
                    <RegionCrop
                      region={regions[selectedRegion]}
                      baseUrl={baseUrl}
                      headUrl={headUrl}
                      imgW={imgW}
                      imgH={imgH}
                      dpr={scale}
                    />
                  )}
                </div>
              )}
            </div>
          ) : (
            <div className="diff-card-empty" style={{ minHeight: 280 }}>
              {effectiveStatus === 'unchanged'
                ? t('No visual change detected for this story (0.00%).')
                : t('Heatmap unavailable. Use Triptych to see the captured images.')}
            </div>
          )}
        </div>
      )}

      {layout === 'curtain' && (
        <div className="diff-curtain-shell">
          {baseUrl && headUrl ? (
            <>
              <div className="diff-curtain-controls">
                <span className="pane-role-tag base">{t('Base')}</span>
                <input
                  id="diff-image-curtain-slider"
                  type="range"
                  min={0}
                  max={100}
                  value={curtainPercent}
                  aria-label={t('Swipe position between snapshots')}
                  className="overlay-range"
                  onChange={(e) => setCurtainPercent(Number(e.target.value))}
                />
                <span className="pane-role-tag head">{t('Head')}</span>
                <span className="vp-readout">{curtainPercent}%</span>
                <div className="toolbar-group">
                  {([1, 1.5, 2] as const).map((z) => (
                    <button
                      key={z}
                      type="button"
                      className={`story-chip-btn ${snapshotZoom === z ? 'active' : ''}`}
                      onClick={() => setSnapshotZoom(z)}
                    >
                      {z}×
                    </button>
                  ))}
                </div>
              </div>

              <div
                ref={curtainRef}
                className="diff-image-curtain"
                style={cropFrameStyle(display, snapshotZoom)}
                onPointerDown={(e) => {
                  e.currentTarget.setPointerCapture?.(e.pointerId);
                  setDraggingCurtain(true);
                  updateCurtainFromClientX(e.clientX);
                }}
                onPointerMove={(e) => {
                  if (draggingCurtain) {
                    updateCurtainFromClientX(e.clientX);
                  }
                }}
                onPointerUp={() => setDraggingCurtain(false)}
                onPointerCancel={() => setDraggingCurtain(false)}
              >
                <img
                  src={baseUrl}
                  alt={t('Snapshot Base')}
                  className={`diff-curtain-img base${zoomClass}`}
                  style={cropImgStyle(display, imgW, imgH)}
                  draggable={false}
                />
                <div
                  className="diff-curtain-head-layer"
                  style={{ clipPath: `inset(0 0 0 ${curtainPercent}%)` }}
                >
                  <img
                    src={headUrl}
                    alt={t('Snapshot Head')}
                    className={`diff-curtain-img head${zoomClass}`}
                    style={cropImgStyle(display, imgW, imgH)}
                    draggable={false}
                  />
                </div>
                <div
                  className="curtain-divider"
                  style={{ left: `${curtainPercent}%` }}
                >
                  <div className="curtain-handle">
                    <MoveHorizontal size={14} />
                  </div>
                </div>
              </div>
            </>
          ) : (
            <div className="diff-card-empty" style={{ minHeight: 280 }}>
              {t('Swipe needs Base and Head snapshots of the same story.')}
            </div>
          )}
        </div>
      )}
      {layout === 'blink' && (
        <div className="diff-curtain-shell">
          {baseUrl && headUrl ? (
            <>
              <div className="diff-curtain-controls">
                <span className={`pane-role-tag ${blinkHead ? 'head' : 'base'}`}>
                  {blinkHead ? t('Head') : t('Base')}
                </span>
                <button
                  type="button"
                  className="action-btn"
                  aria-label={blinkPlaying ? 'Pause blink' : 'Play blink'}
                  onClick={() => setBlinkPlaying((v) => !v)}
                >
                  {blinkPlaying ? <Pause size={13} /> : <Play size={13} />}
                </button>
                <div className="toolbar-group">
                  {([1, 1.5, 2] as const).map((z) => (
                    <button
                      key={z}
                      type="button"
                      className={`story-chip-btn ${snapshotZoom === z ? 'active' : ''}`}
                      onClick={() => setSnapshotZoom(z)}
                    >
                      {z}×
                    </button>
                  ))}
                </div>
              </div>
              <div
                className="diff-image-curtain"
                style={{ ...cropFrameStyle(display, snapshotZoom), cursor: 'pointer' }}
                onClick={() => {
                  setBlinkPlaying(false);
                  setBlinkHead((v) => !v);
                }}
              >
                <img
                  src={baseUrl}
                  alt={t('Snapshot Base')}
                  className={`diff-curtain-img base${zoomClass}`}
                  style={cropImgStyle(display, imgW, imgH)}
                  draggable={false}
                />
                <img
                  src={headUrl}
                  alt={t('Snapshot Head')}
                  className={`diff-curtain-img head${zoomClass}`}
                  style={{ ...cropImgStyle(display, imgW, imgH), opacity: blinkHead ? 1 : 0 }}
                  draggable={false}
                />
              </div>
            </>
          ) : (
            <div className="diff-card-empty" style={{ minHeight: 280 }}>
              {t('Swipe needs Base and Head snapshots of the same story.')}
            </div>
          )}
        </div>
      )}
    </div>
  );
};

const RegionCrop: React.FC<{
  region: DiffRegion;
  baseUrl: string | null;
  headUrl: string | null;
  imgW: number;
  imgH: number;
  dpr: number;
}> = ({ region, baseUrl, headUrl, imgW, imgH, dpr }) => {
  const pad = 12 * dpr;
  const x = Math.max(0, region.x - pad);
  const y = Math.max(0, region.y - pad);
  const w = Math.min(imgW - x, region.width + pad * 2);
  const h = Math.min(imgH - y, region.height + pad * 2);
  const scale = Math.max(1 / dpr, Math.min(6, 360 / w, 240 / h));
  const crop = (url: string | null, label: string) => (
    <figure className="diff-region-crop">
      <figcaption>{label}</figcaption>
      <div
        style={{
          width: w * scale,
          height: h * scale,
          backgroundImage: url ? `url(${url})` : undefined,
          backgroundSize: `${imgW * scale}px ${imgH * scale}px`,
          backgroundPosition: `-${x * scale}px -${y * scale}px`,
          imageRendering: 'pixelated',
        }}
      />
    </figure>
  );
  return (
    <div className="diff-region-crops">
      {crop(baseUrl, 'Base')}
      {crop(headUrl, 'Head')}
    </div>
  );
};
