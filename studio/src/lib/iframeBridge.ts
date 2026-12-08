import type {
  BrandPresetOption,
  KnobDescriptor,
  KnobValues,
  StageBackground,
  StageTheme,
} from '../types/morphix';

export function resolveBranchBaseUrl(
  branchSlug: string,
  overrideUrl?: string,
): string {
  if (overrideUrl && overrideUrl.trim().length > 0) {
    const trimmed = overrideUrl.trim();
    return trimmed.endsWith('/') ? trimmed : `${trimmed}/`;
  }
  const safeSlug = encodeURIComponent(branchSlug || 'main');
  return `./${safeSlug}/`;
}

export interface EmbedUrlOptions {
  branchSlug: string;
  overrideUrl?: string;
  componentId: string;
  storyId: string;
  stageTheme: StageTheme;
  textScale: number;
  background: StageBackground;
  zoom: number;
  brand?: string;
  version: string;
  reloadKey: number;
}

export function buildEmbedUrl(options: EmbedUrlOptions): string {
  const basePath = resolveBranchBaseUrl(
    options.branchSlug,
    options.overrideUrl,
  );
  const url = new URL(basePath, window.location.href);
  url.searchParams.set('embed', '1');
  if (options.componentId) {
    url.searchParams.set('component', options.componentId);
  }
  if (options.storyId) {
    url.searchParams.set('story', options.storyId);
  }
  url.searchParams.set('theme', options.stageTheme);
  url.searchParams.set('textScale', String(options.textScale));
  url.searchParams.set('bg', options.background);
  url.searchParams.set('zoom', String(options.zoom));
  if (options.brand) {
    url.searchParams.set('brand', options.brand);
  }
  if (options.version && options.version !== 'latest') {
    url.searchParams.set('v', options.version);
  }
  if (options.reloadKey > 0) {
    url.searchParams.set('r', String(options.reloadKey));
  }
  return url.toString();
}

export function buildDirectComponentUrl(options: {
  branchSlug: string;
  overrideUrl?: string;
  componentId: string;
  storyId: string;
  version: string;
}): string {
  const basePath = resolveBranchBaseUrl(
    options.branchSlug,
    options.overrideUrl,
  );
  const url = new URL(basePath, window.location.href);
  if (options.componentId) {
    url.searchParams.set('component', options.componentId);
  }
  if (options.storyId) {
    url.searchParams.set('story', options.storyId);
  }
  if (options.version && options.version !== 'latest') {
    url.searchParams.set('v', options.version);
  }
  return url.toString();
}

export interface SyncMessagePayload {
  componentId: string;
  storyId: string;
  theme: StageTheme;
  textScale: number;
  bg: StageBackground;
  zoom: number;
  brand?: string;
  knobs?: KnobValues;
}

export function postSyncToIframe(
  iframe: HTMLIFrameElement | null,
  payload: SyncMessagePayload,
): void {
  const target = iframe?.contentWindow;
  if (!target) return;
  target.postMessage(
    JSON.stringify({
      source: 'morphix-studio',
      type: 'sync',
      ...payload,
      knobs: payload.knobs ?? {},
    }),
    '*',
  );
}

export function postPingToIframe(iframe: HTMLIFrameElement | null): void {
  const target = iframe?.contentWindow;
  if (!target) return;
  target.postMessage(
    JSON.stringify({
      source: 'morphix-studio',
      type: 'ping',
    }),
    '*',
  );
}

export interface FlutterReadyMessage {
  source: 'morphix-flutter';
  type: 'ready';
  componentId?: string;
  storyId?: string;
  found?: boolean;
  theme?: StageTheme;
  brand?: string;
  brands?: BrandPresetOption[];
  knobs?: KnobDescriptor[];
  contentWidth?: number;
  contentHeight?: number;
  /** Set when the knob values made the widget constructor throw (assert). */
  invalid?: { message?: string; revertKnobs?: KnobValues };
}

export function parseFlutterMessage(raw: unknown): FlutterReadyMessage | null {
  if (typeof raw !== 'string') {
    return null;
  }
  try {
    const parsed = JSON.parse(raw) as Partial<FlutterReadyMessage>;
    if (
      parsed &&
      parsed.source === 'morphix-flutter' &&
      parsed.type === 'ready'
    ) {
      return parsed as FlutterReadyMessage;
    }
    return null;
  } catch {
    return null;
  }
}
