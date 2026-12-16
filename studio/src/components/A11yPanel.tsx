import React, { useEffect, useRef, useState } from 'react';
import { MessageSquarePlus, Play, Square } from 'lucide-react';
import { useI18n } from '../lib/i18n';
import {
  A11Y_SURFACE,
  a11yMapBoxes,
  formatScale,
  type A11yPanelModel,
} from '../lib/a11yView';

export interface ReadingRequest {
  story: string;
  scale: number;
  detail?: string;
}

interface A11yPanelProps {
  onRequest?: (request: ReadingRequest) => void;
  model: A11yPanelModel;
  comparing?: boolean;
  onChangeStory?: (story: string) => void;
  onChangeScale?: (scale: number) => void;
}

function useReading(lines: string[], language: string) {
  const supported = typeof window !== 'undefined' && !!window.speechSynthesis &&
    typeof window.SpeechSynthesisUtterance === 'function';
  const utteranceRef = useRef<SpeechSynthesisUtterance | null>(null);
  const [index, setIndex] = useState<number | null>(null);
  const [failed, setFailed] = useState(false);

  function cancel() {
    if (!utteranceRef.current) return;
    utteranceRef.current = null;
    window.speechSynthesis.cancel();
  }

  // Inspector remounts this panel when the component, story, scale or language changes.
  useEffect(() => cancel, []);

  function read(i: number) {
    if (i >= lines.length) {
      setIndex(null);
      return;
    }
    const utterance = new SpeechSynthesisUtterance(lines[i]);
    utterance.lang = language;
    utteranceRef.current = utterance;
    setIndex(i);
    utterance.onend = () => {
      if (utteranceRef.current !== utterance) return;
      utteranceRef.current = null;
      read(i + 1);
    };
    utterance.onerror = () => {
      if (utteranceRef.current !== utterance) return;
      utteranceRef.current = null;
      setFailed(true);
      setIndex(null);
    };
    window.speechSynthesis.speak(utterance);
  }

  function toggle() {
    if (utteranceRef.current) {
      cancel();
      setIndex(null);
    } else if (supported) {
      setFailed(false);
      read(0);
    }
  }

  return { supported, failed, index, toggle };
}

function formatStoryOptionLabel(raw: string): string {
  const spaced = raw.replace(/_/g, ' ').trim();
  if (!spaced) return raw;
  return spaced.charAt(0).toUpperCase() + spaced.slice(1);
}

export const A11yPanel: React.FC<A11yPanelProps> = ({ model, comparing = true, onChangeStory, onChangeScale, onRequest }) => {
  const { t, lang } = useI18n();
  const lines = model.lines.map(({ position, text }) => {
    const prefix = `${position}. `;
    return text.startsWith(prefix) ? text.slice(prefix.length) : text;
  });
  const speech = useReading(lines, model.readingLocale ?? (lang === 'pt' ? 'pt-BR' : 'en-US'));
  function request(detail?: string) {
    if (speech.index !== null) speech.toggle();
    onRequest?.({ story: model.story, scale: model.scale, detail });
  }
  function requestButton(label: string, detail: string) {
    return onRequest && (
      <button type="button" className="a11y-comment" aria-label={label} title={label}
        aria-haspopup="dialog" onClick={() => request(detail)}>
        <MessageSquarePlus size={14} />
      </button>
    );
  }
  const [highlight, setHighlight] = useState<number | null>(null);
  const activePosition = speech.index === null ? highlight : model.lines[speech.index]?.position;
  const withProblem = new Set(model.findings.flatMap((f) => f.positions ?? []));
  const boxes = a11yMapBoxes(model.nodes, withProblem).filter(b => b.w > 0 && b.h > 0);
  function commentOnReading(position: number) {
    return requestButton(t('Comment on reading {number}', { number: position }),
      t('Reading {number}', { number: position }) + ' · ' + lines[position - 1]);
  }

  return (
    <div className="a11y-panel">
      <p className="impact-note">
        {t('Browser speech simulates the reading order. The actual VoiceOver may sound different.')}
      </p>

      {(onChangeStory || onChangeScale) && <div className="a11y-controls">
        {onChangeStory && model.stories.length > 1 && (
          <select
            className="a11y-select"
            aria-label={t('Story')}
            value={model.story}
            onChange={(e) => onChangeStory(e.target.value)}
          >
            {model.stories.map((s) => (
              <option key={s} value={s}>
                {formatStoryOptionLabel(s)}
              </option>
            ))}
          </select>
        )}
        {onChangeScale && model.scales.length > 1 && (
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
      </div>}

      {onRequest && (
        <button type="button" className="action-btn a11y-request" aria-haspopup="dialog" onClick={() => request()}>
          <MessageSquarePlus size={14} />{t('Request accessibility changes')}
        </button>
      )}

      {model.error ? (
        <div className="inspector-empty">
          {t('This story could not be rendered, so it was not read: {error}', { error: model.error })}
        </div>
      ) : (
        <>
          {comparing && !model.hasBase && (
            <p className="impact-note">
              {t('No previous reading to compare yet.')}
            </p>
          )}

          {model.findings.length > 0 && (
            <div className="changes-list">
              <div className="changes-list-label">{t('Findings')}</div>
              {model.findings.map((f, i) => (
                <div key={`${f.kind}-${i}`} className="a11y-finding">
                  <span className="a11y-kind">{f.kind}</span>
                  {f.isNew && <span className="impact-pill tone-danger">{t('New')}</span>}
                  {requestButton(t('Comment on finding {number}', { number: i + 1 }), f.kind + ' · ' + f.message)}
                  <span className="a11y-text">{f.message}</span>
                </div>
              ))}
            </div>
          )}

          <div className="changes-list">
            <div className="a11y-reading-header">
              <div className="changes-list-label">{t('Reading order')}</div>
              {lines.length > 0 && speech.supported && (
                <button type="button" className="a11y-play" onClick={speech.toggle}>
                  {speech.index === null ? <Play size={14} /> : <Square size={14} />}
                  {speech.index === null ? t('Listen') : t('Stop reading')}
                </button>
              )}
            </div>
            {lines.length > 0 && (!speech.supported || speech.failed) && (
              <p role="status" className="impact-note">{t('Speech is unavailable in this browser.')}</p>
            )}
            {model.lines.length === 0 && (
              <div className="inspector-empty">{t('VoiceOver would read nothing here.')}</div>
            )}
            <ol className="a11y-reading">
              {model.lines.map((line, i) => (
                <li
                  key={line.position}
                  aria-current={speech.index === i ? 'step' : undefined}
                  className={`a11y-line ${line.change ? 'is-new' : ''} ${line.problems.length ? 'has-problem' : ''}`}
                  onMouseEnter={() => setHighlight(line.position)}
                  onMouseLeave={() => setHighlight(null)}
                >
                  <span className="a11y-pos">{line.position}</span>
                  <span className="a11y-text">{lines[i]}</span>
                  {line.change && <span className="impact-pill tone-danger">{t('New')}</span>}
                  {commentOnReading(line.position)}
                </li>
              ))}
            </ol>
            {model.removed.length > 0 && (
              <div className="a11y-removed">
                <div className="changes-list-label">{t('No longer read')}</div>
                {model.removed.map((text) => (
                  <div key={text} className="a11y-line is-removed">
                    <span className="a11y-text">{text}</span>
                    {requestButton(t('Comment on removed reading'), t('No longer read') + ' · ' + text)}
                  </div>
                ))}
              </div>
            )}
          </div>

          {model.lines.length > 1 && boxes.length > 1 && (
            <details className="a11y-map-details">
              <summary>{t('Show reading positions')}</summary>
              <p className="impact-note">{t('Approximate positions in reading order. Red indicates an issue.')}</p>
              <div
                className="a11y-map"
                role="group"
                style={{ aspectRatio: `${A11Y_SURFACE.width} / ${A11Y_SURFACE.height}` }}
                aria-label={t('Numbered elements in the order VoiceOver reads them')}
              >
                {boxes.map((box) => (
                  <button
                    key={box.position}
                    type="button"
                    className={`a11y-box${box.hasProblem ? ' problem' : ''}`}
                    style={{
                      left: `clamp(12px, ${box.x + box.w / 2}%, 100% - 12px)`,
                      top: `clamp(12px, ${box.y + box.h / 2}%, 100% - 12px)`,
                    }}
                    aria-label={`${box.position}. ${lines[box.position - 1]}`}
                    aria-pressed={activePosition === box.position}
                    onClick={() => {
                      if (speech.index !== null) speech.toggle();
                      setHighlight(box.position);
                    }}
                  >
                    {box.position}
                  </button>
                ))}
              </div>
              {activePosition && lines[activePosition - 1] && (
                <div className="a11y-line">
                  <span role="status" className="a11y-text">{activePosition}. {lines[activePosition - 1]}</span>
                  {commentOnReading(activePosition)}
                </div>
              )}
            </details>
          )}
        </>
      )}
    </div>
  );
};
