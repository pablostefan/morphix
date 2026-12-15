import type { VisualDiffReport } from '../types/morphix';

type Size = { width: number; height: number };

function valid(size?: Size): size is Size {
  return !!size && Number.isFinite(size.width) && size.width > 0 &&
    Number.isFinite(size.height) && size.height > 0;
}

export function captureViewport(
  report: Pick<VisualDiffReport, 'scale' | 'viewport'> | null,
  variant?: Size,
  story?: Size,
  declared?: Size,
): Size | undefined {
  if (!report) return undefined;
  const scale = report.scale ?? 1;
  const image = valid(variant) ? variant : story;
  if (valid(image) && Number.isFinite(scale) && scale > 0) {
    const size = { width: Math.round(image.width / scale), height: Math.round(image.height / scale) };
    if (valid(size)) return size;
  }
  if (valid(declared)) return declared;
  return valid(report.viewport) ? report.viewport : undefined;
}
