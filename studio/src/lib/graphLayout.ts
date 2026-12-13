/**
 * Pure layout and highlight logic for the Graph page (docs/plans/impact-graph.md,
 * "Página Graph no Studio"). No React, no DOM: the view renders the result as SVG.
 *
 * Edge semantics follow graph.json: `from` depends on `to`. Impact flows against the
 * edge, so dependencies are drawn on the left and consumers on the right:
 * tokens → theme → widgets → stories.
 *
 * Layout is a small Sugiyama-style layering without external dependencies:
 *  1. each node kind belongs to a band (tokens, theme, widgets, stories, consumers);
 *  2. inside a band, nodes get the longest-path depth over intra-band edges, with
 *     strongly connected components (cycles) collapsed to one depth;
 *  3. node order inside a layer comes from barycenter sweeps (fewer crossings);
 *  4. a layer taller than `maxRowsPerColumn` wraps into side-by-side sub-columns.
 * Everything is O((V + E) · sweeps · log V), well under 2 s for thousands of nodes.
 */
import type {
  ComponentImpact,
  GraphEdge,
  GraphNode,
  ImpactGlobal,
  ImpactVisual,
  MorphixGraph,
  MorphixImpact,
  MorphixReview,
} from '../types/morphix';

// ---------------------------------------------------------------------------
// Index
// ---------------------------------------------------------------------------

export interface GraphIndex {
  graph: MorphixGraph;
  nodes: Map<string, GraphNode>;
  /** Edges whose ends exist, deduplicated by (from, to); a certain edge wins over an uncertain one. */
  edges: GraphEdge[];
  /** Edge indices by `from` (what a node uses). */
  outgoing: Map<string, number[]>;
  /** Edge indices by `to` (who uses a node). */
  incoming: Map<string, number[]>;
}

export function indexGraph(graph: MorphixGraph): GraphIndex {
  const nodes = new Map<string, GraphNode>();
  for (const node of graph.nodes) {
    if (!nodes.has(node.id)) nodes.set(node.id, node);
  }
  const edges: GraphEdge[] = [];
  const byPair = new Map<string, number>();
  for (const edge of graph.edges) {
    if (!nodes.has(edge.from) || !nodes.has(edge.to)) continue;
    const key = `${edge.from}\u0000${edge.to}`;
    const existing = byPair.get(key);
    if (existing !== undefined) {
      if (edges[existing].uncertain && !edge.uncertain) {
        edges[existing] = { ...edge, uncertain: false };
      }
      continue;
    }
    byPair.set(key, edges.length);
    edges.push({ ...edge, uncertain: edge.uncertain === true });
  }
  const outgoing = new Map<string, number[]>();
  const incoming = new Map<string, number[]>();
  edges.forEach((edge, i) => {
    push(outgoing, edge.from, i);
    push(incoming, edge.to, i);
  });
  return { graph, nodes, edges, outgoing, incoming };
}

function push<K, V>(map: Map<K, V[]>, key: K, value: V): void {
  const list = map.get(key);
  if (list) list.push(value);
  else map.set(key, [value]);
}

function asIndex(input: MorphixGraph | GraphIndex): GraphIndex {
  return 'outgoing' in input ? input : indexGraph(input);
}

// ---------------------------------------------------------------------------
// Strongly connected components (iterative Tarjan, safe for deep graphs)
// ---------------------------------------------------------------------------

/**
 * SCCs of the subgraph made of `ids` and the edges between them, in reverse
 * topological order: an SCC comes after every SCC it depends on.
 */
export function stronglyConnected(
  index: GraphIndex,
  ids: Iterable<string>,
  edgeFilter: (edge: GraphEdge) => boolean = () => true,
): string[][] {
  const members = new Set(ids);
  const order = new Map<string, number>();
  const low = new Map<string, number>();
  const onStack = new Set<string>();
  const stack: string[] = [];
  const result: string[][] = [];
  let counter = 0;

  const successors = (id: string): string[] => {
    const out: string[] = [];
    for (const i of index.outgoing.get(id) ?? []) {
      const edge = index.edges[i];
      if (members.has(edge.to) && edgeFilter(edge)) out.push(edge.to);
    }
    return out;
  };

  for (const root of members) {
    if (order.has(root)) continue;
    const work: Array<{ id: string; next: string[]; pos: number }> = [];
    const visit = (id: string) => {
      order.set(id, counter);
      low.set(id, counter);
      counter += 1;
      stack.push(id);
      onStack.add(id);
      work.push({ id, next: successors(id), pos: 0 });
    };
    visit(root);
    while (work.length > 0) {
      const frame = work[work.length - 1];
      if (frame.pos < frame.next.length) {
        const to = frame.next[frame.pos];
        frame.pos += 1;
        if (!order.has(to)) {
          visit(to);
        } else if (onStack.has(to)) {
          low.set(frame.id, Math.min(low.get(frame.id)!, order.get(to)!));
        }
        continue;
      }
      work.pop();
      if (work.length > 0) {
        const parent = work[work.length - 1].id;
        low.set(parent, Math.min(low.get(parent)!, low.get(frame.id)!));
      }
      if (low.get(frame.id) === order.get(frame.id)) {
        const component: string[] = [];
        let member: string;
        do {
          member = stack.pop()!;
          onStack.delete(member);
          component.push(member);
        } while (member !== frame.id);
        result.push(component);
      }
    }
  }
  return result;
}

/** Cycles of the graph: SCCs with more than one node, plus nodes that use themselves. Sorted by name. */
export function findCycles(
  input: MorphixGraph | GraphIndex,
  kinds?: Iterable<string>,
): string[][] {
  const index = asIndex(input);
  const allowed = kinds ? new Set(kinds) : null;
  const ids = [...index.nodes.values()]
    .filter((n) => (allowed ? allowed.has(n.kind) : true))
    .map((n) => n.id);
  const name = (id: string) => index.nodes.get(id)?.name ?? id;
  return stronglyConnected(index, ids)
    .filter(
      (scc) =>
        scc.length > 1 ||
        (index.outgoing.get(scc[0]) ?? []).some((i) => index.edges[i].to === scc[0]),
    )
    .map((scc) => [...scc].sort((a, b) => name(a).localeCompare(name(b))))
    .sort((a, b) => name(a[0]).localeCompare(name(b[0])));
}

// ---------------------------------------------------------------------------
// Layout
// ---------------------------------------------------------------------------

/** Band order from left to right. Kinds not listed fall into `fallbackBand`. */
export const DEFAULT_BANDS: readonly (readonly string[])[] = [
  ['token'],
  ['theme'],
  ['widget', 'symbol'],
  ['story'],
  ['consumer'],
];

/** Kinds shown by default: files have no edges and only link PR paths to symbols. */
export const DEFAULT_VISIBLE_KINDS: readonly string[] = [
  'token',
  'theme',
  'widget',
  'symbol',
  'story',
  'consumer',
];

export interface LayoutOptions {
  /** Kinds to lay out; nodes of other kinds and their edges are left out. Default: {@link DEFAULT_VISIBLE_KINDS}, plus unknown kinds. */
  kinds?: Iterable<string>;
  bands?: readonly (readonly string[])[];
  /** Band index for unknown kinds. Default: the band that holds `widget`. */
  fallbackBand?: number;
  nodeWidth?: number;
  nodeHeight?: number;
  /** Horizontal gap between layers. */
  layerGap?: number;
  /** Horizontal gap between sub-columns of a wrapped layer. */
  columnGap?: number;
  rowGap?: number;
  /** A layer with more nodes wraps into sub-columns. */
  maxRowsPerColumn?: number;
  /** Barycenter passes (each one is a left and a right sweep). */
  sweeps?: number;
  /** Outer margin of the drawing. */
  padding?: number;
}

export interface LayoutNode {
  id: string;
  node: GraphNode;
  band: number;
  layer: number;
  /** Position inside the layer, top to bottom (before wrapping). */
  order: number;
  x: number;
  y: number;
  width: number;
  height: number;
  /** Part of a cycle (SCC with more than one node or a self edge). */
  inCycle: boolean;
}

export interface LayoutEdge {
  /** Index into {@link GraphIndex.edges}. */
  index: number;
  edge: GraphEdge;
  /** The dependency is not to the left of the dependent (cycle or kind that breaks the band order). */
  back: boolean;
  /** SVG path from the dependency (`to`) to the dependent (`from`), in drawing coordinates. */
  path: string;
}

export interface GraphLayout {
  index: GraphIndex;
  nodes: LayoutNode[];
  byId: Map<string, LayoutNode>;
  edges: LayoutEdge[];
  width: number;
  height: number;
}

export const GRAPH_NODE_WIDTH = 212;
export const GRAPH_NODE_HEIGHT = 68;
export const GRAPH_LAYER_GAP = 70;
export const GRAPH_ROW_GAP = 20;

const DEFAULTS = {
  nodeWidth: GRAPH_NODE_WIDTH,
  nodeHeight: GRAPH_NODE_HEIGHT,
  layerGap: GRAPH_LAYER_GAP,
  columnGap: GRAPH_ROW_GAP,
  rowGap: GRAPH_ROW_GAP,
  maxRowsPerColumn: 30,
  sweeps: 4,
  padding: 24,
};

export function layoutGraph(
  input: MorphixGraph | GraphIndex,
  options: LayoutOptions = {},
): GraphLayout {
  const index = asIndex(input);
  const o = { ...DEFAULTS, ...stripUndefined(options) };
  const bands = options.bands ?? DEFAULT_BANDS;
  const bandOf = new Map<string, number>();
  bands.forEach((kinds, b) => kinds.forEach((k) => bandOf.set(k, b)));
  const fallbackBand =
    options.fallbackBand ?? Math.max(0, bands.findIndex((kinds) => kinds.includes('widget')));
  const known = new Set(bands.flat().concat(['file']));
  const visible = new Set(options.kinds ?? DEFAULT_VISIBLE_KINDS);

  const ids: string[] = [];
  for (const node of index.nodes.values()) {
    if (visible.has(node.kind) || (!options.kinds && !known.has(node.kind))) ids.push(node.id);
  }
  const isVisible = new Set(ids);
  const band = (id: string) => bandOf.get(index.nodes.get(id)!.kind) ?? fallbackBand;

  // 1-2. SCCs (reverse topological), then depth inside each band.
  const sccs = stronglyConnected(index, ids);
  const sccOf = new Map<string, number>();
  sccs.forEach((scc, i) => scc.forEach((id) => sccOf.set(id, i)));
  const sccDepth = new Array<number>(sccs.length).fill(0);
  const inCycle = new Set<string>();
  sccs.forEach((scc, c) => {
    if (scc.length > 1) scc.forEach((id) => inCycle.add(id));
    let depth = 0;
    for (const id of scc) {
      for (const i of index.outgoing.get(id) ?? []) {
        const to = index.edges[i].to;
        if (to === id) inCycle.add(id);
        if (!isVisible.has(to) || band(to) !== band(id)) continue;
        const target = sccOf.get(to)!;
        if (target !== c) depth = Math.max(depth, sccDepth[target] + 1);
      }
    }
    sccDepth[c] = depth;
  });

  const bandDepth = new Map<number, number>();
  for (const id of ids) {
    const b = band(id);
    bandDepth.set(b, Math.max(bandDepth.get(b) ?? 0, sccDepth[sccOf.get(id)!]));
  }
  const bandStart = new Map<number, number>();
  let nextLayer = 0;
  for (const b of [...bandDepth.keys()].sort((x, y) => x - y)) {
    bandStart.set(b, nextLayer);
    nextLayer += bandDepth.get(b)! + 1;
  }
  const layerCount = nextLayer;
  const layerOf = new Map<string, number>();
  for (const id of ids) layerOf.set(id, bandStart.get(band(id))! + sccDepth[sccOf.get(id)!]);

  // 3. Order inside layers: stable initial order, then barycenter sweeps.
  const layers: string[][] = Array.from({ length: layerCount }, () => []);
  for (const id of ids) layers[layerOf.get(id)!].push(id);
  const label = (id: string) => {
    const n = index.nodes.get(id)!;
    return `${n.component ?? '￿'}\u0000${n.name}\u0000${n.id}`;
  };
  for (const layer of layers) layer.sort((a, b) => label(a).localeCompare(label(b)));

  const position = new Map<string, number>();
  const refresh = (layer: string[]) =>
    layer.forEach((id, i) => position.set(id, layer.length > 1 ? i / (layer.length - 1) : 0.5));
  layers.forEach(refresh);

  const neighbors = (id: string, side: 'left' | 'right'): string[] => {
    const own = layerOf.get(id)!;
    const out: string[] = [];
    const consider = (other: string) => {
      const l = layerOf.get(other);
      if (l === undefined) return;
      if (side === 'left' ? l < own : l > own) out.push(other);
    };
    for (const i of index.outgoing.get(id) ?? []) consider(index.edges[i].to);
    for (const i of index.incoming.get(id) ?? []) consider(index.edges[i].from);
    return out;
  };
  const sweep = (layer: string[], side: 'left' | 'right') => {
    const keyed = layer.map((id, i) => {
      const adj = neighbors(id, side);
      const bary = adj.length
        ? adj.reduce((sum, n) => sum + position.get(n)!, 0) / adj.length
        : position.get(id)!;
      return { id, bary, i };
    });
    keyed.sort((a, b) => a.bary - b.bary || a.i - b.i);
    keyed.forEach((k, i) => (layer[i] = k.id));
    refresh(layer);
  };
  for (let s = 0; s < o.sweeps; s++) {
    for (let l = 1; l < layers.length; l++) sweep(layers[l], 'left');
    for (let l = layers.length - 2; l >= 0; l--) sweep(layers[l], 'right');
  }

  // 4. Coordinates, wrapping tall layers into sub-columns, columns centred vertically.
  const rowsPer = layers.map((layer) =>
    Math.ceil(layer.length / Math.max(1, Math.ceil(layer.length / o.maxRowsPerColumn))),
  );
  const colsPer = layers.map((layer, l) => (layer.length ? Math.ceil(layer.length / rowsPer[l]) : 0));
  const tallest = Math.max(0, ...rowsPer);
  const contentHeight = tallest ? tallest * (o.nodeHeight + o.rowGap) - o.rowGap : 0;
  const nodes: LayoutNode[] = [];
  const byId = new Map<string, LayoutNode>();
  let x = o.padding;
  layers.forEach((layer, l) => {
    if (layer.length === 0) return;
    const rows = rowsPer[l];
    layer.forEach((id, i) => {
      const col = Math.floor(i / rows);
      const row = i % rows;
      const inCol = Math.min(rows, layer.length - col * rows);
      const colHeight = inCol * (o.nodeHeight + o.rowGap) - o.rowGap;
      const ln: LayoutNode = {
        id,
        node: index.nodes.get(id)!,
        band: band(id),
        layer: l,
        order: i,
        x: x + col * (o.nodeWidth + o.columnGap),
        y: o.padding + (contentHeight - colHeight) / 2 + row * (o.nodeHeight + o.rowGap),
        width: o.nodeWidth,
        height: o.nodeHeight,
        inCycle: inCycle.has(id),
      };
      nodes.push(ln);
      byId.set(id, ln);
    });
    x += colsPer[l] * o.nodeWidth + (colsPer[l] - 1) * o.columnGap + o.layerGap;
  });
  const width = nodes.length ? x - o.layerGap + o.padding : 0;
  const height = nodes.length ? contentHeight + 2 * o.padding : 0;

  const edges: LayoutEdge[] = [];
  index.edges.forEach((edge, i) => {
    const dependent = byId.get(edge.from);
    const dependency = byId.get(edge.to);
    if (!dependent || !dependency) return;
    const back = dependency.layer >= dependent.layer;
    edges.push({ index: i, edge, back, path: edgePath(dependency, dependent, back) });
  });

  return { index, nodes, byId, edges, width, height };
}

/**
 * Three-column layout for one node's blast radius. Column layers are fixed:
 * dependencies (0), focus (1), and impacted nodes (2). Indirect paths are
 * summarized as a single focus-to-card edge so hidden technical nodes do not
 * leave visible cards disconnected.
 */
export function layoutImpact(
  index: GraphIndex,
  radius: NonNullable<ReturnType<typeof blastRadius>>,
  expanded: boolean,
): GraphLayout {
  const selected = index.nodes.get(radius.selected);
  if (!selected) return { index, nodes: [], byId: new Map(), edges: [], width: 0, height: 0 };

  const cardWidth = GRAPH_NODE_WIDTH;
  const cardHeight = GRAPH_NODE_HEIGHT;
  const horizontalGap = GRAPH_LAYER_GAP;
  const verticalGap = GRAPH_ROW_GAP;
  const padding = 24;
  const stepY = cardHeight + verticalGap;

  const dependencies = sortImpactNodes(index, radius.dependencies).filter(
    ({ reach }) => expanded || reach.depth === 1,
  );
  const impacted = sortImpactNodes(index, radius.dependents);
  const widgetComponents = new Set(
    impacted.filter(({ node }) => node.kind === 'widget' && node.component).map(({ node }) => node.component!),
  );
  const visibleImpacted = impacted.filter(
    ({ node }) => !(node.kind === 'symbol' && node.component && widgetComponents.has(node.component)),
  );

  const rows = Math.max(1, dependencies.length, visibleImpacted.length);
  const contentHeight = rows * cardHeight + (rows - 1) * verticalGap;
  const height = contentHeight + padding * 2;
  const focusX = padding + cardWidth + horizontalGap;
  const impactedX = focusX + cardWidth + horizontalGap;
  const nodes: LayoutNode[] = [];
  const byId = new Map<string, LayoutNode>();

  const addNode = (node: GraphNode, layer: number, x: number, y: number, order: number) => {
    const layoutNode: LayoutNode = {
      id: node.id,
      node,
      band: layer,
      layer,
      order,
      x,
      y,
      width: cardWidth,
      height: cardHeight,
      inCycle: false,
    };
    nodes.push(layoutNode);
    byId.set(node.id, layoutNode);
  };

  const addColumn = (
    entries: Array<{ node: GraphNode; reach: Reach }>,
    layer: number,
    x: number,
  ) => {
    const columnHeight = entries.length * cardHeight + Math.max(0, entries.length - 1) * verticalGap;
    const top = padding + (contentHeight - columnHeight) / 2;
    entries.forEach(({ node }, order) => addNode(node, layer, x, top + order * stepY, order));
  };

  addColumn(dependencies, 0, padding);
  addNode(selected, 1, focusX, padding + (contentHeight - cardHeight) / 2, 0);
  addColumn(visibleImpacted, 2, impactedX);

  const edges: LayoutEdge[] = [];
  const addSummaries = (
    entries: Array<{ node: GraphNode; reach: Reach }>,
    side: 'dependencies' | 'dependents',
  ) => {
    for (const { node, reach } of entries) {
      const endpoint = byId.get(node.id);
      const focus = byId.get(radius.selected)!;
      if (!endpoint || node.id === radius.selected) continue;
      const edgeIndex = impactPathEdge(index, radius, side, node.id);
      if (edgeIndex === null) continue;
      const source = index.edges[edgeIndex];
      // Preserve graph edge semantics (`from` depends on `to`) while making
      // this summary edge connect the two displayed cards.
      const edge: GraphEdge = side === 'dependents'
        ? { ...source, from: node.id, to: radius.selected, uncertain: reach.uncertain }
        : { ...source, from: radius.selected, to: node.id, uncertain: reach.uncertain };
      const dependency = side === 'dependencies' ? endpoint : focus;
      const dependent = side === 'dependencies' ? focus : endpoint;
      edges.push({ index: edgeIndex, edge, back: false, path: edgePath(dependency, dependent, false) });
    }
  };
  addSummaries(dependencies, 'dependencies');
  addSummaries(visibleImpacted, 'dependents');

  const width = padding * 2 + cardWidth * 3 + horizontalGap * 2;
  return { index, nodes, byId, edges, width, height };
}

function sortImpactNodes(
  index: GraphIndex,
  reaches: Map<string, Reach>,
): Array<{ node: GraphNode; reach: Reach }> {
  return [...reaches.entries()]
    .flatMap(([id, reach]) => {
      const node = index.nodes.get(id);
      return node ? [{ node, reach }] : [];
    })
    .sort((a, b) =>
      a.reach.depth - b.reach.depth ||
      (a.node.component ?? '').localeCompare(b.node.component ?? '') ||
      a.node.kind.localeCompare(b.node.kind) ||
      a.node.name.localeCompare(b.node.name) ||
      a.node.id.localeCompare(b.node.id),
    );
}

/** Finds one shortest-path edge adjacent to `id`; all hidden hops are summarized. */
function impactPathEdge(
  index: GraphIndex,
  radius: NonNullable<ReturnType<typeof blastRadius>>,
  side: 'dependencies' | 'dependents',
  id: string,
): number | null {
  let current = id;
  let endpointEdge: number | null = null;
  const seen = new Set([id]);
  while (current !== radius.selected) {
    const next = radius[side].get(current)?.via[0];
    if (!next || seen.has(next)) return null;
    const adjacent = side === 'dependents'
      ? index.outgoing.get(current) ?? []
      : index.incoming.get(current) ?? [];
    const edgeIndex = adjacent.find((i) => {
      const edge = index.edges[i];
      return radius.edges.has(i) &&
        (side === 'dependents' ? edge.to === next : edge.from === next);
    });
    if (edgeIndex === undefined) return null;
    if (endpointEdge === null) endpointEdge = edgeIndex;
    seen.add(next);
    current = next;
  }
  return endpointEdge;
}

function stripUndefined<T extends object>(value: T): Partial<T> {
  return Object.fromEntries(
    Object.entries(value).filter(([, v]) => v !== undefined),
  ) as Partial<T>;
}

function round(n: number): number {
  return Math.round(n * 10) / 10;
}

// Stop at the base of the SVG marker so tight curves never cross the arrowhead.
export const ARROW_SIZE = 8;

/** Cubic curve from the right side of the dependency to the left side of the dependent. */
function edgePath(dependency: LayoutNode, dependent: LayoutNode, back: boolean): string {
  const sy = dependency.y + dependency.height / 2;
  const ty = dependent.y + dependent.height / 2;
  if (!back) {
    const sx = dependency.x + dependency.width;
    const tx = dependent.x - ARROW_SIZE;
    const dx = Math.max(24, (tx - sx) / 2);
    return `M${round(sx)},${round(sy)} C${round(sx + dx)},${round(sy)} ${round(tx - dx)},${round(ty)} ${round(tx)},${round(ty)}`;
  }
  // Back edge (same layer or against the band order): loop out on the right side.
  const sx = dependency.x + dependency.width;
  const tx = dependent.x + dependent.width + ARROW_SIZE;
  const bulge = 36 + Math.min(120, Math.abs(ty - sy) / 4);
  const far = Math.max(sx, tx) + bulge;
  return `M${round(sx)},${round(sy)} C${round(far)},${round(sy)} ${round(far)},${round(ty)} ${round(tx)},${round(ty)}`;
}

// ---------------------------------------------------------------------------
// Blast radius (selection highlight)
// ---------------------------------------------------------------------------

export interface Reach {
  /** Edges between the selected node and this one (1 = direct). */
  depth: number;
  /** Only reachable through an edge marked `uncertain` (a certain path always wins). */
  uncertain: boolean;
  /** Neighbours one step closer to the selected node on a shortest path. */
  via: string[];
  /** Global node: reported, but the walk does not go through it (unless `throughGlobals`). */
  global: boolean;
}

export interface BlastRadius {
  selected: string;
  /** Transitive consumers: who breaks or repaints if the selected node changes. */
  dependents: Map<string, Reach>;
  /** Transitive dependencies: what the selected node uses. */
  dependencies: Map<string, Reach>;
  /** Global nodes among the dependents (theme, brand): "global change" in the UI. */
  globals: string[];
  /** Edge indices ({@link GraphIndex.edges}) on the shortest paths, both directions. */
  edges: Set<number>;
}

export interface BlastOptions {
  /** Maximum depth in both directions. Default: unlimited. */
  maxDepth?: number;
  /**
   * Walk dependents through global nodes. Default false, like `morphix_graph impact`:
   * a token read by the theme stops at the theme instead of lighting up every widget.
   * Dependencies are always walked through globals (widget → theme → tokens).
   */
  throughGlobals?: boolean;
}

export function blastRadius(
  input: MorphixGraph | GraphIndex,
  selected: string,
  options: BlastOptions = {},
): BlastRadius | null {
  const index = asIndex(input);
  if (!index.nodes.has(selected)) return null;
  const maxDepth = options.maxDepth ?? Number.POSITIVE_INFINITY;
  const edges = new Set<number>();
  const dependents = walk(index, selected, 'dependents', maxDepth, !options.throughGlobals, edges);
  const dependencies = walk(index, selected, 'dependencies', maxDepth, false, edges);
  const globals = [...dependents.entries()]
    .filter(([, r]) => r.global)
    .map(([id]) => id)
    .sort();
  return { selected, dependents, dependencies, globals, edges };
}

function walk(
  index: GraphIndex,
  start: string,
  direction: 'dependents' | 'dependencies',
  maxDepth: number,
  stopAtGlobals: boolean,
  edgeSink: Set<number>,
): Map<string, Reach> {
  const adjacent = direction === 'dependents' ? index.incoming : index.outgoing;
  const other = (edge: GraphEdge) => (direction === 'dependents' ? edge.from : edge.to);
  const isGlobal = (id: string) => index.nodes.get(id)?.global === true;

  // Breadth-first over the allowed edges; returns depths and the edges of shortest paths.
  const bfs = (allow: (edge: GraphEdge) => boolean) => {
    const depth = new Map<string, number>([[start, 0]]);
    let frontier = [start];
    for (let d = 1; frontier.length > 0 && d <= maxDepth; d++) {
      const next: string[] = [];
      for (const id of frontier) {
        if (id !== start && stopAtGlobals && isGlobal(id)) continue;
        for (const i of adjacent.get(id) ?? []) {
          const edge = index.edges[i];
          if (!allow(edge)) continue;
          const to = other(edge);
          if (!depth.has(to)) {
            depth.set(to, d);
            next.push(to);
          }
        }
      }
      frontier = next;
    }
    return depth;
  };

  const certain = bfs((edge) => !edge.uncertain);
  const any = bfs(() => true);
  const result = new Map<string, Reach>();

  for (const [id, d] of any) {
    if (id === start) continue;
    const isCertain = certain.has(id);
    result.set(id, {
      depth: isCertain ? certain.get(id)! : d,
      uncertain: !isCertain,
      via: [],
      global: isGlobal(id),
    });
  }
  // Shortest-path edges. A certain node is reached through certain edges and certain
  // nodes (depths of the certain walk); an uncertain one through any edge (depths of
  // the unrestricted walk), so `via` always has at least one entry.
  const back = direction === 'dependents' ? index.outgoing : index.incoming;
  for (const [id, reach] of result) {
    for (const i of back.get(id) ?? []) {
      const edge = index.edges[i];
      const prev = direction === 'dependents' ? edge.to : edge.from;
      if (prev !== start && !result.has(prev)) continue;
      if (prev !== start && stopAtGlobals && isGlobal(prev)) continue;
      let prevDepth: number | undefined;
      if (reach.uncertain) {
        prevDepth = any.get(prev);
      } else {
        if (edge.uncertain) continue;
        prevDepth = certain.get(prev);
      }
      if (prevDepth === undefined || prevDepth + 1 !== reach.depth) continue;
      reach.via.push(prev);
      edgeSink.add(i);
    }
    reach.via.sort();
  }
  return result;
}

// ---------------------------------------------------------------------------
// PR overlay (impact.json, or components.<id>.impact of morphix-review.json)
// ---------------------------------------------------------------------------

export type PrStatus = 'changed' | 'dependent' | 'global' | 'uncertain';

/** Higher wins when two sources disagree: a changed global reaches the whole DS. */
const PR_RANK: Record<PrStatus, number> = { uncertain: 0, dependent: 1, changed: 2, global: 3 };

export interface PrOverlay {
  /** Where the statuses came from: the symbol-level impact.json, the review summary, or nothing. */
  source: 'impact' | 'review' | 'none';
  status: Map<string, PrStatus>;
  /** G2 visual cross-check by node, when the review has it. */
  visual: Map<string, ImpactVisual>;
  globals: ImpactGlobal[];
  counts: Record<PrStatus, number>;
}

export function prOverlay(
  input: MorphixGraph | GraphIndex,
  impact: MorphixImpact | null,
  review: MorphixReview | null,
): PrOverlay {
  const index = asIndex(input);
  const status = new Map<string, PrStatus>();
  const visual = new Map<string, ImpactVisual>();
  const set = (map: Map<string, PrStatus>, id: string, value: PrStatus) => {
    const current = map.get(id);
    if (!current || PR_RANK[value] > PR_RANK[current]) map.set(id, value);
  };

  let source: PrOverlay['source'] = 'none';
  if (impact) {
    source = 'impact';
    for (const c of impact.changed) if (typeof c?.id === 'string') set(status, c.id, 'changed');
    for (const d of impact.dependents) {
      if (typeof d?.id === 'string') set(status, d.id, d.uncertain ? 'uncertain' : 'dependent');
    }
    for (const g of impact.globals) if (typeof g?.id === 'string') set(status, g.id, 'global');
  }

  const componentEntries: Array<[string, ComponentImpact]> = [];
  for (const [id, value] of Object.entries(impact?.components ?? {})) {
    if (isImpact(value)) componentEntries.push([id, value]);
  }
  for (const [id, value] of Object.entries(review?.components ?? {})) {
    if (isImpact(value?.impact)) componentEntries.push([id, value.impact]);
  }
  if (source === 'none' && componentEntries.length > 0) source = 'review';

  const primaryNodes = componentNodes(index);
  const fromSymbols = new Set(status.keys());
  for (const [componentId, value] of componentEntries) {
    const s = componentStatus(value);
    for (const nodeId of primaryNodes.get(componentId) ?? []) {
      // Symbol-level data from impact.json is more precise than the component summary.
      if (s && !fromSymbols.has(nodeId)) set(status, nodeId, s);
      if (value.visual) visual.set(nodeId, value.visual);
    }
  }

  const counts: Record<PrStatus, number> = { changed: 0, dependent: 0, global: 0, uncertain: 0 };
  for (const s of status.values()) counts[s] += 1;
  return { source, status, visual, globals: impact?.globals ?? [], counts };
}

function isImpact(value: unknown): value is ComponentImpact {
  return (
    typeof value === 'object' &&
    value !== null &&
    ['changed', 'dependent', 'global', 'none'].includes((value as ComponentImpact).role)
  );
}

/** Null for `none`: outside the impact set, it only carries `visual: unexpected` (G2). */
function componentStatus(value: ComponentImpact): PrStatus | null {
  if (value.role === 'none') return null;
  if (value.role === 'dependent' && value.uncertain) return 'uncertain';
  return value.role;
}

/** Nodes that stand for a manifest component: its widgets, else its other non-story nodes. */
function componentNodes(index: GraphIndex): Map<string, string[]> {
  const widgets = new Map<string, string[]>();
  const others = new Map<string, string[]>();
  for (const node of index.nodes.values()) {
    if (!node.component || node.kind === 'story' || node.kind === 'file') continue;
    push(node.kind === 'widget' ? widgets : others, node.component, node.id);
  }
  for (const [component, ids] of others) if (!widgets.has(component)) widgets.set(component, ids);
  return widgets;
}

// ---------------------------------------------------------------------------
// Focus, search and health
// ---------------------------------------------------------------------------

const KIND_PRIORITY = ['widget', 'token', 'theme', 'symbol', 'consumer', 'story', 'file'];

function kindRank(kind: string): number {
  const i = KIND_PRIORITY.indexOf(kind);
  return i === -1 ? KIND_PRIORITY.length : i;
}

/**
 * Node to focus from the URL: `symbol` (node id, then exact name, then case-insensitive
 * name) wins over `component` (its widget, else another non-story node). Null when nothing matches.
 */
export function resolveFocus(
  input: MorphixGraph | GraphIndex,
  focus: { symbol?: string; componentId?: string },
): string | null {
  const index = asIndex(input);
  const symbol = focus.symbol?.trim();
  if (symbol) {
    if (index.nodes.has(symbol)) return symbol;
    const lower = symbol.toLowerCase();
    const best = (match: (n: GraphNode) => boolean) =>
      [...index.nodes.values()]
        .filter(match)
        .sort((a, b) => kindRank(a.kind) - kindRank(b.kind) || a.id.localeCompare(b.id))[0];
    const hit = best((n) => n.name === symbol) ?? best((n) => n.name.toLowerCase() === lower);
    if (hit) return hit.id;
  }
  const componentId = focus.componentId?.trim();
  if (componentId) {
    const ids = componentNodes(index).get(componentId);
    if (ids?.length) return [...ids].sort()[0];
  }
  return null;
}

export interface SearchHit {
  id: string;
  node: GraphNode;
  /** 0 exact name, 1 name prefix, 2 name contains, 3 component id, 4 file path. */
  score: number;
}

export function searchNodes(
  input: MorphixGraph | GraphIndex,
  query: string,
  limit = 20,
): SearchHit[] {
  const index = asIndex(input);
  const q = query.trim().toLowerCase();
  if (!q) return [];
  const hits: SearchHit[] = [];
  for (const node of index.nodes.values()) {
    const name = node.name.toLowerCase();
    let score = -1;
    if (name === q) score = 0;
    else if (name.startsWith(q)) score = 1;
    else if (name.includes(q)) score = 2;
    else if (node.component?.toLowerCase().includes(q)) score = 3;
    else if (node.file?.toLowerCase().includes(q)) score = 4;
    if (score >= 0) hits.push({ id: node.id, node, score });
  }
  hits.sort(
    (a, b) =>
      a.score - b.score ||
      kindRank(a.node.kind) - kindRank(b.node.kind) ||
      a.node.name.localeCompare(b.node.name),
  );
  return hits.slice(0, limit);
}

export interface GraphHealth {
  counts: Record<string, number>;
  cycles: string[][];
  /** Tokens by number of distinct direct non-story dependents, most used first. */
  topTokens: Array<{ id: string; dependents: number }>;
  /** Tokens nobody reads. */
  unusedTokens: string[];
  /** Widgets that are not a manifest component (no `component`): helpers or missing `@Morphix`. */
  uncatalogedWidgets: string[];
  /** Manifest components with no story (by `component` or by an edge from a story to one of its nodes). */
  uncoveredComponents: string[];
  /** Manifest components whose nodes nothing but stories uses. */
  unusedComponents: string[];
  /** Files with resolution errors reported by the extractor (edges may be missing). */
  errors: number;
}

export function graphHealth(input: MorphixGraph | GraphIndex, topN = 5): GraphHealth {
  const index = asIndex(input);
  const counts: Record<string, number> = {};
  const tokens: Array<{ id: string; dependents: number }> = [];
  const uncatalogedWidgets: string[] = [];
  for (const node of index.nodes.values()) {
    counts[node.kind] = (counts[node.kind] ?? 0) + 1;
    if (node.kind === 'token') {
      const users = new Set<string>();
      for (const i of index.incoming.get(node.id) ?? []) {
        const from = index.edges[i].from;
        if (index.nodes.get(from)?.kind !== 'story') users.add(from);
      }
      tokens.push({ id: node.id, dependents: users.size });
    } else if (node.kind === 'widget' && !node.component) {
      uncatalogedWidgets.push(node.id);
    }
  }
  const name = (id: string) => index.nodes.get(id)?.name ?? id;
  const byName = (a: string, b: string) => name(a).localeCompare(name(b));

  const withStories = new Set<string>();
  for (const node of index.nodes.values()) {
    if (node.kind === 'story' && node.component) withStories.add(node.component);
  }
  const uncoveredComponents: string[] = [];
  const unusedComponents: string[] = [];
  for (const [component, ids] of componentNodes(index)) {
    const incoming = ids.flatMap((id) => (index.incoming.get(id) ?? []).map((i) => index.edges[i].from));
    const kindOf = (id: string) => index.nodes.get(id)?.kind;
    if (!withStories.has(component) && !incoming.some((from) => kindOf(from) === 'story')) {
      uncoveredComponents.push(component);
    }
    if (!incoming.some((from) => kindOf(from) !== 'story' && !ids.includes(from))) {
      unusedComponents.push(component);
    }
  }
  return {
    counts,
    cycles: findCycles(index, DEFAULT_VISIBLE_KINDS),
    topTokens: tokens
      .filter((t) => t.dependents > 0)
      .sort((a, b) => b.dependents - a.dependents || byName(a.id, b.id))
      .slice(0, topN),
    unusedTokens: tokens.filter((t) => t.dependents === 0).map((t) => t.id).sort(byName),
    uncatalogedWidgets: uncatalogedWidgets.sort(byName),
    uncoveredComponents: uncoveredComponents.sort(),
    unusedComponents: unusedComponents.sort(),
    errors: index.graph.errors ?? 0,
  };
}
