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
