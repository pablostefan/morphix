import { expect, it } from 'vitest';
import { parseFuzzReport } from './fuzzReport';

const finding = {
  kind: 'overflow', cases: 1, message: 'Overflow',
  example: { label: 'narrow', width: 320, textScale: 1 },
};
function report(item: unknown) {
  return {
    schemaVersion: 1, done: true, truncated: false,
    components: { button: { stories: { primary: { cases: 3, invalid: 0, findings: [item] } } } },
  };
}

it('keeps old results without inventing a comparison', () => {
  expect(parseFuzzReport(report(finding))).toEqual(report(finding));
});

it('rejects corrupt examples, counters and incompatible reports', () => {
  expect(parseFuzzReport(report({ ...finding, example: null }))).toBeNull();
  expect(parseFuzzReport(report({ ...finding, cases: -1 }))).toBeNull();
  expect(parseFuzzReport({ ...report(finding), schemaVersion: 2 })).toBeNull();
  expect(parseFuzzReport(report({ ...finding, status: 'resolved' }))).toBeNull();
});
