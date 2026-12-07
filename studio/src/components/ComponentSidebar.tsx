import React, { useMemo, useState } from 'react';
import { Check, Search } from 'lucide-react';
import type { ComponentWithDiff } from '../lib/manifestLoader';
import type { ComponentDiffStatus, StudioView } from '../types/morphix';

interface ComponentSidebarProps {
  open: boolean;
  view: StudioView;
  items: ComponentWithDiff[];
  selectedComponentId: string;
  selectedStoryId: string;
  reviewedIds: Set<string>;
  onSelectComponent: (componentId: string, storyId?: string) => void;
  onToggleReviewed: (componentId: string) => void;
}

function statusLabel(status: ComponentDiffStatus): string | null {
  switch (status) {
    case 'modified':
      return 'Alterado';
    case 'added':
      return 'Novo';
    case 'removed':
      return 'Removido';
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
  reviewedIds,
  onSelectComponent,
  onToggleReviewed,
}) => {
  const [search, setSearch] = useState('');
  const changedCount = useMemo(
    () => items.filter((item) => item.status !== 'unchanged').length,
    [items],
  );
  const [filterMode, setFilterMode] = useState<'changed' | 'all'>(
    changedCount > 0 ? 'changed' : 'all',
  );

  const effectiveFilter =
    view === 'compare' && changedCount > 0 ? filterMode : 'all';

  const visibleItems = useMemo(() => {
    const q = search.trim().toLowerCase();
    return items.filter((item) => {
      if (effectiveFilter === 'changed' && item.status === 'unchanged') {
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
  }, [items, effectiveFilter, search]);

  const grouped = useMemo(() => {
    const map = new Map<string, ComponentWithDiff[]>();
    for (const item of visibleItems) {
      const cat = item.component.category || 'General';
      const arr = map.get(cat) ?? [];
      arr.push(item);
      map.set(cat, arr);
    }
    return Array.from(map.entries()).sort(([a], [b]) => a.localeCompare(b));
  }, [visibleItems]);

  if (!open) return null;

  return (
    <aside className="sidebar" aria-label="Lista de componentes">
      <div className="sidebar-header">
        <div className="search-box">
          <Search size={14} className="search-icon" />
          <input
            id="sidebar-search"
            type="search"
            className="search-input"
            placeholder="Buscar componente..."
            value={search}
            onChange={(e) => setSearch(e.target.value)}
          />
        </div>

        {view === 'compare' && changedCount > 0 && (
          <div className="filter-pills">
            <button
              id="filter-changed-btn"
              type="button"
              className={`filter-pill ${filterMode === 'changed' ? 'active' : ''}`}
              onClick={() => setFilterMode('changed')}
            >
              Alterados ({changedCount})
            </button>
            <button
              id="filter-all-btn"
              type="button"
              className={`filter-pill ${filterMode === 'all' ? 'active' : ''}`}
              onClick={() => setFilterMode('all')}
            >
              Todos ({items.length})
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
            Nenhum componente encontrado.
          </div>
        ) : (
          grouped.map(([category, groupItems]) => (
            <div key={category}>
              <div className="category-label">{category}</div>
              {groupItems.map(({ component, status, visualDiff }) => {
                const isSelected = component.id === selectedComponentId;
                const isReviewed = reviewedIds.has(component.id);
                const badgeText = view === 'compare' ? statusLabel(status) : null;
                const hasVisualChanged =
                  view === 'compare' &&
                  visualDiff?.status === 'changed' &&
                  visualDiff.maxDiffPercent > 0;
                const showUnchangedZero =
                  view === 'compare' &&
                  !hasVisualChanged &&
                  status === 'unchanged' &&
                  visualDiff?.status === 'unchanged';

                return (
                  <div key={component.id} className="component-group">
                    <div
                      className={`component-row ${isSelected ? 'active' : ''}`}
                    >
                      {view === 'compare' && (
                        <button
                          id={`review-check-${component.id}`}
                          type="button"
                          className={`review-checkbox ${isReviewed ? 'checked' : ''}`}
                          aria-label={`Marcar ${component.title} como revisado`}
                          aria-pressed={isReviewed}
                          onClick={() => onToggleReviewed(component.id)}
                        >
                          <Check size={11} strokeWidth={3} />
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
                        </span>

                        {hasVisualChanged ? (
                          <span
                            id={`diff-pct-${component.id}`}
                            className="diff-pct-pill changed"
                            title={`Alterado — diferença visual máxima: ${visualDiff.maxDiffPercent.toFixed(2)}%`}
                          >
                            <span className="diff-pct-dot" />
                            {formatDiffPill(visualDiff.maxDiffPercent)}
                          </span>
                        ) : status === 'added' || status === 'removed' ? (
                          badgeText && (
                            <span className={`status-badge ${status}`}>
                              {badgeText}
                            </span>
                          )
                        ) : showUnchangedZero ? (
                          <span
                            id={`diff-pct-${component.id}`}
                            className="diff-pct-pill unchanged"
                            title="Sem alteração visual (0.00%)"
                          >
                            0%
                          </span>
                        ) : (
                          badgeText && (
                            <span className={`status-badge ${status}`}>
                              {badgeText}
                            </span>
                          )
                        )}
                      </button>
                    </div>

                    {isSelected && component.stories.length > 0 && (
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
                          const storyChanged =
                            storyDiff?.status === 'changed' &&
                            storyDiff.diffPercent > 0;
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
                              <span
                                className={
                                  storyChanged ? 'story-diff-dot' : undefined
                                }
                              >
                                •
                              </span>
                              <span style={{ flex: 1, textAlign: 'left' }}>
                                {story.name}
                              </span>
                              {storyChanged && (
                                <span className="story-diff-chip-pct">
                                  {formatDiffPill(storyDiff.diffPercent)}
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
                            <span>•</span>
                            <span>Todas ({component.stories.length})</span>
                          </button>
                        )}
                      </div>
                    )}
                  </div>
                );
              })}
            </div>
          ))
        )}
      </div>

      <div className="sidebar-footer">
        <span>Navegar componentes</span>
        <span>
          <kbd className="kbd">J</kbd> / <kbd className="kbd">K</kbd>
        </span>
      </div>
    </aside>
  );
};
