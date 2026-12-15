import { expect, it } from 'vitest';
import { captureViewport } from './captureViewport';

const viewport = { width: 600, height: 380 };
const phone = { width: 390, height: 844 };
const invalid = { width: 0, height: 844 };

it('uses the story if the theme has incomplete dimensions and assumes 1x for old reports', () => {
  expect(captureViewport({ viewport }, invalid, phone)).toEqual(phone);
});

it('falls back to the declared size, then the run default, without scaling either', () => {
  expect(captureViewport({ viewport, scale: 4 }, undefined, invalid, phone)).toEqual(phone);
  expect(captureViewport({ viewport, scale: 0 }, phone)).toEqual(viewport);
  expect(captureViewport({ viewport: invalid })).toBeUndefined();
  expect(captureViewport(null, undefined, undefined, phone)).toBeUndefined();
});
