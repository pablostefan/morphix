import React, { useState } from 'react';
import { useT } from '../lib/i18n';
import {
  A11Y_SURFACE,
  a11yMapBoxes,
  formatScale,
  type A11yPanelModel,
} from '../lib/a11yView';

interface A11yPanelProps {
  model: A11yPanelModel;
  onChangeStory: (story: string) => void;
  onChangeScale: (scale: number) => void;
}

export const A11yPanel: React.FC<A11yPanelProps> = ({ model, onChangeStory, onChangeScale }) => {
  const t = useT();
  const [highlight, setHighlight] = useState<number | null>(null);
  const withProblem = new Set(model.findings.flatMap((f) => f.positions ?? []));
  const boxes = a11yMapBoxes(model.nodes, withProblem);

  return (
    <div className="a11y-panel">
      <p className="impact-note">
        {t('Simulated from the Flutter semantics tree. It does not run the real VoiceOver.')}
      </p>

      <div className="a11y-controls">
        {model.stories.length > 1 && (
          <select
            className="a11y-select"
            aria-label={t('Story')}
            value={model.story}
            onChange={(e) => onChangeStory(e.target.value)}
          >
            {model.stories.map((s) => (
              <option key={s} value={s}>
                {s}
              </option>
            ))}
          </select>
        )}
        {model.scales.length > 1 && (
          <div className="a11y-scales" role="group" aria-label={t('Text size')}>
            {model.scales.map((s) => (
              <button
                key={s}
                type="button"
                className={`a11y-scale ${s === model.scale ? 'active' : ''}`}
                aria-pressed={s === model.scale}
                onClick={() => onChangeScale(s)}
              >
                {formatScale(s)}
              </button>
            ))}
          </div>
        )}
      </div>

      {model.error ? (
        <div className="inspector-empty">
          {t('This story could not be rendered, so it was not read: {error}', { error: model.error })}
        </div>
      ) : (
        <>
          {!model.hasBase && (
            <p className="impact-note">
              {t('No Base reading to compare with yet. The Base needs a run with a11y enabled.')}
            </p>
          )}

          {model.findings.length > 0 && (
            <div className="changes-list">
              <div className="changes-list-label">{t('Findings')}</div>
              {model.findings.map((f, i) => (
                <div key={`${f.kind}-${i}`} className="a11y-finding">
                  <span className="a11y-kind">{f.kind}</span>
                  {f.isNew && <span className="impact-pill tone-danger">{t('New')}</span>}
                  <span>{f.message}</span>
                </div>
              ))}
            </div>
          )}

          <div className="changes-list">
            <div className="changes-list-label">{t('Reading order')}</div>
            {model.lines.length === 0 && (
              <div className="inspector-empty">{t('VoiceOver would read nothing here.')}</div>
            )}
            <ol className="a11y-reading">
              {model.lines.map((line) => (
                <li
                  key={line.position}
                  className={`a11y-line ${line.change ? 'is-new' : ''} ${line.problems.length ? 'has-problem' : ''}`}
                  onMouseEnter={() => setHighlight(line.position)}
                  onMouseLeave={() => setHighlight(null)}
                >
                  <span className="a11y-pos">{line.position}</span>
                  <span className="a11y-text">{line.text}</span>
                  {line.change && <span className="impact-pill tone-danger">{t('New')}</span>}
                </li>
              ))}
            </ol>
            {model.removed.length > 0 && (
              <div className="a11y-removed">
                <div className="changes-list-label">{t('No longer read')}</div>
                {model.removed.map((text) => (
                  <div key={text} className="a11y-line is-removed">
                    <span className="a11y-text">{text}</span>
                  </div>
                ))}
              </div>
            )}
          </div>

          {boxes.length > 0 && (
            <details className="a11y-map-details">
              <summary>{t('Show reading positions')}</summary>
              <p className="impact-note">{t('Numbers match the reading order above and show approximate positions, without the component image. Red marks a reported issue.')}</p>
              <svg
                className="a11y-map"
                viewBox="0 0 100 100"
                preserveAspectRatio="none"
                style={{ aspectRatio: `${A11Y_SURFACE.width} / ${A11Y_SURFACE.height}` }}
                role="img"
                aria-label={t('Numbered elements in the order VoiceOver reads them')}
              >
                {boxes.map((b) => (
                  <g key={b.position}>
                    <rect
                      x={b.x}
                      y={b.y}
                      width={b.w}
                      height={b.h}
                      className={`a11y-box ${b.hasProblem ? 'problem' : ''} ${highlight === b.position ? 'hover' : ''}`}
                    />
                    <text x={b.x + 1} y={b.y + 4} className="a11y-box-num">
                      {b.position}
                    </text>
                  </g>
                ))}
              </svg>
            </details>
          )}
        </>
      )}
    </div>
  );
};
