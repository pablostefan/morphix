import { useEffect, useState } from 'react';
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
};
function moduleMetrics(report: GovernanceReport) {
  const metrics = new Map(report.modules.map(item => [item.path, {
    usages: item.usages, equivalent: item.candidates, color: 0, spacing: 0, style: 0,
  }]));
  for (const finding of report.findings) {
    const counts = metrics.get(finding.module);
    if (counts && finding.rule !== 'equivalent') counts[finding.rule]++;
  }
  return metrics;
}

const indicators = [
  ['usages', 'DS usages'],
  ['equivalent', 'Possible equivalents'],
  ['color', 'Literal colors'],
  ['spacing', 'Literal spacing'],
  ['style', 'Literal text styles'],
] as const;

export function ImpactGovernance({ branch, url }: { branch: string; url: string }) {
  const t = useT();
  const [history, setHistory] = useState<GovernanceHistory | null>();
  const [limit, setLimit] = useState(100);
  const [selected, setSelected] = useState<number>();
  const [module, setModule] = useState('');
  const [rule, setRule] = useState('');
  useEffect(() => {
    let active = true;
    fetchJsonSafe(url).then((data) => {
      if (active) setHistory(parseGovernanceHistory(data));
    });
    return () => {
      active = false;
    };
  }, [url]);
  if (history === undefined)
    return (
      <div className="impact-empty" role="status">
        {t('Loading governance report…')}
      </div>
    );
  if (!history)
    return (
      <div className="impact-empty" role="status">
        <h3>{t('Governance report unavailable')}</h3>
        <p>{t('No valid governance report was found for this preview.')}</p>
        <code>{branch}</code>
      </div>
    );
  const index = selected ?? history.reports.length - 1;
  const report = history.reports[index];
  const current = moduleMetrics(report);
  const previous = index > 0 ? moduleMetrics(history.reports[index - 1]) : undefined;
  const modules = report.modules.filter((item) => !module || item.path === module);
  const findings = report.findings.filter(
    (item) => (!module || item.module === module) && (!rule || item.rule === rule),
  );
  return (
    <section className="analytics-view governance-view">
      <header>
        <h2>{t('Design system governance')}</h2>
        <code className="impact-mode-pill">{branch}</code>
      </header>
      {report.scope && <p>{t('Scope')}: <code>{report.scope}</code></p>}
      <div className="governance-filters">
        <label>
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
        </label>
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
      </div>
      <h3>{t('Adoption by module')}</h3>
      <p>
        {report.baseLabel
          ? t('From {base} to {current}. Changes are shown next to the current count.', {
              base: report.baseLabel, current: report.label,
            })
          : t('First release in this history. No earlier data to compare.')}
      </p>
      {modules.map((item) => {
        const before = previous?.get(item.path);
        const after = current.get(item.path)!;
        return (
          <article key={item.path}>
            <header>
              <h3><code>{item.path}</code></h3>
              <span>{t('Files')}: {item.files}</span>
            </header>
            <dl className="governance-metrics">
              {indicators.map(([key, label]) => {
                const value = after[key];
                const delta = before ? value - before[key] : 0;
                const improved = key === 'usages' ? delta > 0 : delta < 0;
                return (
                  <div key={key}>
                    <dt>{t(label)}</dt>
                    <dd>
                      {before && <span>{before[key]} → </span>}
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
      <div className="governance-filters governance-findings">
        <h3>{t('Findings')} ({findings.length})</h3>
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
            {Object.entries(ruleNames).map(([key, name]) => (
              <option key={key} value={key}>
                {t(name)}
              </option>
            ))}
          </select>
        </label>
      </div>
      <p>{t('Literal values and equivalent components are potential opportunities for review.')}</p>
      {findings.length ? (
        <article>
          <ul>
            {findings.slice(0, limit).map((item, i) => (
              <li key={i}>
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
    </section>
  );
}
