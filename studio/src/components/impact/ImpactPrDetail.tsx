import React, { useMemo, useState } from 'react';
import {
  ArrowLeft,
  ArrowRight,
  ExternalLink,
  GitCompareArrows,
  Search,
} from 'lucide-react';
import { useT } from '../../lib/i18n';
import {
  exportJson,
  exportPrDetailCsv,
  exportPrDetailMarkdown,
} from '../../lib/impactExport';
import type { ImpactPrDetail as ImpactPrDetailType } from '../../types/morphix';
import { ExportReportMenu } from './ExportReportMenu';
import { formatRelativeDate, riskLabelKey, riskTone } from '../../lib/impactFormat';

const REASON_LABELS: Record<string, string> = {
  global_change: 'Global theme/token change',
  removed_components: 'Component removed',
  impacted_high_threshold: 'High impacted count',
  unexpected_visual: 'Visual change without graph edge',
  blocking_a11y: 'Blocking accessibility findings',
  blocking_fuzz: 'Blocking knob fuzz findings',
  impacted_medium_threshold: 'Medium impacted count',
  changed_components: 'Components modified',
  tokens_changed: 'Tokens changed',
  visual_changes: 'Visual changes detected',
};

interface ImpactPrDetailProps {
  pr: ImpactPrDetailType;
  onBack: () => void;
  onOpenCompare: (pr: ImpactPrDetailType, componentId?: string) => void;
  onOpenGraph: (componentId?: string, symbol?: string) => void;
  onNotify: (message: string) => void;
}

function visualPillClass(status?: string): string {
  if (status === 'changed') return 'diff';
  if (status === 'unexpected') return 'danger';
  if (status === 'same' || status === 'unchanged') return 'neutral';
  return 'muted';
}

export const ImpactPrDetail: React.FC<ImpactPrDetailProps> = ({
  pr,
  onBack,
  onOpenCompare,
  onOpenGraph,
  onNotify,
}) => {
  const t = useT();
  const [selectedCause, setSelectedCause] = useState<string | null>(
    pr.changedComponents[0]?.id ?? null,
  );
  const [depQuery, setDepQuery] = useState('');
  const [depDepth, setDepDepth] = useState<number | 'all'>('all');

  const selectedComp = pr.changedComponents.find((c) => c.id === selectedCause);

  const filteredDependents = useMemo(() => {
    const q = depQuery.trim().toLowerCase();
    return pr.impacted.filter((dep) => {
      if (selectedCause && !dep.via.includes(selectedCause)) return false;
      if (depDepth !== 'all' && dep.depth !== depDepth) return false;
      if (!q) return true;
      return (
        dep.title.toLowerCase().includes(q) ||
        dep.id.toLowerCase().includes(q) ||
        dep.chain.join(' ').toLowerCase().includes(q)
      );
    });
  }, [pr.impacted, selectedCause, depDepth, depQuery]);

  const safePrUrl = /^https:\/\/[^\s"'<>]+$/.test(pr.prUrl) ? pr.prUrl : null;

  return (
    <div className="impact-container">
      <div className="impact-page-head">
        <div className="impact-page-title-wrap">
          <h2 className="impact-page-title">
            <span className="impact-mono">PR #{pr.number}</span>
            {pr.title && <span>{pr.title}</span>}
          </h2>
          <p className="impact-page-sub impact-mono">
            <span>
              {pr.branch} → {pr.baseBranch}
            </span>
            {pr.author && <span>· {pr.author}</span>}
            {pr.sha && <span>· {pr.sha.slice(0, 7)}</span>}
            <span>· {formatRelativeDate(pr.updatedAt)}</span>
          </p>
          <div className="impact-reasons">
            <span className={`ic-pill ${riskTone(pr.risk.level)}`}>
              <span className="ic-pill-dot" />
              {t('Risk {level}', { level: t(riskLabelKey(pr.risk.level)) })}
            </span>
            {pr.risk.reasons.map((code) => (
              <span key={code} className="ic-pill neutral">
                {t(REASON_LABELS[code] ?? code)}
              </span>
            ))}
          </div>
        </div>

        <div className="impact-page-actions">
          <button type="button" className="action-btn" onClick={onBack}>
            <ArrowLeft size={13} />
            <span>{t('Back to PRs')}</span>
          </button>
          {pr.previewAvailable && (
            <button
              type="button"
              className="action-btn primary"
              onClick={() => onOpenCompare(pr, selectedCause ?? undefined)}
            >
              <GitCompareArrows size={13} />
              <span>{t('Compare in Studio')}</span>
            </button>
          )}
          {safePrUrl && (
            <a
              className="action-btn"
              href={safePrUrl}
              target="_blank"
              rel="noreferrer"
            >
              <ExternalLink size={13} />
              <span>{t('Open on GitHub')}</span>
            </a>
          )}
          <ExportReportMenu
            filenameBase={`morphix-pr-${pr.number}`}
            getMarkdown={() => exportPrDetailMarkdown(pr)}
            getJson={() => exportJson(pr)}
            getCsv={() => exportPrDetailCsv(pr)}
            onNotify={onNotify}
          />
        </div>
      </div>

      <div className="impact-kpi-grid">
        <div className="impact-kpi-card">
          <span className="impact-kpi-label">{t('Changed components')}</span>
          <strong className="impact-kpi-value">
            {pr.summary.changedComponents}
          </strong>
        </div>
        <div className="impact-kpi-card">
          <span className="impact-kpi-label">{t('Internal impacted')}</span>
          <strong className="impact-kpi-value">
            {pr.summary.internalImpacted}
          </strong>
        </div>
        <div className="impact-kpi-card">
          <span className="impact-kpi-label">{t('Pages impacted')}</span>
          <strong className="impact-kpi-value">{pr.summary.pagesImpacted}</strong>
        </div>
        <div className="impact-kpi-card">
          <span className="impact-kpi-label">{t('Visual diff')}</span>
          <strong className="impact-kpi-value">
            {pr.summary.visuallyChanged}
          </strong>
        </div>
      </div>

      {pr.globals.length > 0 && (
        <div className="impact-card">
          <div className="impact-card-head">
            <h3 className="impact-card-title">{t('Global changes')}</h3>
          </div>
          <div className="impact-table-wrap">
            <table className="impact-table">
              <tbody>
                {pr.globals.map((g) => (
                  <tr key={g.id}>
                    <td>
                      <span className="ic-pill info">{g.name}</span>
                    </td>
                    <td className="impact-cell-muted">{g.reason}</td>
                    <td className="impact-cell-num">
                      {g.components.length} {t('Components').toLowerCase()}
                    </td>
                    <td className="impact-chain">
                      {g.feeders && g.feeders.length > 0
                        ? g.feeders.join(', ')
                        : '—'}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>
      )}

      <div className="impact-card">
        <div className="impact-card-head">
          <h3 className="impact-card-title">
            {t('Changed components')}
            <span className="impact-count-label">
              {pr.changedComponents.length}
            </span>
          </h3>
          <span className="impact-footnote">
            {selectedCause
              ? t('Select a changed component to filter its dependents.')
              : t('Showing all dependents')}
          </span>
        </div>
        {pr.changedComponents.length === 0 ? (
          <div className="impact-empty">
            <p>{t('No items match these filters.')}</p>
          </div>
        ) : (
          <div className="impact-table-wrap">
            <table className="impact-table">
              <thead>
                <tr>
                  <th>{t('Component')}</th>
                  <th>{t('Type')}</th>
                  <th>{t('Visual')}</th>
                  <th>{t('Impacted')}</th>
                  <th>{t('Action')}</th>
                </tr>
              </thead>
              <tbody>
                {pr.changedComponents.map((comp) => {
                  const isSelected = selectedCause === comp.id;
                  return (
                    <tr
                      key={comp.id}
                      className={`clickable ${isSelected ? 'selected' : ''}`}
                      onClick={() =>
                        setSelectedCause((prev) =>
                          prev === comp.id ? null : comp.id,
                        )
                      }
                    >
                      <td>
                        <div className="impact-cell-title">
                          <span className="impact-cell-primary">
                            {comp.title}
                          </span>
                          {comp.explainHeadline && (
                            <span className="impact-cell-sub">
                              {comp.explainHeadline}
                            </span>
                          )}
                        </div>
                      </td>
                      <td>
                        <span className="ic-pill neutral">{comp.kind}</span>
                      </td>
                      <td>
                        {comp.maxVisualDiffPercent != null ? (
                          <span className="ic-pill diff">
                            {comp.maxVisualDiffPercent.toFixed(2)}%
                          </span>
                        ) : (
                          <span
                            className={`ic-pill ${visualPillClass(comp.visualStatus)}`}
                          >
                            {comp.visualStatus ?? '—'}
                          </span>
                        )}
                      </td>
                      <td className="impact-cell-num">{comp.impactedCount}</td>
                      <td>
                        <button
                          type="button"
                          className="impact-link-btn"
                          onClick={(e) => {
                            e.stopPropagation();
                            onOpenGraph(comp.id, comp.graphNodeId);
                          }}
                        >
                          <span>{t('Explore')}</span>
                          <ArrowRight size={13} />
                        </button>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        )}
        {pr.nonComponentFiles.length > 0 && (
          <details className="impact-details">
            <summary>
              {t('Files without component: {n}', {
                n: pr.nonComponentFiles.length,
              })}
            </summary>
            <ul className="impact-file-list">
              {pr.nonComponentFiles.map((file) => (
                <li key={file}>{file}</li>
              ))}
            </ul>
          </details>
        )}
      </div>

      <div className="impact-card">
        <div className="impact-card-head">
          <h3 className="impact-card-title">
            {selectedComp
              ? t('Impacted by {name}', { name: selectedComp.title })
              : t('All impacted')}
            <span className="impact-count-label">
              {t('{shown} of {total}', {
                shown: filteredDependents.length,
                total: pr.impacted.length,
              })}
            </span>
          </h3>
          <div className="impact-toolbar">
            {selectedCause && (
              <button
                type="button"
                className="text-btn"
                onClick={() => setSelectedCause(null)}
              >
                {t('Show all')}
              </button>
            )}
            <div className="impact-search-wrap">
              <Search size={13} />
              <input
                type="search"
                className="impact-search-input"
                placeholder={t('Search dependents…')}
                value={depQuery}
                onChange={(e) => setDepQuery(e.target.value)}
              />
            </div>
            <div className="impact-chip-group" role="group">
              {(['all', 1, 2, 3] as const).map((d) => (
                <button
                  key={String(d)}
                  type="button"
                  className="impact-chip"
                  aria-pressed={depDepth === d}
                  onClick={() => setDepDepth(d)}
                >
                  {d === 'all' ? t('All') : `${t('Depth')} ${d}`}
                </button>
              ))}
            </div>
          </div>
        </div>

        {filteredDependents.length === 0 ? (
          <div className="impact-empty">
            <p>{t('No impacted components found.')}</p>
          </div>
        ) : (
          <div className="impact-table-wrap">
            <table className="impact-table">
              <thead>
                <tr>
                  <th>{t('Component')}</th>
                  <th>{t('Type')}</th>
                  <th>{t('Depth')}</th>
                  <th>{t('Visual')}</th>
                  <th>{t('Chain')}</th>
                </tr>
              </thead>
              <tbody>
                {filteredDependents.map((dep) => (
                  <tr key={dep.id}>
                    <td className="impact-cell-primary">{dep.title}</td>
                    <td>
                      <span className="ic-pill neutral">{dep.kind}</span>
                    </td>
                    <td className="impact-cell-num">{dep.depth}</td>
                    <td>
                      <span
                        className={`ic-pill ${visualPillClass(dep.visualStatus)}`}
                      >
                        {dep.visualStatus ?? '—'}
                      </span>
                    </td>
                    <td className="impact-chain">
                      {dep.chain.length > 0 ? dep.chain.join(' → ') : '—'}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>

      {!pr.externalImpact && (
        <p className="impact-footnote">
          {t(
            'External impact (consumer app screens) was not calculated in this PR.',
          )}
        </p>
      )}
    </div>
  );
};
