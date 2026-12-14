import { describe, expect, it } from 'vitest';
import { flowSteps } from '../flowSteps';
import type { ManifestComponent } from '../../types/morphix';

function page(...ids: string[]): ManifestComponent {
  return {
    id: 'checkout', title: 'Checkout', kind: 'page', tags: ['morphix:flow'],
    description: '', category: 'Flows', sourcePaths: [], previewFiles: [],
    stories: ids.map(id => ({ id, name: id })),
  };
}

describe('flow steps', () => {
  it('requires explicit opt-in and at least one direct entry point', () => {
    const flow = page('start', 'cart');
    expect(flowSteps({ ...flow, tags: [] })).toBeNull();
    expect(flowSteps({ ...flow, kind: 'component' })).toBeNull();
    expect(flowSteps(page('start'))).toBeNull();
  });

  it('preserves order without claiming changes in a standalone flow', () => {
    const flow = page('start', 'cart', 'delivery');
    expect(flowSteps(flow)).toEqual({ navigation: flow.stories[0], steps: flow.stories.slice(1) });
  });

  it('matches by id after reordering and keeps removed entries selectable', () => {
    const head = page('start', 'delivery', 'cart', 'review');
    const base = page('start', 'cart', 'payment', 'delivery');
    expect(flowSteps(head, base)?.steps.map(s => [s.id, s.change])).toEqual([
      ['delivery', undefined], ['cart', undefined],
      ['review', 'new-step'], ['payment', 'removed-step'],
    ]);
    expect(head.stories).toHaveLength(4);
  });

  it('does not compare new entry points with the previous generic page', () => {
    const flow = flowSteps(page('start', 'cart'), page('default'));
    expect(flow?.navigation.change).toBe('new-step');
    expect(flow?.steps[0].change).toBe('new-step');
  });
});
