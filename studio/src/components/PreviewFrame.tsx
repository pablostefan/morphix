import React, { useEffect, useRef, useState } from 'react';
import { RefreshCw } from 'lucide-react';
import {
  buildEmbedUrl,
  parseFlutterMessage,
  postPingToIframe,
  postSyncToIframe,
} from '../lib/iframeBridge';
import type {
  FrameLoadInfo,
  StageBackground,
  StageTheme,
} from '../types/morphix';
import { StandaloneDemoRenderer } from './StandaloneDemoRenderer';

interface PreviewFrameProps {
  role: 'base' | 'head' | 'catalog';
  branchSlug: string;
  overrideUrl?: string;
  version: string;
  reloadKey: number;
  isStandaloneDemo: boolean;
  componentId: string;
  storyId: string;
  stageTheme: StageTheme;
  textScale: number;
  background: StageBackground;
  zoom: number;
  loadInfo: FrameLoadInfo;
  onLoadInfoChange: (info: FrameLoadInfo) => void;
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
  componentId,
  storyId,
  stageTheme,
  textScale,
  background,
  zoom,
  loadInfo,
  onLoadInfoChange,
  onRetry,
}) => {
  const iframeRef = useRef<HTMLIFrameElement | null>(null);
  const startTimeRef = useRef<number>(0);
  const timeoutRef = useRef<number | null>(null);
  const onLoadInfoRef = useRef(onLoadInfoChange);

  const latestSyncRef = useRef({
    componentId,
    storyId,
    theme: stageTheme,
    textScale,
    bg: background,
    zoom,
  });

  // Seed iframe URL once per mounted frameKey; all subsequent component, story,
  // theme, textScale, bg, and zoom changes flow via postMessage without reload.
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
          version,
          reloadKey,
        }),
  );

  useEffect(() => {
    onLoadInfoRef.current = onLoadInfoChange;
  }, [onLoadInfoChange]);

  useEffect(() => {
    latestSyncRef.current = {
      componentId,
      storyId,
      theme: stageTheme,
      textScale,
      bg: background,
      zoom,
    };
  }, [componentId, storyId, stageTheme, textScale, background, zoom]);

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

      const current = latestSyncRef.current;
      if (
        (current.componentId && msg.componentId !== current.componentId) ||
        (current.storyId && msg.storyId !== current.storyId)
      ) {
        postSyncToIframe(iframeRef.current, current);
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
    });
  }, [
    isStandaloneDemo,
    componentId,
    storyId,
    stageTheme,
    textScale,
    background,
    zoom,
  ]);

  if (isStandaloneDemo) {
    return (
      <div className="preview-frame-root" data-frame-role={role}>
        <StandaloneDemoRenderer
          role={role}
          componentId={componentId}
          storyId={storyId}
          stageTheme={stageTheme}
          textScale={textScale}
          background={background}
          zoom={zoom}
        />
      </div>
    );
  }

  return (
    <div className="preview-frame-root" data-frame-role={role}>
      {loadInfo.status === 'loading' && (
        <div className="frame-skeleton" role="status" aria-live="polite">
          <span>Carregando Flutter embed ({branchSlug})...</span>
        </div>
      )}

      {loadInfo.status === 'timeout' && (
        <div className="frame-timeout-banner" role="alert">
          <span>
            Build da branch <strong>{branchSlug}</strong> ainda não respondeu.
            O deploy no Actions pode estar em andamento.
          </span>
          <button type="button" className="action-btn" onClick={onRetry}>
            <RefreshCw size={13} />
            Recarregar
          </button>
        </div>
      )}

      {iframeSrc && (
        <iframe
          ref={iframeRef}
          className="preview-iframe"
          title={`Morphix ${role} preview (${branchSlug})`}
          src={iframeSrc}
          onLoad={() => {
            postSyncToIframe(iframeRef.current, latestSyncRef.current);
            postPingToIframe(iframeRef.current);
          }}
        />
      )}
    </div>
  );
};
