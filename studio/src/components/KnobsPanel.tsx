import React from 'react';
import { RotateCcw, SlidersHorizontal, X } from 'lucide-react';
import type { KnobDescriptor, KnobValue, KnobValues } from '../types/morphix';

interface KnobsPanelProps {
  knobs: KnobDescriptor[];
  values: KnobValues;
  onChange: (id: string, value: KnobValue) => void;
  onReset: () => void;
  onClose: () => void;
}

export const KnobsPanel: React.FC<KnobsPanelProps> = ({
  knobs,
  values,
  onChange,
  onReset,
  onClose,
}) => {
  const hasOverrides = Object.keys(values).length > 0;

  return (
    <aside className="knobs-panel" aria-label="Painel de Knobs">
      <div className="knobs-header">
        <div className="knobs-title-group">
          <SlidersHorizontal size={14} />
          <span className="knobs-title">Knobs</span>
          <span className="knobs-count">{knobs.length}</span>
        </div>
        <div className="knobs-actions">
          <button
            id="knobs-reset-btn"
            type="button"
            className="icon-btn ghost"
            title="Resetar valores padrão"
            aria-label="Resetar knobs"
            disabled={!hasOverrides}
            onClick={onReset}
          >
            <RotateCcw size={13} />
          </button>
          <button
            id="knobs-close-btn"
            type="button"
            className="icon-btn ghost"
            title="Fechar painel de Knobs"
            aria-label="Fechar painel de Knobs"
            onClick={onClose}
          >
            <X size={14} />
          </button>
        </div>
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
                  <span className="knob-id-tag">{knob.id}</span>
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
                  <span className="knob-id-tag">{knob.id}</span>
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
                <span className="knob-id-tag">{knob.id}</span>
              </label>
              <select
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
              </select>
            </div>
          );
        })}
      </div>

      <div className="knobs-footer">
        Alterações sincronizam ao vivo nos builds Base e Head.
      </div>
    </aside>
  );
};
