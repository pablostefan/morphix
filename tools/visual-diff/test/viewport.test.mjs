import test from 'node:test';
import assert from 'node:assert/strict';

import { viewportFor } from '../src/viewport.mjs';

const fallback = { width: 600, height: 380 };

test('uses the declared device size of a page', () => {
  assert.deepEqual(viewportFor({ viewport: { width: 390, height: 844 } }, fallback), {
    width: 390,
    height: 844,
  });
});

test('falls back for components and malformed viewports', () => {
  assert.deepEqual(viewportFor(undefined, fallback), fallback);
  assert.deepEqual(viewportFor({}, fallback), fallback);
  assert.deepEqual(viewportFor({ viewport: { width: 0, height: 10 } }, fallback), fallback);
  assert.deepEqual(viewportFor({ viewport: { width: 'x', height: 10 } }, fallback), fallback);
});

test('rounds fractional sizes', () => {
  assert.deepEqual(viewportFor({ viewport: { width: 390.4, height: 843.6 } }, fallback), {
    width: 390,
    height: 844,
  });
});
