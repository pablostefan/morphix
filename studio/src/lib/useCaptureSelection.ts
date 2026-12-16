import { useRef } from 'react';
import type { CaptureRegion } from '../components/ReviewCaptureMark';

export function useCaptureSelection(enabled: boolean, region: CaptureRegion | undefined,
  setRegion: (region?: CaptureRegion) => void) {
  const drag = useRef<{ x: number; y: number; previous?: CaptureRegion } | null>(null);
  const handleCapturePointer = (event: React.PointerEvent<HTMLDivElement>) => {
    if (!enabled || !event.isPrimary || event.button > 0) return;
    const target = event.currentTarget;
    const rect = target.getBoundingClientRect();
    if (!rect.width || !rect.height) return;
    const x = Math.max(0, Math.min(1, (event.clientX - rect.left) / rect.width));
    const y = Math.max(0, Math.min(1, (event.clientY - rect.top) / rect.height));
    if (event.type === 'pointerdown') {
      target.setPointerCapture(event.pointerId);
      drag.current = { x, y, previous: region };
    }
    const start = drag.current;
    if (!start || !target.hasPointerCapture(event.pointerId)) return;
    const width = Math.abs(x - start.x);
    const height = Math.abs(y - start.y);
    setRegion(width * rect.width < 4 || height * rect.height < 4
      ? { x: start.x, y: start.y, width: 0, height: 0 }
      : { x: Math.min(start.x, x), y: Math.min(start.y, y), width, height });
    if (event.type === 'pointerup') drag.current = null;
  };

  return {
    onPointerDown: handleCapturePointer,
    onPointerMove: handleCapturePointer,
    onPointerUp: handleCapturePointer,
    onPointerCancel: () => {
      if (drag.current) setRegion(drag.current.previous);
      drag.current = null;
    },
  };
}
