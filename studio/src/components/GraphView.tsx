import React, { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { SlidersHorizontal, Minus, Plus, Maximize2, Search, ChevronDown, ChevronRight, Component, Palette, FileCode, Route, Smartphone, Braces, BookOpen, SwatchBook, ArrowUpRight, Network, Waypoints } from 'lucide-react';

import '../styles/graph.css';
import { useT, type TFn } from '../lib/i18n';
import {
  ARROW_SIZE,
  blastRadius,
  DEFAULT_VISIBLE_KINDS,
  graphHealth,
  indexGraph,
  layoutGraph,
  layoutImpact,
  prOverlay,
  resolveFocus,
  searchNodes,
  type GraphIndex,
  type PrStatus,
  type Reach,
} from '../lib/graphLayout';
import { VISUAL_LABEL } from '../lib/impactView';
import { fetchGraph, fetchImpact } from '../lib/graphLoader';
import type {
  GraphNode,
  ManifestComponent,
  MorphixGraph,
  MorphixImpact,
  MorphixManifest,
  MorphixReview,
} from '../types/morphix';

/**
 * Contract between the Graph page (task S-A) and App.tsx (task S-B).
 * App lazy-loads this module (`React.lazy(() => import('./components/GraphView'))`),
 * so it must keep a default export.
 */
export interface GraphViewProps {
  demoGraph?: MorphixGraph;
  /** Preview whose `morphix-graph/graph.json` is shown: the head branch slug. */
  branchSlug: string;
  /** `vhead` of the URL (`latest` or a short sha). */
  version: string;
  /** `headUrl` / `localUrl` override, same as the manifest of the head. */
  urlOverride?: string;
  /** Manifest of the same preview: component titles and story counts. */
  manifest: MorphixManifest | null;
  /** `morphix-review.json` of the same preview; fallback for the PR overlay. */
  review: MorphixReview | null;
  /** `?component=` focus (manifest id). */
  focusComponentId: string;
  /** `?symbol=` focus (node id or symbol name); wins over the component. */
  focusSymbol: string;
  /** Selection changed in the page; `{ componentId: '', symbol: '' }` clears it. */
  onFocusChange: (focus: { componentId: string; symbol: string }) => void;
  /** "Open in Review": leave the graph for that component. */
  onOpenComponent: (componentId: string, view: 'compare') => void;
}

export type GraphPanelProps = {
  graph: MorphixGraph | null;
  impact: MorphixImpact | null;
  loading: boolean;
} & Omit<GraphViewProps, 'demoGraph' | 'branchSlug' | 'version' | 'urlOverride'>;

const MIN_ZOOM = 0.1;
const MAX_ZOOM = 3;
const FIT_MIN_ZOOM = 0.78;
const LIST_LIMIT = 200;
const NAME_LIMIT = 18;
const KINDS = ['token', 'theme', 'widget', 'symbol', 'story', 'file'] as const;
const DEPTHS: Array<number | null> = [1, 2, 3, null];
const PR_STATUSES: PrStatus[] = ['changed', 'dependent', 'global', 'uncertain'];

interface View {
  tx: number;
  ty: number;
  k: number;
}

const clampZoom = (k: number) => Math.min(MAX_ZOOM, Math.max(MIN_ZOOM, k));
const truncate = (text: string) =>
  text.length > NAME_LIMIT ? `${text.slice(0, NAME_LIMIT - 1)}…` : text;

function kindLabel(t: TFn, kind: string): string {
  switch (kind) {
    case 'token':
      return t('Token');
    case 'theme':
      return t('Theme');
    case 'widget':
      return t('Widget');
    case 'symbol':
      return t('Symbol');
    case 'story':
      return t('Story');
    case 'file':
      return t('File');
    case 'consumer':
      return t('Consumer');
    default:
      return kind;
  }
}

function productType(node: GraphNode, component?: ManifestComponent) {
  const candidates = [component?.kind, component?.category, node.componentKind]
    .map((v) => (v ?? '').trim().toLowerCase())
    .filter(Boolean);
  if (candidates.some((type) => /^(flows?|fluxos?)$/.test(type))) return 'Flow';
  if (candidates.some((type) => /^(pages?|screens?|telas?|páginas?)$/.test(type))) return 'Screen';
  return 'Component';
}

const icons = { Component, Screen: Smartphone, Flow: Route, theme: Palette, token: SwatchBook,
  story: BookOpen, file: FileCode, symbol: Braces };

function statusLabel(t: TFn, status: PrStatus): string {
  switch (status) {
    case 'changed':
      return t('Changed node');
    case 'dependent':
      return t('Dependent');
    case 'global':
      return t('Global change');
    default:
      return t('Uncertain');
  }
}

const plural = (t: TFn, n: number, one: string, other: string) => t(n === 1 ? one : other, { n });

/** Text with `{name}` placeholders replaced by elements. */
function withElements(
  t: TFn,
  text: string,
  elements: Record<string, React.ReactNode>,
): React.ReactNode[] {
  const marked = Object.fromEntries(Object.keys(elements).map((k) => [k, `\u0001${k}\u0001`]));
  return t(text, marked)
    .split('\u0001')
    .map((part, i) => (
      <React.Fragment key={i}>{part in elements ? elements[part] : part}</React.Fragment>
    ));
}

const GraphView: React.FC<GraphViewProps> = ({ branchSlug, version, urlOverride, demoGraph, ...panel }) => {
  const key = `${branchSlug}\u0000${version}\u0000${urlOverride ?? ''}`;
  const [data, setData] = useState<{
    key: string;
    graph: MorphixGraph | null;
    impact: MorphixImpact | null;
  }>();
  useEffect(() => {
    let active = true;
    void Promise.all([
      fetchGraph(branchSlug, version, urlOverride),
      fetchImpact(branchSlug, version, urlOverride),
    ]).then(([graph, impact]) => {
      if (active) setData({ key, graph, impact });
    });
    return () => {
      active = false;
    };
  }, [key, branchSlug, version, urlOverride]);
  const ready = data?.key === key ? data : undefined;
  return (
    <GraphPanel
      graph={ready?.graph ?? demoGraph ?? null}
      impact={ready?.graph ? ready.impact : null}
      loading={ready === undefined}
      {...panel}
      review={ready?.graph ? panel.review : null}
    />
  );
};

export const GraphPanel: React.FC<GraphPanelProps> = ({
  graph,
  impact,
  loading,
  manifest,
  review,
  focusComponentId,
  focusSymbol,
  onFocusChange,
  onOpenComponent,
}) => {
  const t = useT();
  const index = useMemo(() => (graph ? indexGraph(graph) : null), [graph]);

  const [kinds, setKinds] = useState<Set<string>>(() => new Set(DEFAULT_VISIBLE_KINDS));
  const [maxDepth, setMaxDepth] = useState<number | null>(null);
  const [throughGlobals, setThroughGlobals] = useState(false);
  const [showPr, setShowPr] = useState(true);
  const [legendOpen, setLegendOpen] = useState(false);
  const [full, setFull] = useState(false);
  const [expanded, setExpanded] = useState(false);
  const [hover, setHover] = useState<string | null>(null);
  const catalog = useMemo(() => new Map(manifest?.components.map(c => [c.id, c])), [manifest]);
  const [query, setQuery] = useState('');
  const [active, setActive] = useState(0);
  const [size, setSize] = useState({ w: 0, h: 0 });


  const overlay = useMemo(() => (index ? prOverlay(index, impact, review) : null), [index, impact, review]);
  const health = useMemo(() => (index ? graphHealth(index) : null), [index]);
  const symbolMissing = useMemo(
    () => !!index && focusSymbol.trim() !== '' && resolveFocus(index, { symbol: focusSymbol }) === null,
    [index, focusSymbol],
  );
  const selectedId = useMemo(
    () =>
      index && !symbolMissing
        ? resolveFocus(index, { symbol: focusSymbol, componentId: focusComponentId })
        : null,
    [index, symbolMissing, focusSymbol, focusComponentId],
  );
  const radius = useMemo(
    () =>
      index && selectedId
        ? blastRadius(index, selectedId, { maxDepth: full ? maxDepth ?? undefined : undefined, throughGlobals })
        : null,
    [index, selectedId, maxDepth, throughGlobals, full],
  );
  const focused = !full && !!radius;
  const focusRadius = focused ? radius : null;
  const layout = useMemo(() => {
    if (!index) return null;
    return focusRadius ? layoutImpact(index, focusRadius, expanded) : layoutGraph(index, { kinds });
  }, [index, kinds, focusRadius, expanded]);
  const hasIndirect = focused && [...radius.dependencies.values()].some(r => r.depth > 1);
  const results = useMemo(() => (index ? searchNodes(index, query, 8) : []), [index, query]);

  const onFocusRef = useRef(onFocusChange);
  useEffect(() => {
    onFocusRef.current = onFocusChange;
  }, [onFocusChange]);
  const select = useCallback(
    (node: GraphNode) => {
      setHover(null);
      setExpanded(false);
      const symbol =
        index && resolveFocus(index, { symbol: node.name }) === node.id ? node.name : node.id;
      onFocusRef.current({ componentId: node.component ?? '', symbol });
    },
    [index],
  );
  const clear = useCallback(() => onFocusRef.current({ componentId: '', symbol: '' }), []);
  // A `symbol=` deep link carries no `component=`: sync it so the sidebar highlights the component.
  useEffect(() => {
    const node = selectedId ? index?.nodes.get(selectedId) : undefined;
    if (node && (node.component ?? '') !== focusComponentId) {
      onFocusRef.current({ componentId: node.component ?? '', symbol: focusSymbol });
    }
  }, [index, selectedId, focusComponentId, focusSymbol]);

  // Pan / zoom ------------------------------------------------------------
  const canvasRef = useRef<HTMLDivElement>(null);
  const svgRef = useRef<SVGSVGElement>(null);
  const fit = useCallback((all = false): View => {
    if (!layout || !layout.width || !size.w || !size.h) return { k: 1, tx: 0, ty: 0 };
    const k = Math.max(all ? MIN_ZOOM : FIT_MIN_ZOOM,
      Math.min(focused ? 1.18 : 1, size.w / layout.width, (size.h - 60) / layout.height));
    const target = !all && selectedId ? layout.byId.get(selectedId) : null;
    const tx = size.w < layout.width * k && !focused
      ? target ? size.w / 2 - (target.x + target.width / 2) * k : 0
      : (size.w - layout.width * k) / 2;
    const ty = size.h < layout.height * k && target
      ? size.h / 2 - (target.y + target.height / 2) * k : (size.h - layout.height * k) / 2;
    return { k, tx, ty };
  }, [layout, focused, size, selectedId]);

  useEffect(() => {
    const el = canvasRef.current;
    if (!el || typeof ResizeObserver === 'undefined') return undefined;
    const observer = new ResizeObserver(([entry]) => {
      setSize({ w: entry.contentRect.width, h: entry.contentRect.height });
    });
    observer.observe(el);
    return () => observer.disconnect();
  }, [graph, loading]);

  // A new selection or canvas size starts with its own framing.
  const [manual, setManual] = useState<{ frame: typeof fit; view: View }>();
  const view = manual?.frame === fit ? manual.view : fit();
  const setView = useCallback((update: (v: View) => View) => {
    setManual(prev => ({ frame: fit, view: update(prev?.frame === fit ? prev.view : fit()) }));
  }, [fit]);

  const zoomAt = useCallback((factor: number, cx: number, cy: number) => {
    setView((v) => {
      const k = clampZoom(v.k * factor);
      return { k, tx: cx - ((cx - v.tx) * k) / v.k, ty: cy - ((cy - v.ty) * k) / v.k };
    });
  }, [setView]);

  const hasCanvas = !!layout && layout.nodes.length > 0;
  useEffect(() => {
    const svg = svgRef.current;
    if (!svg) return undefined;
    const onWheel = (e: WheelEvent) => {
      e.preventDefault();
      const rect = svg.getBoundingClientRect();
      zoomAt(Math.exp(-e.deltaY * 0.0015), e.clientX - rect.left, e.clientY - rect.top);
    };
    svg.addEventListener('wheel', onWheel, { passive: false });
    return () => svg.removeEventListener('wheel', onWheel);
  }, [hasCanvas, zoomAt]);

  const drag = useRef<{ x: number; y: number; tx: number; ty: number; moved: boolean } | null>(null);
  const onPointerDown = (e: React.PointerEvent<SVGSVGElement>) => {
    if (e.button !== 0 || (e.target as Element).closest('[data-node-id]')) return;
    e.currentTarget.setPointerCapture(e.pointerId);
    drag.current = { x: e.clientX, y: e.clientY, tx: view.tx, ty: view.ty, moved: false };
  };
  const onPointerMove = (e: React.PointerEvent<SVGSVGElement>) => {
    const d = drag.current;
    if (!d) return;
    const dx = e.clientX - d.x;
    const dy = e.clientY - d.y;
    if (!d.moved && Math.hypot(dx, dy) < 4) return;
    d.moved = true;
    setView((v) => ({ ...v, tx: d.tx + dx, ty: d.ty + dy }));
  };
  const onPointerUp = () => {
    const d = drag.current;
    drag.current = null;
    if (d && !d.moved && !focused) clear();
  };

  // Esc clears the selection ---------------------------------------------
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (e.key !== 'Escape') return;
      const el = document.activeElement;
      if (el && ['INPUT', 'TEXTAREA', 'SELECT'].includes(el.tagName)) return;
      if (document.querySelector('[role="dialog"]')) return;
      clear();
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [clear]);

  // Nodes and edges: independent of the pan/zoom state --------------------
  const prOn = showPr && overlay !== null && overlay.source !== 'none';
  const drawing = useMemo(() => {
    if (!layout || !overlay) return null;
    const edges = layout.edges.map((e) => {
      const highlighted = hover
        ? e.edge.from === hover || e.edge.to === hover
        : focused || radius?.edges.has(e.index);
      const muted = (hover || radius) && !highlighted;
      return (
        <path
          key={e.index + '-' + e.edge.from + '-' + e.edge.to}
          d={e.path}
          className={[
            'graph-edge',
            e.edge.uncertain ? 'uncertain' : '',
            e.back ? 'back' : '',
            highlighted ? 'highlighted' : '',
            muted ? 'dimmed' : '',
            hover && highlighted ? 'hot' : '',
          ]
            .filter(Boolean)
            .join(' ')}
        />
      );
    });
    const nodes = layout.nodes.map((ln) => {
      const { node } = ln;
      const dependent = radius?.dependents.get(node.id);
      const dependency = radius?.dependencies.get(node.id);
      const reach: Reach | undefined = dependent ?? dependency;
      const pr = prOn ? overlay.status.get(node.id) : undefined;
      const isSelected = node.id === selectedId;
      const component = node.component ? catalog.get(node.component) : undefined;
      const type = node.kind === 'widget' ? productType(node, component) : node.kind;
      const Icon = Object.hasOwn(icons, type) ? icons[type as keyof typeof icons] : Component;
      const label = node.kind === 'widget' ? t(type) : node.kind === 'story' ? t('Example') : kindLabel(t, node.kind);
      const visibleName = truncate(node.name);
      const depthLabel = focused && reach && reach.depth > 1 ? `${label} · ${t('Indirect')}` : label;
      const nodeLabel = `${visibleName}, ${depthLabel}`;
      const canCompare = !!component && node.kind === 'widget';
      const activate = () => {
        if (focused && canCompare) onOpenComponent(component.id, 'compare');
        else select(node);
      };
      const classes = [
        'graph-node',
        `kind-${node.kind}`,
        isSelected ? 'selected' : '',
        dependent ? 'dependent' : '',
        dependency ? 'dependency' : '',
        radius && !isSelected && !reach ? 'dimmed' : '',
        reach?.uncertain ? 'uncertain' : '',
        node.global ? 'global' : '',
        ln.inCycle ? 'in-cycle' : '',
        pr ? `pr-${pr}` : '',
      ];
      return (
        <g key={ln.layer + '-' + node.id} role="none">
          <title>{focused && canCompare ? t('Compare {name}', { name: node.name }) : node.name + (node.file ? ` (${node.file})` : '')}</title>
          <g
            className={classes.filter(Boolean).join(' ')}
            data-node-id={node.id}
            role="button"
            tabIndex={0}
            aria-pressed={focused && canCompare ? undefined : isSelected}
            aria-label={focused && canCompare ? t('Compare {name}', { name: nodeLabel }) : nodeLabel}
            aria-description={visibleName !== node.name ? node.name : undefined}
            onMouseEnter={() => setHover(node.id)}
            onMouseLeave={() => setHover(null)}
            onFocus={() => setHover(node.id)}
            onBlur={() => setHover(null)}
            transform={`translate(${ln.x},${ln.y})`}
            onClick={activate}
            onKeyDown={(e) => {
              if (e.key === 'Enter' || e.key === ' ') {
                e.preventDefault();
                activate();
              }
            }}
          >
            <rect className="graph-node-surface" width={ln.width} height={ln.height} rx={6} />
            <rect className="graph-node-box" width={ln.width} height={ln.height} rx={6} />
            <rect className="graph-node-band" x={8} y={12} width={28} height={28} rx={5} />
            <Icon x={14} y={18} size={16} aria-hidden="true" />
            <text className="graph-node-label" x={43} y={17}>
              {visibleName}
            </text>{' '}
            <text className="graph-node-depth" x={43} y={35}>
              {depthLabel}
            </text>
            {focused && canCompare && <ArrowUpRight x={ln.width - 24} y={10} size={14} aria-hidden="true" />}
          </g>
        </g>
      );
    });
    return { edges, nodes };
  }, [layout, overlay, radius, selectedId, prOn, select, t, hover, catalog, focused, onOpenComponent]);

  const chooseResult = (node: GraphNode) => {
    if (!kinds.has(node.kind)) setKinds(new Set([...kinds, node.kind]));
    if (selectedId === node.id) setManual(undefined);
    setQuery('');
    setActive(0);
    select(node);
  };
  const onSearchKey = (e: React.KeyboardEvent<HTMLInputElement>) => {
    if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
      e.preventDefault();
      if (results.length === 0) return;
      const step = e.key === 'ArrowDown' ? 1 : -1;
      setActive((a) => (a + step + results.length) % results.length);
    } else if (e.key === 'Enter') {
      const hit = results[Math.min(active, results.length - 1)];
      if (hit) chooseResult(hit.node);
    } else if (e.key === 'Escape') {
      setQuery('');
      setActive(0);
    }
  };

  const toggleKind = (kind: string) => {
    const next = new Set(kinds);
    if (next.has(kind)) next.delete(kind);
    else next.add(kind);
    setKinds(next);
  };

  if (loading) {
    return (
      <div className="graph-view">
        <div className="graph-empty" role="status">
          {t('Loading graph…')}
        </div>
      </div>
    );
  }
  if (!graph || !index || !layout || !overlay || !health || !drawing) {
    return (
      <div className="graph-view">
        <div className="graph-empty">
          <h2>{t('No graph for this preview')}</h2>
          <p>
            {withElements(
              t,
              'This preview has no {file}. Turn on {flag} in morphix.yaml and push again.',
              {
                file: <code>morphix-graph/graph.json</code>,
                flag: <code>graph.enabled</code>,
              },
            )}
          </p>
        </div>
      </div>
    );
  }

  const centerOfCanvas = () => [size.w / 2, size.h / 2] as const;
  const components = manifest?.components ?? [];

  return (
    <div className="graph-view">
      <div className="graph-toolbar">
        <div className="graph-group graph-modes">
          <button type="button" className="graph-chip" aria-pressed={focused} disabled={!radius}
            title={!radius ? t('Select a component to see its impact') : undefined}
            onClick={() => setFull(false)}><Waypoints size={15} />{t('Impact')}</button>
          <button type="button" className="graph-chip" aria-pressed={!focused}
            onClick={() => setFull(true)}><Network size={15} />{t('Full graph')}</button>
        </div>
        <div className="graph-search">
          <Search size={14} aria-hidden="true" />
          <input
            type="search"
            role="combobox"
            aria-expanded={results.length > 0}
            aria-controls="graph-search-results"
            aria-activedescendant={results.length > 0 ? `graph-search-option-${Math.min(active, results.length - 1)}` : undefined}
            aria-label={t('Search the graph')}
            placeholder={t('Search the graph')}
            value={query}
            onChange={(e) => {
              setQuery(e.target.value);
              setActive(0);
            }}
            onKeyDown={onSearchKey}
          />
          {results.length > 0 && (
            <ul className="graph-search-results" id="graph-search-results" role="listbox">
              {results.map((hit, i) => (
                <li key={hit.id} id={`graph-search-option-${i}`} role="option" aria-selected={i === active}>
                  <button
                    type="button"
                    className={i === active ? 'active' : ''}
                    onMouseDown={(e) => {
                      e.preventDefault();
                      chooseResult(hit.node);
                    }}
                  >
                    <span className={`graph-dot kind-${hit.node.kind}`} aria-hidden="true" />
                    <span className="graph-search-name">{hit.node.name}</span>
                    <span className="graph-muted">{kindLabel(t, hit.node.kind)}</span>
                  </button>
                </li>
              ))}
            </ul>
          )}
        </div>
        {focused && hasIndirect && (
          <button type="button" className="graph-chip" aria-pressed={expanded} onClick={() => setExpanded(!expanded)}>
            {expanded ? t('Hide indirect dependencies') : t('Show indirect dependencies')}
          </button>
        )}
        {!focused && <>
        <details className="graph-filters" onKeyDown={event => {
          if (event.key === 'Escape') {
            event.currentTarget.open = false;
            event.currentTarget.querySelector('summary')?.focus();
          }
        }}>
          <summary className="graph-chip"><SlidersHorizontal size={14} />{t('Filters')}<ChevronDown size={13} /></summary>
          <div className="graph-filter-options">
            <span className="graph-muted">{t('Node types')}</span>
            <div className="graph-group" role="group" aria-label={t('Node types')}>
              {KINDS.map((kind) => (
                <button
                  key={kind}
                  type="button"
                  className="graph-chip"
                  aria-pressed={kinds.has(kind)}
                  onClick={() => toggleKind(kind)}
                >
                  <span className={`graph-dot kind-${kind}`} aria-hidden="true" />
                  {kindLabel(t, kind)}
                </button>
              ))}
            </div>
            <div className="graph-group" role="group" aria-label={t('Depth')}>
              <span className="graph-muted">{t('Depth')}</span>
              {DEPTHS.map((depth) => (
                <button
                  key={depth ?? 'all'}
                  type="button"
                  className="graph-chip"
                  aria-pressed={maxDepth === depth}
                  onClick={() => setMaxDepth(depth)}
                >
                  {depth ?? t('All')}
                </button>
              ))}
            </div>
            <button
              type="button"
              className="graph-chip"
              aria-pressed={throughGlobals}
              onClick={() => setThroughGlobals(!throughGlobals)}
            >
              {t('Through theme')}
            </button>
          </div>
        </details>
        {overlay.source !== 'none' && (
          <button
            type="button"
            className="graph-chip"
            aria-pressed={showPr}
            onClick={() => setShowPr(!showPr)}
          >
            {t('PR impact')}
          </button>
        )}
        </>}
        <div className="graph-group graph-zoom">
          <button
            type="button"
            className="graph-chip"
            aria-label={t('Zoom out')}
            onClick={() => zoomAt(1 / 1.25, ...centerOfCanvas())}
          >
            <Minus size={14} aria-hidden="true" />
          </button>
          <button
            type="button"
            className="graph-chip"
            aria-label={t('Zoom in')}
            onClick={() => zoomAt(1.25, ...centerOfCanvas())}
          >
            <Plus size={14} aria-hidden="true" />
          </button>
          <span className="graph-muted">{Math.round(view.k * 100)}%</span>
          <button type="button" className="graph-chip" onClick={() => setView(() => fit(true))}>
            <Maximize2 size={14} aria-hidden="true" />
            {t('Fit')}
          </button>
        </div>
      </div>

      <div className={focused ? 'graph-main graph-focused' : 'graph-main'}>
        <div className="graph-canvas" ref={canvasRef}>
          {layout.nodes.length === 0 ? (
            <div className="graph-empty">
              <h2>{index.nodes.size === 0 ? t('The graph is empty') : t('No node types selected')}</h2>
            </div>
          ) : (
            <svg
              ref={svgRef}
              // Move the SVG viewport so zoom and pan repaint the entire visible area.
              viewBox={size.w && size.h
                ? `${-view.tx / view.k} ${-view.ty / view.k} ${size.w / view.k} ${size.h / view.k}`
                : undefined}
              role="group"
              aria-label={t('Dependency graph')}
              onPointerDown={onPointerDown}
              onPointerMove={onPointerMove}
              onPointerUp={onPointerUp}
              onPointerCancel={() => {
                drag.current = null;
              }}
            >
              <defs>
                {['default', 'focused', 'active'].map(tone => (
                  <marker
                    key={tone}
                    id={`graph-arrow-${tone}`}
                    viewBox="0 0 8 8"
                    refX="0"
                    refY="4"
                    markerWidth={ARROW_SIZE}
                    markerHeight={ARROW_SIZE}
                    markerUnits="userSpaceOnUse"
                    orient="auto"
                  >
                    <path className={`graph-arrow-${tone}`} d="M0,0 L8,4 L0,8 z" />
                  </marker>
                ))}
              </defs>
              <g>
                {focused && ['Dependencies', 'Selection', 'Affected'].map((title, i) => {
                  const col = layout.nodes.filter(n => n.layer === i);
                  if (!col.length) return null;
                  return <text key={title} className="graph-column" x={col[0].x + col[0].width / 2}
                    y={Math.min(...col.map(n => n.y)) - 16}>{t(title)}</text>;
                })}
                {drawing.edges}
                {drawing.nodes}
              </g>
            </svg>
          )}
          {symbolMissing && (
            <div className="graph-warning" role="status">
              {t('“{name}” is not in this graph', { name: focusSymbol })}
            </div>
          )}
          {!focused && <GraphLegend t={t} open={legendOpen} onToggle={() => setLegendOpen(!legendOpen)} showPr={prOn} />}
        </div>

        <aside key={selectedId} className="graph-side" aria-label={t('Graph details')}>
          {selectedId && radius ? (
            <GraphSelection
              t={t}
              index={index}
              focused={focused}
              nodeId={selectedId}
              radius={radius}
              overlay={overlay}
              components={components}
              throughGlobals={throughGlobals}
              onThroughGlobals={() => setThroughGlobals(true)}
              onSelect={chooseResult}
              onOpenComponent={onOpenComponent}
            />
          ) : (
            <GraphOverview
              t={t}
              index={index}
              graph={graph}
              health={health}
              overlay={overlay}
              prOn={prOn}
              components={components}
              onSelect={chooseResult}
            />
          )}
          <DeprecatedUsagePanel t={t} graph={graph} index={index} onSelect={chooseResult} />
        </aside>
      </div>
    </div>
  );
};

const DeprecatedUsagePanel: React.FC<{
  t: TFn;
  graph: MorphixGraph;
  index: GraphIndex;
  onSelect: (node: GraphNode) => void;
}> = ({ t, graph, index, onSelect }) => {
  const [filter, setFilter] = useState('');
  const usages = graph.deprecatedUsages ?? [];
  const analyzed = graph.analyzedPackages;
  const skipped = graph.skippedPackages ?? [];
  const hasMetadata = graph.deprecatedUsages !== undefined;
  if (!hasMetadata) return null;

  const modules = new Map<string, typeof usages>();
  for (const usage of usages) {
    const module = usage.module || t('Unknown module');
    const rows = modules.get(module) ?? [];
    rows.push(usage);
    modules.set(module, rows);
  }
  const orderedModules = [...modules].sort((a, b) => b[1].length - a[1].length || a[0].localeCompare(b[0]));
  const normalizedFilter = filter.trim().toLocaleLowerCase();
  const filteredModules = orderedModules.map(([module, rows]) => [module, rows.filter((usage) =>
    `${module} ${usage.symbol} ${usage.file} ${usage.package}`.toLocaleLowerCase().includes(normalizedFilter))] as const)
    .filter(([, rows]) => rows.length > 0);
  const incomplete = skipped.length > 0 || (graph.errors ?? 0) > 0;
  const pick = (id: string) => {
    const node = index.nodes.get(id);
    if (node) onSelect(node);
  };

  return (
    <section className="graph-deprecated" aria-label={t('Deprecated usages')}>
      <details>
        <summary>
          <span>{t('Deprecated usages across the project')}</span>
          <span className="graph-deprecated-summary-count">
            {usages.length}
            {typeof graph.addedDeprecatedUsageCount === 'number' && graph.addedDeprecatedUsageCount > 0 && (
              <strong>{t('+{n} usages compared with base', { n: graph.addedDeprecatedUsageCount })}</strong>
            )}
          </span>
        </summary>
        {incomplete && (
          <p className="graph-deprecated-warning" role="status">
            {t('Analysis incomplete')}
            {skipped.length > 0 && <> · {t('{n} skipped packages', { n: skipped.length })}</>}
            {(graph.errors ?? 0) > 0 && <> · {t('{n} analysis errors', { n: graph.errors ?? 0 })}</>}
          </p>
        )}
        {analyzed && <p className="graph-muted">{t('Analysis covers {n} packages', { n: analyzed.length })}</p>}
        {skipped.length > 0 && <p className="graph-muted">{t('Skipped packages: {names}', { names: skipped.join(', ') })}</p>}
        {usages.length > 0 && (
          <input
            className="graph-deprecated-filter"
            type="search"
            aria-label={t('Filter deprecated usages')}
            placeholder={t('Filter by module or symbol')}
            value={filter}
            onChange={(event) => setFilter(event.target.value)}
          />
        )}
        {usages.length === 0 ? (
          <p className="graph-muted">{t('No deprecated usages found')}</p>
        ) : filteredModules.length === 0 ? (
          <p className="graph-muted">{t('No matching deprecated usages')}</p>
        ) : (
          <>
            <ul className="graph-deprecated-modules">
              {filteredModules.map(([module, rows]) => (
                <li key={module}>
                  <span className="graph-deprecated-module">
                    <span>{module === '.' ? t('Project root') : module}</span><span className="graph-muted">{rows.length}</span>
                  </span>
                  <ul className="graph-deprecated-locations">
                    {rows.map((usage, i) => {
                      const source = index.nodes.get(usage.from);
                      const target = index.nodes.get(usage.to);
                      return (
                        <li key={`${usage.file}:${usage.line}:${usage.column}:${usage.symbol}:${i}`}>
                          <button
                            type="button"
                            className="graph-deprecated-location"
                            disabled={!source}
                            aria-label={t('Navigate to {location}', { location: `${usage.file}:${usage.line}:${usage.column}` })}
                            onClick={() => pick(usage.from)}
                          >
                            {usage.file}:{usage.line}:{usage.column}
                          </button>
                          <button
                            type="button"
                            className="graph-deprecated-symbol"
                            disabled={!target}
                            aria-label={t('Navigate to deprecated symbol {symbol}', { symbol: usage.symbol })}
                            onClick={() => pick(usage.to)}
                          >
                            {usage.symbol}
                          </button>
                          {usage.introduced && (
                            <span className="graph-deprecated-new">{t('New in PR')}</span>
                          )}
                          <span className="graph-deprecated-package">{t('Package {name}', { name: usage.package })}</span>
                        </li>
                      );
                    })}
                  </ul>
                </li>
              ))}
            </ul>
          </>
        )}
      </details>
    </section>
  );
};

// ---------------------------------------------------------------------------
// Legend
// ---------------------------------------------------------------------------

const GraphLegend: React.FC<{ t: TFn; open: boolean; onToggle: () => void; showPr: boolean }> = ({
  t,
  open,
  onToggle,
  showPr,
}) => (
  <div className="graph-legend">
    <button type="button" className="graph-legend-toggle" aria-expanded={open} onClick={onToggle}>
      {open ? <ChevronDown size={12} aria-hidden="true" /> : <ChevronRight size={12} aria-hidden="true" />}
      {t('Legend')}
    </button>
    {open && (
      <div className="graph-legend-body">
        {KINDS.map((kind) => (
          <span key={kind} className="graph-legend-item">
            <span className={`graph-dot kind-${kind}`} aria-hidden="true" />
            {kindLabel(t, kind)}
          </span>
        ))}
        <span className="graph-legend-item">
          <span className="graph-line" aria-hidden="true" />
          {t('Certain dependency')}
        </span>
        <span className="graph-legend-item">
          <span className="graph-line dashed" aria-hidden="true" />
          {t('Uncertain dependency')}
        </span>
        {showPr &&
          PR_STATUSES.map((status) => (
            <span key={status} className="graph-legend-item">
              <span className={`graph-swatch pr-${status}`} aria-hidden="true" />
              {statusLabel(t, status)}
            </span>
          ))}
      </div>
    )}
  </div>
);

// ---------------------------------------------------------------------------
// Side panel
// ---------------------------------------------------------------------------

type Overlay = ReturnType<typeof prOverlay>;
type Radius = NonNullable<ReturnType<typeof blastRadius>>;

const GraphOverview: React.FC<{
  t: TFn;
  index: GraphIndex;
  graph: MorphixGraph;
  health: ReturnType<typeof graphHealth>;
  overlay: Overlay;
  prOn: boolean;
  components: ManifestComponent[];
  onSelect: (node: GraphNode) => void;
}> = ({ t, index, graph, health, overlay, prOn, components, onSelect }) => {
  const name = (id: string) => index.nodes.get(id)?.name ?? id;
  const title = (id: string) => components.find((c) => c.id === id)?.title ?? id;
  const pick = (id: string) => {
    const node = index.nodes.get(id);
    if (node) onSelect(node);
  };
  return (
    <div className="graph-side-body">
      <h2>{prOn ? t('PR impact') : t('Overview')}</h2>
      <p className="graph-muted">{t('Select an item to see what depends on it.')}</p>
      {health.errors > 0 && (
        <p className="graph-note">
          {plural(
            t,
            health.errors,
            '{n} file failed to analyse; some edges may be missing',
            '{n} files failed to analyse; some edges may be missing',
          )}
        </p>
      )}
      {prOn && (
        <section>

          <ul className="graph-counts">
            {PR_STATUSES.filter(status => overlay.counts[status] > 0).map((status) => (
              <li key={status}>
                <span className={`graph-swatch pr-${status}`} aria-hidden="true" />
                {statusLabel(t, status)}
                <span className="graph-muted">{overlay.counts[status]}</span>
              </li>
            ))}
          </ul>
          {overlay.globals.map((g) => (
            <p key={g.id} className="graph-note">
              <strong>{g.name}</strong> · {plural(t, g.components.length, '{n} component', '{n} components')}
              {g.feeders && g.feeders.length > 0 && (
                <> · {t('fed by {names}', { names: g.feeders.map(name).join(', ') })}</>
              )}
            </p>
          ))}
        </section>
      )}
      <details>
        <summary>{t('Node types')}</summary>
      <p className="graph-muted">
        {[graph.package, graph.sha?.slice(0, 7)].filter(Boolean).join(' · ')}
      </p>
      <ul className="graph-counts">
        {Object.entries(health.counts).map(([kind, count]) => (
          <li key={kind}>
            <span className={`graph-dot kind-${kind}`} aria-hidden="true" />
            {kindLabel(t, kind)}
            <span className="graph-muted">{count}</span>
          </li>
        ))}
      </ul>
      </details>
      <details>
        <summary>{t('Health')}</summary>
        {health.cycles.map((cycle) => (
          <p key={cycle.join('|')} className="graph-note">
            {t('Cycle: {names}', { names: cycle.map(name).join(' ↔ ') })}
          </p>
        ))}
        {health.topTokens.length > 0 && (
          <>
            <p className="graph-muted">{t('Most used tokens')}</p>
            <ul className="graph-list">
              {health.topTokens.map((token) => (
                <li key={token.id}>
                  <button type="button" onClick={() => pick(token.id)}>
                    <span className="graph-row-main">
                      <span className="graph-row-name">{name(token.id)}</span>
                      <span className="graph-muted">{token.dependents}</span>
                    </span>
                  </button>
                </li>
              ))}
            </ul>
          </>
        )}
        <p className="graph-muted">
          {plural(t, health.unusedTokens.length, '{n} unused token', '{n} unused tokens')}
          {' · '}
          {plural(
            t,
            health.uncatalogedWidgets.length,
            '{n} widget outside the catalog',
            '{n} widgets outside the catalog',
          )}
        </p>
        <p className="graph-muted">
          {plural(
            t,
            health.uncoveredComponents.length,
            '{n} component without stories',
            '{n} components without stories',
          )}
          {health.uncoveredComponents.length > 0 && `: ${health.uncoveredComponents.map(title).join(', ')}`}
        </p>
        <p className="graph-muted">
          {plural(
            t,
            health.unusedComponents.length,
            '{n} component used only by stories',
            '{n} components used only by stories',
          )}
          {health.unusedComponents.length > 0 && `: ${health.unusedComponents.map(title).join(', ')}`}
        </p>
      </details>
    </div>
  );
};

const GraphSelection: React.FC<{
  t: TFn;
  index: GraphIndex;
  focused: boolean;
  nodeId: string;
  radius: Radius;
  overlay: Overlay;
  components: ManifestComponent[];
  throughGlobals: boolean;
  onThroughGlobals: () => void;
  onSelect: (node: GraphNode) => void;
  onOpenComponent: GraphViewProps['onOpenComponent'];
}> = ({
  t,
  index,
  nodeId,
  focused,
  radius,
  overlay,
  components,
  throughGlobals,
  onThroughGlobals,
  onSelect,
  onOpenComponent,
}) => {
  const node = index.nodes.get(nodeId);
  if (!node) return null;
  const component = node.component ? components.find((c) => c.id === node.component) : undefined;
  const status = overlay.status.get(node.id);
  const visual = overlay.visual.get(node.id);
  const visualLabel = visual && Object.hasOwn(VISUAL_LABEL, visual) ? t(VISUAL_LABEL[visual]) : visual;
  const name = (id: string) => index.nodes.get(id)?.name ?? id;

  const counts = { Component: 0, Screen: 0, Flow: 0 };
  const seen = new Set([node.component ?? node.id]);
  const catalog = new Map(components.map(c => [c.id, c]));
  for (const id of radius.dependents.keys()) {
    const other = index.nodes.get(id);
    if (!other || other.kind !== 'widget') continue;
    const key = other.component ?? id;
    if (seen.has(key)) continue;
    seen.add(key);
    counts[productType(other, catalog.get(key))]++;
  }

  const rows = (reaches: Map<string, Reach>) =>
    [...reaches.entries()]
      .map(([id, reach]) => ({ id, reach, node: index.nodes.get(id) }))
      .filter((row): row is { id: string; reach: Reach; node: GraphNode } => !!row.node)
      .sort((a, b) => a.reach.depth - b.reach.depth || a.node.name.localeCompare(b.node.name));

  const list = (reaches: Map<string, Reach>, title: string) => {
    const all = rows(reaches).filter(({ node: other }) =>
      !focused || other.kind !== 'symbol' || !other.component || !seen.has(other.component));
    if (!all.length) return null;
    return (
      <section>
        <h3>{`${title} (${all.length})`}</h3>
        <ul className="graph-list">
          {all.slice(0, LIST_LIMIT).map(({ id, reach, node: other }) => {
            const via = reach.via.filter((v) => v !== radius.selected);
            return (
              <li key={id}>
                <button type="button" onClick={() => onSelect(other)}>
                  <span className="graph-row-main">
                    <span className={`graph-dot kind-${other.kind}`} aria-hidden="true" />
                    <span className="graph-row-name">{other.name}</span>
                    <span className="graph-muted">{focused && other.kind === 'widget'
                      ? t(productType(other, catalog.get(other.component ?? ''))) : focused && other.kind === 'story' ? t('Example') : kindLabel(t, other.kind)}</span>
                    {!focused && <span className="graph-badge">{`d${reach.depth}`}</span>}
                    {reach.uncertain && <span className="graph-badge uncertain">{t('uncertain')}</span>}
                  </span>
                  {!focused && via.length > 0 && (
                    <span className="graph-muted">{t('via {names}', { names: via.map(name).join(', ') })}</span>
                  )}
                </button>
              </li>
            );
          })}
        </ul>
        {all.length > LIST_LIMIT && (
          <p className="graph-muted">{t('and {n} more', { n: all.length - LIST_LIMIT })}</p>
        )}
      </section>
    );
  };

  const affected = Object.entries(counts).filter(([, count]) => count > 0);
  const type = node.kind === 'widget' ? productType(node, component) : node.kind;
  const Icon = Object.hasOwn(icons, type) ? icons[type as keyof typeof icons] : Component;

  return (
    <div className="graph-side-body">
      <div className="graph-selection-title">
        <span className="graph-muted"><Icon size={14} />{node.kind === 'widget' ? t(type) : kindLabel(t, node.kind)}</span>
        {status && <span className={`graph-status pr-${status}`}>{status === 'uncertain' ? t('Possible dependency') : statusLabel(t, status)}</span>}
      </div>
      <h2>{node.name}</h2>
      <section className="graph-summary">
        <h3>{t('Potential impact')}</h3>
        {affected.length ? <>
          <div>{affected.map(([key, count]) => <span key={key}>
            <strong>{count}</strong>{t(count === 1 ? key : key + 's')}
          </span>)}</div>
          <p className="graph-muted">{t('Dependencies alone do not confirm a visual change.')}</p>
        </> : <p className="graph-muted">{t('No other components, screens or flows depend on this item in the current analysis.')}</p>}
      </section>
      {node.global && status !== 'global' && <span className="graph-muted">{t('Global')}</span>}
      {visualLabel && <span className="graph-muted">{t('Visual: {status}', { status: visualLabel })}</span>}
      {component && (
        <div className="graph-actions">
          <button type="button" className="graph-btn" onClick={() => onOpenComponent(component.id, 'compare')}>
            <ArrowUpRight size={14} />{t('Open in Review')}
          </button>
        </div>
      )}
      {list(radius.dependents, t('Used by'))}
      {radius.globals.length > 0 && !throughGlobals && (
        <p className="graph-note">
          {t('Reaches {names}: a global change. Theme consumers are not listed.', {
            names: radius.globals.map(name).join(', '),
          })}{' '}
          <button type="button" className="graph-btn" onClick={onThroughGlobals}>
            {t('Show through theme')}
          </button>
        </p>
      )}
      {(node.file || node.component || radius.dependencies.size > 0) && (
        <details>
          <summary>{t('Technical details')}</summary>
          {node.component && <p className="graph-muted">{t('Component: {title}', { title: component?.title ?? node.component })}</p>}
          {node.file && <p className="graph-muted">{node.file}</p>}
          {list(radius.dependencies, t('Uses'))}
        </details>
      )}
    </div>
  );
};

export default GraphView;
