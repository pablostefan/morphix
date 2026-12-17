import React, { useMemo, useState } from 'react';
import { ArrowRight, ExternalLink, GitCompareArrows, Search } from 'lucide-react';
import { useT, type TFn } from '../../lib/i18n';
import { exportJson, exportPrDetailCsv, exportPrDetailMarkdown } from '../../lib/impactExport';
import type { ImpactPrDetail as ImpactPrDetailType } from '../../types/morphix';
import { ImpactTestPlan } from './ImpactTestPlan';
import type { SupportSource } from './useSupportSource';
import { ExportReportMenu } from './ExportReportMenu';
import { formatRelativeDate, riskLabelKey, riskTone } from '../../lib/impactFormat';
import { ImpactPrIdentity } from './ImpactPrIdentity';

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
  support: SupportSource;
  pr: ImpactPrDetailType;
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

function formatExplainHeadline(headline: string, t: TFn): string {
  const noVisualPrefix = 'No visual change; code:';
  if (headline.startsWith(noVisualPrefix)) {
    return `${t(noVisualPrefix)}${headline.slice(noVisualPrefix.length)}`;
  }
  if (headline === 'New component' || headline === 'Removed component') {
    return t(headline);
  }
  return headline;
}

export const ImpactPrDetail: React.FC<ImpactPrDetailProps> = ({
  support,
  pr,
  onOpenCompare,
  onOpenGraph,
  onNotify,
}) => {
  const t = useT();
  const [selectedCause, setSelectedCause] = useState<string | null>(null);
  const [depQuery, setDepQuery] = useState('');

  const selectedComp = pr.changedComponents.find((c) => c.id === selectedCause);

  const filteredDependents = useMemo(() => {
    const q = depQuery.trim().toLowerCase();
    return pr.impacted.filter((dep) => {
      if (selectedCause && !dep.via.includes(selectedCause)) return false;
      if (!q) return true;
      return (
        dep.title.toLowerCase().includes(q) ||
        dep.id.toLowerCase().includes(q) ||
        dep.chain.join(' ').toLowerCase().includes(q)
      );
    });
  }, [pr.impacted, selectedCause, depQuery]);

  const visualLabel = (status?: string) => {
    if (status === 'changed' || status === 'unexpected') return t('Visual difference confirmed');
    if (status === 'same' || status === 'unchanged') return t('No visual change');
    return t('Pending visual check');
  };

  const safePrUrl = /^https:\/\/[^\s"'<>]+$/.test(pr.prUrl) ? pr.prUrl : null;

  return (
    <div className="impact-container">
      <div className="impact-page-head">
        <div className="impact-page-title-wrap">
          <ImpactPrIdentity number={pr.number} state={pr.state} />
          <h2 className="impact-page-title">{pr.title || pr.branch}</h2>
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
          </div>
        </div>

        <div className="impact-page-actions">
          {safePrUrl && (
            <a className="action-btn" href={safePrUrl} target="_blank" rel="noreferrer">
              <ExternalLink size={13} />
              <span>{t('View PR')}</span>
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

      <ImpactTestPlan report={pr} support={support} />
      {pr.changedComponents.length > 0 && (
        <section className="impact-card">
          <div className="impact-card-head">
            <h3 className="impact-card-title">{t('What changed')}</h3>
            {!pr.previewAvailable && <small>{t('Preview unavailable for this PR.')}</small>}
          </div>
          {pr.changedComponents.map((comp) => (
            <div className="impact-change" key={comp.id}>
              <div className="impact-change-copy">
                <strong>{comp.title || comp.id}</strong>
                <span className={`ic-pill ${visualPillClass(comp.visualStatus)}`}>
                  {comp.change === 'added'
                    ? t('Added')
                    : comp.change === 'removed'
                      ? t('Removed')
                      : visualLabel(comp.visualStatus)}
                  {comp.maxVisualDiffPercent != null &&
                    ` · ${comp.maxVisualDiffPercent.toFixed(2)}%`}
                </span>
                {comp.explainHeadline && <p>{formatExplainHeadline(comp.explainHeadline, t)}</p>}
              </div>
              <div className="impact-page-actions">
                {pr.previewAvailable && comp.change !== 'removed' && (
                  <button className="action-btn primary" onClick={() => onOpenCompare(pr, comp.id)}>
                    <GitCompareArrows size={14} />
                    {comp.change === 'added' ? t('View preview') : t('Before and after')}
                  </button>
                )}
                <button
                  className="impact-link-btn"
                  onClick={() => onOpenGraph(comp.id, comp.graphNodeId)}
                >
                  {t('Explore graph')} <ArrowRight size={13} />
                </button>
                {comp.impactedCount > 0 && (
                  <button
                    className="impact-chip"
                    aria-pressed={selectedCause === comp.id}
                    onClick={() => setSelectedCause(selectedCause === comp.id ? null : comp.id)}
                  >
                    {t('Related uses ({n})', { n: comp.impactedCount })}
                  </button>
                )}
              </div>
            </div>
          ))}
        </section>
      )}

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
                    <td className="impact-cell-muted">{t(g.reason)}</td>
                    <td className="impact-cell-num">
                      {g.components.length} {t('Components').toLowerCase()}
                    </td>
                    <td className="impact-chain">
                      {g.feeders && g.feeders.length > 0 ? g.feeders.join(', ') : '—'}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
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
      {pr.impacted.length > 0 && (
        <div className="impact-card">
          <div className="impact-card-head">
            <h3 className="impact-card-title">
              {selectedComp
                ? t('Impacted by {name}', { name: selectedComp.title })
                : t('Where to test')}
              <span className="impact-count-label">
                {t('{shown} of {total}', {
                  shown: filteredDependents.length,
                  total: pr.impacted.length,
                })}
              </span>
            </h3>
            <div className="impact-toolbar">
              {selectedCause && (
                <button type="button" className="text-btn" onClick={() => setSelectedCause(null)}>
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
                      <td className="impact-cell-primary">{dep.title}{dep.uncertain && <small> · {t('Possible dependency')}</small>}</td>
                      <td>
                        <span className="ic-pill neutral">{t(dep.kind)}</span>
                      </td>
                      <td className="impact-cell-num">{dep.depth}</td>
                      <td>
                        <span className={`ic-pill ${visualPillClass(dep.visualStatus)}`}>
                          {visualLabel(dep.visualStatus)}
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
      )}

      <details className="impact-details">
        <summary>{t('Technical details')}</summary>
        <p className="impact-mono">
          {pr.branch} → {pr.baseBranch}
        </p>
        <div className="impact-reasons">
          {pr.risk.reasons.map((code) => (
            <span key={code} className="ic-pill neutral">
              {t(REASON_LABELS[code] ?? code)}
            </span>
          ))}
        </div>
      </details>

      {!pr.externalImpact && (
        <p className="impact-footnote">
          {t('External impact (consumer app screens) was not calculated in this PR.')}
        </p>
      )}
    </div>
  );
};
