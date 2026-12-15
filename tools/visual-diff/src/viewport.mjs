/**
 * Browser viewport for a component's stories: the device size declared by a
 * page (`viewport` in the manifest) or the run-wide default.
 */
export function viewportFor(component, fallback) {
  const vp = component?.viewport;
  const w = Number(vp?.width);
  const h = Number(vp?.height);
  if (Number.isFinite(w) && Number.isFinite(h) && w > 0 && h > 0) {
    return { width: Math.round(w), height: Math.round(h) };
  }
  return { width: fallback.width, height: fallback.height };
}

// With no counterpart, the entire capture counts as changed.
export function singleSideMetrics(viewport, scale) {
  const width = viewport.width * scale;
  const height = viewport.height * scale;
  const totalPixels = width * height;
  return {
    width, height, totalPixels, diffPixels: totalPixels, contentAreaPixels: totalPixels,
    diffPercent: 100, contentDiffPercent: 100, bbox: null,
  };
}
