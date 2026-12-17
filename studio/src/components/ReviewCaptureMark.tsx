import { useT } from '../lib/i18n';
import { useCaptureSelection } from '../lib/useCaptureSelection';
import { MessageSquareText } from 'lucide-react';

export type CaptureRegion = { x: number; y: number; width: number; height: number };

/** Small pin or region over a capture, in proportional coordinates. */
export function CaptureMark({ region }: { region: CaptureRegion }) {
  const { x, y, width, height } = region;
  const position = { left: `${x * 100}%`, top: `${y * 100}%` };
  if (!width && !height) {
    const flip = `scale(${x > .5 ? -1 : 1}, ${y < .5 ? -1 : 1})`;
    return (
      <span className="review-capture-pin" style={{ ...position, transform: flip }}>
        <MessageSquareText size={10} style={{ transform: flip }} aria-hidden="true" />
      </span>
    );
  }
  return <span className="review-capture-region" style={{
    ...position, width: `${width * 100}%`, height: `${height * 100}%`,
  }} />;
}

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
