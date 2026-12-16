import { PlaygroundChoice } from '../PlaygroundChoice';
import React, { useEffect, useMemo, useState } from 'react';
import {
  ArrowLeftRight,
  ExternalLink,
  GitCompareArrows,
  GitPullRequest,
  Network,
  Search,
  Tag,
} from 'lucide-react';
import { useT } from '../../lib/i18n';
import { exportCutDiffCsv, exportCutDiffMarkdown, exportJson } from '../../lib/impactExport';
import { formatRelativeDate, riskLabelKey, riskTone } from '../../lib/impactFormat';
import { fetchImpactCutDiff } from '../../lib/impactLoader';
import type { ImpactCutDiff, ImpactCutIndexEntry, ImpactPublicConfig } from '../../types/morphix';
import { ImpactTestPlan } from './ImpactTestPlan';
import type { SupportSource } from './useSupportSource';
import { ExportReportMenu } from './ExportReportMenu';
import './cuts.css';
import './cuts-versions.css';

const isReleaseCandidate = (cut: ImpactCutIndexEntry) =>
  [cut.label, cut.ref].some((value) => /(?:^|[.\-_/])rc(?:[.\-_\d]|$)/i.test(value));

export interface ImpactCutsViewProps {
  support: SupportSource;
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

export const ImpactCutsView: React.FC<ImpactCutsViewProps> = ({
  support,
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
  const [query, setQuery] = useState('');
  const [diffState, setDiffState] = useState<{
    key: string;
    diff: ImpactCutDiff | null;
    computedClientSide: boolean;
  } | null>(null);
  const resolvedTo = useMemo(() => {
    if (!cuts.length) return null;
    if (toCutId !== undefined)
      return cuts.find((cut) => cut.id === toCutId || cut.ref === toCutId) ?? null;
    return cuts[0];
  }, [cuts, toCutId]);
  const resolvedFrom = useMemo(() => {
    if (!resolvedTo) return null;
    if (fromCutId !== undefined) {
      if (!fromCutId) return null;
      return (
        cuts.find(
          (cut) => cut.id !== resolvedTo.id && (cut.id === fromCutId || cut.ref === fromCutId),
        ) ?? null
      );
    }
    if (resolvedTo.previousCutId)
      return cuts.find((cut) => cut.id === resolvedTo.previousCutId) ?? null;
    return null;
  }, [cuts, fromCutId, resolvedTo]);
  const loadKey = resolvedTo
    ? `${isDemo ? 'demo' : 'live'}:${resolvedFrom?.id ?? ''}__${resolvedTo.id}`
    : null;

  useEffect(() => {
    if (!loadKey || !resolvedTo || !resolvedFrom) return;
    let active = true;
    const directPrevious = resolvedTo.previousCutId === resolvedFrom.id;
    fetchImpactCutDiff(resolvedFrom.id, resolvedTo.id, {
      isDemo,
      diffFile: directPrevious ? resolvedTo.diffFile : undefined,
      mediumImpacted: config?.impactCenter?.risk?.mediumImpacted,
      highImpacted: config?.impactCenter?.risk?.highImpacted,
    }).then((result) => {
      if (active)
        setDiffState({
          key: loadKey,
          diff: result.diff,
          computedClientSide: result.computedClientSide,
        });
    }).catch(() => {
      if (active)
        setDiffState({
          key: loadKey,
          diff: null,
          computedClientSide: false,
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

  const loading = Boolean(
    resolvedFrom && resolvedTo && loadKey !== null && diffState?.key !== loadKey,
  );
  const diff =
    resolvedFrom && loadKey !== null && diffState?.key === loadKey ? diffState.diff : null;
  const filteredCuts = useMemo(() => {
    const term = query.trim().toLowerCase();
    if (!term) return cuts;
    return cuts.filter((cut) =>
      `${cut.label} ${cut.ref} ${cut.id} ${cut.sha}`.toLowerCase().includes(term),
    );
  }, [cuts, query]);
  if (!cuts.length)
    return (
      <div className="impact-container cuts-empty-view">
        <div className="cuts-empty-card">
          <GitCompareArrows size={20} />
          <h2>{t('No releases yet')}</h2>
          <p>
            {t(
              'Publish your first release cut with the Morphix CLI to see what changed and where to test.',
            )}
          </p>
          <code>dart run morphix ci cut</code>
        </div>
      </div>
    );

  const filenameBase = `morphix-cut-${resolvedFrom?.id ?? 'base'}-to-${resolvedTo?.id ?? 'release'}`;
  const sortedComponents = diff
    ? [...diff.components].sort((a, b) => b.impactedCount - a.impactedCount)
    : [];
  return (
    <div className={`cuts-view ${toCutId || fromCutId ? 'has-selection' : ''}`}>
      <aside className="cuts-sidebar" aria-label={t('Release history')}>
        <div className="cuts-sidebar-head">
          <div>
            <h2>{t('Versions')}</h2>
            <span>{t('{count} releases', { count: cuts.length })}</span>
          </div>
          <p>{t('Select a version to compare its changes with a base.')}</p>
        </div>
        <label className="cuts-search">
          <Search size={14} />
          <input
            value={query}
            onChange={(event) => setQuery(event.target.value)}
            placeholder={t('Search releases')}
            aria-label={t('Search releases')}
          />
        </label>
        <div className="cuts-list">
          {filteredCuts.length ? (
            filteredCuts.map((cut) => (
              <button
                key={cut.id}
                type="button"
                className={`cuts-list-item ${resolvedTo?.id === cut.id ? 'selected' : ''}`}
                onClick={() => onChangeCuts(undefined, cut.id)}
              >
                <span className="cuts-list-top">
                  <span className="cuts-version-identity">
                    <span className="cuts-version-icon"><Tag size={15} aria-hidden="true" /></span>
                    <span className="cuts-version-name">
                      <span className="cuts-version-type">{t(isReleaseCandidate(cut) ? 'Release candidate' : 'Version')}</span>
                      <strong>{cut.label}</strong>
                    </span>
                  </span>
                  {cut.summary && (
                    <span className={`ic-pill ${riskTone(cut.summary.risk)}`}>
                      {t(riskLabelKey(cut.summary.risk))} {t('risk')}
                    </span>
                  )}
                </span>
                {cut.ref !== cut.label && <span className="cuts-list-ref">{cut.ref}</span>}
                <span className="cuts-list-meta">
                  <span>
                    {cut.summary && cut.historyAvailable !== false
                      ? t(cut.summary.prsCount === 1 ? '{count} PR' : '{count} PRs', { count: cut.summary.prsCount })
                      : t('PR data unavailable')}
                  </span>
                  <span>{formatRelativeDate(cut.createdAt)}</span>
                </span>
              </button>
            ))
          ) : (
            <p className="cuts-list-empty">{t('No releases match this search.')}</p>
          )}
        </div>
      </aside>

      <div className="cuts-report" key={resolvedTo?.id}>
        <button className="text-btn impact-mobile" onClick={() => onChangeCuts()}>
          ← {t('Versions')}
        </button>
        {!resolvedTo ? (
          <div className="cuts-report-empty">
            {toCutId
              ? t('This release reference is no longer available.')
              : t('Select a release to view its report.')}
          </div>
        ) : (
          <>
            <header className="cuts-report-head">
              <div className="cuts-report-title">
                <span className="cuts-eyebrow cuts-report-type"><Tag size={14} aria-hidden="true" /> {t(isReleaseCandidate(resolvedTo) ? 'Release candidate' : 'Release report')}</span>
                <h2>{resolvedTo.label}</h2>
                {isReleaseCandidate(resolvedTo) && <div className="cuts-report-description">{t('A candidate version to validate before release.')}</div>}
                <p>
                  {resolvedTo.ref !== resolvedTo.label && (
                    <>
                      {resolvedTo.ref} <span>·</span>{' '}
                    </>
                  )}
                  <code>{resolvedTo.sha.slice(0, 7)}</code> <span>·</span>{' '}
                  {formatRelativeDate(resolvedTo.createdAt)}
                </p>
              </div>
              {diff && (
                <div className="cuts-report-actions">
                  <ExportReportMenu
                    filenameBase={filenameBase}
                    getMarkdown={() => exportCutDiffMarkdown(diff)}
                    getJson={() => exportJson(diff)}
                    getCsv={() => exportCutDiffCsv(diff)}
                    onNotify={onNotify}
                  />
                </div>
              )}
            </header>

            <section className="cuts-range" aria-label={t('Compared releases')}>
              <div>
                <span className="cuts-range-label">
                  {t(fromCutId === undefined ? 'Base (automatic)' : 'Base')}
                </span>
                <strong>
                  {resolvedFrom?.label ??
                    (fromCutId || resolvedTo.previousCutId
                      ? t('Base reference unavailable')
                      : t('No earlier release'))}
                </strong>
                {resolvedFrom && resolvedFrom.ref !== resolvedFrom.label && (
                  <small>{resolvedFrom.ref}</small>
                )}
              </div>
              <ArrowLeftRight size={15} aria-hidden="true" />
              <div>
                <span className="cuts-range-label">{t('Target')}</span>
                <strong>{resolvedTo.label}</strong>
              </div>
              <div className="cuts-base-picker">
                {cuts.some((cut) => cut.id !== resolvedTo.id) && (
                  <>
                    <span>{t('Change base')}</span>
                    <PlaygroundChoice label={t('Change base')} value={resolvedFrom?.id ?? ''}
                      options={cuts.filter(cut => cut.id !== resolvedTo.id).map(cut => ({ value: cut.id, label: cut.label }))}
                      onChange={value => onChangeCuts(value, resolvedTo.id)} />
                  </>
                )}
                <button
                  type="button"
                  className="icon-btn ghost cuts-swap"
                  disabled={!resolvedFrom}
                  onClick={() => resolvedFrom && onChangeCuts(resolvedTo.id, resolvedFrom.id)}
                  title={t('Swap base and target')}
                  aria-label={t('Swap base and target')}
                >
                  <ArrowLeftRight size={15} />
                </button>
              </div>
            </section>

            {!resolvedFrom ? (
              <div className="cuts-loading">
                {fromCutId || resolvedTo.previousCutId
                  ? t(
                      'The requested base reference is no longer available. Choose a different release to compare.',
                    )
                  : t(
                      'No earlier release is available as a base. This release has no comparison report.',
                    )}
              </div>
            ) : loading ? (
              <div className="cuts-loading">{t('Loading release report…')}</div>
            ) : !diff ? (
              <div className="cuts-loading">{t('Release comparison is unavailable.')}</div>
            ) : (
              <>
                {diffState?.computedClientSide && (
                  <p className="cuts-note">
                    {t(
                      'This comparison was calculated in your browser. PR details may be unavailable.',
                    )}
                  </p>
                )}
                <ImpactTestPlan report={diff} support={support} />
                {diff.fuzz && (
                  <section className="cuts-priority cuts-limits" aria-label={t('Visual limits')}>
                    <div className="cuts-section-heading"><h2>{t('Visual limits')}</h2></div>
                    <p className="cuts-note">{t(diff.fuzz.comparison === 'available' ? 'Visual limits comparison available' : diff.fuzz.comparison === 'partial' ? 'Visual limits comparison is partial' : 'Visual limits comparison is unavailable')}</p>
                    {diff.fuzz.storiesRun !== null && diff.fuzz.casesRun !== null && diff.fuzz.casesRun > 0 && <p>{t('Target coverage: {stories} stories, {cases} cases', { stories: diff.fuzz.storiesRun, cases: diff.fuzz.casesRun })}</p>}
                    {diff.fuzz.comparison === 'available' && <p>{t('New: {new} · Pre-existing: {existing} · Resolved: {resolved}', {
                      new: diff.fuzz.findings.filter(f => f.status === 'new').length,
                      existing: diff.fuzz.findings.filter(f => f.status === 'existing').length,
                      resolved: diff.fuzz.findings.filter(f => f.status === 'resolved').length,
                    })}</p>}
                    {diff.fuzz.findings.length > 0 && <details>
                      <summary>{t('View findings ({count})', { count: diff.fuzz.findings.length })}</summary>
                      <ul className="cuts-fuzz-findings">
                      {diff.fuzz.findings.map((finding, index) => <li key={index}>
                        <strong>{finding.component} · {finding.story}</strong>{' — '}{t(finding.kind === 'overflow' ? 'Content overflow' : finding.kind === 'layout' ? 'Layout error' : 'Flutter exception')}{' · '}
                        {t(finding.status === 'new' ? 'New finding' : finding.status === 'existing' ? 'Pre-existing' : finding.status === 'resolved' ? 'Resolved finding' : 'Indeterminate')}
                      </li>)}
                      </ul>
                    </details>}
                  </section>
                )}
                <section className="cuts-priority">
                  <div className="cuts-section-heading">
                    <div>
                      <span className="cuts-eyebrow">{t('What changed')}</span>
                      <h2>{t('Changes to check')}</h2>
                    </div>
                    <span className={`ic-pill ${riskTone(diff.risk.level)}`}>
                      {t(riskLabelKey(diff.risk.level))} {t('risk')}
                    </span>
                  </div>
                  {sortedComponents.length ? (
                    <div className="cuts-change-list">
                      {sortedComponents.map((component) => (
                        <article className="cuts-change" key={component.id}>
                          <div className="cuts-change-main">
                            <span className={`cuts-change-mark ${component.change}`}>
                              {component.change === 'added'
                                ? '+'
                                : component.change === 'removed'
                                  ? '−'
                                  : '~'}
                            </span>
                            <div>
                              <strong>{component.title}</strong>
                              <code>{component.id}</code>
                            </div>
                            <span className="cuts-change-kind">
                              {t(component.kind)} ·{' '}
                              {t(
                                component.change === 'added'
                                  ? 'Added'
                                  : component.change === 'removed'
                                    ? 'Removed'
                                    : 'Modified',
                              )}
                            </span>
                          </div>
                          <div className="cuts-change-effect">
                            {component.impactedCount > 0 && (
                              <span>
                                {t('{count} potential dependents', {
                                  count: component.impactedCount,
                                })}
                              </span>
                            )}
                            {component.prs.length > 0 && (
                              <span className="cuts-related-prs">
                                {component.prs.map((number) => {
                                  const pr = diff.prs.find((item) => item.number === number);
                                  return trackedPrNumbers.has(number) ? (
                                    <button
                                      type="button"
                                      key={number}
                                      className="impact-link-btn impact-mono"
                                      onClick={() => onSelectPr(number)}
                                    >
                                      #{number}
                                    </button>
                                  ) : pr?.prUrl && /^https?:\/\//i.test(pr.prUrl) ? (
                                    <a
                                      key={number}
                                      href={pr.prUrl}
                                      target="_blank"
                                      rel="noopener noreferrer"
                                      className="impact-link-btn impact-mono"
                                    >
                                      #{number} <ExternalLink size={11} />
                                    </a>
                                  ) : (
                                    <span key={number} className="impact-mono">
                                      #{number}
                                    </span>
                                  );
                                })}
                              </span>
                            )}
                            <button
                              type="button"
                              className="impact-link-btn"
                              onClick={() => onOpenGraph(component.id)}
                            >
                              <Network size={12} />
                              {t('Explore graph')}
                            </button>
                          </div>
                        </article>
                      ))}
                    </div>
                  ) : (
                    <p className="cuts-no-changes">
                      {t('No component changes were reported for this range.')}
                    </p>
                  )}
                  {(diff.globals.length > 0 || diff.tokens.length > 0) && (
                    <div className="cuts-effects">
                      <h3>{t('Potential effects')}</h3>
                      {diff.globals.map((global) => (
                        <div className="cuts-effect-row" key={global.id}>
                          <span className="ic-pill danger">{t('Global impact')}</span>
                          <strong>{global.name}</strong>
                          <span>
                            {global.components.length
                              ? t('Touches {count} components', { count: global.components.length })
                              : t('Affected component count unavailable')}
                          </span>
                          {global.feeders?.length ? (
                            <small>
                              {t('Via')}: {global.feeders.join(', ')}
                            </small>
                          ) : null}
                        </div>
                      ))}
                      {diff.tokens.map((token) => (
                        <div className="cuts-effect-row" key={token.name}>
                          <span className={`cuts-change-mark ${token.change}`}>
                            {token.change === 'added'
                              ? '+'
                              : token.change === 'removed'
                                ? '−'
                                : '~'}
                          </span>
                          <strong className="cuts-token">{token.name}</strong>
                          <span>
                            {t('{count} potential dependents', { count: token.impactedCount })}
                          </span>
                          <button
                            type="button"
                            className="impact-link-btn"
                            onClick={() => onOpenGraph(undefined, token.name)}
                          >
                            <Network size={12} />
                            {t('Explore graph')}
                          </button>
                        </div>
                      ))}
                    </div>
                  )}
                  {diff.impacted.length > 0 && (
                    <details className="cuts-details">
                      <summary>
                        {t('Potentially affected components')} <span>{diff.impacted.length}</span>
                      </summary>
                      <ul className="cuts-impacted">
                        {diff.impacted.map((item) => (
                          <li key={item.id}>
                            <span>
                              <strong>{item.title}</strong>
                              <small className="impact-chain">
                                {item.chain.length ? item.chain.join(' → ') : item.via.join(', ')}
                              </small>
                            </span>
                            <button
                              type="button"
                              className="impact-link-btn"
                              onClick={() => onOpenGraph(item.id)}
                            >
                              <Network size={12} />
                              {t('Explore graph')}
                            </button>
                          </li>
                        ))}
                      </ul>
                    </details>
                  )}
                </section>

                <details className="cuts-details">
                  <summary>
                    {t('Pull requests in this release')}{' '}
                    <span>{diff.summary.prsCount ?? t('Unavailable')}</span>
                  </summary>
                  {diff.prs.length ? (
                    <div className="cuts-pr-list">
                      {diff.prs.map((pr) => (
                        <div className="cuts-pr-row" key={pr.number}>
                          <GitPullRequest size={15} />
                          <span className="cuts-pr-title">{pr.title}</span>
                          <span className="impact-mono">#{pr.number}</span>
                          <span className={`ic-pill ${riskTone(pr.risk)}`}>
                            {t(riskLabelKey(pr.risk))}
                          </span>
                          {trackedPrNumbers.has(pr.number) ? (
                            <button
                              type="button"
                              className="impact-link-btn"
                              onClick={() => onSelectPr(pr.number)}
                            >
                              {t('Review')}
                            </button>
                          ) : pr.prUrl && /^https?:\/\//i.test(pr.prUrl) ? (
                            <a
                              href={pr.prUrl}
                              target="_blank"
                              rel="noopener noreferrer"
                              className="impact-link-btn"
                            >
                              {t('Open PR')} <ExternalLink size={12} />
                            </a>
                          ) : null}
                        </div>
                      ))}
                    </div>
                  ) : (
                    <p className="cuts-detail-empty">
                      {t(
                        diff.summary.prsCount === 0
                          ? 'No PRs in this range.'
                          : 'PR details are unavailable for this release comparison.',
                      )}
                    </p>
                  )}
                </details>
                <details className="cuts-details">
                  <summary>{t('Technical details')}</summary>
                  <div className="cuts-history-meta">
                    {diff.summary.commitsCount !== null && (
                      <span>{t('{count} commits', { count: diff.summary.commitsCount })}</span>
                    )}
                    {diff.summary.authorsCount !== null && (
                      <span>{t('{count} authors', { count: diff.summary.authorsCount })}</span>
                    )}
                    {diff.summary.tokensChanged !== null && (
                      <span>
                        {t('{count} tokens changed', { count: diff.summary.tokensChanged })}
                      </span>
                    )}
                    {diff.summary.internalImpacted !== null &&
                      diff.summary.pagesImpacted !== null && (
                        <span>
                          {t('{count} potentially affected', {
                            count: diff.summary.internalImpacted + diff.summary.pagesImpacted,
                          })}
                        </span>
                      )}
                  </div>
                </details>
              </>
            )}
          </>
        )}
      </div>
    </div>
  );
};
