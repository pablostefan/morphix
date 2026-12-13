import React, { useEffect, useMemo, useState } from 'react';
import {
  ArrowRight,
  Copy,
  ExternalLink,
  GitCompareArrows,
  GitPullRequest,
  Network,
} from 'lucide-react';
import { useT } from '../../lib/i18n';
import {
  exportCutDiffCsv,
  exportCutDiffMarkdown,
  exportJson,
} from '../../lib/impactExport';
import {
  formatRelativeDate,
  riskLabelKey,
  riskTone,
} from '../../lib/impactFormat';
import { fetchImpactCutDiff } from '../../lib/impactLoader';
import type {
  ImpactCutDiff,
  ImpactCutIndexEntry,
  ImpactPublicConfig,
} from '../../types/morphix';
import { ExportReportMenu } from './ExportReportMenu';

export interface ImpactCutsViewProps {
  cuts: ImpactCutIndexEntry[];
  trackedPrNumbers: Set<string>;
  fromCutId?: string;
  toCutId?: string;
  isDemo: boolean;
  config?: ImpactPublicConfig | null;
  onChangeCuts: (fromId?: string, toId?: string) => void;
  onSelectPr: (prNumber: string) => void;
  onOpenGraph: (componentId?: string, symbol?: string) => void;
  onNotify: (message: string) => void;
}

type CutSubTab = 'prs' | 'components' | 'tokens' | 'impacted';

function changeBadge(change: 'added' | 'modified' | 'removed'): {
  tone: string;
  prefix: string;
  labelKey: string;
} {
  switch (change) {
    case 'added':
      return { tone: 'success', prefix: '+', labelKey: 'Added' };
    case 'removed':
      return { tone: 'danger', prefix: '-', labelKey: 'Removed' };
    default:
      return { tone: 'warning', prefix: '~', labelKey: 'Modified' };
  }
}

export const ImpactCutsView: React.FC<ImpactCutsViewProps> = ({
  cuts,
  trackedPrNumbers,
  fromCutId,
  toCutId,
  isDemo,
  config,
  onChangeCuts,
  onSelectPr,
  onOpenGraph,
  onNotify,
}) => {
  const t = useT();
  const [subTab, setSubTab] = useState<CutSubTab>('prs');
  const [diffState, setDiffState] = useState<{
    key: string;
    diff: ImpactCutDiff | null;
    computedClientSide: boolean;
  } | null>(null);

  const resolvedTo = useMemo(() => {
    if (cuts.length === 0) return null;
    if (toCutId) {
      const found = cuts.find((c) => c.id === toCutId || c.ref === toCutId);
      if (found) return found;
    }
    return cuts[0];
  }, [cuts, toCutId]);

  const resolvedFrom = useMemo(() => {
    if (!resolvedTo) return null;
    if (fromCutId !== undefined) {
      if (fromCutId === '') return null;
      return cuts.find((c) => c.id === fromCutId || c.ref === fromCutId) ?? null;
    }
    if (resolvedTo.previousCutId) {
      const prev = cuts.find((c) => c.id === resolvedTo.previousCutId);
      if (prev) return prev;
    }
    const idx = cuts.findIndex((c) => c.id === resolvedTo.id);
    if (idx >= 0 && idx + 1 < cuts.length) {
      return cuts[idx + 1];
    }
    return null;
  }, [cuts, fromCutId, resolvedTo]);

  const loadKey = resolvedTo
    ? `${isDemo ? 'demo' : 'live'}:${resolvedFrom?.id ?? ''}__${resolvedTo.id}`
    : null;

  useEffect(() => {
    if (!loadKey || !resolvedTo) return;
    let active = true;
    const isDirectPrevious =
      resolvedFrom !== null && resolvedTo.previousCutId === resolvedFrom.id;
    fetchImpactCutDiff(resolvedFrom?.id ?? null, resolvedTo.id, {
      isDemo,
      diffFile: isDirectPrevious ? resolvedTo.diffFile : undefined,
      mediumImpacted: config?.impactCenter?.risk?.mediumImpacted,
      highImpacted: config?.impactCenter?.risk?.highImpacted,
    }).then((result) => {
      if (!active) return;
      setDiffState({
        key: loadKey,
        diff: result.diff,
        computedClientSide: result.computedClientSide,
      });
    });
    return () => {
      active = false;
    };
  }, [
    loadKey,
    resolvedFrom,
    resolvedTo,
    isDemo,
    config?.impactCenter?.risk?.mediumImpacted,
    config?.impactCenter?.risk?.highImpacted,
  ]);

  const loading = loadKey !== null && diffState?.key !== loadKey;
  const diff = loadKey !== null && diffState?.key === loadKey ? diffState.diff : null;
  const computedClientSide =
    loadKey !== null && diffState?.key === loadKey
      ? diffState.computedClientSide
      : false;

  const handleCopyReleaseNotes = async () => {
    if (!diff) return;
    const md = exportCutDiffMarkdown(diff);
    try {
      await navigator.clipboard.writeText(md);
      onNotify(t('Markdown report copied!'));
    } catch {
      onNotify(t('Report downloaded!'));
    }
  };

  if (cuts.length === 0) {
    return (
      <div className="impact-container">
        <div className="impact-page-head">
          <div className="impact-page-title-wrap">
            <h2 className="impact-page-title">{t('RC Cuts')}</h2>
            <p className="impact-page-sub">
              {t('Release cuts & RC comparisons')}
            </p>
          </div>
        </div>
        <div className="impact-card">
          <div className="impact-empty">
            <h3>{t('No RC cuts recorded yet.')}</h3>
            <p>
              {t(
                'Run dart run morphix ci cut or push a tag matching ref_patterns to compare cuts.',
              )}
            </p>
          </div>
        </div>
      </div>
    );
  }

  const filenameBase = `morphix-cut-${resolvedFrom?.id ?? 'initial'}-to-${resolvedTo?.id ?? 'rc'}`;

  return (
    <div className="impact-container">
      <div className="impact-page-head">
        <div className="impact-page-title-wrap">
          <h2 className="impact-page-title">
            <GitCompareArrows size={18} />
            <span>{t('RC Cuts')}</span>
            {diff && (
              <span className={`ic-pill ${riskTone(diff.risk.level)}`}>
                <span className="ic-pill-dot" />
                {t(riskLabelKey(diff.risk.level))}
              </span>
            )}
          </h2>
          <p className="impact-page-sub">
            <span>{t('Comparing previous RC to current by default')}</span>
            {diff && (
              <>
                <span>·</span>
                <span className="impact-mono">
                  {t('{commits} commits · {authors} authors', {
                    commits: diff.summary.commitsCount,
                    authors: diff.summary.authorsCount,
                  })}
                </span>
              </>
            )}
          </p>
        </div>

        <div className="impact-page-actions">
          {diff && (
            <>
              <button
                type="button"
                className="action-btn primary"
                onClick={handleCopyReleaseNotes}
              >
                <Copy size={13} />
                <span>{t('Copy Release Notes (MD)')}</span>
              </button>
              <ExportReportMenu
                filenameBase={filenameBase}
                getMarkdown={() => exportCutDiffMarkdown(diff)}
                getJson={() => exportJson(diff)}
                getCsv={() => exportCutDiffCsv(diff)}
                onNotify={onNotify}
              />
            </>
          )}
        </div>
      </div>

      {/* Paired RC selector bar */}
      <div className="impact-cut-selector-bar">
        <div className="impact-cut-ref">
          <span className="impact-cut-dot base" aria-hidden="true" />
          <label htmlFor="impact-cut-from" className="impact-cut-label">
            {t('Base RC')}
          </label>
          <select
            id="impact-cut-from"
            className="impact-select impact-mono"
            value={resolvedFrom?.id ?? ''}
            onChange={(e) => onChangeCuts(e.target.value, resolvedTo?.id)}
          >
            <option value="">{t('First cut (no previous RC)')}</option>
            {cuts.map((c) => (
              <option key={c.id} value={c.id} disabled={c.id === resolvedTo?.id}>
                {c.label} ({c.sha.slice(0, 7)})
              </option>
            ))}
          </select>
        </div>

        <ArrowRight size={15} className="impact-cut-arrow" aria-hidden="true" />

        <div className="impact-cut-ref">
          <span className="impact-cut-dot head" aria-hidden="true" />
          <label htmlFor="impact-cut-to" className="impact-cut-label">
            {t('Target RC')}
          </label>
          <select
            id="impact-cut-to"
            className="impact-select impact-mono"
            value={resolvedTo?.id ?? ''}
            onChange={(e) => {
              const nextTo = cuts.find((c) => c.id === e.target.value);
              const nextFrom = nextTo?.previousCutId ?? '';
              onChangeCuts(nextFrom, e.target.value);
            }}
          >
            {cuts.map((c) => (
              <option key={c.id} value={c.id}>
                {c.label} ({c.sha.slice(0, 7)})
              </option>
            ))}
          </select>
        </div>

        {diff && diff.risk.reasons.length > 0 && (
          <div className="impact-reasons" style={{ marginLeft: 'auto' }}>
            {diff.risk.reasons.map((r) => (
              <span key={r} className="ic-pill neutral impact-mono">
                {r}
              </span>
            ))}
          </div>
        )}
      </div>

      {computedClientSide && (
        <div className="impact-footnote">
          {t(
            'Diff computed in browser (PR list available for CI-generated cut pairs).',
          )}
        </div>
      )}

      {loading ? (
        <div className="impact-card">
          <div className="impact-empty">
            <p>{t('Loading…')}</p>
          </div>
        </div>
      ) : !diff ? (
        <div className="impact-card">
          <div className="impact-empty">
            <p>{t('Select two RCs to compare')}</p>
          </div>
        </div>
      ) : (
        <>
          {/* 5 KPI Cards */}
          <div className="impact-kpi-grid impact-kpi-grid-5">
            <div className="impact-kpi-card">
              <span className="impact-kpi-label">{t('PRs included')}</span>
              <span className="impact-kpi-value">{diff.summary.prsCount}</span>
              <span className="impact-kpi-hint">
                {diff.from ? `${diff.from.label} → ${diff.to.label}` : diff.to.label}
              </span>
            </div>
            <div className="impact-kpi-card">
              <span className="impact-kpi-label">{t('Components')}</span>
              <span className="impact-kpi-value">
                +{diff.summary.componentsAdded} / ~{diff.summary.componentsModified} / -
                {diff.summary.componentsRemoved}
              </span>
              <span className="impact-kpi-hint">{t('Added')} / {t('Modified')} / {t('Removed')}</span>
            </div>
            <div className="impact-kpi-card">
              <span className="impact-kpi-label">{t('Tokens changed')}</span>
              <span className="impact-kpi-value">{diff.summary.tokensChanged}</span>
              <span className="impact-kpi-hint">
                {diff.globals.length > 0 ? t('Global impact') : t('Tokens')}
              </span>
            </div>
            <div className="impact-kpi-card">
              <span className="impact-kpi-label">{t('Internal impacted')}</span>
              <span className="impact-kpi-value">{diff.summary.internalImpacted}</span>
              <span className="impact-kpi-hint">
                {diff.summary.pagesImpacted} {t('Pages').toLowerCase()}
              </span>
            </div>
            <div className="impact-kpi-card">
              <span className="impact-kpi-label">{t('Commits & authors')}</span>
              <span className="impact-kpi-value">
                {diff.summary.commitsCount}
              </span>
              <span className="impact-kpi-hint">
                {t('{commits} commits · {authors} authors', {
                  commits: diff.summary.commitsCount,
                  authors: diff.summary.authorsCount,
                })}
              </span>
            </div>
          </div>

          {/* Main Tabbed Details Card */}
          <div className="impact-card">
            <div className="impact-subtabs" role="tablist">
              <button
                type="button"
                role="tab"
                aria-selected={subTab === 'prs'}
                className={`impact-subtab ${subTab === 'prs' ? 'active' : ''}`}
                onClick={() => setSubTab('prs')}
              >
                <span>{t('PRs included')}</span>
                <span className="impact-nav-count">{diff.prs.length}</span>
              </button>
              <button
                type="button"
                role="tab"
                aria-selected={subTab === 'components'}
                className={`impact-subtab ${subTab === 'components' ? 'active' : ''}`}
                onClick={() => setSubTab('components')}
              >
                <span>{t('Components')}</span>
                <span className="impact-nav-count">{diff.components.length}</span>
              </button>
              <button
                type="button"
                role="tab"
                aria-selected={subTab === 'tokens'}
                className={`impact-subtab ${subTab === 'tokens' ? 'active' : ''}`}
                onClick={() => setSubTab('tokens')}
              >
                <span>{t('Tokens & Globals')}</span>
                <span className="impact-nav-count">
                  {diff.tokens.length + diff.globals.length}
                </span>
              </button>
              <button
                type="button"
                role="tab"
                aria-selected={subTab === 'impacted'}
                className={`impact-subtab ${subTab === 'impacted' ? 'active' : ''}`}
                onClick={() => setSubTab('impacted')}
              >
                <span>{t('Impacted')}</span>
                <span className="impact-nav-count">{diff.impacted.length}</span>
              </button>
            </div>

            {subTab === 'prs' && (
              diff.prs.length === 0 ? (
                <div className="impact-empty">
                  <p>{t('No PRs linked in this cut range.')}</p>
                </div>
              ) : (
                <div className="impact-table-wrap">
                  <table className="impact-table">
                    <thead>
                      <tr>
                        <th>#</th>
                        <th>{t('Pull requests')}</th>
                        <th>{t('Author')}</th>
                        <th>{t('Risk')}</th>
                        <th>{t('Changed')}</th>
                        <th>{t('Impacted')}</th>
                        <th />
                      </tr>
                    </thead>
                    <tbody>
                      {diff.prs.map((pr) => {
                        const isTracked = trackedPrNumbers.has(pr.number);
                        return (
                          <tr
                            key={pr.number}
                            className={isTracked ? 'clickable' : undefined}
                            onClick={isTracked ? () => onSelectPr(pr.number) : undefined}
                          >
                            <td className="impact-cell-num">
                              <span className="ic-pill neutral impact-mono">
                                <GitPullRequest size={11} />#{pr.number}
                              </span>
                            </td>
                            <td>
                              <div className="impact-cell-primary">{pr.title}</div>
                            </td>
                            <td className="impact-cell-muted">
                              {pr.author ? `@${pr.author}` : '—'}
                            </td>
                            <td>
                              <span className={`ic-pill ${riskTone(pr.risk)}`}>
                                <span className="ic-pill-dot" />
                                {t(riskLabelKey(pr.risk))}
                              </span>
                            </td>
                            <td className="impact-cell-num">{pr.changedCount}</td>
                            <td className="impact-cell-num">{pr.impactedCount}</td>
                            <td style={{ textAlign: 'right' }}>
                              {isTracked ? (
                                <button
                                  type="button"
                                  className="impact-link-btn"
                                  onClick={(e) => {
                                    e.stopPropagation();
                                    onSelectPr(pr.number);
                                  }}
                                >
                                  {t('View PR')}
                                </button>
                              ) : pr.prUrl && /^https?:\/\//i.test(pr.prUrl) ? (
                                <a
                                  href={pr.prUrl}
                                  target="_blank"
                                  rel="noopener noreferrer"
                                  className="impact-link-btn"
                                  onClick={(e) => e.stopPropagation()}
                                >
                                  <span>PR</span>
                                  <ExternalLink size={12} />
                                </a>
                              ) : null}
                            </td>
                          </tr>
                        );
                      })}
                    </tbody>
                  </table>
                </div>
              )
            )}

            {subTab === 'components' && (
              diff.components.length === 0 ? (
                <div className="impact-empty">
                  <p>{t('No component changes in this cut.')}</p>
                </div>
              ) : (
                <div className="impact-table-wrap">
                  <table className="impact-table">
                    <thead>
                      <tr>
                        <th>{t('Status')}</th>
                        <th>{t('Component')}</th>
                        <th>{t('Type')}</th>
                        <th>{t('Impacted')}</th>
                        <th>{t('Related PRs')}</th>
                        <th />
                      </tr>
                    </thead>
                    <tbody>
                      {diff.components.map((comp) => {
                        const badge = changeBadge(comp.change);
                        return (
                          <tr key={comp.id}>
                            <td>
                              <span className={`ic-pill ${badge.tone}`}>
                                {badge.prefix} {t(badge.labelKey)}
                              </span>
                            </td>
                            <td>
                              <div className="impact-cell-title">
                                <span className="impact-cell-primary">{comp.title}</span>
                                <span className="impact-cell-sub">{comp.id}</span>
                              </div>
                            </td>
                            <td>
                              <span className="ic-pill neutral">{comp.kind}</span>
                            </td>
                            <td className="impact-cell-num">{comp.impactedCount}</td>
                            <td>
                              {comp.prs.length === 0 ? (
                                <span className="impact-cell-muted">—</span>
                              ) : (
                                <div className="impact-reasons">
                                  {comp.prs.map((num) =>
                                    trackedPrNumbers.has(num) ? (
                                      <button
                                        key={num}
                                        type="button"
                                        className="impact-link-btn impact-mono"
                                        onClick={() => onSelectPr(num)}
                                      >
                                        #{num}
                                      </button>
                                    ) : (
                                      <span key={num} className="ic-pill neutral impact-mono">
                                        #{num}
                                      </span>
                                    ),
                                  )}
                                </div>
                              )}
                            </td>
                            <td style={{ textAlign: 'right' }}>
                              <button
                                type="button"
                                className="impact-link-btn"
                                onClick={() => onOpenGraph(comp.id)}
                              >
                                <Network size={12} />
                                <span>{t('Open graph')}</span>
                              </button>
                            </td>
                          </tr>
                        );
                      })}
                    </tbody>
                  </table>
                </div>
              )
            )}

            {subTab === 'tokens' && (
              diff.tokens.length === 0 && diff.globals.length === 0 ? (
                <div className="impact-empty">
                  <p>{t('No token or global changes in this cut.')}</p>
                </div>
              ) : (
                <div className="impact-table-wrap">
                  <table className="impact-table">
                    <thead>
                      <tr>
                        <th>{t('Status')}</th>
                        <th>{t('Tokens')}</th>
                        <th>{t('Impacted')}</th>
                        <th />
                      </tr>
                    </thead>
                    <tbody>
                      {diff.tokens.map((tok) => {
                        const badge = changeBadge(tok.change);
                        return (
                          <tr key={tok.name}>
                            <td>
                              <span className={`ic-pill ${badge.tone}`}>
                                {badge.prefix} {t(badge.labelKey)}
                              </span>
                            </td>
                            <td className="impact-cell-primary impact-mono">{tok.name}</td>
                            <td className="impact-cell-num">{tok.impactedCount}</td>
                            <td style={{ textAlign: 'right' }}>
                              <button
                                type="button"
                                className="impact-link-btn"
                                onClick={() => onOpenGraph(undefined, tok.name)}
                              >
                                <Network size={12} />
                                <span>{t('Open graph')}</span>
                              </button>
                            </td>
                          </tr>
                        );
                      })}
                      {diff.globals.map((g) => (
                        <tr key={g.id}>
                          <td>
                            <span className="ic-pill danger">{t('Global impact')}</span>
                          </td>
                          <td>
                            <div className="impact-cell-title">
                              <span className="impact-cell-primary">{g.name}</span>
                              {g.feeders && g.feeders.length > 0 && (
                                <span className="impact-cell-sub">
                                  via {g.feeders.join(', ')}
                                </span>
                              )}
                            </div>
                          </td>
                          <td className="impact-cell-num">{g.components.length}</td>
                          <td />
                        </tr>
                      ))}
                    </tbody>
                  </table>
                </div>
              )
            )}

            {subTab === 'impacted' && (
              diff.impacted.length === 0 ? (
                <div className="impact-empty">
                  <p>{t('No impacted dependents detected.')}</p>
                </div>
              ) : (
                <div className="impact-table-wrap">
                  <table className="impact-table">
                    <thead>
                      <tr>
                        <th>{t('Component')}</th>
                        <th>{t('Depth')}</th>
                        <th>{t('Dependency chain')}</th>
                        <th />
                      </tr>
                    </thead>
                    <tbody>
                      {diff.impacted.map((dep) => (
                        <tr key={dep.id}>
                          <td>
                            <div className="impact-cell-title">
                              <span className="impact-cell-primary">{dep.title}</span>
                              <span className="impact-cell-sub">{dep.kind}</span>
                            </div>
                          </td>
                          <td>
                            <span className="ic-pill neutral impact-mono">
                              {t('Level {n}', { n: dep.depth })}
                            </span>
                          </td>
                          <td className="impact-chain">
                            {dep.chain.length > 0
                              ? dep.chain.join(' → ')
                              : dep.via.join(', ')}
                          </td>
                          <td style={{ textAlign: 'right' }}>
                            <button
                              type="button"
                              className="impact-link-btn"
                              onClick={() => onOpenGraph(dep.id)}
                            >
                              <Network size={12} />
                              <span>{t('Open graph')}</span>
                            </button>
                          </td>
                        </tr>
                      ))}
                    </tbody>
                  </table>
                </div>
              )
            )}
          </div>
        </>
      )}

      {/* Cut History */}
      <div className="impact-card">
        <div className="impact-card-head">
          <h3 className="impact-card-title">{t('Cut history')}</h3>
          <span className="impact-count-label">{cuts.length}</span>
        </div>
        <div className="impact-table-wrap">
          <table className="impact-table">
            <thead>
              <tr>
                <th>{t('Target RC')}</th>
                <th>{t('Base RC')}</th>
                <th>{t('Risk')}</th>
                <th>{t('PRs included')}</th>
                <th>{t('Changed')}</th>
                <th>{t('Impacted')}</th>
                <th>{t('Updated')}</th>
              </tr>
            </thead>
            <tbody>
              {cuts.map((cut) => {
                const isSelected = cut.id === resolvedTo?.id;
                return (
                  <tr
                    key={cut.id}
                    className={`clickable ${isSelected ? 'selected' : ''}`}
                    onClick={() => onChangeCuts(cut.previousCutId ?? '', cut.id)}
                  >
                    <td className="impact-cell-num">
                      <span className="ic-pill info">{cut.label}</span>
                    </td>
                    <td className="impact-cell-num impact-cell-muted">
                      {cut.previousCutId
                        ? (cuts.find((c) => c.id === cut.previousCutId)?.label ??
                          cut.previousCutId)
                        : '—'}
                    </td>
                    <td>
                      {cut.summary ? (
                        <span className={`ic-pill ${riskTone(cut.summary.risk)}`}>
                          <span className="ic-pill-dot" />
                          {t(riskLabelKey(cut.summary.risk))}
                        </span>
                      ) : (
                        '—'
                      )}
                    </td>
                    <td className="impact-cell-num">
                      {cut.summary?.prsCount ?? 0}
                    </td>
                    <td className="impact-cell-num">
                      {cut.summary
                        ? `+${cut.summary.componentsAdded} / ~${cut.summary.componentsModified} / -${cut.summary.componentsRemoved}`
                        : '—'}
                    </td>
                    <td className="impact-cell-num">
                      {cut.summary?.impactedCount ?? 0}
                    </td>
                    <td className="impact-cell-num impact-cell-muted">
                      {formatRelativeDate(cut.createdAt)}
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      </div>
    </div>
  );
};
