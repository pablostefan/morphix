import { describe, expect, it } from 'vitest';
import { parseUrlState, serializeUrlState } from '../urlState';
import { parseAnalyticsReport } from '../analyticsReport';

const passedReport = {
  schemaVersion: 1,
  passed: true,
  scenarios: [
    {
      id: 'checkout.default-1',
      expectedEvents: 2,
      observedEvents: 2,
      passed: true,
      issues: [],
    },
  ],
};

it('keeps the analytics preview and revision in shared links', () => {
  const state = parseUrlState('?view=impact&section=analytics&head=feature&vhead=abc123');
  expect(state.impactSection).toBe('analytics');
  expect(parseUrlState(serializeUrlState(state))).toEqual(state);
});

describe('parseAnalyticsReport', () => {
  it('parses a valid report and preserves contract issue identifiers', () => {
    const report = {
      schemaVersion: 1,
      passed: false,
      scenarios: [
        {
          id: 'default',
          expectedEvents: 2,
          observedEvents: 1,
          passed: false,
          issues: [
            { problem: 'missingEvent', step: 'submit', event: 'checkout' },
            { problem: 'wrongValue', step: 'submit', event: 'checkout', property: 'source' },
          ],
        },
      ],
    };

    expect(parseAnalyticsReport(report)).toEqual(report);
  });

  it('rejects non reports and unsupported schema versions', () => {
    expect(parseAnalyticsReport(null)).toBeNull();
    expect(parseAnalyticsReport([])).toBeNull();
    expect(parseAnalyticsReport({ ...passedReport, schemaVersion: 2 })).toBeNull();
    expect(parseAnalyticsReport({ ...passedReport, extra: true })).toBeNull();
  });

  it('requires valid, unique scenario identifiers and at least one scenario', () => {
    expect(parseAnalyticsReport({ ...passedReport, scenarios: [] })).toBeNull();
    expect(parseAnalyticsReport({
      ...passedReport,
      scenarios: [passedReport.scenarios[0], { ...passedReport.scenarios[0] }],
    })).toBeNull();
    expect(parseAnalyticsReport({
      ...passedReport,
      scenarios: [{ ...passedReport.scenarios[0], id: 'not a valid id' }],
    })).toBeNull();
  });

  it('validates event counts and scenario and report status', () => {
    const scenario = passedReport.scenarios[0];
    expect(parseAnalyticsReport({
      ...passedReport,
      scenarios: [{ ...scenario, expectedEvents: 0 }],
    })).toBeNull();
    expect(parseAnalyticsReport({
      ...passedReport,
      scenarios: [{ ...scenario, observedEvents: 3 }],
    })).toBeNull();
    expect(parseAnalyticsReport({
      ...passedReport,
      scenarios: [{ ...scenario, observedEvents: 1 }],
    })).toBeNull();
    expect(parseAnalyticsReport({
      ...passedReport,
      passed: false,
    })).toBeNull();
    expect(parseAnalyticsReport({
      ...passedReport,
      scenarios: [{ ...scenario, passed: false }],
    })).toBeNull();
  });

  it('rejects unknown problems, malformed identifiers, and unexpected issue fields', () => {
    const scenario = passedReport.scenarios[0];
    const failed = { ...scenario, passed: false, issues: [{ problem: 'missingEvent' }] };
    expect(parseAnalyticsReport({ ...passedReport, passed: false, scenarios: [failed] })).toBeNull();
    expect(parseAnalyticsReport({
      ...passedReport,
      passed: false,
      scenarios: [{ ...failed, issues: [{ problem: 'unknownProblem' }] }],
    })).toBeNull();
    expect(parseAnalyticsReport({
      ...passedReport,
      passed: false,
      scenarios: [{ ...failed, issues: [{ problem: 'missingEvent', event: '' }] }],
    })).toBeNull();
    expect(parseAnalyticsReport({
      ...passedReport,
      passed: false,
      scenarios: [{ ...failed, issues: [{ problem: 'missingEvent', payload: 'private' }] }],
    })).toBeNull();
    expect(parseAnalyticsReport({
      ...passedReport,
      scenarios: [{ ...scenario, unexpected: true }],
    })).toBeNull();
  });
});
