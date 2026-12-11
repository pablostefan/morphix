import type { KnobDescriptor } from '../types/morphix';

const buttonKnobs = (
  label: string,
  variant = 'primary',
  disabled = false,
  loading = false,
): KnobDescriptor[] => [
  {
    id: 'variant',
    label: 'Variant',
    type: 'options',
    defaultValue: variant,
    value: variant,
    options: ['primary', 'secondary', 'danger'],
  },
  {
    id: 'label',
    label: 'Label',
    type: 'text',
    defaultValue: label,
    value: label,
  },
  {
    id: 'loading',
    label: 'Loading',
    type: 'boolean',
    defaultValue: loading,
    value: loading,
  },
  {
    id: 'disabled',
    label: 'Disabled',
    type: 'boolean',
    defaultValue: disabled,
    value: disabled,
  },
];

const badgeKnobs = (label: string, tone = 'neutral'): KnobDescriptor[] => [
  {
    id: 'tone',
    label: 'Tone',
    type: 'options',
    defaultValue: tone,
    value: tone,
    options: ['neutral', 'success', 'warning', 'error'],
  },
  {
    id: 'label',
    label: 'Label',
    type: 'text',
    defaultValue: label,
    value: label,
  },
];

export const DEMO_KNOBS_BY_KEY: Record<string, KnobDescriptor[]> = {
  'ds_button::playground': [
    ...buttonKnobs('Continue'),
  ],
  'ds_button::primary': buttonKnobs('Continue'),
  'ds_button::secondary': buttonKnobs('Cancel', 'secondary'),
  'ds_button::danger': buttonKnobs('Delete account', 'danger'),
  'ds_button::disabled': buttonKnobs('Unavailable', 'primary', true),
  'ds_button::loading': buttonKnobs('Saving...', 'primary', false, true),
  'ds_badge::playground': [
    ...badgeKnobs('Beta'),
  ],
  'ds_badge::neutral': badgeKnobs('Novo'),
  'ds_badge::success': badgeKnobs('Aprovado', 'success'),
  'ds_badge::warning': badgeKnobs('Em revisao', 'warning'),
  'ds_badge::error': badgeKnobs('Bloqueado', 'error'),
};
