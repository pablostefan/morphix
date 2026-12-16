import { expect, it } from 'vitest';
import { readMark, readProps } from '../playgroundRequest';

it('accepts pins and rejects invalid or out-of-frame marks', () => {
  expect(readMark('5000,2500,0,0')).toEqual({ x: .5, y: .25, width: 0, height: 0 });
  for (const value of [null, '-1,0,0,0', '1,2,3', '0,5000,1,5001', 'NaN,0,0,0']) {
    expect(readMark(value)).toBeUndefined();
  }
});

it('restores only values described by the current preview', () => {
  const knobs = [
    { id: 'size', type: 'number' as const, label: 'Size', min: 0, max: 10, defaultValue: 1, value: 1 },
    { id: 'kind', type: 'options' as const, label: 'Kind', options: ['a'], defaultValue: 'a', value: 'a' },
  ];
  expect(readProps('{"size":0,"kind":"a"}', knobs)).toEqual({ size: 0, kind: 'a' });
  for (const raw of ['{', '[]', '{"size":20}', '{"size":"2"}', '{"kind":"x"}', '{"__proto__":0}']) {
    expect(readProps(raw, knobs)).toBeUndefined();
  }
});
