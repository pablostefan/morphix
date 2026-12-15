import pixelmatch from 'pixelmatch';
import { PNG } from 'pngjs';

/**
 * Extracts and normalizes the `<base href="...">` path from a compiled Flutter index.html.
 * Always returns a path starting and ending with `/`.
 */
export function extractBaseHref(htmlContent) {
  if (typeof htmlContent !== 'string' || htmlContent.length === 0) {
    return '/';
  }
  const match = htmlContent.match(/<base\b[^>]*\bhref\s*=\s*["']([^"']*)["']/i);
  if (!match) {
    return '/';
  }
  let raw = match[1].trim();
  if (!raw || raw === '.') {
    return '/';
  }
  try {
    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      raw = new URL(raw).pathname;
    }
  } catch {
    return '/';
  }
  if (!raw.startsWith('/')) {
    raw = `/${raw}`;
  }
  if (!raw.endsWith('/')) {
    raw = `${raw}/`;
  }
  return raw;
}

/**
 * Normalizes a CLI theme string or comma-separated theme list into deduplicated valid StageThemes (`light` / `dark`).
 */
export function parseThemesList(rawThemes, fallbackTheme = 'light') {
  const safeFallback =
    typeof fallbackTheme === 'string' && fallbackTheme.trim().toLowerCase() === 'dark'
      ? 'dark'
      : 'light';

  const source =
    typeof rawThemes === 'string' && rawThemes.trim().length > 0
      ? rawThemes
      : Array.isArray(rawThemes)
        ? rawThemes.join(',')
        : '';

  const result = [];
  for (const part of source.split(',')) {
    const clean = part.trim().toLowerCase();
    if ((clean === 'light' || clean === 'dark') && !result.includes(clean)) {
      result.push(clean);
    }
  }
  return result.length > 0 ? result : [safeFallback];
}

/**
 * Samples the four corner pixels of a PNG image and determines its dominant background RGBA.
 */
export function detectBackgroundColor(png) {
  if (!png || png.width <= 0 || png.height <= 0 || !png.data) {
    return [255, 255, 255, 255];
  }

  const coords = [
    [0, 0],
    [png.width - 1, 0],
    [0, png.height - 1],
    [png.width - 1, png.height - 1],
  ];

  const corners = coords.map(([x, y]) => {
    const idx = (png.width * y + x) * 4;
    return [
      png.data[idx],
      png.data[idx + 1],
      png.data[idx + 2],
      png.data[idx + 3],
    ];
  });

  const counts = new Map();
  let bestKey = null;
  let bestCount = 0;
  let bestColor = corners[0];

  for (const color of corners) {
    const key = color.join(',');
    const count = (counts.get(key) ?? 0) + 1;
    counts.set(key, count);
    if (count > bestCount) {
      bestCount = count;
      bestKey = key;
      bestColor = color;
    }
  }

  if (bestKey && bestCount >= 2) {
    return bestColor;
  }

  // All 4 corners differ: compute per-channel median across the 4 corners.
  const medianChannel = (channelIdx) => {
    const sorted = corners.map((c) => c[channelIdx]).sort((a, b) => a - b);
    return Math.round((sorted[1] + sorted[2]) / 2);
  };

  return [
    medianChannel(0),
    medianChannel(1),
    medianChannel(2),
    medianChannel(3),
  ];
}

// A solid fill can be intentional. Flag it for review independently per side.
function isUniformFrame(png) {
  const bg = detectBackgroundColor(png);
  for (let i = 0; i < png.data.length; i += 4) {
    if (isPixelForeground(png.data, i, bg, 6)) return false;
  }
  return true;
}

export function isUniformPng(buffer) {
  return isUniformFrame(PNG.sync.read(buffer));
}

function isPixelForeground(data, idx, bg, bgTolerance) {
  const dr = Math.abs(data[idx] - bg[0]);
  const dg = Math.abs(data[idx + 1] - bg[1]);
  const db = Math.abs(data[idx + 2] - bg[2]);
  const da = Math.abs(data[idx + 3] - bg[3]);
  if (bg[3] >= 250 && data[idx + 3] < 250) {
    return true;
  }
  return (
    dr > bgTolerance ||
    dg > bgTolerance ||
    db > bgTolerance ||
    da > bgTolerance
  );
}

/**
 * Computes the union axis-aligned bounding box `{ x, y, width, height }` covering
 * foreground content in base/head screenshots as well as any diff pixels.
 * Returns `null` if both frames are uniform background with zero diff pixels.
 */
export function computeContentBoundingBox(
  basePng,
  headPng,
  diffPng,
  options = {},
) {
  const bgTolerance = options.bgTolerance ?? 6;
  const diffColor = options.diffColor ?? [236, 72, 153];
  const diffColorAlt = options.diffColorAlt ?? [249, 115, 22];

  const width = Math.max(basePng.width, headPng.width);
  const height = Math.max(basePng.height, headPng.height);
  if (width <= 0 || height <= 0) {
    return null;
  }

  const baseBg = detectBackgroundColor(basePng);
  const headBg = detectBackgroundColor(headPng);

  let minX = width;
  let minY = height;
  let maxX = -1;
  let maxY = -1;

  for (let y = 0; y < height; y += 1) {
    for (let x = 0; x < width; x += 1) {
      const inBase = x < basePng.width && y < basePng.height;
      const inHead = x < headPng.width && y < headPng.height;

      let active = inBase !== inHead;

      if (!active && inBase) {
        const bIdx = (basePng.width * y + x) * 4;
        if (isPixelForeground(basePng.data, bIdx, baseBg, bgTolerance)) {
          active = true;
        }
      }

      if (!active && inHead) {
        const hIdx = (headPng.width * y + x) * 4;
        if (isPixelForeground(headPng.data, hIdx, headBg, bgTolerance)) {
          active = true;
        }
      }

      if (!active && diffPng && x < diffPng.width && y < diffPng.height) {
        const dIdx = (diffPng.width * y + x) * 4;
        if (diffPng.data[dIdx + 3] === 255) {
          const matchesPrimary =
            diffPng.data[dIdx] === diffColor[0] &&
            diffPng.data[dIdx + 1] === diffColor[1] &&
            diffPng.data[dIdx + 2] === diffColor[2];
          const matchesAlt =
            diffPng.data[dIdx] === diffColorAlt[0] &&
            diffPng.data[dIdx + 1] === diffColorAlt[1] &&
            diffPng.data[dIdx + 2] === diffColorAlt[2];
          if (matchesPrimary || matchesAlt) {
            active = true;
          }
        }
      }

      if (active) {
        if (x < minX) minX = x;
        if (y < minY) minY = y;
        if (x > maxX) maxX = x;
        if (y > maxY) maxY = y;
      }
    }
  }

  if (maxX < minX || maxY < minY) {
    return null;
  }

  return {
    x: minX,
    y: minY,
    width: maxX - minX + 1,
    height: maxY - minY + 1,
  };
}


/**
 * Groups changed pixels into rectangular regions: dilates the mask by `radius`
 * so nearby pixels (glyph strokes, AA fringes) join, labels connected
 * components, then merges boxes closer than `mergeGap`.
 */
export function groupDiffRegions(mask, width, height, options = {}) {
  const radius = options.radius ?? 4;
  const mergeGap = options.mergeGap ?? 10;
  const maxRegions = options.maxRegions ?? 50;
  const dil = new Uint8Array(width * height);
  for (let y = 0; y < height; y += 1) {
    for (let x = 0; x < width; x += 1) {
      if (!mask[y * width + x]) continue;
      const y0 = Math.max(0, y - radius);
      const y1 = Math.min(height - 1, y + radius);
      const x0 = Math.max(0, x - radius);
      const x1 = Math.min(width - 1, x + radius);
      for (let yy = y0; yy <= y1; yy += 1) {
        dil.fill(1, yy * width + x0, yy * width + x1 + 1);
      }
    }
  }
  const seen = new Uint8Array(width * height);
  let boxes = [];
  const stack = [];
  for (let start = 0; start < dil.length; start += 1) {
    if (!dil[start] || seen[start]) continue;
    let minX = width, minY = height, maxX = 0, maxY = 0, count = 0;
    stack.push(start);
    seen[start] = 1;
    while (stack.length) {
      const i = stack.pop();
      const x = i % width;
      const y = (i - x) / width;
      if (mask[i]) {
        count += 1;
        if (x < minX) minX = x;
        if (x > maxX) maxX = x;
        if (y < minY) minY = y;
        if (y > maxY) maxY = y;
      }
      if (x > 0 && dil[i - 1] && !seen[i - 1]) { seen[i - 1] = 1; stack.push(i - 1); }
      if (x < width - 1 && dil[i + 1] && !seen[i + 1]) { seen[i + 1] = 1; stack.push(i + 1); }
      if (y > 0 && dil[i - width] && !seen[i - width]) { seen[i - width] = 1; stack.push(i - width); }
      if (y < height - 1 && dil[i + width] && !seen[i + width]) { seen[i + width] = 1; stack.push(i + width); }
    }
    if (count > 0) boxes.push({ minX, minY, maxX, maxY, pixels: count });
  }
  // Merge boxes that overlap or sit within mergeGap of each other.
  let merged = true;
  while (merged) {
    merged = false;
    outer: for (let a = 0; a < boxes.length; a += 1) {
      for (let b = a + 1; b < boxes.length; b += 1) {
        const A = boxes[a], B = boxes[b];
        if (
          A.minX - mergeGap <= B.maxX && B.minX - mergeGap <= A.maxX &&
          A.minY - mergeGap <= B.maxY && B.minY - mergeGap <= A.maxY
        ) {
          boxes[a] = {
            minX: Math.min(A.minX, B.minX), minY: Math.min(A.minY, B.minY),
            maxX: Math.max(A.maxX, B.maxX), maxY: Math.max(A.maxY, B.maxY),
            pixels: A.pixels + B.pixels,
          };
          boxes.splice(b, 1);
          merged = true;
          break outer;
        }
      }
    }
  }
  boxes.sort((a, b) => b.pixels - a.pixels);
  return boxes.slice(0, maxRegions).map((b) => ({
    x: b.minX, y: b.minY, width: b.maxX - b.minX + 1, height: b.maxY - b.minY + 1, pixels: b.pixels,
  }));
}

/**
 * Review-friendly diff image: Head dimmed (still readable), changed pixels in
 * solid color, and every changed region wrapped in a translucent box.
 */
function renderRegionOverlay(headData, mask, regions, width, height, color, scale = 1) {
  const out = new PNG({ width, height });
  const fade = 0.5; // share of the original kept visible
  for (let i = 0; i < width * height; i += 1) {
    const o = i * 4;
    const gray = headData[o] * 0.3 + headData[o + 1] * 0.59 + headData[o + 2] * 0.11;
    // desaturate and blend toward white: context stays readable, color is reserved for changes
    out.data[o] = gray * fade + 255 * (1 - fade);
    out.data[o + 1] = out.data[o];
    out.data[o + 2] = out.data[o];
    out.data[o + 3] = 255;
  }
  const pad = 4 * scale;
  for (const r of regions) {
    const x0 = Math.max(0, r.x - pad), y0 = Math.max(0, r.y - pad);
    const x1 = Math.min(width - 1, r.x + r.width - 1 + pad);
    const y1 = Math.min(height - 1, r.y + r.height - 1 + pad);
    for (let y = y0; y <= y1; y += 1) {
      for (let x = x0; x <= x1; x += 1) {
        const o = (y * width + x) * 4;
        const edge = x - x0 < 2 * scale || x1 - x < 2 * scale || y - y0 < 2 * scale || y1 - y < 2 * scale;
        const a = edge ? 1 : 0.14;
        for (let c = 0; c < 3; c += 1) {
          out.data[o + c] = Math.round(out.data[o + c] * (1 - a) + color[c] * a);
        }
      }
    }
  }
  for (let i = 0; i < width * height; i += 1) {
    if (!mask[i]) continue;
    const o = i * 4;
    out.data[o] = color[0]; out.data[o + 1] = color[1]; out.data[o + 2] = color[2];
  }
  return out;
}

/**
 * Compares two PNG buffers and produces an RGBA pixelmatch heatmap PNG plus diff metrics
 * (both viewport-wide `diffPercent` and bounding-box-scoped `contentDiffPercent`).
 */
export function comparePngBuffers(baseBuffer, headBuffer, options = {}) {
  const basePng = PNG.sync.read(baseBuffer);
  const headPng = PNG.sync.read(headBuffer);

  const width = Math.max(basePng.width, headPng.width);
  const height = Math.max(basePng.height, headPng.height);

  const normalizePng = (src) => {
    if (src.width === width && src.height === height) {
      return src.data;
    }
    const canvas = new PNG({ width, height, fill: true });
    canvas.data.fill(255);
    PNG.bitblt(src, canvas, 0, 0, src.width, src.height, 0, 0);
    return canvas.data;
  };

  const baseData = normalizePng(basePng);
  const headData = normalizePng(headPng);
  const diffPng = new PNG({ width, height });

  const diffColor = options.diffColor ?? [236, 72, 153];
  const diffColorAlt = options.diffColorAlt ?? [249, 115, 22];

  let diffPixels = pixelmatch(baseData, headData, diffPng.data, width, height, {
    threshold: options.threshold ?? 0.12,
    includeAA: options.includeAA ?? false,
    alpha: options.alpha ?? 0.18,
    diffColor,
    diffColorAlt,
  });

  if (basePng.width !== headPng.width || basePng.height !== headPng.height) {
    for (let y = 0; y < height; y += 1) {
      for (let x = 0; x < width; x += 1) {
        const inBase = x < basePng.width && y < basePng.height;
        const inHead = x < headPng.width && y < headPng.height;
        if (inBase !== inHead) {
          const idx = (width * y + x) * 4;
          const alreadyFlagged =
            diffPng.data[idx] === diffColor[0] &&
            diffPng.data[idx + 1] === diffColor[1] &&
            diffPng.data[idx + 2] === diffColor[2] &&
            diffPng.data[idx + 3] === 255;
          if (!alreadyFlagged) {
            diffPixels += 1;
            diffPng.data[idx] = diffColor[0];
            diffPng.data[idx + 1] = diffColor[1];
            diffPng.data[idx + 2] = diffColor[2];
            diffPng.data[idx + 3] = 255;
          }
        }
      }
    }
  }

  const totalPixels = width * height;
  const diffPercent =
    totalPixels > 0 ? Number(((diffPixels / totalPixels) * 100).toFixed(3)) : 0;

  const bbox = computeContentBoundingBox(basePng, headPng, diffPng, {
    bgTolerance: options.bgTolerance ?? 6,
    diffColor,
    diffColorAlt,
  });
  const contentAreaPixels = bbox ? bbox.width * bbox.height : 0;
  const contentDiffPercent =
    diffPixels === 0 || contentAreaPixels === 0
      ? 0
      : Number(Math.min(100, (diffPixels / contentAreaPixels) * 100).toFixed(2));

  const mask = new Uint8Array(width * height);
  for (let i = 0; i < width * height; i += 1) {
    const o = i * 4;
    const d = diffPng.data;
    if (d[o + 3] !== 255) continue;
    const isA = d[o] === diffColor[0] && d[o + 1] === diffColor[1] && d[o + 2] === diffColor[2];
    const isB = d[o] === diffColorAlt[0] && d[o + 1] === diffColorAlt[1] && d[o + 2] === diffColorAlt[2];
    if (isA || isB) mask[i] = 1;
  }
  const scale = Math.max(1, options.scale ?? 1);
  const regions = groupDiffRegions(mask, width, height, {
    radius: 4 * scale,
    mergeGap: 10 * scale,
  });
  const overlay = renderRegionOverlay(
    headData,
    mask,
    regions,
    width,
    height,
    diffColor,
    scale,
  );

  return {
    baseEmpty: isUniformFrame(basePng),
    headEmpty: isUniformFrame(headPng),
    diffBuffer: PNG.sync.write(overlay),
    regions,
    diffPixels,
    totalPixels,
    diffPercent,
    bbox,
    contentAreaPixels,
    contentDiffPercent,
    width,
    height,
  };
}

/** Scopes accepted by `--scope`; anything else falls back to `auto`. */
export const DIFF_SCOPES = ['auto', 'changed', 'all', 'affected'];

/** Normalizes a `--scope` value: unknown or empty values become `auto`. */
export function normalizeScope(raw) {
  const clean = typeof raw === 'string' ? raw.trim().toLowerCase() : '';
  return DIFF_SCOPES.includes(clean) ? clean : 'auto';
}

/** Parses a comma-separated id list (`--components`, `--direct-components`), deduplicated, in order. */
export function parseIdList(raw) {
  if (typeof raw !== 'string') return [];
  const out = [];
  for (const part of raw.split(',')) {
    const id = part.trim();
    if (id && !out.includes(id)) out.push(id);
  }
  return out;
}

/**
 * Change threshold (in %) for a component: components changed in git and the
 * structural dependents from the impact graph (`--direct-components`) use
 * `minDiffPercent`; every other component uses the higher indirect threshold.
 */
export function diffThresholdFor(
  componentId,
  { gitChangedIds = [], directIds = [], minDiffPercent = 0.01, indirectMinDiffPercent = 0.15 } = {},
) {
  const direct = toSet(gitChangedIds).has(componentId) || toSet(directIds).has(componentId);
  return direct ? minDiffPercent : indirectMinDiffPercent;
}

function toSet(ids) {
  return ids instanceof Set
    ? ids
    : new Set((ids ?? []).map((id) => String(id).trim()).filter(Boolean));
}

/**
 * Resolves which component IDs should be visually diffed based on scope
 * (`auto`, `changed`, `all`, `affected`).
 *
 * - `all`: every component.
 * - `auto`: every component up to `maxStories`; above it, the components
 *   changed in git, the structural dependents (`directIds`) and the added or
 *   removed ones; with none of those, an alphabetical cut at `maxStories`.
 * - `changed`: only git-changed plus added or removed components.
 * - `affected` (impact graph): exactly git-changed + `directIds` + added or
 *   removed components, with no story cap and no alphabetical cut. An empty
 *   result is valid (nothing to compare).
 */
export function resolveTargetComponentIds({
  baseManifest,
  headManifest,
  gitChangedIds = [],
  directIds = [],
  scope = 'auto',
  maxStories = 40,
}) {
  const baseById = new Map(
    (baseManifest?.components ?? []).map((c) => [c.id, c]),
  );
  const headById = new Map(
    (headManifest?.components ?? []).map((c) => [c.id, c]),
  );

  const allIds = Array.from(
    new Set([...headById.keys(), ...baseById.keys()]),
  ).sort();

  if (allIds.length === 0) {
    return [];
  }

  if (scope === 'all') {
    return allIds;
  }

  const countComponentStories = (cid) => {
    const ids = new Set([
      ...(baseById.get(cid)?.stories ?? []).map((s) => s.id),
      ...(headById.get(cid)?.stories ?? []).map((s) => s.id),
    ]);
    return Math.max(1, ids.size);
  };

  const totalStories = allIds.reduce(
    (sum, cid) => sum + countComponentStories(cid),
    0,
  );

  if (scope === 'auto' && totalStories <= maxStories) {
    return allIds;
  }

  const gitSet = toSet(gitChangedIds);
  // `changed` keeps its meaning (only what git touched); the graph only
  // widens `auto` (above the cap) and `affected`.
  const directSet = scope === 'changed' ? new Set() : toSet(directIds);
  const targeted = allIds.filter((cid) => {
    if (gitSet.has(cid) || directSet.has(cid)) return true;
    const inBase = baseById.has(cid);
    const inHead = headById.has(cid);
    return !inBase || !inHead;
  });

  if (scope === 'affected' || targeted.length > 0) {
    return targeted;
  }

  if (scope === 'changed') {
    return [];
  }

  // Fallback cap when scope === 'auto' exceeds maxStories with no targeted git diffs
  const capped = [];
  let accumulated = 0;
  for (const cid of allIds) {
    const count = countComponentStories(cid);
    if (capped.length > 0 && accumulated + count > maxStories) {
      break;
    }
    capped.push(cid);
    accumulated += count;
  }
  return capped.length > 0 ? capped : allIds.slice(0, 1);
}
