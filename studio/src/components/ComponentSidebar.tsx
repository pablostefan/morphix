import { isFlow } from '../lib/flowSteps';
import { useT } from '../lib/i18n';
import React, { useEffect, useMemo, useState } from 'react';
import { Check, Search, MessageSquareText, RotateCcw, ChevronDown, ChevronRight } from 'lucide-react';
import type { ComponentWithDiff } from '../lib/manifestLoader';
import { impactBadge } from '../lib/impactView';
import type {
  ComponentDiffStatus,
  MorphixReview,
  StageTheme,
  StudioView,
} from '../types/morphix';

interface ComponentSidebarProps {
  open: boolean;
  view: StudioView;
  items: ComponentWithDiff[];
  selectedComponentId: string;
  selectedStoryId: string;
  stageTheme?: StageTheme;
  reviewedIds: Set<string>;
  requested: Set<string>;
  pending: Set<string>;
  review?: MorphixReview | null;
  titles?: Record<string, string>;
  onSelectComponent: (componentId: string, storyId?: string) => void;
  onShowRequests: (componentId: string) => void;
  onToggleReviewed: (componentId: string) => void;
}

type CatalogKind = 'Components' | 'Pages' | 'Flows' | 'Other';

function catalogKind(component: ComponentWithDiff['component']): CatalogKind {
  if (component.kind === 'page') return component.tags.includes('morphix:flow') ? 'Flows' : 'Pages';
  return !component.kind || component.kind === 'component' ? 'Components' : 'Other';
}

const catalogKinds: CatalogKind[] = ['Components', 'Pages', 'Flows', 'Other'];

function statusLabel(status: ComponentDiffStatus): string | null {
  switch (status) {
    case 'modified':
      return 'Modified';
    case 'added':
      return 'Added';
    case 'removed':
      return 'Removed';
    case 'unchanged':
      return null;
  }
}

function formatDiffPill(value: number): string {
  if (!Number.isFinite(value) || value === 0) return '0%';
  if (value >= 10) return `${value.toFixed(0)}%`;
  if (value >= 1) return `${value.toFixed(1)}%`;
  return `${value.toFixed(2)}%`;
}

export const ComponentSidebar: React.FC<ComponentSidebarProps> = ({
  open,
  view,
  items,
  selectedComponentId,
  selectedStoryId,
  stageTheme,
  reviewedIds, requested, pending,
  review,
  titles,
  onSelectComponent,
  onShowRequests,
  onToggleReviewed,
}) => {
  const t = useT();
  const [search, setSearch] = useState('');
  const [searchClosedKinds, setSearchClosedKinds] = useState<Set<CatalogKind>>(new Set());
  const selectedItem = items.find(item => item.component.id === selectedComponentId)?.component;
  const selectedCatalogKind = selectedItem ? catalogKind(selectedItem) : undefined;
  const [openKinds, setOpenKinds] = useState<Set<CatalogKind>>(
    () => new Set(selectedCatalogKind ? [selectedCatalogKind] : []),
  );
  const [lastSelection, setLastSelection] = useState(selectedItem?.id);
  if (lastSelection !== selectedItem?.id) {
    setLastSelection(selectedItem?.id);
    if (selectedCatalogKind && !openKinds.has(selectedCatalogKind)) {
      setOpenKinds(new Set([...openKinds, selectedCatalogKind]));
    }
  }
  useEffect(() => {
    const selected = document.getElementById(`nav-component-${selectedComponentId}`);
    const list = selected?.closest<HTMLElement>('.catalog-kind-content');
    if (!selected || !list) return;
    const itemBounds = selected.getBoundingClientRect();
    const listBounds = list.getBoundingClientRect();
    if (itemBounds.top < listBounds.top) list.scrollTop += itemBounds.top - listBounds.top;
    else if (itemBounds.bottom > listBounds.bottom) list.scrollTop += itemBounds.bottom - listBounds.bottom;
  }, [open, selectedComponentId, selectedCatalogKind, openKinds, search]);
  const changedCount = useMemo(
    () => items.filter((item) => item.status !== 'unchanged' || (item.captureIssues?.length ?? 0) > 0).length,
    [items],
  );
  const pendingCount = useMemo(
    () =>
      items.filter(
        (item) =>
          (item.status !== 'unchanged' || (item.captureIssues?.length ?? 0) > 0) &&
          !reviewedIds.has(item.component.id),
      ).length,
    [items, reviewedIds],
  );
  const [filterMode, setFilterMode] = useState<'changed' | 'pending' | 'all'>(
    changedCount > 0 ? 'changed' : 'all',
  );

  const effectiveFilter =
    view === 'compare' && changedCount > 0 ? filterMode : 'all';

  const visibleItems = useMemo(() => {
    const q = search.trim().toLowerCase();
    return items.filter((item) => {
      const hasCaptureIssues = (item.captureIssues?.length ?? 0) > 0;
      if (effectiveFilter === 'changed' && item.status === 'unchanged' && !hasCaptureIssues) {
        return false;
      }
      if (
        effectiveFilter === 'pending' &&
        (item.status === 'unchanged' && !hasCaptureIssues || reviewedIds.has(item.component.id))
      ) {
        return false;
      }
      if (!q) return true;
      const c = item.component;
      return (
        c.title.toLowerCase().includes(q) ||
        c.id.toLowerCase().includes(q) ||
        c.category.toLowerCase().includes(q) ||
        c.tags.some((t) => t.toLowerCase().includes(q))
      );
    });
  }, [items, effectiveFilter, reviewedIds, search]);

  const grouped = useMemo(() => catalogKinds.flatMap(kind => {
    const matching = visibleItems.filter(item => catalogKind(item.component) === kind);
    if (!matching.length) return [];
    const categories = new Map<string, ComponentWithDiff[]>();
    for (const item of matching) {
      const category = item.component.category || 'General';
      if (!categories.has(category)) categories.set(category, []);
      categories.get(category)!.push(item);
    }
    return [{ kind, count: matching.length, categories: Array.from(categories.entries()).sort(([a], [b]) => a.localeCompare(b)) }];
  }), [visibleItems]);

  if (!open) return null;

  return (
    <aside className="sidebar" aria-label={t('Catalog')}>
      <div className="sidebar-header">
        <div className="search-box">
          <Search size={14} className="search-icon" />
          <input
            id="sidebar-search"
            type="search"
            className="search-input"
            placeholder={t('Search catalog')}
            aria-label={t('Search catalog')}
            value={search}
            onChange={(e) => {
              setSearch(e.target.value);
              setSearchClosedKinds(new Set());
            }}
            onKeyDown={(e) => {
              if (e.key === 'Escape') (e.target as HTMLInputElement).blur();
            }}
          />
          <kbd className="kbd search-kbd">/</kbd>
        </div>

        {view === 'compare' && changedCount > 0 && (
          <div className="filter-pills">
            <button
              id="filter-changed-btn"
              type="button"
              className={`filter-pill ${filterMode === 'changed' ? 'active' : ''}`}
              onClick={() => setFilterMode('changed')}
            >
              {t('Changed')} {changedCount}
            </button>
            <button
              id="filter-pending-btn"
              type="button"
              className={`filter-pill ${filterMode === 'pending' ? 'active' : ''}`}
              onClick={() => setFilterMode('pending')}
            >
              {t('To review')} {pendingCount}
            </button>
            <button
              id="filter-all-btn"
              type="button"
              className={`filter-pill ${filterMode === 'all' ? 'active' : ''}`}
              onClick={() => setFilterMode('all')}
            >
              {t('All')} {items.length}
            </button>
          </div>
        )}
      </div>

      <div className="sidebar-list">
        {grouped.length === 0 ? (
          <div
            style={{
              padding: '24px 12px',
              fontSize: 12,
              color: 'var(--text-muted)',
              textAlign: 'center',
            }}
          >
            {t('No catalog items match.')}
          </div>
        ) : (
          grouped.map(({ kind, count, categories }) => {
            const searching = search.trim().length > 0;
            const expanded = searching ? !searchClosedKinds.has(kind) : openKinds.has(kind);
            return (
            <section key={kind} className="catalog-kind" aria-label={t(kind)}>
              <button type="button" className="catalog-kind-toggle" aria-expanded={expanded}
                onClick={() => {
                  const update = searching ? setSearchClosedKinds : setOpenKinds;
                  update(current => {
                    const next = new Set(current);
                    if (next.has(kind)) next.delete(kind); else next.add(kind);
                    return next;
                  });
                }}>
                {expanded ? <ChevronDown size={15} aria-hidden="true" /> : <ChevronRight size={15} aria-hidden="true" />}
                <span>{t(kind)}</span><span className="catalog-kind-count">{count}</span>
              </button>
              {expanded && <div className="catalog-kind-content" tabIndex={0}>
              {categories.map(([category, groupItems]) => (
            <div key={category}>
              {category !== kind && <div className="category-label">{t(category)}</div>}
              {groupItems.map(({ component, status, visualDiff, captureIssues }) => {
                const isSelected = component.id === selectedComponentId;
                const isReviewed = reviewedIds.has(component.id);
                const hasRequest = requested.has(component.id);
                const awaiting = pending.has(component.id);
                const reviewLabel = hasRequest ? t('Changes requested') : awaiting ? t('Awaiting re-review') :
                  isReviewed ? t('No changes needed') : t('Not reviewed');
                const ReviewIcon = hasRequest ? MessageSquareText : awaiting ? RotateCcw : Check;
                const fuzzCount = review?.components?.[component.id]?.fuzz?.findings ?? 0;
                const impact = impactBadge(review?.components?.[component.id]?.impact, titles);
                const badgeText = view === 'compare' ? statusLabel(status) : null;
                const hasCaptureIssues = view === 'compare' && (captureIssues?.length ?? 0) > 0;
                const primaryCompDiffPct =
                  visualDiff?.maxContentDiffPercent ?? visualDiff?.maxDiffPercent ?? 0;
                const viewportCompDiffPct = visualDiff?.maxDiffPercent ?? 0;
                const hasVisualChanged =
                  view === 'compare' &&
                  visualDiff?.status === 'changed' &&
                  primaryCompDiffPct > 0;
                const showUnchangedZero =
                  view === 'compare' &&
                  !hasCaptureIssues &&
                  !hasVisualChanged &&
                  status === 'unchanged' &&
                  visualDiff?.status === 'unchanged';
                const isCodeOnlyModified =
                  view === 'compare' &&
                  !hasCaptureIssues &&
                  !hasVisualChanged &&
                  status === 'modified' &&
                  visualDiff?.status === 'unchanged';

                return (
                  <div key={component.id} className="component-group">
                    <div
                      className={`component-row ${isSelected ? (!isFlow(component) && component.stories.length > 0 ? 'expanded' : 'active') : ''}`}
                    >
                      {view === 'compare' && (
                        <button
                          id={`review-check-${component.id}`}
                          type="button"
                          className={`review-checkbox ${hasRequest ? 'requested' : awaiting ? 'pending' : isReviewed ? 'checked' : ''}`}
                          title={reviewLabel}
                          aria-haspopup={hasRequest ? 'dialog' : undefined}
                          aria-label={`${component.title} · ${reviewLabel}`}
                          aria-pressed={hasRequest ? undefined : isReviewed}
                          onClick={() => hasRequest ? onShowRequests(component.id) : onToggleReviewed(component.id)}
                        >
                          <ReviewIcon size={hasRequest || awaiting ? 15 : 11} strokeWidth={hasRequest || awaiting ? 1.75 : 2.5} />
                        </button>
                      )}

                      <button
                        id={`nav-component-${component.id}`}
                        type="button"
                        className="component-select-btn"
                        onClick={() =>
                          onSelectComponent(
                            component.id,
                            component.stories[0]?.id,
                          )
                        }
                      >
                        <span className="component-name-wrap">
                          <span className="component-name">
                            {component.title}
                          </span>
                          <span className="component-id-sub">
                            {component.id}
                          </span>
                          {Number.isSafeInteger(fuzzCount) && fuzzCount > 0 && (
                            <span className="impact-badge component-impact-sub tone-neutral">
                              {t('Visual limits: {count}', { count: fuzzCount })}
                            </span>
                          )}
                          {impact && (
                            <span
                              className={`impact-badge component-impact-sub tone-${impact.tone}`}
                              title={impact.hint}
                            >
                              {t(impact.label, impact.params)}
                            </span>
                          )}
                        </span>

                        {hasCaptureIssues ? (
                          <span className="capture-issue-badge" title={t('Capture issue detected')}>
                            {t('Capture issue')}
                          </span>
                        ) : hasVisualChanged ? (
                          <span
                            id={`diff-pct-${component.id}`}
                            className="diff-pct-pill changed"
                            title={
                              visualDiff.maxContentDiffPercent !== undefined
                                ? t('Changed: component {c}% · screen {s}%', { c: visualDiff.maxContentDiffPercent.toFixed(1), s: viewportCompDiffPct.toFixed(2) })
                                : t('Changed: up to {p}%', { p: viewportCompDiffPct.toFixed(2) })
                            }
                          >
                            <span className="diff-pct-dot" />
                            {formatDiffPill(primaryCompDiffPct)}
                          </span>
                        ) : status === 'added' || status === 'removed' ? (
                          badgeText && (
                            <span className={`status-badge ${status}`}>
                              {t(badgeText)}
                            </span>
                          )
                        ) : showUnchangedZero ? (
                          <span
                            id={`diff-pct-${component.id}`}
                            className="diff-pct-pill unchanged"
                            title={t('No visual change (0.00%)')}
                          >
                            0%
                          </span>
                        ) : isCodeOnlyModified ? (
                          <span
                            id={`diff-pct-${component.id}`}
                            className="diff-pct-pill unchanged"
                            title={t('Code changed · no visual difference (0.00%)')}
                          >
                            0%
                          </span>
                        ) : (
                          badgeText && (
                            <span className={`status-badge ${status}`}>
                              {t(badgeText)}
                            </span>
                          )
                        )}
                      </button>
                    </div>

                    {isSelected && !isFlow(component) && component.stories.length > 0 && (
                      <div className="story-sublist">
                        {component.stories.map((story) => {
                          const activeStory =
                            story.id === selectedStoryId ||
                            (!selectedStoryId &&
                              story.id === component.stories[0]?.id);
                          const storyDiff =
                            view === 'compare'
                              ? visualDiff?.stories[story.id]
                              : undefined;
                          const storyHasCaptureIssue = view === 'compare' && (captureIssues ?? []).some(
                            (issue) => issue.storyId === story.id,
                          );
                          const storyVariant = stageTheme
                            ? storyDiff?.variants?.[stageTheme]
                            : undefined;
                          const storyPrimaryPct =
                            storyVariant?.contentDiffPercent ??
                            storyVariant?.diffPercent ??
                            storyDiff?.contentDiffPercent ??
                            storyDiff?.diffPercent ??
                            0;
                          const storyStatus =
                            storyVariant?.status ?? storyDiff?.status;
                          const storyChanged =
                            storyStatus === 'changed' &&
                            storyPrimaryPct > 0;
                          const tooltipContentPct =
                            storyVariant?.contentDiffPercent ??
                            storyDiff?.contentDiffPercent;
                          const tooltipScreenPct =
                            storyVariant?.diffPercent ??
                            storyDiff?.diffPercent ??
                            0;
                          return (
                            <button
                              key={story.id}
                              id={`nav-story-${component.id}-${story.id}`}
                              type="button"
                              className={`story-item ${activeStory ? 'active' : ''}`}
                              onClick={() =>
                                onSelectComponent(component.id, story.id)
                              }
                            >
                              {storyChanged && (
                                <span
                                  className="story-diff-dot"
                                  aria-hidden="true"
                                />
                              )}
                              {storyHasCaptureIssue && (
                                <span className="capture-issue-dot" title={t('Capture issue detected')} aria-label={t('Capture issue')} />
                              )}
                              <span style={{ flex: 1, textAlign: 'left' }}>
                                {story.kind === 'playground' ? t('Customize') : story.name}
                              </span>
                              {storyChanged && storyDiff && (
                                <span
                                  className="story-diff-chip-pct"
                                  title={
                                    tooltipContentPct !== undefined
                                      ? t('Component {c}% · screen {s}%', { c: tooltipContentPct.toFixed(1), s: tooltipScreenPct.toFixed(2) })
                                      : t('{p}% of screen', { p: tooltipScreenPct.toFixed(2) })
                                  }
                                >
                                  {formatDiffPill(storyPrimaryPct)}
                                </span>
                              )}
                            </button>
                          );
                        })}
                        {component.stories.length > 1 && (
                          <button
                            id={`nav-story-${component.id}-__all__`}
                            type="button"
                            className={`story-item ${selectedStoryId === '__all__' ? 'active' : ''}`}
                            onClick={() =>
                              onSelectComponent(component.id, '__all__')
                            }
                          >
                            <span>{t('All ({count})', { count: component.stories.length })}</span>
                          </button>
                        )}
                      </div>
                    )}
                  </div>
                );
              })}
            </div>
              ))}
              </div>}
            </section>
          ); })
        )}
      </div>

      <div className="sidebar-footer">
        <span>{t('Navigate')}</span>
        <span>
          <kbd className="kbd">J</kbd> / <kbd className="kbd">K</kbd>
        </span>
      </div>
    </aside>
  );
};
