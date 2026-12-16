import { useT } from '../lib/i18n';
import { PlaygroundChoice } from './PlaygroundChoice';
import React from 'react';
import { RotateCcw } from 'lucide-react';
import type { KnobDescriptor, KnobValue, KnobValues } from '../types/morphix';

interface KnobsPanelProps {
  knobs: KnobDescriptor[];
  comparing?: boolean;
  playground?: boolean;
  /** Knob ids exposed by the Base frame; null/undefined = unknown. */
  baseKnobIds?: string[] | null;
  values: KnobValues;
  onChange: (id: string, value: KnobValue) => void;
  onReset: () => void;
}

export const KnobsPanel: React.FC<KnobsPanelProps> = ({
  knobs,
  comparing = false,
  playground = false,
  baseKnobIds,
  values,
  onChange,
  onReset,
}) => {
  const t = useT();
  const showIdTag = (knob: KnobDescriptor) =>
    !knob.label.toLowerCase().includes(knob.id.toLowerCase());
  const hasOverrides = Object.keys(values).length > 0;
  const missingInBase = baseKnobIds
    ? knobs.filter((k) => !baseKnobIds.includes(k.id))
    : [];
  const unknownToHead = baseKnobIds
    ? baseKnobIds.filter((id) => !knobs.some((k) => k.id === id))
    : [];

  return (
    <div className="knobs-panel" aria-label={t('Props')}>
      <div className="knobs-header">
        <span className="knobs-title">
          {knobs.length} {knobs.length === 1 ? 'prop' : 'props'}
        </span>
        <button
          id="knobs-reset-btn"
          type="button"
          className="text-btn"
          title={t('Reset to default values')}
          disabled={!hasOverrides}
          onClick={onReset}
        >
          <RotateCcw size={12} />
          {t('Reset')}
        </button>
      </div>

      <div className="knobs-body">
        {knobs.map((knob) => {
          const current =
            values[knob.id] !== undefined ? values[knob.id] : knob.defaultValue;

          if (knob.type === 'text') {
            return (
              <div key={knob.id} className="knob-field">
                <label className="knob-label" htmlFor={`knob-input-${knob.id}`}>
                  <span>{knob.label}</span>
                  {showIdTag(knob) && <span className="knob-id-tag">{knob.id}</span>}
                </label>
                <input
                  id={`knob-input-${knob.id}`}
                  type="text"
                  className="knob-text-input"
                  value={String(current)}
                  onChange={(e) => onChange(knob.id, e.target.value)}
                />
              </div>
            );
          }

          if (knob.type === 'boolean') {
            const checked = Boolean(current);
            return (
              <div key={knob.id} className="knob-switch-row">
                <div className="knob-label-col">
                  <span className="knob-label-text">{knob.label}</span>
                  {showIdTag(knob) && <span className="knob-id-tag">{knob.id}</span>}
                </div>
                <button
                  id={`knob-toggle-${knob.id}`}
                  type="button"
                  role="switch"
                  aria-checked={checked}
                  aria-label={knob.label}
                  className={`knob-switch ${checked ? 'checked' : ''}`}
                  onClick={() => onChange(knob.id, !checked)}
                >
                  <span className="knob-switch-thumb" />
                </button>
              </div>
            );
          }

          if (knob.type === 'number') {
            const num = Number(current);
            const min = knob.min ?? 0;
            const max = knob.max ?? 100;
            const step = knob.step ?? 1;
            return (
              <div key={knob.id} className="knob-field">
                <label className="knob-label" htmlFor={`knob-range-${knob.id}`}>
                  <span>{knob.label}</span>
                  <span className="sha-chip">{num}</span>
                </label>
                <input
                  id={`knob-range-${knob.id}`}
                  type="range"
                  min={min}
                  max={max}
                  step={step}
                  value={num}
                  className="overlay-range"
                  onChange={(e) => onChange(knob.id, Number(e.target.value))}
                />
              </div>
            );
          }

          return (
            <div key={knob.id} className="knob-field">
              <label className="knob-label" htmlFor={`knob-select-${knob.id}`}>
                <span>{knob.label}</span>
                {showIdTag(knob) && <span className="knob-id-tag">{knob.id}</span>}
              </label>
              {playground ? <PlaygroundChoice id={`knob-select-${knob.id}`} label={knob.label}
                value={String(current)} options={(knob.options ?? []).map(value => ({ value, label: value }))}
                onChange={value => onChange(knob.id, value)}/> : <select
                id={`knob-select-${knob.id}`}
                className="knob-select"
                value={String(current)}
                onChange={(e) => onChange(knob.id, e.target.value)}
              >
                {(knob.options ?? []).map((opt) => (
                  <option key={opt} value={opt}>
                    {opt}
                  </option>
                ))}
              </select>}
            </div>
          );
        })}
      </div>

      {missingInBase.length > 0 && (
        <div className="knobs-warning" role="alert">
          Not in Base: {missingInBase.map((k) => k.id).join(', ')}. Base ignores{' '}
          {missingInBase.length === 1 ? 'this prop' : 'these props'}
          {unknownToHead.length > 0 &&
            ` (Base has: ${unknownToHead.join(', ')})`}
          . Rename or add it on Base to compare.
        </div>
      )}

      <div className="knobs-footer">
        {comparing ? t('Changes apply live to both Base and Head.') : t('Changes appear in the preview.')}
      </div>
    </div>
  );
};
