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
 * Compares two PNG buffers and produces an RGBA pixelmatch heatmap PNG plus diff metrics.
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

  let diffPixels = pixelmatch(baseData, headData, diffPng.data, width, height, {
    threshold: options.threshold ?? 0.12,
    includeAA: options.includeAA ?? false,
    alpha: options.alpha ?? 0.18,
    diffColor: options.diffColor ?? [236, 72, 153],
    diffColorAlt: options.diffColorAlt ?? [249, 115, 22],
  });

  if (basePng.width !== headPng.width || basePng.height !== headPng.height) {
    const diffRgb = options.diffColor ?? [236, 72, 153];
    for (let y = 0; y < height; y += 1) {
      for (let x = 0; x < width; x += 1) {
        const inBase = x < basePng.width && y < basePng.height;
        const inHead = x < headPng.width && y < headPng.height;
        if (inBase !== inHead) {
          const idx = (width * y + x) * 4;
          const alreadyFlagged =
            diffPng.data[idx] === diffRgb[0] &&
            diffPng.data[idx + 1] === diffRgb[1] &&
            diffPng.data[idx + 2] === diffRgb[2] &&
            diffPng.data[idx + 3] === 255;
          if (!alreadyFlagged) {
            diffPixels += 1;
            diffPng.data[idx] = diffRgb[0];
            diffPng.data[idx + 1] = diffRgb[1];
            diffPng.data[idx + 2] = diffRgb[2];
            diffPng.data[idx + 3] = 255;
          }
        }
      }
    }
  }

  const totalPixels = width * height;
  const diffPercent =
    totalPixels > 0 ? Number(((diffPixels / totalPixels) * 100).toFixed(3)) : 0;

  return {
    diffBuffer: PNG.sync.write(diffPng),
    diffPixels,
    totalPixels,
    diffPercent,
    width,
    height,
  };
}

/**
 * Resolves which component IDs should be visually diffed based on scope (`auto`, `changed`, `all`).
 */
export function resolveTargetComponentIds({
  baseManifest,
  headManifest,
  gitChangedIds = [],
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

  const gitSet = new Set(
    (gitChangedIds ?? []).map((id) => String(id).trim()).filter(Boolean),
  );
  const targeted = allIds.filter((cid) => {
    if (gitSet.has(cid)) return true;
    const inBase = baseById.has(cid);
    const inHead = headById.has(cid);
    return !inBase || !inHead;
  });

  if (targeted.length > 0) {
    return targeted;
  }

  if (scope === 'changed') {
    return allIds;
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
