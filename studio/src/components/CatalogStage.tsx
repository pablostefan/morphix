import { useT } from '../lib/i18n';
import React, { useEffect, useState } from 'react';
import {
  computeFitZoom,
  useContentSizes,
  useElementSize,
} from '../lib/fitZoom';
import { Columns2, Copy, ExternalLink } from 'lucide-react';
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
  knobValues: KnobValues;
  onKnobsDiscovered: (
    componentId: string,
    storyId: string,
    knobs: KnobDescriptor[],
  ) => void;
  onBrandsDiscovered?: (brands: BrandPresetOption[]) => void;
  onEffectiveZoomChange: (zoom: number) => void;
  onSelectStory: (storyId: string) => void;
  onInvalidKnobs?: (message: string, revertKnobs?: KnobValues) => void;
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
  knobValues,
  onKnobsDiscovered,
  onInvalidKnobs,
  onBrandsDiscovered,
  onEffectiveZoomChange,
  onSelectStory,
  onCompareWithOtherBranch,
  onCopyText,
  onRetryFrames,
}) => {
  const t = useT();
  const [loadInfo, setLoadInfo] = useState<FrameLoadInfo>({ status: 'loading' });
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
          {t('No components registered in this branch.')}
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

  return (
    <div className="stage-canvas-area">
      <div className="stage-context-bar">
        <div className="stage-context-left">
          <span className="stage-comp-title">{component.title}</span>
          {component.description && (
            <span className="stage-comp-desc">{component.description}</span>
          )}
        </div>

        <div className="toolbar-group">
          {component.stories.length > 0 && (
            <div className="story-chips-inline" role="tablist" aria-label={t('Stories')}>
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
                  All ({component.stories.length})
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
            {t('Compare with another branch')}
          </button>
        </div>
      </div>

      <section className="compare-pane" style={{ flex: 1 }}>
        <div className="pane-header">
          <div className="pane-header-left">
            <span className="pane-role-tag head">{t('Preview')}</span>
            <span className="pane-branch-name">{urlState.headBranch}</span>
            <span className="sha-chip">{component.id}</span>
          </div>
          <div className="pane-header-right">
            {loadInfo.status === 'ready' && (
              <span className="status-pill ready">
                ● {t('Ready')}{loadInfo.latencyMs ? ` ${loadInfo.latencyMs}ms` : ''}
              </span>
            )}
            <a
              className="icon-btn ghost"
              href={directUrl}
              target="_blank"
              rel="noreferrer"
              title={t('Open the Flutter build in a new tab')}
              aria-label={t('Open the Flutter build in a new tab')}
            >
              <ExternalLink size={13} />
            </a>
            <button
              type="button"
              className="icon-btn ghost"
              title={t('Copy direct URL')}
              aria-label={t('Copy direct URL')}
              onClick={() => onCopyText(directUrl, 'Component URL copied')}
            >
              <Copy size={13} />
            </button>
          </div>
        </div>

        <div className="pane-stage-body" ref={measurePaneRef}>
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
              zoom={effectiveZoom}
              brand={urlState.brand}
              knobValues={knobValues}
              loadInfo={loadInfo}
              onLoadInfoChange={setLoadInfo}
              onKnobsDiscovered={(knobs) =>
                onKnobsDiscovered(component.id, effectiveStoryId, knobs)
              }
              onBrandsDiscovered={onBrandsDiscovered}
              onInvalidKnobs={onInvalidKnobs}
              onContentSize={(w, h) => reportContentSize('catalog', w, h)}
              onRetry={onRetryFrames}
            />
          </div>
        </div>
      </section>
    </div>
  );
};
