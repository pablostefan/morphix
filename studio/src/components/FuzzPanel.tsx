import type { FuzzReport } from '../lib/fuzzReport';
import { useT } from '../lib/i18n';

const scenarios = ['stress', 'narrow + large text', 'narrow', 'large text', 'long text', 'long text, narrow', 'empty', 'min', 'max'];
const kinds = { overflow: 'Content overflow', layout: 'Layout error', exception: 'Flutter exception' };

export function FuzzPanel({ report, id, stories, failed }: {
  report: FuzzReport | null;
  id: string;
  stories: { id: string; name: string }[];
  failed?: boolean;
}) {
  const t = useT();
  const results = Object.entries(report?.components[id]?.stories ?? {});
  if (!report || failed || !results.length) {
    return <div className="inspector-empty">{t(failed ? 'Visual limit tests failed to run.' : 'Visual limit results unavailable.')}</div>;
  }
  const partial = !report.done || report.truncated || report.comparison === 'partial'
    || results.some(([, story]) => story.skippedCases);
  const comparable = !partial && report.comparison === 'available';
  return <div className="fuzz-panel">
    {!comparable && <div className="inspector-scenarios">
      <strong>{t('No comparison')}</strong>
      <p>{t(partial ? 'Test coverage is incomplete.' : 'No compatible baseline is available.')}</p>
    </div>}
    {results.map(([key, story]) => <section className="inspector-scenarios" key={key}>
      <strong>{stories.find(s => s.id === key)?.name ?? key}</strong>
      <p>{t('Cases run: {count}', { count: story.cases })}</p>
      {!!story.skippedCases && <p>{t('Skipped cases: {count}', { count: story.skippedCases })}</p>}
      {story.invalid > 0 && <p>{t('Invalid inputs: {count}', { count: story.invalid })}</p>}
      {!story.findings.length && story.cases > story.invalid && <p>{t('No issues in the tested cases.')}</p>}
      {story.findings.map((item, i) => {
        const status = comparable ? item.status : 'unknown';
        const { label, width, textScale } = item.example;
        const split = label.indexOf(': ') + 1;
        const prefix = split ? split + 1 : 0;
        const value = label.slice(prefix);
        const scenario = label === 'default' ? t('Default case') : scenarios.includes(value) ? label.slice(0, prefix) + t(value) : label;
        return <article key={i}>
          <strong>{t(kinds[item.kind])}</strong>
          <p>{t(status === 'new' ? 'New finding' : status === 'existing' ? 'Pre-existing' : 'No comparison')}
            {' · '}{t('Affected cases: {count}', { count: item.cases })}</p>
          <p>{scenario} · {width} px · {t('Text scale: {scale}×', { scale: textScale })}</p>
          <p>{item.message}</p>
          {item.location && <p><code>{item.location}</code></p>}
        </article>;
      })}
    </section>)}
  </div>;
}
