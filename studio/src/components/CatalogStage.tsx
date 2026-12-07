import React, { useState } from 'react';
import { Columns2, Copy, ExternalLink } from 'lucide-react';
import { isSafeFigmaUrl } from '../lib/figma';
import { buildDirectComponentUrl } from '../lib/iframeBridge';
import { resolveViewportDimensions } from '../lib/urlState';
import {
  ALL_STORIES_ID,
  type BrandPresetOption,
  type FrameLoadInfo,
  type KnobDescriptor,
  type KnobValues,
  type ManifestComponent,
  type UrlState,
} from '../types/morphix';
import { PreviewFrame } from './PreviewFrame';

interface CatalogStageProps {
  component: ManifestComponent | null;
  storyId: string;
  urlState: UrlState;
  reloadKey: number;
  isStandaloneDemo: boolean;
  figmaOpen: boolean;
  knobValues: KnobValues;
  onKnobsDiscovered: (
    componentId: string,
    storyId: string,
    knobs: KnobDescriptor[],
  ) => void;
  onBrandsDiscovered?: (brands: BrandPresetOption[]) => void;
  onToggleFigma: () => void;
  onSelectStory: (storyId: string) => void;
  onCompareWithOtherBranch: () => void;
  onCopyText: (text: string, label: string) => void;
  onRetryFrames: () => void;
}

export const CatalogStage: React.FC<CatalogStageProps> = ({
  component,
  storyId,
  urlState,
  reloadKey,
  isStandaloneDemo,
  figmaOpen,
  knobValues,
  onKnobsDiscovered,
  onBrandsDiscovered,
  onToggleFigma,
  onSelectStory,
  onCompareWithOtherBranch,
  onCopyText,
  onRetryFrames,
}) => {
  const [loadInfo, setLoadInfo] = useState<FrameLoadInfo>({ status: 'loading' });
  const dims = resolveViewportDimensions(urlState);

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
          Nenhum componente registrado nesta branch.
        </div>
      </div>
    );
  }

  const effectiveStoryId = storyId || component.stories[0]?.id || 'default';
  const directUrl = buildDirectComponentUrl({
    branchSlug: urlState.headBranch,
    overrideUrl: urlState.localUrlOverride ?? urlState.headUrlOverride,
    componentId: component.id,
    storyId: effectiveStoryId,
    version: urlState.headVersion,
  });

  const frameStyle: React.CSSProperties =
    dims.width && dims.height
      ? { width: `${dims.width}px`, height: `${dims.height}px`, flexShrink: 0 }
      : {};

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
      <div className="stage-context-bar">
        <div className="stage-context-left">
          <span className="stage-comp-title">{component.title}</span>
          {component.description && (
            <span className="stage-comp-desc">{component.description}</span>
          )}
          {component.figmaUrl &&
            (isSafeFigmaUrl(component.figmaUrl) ? (
              <button
                id="catalog-figma-design-link"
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
                id="catalog-figma-design-link"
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

        <div className="toolbar-group">
          {component.stories.length > 0 && (
            <div className="story-chips-inline" role="tablist" aria-label="Stories">
              {component.stories.map((story) => {
                const active = story.id === effectiveStoryId;
                return (
                  <button
                    key={story.id}
                    id={`catalog-story-${story.id}`}
                    type="button"
                    role="tab"
                    aria-selected={active}
                    className={`story-chip-btn ${active ? 'active' : ''}`}
                    onClick={() => onSelectStory(story.id)}
                  >
                    {story.name}
                  </button>
                );
              })}
              {component.stories.length > 1 && (
                <button
                  id="catalog-story-__all__"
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

          <button
            id="open-compare-from-catalog-btn"
            type="button"
            className="action-btn primary"
            onClick={onCompareWithOtherBranch}
          >
            <Columns2 size={13} />
            Comparar com outra branch
          </button>
        </div>
      </div>

      <section className="compare-pane" style={{ flex: 1 }}>
        <div className="pane-header">
          <div className="pane-header-left">
            <span className="pane-role-tag head">Preview</span>
            <span className="pane-branch-name">{urlState.headBranch}</span>
            <span className="sha-chip">{component.id}</span>
          </div>
          <div className="pane-header-right">
            {loadInfo.status === 'ready' && (
              <span className="status-pill ready">
                ● Ready{loadInfo.latencyMs ? ` ${loadInfo.latencyMs}ms` : ''}
              </span>
            )}
            <a
              className="icon-btn ghost"
              href={directUrl}
              target="_blank"
              rel="noreferrer"
              title="Abrir build Flutter em nova aba"
              aria-label="Abrir build Flutter em nova aba"
            >
              <ExternalLink size={13} />
            </a>
            <button
              type="button"
              className="icon-btn ghost"
              title="Copiar URL direta"
              aria-label="Copiar URL direta"
              onClick={() => onCopyText(directUrl, 'URL do componente copiada')}
            >
              <Copy size={13} />
            </button>
          </div>
        </div>

        <div className="pane-stage-body">
          <div
            className={`viewport-frame-wrapper ${dims.width ? '' : 'auto-fill'}`}
            style={frameStyle}
          >
            <PreviewFrame
              role="catalog"
              branchSlug={urlState.headBranch}
              overrideUrl={urlState.localUrlOverride ?? urlState.headUrlOverride}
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
              loadInfo={loadInfo}
              onLoadInfoChange={setLoadInfo}
              onKnobsDiscovered={(knobs) =>
                onKnobsDiscovered(component.id, effectiveStoryId, knobs)
              }
              onBrandsDiscovered={onBrandsDiscovered}
              onRetry={onRetryFrames}
            />
          </div>
        </div>
      </section>
    </div>
  );
};
