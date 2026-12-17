import { useCallback, useEffect, useRef, useState } from 'react';

export interface Size {
  width: number;
  height: number;
}

export function fitDevice(pane: Size | null, page: Size): number {
  return pane && pane.width > 32 && pane.height > 48
    ? Math.min(1, (pane.width - 32) / page.width, (pane.height - 48) / page.height)
    : 1;
}

/** Share of the pane the component may fill when zoom is "fit". */
const FIT_FILL = 0.5;
const FIT_MIN = 0.5;
const FIT_MAX = 3;

/**
 * Picks one zoom level so the largest of the reported content sizes fills
 * about half of the pane, rounded down to a 25% step.
 */
export function computeFitZoom(pane: Size | null, contents: Size[], page?: Size): number {
  if (!pane || pane.width <= 0 || pane.height <= 0) return 1;
  // A fixed Flutter page has 24 logical pixels of stage padding on each side.
  // Fit the entire frame because Transform.scale leaves the scroll extent intact.
  if (page && page.width > 0 && page.height > 0) {
    return Math.min(1, pane.width / (page.width + 48), pane.height / (page.height + 48));
  }
  const valid = contents.filter((c) => c.width > 0 && c.height > 0);
  if (valid.length === 0) return 1;
  const maxW = Math.max(...valid.map((c) => c.width));
  const maxH = Math.max(...valid.map((c) => c.height));
  const raw = Math.min(
    (pane.width * FIT_FILL) / maxW,
    (pane.height * FIT_FILL) / maxH,
  );
  const stepped = Math.floor(raw * 4) / 4;
  return Math.min(FIT_MAX, Math.max(FIT_MIN, stepped));
}

/** Callback ref that tracks an element's content-box size. */
export function useElementSize<T extends HTMLElement>(): [
  (el: T | null) => void,
  Size | null,
] {
  const [size, setSize] = useState<Size | null>(null);
  const observerRef = useRef<ResizeObserver | null>(null);

  const ref = useCallback((el: T | null) => {
    observerRef.current?.disconnect();
    observerRef.current = null;
    if (!el) return;
    const update = () => {
      const next = {
        width: Math.round(el.clientWidth),
        height: Math.round(el.clientHeight),
      };
      setSize((prev) =>
        prev && prev.width === next.width && prev.height === next.height
          ? prev
          : next,
      );
    };
    update();
    const observer = new ResizeObserver(update);
    observer.observe(el);
    observerRef.current = observer;
  }, []);

  useEffect(() => () => observerRef.current?.disconnect(), []);

  return [ref, size];
}

/** Keeps the latest reported content size per frame role, ignoring repeats. */
export function useContentSizes(resetKey: string) {
  const [state, setState] = useState<{
    key: string;
    sizes: Record<string, Size>;
  }>({ key: resetKey, sizes: {} });

  const sizes = state.key === resetKey ? state.sizes : {};

  const report = useCallback(
    (role: string, width: number, height: number) => {
      setState((prev) => {
        const base = prev.key === resetKey ? prev.sizes : {};
        const current = base[role];
        const w = Math.round(width);
        const h = Math.round(height);
        if (current && current.width === w && current.height === h) {
          return prev.key === resetKey ? prev : { key: resetKey, sizes: base };
        }
        return {
          key: resetKey,
          sizes: { ...base, [role]: { width: w, height: h } },
        };
      });
    },
    [resetKey],
  );

  return { sizes, report };
}
