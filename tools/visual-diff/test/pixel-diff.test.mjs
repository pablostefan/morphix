import assert from 'node:assert/strict';
import test from 'node:test';
import { PNG } from 'pngjs';
import {
  comparePngBuffers,
  extractBaseHref,
  parseThemesList,
  resolveTargetComponentIds,
} from '../src/pixel-diff.mjs';

function makeSolidPng(width, height, rgba, rect) {
  const png = new PNG({ width, height });
  for (let y = 0; y < height; y += 1) {
    for (let x = 0; x < width; x += 1) {
      const idx = (width * y + x) * 4;
      let color = rgba;
      if (
        rect &&
        x >= rect.x &&
        x < rect.x + rect.w &&
        y >= rect.y &&
        y < rect.y + rect.h
      ) {
        color = rect.rgba;
      }
      png.data[idx] = color[0];
      png.data[idx + 1] = color[1];
      png.data[idx + 2] = color[2];
      png.data[idx + 3] = color[3];
    }
  }
  return PNG.sync.write(png);
}

test('extractBaseHref parses normalized base href from index.html', () => {
  assert.equal(
    extractBaseHref('<head><base href="/morphix/main/"></head>'),
    '/morphix/main/',
  );
  assert.equal(
    extractBaseHref('<base href="feat-demo">'),
    '/feat-demo/',
  );
  assert.equal(
    extractBaseHref('<base href="https://example.com/sub/app">'),
    '/sub/app/',
  );
  assert.equal(extractBaseHref('<html><head></head></html>'), '/');
});

test('comparePngBuffers returns 0% for identical PNGs and positive diff for modified regions', () => {
  const white = [255, 255, 255, 255];
  const blue = [37, 99, 235, 255];
  const green = [16, 185, 129, 255];

  const basePng = makeSolidPng(20, 10, white, {
    x: 4,
    y: 2,
    w: 10,
    h: 5,
    rgba: blue,
  });
  const identicalPng = makeSolidPng(20, 10, white, {
    x: 4,
    y: 2,
    w: 10,
    h: 5,
    rgba: blue,
  });
  const changedPng = makeSolidPng(20, 10, white, {
    x: 4,
    y: 2,
    w: 10,
    h: 5,
    rgba: green,
  });

  const zeroResult = comparePngBuffers(basePng, identicalPng);
  assert.equal(zeroResult.diffPixels, 0);
  assert.equal(zeroResult.diffPercent, 0);
  assert.equal(zeroResult.totalPixels, 200);
  assert.deepEqual(zeroResult.bbox, { x: 4, y: 2, width: 10, height: 5 });
  assert.equal(zeroResult.contentAreaPixels, 50);
  assert.equal(zeroResult.contentDiffPercent, 0);

  const changedResult = comparePngBuffers(basePng, changedPng);
  assert.equal(changedResult.diffPixels, 50);
  assert.equal(changedResult.diffPercent, 25);
  assert.deepEqual(changedResult.bbox, { x: 4, y: 2, width: 10, height: 5 });
  assert.equal(changedResult.contentAreaPixels, 50);
  assert.equal(changedResult.contentDiffPercent, 100);
  const decodedDiff = PNG.sync.read(changedResult.diffBuffer);
  assert.equal(decodedDiff.width, 20);
  assert.equal(decodedDiff.height, 10);
});

test('comparePngBuffers handles uniform blank canvases cleanly', () => {
  const blankA = makeSolidPng(20, 10, [15, 23, 42, 255]);
  const blankB = makeSolidPng(20, 10, [15, 23, 42, 255]);
  const res = comparePngBuffers(blankA, blankB);
  assert.equal(res.bbox, null);
  assert.equal(res.contentAreaPixels, 0);
  assert.equal(res.contentDiffPercent, 0);
  assert.equal(res.diffPixels, 0);
});

test('comparePngBuffers handles mismatched PNG dimensions cleanly', () => {
  const a = makeSolidPng(10, 10, [255, 255, 255, 255]);
  const b = makeSolidPng(12, 10, [255, 255, 255, 255]);
  const res = comparePngBuffers(a, b);
  assert.equal(res.width, 12);
  assert.equal(res.height, 10);
  assert.equal(res.diffPixels, 20);
});

test('parseThemesList parses light,dark lists, deduplicates, and falls back safely', () => {
  assert.deepEqual(parseThemesList('light,dark'), ['light', 'dark']);
  assert.deepEqual(parseThemesList('dark, LIGHT, dark, invalid'), ['dark', 'light']);
  assert.deepEqual(parseThemesList('', 'dark'), ['dark']);
  assert.deepEqual(parseThemesList(undefined), ['light']);
});

test('resolveTargetComponentIds honors auto, changed, and all scopes', () => {
  const baseManifest = {
    components: [
      { id: 'ds_button', stories: [{ id: 'primary' }, { id: 'secondary' }] },
      { id: 'ds_badge', stories: [{ id: 'neutral' }] },
    ],
  };
  const headManifest = {
    components: [
      { id: 'ds_button', stories: [{ id: 'primary' }, { id: 'secondary' }] },
      { id: 'ds_badge', stories: [{ id: 'neutral' }] },
      { id: 'ds_chip', stories: [{ id: 'default' }] },
    ],
  };

  assert.deepEqual(
    resolveTargetComponentIds({
      baseManifest,
      headManifest,
      gitChangedIds: ['ds_button'],
      scope: 'auto',
      maxStories: 40,
    }),
    ['ds_badge', 'ds_button', 'ds_chip'],
  );

  assert.deepEqual(
    resolveTargetComponentIds({
      baseManifest,
      headManifest,
      gitChangedIds: ['ds_button'],
      scope: 'changed',
      maxStories: 40,
    }),
    ['ds_button', 'ds_chip'],
  );

  assert.deepEqual(
    resolveTargetComponentIds({
      baseManifest,
      headManifest,
      gitChangedIds: ['ds_button'],
      scope: 'auto',
      maxStories: 2,
    }),
    ['ds_button', 'ds_chip'],
  );

  assert.deepEqual(
    resolveTargetComponentIds({
      baseManifest,
      headManifest,
      gitChangedIds: [],
      scope: 'all',
      maxStories: 2,
    }),
    ['ds_badge', 'ds_button', 'ds_chip'],
  );

  // A change git cannot tie to a component (a shared token, a theme):
  // auto still compares a small catalog, changed compares nothing.
  const same = { components: baseManifest.components };
  assert.deepEqual(
    resolveTargetComponentIds({
      baseManifest,
      headManifest: same,
      gitChangedIds: [],
      scope: 'auto',
      maxStories: 40,
    }),
    ['ds_badge', 'ds_button'],
  );
  assert.deepEqual(
    resolveTargetComponentIds({
      baseManifest,
      headManifest: same,
      gitChangedIds: [],
      scope: 'changed',
      maxStories: 40,
    }),
    [],
  );
});

test('comparePngBuffers groups changed pixels into regions', () => {
  const white = [255, 255, 255, 255];
  const base = makeSolidPng(80, 40, white, { x: 4, y: 4, w: 6, h: 6, rgba: [0, 0, 0, 255] });
  const head = makeSolidPng(80, 40, white, { x: 60, y: 28, w: 6, h: 6, rgba: [0, 0, 0, 255] });
  const r = comparePngBuffers(base, head);
  assert.equal(r.regions.length, 2);
  assert.ok(r.regions.every((g) => g.width >= 6 && g.height >= 6));
});

test('detects uniform captures per side, independently of the pixel diff', () => {
  const white = makeSolidPng(32, 32, [255, 255, 255, 255]);
  const dark = makeSolidPng(32, 32, [20, 20, 20, 255]);
  const content = makeSolidPng(32, 32, [255, 255, 255, 255], {
    x: 12, y: 10, w: 1, h: 1, rgba: [0, 0, 0, 255],
  });
  for (const blank of [white, dark]) {
    const pair = comparePngBuffers(blank, blank);
    assert.equal(pair.diffPixels, 0);
    assert.ok(pair.baseEmpty && pair.headEmpty);
    const mixed = comparePngBuffers(content, blank);
    assert.ok(!mixed.baseEmpty && mixed.headEmpty);
  }
  const same = comparePngBuffers(content, content);
  assert.ok(!same.baseEmpty && !same.headEmpty);
});
