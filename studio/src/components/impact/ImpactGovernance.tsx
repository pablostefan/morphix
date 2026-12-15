import { useEffect, useMemo, useState } from 'react';
import { governanceDiff } from '../../lib/governanceDiff';
import { useT } from '../../lib/i18n';
import { fetchJsonSafe } from '../../lib/manifestLoader';
import {
  parseGovernanceHistory,
  type GovernanceHistory,
  type GovernanceRule,
  type GovernanceReport,
} from '../../lib/governanceReport';
const ruleNames: Record<GovernanceRule, string> = {
  color: 'Color literal',
  spacing: 'Spacing literal',
  style: 'Text style literal',
  equivalent: 'Equivalent component',
  deprecated: 'Deprecated API',
};
function moduleMetrics(report: GovernanceReport) {
  const metrics = new Map(report.modules.map(item => [item.path, {
    usages: item.usages, equivalent: item.candidates, deprecated: item.deprecated, color: 0, spacing: 0, style: 0,
  }]));
  for (const finding of report.findings) {
    const counts = metrics.get(finding.module);
    if (counts && finding.rule !== 'equivalent' && finding.rule !== 'deprecated') counts[finding.rule]++;
  }
  return metrics;
}

const indicators = [
  ['usages', 'DS usages'],
  ['equivalent', 'Possible equivalents'],
  ['deprecated', 'Deprecated usages'],
  ['color', 'Literal colors'],
  ['spacing', 'Literal spacing'],
  ['style', 'Literal text styles'],
] as const;

interface GovernanceProps {
  branch: string;
  url: string;
  prUrl: string;
  baseSha?: string;
  headSha?: string;
}

const statusLabels = { new: 'New finding', existing: 'Pre-existing', resolved: 'Resolved finding' };

export function ImpactGovernance({ branch, url, prUrl, baseSha, headSha }: GovernanceProps) {
  const t = useT();
  const [sources, setSources] = useState<{
    releases: GovernanceHistory | null;
    pr: GovernanceHistory | null;
    hasPrData: boolean;
  }>();
  const [showReleases, setShowReleases] = useState(false);
  useEffect(() => {
    let active = true;
    Promise.all([fetchJsonSafe(url), fetchJsonSafe(prUrl)]).then(([history, comparison]) => {
      if (active) setSources({
        releases: parseGovernanceHistory(history),
        pr: parseGovernanceHistory(comparison),
        hasPrData: comparison !== null,
      });
    });
    return () => { active = false; };
  }, [url, prUrl]);
  if (!sources) return <div className="impact-empty" role="status">{t('Loading governance report…')}</div>;
  const { pr, releases } = sources;
  const validPr = pr?.reports.length === 2 &&
    pr.reports.every(item => /^[a-f0-9]{40}$/i.test(item.label)) &&
    (!baseSha || pr.reports[0].label === baseSha) &&
    (!headSha || pr.reports[1].label === headSha);
  const isPr = !!validPr && !(showReleases && releases);
  const history = isPr ? pr : releases;
  if (!history) return (
    <div className="impact-empty" role="status">
      <h3>{t('Governance report unavailable')}</h3>
      <p>{t('No valid governance report was found for this preview.')}</p>
      <code>{branch}</code>
    </div>
  );
  return (
    <section className="analytics-view governance-view">
      <header>
        <h2>{t('Design system governance')}</h2>
        <code className="impact-mode-pill">{branch}</code>
        {validPr && releases && (
          <div className="segmented" role="group" aria-label={t('Governance source')}>
            <button type="button" className={isPr ? 'seg-btn active' : 'seg-btn'} aria-pressed={isPr}
              onClick={() => setShowReleases(false)}>{t('Current PR')}</button>
            <button type="button" className={isPr ? 'seg-btn' : 'seg-btn active'} aria-pressed={!isPr}
              onClick={() => setShowReleases(true)}>{t('RC history')}</button>
          </div>
        )}
      </header>
      {sources.hasPrData && !validPr && <p role="status">{t('PR comparison unavailable. Showing RC history.')}</p>}
      <GovernanceDetails key={isPr ? 'pr' : 'rc'} history={history} isPr={isPr} />
    </section>
  );
}

function GovernanceDetails({ history, isPr }: { history: GovernanceHistory; isPr: boolean }) {
  const t = useT();
  const [status, setStatus] = useState(isPr ? 'new' : 'all');
  const [limit, setLimit] = useState(100);
  const [selected, setSelected] = useState<number>();
  const [module, setModule] = useState('');
  const [rule, setRule] = useState('');
  const [team, setTeam] = useState('');
  const index = selected ?? history.reports.length - 1;
  const report = history.reports[index];
  const current = moduleMetrics(report);
  const previous = index > 0 ? moduleMetrics(history.reports[index - 1]) : undefined;
  const teams = [...new Set(report.modules.map((item) => item.team).filter((item): item is string => item !== undefined))].sort();
  const teamMatches = (item: typeof report.modules[number]) =>
    !team || (team === 'unassigned' ? item.team === undefined : 'team:' + item.team === team);
  const modules = report.modules.filter((item) => (!module || item.path === module) && teamMatches(item));
  const owners = new Map(modules.map(item => [item.path, item.team]));
  const rows = useMemo(() => isPr
    ? governanceDiff(history.reports[0], report)
    : report.findings.map(finding => ({ finding, status: null })), [history, isPr, report]);
  const findings = rows.filter(
    (item) => owners.has(item.finding.module) && (!rule || item.finding.rule === rule)
      && (status === 'all' || item.status === status),
  );
  const grouped = new Map<string | undefined, typeof modules>();
  for (const item of modules) grouped.set(item.team, [...(grouped.get(item.team) ?? []), item]);
  const findingsPanel = (
    <>
      <div className="governance-filters governance-findings">
        <h3>{t('Findings')} ({findings.length})</h3>
        {isPr && <div className="segmented" role="group" aria-label={t('Finding status')}>
          {([['new', 'New findings'], ['resolved', 'Resolved findings'], ['all', 'All findings']] as const).map(([id, label]) =>
            <button key={id} type="button" className={status === id ? 'seg-btn active' : 'seg-btn'}
              aria-pressed={status === id} onClick={() => { setStatus(id); setLimit(100); }}>{t(label)}</button>
          )}
        </div>}
        <label>
          {t('Rule')}
          <select
            className="impact-select"
            value={rule}
            onChange={(event) => {
              setRule(event.target.value);
              setLimit(100);
            }}
          >
            <option value="">{t('All rules')}</option>
            {Object.entries(ruleNames).filter(([key]) => key !== 'deprecated' || report.modules[0].deprecated !== undefined).map(([key, name]) => (
              <option key={key} value={key}>
                {t(name)}
              </option>
            ))}
          </select>
        </label>
      </div>
      <p>{t('Literal values and equivalent components are potential opportunities for review.')}</p>
      {isPr && status !== 'new' && <p>{t('Resolved locations refer to the base commit.')}</p>}
      {findings.length ? (
        <article>
          <ul>
            {findings.slice(0, limit).map(({ finding: item, status: state }, i) => (
              <li key={i}>
                {state && <>
                  <strong className={state === 'resolved' ? 'gov-positive' : state === 'new' ? 'gov-negative' : undefined}>
                    {t(statusLabels[state])}
                  </strong>
                  <span>{owners.get(item.module) ?? t('Unassigned')}</span>
                </>}
                <code>
                  {item.file}:{item.line}:{item.column}
                </code>
                <span>{t(ruleNames[item.rule])}</span>
                <span>
                  <code>{item.value}</code>
                  {item.replacement && (
                    <>
                      {' '}
                      → <code>{item.replacement}</code>
                    </>
                  )}
                </span>
              </li>
            ))}
          </ul>
        </article>
      ) : (
        <p>{t('No findings match these filters.')}</p>
      )}
      {findings.length > limit && (
        <button type="button" className="action-btn" onClick={() => setLimit(limit + 100)}>
          {t('Show more findings')}
        </button>
      )}
    </>
  );
  return (
    <>
      {isPr && <p>{t('Current PR')} · <code>{report.baseLabel?.slice(0, 8)} → {report.label.slice(0, 8)}</code></p>}
      {report.scope && <p>{t('Scope')}: <code>{report.scope}</code></p>}
      <div className="governance-filters">
        {!isPr && <label>
          {t('Release candidate')}
          <select
            className="impact-select"
            value={index}
            onChange={(event) => {
              setSelected(Number(event.target.value));
              setLimit(100);
            }}
          >
            {history.reports.map((item, i) => (
              <option key={i} value={i}>
                {item.label}
              </option>
            ))}
          </select>
        </label>}
        <label>
          {t('Module')}
          <select
            className="impact-select"
            value={module}
            onChange={(event) => {
              setModule(event.target.value);
              setLimit(100);
            }}
          >
            <option value="">{t('All modules')}</option>
            {report.modules.map((item) => (
              <option key={item.path} value={item.path}>
                {item.path}
              </option>
            ))}
          </select>
        </label>
        <label>
          {t('Team')}
          <select className="impact-select" value={team} onChange={(event) => { setTeam(event.target.value); setLimit(100); }}>
            <option value="">{t('All teams')}</option>
            {teams.map((name) => <option key={name} value={'team:' + name}>{name}</option>)}
            {report.modules.some((item) => item.team === undefined) && <option value="unassigned">{t('Unassigned')}</option>}
          </select>
        </label>
      </div>
      {isPr && findingsPanel}
      <h3>{t('Summary by team')}</h3>
      {[...grouped].map(([name, items]) => {
        const counts = items.map((item) => current.get(item.path)!);
        const sum = (key: 'usages' | 'equivalent' | 'color' | 'spacing' | 'style') => counts.reduce((total, item) => total + item[key], 0);
        return <article className="governance-team" key={name === undefined ? 'unassigned' : 'team:' + name}>
          <header><h3>{name ?? t('Unassigned')}</h3></header>
          <dl className="governance-metrics">
            {([
              ['DS usages', sum('usages')],
              ['Deprecated usages', counts[0]?.deprecated === undefined ? undefined : counts.reduce((total, item) => total + (item.deprecated ?? 0), 0)],
              ['Possible equivalents', sum('equivalent')],
              ['Total literals', sum('color') + sum('spacing') + sum('style')],
            ] as const).map(([label, value]) => value === undefined ? null : <div key={label}><dt>{t(label)}</dt><dd><strong>{value}</strong></dd></div>)}
          </dl>
        </article>;
      })}
      <h3>{t('Adoption by module')}</h3>
      {!isPr && <p>
        {report.baseLabel
          ? t('From {base} to {current}. Changes are shown next to the current count.', {
              base: report.baseLabel, current: report.label,
            })
          : t('First release in this history. No earlier data to compare.')}
      </p>}
      {modules.map((item) => {
        const before = previous?.get(item.path);
        const after = current.get(item.path)!;
        return (
          <article className="governance-module" key={item.path}>
            <header>
              <h3><code>{item.path}</code></h3>
              <span>{t('Files')}: {item.files}</span>
            </header>
            <dl className="governance-metrics">
              {indicators.map(([key, label]) => {
                const value = after[key];
                if (value === undefined) return null;
                const previousValue = before?.[key];
                const delta = previousValue !== undefined ? value - previousValue : 0;
                const improved = key === 'usages' ? delta > 0 : delta < 0;
                return (
                  <div key={key}>
                    <dt>{t(label)}</dt>
                    <dd>
                      {previousValue !== undefined && <span>{previousValue} → </span>}
                      <strong>{value}</strong>
                      {delta !== 0 && (
                        <span className={improved ? 'gov-positive' : 'gov-negative'}>
                          {delta > 0 ? '+' : ''}{delta}
                        </span>
                      )}
                    </dd>
                  </div>
                );
              })}
            </dl>
          </article>
        );
      })}
      {!isPr && findingsPanel}
    </>
  );
}
