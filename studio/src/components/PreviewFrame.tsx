import { useT } from '../lib/i18n';
import React, { useEffect, useRef, useState } from 'react';
import { RefreshCw } from 'lucide-react';
import {
  buildEmbedUrl,
  parseFlutterMessage,
  postPingToIframe,
  postSyncToIframe,
} from '../lib/iframeBridge';
import type {
  BrandPresetOption,
  FrameLoadInfo,
  KnobDescriptor,
  KnobValues,
  StageBackground,
  StageTheme,
} from '../types/morphix';
import { DEMO_KNOBS_BY_KEY } from '../lib/demoKnobs';
import { StandaloneDemoRenderer } from './StandaloneDemoRenderer';

interface PreviewFrameProps {
  role: 'base' | 'head' | 'catalog';
  branchSlug: string;
  overrideUrl?: string;
  version: string;
  reloadKey: number;
  isStandaloneDemo: boolean;
  restrictTopNavigation?: boolean;
  componentId: string;
  storyId: string;
  stageTheme: StageTheme;
  textScale: number;
  background: StageBackground;
  zoom: number;
  overlay?: React.ReactNode;
  overlayInteractive?: boolean;
  pageFrame?: { width: number; height: number; scale: number; keepPadding?: boolean };
  brand?: string;
  knobValues: KnobValues;
  loadInfo: FrameLoadInfo;
  onLoadInfoChange: (info: FrameLoadInfo) => void;
  onKnobsDiscovered?: (knobs: KnobDescriptor[]) => void;
  onBrandsDiscovered?: (brands: BrandPresetOption[]) => void;
  onInvalidKnobs?: (message: string, revertKnobs?: KnobValues) => void;
  onContentSize?: (width: number, height: number) => void;
  onRetry: () => void;
}

export const PreviewFrame: React.FC<PreviewFrameProps> = (props) => {
  const frameKey = [
    props.role,
    props.isStandaloneDemo ? 'demo' : 'live',
    props.branchSlug,
    props.overrideUrl ?? '',
    props.version,
    props.reloadKey,
  ].join('::');

  return <PreviewFrameInner key={frameKey} {...props} />;
};

const PreviewFrameInner: React.FC<PreviewFrameProps> = ({
  role,
  branchSlug,
  overrideUrl,
  version,
  reloadKey,
  isStandaloneDemo,
  restrictTopNavigation,
  componentId,
  storyId,
  stageTheme,
  textScale,
  background,
  zoom,
  overlay,
  overlayInteractive,
  pageFrame,
  brand,
  knobValues,
  loadInfo,
  onLoadInfoChange,
  onKnobsDiscovered,
  onBrandsDiscovered,
  onInvalidKnobs,
  onContentSize,
  onRetry,
}) => {
  const t = useT();
  const iframeRef = useRef<HTMLIFrameElement | null>(null);
  const startTimeRef = useRef<number>(0);
  const timeoutRef = useRef<number | null>(null);
  const onLoadInfoRef = useRef(onLoadInfoChange);
  const onKnobsDiscoveredRef = useRef(onKnobsDiscovered);
  const onBrandsDiscoveredRef = useRef(onBrandsDiscovered);
  const onInvalidKnobsRef = useRef(onInvalidKnobs);
  const lastInvalidRef = useRef<string | null>(null);
  const onContentSizeRef = useRef(onContentSize);

  const latestSyncRef = useRef({
    componentId,
    storyId,
    theme: stageTheme,
    textScale,
    bg: background,
    zoom,
    brand,
    knobs: knobValues,
  });

  // Seed iframe URL once per mounted frameKey; all subsequent component, story,
  // theme, textScale, bg, zoom, brand, and knob changes flow via postMessage without reload.
  const [iframeSrc] = useState<string>(() =>
    isStandaloneDemo
      ? ''
      : buildEmbedUrl({
          branchSlug,
          overrideUrl,
          componentId,
          storyId,
          stageTheme,
          textScale,
          background,
          zoom,
          brand,
          version,
          reloadKey,
        }),
  );

  useEffect(() => {
    onLoadInfoRef.current = onLoadInfoChange;
  }, [onLoadInfoChange]);

  useEffect(() => {
    onInvalidKnobsRef.current = onInvalidKnobs;
  }, [onInvalidKnobs]);

  useEffect(() => {
    onKnobsDiscoveredRef.current = onKnobsDiscovered;
  }, [onKnobsDiscovered]);

  useEffect(() => {
    onBrandsDiscoveredRef.current = onBrandsDiscovered;
  }, [onBrandsDiscovered]);

  useEffect(() => {
    onContentSizeRef.current = onContentSize;
  }, [onContentSize]);

  useEffect(() => {
    latestSyncRef.current = {
      componentId,
      storyId,
      theme: stageTheme,
      textScale,
      bg: background,
      zoom,
      brand,
      knobs: knobValues,
    };
  }, [
    componentId,
    storyId,
    stageTheme,
    textScale,
    background,
    zoom,
    brand,
    knobValues,
  ]);

  useEffect(() => {
    if (isStandaloneDemo) {
      onLoadInfoRef.current({
        status: 'ready',
        latencyMs: 1,
        foundInBuild: true,
      });
      return;
    }

    startTimeRef.current = performance.now();
    onLoadInfoRef.current({ status: 'loading' });

    const id = window.setTimeout(() => {
      onLoadInfoRef.current({ status: 'timeout' });
    }, 14000);
    timeoutRef.current = id;

    return () => {
      window.clearTimeout(id);
      if (timeoutRef.current === id) {
        timeoutRef.current = null;
      }
    };
  }, [isStandaloneDemo]);

  // Report demo knobs when in Standalone Demo mode
  useEffect(() => {
    if (!isStandaloneDemo) return;
    const key = `${componentId}::${storyId}`;
    onKnobsDiscoveredRef.current?.(DEMO_KNOBS_BY_KEY[key] ?? []);
  }, [isStandaloneDemo, componentId, storyId]);

  // Listen to ready messages coming strictly from THIS iframe's contentWindow
  useEffect(() => {
    if (isStandaloneDemo) return;

    const handleMessage = (event: MessageEvent) => {
      if (event.source !== iframeRef.current?.contentWindow) {
        return;
      }
      const msg = parseFlutterMessage(event.data);
      if (!msg) return;

      if (timeoutRef.current !== null) {
        window.clearTimeout(timeoutRef.current);
        timeoutRef.current = null;
      }

      const elapsed = Math.max(
        1,
        Math.round(performance.now() - startTimeRef.current),
      );
      onLoadInfoRef.current({
        status: 'ready',
        latencyMs: elapsed,
        foundInBuild: msg.found ?? true,
      });

      if (
        typeof msg.contentWidth === 'number' &&
        typeof msg.contentHeight === 'number' &&
        msg.contentWidth > 0 &&
        msg.contentHeight > 0
      ) {
        onContentSizeRef.current?.(msg.contentWidth, msg.contentHeight);
      }

      const invalidMessage = msg.invalid?.message ?? null;
      if (invalidMessage !== lastInvalidRef.current) {
        lastInvalidRef.current = invalidMessage;
        if (invalidMessage) {
          onInvalidKnobsRef.current?.(invalidMessage, msg.invalid?.revertKnobs);
        }
      }

      if (Array.isArray(msg.brands)) {
        onBrandsDiscoveredRef.current?.(msg.brands);
      }

      const current = latestSyncRef.current;
      if (
        (current.componentId && msg.componentId !== current.componentId) ||
        (current.storyId && msg.storyId !== current.storyId)
      ) {
        postSyncToIframe(iframeRef.current, current);
      } else if (Array.isArray(msg.knobs)) {
        onKnobsDiscoveredRef.current?.(msg.knobs);
      }
    };

    window.addEventListener('message', handleMessage);
    return () => window.removeEventListener('message', handleMessage);
  }, [isStandaloneDemo]);

  // Push live state updates via postMessage without reloading the iframe
  useEffect(() => {
    if (isStandaloneDemo) return;
    postSyncToIframe(iframeRef.current, {
      componentId,
      storyId,
      theme: stageTheme,
      textScale,
      bg: background,
      zoom,
      brand,
      knobs: knobValues,
    });
  }, [
    isStandaloneDemo,
    componentId,
    storyId,
    stageTheme,
    textScale,
    background,
    zoom,
    brand,
    knobValues,
  ]);

  const screenStyle = pageFrame ? {
    width: pageFrame.width * pageFrame.scale,
    height: pageFrame.height * pageFrame.scale,
  } : undefined;
  if (isStandaloneDemo) {
    return (
      <div className={`preview-frame-root${pageFrame ? ' page-preview' : ''}`} data-frame-role={role}>
        <div className="preview-screen" style={screenStyle}>
          <StandaloneDemoRenderer
            role={role}
            componentId={componentId}
            storyId={storyId}
            stageTheme={stageTheme}
            textScale={textScale}
            background={background}
            zoom={pageFrame?.scale ?? zoom}
            knobValues={knobValues}
            onContentSize={(w, h) => onContentSizeRef.current?.(w, h)}
          />
        </div>
      </div>
    );
  }

  const crop = pageFrame?.keepPadding ? 0 : 24;
  return (
    <div className={`preview-frame-root${pageFrame ? ' page-preview' : ''}`} data-frame-role={role}>
      {loadInfo.status === 'loading' && (
        <div className="frame-skeleton" role="status" aria-live="polite">
          <span>{t('Loading {branch} build…', { branch: branchSlug })}</span>
        </div>
      )}

      {loadInfo.status === 'timeout' && (
        <div className="frame-timeout-banner" role="alert">
          <span>
            {t("The {branch} build hasn't responded yet. Its deploy may still be running in Actions.", { branch: branchSlug })}
          </span>
          <button type="button" className="action-btn" onClick={onRetry}>
            <RefreshCw size={13} />
            {t('Reload')}
          </button>
        </div>
      )}

      {iframeSrc && (
        <div className="preview-screen" style={screenStyle}>
          <iframe
            ref={iframeRef}
            className="preview-iframe"
            inert={!!overlay && overlayInteractive}
            style={pageFrame ? {
              // Crop the stage around fixed pages. Standalone widgets need the inset.
              width: pageFrame.width + 2 * crop,
              height: pageFrame.height + 2 * crop,
              transformOrigin: 'top left',
              transform: `scale(${pageFrame.scale}) translate(-${crop}px, -${crop}px)`,
            } : undefined}
            aria-label={t('Morphix {role} preview ({branch})', { role, branch: branchSlug })}
            src={iframeSrc}
            sandbox={restrictTopNavigation ? 'allow-scripts allow-same-origin' : undefined}
            onLoad={() => {
              postSyncToIframe(iframeRef.current, latestSyncRef.current);
              postPingToIframe(iframeRef.current);
            }}
          />
          {overlay}
        </div>
      )}
    </div>
  );
};
