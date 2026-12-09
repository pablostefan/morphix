import { describe, expect, it } from 'vitest';

import { impactBadge, impactPanelModel, readImpact, visualTone } from '../impactView';
import type { MorphixReview } from '../../types/morphix';

const review: MorphixReview = {
  schemaVersion: 1,
  sha: 'abc',
  baseSha: 'def',
  axes: { impact: { enabled: true, dependents: 2, visuallyConfirmed: 1, unexpected: 1 } },
  components: {
    ds_button: {
      change: 'modified',
      impact: { role: 'changed', path: ['DsButton'], depth: 0, visual: 'changed', dependents: ['ds_card', 'ds_dialog'] },
    },
    ds_card: {
      impact: { role: 'dependent', via: ['ds_button'], path: ['DsCard', 'DsButton'], depth: 1, visual: 'same' },
    },
    ds_dialog: {
      impact: {
        role: 'dependent',
        via: ['ds_button', 'DsSpacing', 'ds_icon'],
        path: ['DsDialog', 'DsButton'],
        depth: 1,
        uncertain: true,
        visual: 'changed',
      },
    },
    ds_badge: { impact: { role: 'none', via: [], path: [], depth: 0, visual: 'unexpected' } },
    ds_tag: { impact: null },
  },
};

const titles = { ds_button: 'Button', ds_card: 'Card', ds_dialog: 'Dialog' };

describe('impactPanelModel', () => {
  it('lists the dependents of a changed component, strongest signal first', () => {
    const model = impactPanelModel(review, 'ds_button', titles);
    expect(model?.role).toBe('changed');
    expect(model?.visualLabel).toBe('Pixels changed');
    expect(model?.dependents.map((d) => [d.title, d.visual, d.tone])).toEqual([
      ['Dialog', 'changed', 'warning'],
      ['Card', 'same', 'neutral'],
    ]);
  });

  it('derives the dependents from `via` when the list is missing', () => {
    const { dependents: _omit, ...rest } = review.components.ds_button.impact!;
    const older = { ...review, components: { ...review.components, ds_button: { impact: rest } } };
    expect(impactPanelModel(older, 'ds_button')?.dependents.map((d) => d.id)).toEqual(['ds_dialog', 'ds_card']);
  });

  it('shows the cause and the path of a dependent', () => {
    const model = impactPanelModel(review, 'ds_card', titles);
    expect(model?.via).toEqual(['Button']);
    expect(model?.path).toEqual(['DsCard', 'DsButton']);
    expect(model?.tone).toBe('neutral');
  });

  it('is null without impact, for a missing review and for malformed entries', () => {
    expect(impactPanelModel(review, 'ds_tag')).toBeNull();
    expect(impactPanelModel(null, 'ds_button')).toBeNull();
    expect(impactPanelModel(review, 'unknown')).toBeNull();
    expect(readImpact({ role: 'other' })).toBeNull();
    expect(readImpact({ role: 'dependent', via: [1, 'a'], visual: 'weird' })).toEqual({
      role: 'dependent',
      via: ['a'],
      path: [],
      depth: 0,
      uncertain: false,
    });
  });
});

describe('impactBadge', () => {
  it('flags a change without an edge as danger', () => {
    expect(impactBadge(review.components.ds_badge.impact)).toMatchObject({ label: 'No graph edge', tone: 'danger' });
  });

  it('says via whom for a dependent, capped at two names', () => {
    expect(impactBadge(review.components.ds_card.impact, titles)).toMatchObject({
      label: 'via {names}',
      params: { names: 'Button' },
      tone: 'neutral',
    });
    expect(impactBadge(review.components.ds_dialog.impact, titles)).toMatchObject({
      label: 'maybe via {names}',
      params: { names: 'Button, DsSpacing +1' },
      tone: 'warning',
    });
  });

  it('has no badge for a changed component or without impact', () => {
    expect(impactBadge(review.components.ds_button.impact)).toBeNull();
    expect(impactBadge(null)).toBeNull();
  });

  it('marks a global reader', () => {
    expect(impactBadge({ role: 'global', via: ['DsTheme'], visual: 'unverified' })).toMatchObject({
      label: 'Global change',
      tone: 'muted',
    });
  });
});

describe('visualTone', () => {
  it('orders the signals', () => {
    expect(visualTone('unexpected')).toBe('danger');
    expect(visualTone('changed')).toBe('warning');
    expect(visualTone('same')).toBe('neutral');
    expect(visualTone('unverified')).toBe('muted');
    expect(visualTone(undefined)).toBe('muted');
  });
});
