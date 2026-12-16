import type { CaptureRegion } from '../components/ReviewCaptureMark';
import type { KnobDescriptor, KnobValues, StageTheme } from '../types/morphix';

interface Context {
  component: string;
  story: string;
  version: string;
  theme: StageTheme;
  scale: number;
  brand?: string;
  region?: CaptureRegion;
  values?: KnobValues;
}

export function requestLink({ component, story, version, theme, scale, brand, region, values }: Context) {
  const link = new URL(location.pathname, location.origin);
  const params = new URLSearchParams({ component, story, version, theme, scale: String(scale) });
  if (brand) params.set('brand', brand);
  if (region) {
    const unit = (n: number) => Math.round(n * 10000);
    const x = unit(region.x);
    const y = unit(region.y);
    params.set('mark', [x, y, unit(region.x + region.width) - x, unit(region.y + region.height) - y].join(','));
  }
  if (values) params.set('props', JSON.stringify(values));
  link.hash = params.toString();
  return link.href;
}

export function readMark(mark: string | null): CaptureRegion | undefined {
  if (!mark || !/^\d{1,5}(,\d{1,5}){3}$/.test(mark)) return;
  const [x, y, width, height] = mark.split(',').map(Number);
  if ((!width !== !height) || x + width > 10000 || y + height > 10000) return;
  return { x: x / 10000, y: y / 10000, width: width / 10000, height: height / 10000 };
}

export function readProps(raw: string, knobs: KnobDescriptor[]): KnobValues | undefined {
  if (raw.length > 2000) return;
  let data;
  try { data = JSON.parse(raw); } catch { return; }
  if (!data || typeof data !== 'object' || Array.isArray(data)) return;
  const result: KnobValues = {};
  for (const [id, value] of Object.entries(data)) {
    const knob = knobs.find(k => k.id === id);
    if (!knob || Object.hasOwn(Object.prototype, id)) return;
    if ((knob.type === 'text' && typeof value === 'string') ||
        (knob.type === 'boolean' && typeof value === 'boolean') ||
        (knob.type === 'options' && typeof value === 'string' && knob.options?.includes(value)) ||
        (knob.type === 'number' && typeof value === 'number' && Number.isFinite(value) &&
          value >= (knob.min ?? -Infinity) && value <= (knob.max ?? Infinity))) {
      result[id] = value;
    } else return;
  }
  return result;
}
