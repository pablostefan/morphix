import { flowSteps } from './lib/flowSteps';
import { FlowStepSelector } from './components/FlowStepSelector';
import { useT } from './lib/i18n';
import React, {
  Suspense,
  useCallback,
  useEffect,
  useMemo,
  useRef,
  useState,
} from 'react';
import { Check } from 'lucide-react';
import { CompareStage } from './components/CompareStage';
import { CompareToolbar } from './components/CompareToolbar';
import { ComponentSidebar } from './components/ComponentSidebar';
import { Inspector, type InspectorTab } from './components/Inspector';
import { KeyboardShortcutsModal } from './components/KeyboardShortcutsModal';
import { ProductGuideModal } from './components/ProductGuideModal';
import { ReviewBar } from './components/ReviewBar';
import type { ReviewDialog } from './components/ReviewInviteControl';
import { ReviewInviteControl } from './components/ReviewInviteControl';
import { TopBar } from './components/TopBar';
import {
  mergeAndDiffComponents,
  loadStudioData,
  type StudioLoadResult,
} from './lib/manifestLoader';
import {
  buildShareUrl,
  parseUrlState,
  pullRequestUrl,
  writeUrlState,
} from './lib/urlState';
import { resolveBranchBaseUrl } from './lib/iframeBridge';
import { fetchReviewInvite, getLinkedReviewRequest, getReviewInviteToken, reviewProgress, ReviewInviteHttpError, reviewInviteErrorMessage, validateReviewInvite, type ReviewInvite, type ReviewThread } from './lib/reviewInvite';
import {
  ALL_STORIES_ID,
  type BrandPresetOption,
  type CompareMode,
  type KnobDescriptor,
  type KnobValue,
  type KnobValues,
  type StudioTheme,
  type StudioView,
  type UrlState,
} from './types/morphix';

const ImpactCenterView = React.lazy(
  () => import('./components/impact/ImpactCenterView'),
);

// Keys 1–3 are the primary modes shown in the toolbar; 4–6 live in "More".
const COMPARE_MODES_ORDER: CompareMode[] = [
  'side-by-side',
  'curtain',
  'diff',
  'stacked',
  'onion',
  'blink',
];

const NARROW_BREAKPOINT = 840;
const WIDE_BREAKPOINT = 1180;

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
  const t = useT();
  const [urlState, setUrlState] = useState<UrlState>(() =>
    parseUrlState(window.location.search),
  );
  const [studioData, setStudioData] = useState<StudioLoadResult | null>(null);
  const [studioTheme, setStudioTheme] = useState<StudioTheme>(() => {
    const saved = window.localStorage.getItem('morphix_studio_theme');
    return saved === 'light' ? 'light' : 'dark';
  });
  const [sidebarOpen, setSidebarOpen] = useState<boolean>(
    () => window.innerWidth >= NARROW_BREAKPOINT,
  );
  const [inspectorOpen, setInspectorOpen] = useState<boolean>(
    () => window.innerWidth >= WIDE_BREAKPOINT,
  );
  const prevWidthRef = useRef<number>(
    typeof window !== 'undefined' ? window.innerWidth : 1440,
  );
  useEffect(() => {
    // Em tela estreita (<840px) os painéis cobrem o palco: fecha apenas ao cruzar para mobile.
    const onResize = () => {
      const w = window.innerWidth;
      const prev = prevWidthRef.current;
      prevWidthRef.current = w;
      if (w < NARROW_BREAKPOINT && prev >= NARROW_BREAKPOINT) {
        setSidebarOpen(false);
        setInspectorOpen(false);
      }
    };
    window.addEventListener('resize', onResize);
    return () => window.removeEventListener('resize', onResize);
  }, []);
  const [inspectorTab, setInspectorTab] = useState<InspectorTab>('props');
  const [effectiveZoom, setEffectiveZoom] = useState(1);
  const [reloadKey, setReloadKey] = useState(0);
  const [blinkShowHead, setBlinkShowHead] = useState(true);
  const [shortcutsOpen, setShortcutsOpen] = useState(false);
  const [guideOpen, setGuideOpen] = useState(false);
  const [toast, setToast] = useState<string | null>(null);
  const [reviewInviteToken] = useState(() => getReviewInviteToken());
  const [reviewedByKey, setReviewedByKey] = useState<
    Record<string, string[]>
  >({});
  const [availableBrands, setAvailableBrands] = useState<BrandPresetOption[]>(
    [],
  );

  // Keyed by `${componentId}::${storyId}` so switching component/story resets cleanly
  const [baseKnobsByKey, setBaseKnobsByKey] = useState<
    Record<string, KnobDescriptor[]>
  >({});
  const [knobsSchemaByKey, setKnobsSchemaByKey] = useState<
    Record<string, KnobDescriptor[]>
  >({});
  const [knobValuesByKey, setKnobValuesByKey] = useState<
    Record<string, KnobValues>
  >({});

  const showToast = useCallback((message: string) => {
    setToast(t(message));
  }, [t]);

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
        if (
          prev.baseBranch === result.resolvedBaseBranch &&
          prev.headBranch === result.resolvedHeadBranch
        ) {
          return prev;
        }
        return {
          ...prev,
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

  const [reviewDialog, setReviewDialog] = useState<ReviewDialog>(null);
  const [invite, updateInvite] = useState<ReviewInvite | null>(null);
  const inviteRevision = useRef(0);
  // A pending read must not overwrite an action just confirmed by the service.
  const setInvite = useCallback<React.Dispatch<React.SetStateAction<ReviewInvite | null>>>((action) => {
    inviteRevision.current++;
    updateInvite(action);
  }, []);
  const refreshInvite = useRef<(() => void) | null>(null);
  const [loadError, setLoadError] = useState('');
  useEffect(() => {
    if (!reviewInviteToken) return;
    let active = true;
    let nextRead = 0;
    let timer: number | undefined;
    const refresh = () => {
      window.clearTimeout(timer);
      // Coalesce focus and dialog events within the ten reads/minute budget.
      const delay = Math.max(0, nextRead - Date.now());
      timer = window.setTimeout(async () => {
        nextRead = Date.now() + 6500;
        const revision = ++inviteRevision.current;
        try {
          const result = await fetchReviewInvite(reviewInviteToken);
          if (!active || revision !== inviteRevision.current) return;
          updateInvite(result);
          setLoadError('');
        } catch (error) {
          if (!active || revision !== inviteRevision.current) return;
          if (error instanceof ReviewInviteHttpError && [401, 403, 410].includes(error.status)) {
            updateInvite(null);
          }
          setLoadError(error instanceof ReviewInviteHttpError
            ? reviewInviteErrorMessage(error.status)
            : 'Could not connect to the review service.');
        }
      }, delay);
    };
    refreshInvite.current = refresh;
    refresh();
    window.addEventListener('focus', refresh);
    return () => {
      active = false;
      window.clearTimeout(timer);
      refreshInvite.current = null;
      window.removeEventListener('focus', refresh);
    };
  }, [reviewInviteToken]);

  useEffect(() => {
    if (reviewDialog === 'requests' || reviewDialog === 'componentRequests') refreshInvite.current?.();
  }, [reviewDialog]);

  const contextError = useMemo(() => invite
    ? validateReviewInvite(invite, urlState, studioData?.baseManifest ?? null, studioData?.headManifest ?? null)
    : null,
  [invite, urlState, studioData]);
  const reviewStorageKey = reviewInviteToken
    ? JSON.stringify(['morphix_reviewed', urlState.repoSlug, urlState.prNumber, studioData?.baseManifest?.build?.sha, studioData?.headManifest?.build?.sha])
    : `morphix_reviewed_${urlState.baseBranch}_${urlState.headBranch}_${urlState.headVersion}`;
  const manualIds = useMemo(() => {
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

  const diffItems = useMemo(() => {
    if (!studioData?.headManifest) return [];
    const { review, baseManifest, headManifest } = studioData;
    const changedIds = [...urlState.changedIds];
    if (review && (!review.sha || review.sha === headManifest.build?.sha) &&
        (!review.baseSha || review.baseSha === baseManifest?.build?.sha)) {
      for (const [id, entry] of Object.entries(review.components)) {
        if (entry?.impact?.role === 'changed') changedIds.push(id);
      }
    }
    return mergeAndDiffComponents(
      studioData?.baseManifest ?? null,
      studioData?.headManifest ?? null,
      changedIds,
      studioData?.diffReport ?? null,
    ).filter(item => item.status !== 'unchanged');
  }, [studioData, urlState.changedIds]);

  const componentTitles = useMemo(
    () =>
      Object.fromEntries(
        (studioData?.headManifest?.components ?? []).map((c) => [c.id, c.title]),
      ),
    [studioData],
  );

  const selectedEntry = useMemo(() => {
    if (diffItems.length === 0) return null;
    return (
      diffItems.find((item) => item.component.id === urlState.componentId) ??
      diffItems[0]
    );
  }, [diffItems, urlState.componentId]);

  const selectedComponent = selectedEntry?.component ?? null;
  useEffect(() => {
    if (!studioData) return;
    if (urlState.view === 'compare' && urlState.componentId && urlState.componentId !== selectedComponent?.id) {
      writeUrlState({ ...urlState, componentId: selectedComponent?.id ?? '', storyId: '' });
    } else {
      writeUrlState(urlState);
    }
  }, [studioData, urlState, selectedComponent]);
  const flow = useMemo(() => flowSteps(
    selectedComponent,
    urlState.view === 'compare' && selectedEntry?.inHead
      ? studioData?.baseManifest?.components.find(c => c.id === selectedComponent?.id)
      : undefined,
  ), [selectedComponent, selectedEntry, studioData, urlState.view]);
  const selectedStep = flow?.steps.find(step => step.id === urlState.storyId) ?? flow?.navigation;
  const selectedStoryId = useMemo(() => {
    if (selectedStep) return selectedStep.id;
    if (!selectedComponent || selectedComponent.stories.length === 0) {
      return '';
    }
    if (
      urlState.storyId === ALL_STORIES_ID &&
      selectedComponent.stories.length > 1
    ) {
      return ALL_STORIES_ID;
    }
    const found = selectedComponent.stories.find(
      (s) => s.id === urlState.storyId,
    );
    return found ? found.id : selectedComponent.stories[0].id;
  }, [selectedStep, selectedComponent, urlState.storyId]);

  const stageKey = `${selectedComponent?.id ?? ''}::${selectedStoryId}`;
  const discoveredKnobs = useMemo(() => {
    if (selectedStoryId === ALL_STORIES_ID) return [];
    return knobsSchemaByKey[stageKey] ?? [];
  }, [knobsSchemaByKey, stageKey, selectedStoryId]);

  // Ids of knobs the Base frame exposes; null until Base reports (or if it can't).
  const baseKnobIds = useMemo(() => {
    if (urlState.view !== 'compare') return null;
    const base = baseKnobsByKey[stageKey];
    return base ? base.map((k) => k.id) : null;
  }, [urlState.view, baseKnobsByKey, stageKey]);

  const activeKnobValues = useMemo(
    () => knobValuesByKey[stageKey] ?? {},
    [knobValuesByKey, stageKey],
  );


  const handleKnobsDiscovered = useCallback(
    (componentId: string, storyId: string, knobs: KnobDescriptor[]) => {
      const key = `${componentId}::${storyId}`;
      setKnobsSchemaByKey((prev) => {
        const existing = prev[key];
        if (
          existing &&
          JSON.stringify(existing) === JSON.stringify(knobs)
        ) {
          return prev;
        }
        return { ...prev, [key]: knobs };
      });
    },
    [],
  );

  const handleBaseKnobsDiscovered = useCallback(
    (componentId: string, storyId: string, knobs: KnobDescriptor[]) => {
      const key = `${componentId}::${storyId}`;
      setBaseKnobsByKey((prev) => {
        const existing = prev[key];
        if (existing && JSON.stringify(existing) === JSON.stringify(knobs)) {
          return prev;
        }
        return { ...prev, [key]: knobs };
      });
    },
    [],
  );

  const handleBrandsDiscovered = useCallback((brands: BrandPresetOption[]) => {
    setAvailableBrands((prev) => {
      if (JSON.stringify(prev) === JSON.stringify(brands)) {
        return prev;
      }
      return brands;
    });
  }, []);

  const handleKnobChange = useCallback(
    (id: string, value: KnobValue) => {
      setKnobValuesByKey((prev) => ({
        ...prev,
        [stageKey]: {
          ...(prev[stageKey] ?? {}),
          [id]: value,
        },
      }));
    },
    [stageKey],
  );

  const handleInvalidKnobs = useCallback(
    (message: string, revertKnobs?: KnobValues) => {
      setKnobValuesByKey((prev) => {
        if (!revertKnobs) return prev;
        return { ...prev, [stageKey]: revertKnobs };
      });
      showToast(`Invalid combination: ${message}`);
    },
    [stageKey, showToast],
  );

  const handleKnobsReset = useCallback(() => {
    setKnobValuesByKey((prev) => {
      if (!prev[stageKey]) return prev;
      const next = { ...prev };
      delete next[stageKey];
      return next;
    });
  }, [stageKey]);


  const progress = useMemo(() => reviewProgress(
    diffItems.map(item => item.component.id), manualIds, contextError ? null : invite,
  ), [diffItems, manualIds, contextError, invite]);
  const { reviewedCount, reviewedIds, requested, pending } = progress;

  const toggleReviewed = useCallback(
    (componentId: string) => {
      if (requested.has(componentId)) return;
      const next = new Set(manualIds);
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
    [manualIds, requested, reviewStorageKey],
  );

  const copyText = useCallback(
    async (text: string, message: string) => {
      try {
        await navigator.clipboard.writeText(text);
        showToast(message);
      } catch {
        showToast('Could not copy to the clipboard');
      }
    },
    [showToast],
  );

  const handleCopyShareLink = useCallback(() => {
    const shareUrl = buildShareUrl(
      urlState.view === 'graph' || urlState.view === 'impact'
        ? urlState
        : {
            ...urlState,
            componentId: selectedComponent?.id ?? '',
            storyId: selectedStoryId || urlState.storyId,
          },
    );
    copyText(shareUrl, 'Link to this view copied');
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
        symbol: undefined,
      }));
    },
    [diffItems, selectedComponent],
  );

  const prUrl = pullRequestUrl(urlState);

  const handleApprove = useCallback(() => {
    copyText(
      '/morphix approve',
      prUrl
        ? 'Copied /morphix approve. Paste it as a comment on the PR.'
        : 'Copied /morphix approve. Paste it as a comment on your PR.',
    );
    if (prUrl) {
      window.open(`${prUrl}#issuecomment-new`, '_blank', 'noopener');
    }
  }, [copyText, prUrl]);

  const reloadFrames = useCallback(() => {
    setReloadKey((k) => k + 1);
    showToast('Reloading builds…');
  }, [showToast]);

  const handleEffectiveZoomChange = useCallback((zoom: number) => {
    setEffectiveZoom(zoom);
  }, []);

  const selectedComponentId = selectedComponent?.id;
  const report = studioData?.diffReport;
  const baseSha = studioData?.baseManifest?.build?.sha;
  const headSha = studioData?.headManifest?.build?.sha;
  const directReview = !reviewInviteToken && urlState.repoSlug && urlState.prNumber && baseSha && headSha
    ? { repo: urlState.repoSlug, pr: urlState.prNumber, baseSha, headSha } : null;
  const matchesHead = Boolean(report?.headSha && report.headSha === studioData?.headManifest?.build?.sha);
  const matchesBase = Boolean(report?.baseSha && report.baseSha === studioData?.baseManifest?.build?.sha);
  const captureMatchesReport = matchesHead && matchesBase;
  const reviewCapturePath = (
    componentId: string | undefined, story: string, theme: UrlState['stageTheme'], side: 'head' | 'base',
  ) => {
    const report = componentId ? studioData?.diffReport?.components[componentId]?.stories?.[story] : undefined;
    const variant = report?.variants?.[theme] ?? report;
    return (side === 'head' ? variant?.headImage : variant?.baseImage) || undefined;
  };
  const reviewCaptureHref = (path: string | undefined) => {
    if (!path) return undefined;
    const headBase = resolveBranchBaseUrl(
      urlState.headBranch,
      urlState.headUrlOverride || urlState.localUrlOverride,
    );
    const baseUrl = new URL(headBase, window.location.href);
    const url = new URL(path, baseUrl);
    if (urlState.headVersion && urlState.headVersion !== 'latest') {
      url.searchParams.set('v', urlState.headVersion);
    }
    return url.toString();
  };
  const reviewCaptureUrl = (story: string, theme: UrlState['stageTheme'], side: 'head' | 'base') =>
    reviewCaptureHref(reviewCapturePath(selectedComponentId, story, theme, side));
  const threadTitles = useMemo(() => Object.fromEntries(
    diffItems.map(item => [item.component.id, item.component.title]),
  ), [diffItems]);
  const threadCaptureUrl = (thread: ReviewThread, side: 'head' | 'base') => captureMatchesReport
    ? reviewCaptureHref(reviewCapturePath(thread.component, thread.story, thread.theme ?? urlState.stageTheme, side))
    : undefined;
  // A deep link from a comment or summary opens that request once the invitation loads.
  const [linkedRequest] = useState(() => getLinkedReviewRequest());
  const linkedOpened = useRef(false);
  useEffect(() => {
    if (linkedOpened.current || !linkedRequest || !invite?.threads?.some(thread => thread.id === linkedRequest)) return;
    linkedOpened.current = true;
    setReviewDialog('linkedRequest');
  }, [linkedRequest, invite]);
  const viewBeforeGraphRef = useRef<StudioView>('compare');
  useEffect(() => {
    if (urlState.view !== 'graph' && urlState.view !== 'impact') {
      viewBeforeGraphRef.current = urlState.view;
    }
  }, [urlState.view]);
  // A graph URL without head= shows the default branch, until a head is picked.
  const [implicitHead, setImplicitHead] = useState(() => !new URLSearchParams(window.location.search).has('head'));

  // Global keyboard shortcuts
  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if (document.querySelector('dialog[open]')) return;
      if (e.key === 'Escape') {
        if (shortcutsOpen) {
          setShortcutsOpen(false);
          return;
        }
        if (inspectorOpen && window.matchMedia('(max-width: 1180px)').matches && urlState.view !== 'graph' && urlState.view !== 'impact') {
          setInspectorOpen(false);
          return;
        }
      }
      if (isInputFocused(e.target)) return;
      if (e.metaKey || e.ctrlKey) return;

      if (e.key === '?') {
        e.preventDefault();
        setShortcutsOpen((prev) => !prev);
        return;
      }

      if (
        urlState.view === 'compare' &&
        ['1', '2', '3', '4', '5', '6'].includes(e.key)
      ) {
        const mode = COMPARE_MODES_ORDER[Number(e.key) - 1];
        if (mode) {
          e.preventDefault();
          setUrlState((prev) => ({ ...prev, mode }));
        }
        return;
      }

      if (
        e.code === 'Space' &&
        urlState.view === 'compare' &&
        urlState.mode === 'blink'
      ) {
        e.preventDefault();
        setBlinkShowHead((prev) => !prev);
        return;
      }

      const lower = e.key.toLowerCase();
      if (e.key === '/') {
        const search = document.getElementById('sidebar-search');
        if (search) {
          e.preventDefault();
          setSidebarOpen(true);
          window.setTimeout(() => search.focus(), 0);
        }
        return;
      }
      if (lower === 'r' && e.shiftKey) {
        e.preventDefault();
        reloadFrames();
        return;
      }
      if (lower === 't') {
        e.preventDefault();
        setUrlState((prev) => ({
          ...prev,
          stageTheme: prev.stageTheme === 'dark' ? 'light' : 'dark',
        }));
      } else if (lower === 'r') {
        if (urlState.view === 'compare' && selectedComponentId) {
          e.preventDefault();
          toggleReviewed(selectedComponentId);
        }
      } else if (lower === 'g') {
        e.preventDefault();
        if (urlState.view === 'graph' || urlState.view === 'impact') {
          const back = viewBeforeGraphRef.current;
          setUrlState((prev) => ({ ...prev, view: back }));
        } else {
          setUrlState((prev) => ({
            ...prev,
            view: 'impact',
            impactSection: 'graph',
          }));
        }
      } else if (lower === 'i') {
        if (urlState.view === 'graph' || urlState.view === 'impact') return;
        e.preventDefault();
        setInspectorOpen((prev) => !prev);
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
    inspectorOpen,
    urlState.view,
    urlState.mode,
    handleCopyShareLink,
    selectRelativeComponent,
    reloadFrames,
    toggleReviewed,
    selectedComponentId,
  ]);

  const branches = studioData?.branchesIndex.branches ?? [
    { slug: urlState.baseBranch, branch: urlState.baseBranch },
  ];

  const isNarrow = () => window.innerWidth < NARROW_BREAKPOINT;
  const defaultBranch = studioData?.branchesIndex.defaultBranch ?? 'main';
  const graphBranch =
    implicitHead && studioData
      ? defaultBranch
      : (studioData?.resolvedHeadBranch ?? urlState.headBranch);
  const graphManifest =
    graphBranch === studioData?.resolvedHeadBranch
      ? (studioData?.headManifest ?? null)
      : graphBranch === studioData?.resolvedBaseBranch
        ? (studioData?.baseManifest ?? null)
        : null;
  const isCompare = urlState.view === 'compare';
  const isImpact = urlState.view === 'impact' || urlState.view === 'graph';
  const headOnlyReason = !studioData?.baseManifest
    ? 'base-unavailable'
    : !studioData.isStandaloneDemo && selectedEntry?.status === 'added'
      ? 'new-component'
      : selectedStep?.change ?? null;
  const comparisonAvailable = !headOnlyReason;

  const handleSelectComponent = (componentId: string, storyId?: string) => {
    setUrlState((prev) => ({
      ...prev,
      componentId,
      storyId: storyId ?? '',
      symbol: undefined,
    }));
    if (isNarrow()) setSidebarOpen(false);
  };

  return (
    <div
      className={[
        'studio-shell',
        sidebarOpen ? 'sidebar-open' : 'sidebar-closed',
        inspectorOpen ? 'inspector-open' : 'inspector-closed',
        `view-${urlState.view}`,
      ].join(' ')}
    >
      <TopBar
        view={urlState.view}
        brandAsHeading={!isImpact}
        studioTheme={studioTheme}
        sidebarOpen={sidebarOpen}
        isStandaloneDemo={studioData?.isStandaloneDemo ?? false}
        teamScope={studioData?.headManifest?.build?.teamScope}
        teamSites={studioData?.headManifest?.build?.teamSites}
        branches={branches}
        baseBranch={urlState.baseBranch}
        headBranch={urlState.headBranch}
        baseVersion={urlState.baseVersion}
        headVersion={urlState.headVersion}
        reviewedCount={reviewedCount}
        totalTargetsCount={diffItems.length}
        prNumber={urlState.prNumber}
        repoSlug={urlState.repoSlug}
        prUrl={prUrl}
        onToggleSidebar={() => setSidebarOpen((prev) => !prev)}
        onChangeView={(view) =>
          setUrlState((prev) => ({
            ...prev,
            view,
          }))
        }
        onChangeBaseBranch={(slug) =>
          setUrlState((prev) => ({
            ...prev,
            baseBranch: slug,
            baseVersion:
              branches.find((b) => b.slug === slug)?.shortSha ?? 'latest',
          }))
        }
        onChangeHeadBranch={(slug) => {
          setImplicitHead(false);
          setUrlState((prev) => ({
            ...prev,
            headBranch: slug,
            headVersion:
              branches.find((b) => b.slug === slug)?.shortSha ?? 'latest',
          }));
        }}
        onSwapBranches={() => {
          setImplicitHead(false);
          setUrlState((prev) => ({
            ...prev,
            baseBranch: prev.headBranch,
            headBranch: prev.baseBranch,
            baseVersion: prev.headVersion,
            headVersion: prev.baseVersion,
            baseUrlOverride: prev.headUrlOverride,
            headUrlOverride: prev.baseUrlOverride,
          }));
        }}
        onCopyShareLink={handleCopyShareLink}
        onReloadFrames={reloadFrames}
        onToggleStudioTheme={() =>
          setStudioTheme((prev) => (prev === 'dark' ? 'light' : 'dark'))
        }
        onOpenShortcuts={() => setShortcutsOpen(true)}
        onOpenGuide={() => setGuideOpen(true)}
      />

      <div className="workspace-body">
        {isImpact ? (
          <>
            <Suspense
              fallback={
                <div className="graph-loading">{t('Loading…')}</div>
              }
            >
              <ImpactCenterView
                section={urlState.view === 'graph' ? 'graph' : urlState.impactSection}
                selectedPrNumber={urlState.impactPr}
                cutFrom={urlState.cutFrom}
                cutTo={urlState.cutTo}
                isStandaloneDemo={studioData?.isStandaloneDemo ?? false}
                graphBranch={graphBranch}
                graphVersion={urlState.headVersion}
                graphUrlOverride={
                  urlState.headUrlOverride || urlState.localUrlOverride
                }
                graphManifest={graphManifest}
                graphReview={
                  graphBranch === studioData?.resolvedHeadBranch
                    ? (studioData?.review ?? null)
                    : null
                }
                focusComponentId={urlState.componentId}
                focusSymbol={urlState.symbol ?? ''}
                onChangeSection={(nextSection) =>
                  setUrlState((prev) => ({
                    ...prev,
                    view: 'impact',
                    impactSection: nextSection,
                  }))
                }
                onSelectPr={(prNum) =>
                  setUrlState((prev) => ({
                    ...prev,
                    view: 'impact',
                    impactSection: 'prs',
                    impactPr: prNum,
                  }))
                }
                onChangeCuts={(fromId, toId) =>
                  setUrlState((prev) => ({
                    ...prev,
                    view: 'impact',
                    impactSection: 'cuts',
                    cutFrom: fromId,
                    cutTo: toId,
                  }))
                }
                onFocusGraph={(componentId, symbol) =>
                  setUrlState((prev) => ({
                    ...prev,
                    componentId: componentId ?? '',
                    storyId:
                      componentId && componentId === prev.componentId
                        ? prev.storyId
                        : '',
                    symbol: symbol || undefined,
                  }))
                }
                onOpenCompareFromPr={(pr, componentId) => {
                  setImplicitHead(false);
                  setUrlState((prev) => ({
                    ...prev,
                    view: 'compare',
                    impactSection: 'prs',
                    impactPr: pr.number,
                    baseVersion: pr.baseSha || 'latest',
                    headVersion: pr.sha || 'latest',
                    headUrlOverride: undefined,
                    baseUrlOverride: undefined,
                    localUrlOverride: undefined,
                    baseBranch: pr.baseBranch || prev.baseBranch,
                    headBranch: pr.branchSlug || prev.headBranch,
                    componentId: componentId ?? '',
                    storyId: '',
                    prNumber: Number(pr.number) || undefined,
                    prUrl: pr.prUrl || undefined,
                  }));
                }}
                onOpenComponentFromGraph={(componentId, view) => {
                  if (!diffItems.some(item => item.component.id === componentId)) {
                    showToast('This component has no changes in this comparison.');
                    return;
                  }
                  setUrlState((prev) => ({
                    ...prev,
                    view,
                    componentId,
                    storyId: '',
                    symbol: undefined,
                  }));
                }}
                onNotify={showToast}
              />
            </Suspense>
          </>
        ) : !selectedEntry ? (
          <main className="graph-loading" role="status">
            {!studioData ? t('Loading…')
              : !studioData.headManifest || !studioData.baseManifest ? t('Both builds are required to compare changes.')
              : studioData.diffReport?.captureIssues?.length ? t('No confirmed changes. Some captures failed.')
              : !studioData.diffReport ? t('No changes detected in the manifests. Visual report unavailable.')
              : t('No changes found in this comparison.')}
          </main>
        ) : (
          <>
            <ComponentSidebar
              open={sidebarOpen}
              items={diffItems}
              selectedComponentId={selectedComponent?.id ?? ''}
              selectedStoryId={selectedStoryId}
              stageTheme={urlState.stageTheme}
              reviewedIds={reviewedIds}
              requested={requested}
              pending={pending}
              review={studioData?.review ?? null}
              titles={componentTitles}
              onSelectComponent={handleSelectComponent}
              onShowRequests={(id) => {
                if (id !== selectedComponent?.id) handleSelectComponent(id);
                setReviewDialog('componentRequests');
              }}
              onToggleReviewed={toggleReviewed}
            />
            {sidebarOpen && (
              <div
                className="drawer-backdrop sidebar-backdrop"
                aria-hidden="true"
                onClick={() => setSidebarOpen(false)}
              />
            )}

            <main className="stage-column">
              <CompareToolbar
                view={urlState.view}
                comparisonAvailable={comparisonAvailable}
                urlState={urlState}
                availableBrands={availableBrands}
                effectiveZoom={effectiveZoom}
                inspectorOpen={inspectorOpen}
                onToggleInspector={() => setInspectorOpen((prev) => !prev)}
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
                onChangeBrand={(brand) =>
                  setUrlState((prev) => ({
                    ...prev,
                    brand:
                      availableBrands[0]?.id === brand ? undefined : brand,
                  }))
                }
                onChangeTextScale={(textScale) =>
                  setUrlState((prev) => ({ ...prev, textScale }))
                }
                onChangeBackground={(background) =>
                  setUrlState((prev) => ({ ...prev, background }))
                }
                onChangeZoom={(zoom) => setUrlState((prev) => ({ ...prev, zoom }))}
              />

              {flow && (
                <FlowStepSelector
                  flow={flow}
                  storyId={selectedStoryId}
                  onSelect={(storyId) => setUrlState(prev => ({ ...prev, storyId }))}
                />
              )}
              <div className="stage-with-knobs">
                  <CompareStage
                    component={selectedComponent}
                    storyId={selectedStoryId}
                    urlState={urlState}
                    diffReport={studioData?.diffReport ?? null}
                    reloadKey={reloadKey}
                    isStandaloneDemo={studioData?.isStandaloneDemo ?? false}
                    restrictTopNavigation={Boolean(reviewInviteToken)}
                    headOnlyReason={headOnlyReason}
                    inspectorOpen={inspectorOpen}
                    blinkShowHead={blinkShowHead}
                    knobValues={activeKnobValues}
                    onKnobsDiscovered={handleKnobsDiscovered}
                    onBaseKnobsDiscovered={handleBaseKnobsDiscovered}
                    onBrandsDiscovered={handleBrandsDiscovered}
                    onInvalidKnobs={handleInvalidKnobs}
                    onToggleBlink={() => setBlinkShowHead((prev) => !prev)}
                    onEffectiveZoomChange={handleEffectiveZoomChange}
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
              </div>

              {isCompare && studioData?.baseManifest && (
                <ReviewBar
                  hasInvite={Boolean(reviewInviteToken)}
                  inviteControl={<ReviewInviteControl
                    key={JSON.stringify([reviewStorageKey, selectedComponentId, selectedStoryId, typeof reviewDialog === 'object' ? reviewDialog : null])}
                    dialog={reviewDialog}
                    setDialog={setReviewDialog}
                    token={reviewInviteToken}
                    directReview={directReview}
                    invite={invite}
                    setInvite={setInvite}
                    loadError={loadError}
                    contextError={contextError}
                    progress={progress}
                    urlState={urlState}
                    component={selectedComponent}
                    storyId={selectedStoryId}
                    captureUrl={reviewCaptureUrl}
                    capturePath={(story, theme, side) => reviewCapturePath(selectedComponentId, story, theme, side)}
                    threadCapture={threadCaptureUrl}
                    titles={threadTitles}
                    linkedRequest={linkedRequest}
                    captureMatchesReport={reviewInviteToken ? { head: captureMatchesReport, base: captureMatchesReport } : { head: matchesHead, base: matchesBase }}
                    onNotify={showToast}
                  />}
                  onShowRequests={() => setReviewDialog('componentRequests')}
                  requested={requested.has(selectedComponent?.id ?? '')}
                  pending={pending.has(selectedComponent?.id ?? '')}
                  entry={selectedEntry}
                  isReviewed={
                    selectedComponent ? reviewedIds.has(selectedComponent.id) : false
                  }
                  reviewedCount={reviewedCount}
                  totalTargetsCount={diffItems.length}
                  onToggleReviewed={() => {
                    if (selectedComponent) toggleReviewed(selectedComponent.id);
                  }}
                  onApprove={handleApprove}
                />
              )}
            </main>

            {inspectorOpen && (
          <>
            <div
              className="drawer-backdrop inspector-backdrop"
              aria-hidden="true"
              onClick={() => setInspectorOpen(false)}
            />
            <Inspector
              mode={urlState.mode}
              view={urlState.view}
              comparisonAvailable={comparisonAvailable}
              tab={inspectorTab}
              entry={selectedEntry}
              storyId={selectedStoryId}
              stageTheme={urlState.stageTheme}
              diffReport={studioData?.diffReport ?? null}
              knobs={discoveredKnobs}
              baseKnobIds={baseKnobIds}
              knobValues={activeKnobValues}
              review={studioData?.review ?? null}
              onRequestReading={isCompare && (directReview || (invite?.allowComments && invite.role !== 'developer')) && !contextError && headOnlyReason !== 'removed-step'
                ? setReviewDialog : undefined}
              fuzz={studioData?.fuzz ?? null}
              a11yHead={(headOnlyReason === 'removed-step' ? studioData?.a11yBase : studioData?.a11yHead) ?? null}
              a11yBase={comparisonAvailable ? studioData?.a11yBase ?? null : null}
              titles={componentTitles}
              onSelectComponent={handleSelectComponent}
              onChangeTab={setInspectorTab}
              onSelectStory={(storyId) =>
                setUrlState((prev) => ({ ...prev, storyId }))
              }
              onKnobChange={handleKnobChange}
              onKnobsReset={handleKnobsReset}
              onClose={() => setInspectorOpen(false)}
            />
          </>
        )}
          </>
        )}
      </div>

      <KeyboardShortcutsModal
        open={shortcutsOpen}
        onClose={() => setShortcutsOpen(false)}
      />

      {guideOpen && (
        <ProductGuideModal
          toast={toast}
          onClose={() => setGuideOpen(false)}
          onNavigate={view => {
            setGuideOpen(false);
            setUrlState(prev => ({ ...prev, view }));
          }}
          onCopyText={copyText}
        />
      )}

      {!guideOpen && toast && (
        <div className="toast" role="status" aria-live="polite">
          <Check size={14} color="var(--accent-success)" />
          <span>{toast}</span>
        </div>
      )}
    </div>
  );
};

export default App;
