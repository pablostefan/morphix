import { renderToStaticMarkup } from 'react-dom/server';
import { describe, expect, it } from 'vitest';
import { StandaloneDemoRenderer } from '../StandaloneDemoRenderer';
import { DEMO_KNOBS_BY_KEY } from '../../lib/demoKnobs';
import type { StageBackground, StageTheme } from '../../types/morphix';

const renderStory = (
  componentId: string,
  storyId: string,
  knobValues: Record<string, string | number | boolean> = {},
) =>
  renderToStaticMarkup(
    <StandaloneDemoRenderer
      role="head"
      componentId={componentId}
      storyId={storyId}
      stageTheme={'light' as StageTheme}
      textScale={1}
      background={'surface' as StageBackground}
      zoom={1}
      knobValues={knobValues}
    />,
  );

describe('standalone demo knobs', () => {
  it('exposes defaults matching every button story and applies edits', () => {
    const stories = {
      primary: ['Continue', 'primary', false, false],
      secondary: ['Cancel', 'secondary', false, false],
      danger: ['Delete account', 'danger', false, false],
      disabled: ['Unavailable', 'primary', true, false],
      loading: ['Saving...', 'primary', false, true],
    } as const;

    for (const [storyId, [label, variant, disabled, loading]] of Object.entries(stories)) {
      const knobs = DEMO_KNOBS_BY_KEY[`ds_button::${storyId}`];
      expect(knobs.find((knob) => knob.id === 'label')?.defaultValue).toBe(label);
      expect(knobs.find((knob) => knob.id === 'variant')?.defaultValue).toBe(variant);
      expect(knobs.find((knob) => knob.id === 'disabled')?.defaultValue).toBe(disabled);
      expect(knobs.find((knob) => knob.id === 'loading')?.defaultValue).toBe(loading);
      expect(renderStory('ds_button', storyId)).toContain(label);
    }

    const edited = renderStory('ds_button', 'disabled', {
      label: 'Edited button',
      disabled: false,
      loading: false,
    });
    expect(edited).toContain('Edited button');
    expect(edited).not.toContain('disabled=""');
    expect(renderStory('ds_button', 'disabled', { variant: 'secondary' })).toContain(
      'background:#F1F5F9',
    );
    expect(renderStory('ds_button', 'disabled', { variant: 'secondary' })).toContain(
      'disabled=""',
    );
    expect(renderStory('ds_button', 'disabled', {})).toBe(
      renderStory('ds_button', 'disabled'),
    );
  });

  it('exposes matching badge label and tone controls and applies edits', () => {
    const stories = {
      neutral: ['Novo', 'neutral'],
      success: ['Aprovado', 'success'],
      warning: ['Em revisao', 'warning'],
      error: ['Bloqueado', 'error'],
    } as const;

    for (const [storyId, [label, tone]] of Object.entries(stories)) {
      const knobs = DEMO_KNOBS_BY_KEY[`ds_badge::${storyId}`];
      expect(knobs).toHaveLength(2);
      expect(knobs.find((knob) => knob.id === 'label')?.defaultValue).toBe(label);
      expect(knobs.find((knob) => knob.id === 'tone')?.defaultValue).toBe(tone);
      expect(renderStory('ds_badge', storyId)).toContain(label);
    }

    expect(renderStory('ds_badge', 'success', { label: 'Custom badge' })).toContain(
      'Custom badge',
    );
    expect(renderStory('ds_badge', 'success', { tone: 'error' })).toContain(
      'background:#FEE2E2',
    );
  });
});
