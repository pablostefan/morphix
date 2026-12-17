import { CircleAlert, CircleCheck, ChevronRight, FileCode2, Folder, Users } from 'lucide-react';
import { PlaygroundChoice } from '../PlaygroundChoice';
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
  const files = new Map<string, typeof findings>();
  for (const row of findings.slice(0, limit)) {
    const path = row.finding.file;
    if (!files.has(path)) files.set(path, []);
    files.get(path)!.push(row);
  }
  const findingsPanel = (
    <>
      <div className="governance-filters governance-findings">
        <h3>{t('Findings')} <span className="impact-mode-pill">{findings.length}</span></h3>
        {isPr && <div className="segmented" role="group" aria-label={t('Finding status')}>
          {([['new', 'New findings'], ['resolved', 'Resolved findings'], ['all', 'All findings']] as const).map(([id, label]) =>
            <button key={id} type="button" className={status === id ? 'seg-btn active' : 'seg-btn'}
              aria-pressed={status === id} onClick={() => { setStatus(id); setLimit(100); }}>{t(label)}</button>
          )}
        </div>}
        <div>
          {t('Rule')}
          <PlaygroundChoice label={t('Rule')} value={rule} onChange={value => { setRule(value); setLimit(100); }}
            options={[{ value: '', label: t('All rules') }, ...Object.entries(ruleNames).filter(([key]) => key !== 'deprecated' || report.modules[0].deprecated !== undefined).map(([value, name]) => ({ value, label: t(name) }))]} />
        </div>
      </div>
      {isPr && status !== 'new' && <p>{t('Resolved locations refer to the base commit.')}</p>}
      {findings.length ? (
        <div className="gov-list">
          {[...files].map(([file, entries]) => (
            <details key={file} open>
              <summary>
                <ChevronRight size={15} /><FileCode2 size={16} />
                <code>{file}</code>
                <span className="impact-mode-pill">{entries.length}</span>
              </summary>
              <ul>
                {entries.map(({ finding: item, status: state }, i) => (
                  <li key={i}>
                    <span className="gov-location" title={file + ':' + item.line + ':' + item.column}>
                      {t('Line {line}, col. {column}', { line: item.line, column: item.column })}
                    </span>
                    <span className="gov-rule" data-resolved={state === 'resolved'}>
                      {state === 'resolved' ? <CircleCheck size={14} aria-hidden="true" /> : <CircleAlert size={14} aria-hidden="true" />}
                      {t(ruleNames[item.rule])}
                    </span>
                    <span>
                      <code>{item.value}</code>
                      {item.replacement && <> → <code>{item.replacement}</code></>}
                    </span>
                    {state && <span className="gov-status">
                      {owners.get(item.module) ?? t('Unassigned')}
                      <strong className={state === 'resolved' ? 'gov-positive' : state === 'new' ? 'gov-negative' : undefined}>
                        {t(statusLabels[state])}
                      </strong>
                    </span>}
                  </li>
                ))}
              </ul>
            </details>
          ))}
        </div>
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
      <p>{t('Check where a design system component or token could replace a local value or implementation.')}</p>
      <div className="governance-filters">
        {!isPr && <div>
          {t('Release candidate')}
          <PlaygroundChoice label={t('Release candidate')} value={String(index)} onChange={value => { setSelected(Number(value)); setLimit(100); }}
            options={history.reports.map((item, i) => ({ value: String(i), label: item.label }))} />
        </div>}
        <div>
          {t('Module')}
          <PlaygroundChoice label={t('Module')} value={module} onChange={value => { setModule(value); setLimit(100); }}
            options={[{ value: '', label: t('All modules') }, ...report.modules.map(item => ({ value: item.path, label: item.path }))]} />
        </div>
        <div>
          {t('Team')}
          <PlaygroundChoice label={t('Team')} value={team} onChange={value => { setTeam(value); setLimit(100); }}
            options={[{ value: '', label: t('All teams') }, ...teams.map(name => ({ value: 'team:' + name, label: name })), ...(report.modules.some(item => item.team === undefined) ? [{ value: 'unassigned', label: t('Unassigned') }] : [])]} />
        </div>
      </div>
      {findingsPanel}
      <h3>{t('Adoption by module')}</h3>
      {!isPr && <p>
        {report.baseLabel
          ? t('From {base} to {current}. Changes are shown next to the current count.', {
              base: report.baseLabel, current: report.label,
            })
          : t('First release in this history. No earlier data to compare.')}
      </p>}
      <div className="gov-list">
        {modules.map((item) => {
          const before = previous?.get(item.path);
          const after = current.get(item.path)!;
          const changed = indicators.some(([key]) =>
            before?.[key] !== undefined && after[key] !== undefined && before[key] !== after[key]);
          return (
            <details className="governance-module" key={item.path} open={changed}>
              <summary>
                <ChevronRight size={15} /><Folder size={16} />
                <code>{item.path}</code>
                {before && <span className="impact-mode-pill">{changed ? t('Metrics changed') : t('Unchanged')}</span>}
                <span>{t('Files')}: {item.files}</span>
              </summary>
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
                        {delta !== 0 && <span>{previousValue} → </span>}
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
            </details>
          );
        })}
      </div>
      <details className="gov-teams">
        <summary><ChevronRight size={15} /><Users size={16} />{t('Summary by team')}</summary>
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
      </details>
    </>
  );
}
