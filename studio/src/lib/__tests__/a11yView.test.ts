import { describe, expect, it } from 'vitest';

import { a11yFindingCount, a11yMapBoxes, a11yPanelModel, formatScale } from '../a11yView';
import type { A11yReport, A11yStoryJson } from '../../types/morphix';

function story(over: Partial<A11yStoryJson> = {}): A11yStoryJson {
  return {
    component: 'ds_button',
    story: 'primary',
    textScale: 1,
    reading: ['Salvar, botão'],
    nodes: [{ label: 'Salvar', flags: ['button'], rect: [10, 20, 100, 40] }],
    findings: [],
    ...over,
  };
}

const report = (...stories: A11yStoryJson[]): A11yReport => ({ schemaVersion: 1, stories });

describe('a11yPanelModel', () => {
  it('returns null when the head has no reading for the component', () => {
    expect(a11yPanelModel(report(story()), null, 'other', 'primary')).toBeNull();
    expect(a11yPanelModel(null, null, 'ds_button', 'primary')).toBeNull();
  });

  it('falls back to the first story and lists scales ascending', () => {
    const head = report(
      story({ story: 'secondary', textScale: 2 }),
      story({ story: 'secondary', textScale: 1 }),
    );
    const model = a11yPanelModel(head, null, 'ds_button', 'missing');
    expect(model?.story).toBe('secondary');
    expect(model?.scales).toEqual([1, 2]);
    expect(model?.scale).toBe(1);
    expect(model?.hasBase).toBe(false);
    expect(model?.lines[0].change).toBeNull();
  });

  it('marks new lines and lists removed ones against the base', () => {
    const base = report(story({ reading: ['Salvar, botão', 'Cancelar, botão'] }));
    const head = report(story({ reading: ['Salvar, botão', 'Excluir, botão'] }));
    const model = a11yPanelModel(head, base, 'ds_button', 'primary');
    expect(model?.hasBase).toBe(true);
    expect(model?.lines.map((l) => l.change)).toEqual([null, 'new']);
    expect(model?.removed).toEqual(['Cancelar, botão']);
  });

  it('flags only findings that were not in the base', () => {
    const nodes = [{ label: '', flags: ['button'], rect: [0, 0, 10, 10] as [number, number, number, number] }];
    const old = { kind: 'MISSING_LABEL', message: 'sem rótulo', positions: [1] };
    const added = { kind: 'SMALL_TARGET', message: 'pequeno', positions: [1] };
    const base = report(story({ nodes, findings: [old] }));
    const head = report(story({ nodes, findings: [old, added] }));
    const model = a11yPanelModel(head, base, 'ds_button', 'primary');
    expect(model?.findings.map((f) => f.isNew)).toEqual([false, true]);
    expect(model?.lines[0].problems).toEqual(['MISSING_LABEL', 'SMALL_TARGET']);
  });

  it('does not diff against a base story that failed to render', () => {
    const base = report(story({ error: 'assert', reading: [], nodes: [] }));
    const model = a11yPanelModel(report(story()), base, 'ds_button', 'primary');
    expect(model?.hasBase).toBe(false);
  });

  it('carries the render error of the head', () => {
    const model = a11yPanelModel(report(story({ error: 'boom', reading: [], nodes: [] })), null, 'ds_button', 'primary');
    expect(model?.error).toBe('boom');
  });
});

describe('helpers', () => {
  it('counts findings across stories', () => {
    const f = { kind: 'X', message: 'm' };
    const r = report(story({ findings: [f] }), story({ story: 'b', findings: [f, f] }));
    expect(a11yFindingCount(r, 'ds_button')).toBe(3);
    expect(a11yFindingCount(r, 'none')).toBe(0);
    expect(a11yFindingCount(null, 'ds_button')).toBe(0);
  });

  it('formats scales as percentages', () => {
    expect(formatScale(1)).toBe('100%');
    expect(formatScale(2)).toBe('200%');
  });

  it('maps rects to percentages and clamps overflow', () => {
    const boxes = a11yMapBoxes(
      [
        { label: 'a', rect: [39, 84.4, 195, 84.4] },
        { label: 'b', rect: [300, 800, 200, 200] },
      ],
      new Set([2]),
    );
    expect(boxes[0].x).toBeCloseTo(10);
    expect(boxes[0].y).toBeCloseTo(10);
    expect(boxes[0].w).toBeCloseTo(50);
    expect(boxes[0].hasProblem).toBe(false);
    expect(boxes[1].x + boxes[1].w).toBeLessThanOrEqual(100);
    expect(boxes[1].y + boxes[1].h).toBeLessThanOrEqual(100);
    expect(boxes[1].hasProblem).toBe(true);
  });
});
