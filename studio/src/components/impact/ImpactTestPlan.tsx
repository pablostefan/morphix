import { ChevronRight, ListChecks } from 'lucide-react';
import { useT, type TFn } from '../../lib/i18n';
import { buildTestPlan, type Recommendation } from '../../lib/testPlan';
import type { ImpactCutDiff, ImpactPrDetail } from '../../types/morphix';
import type { SupportSource } from './useSupportSource';

function instruction(item: Recommendation, t: TFn) {
  if (item.global) return t('Compare screens using this style in light and dark themes.');
  if (item.change === 'removed') return t('Check that consumers use the replacement and still open correctly.');
  if (item.kind === 'flow') return t('Complete the journey, go back a step and try again.');
  if (item.journey) return t('Open the screen and check its main action and return navigation.');
  if (item.change === 'added') return t('Check the initial state, interactions and accessible name.');
  if (item.dependency?.via.length) {
    return t('Check layout and interaction where {components} appear.', { components: item.dependency.via.join(', ') });
  }
  if (item.change) return t('Compare states before and after the change and check interactions.');
  return t('Exercise the affected component in context and check layout and interaction.');
}

function evidence(item: Recommendation, t: TFn) {
  if (item.global) return t('Shared theme or token changed');
  const reasons: string[] = [];
  if (item.change) reasons.push(t(item.change === 'removed' ? 'Removed' : item.change === 'added' ? 'Added' : 'Modified'));
  if (item.journey) reasons.push(t('Screen or flow'));
  const dep = item.dependency;
  if (dep) {
    reasons.push(t(dep.uncertain ? 'Possible dependency' : dep.depth > 1 ? 'Indirect dependency' : 'Direct dependency'));
    if (dep.chain.length) reasons.push(dep.chain.join(' → '));
    else if (dep.via.length) reasons.push(dep.via.join(', '));
  }
  return reasons.join(' · ');
}

export function ImpactTestPlan({ report, support }: {
  report: ImpactPrDetail | ImpactCutDiff;
  support: SupportSource;
}) {
  const t = useT();
  const plan = buildTestPlan(report, typeof support === 'object' ? support.issues : []);
  const high = plan.filter((item) => item.priority === 'high').length;
  const priorities = { high: t('High priority'), medium: t('Medium priority'), low: t('Low priority') };
  return (
    <details className="impact-card test-plan">
      <summary className="impact-card-head">
        <span className="impact-card-title"><ListChecks size={16} />{t('Test plan')} · {plan.length}</span>
        <span className="impact-page-sub">
          {high > 0 && t('{count} high priority', { count: high })}
          <ChevronRight size={15} />
        </span>
      </summary>
      <div className="test-plan-note">
        {plan.length ? t('Suggested checks based on potential impact. No tests have been run.')
          : t('Not enough change data to suggest checks.')}
        {typeof support === 'object' && support.local && <div>{t('Local support history applies only to this Studio session.')}</div>}
        {support === 'error' && <div role="status">{t('Support history unavailable. Priorities use change data only.')}</div>}
        {support === undefined && <div role="status">{t('Loading support history…')}</div>}
      </div>
      <ol>
        {plan.map((item) => (
          <li key={item.id}>
            <div className="impact-card-title">
              <span className={`ic-pill ${item.priority === 'high' ? 'warning' : 'neutral'}`}>{priorities[item.priority]}</span>
              {item.title || item.id}
            </div>
            <p>{instruction(item, t)}</p>
            <small>{evidence(item, t)}</small>
            {item.issues.map((issue) => (
              <p key={issue.id}>{t('Retest confirmed case {id}', { id: issue.id })} · {issue.scenario}</p>
            ))}
          </li>
        ))}
      </ol>
    </details>
  );
}
