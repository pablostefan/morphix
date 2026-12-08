import { useT } from '../lib/i18n';
import React, { useRef, useState } from 'react';
import { MoveHorizontal, Sparkles } from 'lucide-react';
import { resolveBranchBaseUrl } from '../lib/iframeBridge';
import type {
  DiffLayout,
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
  isDefaultStageState: boolean;
  onSwitchToLiveDiff: () => void;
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
  isDefaultStageState,
  onSwitchToLiveDiff,
}) => {
  const t = useT();
  const [curtainPercent, setCurtainPercent] = useState(50);
  const [draggingCurtain, setDraggingCurtain] = useState(false);
  const curtainRef = useRef<HTMLDivElement | null>(null);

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
                <img
                  id="pixel-diff-img-heatmap-large"
                  src={diffUrl}
                  alt={`Heatmap ${component.title} (${storyId})`}
                  className="diff-card-img"
                />
              </div>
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
              </div>

              <div
                ref={curtainRef}
                className="diff-image-curtain"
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
                  className="diff-curtain-img base"
                  draggable={false}
                />
                <img
                  src={headUrl}
                  alt={t('Snapshot Head')}
                  className="diff-curtain-img head"
                  style={{ clipPath: `inset(0 0 0 ${curtainPercent}%)` }}
                  draggable={false}
                />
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
    </div>
  );
};
