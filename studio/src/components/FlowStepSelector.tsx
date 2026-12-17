import { PlaygroundChoice } from './PlaygroundChoice';
import { useT } from '../lib/i18n';
import type { flowSteps } from '../lib/flowSteps';

interface Props {
  flow: NonNullable<ReturnType<typeof flowSteps>>;
  storyId: string;
  onSelect: (id: string) => void;
}

export function FlowStepSelector({ flow, storyId, onSelect }: Props) {
  const t = useT();
  const navigating = storyId === flow.navigation.id;
  return (
    <div className="flow-selector">
      <div className="segmented" role="group" aria-label={t('Flow mode')}>
        <button type="button" className={`seg-btn ${navigating ? 'active' : ''}`}
          aria-pressed={navigating} onClick={() => onSelect(flow.navigation.id)}>
          {t('Navigate')}
        </button>
        <button type="button" className={`seg-btn ${!navigating ? 'active' : ''}`}
          aria-pressed={!navigating} onClick={() => navigating && onSelect(flow.steps[0].id)}>
          {t('By step')}
        </button>
      </div>
      {!navigating && (
        <PlaygroundChoice label={t('Flow step')} value={storyId} onChange={onSelect}
          options={flow.steps.map((step, index) => ({ value: step.id, label:
            (step.change === 'removed-step' ? '' : `${index + 1}. `) + step.name +
            (step.change === 'new-step' ? ` · ${t('Added step')}` : step.change === 'removed-step' ? ` · ${t('Removed step')}` : '') }))} />
      )}
    </div>
  );
}
