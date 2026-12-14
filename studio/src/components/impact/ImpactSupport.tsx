import { useEffect, useRef, useState } from 'react';
import { ExternalLink, Network, Search } from 'lucide-react';
import { useT } from '../../lib/i18n';
import { fetchSupportSnapshot } from '../../lib/impactLoader';
import { parseSupport, summarizeSupport, type SupportIssue } from '../../lib/support';
import type { ImpactIndex } from '../../types/morphix';

interface Props {
  index: ImpactIndex;
  demo: boolean;
  local?: SupportIssue[];
  onImport: (issues?: SupportIssue[]) => void;
  onGraph: (component: string) => void;
  onPr: (number: string) => void;
  onCut: (from: string | undefined, to: string) => void;
}

export function ImpactSupport({ index, demo, local, onImport, onGraph, onPr, onCut }: Props) {
  const t = useT();
  const file = useRef<HTMLInputElement>(null);
  const [published, setPublished] = useState<SupportIssue[] | 'error'>();
  const [invalid, setInvalid] = useState(false);
  const [query, setQuery] = useState('');
  const [status, setStatus] = useState('');
  const [component, setComponent] = useState('');
  const [cut, setCut] = useState('');

  useEffect(() => {
    if (demo || local) return;
    let active = true;
    fetchSupportSnapshot(index.teamScope).then(
      (result) => { if (active) setPublished(result); },
      () => { if (active) setPublished('error'); },
    );
    return () => { active = false; };
  }, [index, demo, local]);

  const source = local ?? (demo ? [
    { id: '#108', componentId: 'ds_button', scenario: t('Label clipped at large font sizes'), status: 'pending' },
    { id: '#107', componentId: 'ds_badge', scenario: t('Low contrast in dark mode'), status: 'confirmed', fixPr: '41', cutId: 'v1-4-0-rc-2' },
    { id: '#106', componentId: 'ds_badge', scenario: t('Missing label in the warning state'), status: 'confirmed' },
    { id: '#105', componentId: 'ds_card', scenario: t('Spacing overridden by the app'), status: 'excluded' },
  ] satisfies SupportIssue[] : published);
  const issues: SupportIssue[] = Array.isArray(source) ? source : [];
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

  function resetFilters() {
    setQuery('');
    setStatus('');
    setComponent('');
    setCut('');
  }

  async function importFile(input: HTMLInputElement) {
    const selected = input.files?.[0];
    if (!selected) return;
    input.value = '';
    try {
      const parsed = parseSupport(JSON.parse(await selected.text()), index.teamScope);
      resetFilters();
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
            <h2 className="impact-page-title">{t('Support requests')}</h2>
            <p className="impact-page-sub">
              {local ? t('Local file · visible only in this session') : t('Only confirmed defects count toward component and release totals.')}
            </p>
          </div>
          <div className="impact-page-actions">
            {local && <button className="text-btn" onClick={() => {
              resetFilters();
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
                  placeholder={t('Search requests')} value={query} onChange={(event) => setQuery(event.target.value)} />
              </label>
              <select className="impact-select" aria-label={t('Status')} value={status} onChange={(event) => setStatus(event.target.value)}>
                <option value="">{t('All statuses')}</option>
                {Object.entries(labels).map(([key, label]) => <option key={key} value={key}>{label}</option>)}
              </select>
              <select className="impact-select" aria-label={t('Defects by component')} value={component} onChange={(event) => setComponent(event.target.value)}>
                <option value="">{t('Defects by component')}</option>
                {[...new Set(issues.map((item) => item.componentId))].sort((a, b) =>
                  (summary.byComponent.get(b) ?? 0) - (summary.byComponent.get(a) ?? 0)
                ).map((id) => <option key={id} value={id}>{id} · {summary.byComponent.get(id) ?? 0}</option>)}
              </select>
              <select className="impact-select" aria-label={t('Fixes by version')} value={cut} onChange={(event) => setCut(event.target.value)}>
                <option value="">{t('Fixes by version')}</option>
                {[...summary.byCut].map(([id, count]) => <option key={id} value={id}>{cuts.get(id)?.label ?? id} · {count}</option>)}
              </select>
              {(query || component || cut || status) && <button className="text-btn" onClick={resetFilters}>{t('Clear filters')}</button>}
            </div>
            <section className="impact-card">
              <div className="impact-card-head">
                <h3 className="impact-card-title">{t('Requests shown · {count}', { count: rows.length })}</h3>
                <span className="impact-page-sub">{t('Confirmed defects in total · {count}', { count: summary.confirmed })}</span>
              </div>
              <div className="impact-table-wrap">
                <table className="impact-table support-table">
                  <thead><tr>
                    <th>{t('Request')}</th><th>{t('Component')}</th><th>{t('Status')}</th><th>{t('Fix PR')}</th><th>{t('Delivered in')}</th>
                  </tr></thead>
                  <tbody>{rows.map((item) => {
                    const version = item.cutId ? cuts.get(item.cutId) : undefined;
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
