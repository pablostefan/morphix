import { useRef, useState } from 'react';
import { CheckCircle2, MapPin, Send } from 'lucide-react';
import { useT } from '../lib/i18n';
import { requestLink } from '../lib/playgroundRequest';
import { useCaptureSelection } from '../lib/useCaptureSelection';
import { CaptureMark, type CaptureRegion } from './ReviewCaptureMark';

export function RequestMark({ region, setRegion, locked }: {
  region?: CaptureRegion; setRegion: (region?: CaptureRegion) => void; locked: boolean;
}) {
  const t = useT();
  const handlers = useCaptureSelection(!locked, region, setRegion);
  return <div className="pg-mark" role="button" tabIndex={locked ? -1 : 0} aria-disabled={locked}
    aria-label={t('Mark preview. Press Enter to pin the center and use arrow keys to move.')}
    aria-describedby="mark-guide" {...handlers}
    onKeyDown={event => {
      if (locked || !['Enter', ' ', 'ArrowLeft', 'ArrowRight', 'ArrowUp', 'ArrowDown'].includes(event.key)) return;
      event.preventDefault();
      const point = region ?? { x: .5, y: .5, width: 0, height: 0 };
      const step = event.shiftKey ? .05 : .01;
      const dx = event.key === 'ArrowLeft' ? -step : event.key === 'ArrowRight' ? step : 0;
      const dy = event.key === 'ArrowUp' ? -step : event.key === 'ArrowDown' ? step : 0;
      setRegion({ ...point, x: Math.max(0, Math.min(1 - point.width, point.x + dx)),
        y: Math.max(0, Math.min(1 - point.height, point.y + dy)) });
    }}>
    {region && <CaptureMark region={region}/>}
  </div>;
}

interface Props {
  title: string;
  context: Parameters<typeof requestLink>[0];
  clear: () => void;
  close: () => void;
  delivery: 'editing' | 'sending' | 'sent';
  setDelivery: (value: Props['delivery']) => void;
}

export function PlaygroundRequest({ title, context, clear, close, delivery, setDelivery }: Props) {
  const sending = delivery === 'sending';
  const t = useT();
  const [problem, setProblem] = useState('');
  const [expected, setExpected] = useState('');
  const [include, setInclude] = useState(false);
  const submit = useRef<HTMLButtonElement>(null);
  const [error, setError] = useState('');
  const link = requestLink({ ...context, values: include ? context.values : undefined });
  const ready = context.region && problem.trim() && expected.trim() && link.length <= 2000;
  if (delivery === 'sent') return <section className="pg-request">
    <CheckCircle2 size={24}/>
    <p role="status">{t('The Teams workflow accepted your request.')}</p>
    <button autoFocus className="pg-button" onClick={close}>{t('Close request')}</button>
  </section>;
  return <form className="pg-request" onSubmit={async event => {
    event.preventDefault();
    if (sending || !ready) return;
    setDelivery('sending');
    setError('');
    try {
      const response = await fetch('/api/playground/requests', {
        method: 'POST', headers: { 'Content-Type': 'application/json' },
        redirect: 'error', signal: AbortSignal.timeout(15000),
        body: JSON.stringify({ link, problem: problem.trim(), expected: expected.trim() }),
      });
      if ([404, 405, 501, 503].includes(response.status)) {
        setError(t('Teams delivery is not configured for this Playground.'));
      } else if ([401, 403].includes(response.status)) {
        setError(t('Sign in with an authorized account to send requests.'));
      } else if (response.ok && (await response.json()).accepted === true) {
        setDelivery('sent');
        return;
      } else throw new Error();
    } catch {
      setError(t('Delivery could not be confirmed. Check the channel before retrying.'));
    }
    setDelivery('editing');
    requestAnimationFrame(() => submit.current?.focus());
  }}>
    <strong>{title}</strong>
    <p>{[t(context.theme === 'dark' ? 'Dark' : 'Light'), context.scale + '×', context.brand].filter(Boolean).join(' · ')}</p>
    <div className="pg-mark-status">
      <MapPin size={16}/>
      <span role="status">{!context.region ? t('Mark a spot to continue') :
        context.region.width ? t('Area selected') : t('Pin placed')}</span>
      {context.region && <button className="pg-button" type="button" disabled={sending} onClick={clear}>{t('Clear mark')}</button>}
    </div>
    <label>{t('What problem did you find?')}
      <textarea required disabled={sending} rows={3} maxLength={1000} value={problem}
        onChange={event => setProblem(event.target.value)}/>
    </label>
    <label>{t('How should it work?')}
      <textarea required disabled={sending} rows={3} maxLength={1000} value={expected}
        onChange={event => setExpected(event.target.value)}/>
    </label>
    {Object.keys(context.values ?? {}).length > 0 && <label>
      <input type="checkbox" disabled={sending} checked={include} onChange={event => setInclude(event.target.checked)}/>
      {' '}{t('Include edited properties in the link (including text)')}
    </label>}
    {link.length > 2000 && <p role="alert">{t('Shorten the property values or omit them from the link.')}</p>}
    {error && <p role="alert">{error}</p>}
    <button ref={submit} className="pg-button pg-send" disabled={sending || !ready}><Send size={15}/>
      {sending ? t('Sending…') : t('Send to Teams')}
    </button>
  </form>;
}
