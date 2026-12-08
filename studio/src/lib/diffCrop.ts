import type { DiffBoundingBox } from '../types/morphix';

export interface CropRect {
  x: number;
  y: number;
  width: number;
  height: number;
}

export interface DiffDisplay {
  /** Image-pixel rectangle that stays visible. */
  crop: CropRect;
  /** Size in CSS pixels the visible rectangle is drawn at. */
  cssWidth: number;
  cssHeight: number;
}

/** Margin kept around the changed content, in CSS pixels. */
const PAD = 32;
const MIN_CSS_W = 340;
const MIN_CSS_H = 220;
/** Cap magnification to 1.6x (and never above capture DPR) so 2x captures stay crisp and 1x captures never blur. */
const MAX_MAGNIFICATION = 1.6;
const MAX_CSS_W = 720;
const MAX_CSS_H = 440;
/** Above this share of the image the crop is not worth it. */
const FULL_IMAGE_SHARE = 0.85;

/**
 * Decides which part of a capture to show and how large. The capture is the
 * whole viewport (kept whole so the pixel metrics stay comparable), but the
 * component usually fills a small part of it, so the review views crop to the
 * content box plus a margin. `scale` is the capture's device pixel ratio.
 */
export function computeDiffDisplay(
  imgW: number,
  imgH: number,
  scale: number,
  bbox?: DiffBoundingBox | null,
): DiffDisplay {
  const s = scale > 0 ? scale : 1;
  const full: CropRect = { x: 0, y: 0, width: imgW, height: imgH };

  let crop = full;
  if (bbox && bbox.width > 0 && bbox.height > 0) {
    const w = Math.min(imgW, Math.max(bbox.width + PAD * 2 * s, MIN_CSS_W * s));
    const h = Math.min(imgH, Math.max(bbox.height + PAD * 2 * s, MIN_CSS_H * s));
    const cx = bbox.x + bbox.width / 2;
    const cy = bbox.y + bbox.height / 2;
    const x = Math.round(Math.min(imgW - w, Math.max(0, cx - w / 2)));
    const y = Math.round(Math.min(imgH - h, Math.max(0, cy - h / 2)));
    const candidate = { x, y, width: Math.round(w), height: Math.round(h) };
    if ((candidate.width * candidate.height) / (imgW * imgH) < FULL_IMAGE_SHARE) {
      crop = candidate;
    }
  }

  const natW = crop.width / s;
  const natH = crop.height / s;
  const maxMag = Math.min(MAX_MAGNIFICATION, s);
  const mag = Math.min(
    maxMag,
    MAX_CSS_W / natW,
    MAX_CSS_H / natH,
  );
  const m = Math.max(0.1, mag);
  return {
    crop,
    cssWidth: Math.round(natW * m),
    cssHeight: Math.round(natH * m),
  };
}
