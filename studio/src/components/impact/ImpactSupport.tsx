import { useRef, useState } from 'react';
import { ExternalLink, Network, Search } from 'lucide-react';
import { useT } from '../../lib/i18n';
import type { SupportSource } from './useSupportSource';
import { findRegressionEvidence, parseSupportFile, summarizeSupport, type SupportFile } from '../../lib/support';
import type { ImpactIndex } from '../../types/morphix';

export interface SupportFilters { query: string; status: string; component: string; cut: string }

interface Props {
  filters: SupportFilters;
  onFilters: (filters?: SupportFilters) => void;
  index: ImpactIndex;
  source: SupportSource;
  onImport: (support?: SupportFile) => void;
  onGraph: (component: string) => void;
  onPr: (number: string) => void;
  onCut: (from: string | undefined, to: string) => void;
}

export function ImpactSupport({ index, source, filters, onFilters, onImport, onGraph, onPr, onCut }: Props) {
  const t = useT();
  const file = useRef<HTMLInputElement>(null);
  const [invalid, setInvalid] = useState(false);
  const { query, status, component, cut } = filters;

  const { issues, local } = typeof source === 'object' ? source : { issues: [] };
  const summary = summarizeSupport(issues);
  const cuts = new Map(index.cuts.map((item) => [item.id, item]));
  const prs = new Set(index.prs.map((item) => item.number));
  const labels = {
    pending: t('Awaiting triage'),
    confirmed: t('Confirmed defect'),
    excluded: t('Outside the design system'),
  };
  const tones = { pending: 'warning', confirmed: 'danger', excluded: 'neutral' };
  const search = query.trim().toLowerCase();
  const rows = issues.filter((item) =>
    (!status || item.status === status) &&
    (!component || item.componentId === component) &&
    (!cut || item.cutId === cut) &&
    [item.id, item.componentId, item.scenario, item.fixPr && '#' + item.fixPr,
      item.cutId && (cuts.get(item.cutId)?.label ?? item.cutId)]
      .some((value) => value?.toLowerCase().includes(search)),
  );

  async function importFile(input: HTMLInputElement) {
    const selected = input.files?.[0];
    if (!selected) return;
    input.value = '';
    try {
      const parsed = parseSupportFile(JSON.parse(await selected.text()), index.teamScope);
      setInvalid(false);
      onImport(parsed);
    } catch {
      setInvalid(true);
    }
  }

  return (
    <div className="impact-scroll">
      <div className="impact-container">
        <header className="impact-page-head">
          <div className="impact-page-title-wrap">
            <h1 className="impact-page-title">{t('Support requests')}</h1>
            <p className="impact-page-sub">
              {local ? t('Local file · visible only in this session') : t('Only confirmed defects count toward component and release totals.')}
            </p>
          </div>
          <div className="impact-page-actions">
            {local && <button className="text-btn" onClick={() => {
              setInvalid(false);
              onImport();
            }}>{t('Close local file')}</button>}
            <input hidden type="file" accept=".json,application/json" ref={file}
              onChange={(event) => void importFile(event.currentTarget)} />
            <button className="impact-chip" onClick={() => file.current?.click()}>{t('Open local JSON')}</button>
          </div>
        </header>
        {invalid && <p role="alert">{t('Invalid support file or team mismatch. The previous list was kept.')}</p>}
        {source === undefined ? <p role="status">{t('Loading…')}</p>
          : source === 'error' ? <p role="alert">{t('Could not read the support list for this team.')}</p>
          : !issues.length ? <p className="impact-empty">{t('No requests here yet. Open a local support.json file or publish it next to the impact index.')}</p>
          : <>
            <div className="impact-toolbar">
              <label className="impact-search-wrap">
                <Search size={14} />
                <input type="search" className="impact-search-input" aria-label={t('Search requests')}
                  placeholder={t('Search requests')} value={query} onChange={(event) => onFilters({ ...filters, query: event.target.value })} />
              </label>
              <select className="impact-select" aria-label={t('Status')} value={status} onChange={(event) => onFilters({ ...filters, status: event.target.value })}>
                <option value="">{t('All statuses')}</option>
                {Object.entries(labels).map(([key, label]) => <option key={key} value={key}>{label}</option>)}
              </select>
              <select className="impact-select" aria-label={t('Defects by component')} value={component} onChange={(event) => onFilters({ ...filters, component: event.target.value })}>
                <option value="">{t('Defects by component')}</option>
                {[...new Set(issues.map((item) => item.componentId))].sort((a, b) =>
                  (summary.byComponent.get(b) ?? 0) - (summary.byComponent.get(a) ?? 0)
                ).map((id) => <option key={id} value={id}>{id} · {summary.byComponent.get(id) ?? 0}</option>)}
              </select>
              <select className="impact-select" aria-label={t('Fixes by version')} value={cut} onChange={(event) => onFilters({ ...filters, cut: event.target.value })}>
                <option value="">{t('Fixes by version')}</option>
                {[...summary.byCut].map(([id, count]) => <option key={id} value={id}>{cuts.get(id)?.label ?? id} · {count}</option>)}
              </select>
              {(query || component || cut || status) && <button className="text-btn" onClick={() => onFilters()}>{t('Clear filters')}</button>}
            </div>
            <section className="impact-card">
              <div className="impact-card-head">
                <h2 className="impact-card-title">{t('Requests shown · {count}', { count: rows.length })}</h2>
                <span className="impact-page-sub">{t('Confirmed defects in total · {count}', { count: summary.confirmed })}</span>
              </div>
              <div className="impact-table-wrap">
                <table className="impact-table support-table">
                  <thead><tr>
                    <th>{t('Request')}</th><th>{t('Component')}</th><th>{t('Status')}</th><th>{t('Fix PR')}</th><th>{t('Delivered in')}</th><th>{t('Regression test')}</th>
                  </tr></thead>
                  <tbody>{rows.map((item) => {
                    const version = item.cutId ? cuts.get(item.cutId) : undefined;
                    const evidence = item.status === 'confirmed' && typeof source === 'object'
                      ? findRegressionEvidence(item, source.regressions)
                      : undefined;
                    return <tr key={item.id}>
                      <td>{item.url ? <a href={item.url} target="_blank" rel="noopener noreferrer">{item.id} <ExternalLink size={12} /></a> : item.id}
                        <div>{item.scenario}</div></td>
                      <td><button className="text-btn" onClick={() => onGraph(item.componentId)} title={t('Open graph')}>
                        <Network size={13} /> {item.componentId}
                      </button></td>
                      <td><span className={`ic-pill ${tones[item.status]}`}>{labels[item.status]}</span></td>
                      <td>{item.fixPr && prs.has(item.fixPr)
                        ? <button className="text-btn" onClick={() => onPr(item.fixPr!)}>#{item.fixPr}</button>
                        : item.fixPr ? '#' + item.fixPr : '—'}</td>
                      <td>{version
                        ? <button className="text-btn" onClick={() => onCut(version.previousCutId ?? undefined, version.id)}>{version.label}</button>
                        : item.cutId ?? '—'}</td>
                      <td>{item.status !== 'confirmed' ? '—' : evidence
                        ? <div className="regression-evidence">
                          <span className="ic-pill success">{t('Regression covered')}</span>
                          <div><code>{evidence.testPath}</code></div>
                          <div>{t('Before: failed · After: passed')}</div>
                          <div>{t('Base commit')}: <code title={evidence.baseSha}>{evidence.baseSha.slice(0, 8)}</code></div>
                          <div>{t('Head commit')}: <code title={evidence.headSha}>{evidence.headSha.slice(0, 8)}</code></div>
                        </div>
                        : item.cutId ? <span className="ic-pill neutral">{t('Fixed without proven test coverage')}</span>
                          : <span className="ic-pill warning">{t('Awaiting test')}</span>}</td>
                    </tr>;
                  })}</tbody>
                </table>
              </div>
              {!rows.length && <p className="impact-empty">{t('No matching requests.')}</p>}
            </section>
          </>}
      </div>
    </div>
  );
}
