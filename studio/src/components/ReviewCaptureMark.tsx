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
