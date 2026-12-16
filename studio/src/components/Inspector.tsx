import type { FuzzReport } from '../lib/fuzzReport';
import { FuzzPanel } from './FuzzPanel';
import { captureViewport } from '../lib/captureViewport';
import { isFlow } from '../lib/flowSteps';
import { useI18n } from '../lib/i18n';
import React from 'react';
import { AudioLines, GitCompare, Network, PenTool, ScanLine, SlidersHorizontal, X } from 'lucide-react';
import { isSafeFigmaUrl } from '../lib/figma';
import { hasSnapshotImages, type ComponentWithDiff } from '../lib/manifestLoader';
import {
  ALL_STORIES_ID,
  type CompareMode,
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
import { A11yPanel, type ReadingRequest } from './A11yPanel';
import { ImpactPanel } from './ImpactPanel';
import { KnobsPanel } from './KnobsPanel';
import { impactPanelModel } from '../lib/impactView';
import { a11yFindingCount, a11yPanelModel } from '../lib/a11yView';

export type InspectorTab = 'props' | 'changes' | 'impact' | 'a11y' | 'fuzz' | 'figma';

interface InspectorProps {
  onRequestReading?: (request: ReadingRequest) => void;
  view: StudioView;
  mode?: CompareMode;
  comparisonAvailable?: boolean;
  tab: InspectorTab;
  entry: ComponentWithDiff | null;
  storyId: string;
  stageTheme: StageTheme;
  diffReport: VisualDiffReport | null;
  knobs: KnobDescriptor[];
  baseKnobIds?: string[] | null;
  knobValues: KnobValues;
  review: MorphixReview | null;
  fuzz?: FuzzReport | null;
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

const captureReason = {
  renderError: 'Flutter failed to render the preview',
  notReady: 'Preview was not ready',
  empty: 'Possibly blank image',
};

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

const tabIcons = {
  props: SlidersHorizontal, changes: GitCompare, impact: Network, a11y: AudioLines, fuzz: ScanLine, figma: PenTool,
};

export const Inspector: React.FC<InspectorProps> = ({
  view,
  mode,
  comparisonAvailable = true,
  tab,
  entry,
  storyId,
  stageTheme,
  diffReport,
  knobs,
  baseKnobIds,
  knobValues,
  review,
  onRequestReading,
  fuzz = null,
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
  const { t, lang } = useI18n();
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
  const flow = isFlow(component);
  const reading = component
    ? a11yPanelModel(a11yHead, a11yBase, component.id, flow ? storyId : a11yStory ?? storyId, a11yScale)
    : null;
  const a11yModel = flow && reading?.story !== storyId ? null : reading;
  const a11yCount = component ? a11yFindingCount(a11yHead, component.id) : 0;
  const fuzzStories = component && fuzz?.components[component.id]?.stories;
  const fuzzSummary = component && review?.components?.[component.id]?.fuzz;
  const fuzzFailed = review?.axes?.fuzz?.failed;
  const fuzzCount = fuzzStories
    ? Object.values(fuzzStories).reduce((total, story) => total + story.findings.length, 0)
    : fuzzSummary?.findings ?? 0;
  const tabs: Array<{ id: InspectorTab; label: string }> = [
    { id: 'props', label: t('Props') },
    ...(view === 'compare' && comparisonAvailable
      ? [{ id: 'changes' as const, label: t('Changes') }]
      : []),
    ...(impactModel ? [{ id: 'impact' as const, label: t('Impact') }] : []),
    ...(a11yModel ? [{ id: 'a11y' as const, label: t('VoiceOver') }] : []),
    ...(view === 'compare' && (fuzzStories || fuzzSummary || fuzzFailed)
      ? [{ id: 'fuzz' as const, label: t('Visual limits') }] : []),
    { id: 'figma', label: t('Figma') },
  ];
  const activeTab = tabs.some((x) => x.id === tab) ? tab : 'props';

  const componentDiff = component
    ? diffReport?.components?.[component.id]
    : undefined;
  const selectedCaptureIssues = component
    ? (diffReport?.captureIssues ?? []).filter(
        (issue) =>
          issue.componentId === component.id &&
          (storyId === ALL_STORIES_ID || issue.storyId === storyId),
      )
    : [];
  const storyDiff =
    component && storyId !== ALL_STORIES_ID
      ? componentDiff?.stories?.[storyId]
      : undefined;
  const themed = storyDiff?.variants?.[stageTheme] ?? storyDiff;
  const showingSnapshots =
    view === 'compare' && comparisonAvailable && mode === 'diff' && hasSnapshotImages(themed);
  const captureTheme = storyDiff?.variants?.[stageTheme] ? stageTheme : diffReport?.theme ?? stageTheme;
  const inconclusive = selectedCaptureIssues.some(
    (issue) => storyId === ALL_STORIES_ID || issue.theme === captureTheme,
  );
  const capturedSize = captureViewport(diffReport, storyDiff?.variants?.[stageTheme], storyDiff, component?.viewport);
  const headline = themed
    ? primaryPercent(themed)
    : (componentDiff?.maxContentDiffPercent ?? componentDiff?.maxDiffPercent ?? 0);

  return (
    <aside className="inspector" aria-label={t('Inspector')}>
      <div className="inspector-tabs">
        <div className="inspector-tab-list" role="tablist">
          {tabs.map(({ id, label }, index) => {
            const Icon = tabIcons[id];
            const active = activeTab === id;
            const count = id === 'props' && !showingSnapshots ? knobs.length : id === 'a11y' ? a11yCount : id === 'fuzz' ? fuzzCount : 0;
            const title =
              id === 'a11y' && count > 0
                ? t('{label} ({count} semantic changes)', { label, count })
                : count
                  ? `${label} (${count})`
                  : label;
            return (
              <button
                key={id}
                id={`inspector-tab-${id}`}
                type="button"
                role="tab"
                title={title}
                aria-label={title}
                aria-selected={active}
                tabIndex={active ? 0 : -1}
                className={`inspector-tab ${active ? 'active' : ''}`}
                onClick={() => onChangeTab(id)}
                onKeyDown={(event) => {
                  const next = event.key === 'ArrowRight' ? index + 1
                    : event.key === 'ArrowLeft' ? index - 1
                    : event.key === 'Home' ? 0 : event.key === 'End' ? tabs.length - 1 : null;
                  if (next === null) return;
                  event.preventDefault();
                  const target = tabs[(next + tabs.length) % tabs.length].id;
                  onChangeTab(target);
                  document.getElementById(`inspector-tab-${target}`)?.focus();
                }}
              >
                <Icon size={16} aria-hidden="true" />
                {active && <span>{label}</span>}
                {(id === 'a11y' || id === 'fuzz') && count > 0 && <span className="tab-alert" aria-hidden="true" />}
              </button>
            );
          })}
        </div>
        <button type="button" className="icon-btn inspector-close" aria-label={t('Close inspector')} title={t('Close inspector')} onClick={onClose}>
          <X size={16} aria-hidden="true" />
        </button>
      </div>

      <div className="inspector-body">
        {activeTab === 'props' && <>
          {component && (
            <div className="inspector-scenarios">
              <div className="stage-comp-title">{component.title}</div>
              {component.description && <p>{component.description}</p>}
              {!isFlow(component) && component.stories.length > 0 && (
                <>
                  {storyGroups.filter((group) => group.stories.length > 0).map((group, index) => (
                    <div key={group.label}>
                      <label className="inspector-scenarios-label" htmlFor={`scenario-select-${index}`}>
                        {t(group.label)}
                      </label>
                      <select
                        id={`scenario-select-${index}`}
                        className="knob-select"
                        value={group.stories.some((story) => story.id === storyId) || (index === 0 && storyId === ALL_STORIES_ID) ? storyId : ''}
                        onChange={(event) => onSelectStory(event.target.value)}
                      >
                        <option value="" disabled>{t('Select a variation or example')}</option>
                        {group.stories.map((story) => {
                          const diff = componentDiff?.stories?.[story.id];
                          const variant = diff?.variants?.[stageTheme];
                          const percent = variant?.contentDiffPercent ?? diff?.contentDiffPercent ?? variant?.diffPercent ?? diff?.diffPercent ?? 0;
                          const showDiff = view === 'compare' && comparisonAvailable && (variant?.status ?? diff?.status) === 'changed' && percent > 0;
                          const name = story.kind === 'playground' ? t('Customize') : story.name;
                          return <option key={story.id} value={story.id}>{name}{showDiff ? ` · ${formatDiffBadge(percent)}` : ''}</option>;
                        })}
                        {index === 0 && component.stories.length > 1 && (
                          <option value={ALL_STORIES_ID}>{t('All ({count})', { count: component.stories.length })}</option>
                        )}
                      </select>
                    </div>
                  ))}
                </>
              )}
            </div>
          )}
          {showingSnapshots ? (
            <div className="inspector-empty">
              {t('These are fixed images from CI. Switch to Side by side to edit properties.')}
            </div>
          ) : knobs.length > 0 ? (
            <KnobsPanel
              comparing={view === 'compare'}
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
            {selectedCaptureIssues.length > 0 && (
              <div className="capture-issues" role="alert">
                <strong>{t('Capture could not be trusted')}</strong>
                {selectedCaptureIssues.map((issue, index) => (
                  <div key={`${issue.storyId}-${issue.theme}-${issue.side}-${index}`}>
                    {storyId === ALL_STORIES_ID && `${issue.storyId} · `}
                    {issue.side === 'base' ? t('Before') : t('After')} · {issue.theme === 'dark' ? t('Dark') : issue.theme === 'light' ? t('Light') : issue.theme} · {t(captureReason[issue.reason])}
                  </div>
                ))}
              </div>
            )}
            {!inconclusive && <div className="changes-stat">
              <span
                className={`changes-stat-value ${headline > 0 ? 'changed' : ''}`}
                id="inspector-diff-percent"
              >
                {formatPercent(headline)}
              </span>
              <span className="changes-stat-label">
                {themed
                  ? t('pixels changed in this story · {theme}', { theme: stageTheme === 'dark' ? t('Dark') : t('Light') })
                  : t('largest change across stories')}
              </span>
            </div>}

            <dl className="changes-meta">
              <div>
                <dt>{t('Status')}</dt>
                <dd>
                  <span className={`status-badge ${entry?.status ?? 'unchanged'}`}>
                    {inconclusive ? t('Capture issue') : t(STATUS_LABEL[entry?.status ?? 'unchanged'])}
                  </span>
                </dd>
              </div>
              {componentDiff && (
                <div>
                  <dt>{t('Stories changed')}</dt>
                  <dd>
                    {t('{changed} of {total}', {
                      changed: componentDiff.changedStories,
                      total: componentDiff.totalStories,
                    })}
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
                    {themed.bbox.width} × {themed.bbox.height} px
                  </dd>
                </div>
              )}
              {capturedSize && (
                <div>
                  <dt>{t('Captured at')}</dt>
                  <dd>
                    {capturedSize.width} × {capturedSize.height} px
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
                        {selectedCaptureIssues.some((issue) => issue.theme === theme) ? '—' : formatPercent(primaryPercent(v))}
                      </span>
                    </div>
                  );
                })}
              </div>
            )}

            {componentDiff && (
              <div className="changes-list">
                <div className="changes-list-label">
                  {Object.values(componentDiff.stories ?? {}).some((s) => s?.variants)
                    ? `${t('Stories')} · ${stageTheme === 'dark' ? t('Dark') : t('Light')}`
                    : t('Stories')}
                </div>
                {component.stories.map((story) => {
                  const d = componentDiff.stories?.[story.id];
                  const variant = d?.variants?.[stageTheme];
                  const pct = primaryPercent(variant ?? d);
                  const suspect = entry?.captureIssues?.some(
                    (issue) => issue.storyId === story.id &&
                      issue.theme === (variant ? stageTheme : diffReport?.theme ?? stageTheme),
                  );
                  return (
                    <div
                      key={story.id}
                      className={`changes-row ${story.id === storyId ? 'active' : ''}`}
                    >
                      <span>{story.name}</span>
                      <span className={pct > 0 ? 'pct changed' : 'pct'}>
                        {suspect ? '—' : formatPercent(pct)}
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

        {activeTab === 'fuzz' && component && (
          <FuzzPanel report={fuzz} id={component.id} stories={component.stories} failed={fuzzFailed} />
        )}

        {activeTab === 'a11y' && a11yModel && (
          <A11yPanel
            key={JSON.stringify([component?.id, a11yModel.story, a11yModel.scale, a11yModel.readingLocale, lang])}
            model={a11yModel}
            onRequest={onRequestReading}
            onChangeStory={flow ? undefined : setA11yStory}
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
            <div className="inspector-empty-card">
              <span className="inspector-empty-icon" aria-hidden="true">
                <PenTool size={18} />
              </span>
              <div className="inspector-empty-title">{t('No Figma link')}</div>
              <p className="inspector-empty-text">
                {t('No Figma link for this component. Add figmaUrl to its @Morphix annotation.')}
              </p>
            </div>
          ))}
      </div>
    </aside>
  );
};
