import React, { useMemo, useState } from 'react';
import { Search } from 'lucide-react';
import { useT } from '../../lib/i18n';
import {
  exportJson,
  exportPrListCsv,
  exportPrListMarkdown,
} from '../../lib/impactExport';
import type {
  ImpactPrIndexEntry,
  ImpactPrState,
  ImpactRiskLevel,
} from '../../types/morphix';
import {
  formatRelativeDate,
  prStateTone,
  riskLabelKey,
  riskTone,
} from '../../lib/impactFormat';
import { ExportReportMenu } from './ExportReportMenu';

interface ImpactPrListProps {
  title: string;
  prs: ImpactPrIndexEntry[];
  retentionDays: number;
  onSelectPr: (prNumber: string) => void;
  onNotify: (message: string) => void;
}

export const ImpactPrList: React.FC<ImpactPrListProps> = ({
  title,
  prs,
  retentionDays,
  onSelectPr,
  onNotify,
}) => {
  const t = useT();
  const [query, setQuery] = useState('');
  const [stateFilter, setStateFilter] = useState<'all' | ImpactPrState>('open');
  const [riskFilter, setRiskFilter] = useState<'all' | ImpactRiskLevel>('all');

  const filtered = useMemo(() => {
    const q = query.trim().toLowerCase();
    return prs.filter((pr) => {
      if (stateFilter !== 'all' && pr.state !== stateFilter) return false;
      if (riskFilter !== 'all' && pr.risk !== riskFilter) return false;
      if (!q) return true;
      return (
        pr.number.toLowerCase().includes(q) ||
        pr.branch.toLowerCase().includes(q) ||
        pr.title.toLowerCase().includes(q) ||
        pr.author.toLowerCase().includes(q)
      );
    });
  }, [prs, query, stateFilter, riskFilter]);

  const hasFilters =
    query.trim().length > 0 || stateFilter !== 'open' || riskFilter !== 'all';

  return (
    <div className="impact-container">
      <div className="impact-page-head">
        <div className="impact-page-title-wrap">
          <h2 className="impact-page-title">{t('Pull requests')}</h2>
          <p className="impact-page-sub">
            {t('{n} PRs published by pipeline', { n: prs.length })}
          </p>
        </div>
        <div className="impact-page-actions">
          <ExportReportMenu
            filenameBase="morphix-prs-report"
            getMarkdown={() =>
              exportPrListMarkdown(filtered, {
                title,
                filterSummary: `${stateFilter} · ${riskFilter}`,
              })
            }
            getJson={() => exportJson(filtered)}
            getCsv={() => exportPrListCsv(filtered)}
            onNotify={onNotify}
          />
        </div>
      </div>

      <div className="impact-toolbar">
        <div className="impact-search-wrap">
          <Search size={13} />
          <input
            type="search"
            className="impact-search-input"
            placeholder={t('Search PR, branch or author…')}
            value={query}
            onChange={(e) => setQuery(e.target.value)}
          />
        </div>

        <div className="impact-chip-group" role="group">
          {(
            [
              ['open', 'Open'],
              ['merged', 'Merged'],
              ['closed', 'Closed'],
              ['all', 'All states'],
            ] as const
          ).map(([id, label]) => (
            <button
              key={id}
              type="button"
              className="impact-chip"
              aria-pressed={stateFilter === id}
              onClick={() => setStateFilter(id)}
            >
              {t(label)}
            </button>
          ))}
        </div>

        <div className="impact-chip-group" role="group">
          {(
            [
              ['all', 'All risks'],
              ['high', 'High'],
              ['medium', 'Medium'],
              ['low', 'Low'],
            ] as const
          ).map(([id, label]) => (
            <button
              key={id}
              type="button"
              className="impact-chip"
              aria-pressed={riskFilter === id}
              onClick={() => setRiskFilter(id)}
            >
              {t(label)}
            </button>
          ))}
        </div>

        {hasFilters && (
          <button
            type="button"
            className="text-btn"
            onClick={() => {
              setQuery('');
              setStateFilter('open');
              setRiskFilter('all');
            }}
          >
            {t('Clear filters')}
          </button>
        )}

        <span className="impact-count-label">
          {t('{shown} of {total}', { shown: filtered.length, total: prs.length })}
        </span>
      </div>

      <div className="impact-card">
        {prs.length === 0 ? (
          <div className="impact-empty">
            <p>{t('No pull requests recorded yet.')}</p>
          </div>
        ) : filtered.length === 0 ? (
          <div className="impact-empty">
            <p>{t('No pull requests match these filters.')}</p>
          </div>
        ) : (
          <div className="impact-table-wrap">
            <table className="impact-table">
              <thead>
                <tr>
                  <th>{t('PR')}</th>
                  <th>{t('Branch & Title')}</th>
                  <th>{t('Author')}</th>
                  <th>{t('Risk')}</th>
                  <th>{t('Changed')}</th>
                  <th>{t('Impacted')}</th>
                  <th>{t('Visual')}</th>
                  <th>{t('Updated')}</th>
                </tr>
              </thead>
              <tbody>
                {filtered.map((pr) => (
                  <tr
                    key={pr.number}
                    className="clickable"
                    onClick={() => onSelectPr(pr.number)}
                  >
                    <td className="impact-cell-num">
                      <span className={`ic-pill ${prStateTone(pr.state)}`}>
                        #{pr.number}
                      </span>
                    </td>
                    <td>
                      <div className="impact-cell-title">
                        <span className="impact-cell-primary">
                          {pr.title || pr.branch}
                        </span>
                        <span className="impact-cell-sub">{pr.branch}</span>
                      </div>
                    </td>
                    <td className="impact-cell-muted">{pr.author || '—'}</td>
                    <td>
                      <span className={`ic-pill ${riskTone(pr.risk)}`}>
                        <span className="ic-pill-dot" />
                        {t(riskLabelKey(pr.risk))}
                      </span>
                    </td>
                    <td className="impact-cell-num">{pr.changedCount}</td>
                    <td className="impact-cell-num">{pr.impactedCount}</td>
                    <td>
                      {pr.visuallyChanged > 0 ? (
                        <span className="ic-pill diff">
                          {pr.visuallyChanged}
                        </span>
                      ) : (
                        <span className="impact-cell-muted impact-mono">0</span>
                      )}
                    </td>
                    <td className="impact-cell-num impact-cell-muted">
                      {formatRelativeDate(pr.updatedAt)}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>

      <p className="impact-footnote">
        {t('Published by the PR pipeline · merged PRs stay {days} days', {
          days: retentionDays,
        })}
      </p>
    </div>
  );
};
