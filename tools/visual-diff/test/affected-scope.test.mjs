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

test('affected with a component only in Base (removed) or only in Head (added) plus directIds', () => {
  const base = { components: [{ id: 'gone', stories: [{ id: 'a' }] }, { id: 'keep', stories: [{ id: 'a' }] }, { id: 'other', stories: [{ id: 'a' }] }] };
  const head = { components: [{ id: 'keep', stories: [{ id: 'a' }] }, { id: 'other', stories: [{ id: 'a' }] }, { id: 'fresh', stories: [{ id: 'a' }] }] };
  assert.deepEqual(
    resolveTargetComponentIds({ baseManifest: base, headManifest: head, directIds: ['keep'], scope: 'affected' }),
    ['fresh', 'gone', 'keep'],
  );
});

test('affected with gitChangedIds and no directIds', () => {
  const manifest = catalog(5, 1);
  assert.deepEqual(
    resolveTargetComponentIds({ baseManifest: manifest, headManifest: manifest, gitChangedIds: ['c04', 'c01'], scope: 'affected' }),
    ['c01', 'c04'],
  );
});

test('auto with up to 40 stories still compares everything despite directIds', () => {
  const manifest = catalog(10, 4); // exactly 40 stories
  const ids = resolveTargetComponentIds({ baseManifest: manifest, headManifest: manifest, directIds: ['c03'], scope: 'auto', maxStories: 40 });
  assert.equal(ids.length, 10);
});

test('all ignores directIds', () => {
  const manifest = catalog(30);
  const ids = resolveTargetComponentIds({ baseManifest: manifest, headManifest: manifest, directIds: ['c03'], scope: 'all' });
  assert.equal(ids.length, 30);
});

test('directIds with spaces and repeated entries are trimmed and deduplicated', () => {
  const manifest = catalog(5, 1);
  assert.deepEqual(
    resolveTargetComponentIds({
      baseManifest: manifest,
      headManifest: manifest,
      directIds: [' c02 ', 'c02', '', 'c01'],
      scope: 'affected',
    }),
    ['c01', 'c02'],
  );
});

test('manifests without components resolve to nothing in every scope', () => {
  for (const scope of ['auto', 'changed', 'all', 'affected']) {
    assert.deepEqual(
      resolveTargetComponentIds({ baseManifest: {}, headManifest: undefined, directIds: ['a'], scope }),
      [],
    );
  }
});

test('diffThresholdFor works with default parameters and with Sets', () => {
  assert.equal(diffThresholdFor('x'), 0.15);
  assert.equal(diffThresholdFor('x', {}), 0.15);
  assert.equal(
    diffThresholdFor('x', { gitChangedIds: new Set(['x']), directIds: new Set() }),
    0.01,
  );
  assert.equal(
    diffThresholdFor('y', { gitChangedIds: new Set(['x']), directIds: new Set(['y']) }),
    0.01,
  );
  assert.equal(
    diffThresholdFor('z', { gitChangedIds: new Set(['x']), directIds: new Set(['y']) }),
    0.15,
  );
});

test('affected returns a sorted list even when directIds and gitChangedIds are unordered', () => {
  const manifest = catalog(10, 1);
  assert.deepEqual(
    resolveTargetComponentIds({
      baseManifest: manifest,
      headManifest: manifest,
      gitChangedIds: ['c09', 'c00'],
      directIds: ['c07', 'c02', 'c05'],
      scope: 'affected',
    }),
    ['c00', 'c02', 'c05', 'c07', 'c09'],
  );
});
