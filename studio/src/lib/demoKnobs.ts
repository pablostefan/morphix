import type { KnobDescriptor } from '../types/morphix';

export const DEMO_KNOBS_BY_KEY: Record<string, KnobDescriptor[]> = {
  'ds_button::playground': [
    {
      id: 'label',
      label: 'Label',
      type: 'text',
      defaultValue: 'Continue',
      value: 'Continue',
    },
    {
      id: 'variant',
      label: 'Variant',
      type: 'options',
      defaultValue: 'primary',
      value: 'primary',
      options: ['primary', 'secondary', 'danger'],
    },
    {
      id: 'loading',
      label: 'Loading',
      type: 'boolean',
      defaultValue: false,
      value: false,
    },
    {
      id: 'disabled',
      label: 'Disabled',
      type: 'boolean',
      defaultValue: false,
      value: false,
    },
  ],
  'ds_badge::playground': [
    {
      id: 'label',
      label: 'Label',
      type: 'text',
      defaultValue: 'Beta',
      value: 'Beta',
    },
    {
      id: 'tone',
      label: 'Tone',
      type: 'options',
      defaultValue: 'neutral',
      value: 'neutral',
      options: ['neutral', 'success', 'warning', 'error'],
    },
  ],
};
