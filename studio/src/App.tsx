import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { Check } from 'lucide-react';
import { CatalogStage } from './components/CatalogStage';
import { CompareStage } from './components/CompareStage';
import { CompareToolbar } from './components/CompareToolbar';
import { ComponentSidebar } from './components/ComponentSidebar';
import { KeyboardShortcutsModal } from './components/KeyboardShortcutsModal';
import { TopBar } from './components/TopBar';
import {
  mergeAndDiffComponents,
  loadStudioData,
  type StudioLoadResult,
} from './lib/manifestLoader';
import { buildShareUrl, parseUrlState, writeUrlState } from './lib/urlState';
import type {
  CompareMode,
  StudioTheme,
  UrlState,
} from './types/morphix';

const COMPARE_MODES_ORDER: CompareMode[] = [
  'side-by-side',
  'stacked',
  'curtain',
  'onion',
  'blink',
];

function isInputFocused(target: EventTarget | null): boolean {
  if (!(target instanceof HTMLElement)) return false;
  const tag = target.tagName.toLowerCase();
  return (
    tag === 'input' ||
    tag === 'textarea' ||
    tag === 'select' ||
    target.isContentEditable
  );
}

export const App: React.FC = () => {
  const [urlState, setUrlState] = useState<UrlState>(() =>
    parseUrlState(window.location.search),
  );
  const [studioData, setStudioData] = useState<StudioLoadResult | null>(null);
  const [studioTheme, setStudioTheme] = useState<StudioTheme>(() => {
    const saved = window.localStorage.getItem('morphix_studio_theme');
    return saved === 'light' ? 'light' : 'dark';
  });
  const [sidebarOpen, setSidebarOpen] = useState<boolean>(
    () => window.innerWidth >= 840,
  );
  const [reloadKey, setReloadKey] = useState(0);
  const [blinkShowHead, setBlinkShowHead] = useState(true);
  const [shortcutsOpen, setShortcutsOpen] = useState(false);
  const [toast, setToast] = useState<string | null>(null);
  const [reviewedByKey, setReviewedByKey] = useState<
    Record<string, string[]>
  >({});

  const showToast = useCallback((message: string) => {
    setToast(message);
  }, []);

  useEffect(() => {
    if (!toast) return;
    const id = window.setTimeout(() => setToast(null), 2400);
    return () => window.clearTimeout(id);
  }, [toast]);

  // Apply theme attribute to document root
  useEffect(() => {
    document.documentElement.setAttribute('data-studio-theme', studioTheme);
    window.localStorage.setItem('morphix_studio_theme', studioTheme);
  }, [studioTheme]);

  // Load branches & manifests when branch selection changes
  const {
    baseBranch,
    headBranch,
    baseVersion,
    headVersion,
    baseUrlOverride,
    headUrlOverride,
    localUrlOverride,
  } = urlState;

  useEffect(() => {
    let active = true;
    loadStudioData({
      baseBranch,
      headBranch,
      baseVersion,
      headVersion,
      baseUrlOverride,
      headUrlOverride,
      localUrlOverride,
    }).then((result) => {
      if (!active) return;
      setStudioData(result);
      setUrlState((prev) => {
        const nextView =
          !window.location.search.includes('compare=') &&
          result.isStandaloneDemo
            ? 'compare'
            : prev.view;
        if (
          prev.baseBranch === result.resolvedBaseBranch &&
          prev.headBranch === result.resolvedHeadBranch &&
          prev.view === nextView
        ) {
          return prev;
        }
        return {
          ...prev,
          view: nextView,
          baseBranch: result.resolvedBaseBranch,
          headBranch: result.resolvedHeadBranch,
        };
      });
    });
    return () => {
      active = false;
    };
  }, [
    baseBranch,
    headBranch,
    baseVersion,
    headVersion,
    baseUrlOverride,
    headUrlOverride,
    localUrlOverride,
  ]);

  // Persist URL query parameters whenever urlState changes (once initialized)
  useEffect(() => {
    if (!studioData) return;
    writeUrlState(urlState);
  }, [urlState, studioData]);

  // Persisted PR review checklist derived cleanly per PR key
  const reviewStorageKey = `morphix_reviewed_${urlState.baseBranch}_${urlState.headBranch}_${urlState.headVersion}`;
  const reviewedIds = useMemo(() => {
    const inMemory = reviewedByKey[reviewStorageKey];
    if (inMemory) {
      return new Set(inMemory);
    }
    try {
      const raw = window.sessionStorage.getItem(reviewStorageKey);
      return new Set(raw ? (JSON.parse(raw) as string[]) : []);
    } catch {
      return new Set<string>();
    }
  }, [reviewedByKey, reviewStorageKey]);

  const toggleReviewed = useCallback(
    (componentId: string) => {
      const next = new Set(reviewedIds);
      if (next.has(componentId)) {
        next.delete(componentId);
      } else {
        next.add(componentId);
      }
      const nextArr = Array.from(next);
      window.sessionStorage.setItem(reviewStorageKey, JSON.stringify(nextArr));
      setReviewedByKey((prev) => ({
        ...prev,
        [reviewStorageKey]: nextArr,
      }));
    },
    [reviewedIds, reviewStorageKey],
  );

  const diffItems = useMemo(() => {
    return mergeAndDiffComponents(
      studioData?.baseManifest ?? null,
      studioData?.headManifest ?? null,
      urlState.changedIds,
    );
  }, [studioData, urlState.changedIds]);

  const selectedEntry = useMemo(() => {
    if (diffItems.length === 0) return null;
    return (
      diffItems.find((item) => item.component.id === urlState.componentId) ??
      diffItems[0]
    );
  }, [diffItems, urlState.componentId]);

  const selectedComponent = selectedEntry?.component ?? null;
  const selectedStoryId = useMemo(() => {
    if (!selectedComponent || selectedComponent.stories.length === 0) {
      return '';
    }
    const found = selectedComponent.stories.find(
      (s) => s.id === urlState.storyId,
    );
    return found ? found.id : selectedComponent.stories[0].id;
  }, [selectedComponent, urlState.storyId]);

  const reviewTargets = useMemo(() => {
    const changed = diffItems.filter((item) => item.status !== 'unchanged');
    return changed.length > 0 ? changed : diffItems;
  }, [diffItems]);

  const reviewedCount = useMemo(
    () =>
      reviewTargets.filter((item) => reviewedIds.has(item.component.id)).length,
    [reviewTargets, reviewedIds],
  );

  const copyText = useCallback(
    async (text: string, message: string) => {
      try {
        await navigator.clipboard.writeText(text);
        showToast(message);
      } catch {
        showToast('Não foi possível copiar automaticamente');
      }
    },
    [showToast],
  );

  const handleCopyShareLink = useCallback(() => {
    const shareUrl = buildShareUrl({
      ...urlState,
      componentId: selectedComponent?.id ?? urlState.componentId,
      storyId: selectedStoryId || urlState.storyId,
    });
    copyText(shareUrl, 'Link do compare copiado com estado atual');
  }, [urlState, selectedComponent, selectedStoryId, copyText]);

  const selectRelativeComponent = useCallback(
    (delta: number) => {
      if (diffItems.length === 0) return;
      const currentIdx = diffItems.findIndex(
        (item) => item.component.id === selectedComponent?.id,
      );
      const safeIdx = currentIdx >= 0 ? currentIdx : 0;
      const nextIdx =
        (safeIdx + delta + diffItems.length) % diffItems.length;
      const nextComp = diffItems[nextIdx].component;
      setUrlState((prev) => ({
        ...prev,
        componentId: nextComp.id,
        storyId: nextComp.stories[0]?.id ?? '',
      }));
    },
    [diffItems, selectedComponent],
  );

  // Global keyboard shortcuts
  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape' && shortcutsOpen) {
        setShortcutsOpen(false);
        return;
      }
      if (isInputFocused(e.target)) return;
      if (e.metaKey || e.ctrlKey) return;

      if (e.key === '?') {
        e.preventDefault();
        setShortcutsOpen((prev) => !prev);
        return;
      }

      if (urlState.view === 'compare' && ['1', '2', '3', '4', '5'].includes(e.key)) {
        const mode = COMPARE_MODES_ORDER[Number(e.key) - 1];
        if (mode) {
          e.preventDefault();
          setUrlState((prev) => ({ ...prev, mode }));
        }
        return;
      }

      if (e.code === 'Space' && urlState.view === 'compare' && urlState.mode === 'blink') {
        e.preventDefault();
        setBlinkShowHead((prev) => !prev);
        return;
      }

      const lower = e.key.toLowerCase();
      if (lower === 't') {
        e.preventDefault();
        setUrlState((prev) => ({
          ...prev,
          stageTheme: prev.stageTheme === 'dark' ? 'light' : 'dark',
        }));
      } else if (lower === 'r') {
        e.preventDefault();
        setReloadKey((k) => k + 1);
        showToast('Recarregando builds...');
      } else if (e.key === '[') {
        e.preventDefault();
        setSidebarOpen((prev) => !prev);
      } else if (lower === 'c') {
        e.preventDefault();
        handleCopyShareLink();
      } else if (lower === 'j' || (e.altKey && e.key === 'ArrowDown')) {
        e.preventDefault();
        selectRelativeComponent(1);
      } else if (lower === 'k' || (e.altKey && e.key === 'ArrowUp')) {
        e.preventDefault();
        selectRelativeComponent(-1);
      }
    };

    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [
    shortcutsOpen,
    urlState.view,
    urlState.mode,
    handleCopyShareLink,
    selectRelativeComponent,
    showToast,
  ]);

  const branches = studioData?.branchesIndex.branches ?? [
    { slug: urlState.baseBranch, branch: urlState.baseBranch },
  ];

  return (
    <div className="studio-shell">
      <TopBar
        view={urlState.view}
        studioTheme={studioTheme}
        sidebarOpen={sidebarOpen}
        isStandaloneDemo={studioData?.isStandaloneDemo ?? false}
        branches={branches}
        baseBranch={urlState.baseBranch}
        headBranch={urlState.headBranch}
        baseVersion={urlState.baseVersion}
        headVersion={urlState.headVersion}
        reviewedCount={reviewedCount}
        totalTargetsCount={reviewTargets.length}
        onToggleSidebar={() => setSidebarOpen((prev) => !prev)}
        onChangeView={(view) => setUrlState((prev) => ({ ...prev, view }))}
        onChangeBaseBranch={(slug) =>
          setUrlState((prev) => ({
            ...prev,
            baseBranch: slug,
            baseVersion:
              branches.find((b) => b.slug === slug)?.shortSha ?? 'latest',
          }))
        }
        onChangeHeadBranch={(slug) =>
          setUrlState((prev) => ({
            ...prev,
            headBranch: slug,
            headVersion:
              branches.find((b) => b.slug === slug)?.shortSha ?? 'latest',
          }))
        }
        onSwapBranches={() =>
          setUrlState((prev) => ({
            ...prev,
            baseBranch: prev.headBranch,
            headBranch: prev.baseBranch,
            baseVersion: prev.headVersion,
            headVersion: prev.baseVersion,
            baseUrlOverride: prev.headUrlOverride,
            headUrlOverride: prev.baseUrlOverride,
          }))
        }
        onCopyShareLink={handleCopyShareLink}
        onReloadFrames={() => {
          setReloadKey((k) => k + 1);
          showToast('Recarregando builds...');
        }}
        onToggleStudioTheme={() =>
          setStudioTheme((prev) => (prev === 'dark' ? 'light' : 'dark'))
        }
        onOpenShortcuts={() => setShortcutsOpen(true)}
      />

      <div className="workspace-body">
        <ComponentSidebar
          open={sidebarOpen}
          view={urlState.view}
          items={diffItems}
          selectedComponentId={selectedComponent?.id ?? ''}
          selectedStoryId={selectedStoryId}
          reviewedIds={reviewedIds}
          onSelectComponent={(componentId, storyId) =>
            setUrlState((prev) => ({
              ...prev,
              componentId,
              storyId: storyId ?? '',
            }))
          }
          onToggleReviewed={toggleReviewed}
        />

        <main className="stage-column">
          <CompareToolbar
            view={urlState.view}
            urlState={urlState}
            onChangeMode={(mode) => setUrlState((prev) => ({ ...prev, mode }))}
            onChangeViewport={(viewport) =>
              setUrlState((prev) => ({ ...prev, viewport, rotated: false }))
            }
            onToggleRotate={() =>
              setUrlState((prev) => ({ ...prev, rotated: !prev.rotated }))
            }
            onChangeStageTheme={(stageTheme) =>
              setUrlState((prev) => ({ ...prev, stageTheme }))
            }
            onChangeTextScale={(textScale) =>
              setUrlState((prev) => ({ ...prev, textScale }))
            }
            onChangeBackground={(background) =>
              setUrlState((prev) => ({ ...prev, background }))
            }
            onChangeZoom={(zoom) => setUrlState((prev) => ({ ...prev, zoom }))}
          />

          {urlState.view === 'compare' ? (
            <CompareStage
              component={selectedComponent}
              storyId={selectedStoryId}
              urlState={urlState}
              reloadKey={reloadKey}
              isStandaloneDemo={studioData?.isStandaloneDemo ?? false}
              blinkShowHead={blinkShowHead}
              onToggleBlink={() => setBlinkShowHead((prev) => !prev)}
              onSelectStory={(storyId) =>
                setUrlState((prev) => ({ ...prev, storyId }))
              }
              onResizeCustomViewport={(width, height) =>
                setUrlState((prev) => ({
                  ...prev,
                  viewport: 'custom',
                  customWidth: width,
                  customHeight: height,
                  rotated: false,
                }))
              }
              onCopyText={copyText}
              onRetryFrames={() => setReloadKey((k) => k + 1)}
            />
          ) : (
            <CatalogStage
              component={selectedComponent}
              storyId={selectedStoryId}
              urlState={urlState}
              reloadKey={reloadKey}
              isStandaloneDemo={studioData?.isStandaloneDemo ?? false}
              onSelectStory={(storyId) =>
                setUrlState((prev) => ({ ...prev, storyId }))
              }
              onCompareWithOtherBranch={() =>
                setUrlState((prev) => ({ ...prev, view: 'compare' }))
              }
              onCopyText={copyText}
              onRetryFrames={() => setReloadKey((k) => k + 1)}
            />
          )}
        </main>
      </div>

      <KeyboardShortcutsModal
        open={shortcutsOpen}
        onClose={() => setShortcutsOpen(false)}
      />

      {toast && (
        <div className="toast" role="status" aria-live="polite">
          <Check size={14} color="var(--accent-success)" />
          <span>{toast}</span>
        </div>
      )}
    </div>
  );
};

export default App;
