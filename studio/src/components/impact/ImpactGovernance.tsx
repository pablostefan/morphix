import { useEffect, useState } from 'react';
import { useT } from '../../lib/i18n';
import { fetchJsonSafe } from '../../lib/manifestLoader';
import {
  parseGovernanceHistory,
  type GovernanceHistory,
  type GovernanceRule,
} from '../../lib/governanceReport';
const ruleNames: Record<GovernanceRule, string> = {
  color: 'Color literal',
  spacing: 'Spacing literal',
  style: 'Text style literal',
  equivalent: 'Equivalent component',
};
const signed = (value: number) => (value > 0 ? `+${value}` : String(value));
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
      {(report.scope || report.baseLabel) && (
        <p>
          {report.scope && (
            <>
              {t('Scope')}: <code>{report.scope}</code>
            </>
          )}
          {report.scope && report.baseLabel && ' · '}
          {report.baseLabel && (
            <>
              {t('Compared with')}: <code>{report.baseLabel}</code>
            </>
          )}
        </p>
      )}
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
      <h3>{t('Adoption by module')}</h3>
      {modules.map((item) => (
        <article key={item.path}>
          <header>
            <h3>
              <code>{item.path}</code>
            </h3>
            <span>
              {t('Usages')}: {item.usages}
              {item.delta && ` (${signed(item.delta.usages)})`}
            </span>
            <span>
              {t('Candidates')}: {item.candidates}
              {item.delta && ` (${signed(item.delta.candidates)})`}
            </span>
            <span>
              {t('Files')}: {item.files}
            </span>
          </header>
        </article>
      ))}
      <h3>{t('Findings')}</h3>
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
