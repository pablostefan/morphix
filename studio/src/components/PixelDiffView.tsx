import React, { useRef, useState } from 'react';
import { Columns3, Flame, MoveHorizontal, Sparkles } from 'lucide-react';
import { resolveBranchBaseUrl } from '../lib/iframeBridge';
import type {
  ManifestComponent,
  VisualDiffComponentReport,
  VisualDiffStoryReport,
} from '../types/morphix';

type DiffLayout = 'triptych' | 'heatmap' | 'curtain';

interface PixelDiffViewProps {
  component: ManifestComponent;
  storyId: string;
  storyDiff?: VisualDiffStoryReport;
  componentDiff?: VisualDiffComponentReport;
  headBranch: string;
  headUrlOverride?: string;
  headVersion: string;
  reportViewport?: { width: number; height: number };
  reportTheme?: string;
  isDefaultStageState: boolean;
  onSwitchToLiveDiff: () => void;
}

function formatPercent(value: number): string {
  if (!Number.isFinite(value)) return '0.00%';
  if (value === 0) return '0.00%';
  if (value >= 10) return `${value.toFixed(1)}%`;
  return `${value.toFixed(2)}%`;
}

function statusMeta(status?: string): { label: string; className: string } {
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

export const PixelDiffView: React.FC<PixelDiffViewProps> = ({
  component,
  storyId,
  storyDiff,
  componentDiff,
  headBranch,
  headUrlOverride,
  headVersion,
  reportViewport,
  reportTheme,
  isDefaultStageState,
  onSwitchToLiveDiff,
}) => {
  const [layout, setLayout] = useState<DiffLayout>('triptych');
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
  const meta = statusMeta(effectiveStatus);
  const diffPercent = storyDiff?.diffPercent ?? componentDiff?.maxDiffPercent ?? 0;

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
      <div className="diff-metrics-bar">
        <div className="diff-metrics-left">
          <span className={`diff-status-pill ${meta.className}`}>
            {meta.label}
          </span>
          <span className="diff-metric-pct" id="pixel-diff-percent">
            {formatPercent(diffPercent)}
          </span>
          {storyDiff && (
            <span className="diff-metric-meta">
              {storyDiff.diffPixels.toLocaleString('pt-BR')} /{' '}
              {storyDiff.totalPixels.toLocaleString('pt-BR')} px
            </span>
          )}
          {reportViewport && (
            <span className="diff-metric-meta">
              {reportViewport.width}×{reportViewport.height}
              {reportTheme ? ` · ${reportTheme}` : ''}
            </span>
          )}
        </div>

        <div className="segmented" role="tablist" aria-label="Visualização do Snapshot Diff">
          <button
            id="diff-layout-triptych"
            type="button"
            role="tab"
            aria-selected={layout === 'triptych'}
            className={`seg-btn ${layout === 'triptych' ? 'active' : ''}`}
            onClick={() => setLayout('triptych')}
          >
            <Columns3 size={13} />
            Tríptico
          </button>
          <button
            id="diff-layout-heatmap"
            type="button"
            role="tab"
            aria-selected={layout === 'heatmap'}
            className={`seg-btn ${layout === 'heatmap' ? 'active' : ''}`}
            onClick={() => setLayout('heatmap')}
          >
            <Flame size={13} />
            Heatmap
          </button>
          <button
            id="diff-layout-curtain"
            type="button"
            role="tab"
            aria-selected={layout === 'curtain'}
            className={`seg-btn ${layout === 'curtain' ? 'active' : ''}`}
            onClick={() => setLayout('curtain')}
          >
            <MoveHorizontal size={13} />
            Comparar
          </button>
        </div>
      </div>

      {!isDefaultStageState && (
        <div className="diff-info-banner">
          <div className="diff-info-banner-text">
            <Sparkles size={14} />
            <span>
              Os snapshots do CI foram capturados no estado padrão (Light · Texto 1.0x ·
              Zoom 100%). Para inspecionar o tema/escala/knobs atuais, use o Live Diff.
            </span>
          </div>
          <button
            id="switch-to-live-diff-btn"
            type="button"
            className="action-btn primary"
            onClick={onSwitchToLiveDiff}
          >
            Alternar para Live Diff
          </button>
        </div>
      )}

      {layout === 'triptych' && (
        <div className="diff-triptych">
          <div className="diff-card">
            <div className="diff-card-header">
              <span className="pane-role-tag base">Base</span>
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
                    ? 'Componente/story adicionado na Head'
                    : 'Sem imagem Base salva para esta story'}
                </div>
              )}
            </div>
          </div>

          <div className="diff-card highlight">
            <div className="diff-card-header">
              <span className="diff-status-pill changed">Heatmap Diff</span>
              <span className="diff-card-sub">{formatPercent(diffPercent)}</span>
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
                    ? '0% de diferença — nenhuma imagem de heatmap necessária'
                    : 'Heatmap não aplicável para story adicionada/removida'}
                </div>
              )}
            </div>
          </div>

          <div className="diff-card">
            <div className="diff-card-header">
              <span className="pane-role-tag head">Head</span>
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
                    ? 'Componente/story removido na Head'
                    : 'Sem imagem Head salva para esta story'}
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
                <span className="diff-status-pill changed">Heatmap Pixel Diff</span>
                <span className="diff-card-sub">
                  {formatPercent(diffPercent)} · {component.id}/{storyId}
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
                ? 'Sem alteração visual detectada para esta story (0.00%).'
                : 'Heatmap indisponível (use o modo Tríptico para visualizar a imagem capturada).'}
            </div>
          )}
        </div>
      )}

      {layout === 'curtain' && (
        <div className="diff-curtain-shell">
          {baseUrl && headUrl ? (
            <>
              <div className="diff-curtain-controls">
                <span className="pane-role-tag base">Base</span>
                <input
                  id="diff-image-curtain-slider"
                  type="range"
                  min={0}
                  max={100}
                  value={curtainPercent}
                  aria-label="Posição da cortina entre snapshots"
                  className="overlay-range"
                  onChange={(e) => setCurtainPercent(Number(e.target.value))}
                />
                <span className="pane-role-tag head">Head</span>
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
                  alt="Snapshot Base"
                  className="diff-curtain-img base"
                  draggable={false}
                />
                <img
                  src={headUrl}
                  alt="Snapshot Head"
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
              A comparação com cortina exige snapshots de Base e Head para a mesma story.
            </div>
          )}
        </div>
      )}
    </div>
  );
};
