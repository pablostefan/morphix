import { renderToStaticMarkup } from 'react-dom/server';
import { describe, expect, it } from 'vitest';

import { ImpactPanel } from '../ImpactPanel';
import { Inspector } from '../Inspector';
import { impactPanelModel } from '../../lib/impactView';
import { PT } from '../../lib/pt';
import type { ComponentWithDiff } from '../../lib/manifestLoader';
import type { MorphixReview } from '../../types/morphix';

function review(components: Record<string, unknown>): MorphixReview {
  return { components } as unknown as MorphixReview;
}

function panel(r: MorphixReview, id: string, titles: Record<string, string> = {}): string {
  const model = impactPanelModel(r, id, titles);
  if (!model) throw new Error('no model');
  return renderToStaticMarkup(<ImpactPanel model={model} onSelectComponent={() => undefined} />);
}

describe('ImpactPanel', () => {
  it('shows a dependent with the "No visual change" pill, path and via', () => {
    const html = panel(
      review({
        card: {
          impact: { role: 'dependent', via: ['button'], path: ['DsCard', 'DsButton'], depth: 1, uncertain: false, visual: 'same' },
        },
      }),
      'card',
      { button: 'DsButton' },
    );
    expect(html).toContain(PT['Depends on a change']);
    expect(html).toContain(`impact-pill tone-neutral">${PT['No visual change']}`);
    expect(html).toContain('DsButton');
    expect(html).toContain('DsCard → DsButton');
  });

  it('lists the dependents of a changed component in the model order', () => {
    const html = panel(
      review({
        button: { impact: { role: 'changed', dependents: ['b', 'a'] } },
        a: { impact: { role: 'dependent', via: ['button'], visual: 'same' } },
        b: { impact: { role: 'dependent', via: ['button'], visual: 'unexpected' } },
      }),
      'button',
      { a: 'Alpha', b: 'Beta' },
    );
    expect(html.indexOf('Beta')).toBeGreaterThan(-1);
    expect(html.indexOf('Beta')).toBeLessThan(html.indexOf('Alpha'));
    expect(html).toContain('tone-danger');
  });

  it('explains a possible regression for unexpected without a graph edge', () => {
    const html = panel(review({ x: { impact: { role: 'none', visual: 'unexpected' } } }), 'x');
    expect(html).toContain(
      PT['Pixels changed but nothing this PR changed reaches it in the graph: possible regression (font, asset, external package or rendering).'],
    );
  });
});

describe('Inspector impact tab', () => {
  const entry = {
    status: 'unchanged',
    component: { id: 'card', title: 'DsCard', description: 'Card description', stories: [{ id: 'primary', name: 'Primary' }, { id: 'playground', name: 'Playground' }], tags: [], category: 'x' },
  } as unknown as ComponentWithDiff;

  function inspector(r: MorphixReview | null): string {
    return renderToStaticMarkup(
      <Inspector
        view="compare"
        tab="props"
        entry={entry}
        storyId="primary"
        stageTheme="light"
        diffReport={null}
        knobs={[]}
        knobValues={{}}
        review={r}
        titles={{}}
        onChangeTab={() => undefined}
        onSelectStory={() => undefined}
        onKnobChange={() => undefined}
        onKnobsReset={() => undefined}
        onClose={() => undefined}
      />,
    );
  }

  it('shows the component description and scenarios in Props', () => {
    const html = inspector(null);
    expect(html).toContain('Card description');
    expect(html).toContain('Primary');
    expect(html).toContain('Playground');
    expect(html).toContain('scenario-select-0');
    expect(html).toContain('aria-label="Variações e exemplos Primary"');
  });

  it('separates identified variations from examples while keeping legacy stories visible', () => {
    const original = entry.component.stories;
    entry.component.stories = [
      { id: 'primary', name: 'Primary', kind: 'variant' },
      { id: 'long', name: 'Long text', kind: 'example' },
      { id: 'legacy', name: 'Legacy' },
      { id: 'playground', name: 'Playground', kind: 'playground' },
    ];
    try {
      const html = inspector(null);
      expect(html).toContain(PT['Variations and states']);
      expect(html).toContain(PT.Examples);
      expect(html).toContain('Long text');
      expect(html).toContain('Legacy');
      expect(html).toContain(PT.Customize);
    } finally {
      entry.component.stories = original;
    }
  });

  it('does not show an examples section for the playground alone', () => {
    const original = entry.component.stories;
    entry.component.stories = [
      { id: 'primary', name: 'Primary', kind: 'variant' },
      { id: 'playground', name: 'Playground', kind: 'playground' },
    ];
    try {
      const html = inspector(null);
      expect(html).toContain(PT['Variations and states']);
      expect(html).toContain(PT.Customize);
      expect(html).not.toContain(PT.Examples);
    } finally {
      entry.component.stories = original;
    }
  });

  it('has no Impact tab when the review has no impact', () => {
    expect(inspector(null)).not.toContain('inspector-tab-impact');
    expect(inspector(review({ card: {} }))).not.toContain('inspector-tab-impact');
  });

  it('has the Impact tab when the review has impact for the component', () => {
    expect(inspector(review({ card: { impact: { role: 'global', via: ['DsTheme'], visual: 'same' } } }))).toContain(
      'inspector-tab-impact',
    );
  });
});
