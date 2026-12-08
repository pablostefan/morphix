import React from 'react';
import { X } from 'lucide-react';
import { isSafeFigmaUrl } from '../lib/figma';
import type { ComponentWithDiff } from '../lib/manifestLoader';
import {
  ALL_STORIES_ID,
  type KnobDescriptor,
  type KnobValue,
  type KnobValues,
  type StageTheme,
  type StudioView,
  type VisualDiffReport,
  type VisualDiffVariantReport,
} from '../types/morphix';
import { formatPercent } from '../lib/format';
import { FigmaSpecPanel } from './FigmaSpecPanel';
import { KnobsPanel } from './KnobsPanel';

export type InspectorTab = 'props' | 'changes' | 'figma';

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
  onChangeTab: (tab: InspectorTab) => void;
  onKnobChange: (id: string, value: KnobValue) => void;
  onKnobsReset: () => void;
  onClose: () => void;
}

function primaryPercent(report?: VisualDiffVariantReport): number {
  if (!report) return 0;
  return report.contentDiffPercent ?? report.diffPercent ?? 0;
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
  onChangeTab,
  onKnobChange,
  onKnobsReset,
  onClose,
}) => {
  const component = entry?.component ?? null;
  const hasFigma = isSafeFigmaUrl(component?.figmaUrl);
  const tabs: Array<{ id: InspectorTab; label: string }> = [
    { id: 'props', label: 'Props' },
    ...(view === 'compare'
      ? [{ id: 'changes' as const, label: 'Changes' }]
      : []),
    { id: 'figma', label: 'Figma' },
  ];
  const activeTab = tabs.some((t) => t.id === tab) ? tab : 'props';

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
    <aside className="inspector" aria-label="Inspector">
      <div className="inspector-tabs" role="tablist">
        {tabs.map((t) => (
          <button
            key={t.id}
            id={`inspector-tab-${t.id}`}
            type="button"
            role="tab"
            aria-selected={activeTab === t.id}
            className={`inspector-tab ${activeTab === t.id ? 'active' : ''}`}
            onClick={() => onChangeTab(t.id)}
          >
            {t.label}
            {t.id === 'props' && knobs.length > 0 && (
              <span className="tab-count">{knobs.length}</span>
            )}
          </button>
        ))}
        <button
          id="inspector-close-btn"
          type="button"
          className="icon-btn ghost inspector-close"
          aria-label="Close inspector"
          title="Close inspector (I)"
          onClick={onClose}
        >
          <X size={14} />
        </button>
      </div>

      <div className="inspector-body">
        {activeTab === 'props' &&
          (knobs.length > 0 ? (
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
                ? 'Pick a single story to edit its props.'
                : 'This story has no editable props. Open the Playground story to tweak them.'}
            </div>
          ))}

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
                  ? `pixels changed in this story · ${stageTheme}`
                  : 'largest change across stories'}
              </span>
            </div>

            <dl className="changes-meta">
              <div>
                <dt>Status</dt>
                <dd>
                  <span className={`status-badge ${entry?.status ?? 'unchanged'}`}>
                    {STATUS_LABEL[entry?.status ?? 'unchanged']}
                  </span>
                </dd>
              </div>
              {componentDiff && (
                <div>
                  <dt>Stories changed</dt>
                  <dd>
                    {componentDiff.changedStories} of {componentDiff.totalStories}
                  </dd>
                </div>
              )}
              {themed && themed.diffPixels > 0 && (
                <div>
                  <dt>Pixels</dt>
                  <dd>{themed.diffPixels.toLocaleString('en-US')}</dd>
                </div>
              )}
              {themed?.bbox && (
                <div>
                  <dt>Changed area</dt>
                  <dd>
                    {themed.bbox.width} × {themed.bbox.height}
                  </dd>
                </div>
              )}
              {diffReport?.viewport && (
                <div>
                  <dt>Captured at</dt>
                  <dd>
                    {diffReport.viewport.width} × {diffReport.viewport.height}
                  </dd>
                </div>
              )}
            </dl>

            {storyDiff?.variants && (
              <div className="changes-list">
                <div className="changes-list-label">By theme</div>
                {(['light', 'dark'] as const).map((theme) => {
                  const v = storyDiff.variants?.[theme];
                  if (!v) return null;
                  return (
                    <div key={theme} className="changes-row">
                      <span>{theme === 'light' ? 'Light' : 'Dark'}</span>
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
                <div className="changes-list-label">Stories</div>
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
                No pixel diff report for this pair of builds yet. CI writes one
                when a pull request runs the visual diff job.
              </div>
            )}
          </div>
        )}

        {activeTab === 'figma' &&
          (component && hasFigma && component.figmaUrl ? (
            <FigmaSpecPanel
              componentTitle={component.title}
              figmaUrl={component.figmaUrl}
            />
          ) : (
            <div className="inspector-empty">
              No Figma link for this component. Add{' '}
              <code>figmaUrl</code> to its <code>@Morphix</code> annotation.
            </div>
          ))}
      </div>
    </aside>
  );
};
