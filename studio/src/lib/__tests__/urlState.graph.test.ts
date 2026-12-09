import { describe, expect, it } from 'vitest';
import { parseUrlState, serializeUrlState } from '../urlState';

describe('urlState graph view', () => {
  it('parses view=graph with head and symbol', () => {
    const state = parseUrlState('?view=graph&head=feat-a&symbol=DsSpacing');
    expect(state.view).toBe('graph');
    expect(state.headBranch).toBe('feat-a');
    expect(state.symbol).toBe('DsSpacing');
  });

  it('lets view=graph win over compare and ignores other view values', () => {
    expect(parseUrlState('?view=graph&compare=1').view).toBe('graph');
    expect(parseUrlState('?view=bogus&compare=1').view).toBe('compare');
  });

  it('round-trips the graph view context', () => {
    const query =
      '?view=graph&component=ds_card&base=main&head=feat-a&vhead=abc1234&changed=ds_card%2Cds_button&symbol=DsSpacing';
    const state = parseUrlState(query);
    const params = new URLSearchParams(serializeUrlState(state));
    expect(params.get('view')).toBe('graph');
    expect(params.has('compare')).toBe(false);
    expect(params.get('base')).toBe('main');
    expect(params.get('head')).toBe('feat-a');
    expect(params.get('vhead')).toBe('abc1234');
    expect(params.get('changed')).toBe('ds_card,ds_button');
    expect(params.get('component')).toBe('ds_card');
    expect(params.get('symbol')).toBe('DsSpacing');
    expect(parseUrlState(serializeUrlState(state))).toEqual(state);
  });

  it('writes symbol only on the graph view', () => {
    const state = parseUrlState('?view=graph&symbol=DsSpacing');
    const catalog = serializeUrlState({ ...state, view: 'catalog' });
    expect(catalog).not.toContain('symbol');
  });

  it('leaves symbol undefined when absent', () => {
    expect(parseUrlState('?compare=1').symbol).toBeUndefined();
  });
});
