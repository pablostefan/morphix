import { describe, expect, it } from 'vitest';
import { parseSupport, summarizeSupport } from '../support';

const baseIssue = {
  id: 'issue-1',
  componentId: 'button',
  scenario: 'default',
  status: 'pending',
};

describe('parseSupport', () => {
  it('parses a valid payload and checks an optional team scope', () => {
    expect(parseSupport({ schemaVersion: 1, teamScope: 'design', issues: [baseIssue] }, 'design'))
      .toEqual([baseIssue]);
    expect(parseSupport({ schemaVersion: 1, issues: [{ ...baseIssue, id: ' issue-1 ' }] })[0].id)
      .toBe('issue-1');
  });

  it('rejects an invalid payload instead of returning partial issues', () => {
    expect(() => parseSupport({
      schemaVersion: 1,
      issues: [baseIssue, { ...baseIssue, id: 'issue-2', status: 'unknown' }],
    })).toThrow();
    expect(() => parseSupport({
      schemaVersion: 1,
      issues: [baseIssue, { ...baseIssue, id: ' issue-1 ' }],
    })).toThrow(/duplicate/);
    expect(() => parseSupport({ schemaVersion: 2, issues: [] })).toThrow();
    expect(() => parseSupport({ schemaVersion: 1, teamScope: 'other', issues: [] }, 'design')).toThrow(/teamScope/);
    expect(() => parseSupport({ schemaVersion: 1, teamScope: 'design', issues: [] })).toThrow(/teamScope/);
  });

  it('validates HTTPS URLs and fix metadata constraints', () => {
    expect(() => parseSupport({ schemaVersion: 1, issues: [{ ...baseIssue, url: 'http://example.com' }] })).toThrow();
    expect(() => parseSupport({ schemaVersion: 1, issues: [{ ...baseIssue, url: 'https://user:pass@example.com' }] })).toThrow();
    expect(() => parseSupport({ schemaVersion: 1, issues: [{ ...baseIssue, fixPr: '0' }] })).toThrow();
    expect(() => parseSupport({ schemaVersion: 1, issues: [{ ...baseIssue, cutId: 'cut-1' }] })).toThrow(/requires fixPr/);
    expect(() => parseSupport({ schemaVersion: 1, issues: [{ ...baseIssue, status: 'pending', fixPr: '12' }] })).toThrow(/confirmed/);
    expect(parseSupport({
      schemaVersion: 1,
      issues: [{ ...baseIssue, status: 'confirmed', url: 'https://example.com', fixPr: '12', cutId: 'cut-1' }],
    })).toHaveLength(1);
  });
});

describe('summarizeSupport', () => {
  it('counts only confirmed issues by component and cut', () => {
    const summary = summarizeSupport([
      { ...baseIssue, status: 'confirmed', cutId: 'cut-a' },
      { ...baseIssue, id: 'issue-2', componentId: 'button', status: 'confirmed', cutId: 'cut-a' },
      { ...baseIssue, id: 'issue-3', componentId: 'dialog', status: 'confirmed', cutId: 'cut-b' },
      { ...baseIssue, id: 'issue-4', status: 'pending' },
      { ...baseIssue, id: 'issue-5', status: 'excluded' },
    ]);

    expect(summary.confirmed).toBe(3);
    expect(summary.byComponent).toEqual(new Map([['button', 2], ['dialog', 1]]));
    expect(summary.byCut).toEqual(new Map([['cut-a', 2], ['cut-b', 1]]));
  });
});
