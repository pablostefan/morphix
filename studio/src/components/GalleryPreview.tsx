import { createContext, useContext, useEffect, useLayoutEffect, useRef, useState, type ReactNode } from 'react';
import { useI18n } from '../lib/i18n';

interface GalleryEngine {
  addView(options: { hostElement: HTMLElement; initialData: string }): number;
  removeView(id: number): void;
}

const Engine = createContext<GalleryEngine | null>(null);

export function GalleryRuntime({ src, children }: { src: string; children: ReactNode }) {
  const { t } = useI18n();
  const frame = useRef<HTMLIFrameElement>(null);
  const [engine, setEngine] = useState<GalleryEngine | null>(null);
  const [hidden, setHidden] = useState(document.hidden);
  useEffect(() => {
    const change = () => setHidden(document.hidden);
    document.addEventListener('visibilitychange', change);
    return () => document.removeEventListener('visibilitychange', change);
  }, []);
  const [failed, setFailed] = useState(false);
  const [attempt, setAttempt] = useState(0);
  useLayoutEffect(() => {
    const timeout = setTimeout(() => setFailed(true), 15000);
    const ready = (event: MessageEvent) => {
      const runtime = frame.current?.contentWindow as (Window & { morphixGallery?: GalleryEngine }) | null;
      if (event.origin !== location.origin || event.source !== runtime || event.data !== 'morphix-gallery-ready' ||
        !runtime?.morphixGallery) return;
      clearTimeout(timeout);
      setFailed(false);
      setEngine(runtime.morphixGallery);
    };
    window.addEventListener('message', ready);
    return () => {
      clearTimeout(timeout);
      window.removeEventListener('message', ready);
    };
  }, [attempt]);

  return <Engine.Provider value={hidden ? null : engine}>
    <iframe key={attempt} ref={frame} className="pg-engine" src={src} title={t('Gallery')}
      aria-hidden="true" tabIndex={-1} sandbox="allow-scripts allow-same-origin"/>
    {!engine && failed &&
      <button className="pg-button" onClick={() => { setFailed(false); setAttempt(attempt + 1); }}>{t('Retry previews')}</button>}
    {children}
  </Engine.Provider>;
}

export function GalleryPreview({ url, screen }: { url: string; screen?: { width: number; height: number } }) {
  const { t } = useI18n();
  const host = useRef<HTMLSpanElement>(null);
  const engine = useContext(Engine);
  useLayoutEffect(() => {
    const element = host.current;
    if (!engine || !element) return;
    let id: number | undefined;
    const remove = () => {
      if (id !== undefined) engine.removeView(id);
      id = undefined;
    };
    const observer = new IntersectionObserver(entries => {
      const entry = entries[entries.length - 1];
      if (entry.intersectionRatio === 0) {
        remove();
      } else if (id === undefined) {
        id = engine.addView({ hostElement: element, initialData: url + '&thumbnail=1' });
      }
    }, { threshold: 0.00001 }); // Edge contact alone can report isIntersecting.
    observer.observe(element);
    return () => {
      observer.disconnect();
      observer.takeRecords();
      remove();
    };
  }, [engine, url]);
  // The Flutter stage includes 24 logical pixels of padding on each side.
  const ratio = screen && (screen.width + 48) / (screen.height + 48);
  const preview = <span className="pg-thumb"
    style={ratio ? { aspectRatio: String(ratio), width: `min(100cqw, ${ratio * 100}cqh)` } : undefined}
    data-loading={t('Loading…')} ref={host} aria-hidden="true" inert/>;
  return screen ? <span className="pg-screen-well">{preview}</span> : preview;
}
