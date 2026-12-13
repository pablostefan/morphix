import React, { useMemo, useState } from 'react';
import { ArrowRight, Network, Search } from 'lucide-react';
import { useT } from '../../lib/i18n';
import {
  exportInventoryCsv,
  exportInventoryMarkdown,
  exportJson,
} from '../../lib/impactExport';
import type { ImpactInventory } from '../../types/morphix';
import { ExportReportMenu } from './ExportReportMenu';

type OverviewQuickFilter =
  | 'all'
  | 'components'
  | 'pages'
  | 'missing_docs'
  | 'missing_preview';

interface ImpactOverviewProps {
  inventory: ImpactInventory;
  onOpenGraph: (componentId?: string, symbol?: string) => void;
  onNotify: (message: string) => void;
}

export const ImpactOverview: React.FC<ImpactOverviewProps> = ({
  inventory,
  onOpenGraph,
  onNotify,
}) => {
  const t = useT();
  const [query, setQuery] = useState('');
  const [quickFilter, setQuickFilter] = useState<OverviewQuickFilter>('all');
  const [category, setCategory] = useState('all');

  const categories = useMemo(() => {
    const set = new Set<string>();
    for (const item of inventory.items) {
      if (item.category) set.add(item.category);
    }
    return Array.from(set).sort((a, b) => a.localeCompare(b));
  }, [inventory.items]);

  const stats = useMemo(() => {
    const total = inventory.items.length;
    const documented = inventory.items.filter((i) => i.documented).length;
    const withoutPreview = inventory.items.filter((i) => !i.hasPreview).length;
    const usedTokens = inventory.tokens.filter((tk) => tk.dependentsCount > 0).length;
    return {
      docPercent: total > 0 ? Math.round((documented / total) * 100) : 0,
      withoutPreview,
      usedTokens,
    };
  }, [inventory]);

  const filtered = useMemo(() => {
    const q = query.trim().toLowerCase();
    return inventory.items.filter((item) => {
      if (quickFilter === 'components' && item.kind === 'page') return false;
      if (quickFilter === 'pages' && item.kind !== 'page') return false;
      if (quickFilter === 'missing_docs' && item.documented) return false;
      if (quickFilter === 'missing_preview' && item.hasPreview) return false;
      if (category !== 'all' && item.category !== category) return false;
      if (!q) return true;
      return (
        item.title.toLowerCase().includes(q) ||
        item.id.toLowerCase().includes(q) ||
        item.package.toLowerCase().includes(q) ||
        item.category.toLowerCase().includes(q)
      );
    });
  }, [inventory.items, query, quickFilter, category]);

  return (
    <div className="impact-container">
      <div className="impact-page-head">
        <div className="impact-page-title-wrap">
          <h2 className="impact-page-title">{t('Overview')}</h2>
          <p className="impact-page-sub">
            <span>{t('Published snapshot inventory')}</span>
            {inventory.branch && (
              <span className="impact-mono">
                · {inventory.branch}
                {inventory.sha ? ` · ${inventory.sha.slice(0, 7)}` : ''}
              </span>
            )}
          </p>
        </div>
        <div className="impact-page-actions">
          <button
            type="button"
            className="action-btn"
            onClick={() => onOpenGraph()}
          >
            <Network size={13} />
            <span>{t('Open graph')}</span>
          </button>
          <ExportReportMenu
            filenameBase={`morphix-inventory-${inventory.sha.slice(0, 7) || 'latest'}`}
            getMarkdown={() => exportInventoryMarkdown(inventory)}
            getJson={() => exportJson(inventory)}
            getCsv={() => exportInventoryCsv(inventory)}
            onNotify={onNotify}
          />
        </div>
      </div>

      <div className="impact-kpi-grid">
        <div className="impact-kpi-card">
          <span className="impact-kpi-label">{t('Components')}</span>
          <strong className="impact-kpi-value">{inventory.counts.components}</strong>
          <span className="impact-kpi-hint">
            {t('{n}% documented', { n: stats.docPercent })}
          </span>
        </div>
        <div className="impact-kpi-card">
          <span className="impact-kpi-label">{t('Tokens')}</span>
          <strong className="impact-kpi-value">{inventory.counts.tokens}</strong>
          <span className="impact-kpi-hint">
            {t('{n} used in graph', { n: stats.usedTokens })}
          </span>
        </div>
        <div className="impact-kpi-card">
          <span className="impact-kpi-label">{t('Pages')}</span>
          <strong className="impact-kpi-value">{inventory.counts.pages}</strong>
          <span className="impact-kpi-hint">
            {t('{n} without preview', { n: stats.withoutPreview })}
          </span>
        </div>
        <div className="impact-kpi-card">
          <span className="impact-kpi-label">{t('Consumers')}</span>
          <strong className="impact-kpi-value">{inventory.counts.consumers}</strong>
          <span className="impact-kpi-hint">{t('Available with G3')}</span>
        </div>
      </div>

      <div className="impact-card">
        <div className="impact-card-head">
          <h3 className="impact-card-title">
            {t('Catalog items')}
            <span className="impact-count-label">
              {t('{shown} of {total}', {
                shown: filtered.length,
                total: inventory.items.length,
              })}
            </span>
          </h3>
          <div className="impact-toolbar">
            <div className="impact-search-wrap">
              <Search size={13} />
              <input
                type="search"
                className="impact-search-input"
                placeholder={t('Search components…')}
                value={query}
                onChange={(e) => setQuery(e.target.value)}
              />
            </div>
            <div className="impact-chip-group" role="group">
              {(
                [
                  ['all', 'All types'],
                  ['components', 'Components only'],
                  ['pages', 'Pages only'],
                  ['missing_docs', 'Missing docs'],
                  ['missing_preview', 'Missing preview'],
                ] as const
              ).map(([id, label]) => (
                <button
                  key={id}
                  type="button"
                  className="impact-chip"
                  aria-pressed={quickFilter === id}
                  onClick={() => setQuickFilter(id)}
                >
                  {t(label)}
                </button>
              ))}
            </div>
            {categories.length > 0 && (
              <select
                className="impact-select"
                aria-label={t('All categories')}
                value={category}
                onChange={(e) => setCategory(e.target.value)}
              >
                <option value="all">{t('All categories')}</option>
                {categories.map((cat) => (
                  <option key={cat} value={cat}>
                    {cat}
                  </option>
                ))}
              </select>
            )}
          </div>
        </div>

        {filtered.length === 0 ? (
          <div className="impact-empty">
            <p>{t('No items match these filters.')}</p>
          </div>
        ) : (
          <div className="impact-table-wrap">
            <table className="impact-table">
              <thead>
                <tr>
                  <th>{t('Component')}</th>
                  <th>{t('Package')}</th>
                  <th>{t('Type')}</th>
                  <th>{t('Documentation')}</th>
                  <th>{t('Preview')}</th>
                  <th>{t('Dependents')}</th>
                  <th>{t('Action')}</th>
                </tr>
              </thead>
              <tbody>
                {filtered.map((item) => (
                  <tr key={item.id}>
                    <td>
                      <div className="impact-cell-title">
                        <span className="impact-cell-primary">{item.title}</span>
                        <span className="impact-cell-sub">{item.category || item.id}</span>
                      </div>
                    </td>
                    <td className="impact-cell-num impact-cell-muted">
                      {item.package || '—'}
                    </td>
                    <td>
                      <span
                        className={`ic-pill ${item.kind === 'page' ? 'info' : 'neutral'}`}
                      >
                        {item.kind === 'page' ? t('Pages') : t('Component')}
                      </span>
                    </td>
                    <td>
                      <span
                        className={`ic-pill ${item.documented ? 'success' : 'muted'}`}
                      >
                        <span className="ic-pill-dot" />
                        {item.documented ? t('Identified') : t('Not identified')}
                      </span>
                    </td>
                    <td>
                      <span
                        className={`ic-pill ${item.hasPreview ? 'success' : 'muted'}`}
                      >
                        <span className="ic-pill-dot" />
                        {item.hasPreview ? t('Available') : t('No preview')}
                      </span>
                    </td>
                    <td className="impact-cell-num">{item.dependentsCount}</td>
                    <td>
                      <button
                        type="button"
                        className="impact-link-btn"
                        onClick={() => onOpenGraph(item.id, item.graphNodeId)}
                      >
                        <span>{t('Explore impact')}</span>
                        <ArrowRight size={13} />
                      </button>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>
    </div>
  );
};
