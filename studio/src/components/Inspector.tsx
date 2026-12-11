import { useT } from '../lib/i18n';
import React from 'react';
import { X } from 'lucide-react';
import { isSafeFigmaUrl } from '../lib/figma';
import type { ComponentWithDiff } from '../lib/manifestLoader';
import {
  ALL_STORIES_ID,
  type KnobDescriptor,
  type KnobValue,
  type KnobValues,
  type A11yReport,
  type MorphixReview,
  type StageTheme,
  type StudioView,
  type VisualDiffReport,
  type VisualDiffVariantReport,
} from '../types/morphix';
import { formatPercent } from '../lib/format';
import { FigmaSpecPanel } from './FigmaSpecPanel';
import { A11yPanel } from './A11yPanel';
import { ImpactPanel } from './ImpactPanel';
import { KnobsPanel } from './KnobsPanel';
import { impactPanelModel } from '../lib/impactView';
import { a11yFindingCount, a11yPanelModel } from '../lib/a11yView';

export type InspectorTab = 'props' | 'changes' | 'impact' | 'a11y' | 'figma';

interface InspectorProps {
  view: StudioView;
  tab: InspectorTab;
  entry: ComponentWithDiff | null;
  storyId: string;
  stageTheme: StageTheme;
  diffReport: VisualDiffReport | null;
  knobs: KnobDescriptor[];
  baseKnobIds?: string[] | null;
  knobValues: KnobValues;
  review: MorphixReview | null;
  a11yHead?: A11yReport | null;
  a11yBase?: A11yReport | null;
  titles: Record<string, string>;
  onSelectComponent?: (id: string) => void;
  onChangeTab: (tab: InspectorTab) => void;
  onSelectStory: (storyId: string) => void;
  onKnobChange: (id: string, value: KnobValue) => void;
  onKnobsReset: () => void;
  onClose: () => void;
}

function primaryPercent(report?: VisualDiffVariantReport): number {
  if (!report) return 0;
  return report.contentDiffPercent ?? report.diffPercent ?? 0;
}

function formatDiffBadge(value: number): string {
  if (!Number.isFinite(value) || value === 0) return '0%';
  if (value >= 10) return `${value.toFixed(0)}%`;
  if (value >= 1) return `${value.toFixed(1)}%`;
  return `${value.toFixed(2)}%`;
}

const STATUS_LABEL: Record<string, string> = {
  modified: 'Modified',
  added: 'Added',
  removed: 'Removed',
  unchanged: 'Unchanged',
};

export const Inspector: React.FC<InspectorProps> = ({
  view,
  tab,
  entry,
  storyId,
  stageTheme,
  diffReport,
  knobs,
  baseKnobIds,
  knobValues,
  review,
  a11yHead = null,
  a11yBase = null,
  titles,
  onSelectComponent,
  onChangeTab,
  onSelectStory,
  onKnobChange,
  onKnobsReset,
  onClose,
}) => {
  const t = useT();
  const [a11yScale, setA11yScale] = React.useState<number | undefined>(undefined);
  const [a11yStory, setA11yStory] = React.useState<string | undefined>(undefined);
  const component = entry?.component ?? null;
  const hasStoryKinds = component?.stories.some((story) => story.kind) ?? false;
  const storyGroups = hasStoryKinds
    ? [
        { label: 'Variations and states', stories: component!.stories.filter((story) => story.kind === 'variant' || story.kind === 'playground') },
        { label: 'Examples', stories: component!.stories.filter((story) => story.kind !== 'variant' && story.kind !== 'playground') },
      ]
    : [{ label: 'Variations and examples', stories: component?.stories ?? [] }];
  const hasFigma = isSafeFigmaUrl(component?.figmaUrl);
  const impactModel = component ? impactPanelModel(review, component.id, titles) : null;
  const a11yModel = component
    ? a11yPanelModel(a11yHead, a11yBase, component.id, a11yStory ?? storyId, a11yScale)
    : null;
  const a11yCount = component ? a11yFindingCount(a11yHead, component.id) : 0;
  const tabs: Array<{ id: InspectorTab; label: string }> = [
    { id: 'props', label: t('Props') },
    ...(view === 'compare'
      ? [{ id: 'changes' as const, label: t('Changes') }]
      : []),
    ...(impactModel ? [{ id: 'impact' as const, label: t('Impact') }] : []),
    ...(a11yModel ? [{ id: 'a11y' as const, label: t('VoiceOver') }] : []),
    { id: 'figma', label: t('Figma') },
  ];
  const activeTab = tabs.some((x) => x.id === tab) ? tab : 'props';

  const componentDiff = component
    ? diffReport?.components?.[component.id]
    : undefined;
  const storyDiff =
    component && storyId !== ALL_STORIES_ID
      ? componentDiff?.stories?.[storyId]
      : undefined;
  const themed = storyDiff?.variants?.[stageTheme] ?? storyDiff;
  const headline = themed
    ? primaryPercent(themed)
    : (componentDiff?.maxContentDiffPercent ?? componentDiff?.maxDiffPercent ?? 0);

  return (
    <aside className="inspector" aria-label={t('Inspector')}>
      <div className="inspector-tabs" role="tablist">
        {tabs.map((tab) => (
          <button
            key={tab.id}
            id={`inspector-tab-${tab.id}`}
            type="button"
            role="tab"
            aria-selected={activeTab === tab.id}
            className={`inspector-tab ${activeTab === tab.id ? 'active' : ''}`}
            onClick={() => onChangeTab(tab.id)}
          >
            {t(tab.label)}
            {tab.id === 'props' && knobs.length > 0 && (
              <span className="tab-count">{knobs.length}</span>
            )}
            {tab.id === 'a11y' && a11yCount > 0 && (
              <span className="tab-count">{a11yCount}</span>
            )}
          </button>
        ))}
        <button
          id="inspector-close-btn"
          type="button"
          className="icon-btn ghost inspector-close"
          aria-label={t('Close inspector')}
          title={t('Close inspector (I)')}
          onClick={onClose}
        >
          <X size={14} />
        </button>
      </div>

      <div className="inspector-body">
        {activeTab === 'props' && <>
          {component && (
            <div className="inspector-scenarios">
              <div className="stage-comp-title">{component.title}</div>
              {component.description && <p>{component.description}</p>}
              {component.stories.length > 0 && (
                <>
                  {storyGroups.filter((group) => group.stories.length > 0).map((group) => (
                  <React.Fragment key={group.label}>
                  <div className="inspector-scenarios-label">{t(group.label)}</div>
                  <div className="inspector-scenario-list" role="group" aria-label={t(group.label)}>
                    {group.stories.map((story) => {
                      const diff = componentDiff?.stories?.[story.id];
                      const variant = diff?.variants?.[stageTheme];
                      const percent = variant?.contentDiffPercent ?? diff?.contentDiffPercent ?? variant?.diffPercent ?? diff?.diffPercent ?? 0;
                      const viewportPercent = variant?.diffPercent ?? diff?.diffPercent ?? 0;
                      const showDiff = view === 'compare' && (variant?.status ?? diff?.status) === 'changed' && percent > 0;
                      return (
                        <button key={story.id} type="button" aria-pressed={story.id === storyId}
                          className={`story-chip-btn ${story.id === storyId ? 'active' : ''}`}
                          title={showDiff && diff?.contentDiffPercent !== undefined ? t('Component: {c}% · Screen: {s}%', { c: percent.toFixed(1), s: viewportPercent.toFixed(2) }) : undefined}
                          onClick={() => onSelectStory(story.id)}>
                          <span>{story.kind === 'playground' ? t('Customize') : story.name}</span>
                          {showDiff && <span className="story-diff-chip-pct">{formatDiffBadge(percent)}</span>}
                        </button>
                      );
                    })}
                  </div>
                  </React.Fragment>
                  ))}
                  {component.stories.length > 1 && (
                    <div className="inspector-scenario-list">
                      <button type="button" aria-pressed={storyId === ALL_STORIES_ID}
                        className={`story-chip-btn ${storyId === ALL_STORIES_ID ? 'active' : ''}`}
                        onClick={() => onSelectStory(ALL_STORIES_ID)}>
                        {t('All ({count})', { count: component.stories.length })}
                      </button>
                    </div>
                  )}
                </>
              )}
            </div>
          )}
          {knobs.length > 0 ? (
            <KnobsPanel
              knobs={knobs}
              baseKnobIds={baseKnobIds}
              values={knobValues}
              onChange={onKnobChange}
              onReset={onKnobsReset}
            />
          ) : (
            <div className="inspector-empty">
              {storyId === ALL_STORIES_ID
                ? t('Choose one variation or example to edit its properties.')
                : t('This variation or example has no editable properties.')}
            </div>
          )}
        </>}

        {activeTab === 'changes' && component && (
          <div className="changes-panel">
            <div className="changes-stat">
              <span
                className={`changes-stat-value ${headline > 0 ? 'changed' : ''}`}
                id="inspector-diff-percent"
              >
                {formatPercent(headline)}
              </span>
              <span className="changes-stat-label">
                {themed
                  ? t('pixels changed in this story · {theme}', { theme: stageTheme === 'dark' ? t('Dark') : t('Light') })
                  : 'largest change across stories'}
              </span>
            </div>

            <dl className="changes-meta">
              <div>
                <dt>{t('Status')}</dt>
                <dd>
                  <span className={`status-badge ${entry?.status ?? 'unchanged'}`}>
                    {t(STATUS_LABEL[entry?.status ?? 'unchanged'])}
                  </span>
                </dd>
              </div>
              {componentDiff && (
                <div>
                  <dt>{t('Stories changed')}</dt>
                  <dd>
                    {componentDiff.changedStories} of {componentDiff.totalStories}
                  </dd>
                </div>
              )}
              {themed && themed.diffPixels > 0 && (
                <div>
                  <dt>{t('Pixels')}</dt>
                  <dd>{themed.diffPixels.toLocaleString('en-US')}</dd>
                </div>
              )}
              {themed?.bbox && (
                <div>
                  <dt>{t('Changed area')}</dt>
                  <dd>
                    {themed.bbox.width} × {themed.bbox.height}
                  </dd>
                </div>
              )}
              {diffReport?.viewport && (
                <div>
                  <dt>{t('Captured at')}</dt>
                  <dd>
                    {diffReport.viewport.width} × {diffReport.viewport.height}
                  </dd>
                </div>
              )}
            </dl>

            {storyDiff?.variants && (
              <div className="changes-list">
                <div className="changes-list-label">{t('By theme')}</div>
                {(['light', 'dark'] as const).map((theme) => {
                  const v = storyDiff.variants?.[theme];
                  if (!v) return null;
                  return (
                    <div key={theme} className="changes-row">
                      <span>{theme === 'light' ? t('Light') : t('Dark')}</span>
                      <span className={primaryPercent(v) > 0 ? 'pct changed' : 'pct'}>
                        {formatPercent(primaryPercent(v))}
                      </span>
                    </div>
                  );
                })}
              </div>
            )}

            {componentDiff && (
              <div className="changes-list">
                <div className="changes-list-label">{t('Stories')}</div>
                {component.stories.map((story) => {
                  const d = componentDiff.stories?.[story.id];
                  const pct = primaryPercent(d?.variants?.[stageTheme] ?? d);
                  return (
                    <div
                      key={story.id}
                      className={`changes-row ${story.id === storyId ? 'active' : ''}`}
                    >
                      <span>{story.name}</span>
                      <span className={pct > 0 ? 'pct changed' : 'pct'}>
                        {formatPercent(pct)}
                      </span>
                    </div>
                  );
                })}
              </div>
            )}

            {!componentDiff && (
              <div className="inspector-empty">
                {t('No pixel diff report for this pair of builds yet. CI writes one when a pull request runs the visual diff job.')}
              </div>
            )}
          </div>
        )}

        {activeTab === 'impact' && impactModel && (
          <ImpactPanel model={impactModel} onSelectComponent={onSelectComponent} />
        )}

        {activeTab === 'a11y' && a11yModel && (
          <A11yPanel
            model={a11yModel}
            onChangeStory={setA11yStory}
            onChangeScale={setA11yScale}
          />
        )}

        {activeTab === 'figma' &&
          (component && hasFigma && component.figmaUrl ? (
            <FigmaSpecPanel
              componentTitle={component.title}
              figmaUrl={component.figmaUrl}
            />
          ) : (
            <div className="inspector-empty">
              {t('No Figma link for this component. Add figmaUrl to its @Morphix annotation.')}
            </div>
          ))}
      </div>
    </aside>
  );
};
