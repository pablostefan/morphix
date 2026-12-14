import { useEffect, useState } from 'react';
import { CircleCheck, CircleAlert } from 'lucide-react';
import { useT } from '../../lib/i18n';
import { fetchJsonSafe } from '../../lib/manifestLoader';
import { parseAnalyticsReport, type AnalyticsReport } from '../../lib/analyticsReport';

const problems = {
  missingEvent: 'Event not recorded',
  duplicateEvent: 'Event recorded more than once',
  unexpectedEvent: 'Event outside the contract',
  missingProperty: 'Required property missing',
  wrongValue: 'Incorrect property value',
  forbiddenProperty: 'Property not allowed',
};

export function ImpactAnalytics({ branch, url }: { branch: string; url: string }) {
  const t = useT();
  const [report, setReport] = useState<AnalyticsReport | null>();
  useEffect(() => {
    let active = true;
    fetchJsonSafe(url).then((data) => {
      if (active) setReport(parseAnalyticsReport(data));
    });
    return () => { active = false; };
  }, [url]);

  if (report === undefined) return <div className="impact-empty" role="status">{t('Loading event report…')}</div>;
  if (!report) return (
    <div className="impact-empty" role="status">
      <h3>{t('Event report unavailable')}</h3>
      <p>{t('No valid analytics report was found for this preview.')}</p>
      <code>{branch}</code>
    </div>
  );

  const scenarios = [...report.scenarios].sort((a, b) => Number(a.passed) - Number(b.passed));
  return (
    <section className="analytics-view">
      <header>
        <h2>{t('Event validation')}</h2>
        <code className="impact-mode-pill">{branch}</code>
      </header>
      <p>{t('{passed} of {total} scenarios passed', {
        passed: scenarios.filter((item) => item.passed).length, total: scenarios.length,
      })}</p>
      {scenarios.map(({ id, passed, observedEvents, expectedEvents, issues }) => (
        <article key={id}>
          <header>
            <h3>{id}</h3>
            <span>{t('{seen} of {expected} events observed', { seen: observedEvents, expected: expectedEvents })}</span>
            <span className={`ic-pill ${passed ? 'success' : 'danger'}`}>
              {passed ? <CircleCheck size={14} /> : <CircleAlert size={14} />}
              {passed ? t('Events match') : t('Check events')}
            </span>
          </header>
          {issues.length > 0 && (
            <ul>
              {issues.map(({ step, event, property, problem }, index) => (
                <li key={index}>
                  <code>{step ? [step, event, property].filter(Boolean).join(' › ') : t('Unknown step')}</code>
                  {t(problems[problem])}
                </li>
              ))}
            </ul>
          )}
        </article>
      ))}
    </section>
  );
}
