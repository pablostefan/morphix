import assert from 'node:assert/strict';
import test from 'node:test';
import {
  diffThresholdFor,
  normalizeScope,
  parseIdList,
  resolveTargetComponentIds,
} from '../src/pixel-diff.mjs';

/** A catalog of `count` components with `storiesEach` stories, ids `c00`, `c01`... */
function catalog(count, storiesEach = 3) {
  return {
    components: Array.from({ length: count }, (_, i) => ({
      id: `c${String(i).padStart(2, '0')}`,
      stories: Array.from({ length: storiesEach }, (_, s) => ({ id: `s${s}` })),
    })),
  };
}

test('affected compares exactly git-changed + direct components, past the 40-story cap', () => {
  const manifest = catalog(30); // 90 stories
  const ids = resolveTargetComponentIds({
    baseManifest: manifest,
    headManifest: manifest,
    gitChangedIds: [],
    directIds: ['c27', 'c03', 'c12'],
    scope: 'affected',
    maxStories: 40,
  });
  // Sorted, no alphabetical cut, nothing else.
  assert.deepEqual(ids, ['c03', 'c12', 'c27']);
});

test('affected ignores the cap in a small catalog too (exactly the affected set)', () => {
  const manifest = catalog(3, 1);
  assert.deepEqual(
    resolveTargetComponentIds({
      baseManifest: manifest,
      headManifest: manifest,
      gitChangedIds: ['c01'],
      directIds: ['c02'],
      scope: 'affected',
      maxStories: 40,
    }),
    ['c01', 'c02'],
  );
});

test('affected adds added and removed components and drops unknown ids', () => {
  const base = catalog(3, 1);
  const head = { components: [...base.components.slice(1), { id: 'new_one', stories: [{ id: 'a' }] }] };
  assert.deepEqual(
    resolveTargetComponentIds({
      baseManifest: base,
      headManifest: head,
      gitChangedIds: [],
      directIds: ['c02', 'not_in_manifest'],
      scope: 'affected',
    }),
    ['c00', 'c02', 'new_one'],
  );
});

test('affected with nothing affected compares nothing (no fallback cut)', () => {
  const manifest = catalog(30);
  assert.deepEqual(
    resolveTargetComponentIds({
      baseManifest: manifest,
      headManifest: manifest,
      scope: 'affected',
    }),
    [],
  );
});

test('auto above the cap uses the structural dependents instead of the alphabetical cut', () => {
  const manifest = catalog(30);
  assert.deepEqual(
    resolveTargetComponentIds({
      baseManifest: manifest,
      headManifest: manifest,
      gitChangedIds: [],
      directIds: ['c29'],
      scope: 'auto',
      maxStories: 40,
    }),
    ['c29'],
  );
  // Without the graph, the old alphabetical cut stays.
  assert.equal(
    resolveTargetComponentIds({
      baseManifest: manifest,
      headManifest: manifest,
      scope: 'auto',
      maxStories: 40,
    }).length,
    13,
  );
});

test('changed ignores the direct components', () => {
  const manifest = catalog(5, 1);
  assert.deepEqual(
    resolveTargetComponentIds({
      baseManifest: manifest,
      headManifest: manifest,
      gitChangedIds: ['c01'],
      directIds: ['c02'],
      scope: 'changed',
    }),
    ['c01'],
  );
});

test('normalizeScope accepts affected and falls back to auto', () => {
  assert.equal(normalizeScope('affected'), 'affected');
  assert.equal(normalizeScope(' ALL '), 'all');
  assert.equal(normalizeScope('everything'), 'auto');
  assert.equal(normalizeScope(undefined), 'auto');
});

test('parseIdList trims, drops empties and duplicates', () => {
  assert.deepEqual(parseIdList(' a, b,,a ,c '), ['a', 'b', 'c']);
  assert.deepEqual(parseIdList(''), []);
  assert.deepEqual(parseIdList(undefined), []);
});

test('diffThresholdFor uses the direct threshold for git-changed and structural dependents', () => {
  const opts = {
    gitChangedIds: ['ds_button'],
    directIds: ['ds_card'],
    minDiffPercent: 0.01,
    indirectMinDiffPercent: 0.15,
  };
  assert.equal(diffThresholdFor('ds_button', opts), 0.01);
  assert.equal(diffThresholdFor('ds_card', opts), 0.01);
  assert.equal(diffThresholdFor('ds_badge', opts), 0.15);
  assert.equal(diffThresholdFor('ds_card', { ...opts, directIds: new Set(['ds_card']) }), 0.01);
});
