import { describe, expect, it } from 'vitest';

import {
  blastRadius,
  findCycles,
  graphHealth,
  indexGraph,
  layoutImpact,
  layoutGraph,
  prOverlay,
  resolveFocus,
  searchNodes,
} from '../graphLayout';
import { dsGraph, edge, id, node } from './dsGraph';
import type {
  GraphEdge,
  GraphNode,
  MorphixGraph,
  MorphixImpact,
  MorphixReview,
} from '../../types/morphix';

describe('indexGraph', () => {
  it('drops edges to unknown nodes and keeps the certain duplicate', () => {
    const graph = dsGraph();
    graph.edges.push(edge('DsCard', 'Missing'));
    graph.edges.push(edge('DsCard', 'DsBadge', 'uses', true), edge('DsCard', 'DsBadge'));
    const index = indexGraph(graph);
    expect(index.edges.some((e) => e.to === id('Missing'))).toBe(false);
    const cardBadge = index.edges.filter((e) => e.from === id('DsCard') && e.to === id('DsBadge'));
    expect(cardBadge).toHaveLength(1);
    expect(cardBadge[0].uncertain).toBe(false);
    const story = index.edges.filter((e) => e.from === id('dsButtonLongLabel'));
    expect(story).toHaveLength(1);
    expect(story[0].uncertain).toBe(false);
  });
});

describe('layoutGraph', () => {
  it('orders bands tokens → theme → widgets → stories and hides files', () => {
    const layout = layoutGraph(dsGraph());
    const layer = (name: string) => layout.byId.get(name.includes(':') ? name : id(name))!.layer;
    expect(layout.byId.has('package:ds/src/ds_card.dart')).toBe(false);
    expect(layer('DsSpacing')).toBe(0);
    expect(layer('DsRadius')).toBe(0);
    expect(layer('DsTheme')).toBe(1);
    expect(layer('morphix:theme')).toBe(2);
    expect(layer('_DsButtonState')).toBe(3);
    expect(layer('DsBadge')).toBe(3);
    expect(layer('DsButton')).toBe(4);
    expect(layer('DsCard')).toBe(5);
    expect(layer('dsButtonLongLabel')).toBe(6);
    expect(new Set(layout.nodes.map((n) => n.layer)).size).toBe(7);
    // Every edge flows left to right: dependency left of the dependent.
    expect(layout.edges.every((e) => !e.back)).toBe(true);
    for (const e of layout.edges) {
      const from = layout.byId.get(e.edge.from)!;
      const to = layout.byId.get(e.edge.to)!;
      expect(to.x + to.width).toBeLessThan(from.x);
      expect(e.path.startsWith(`M${to.x + to.width},`)).toBe(true);
    }
    expect(layout.width).toBeGreaterThan(0);
    expect(layout.height).toBeGreaterThan(0);
  });

  it('shows files when asked and filters kinds', () => {
    const withFiles = layoutGraph(dsGraph(), {
      kinds: ['token', 'widget', 'symbol', 'theme', 'story', 'file'],
    });
    expect(withFiles.byId.has('package:ds/src/ds_card.dart')).toBe(true);
    const tokensOnly = layoutGraph(dsGraph(), { kinds: ['token', 'widget'] });
    expect(tokensOnly.nodes.map((n) => n.node.name).sort()).toEqual(
      ['DsBadge', 'DsButton', 'DsCard', 'DsRadius', 'DsSpacing'],
    );
    // DsCard → DsButton still layers inside the widget band; no edges to hidden nodes.
    expect(tokensOnly.byId.get(id('DsCard'))!.layer).toBe(
      tokensOnly.byId.get(id('DsButton'))!.layer + 1,
    );
    expect(tokensOnly.edges.every((e) => tokensOnly.byId.has(e.edge.to))).toBe(true);
  });

  it('puts unknown kinds in the widget band', () => {
    const graph = dsGraph();
    graph.nodes.push(node('LoginPage', 'screen'));
    graph.edges.push(edge('LoginPage', 'DsCard'));
    const layout = layoutGraph(graph);
    const page = layout.byId.get(id('LoginPage'))!;
    expect(page.band).toBe(layout.byId.get(id('DsCard'))!.band);
    expect(page.layer).toBe(layout.byId.get(id('DsCard'))!.layer + 1);
  });

  it('returns an empty layout for an empty graph', () => {
    const layout = layoutGraph({ schemaVersion: 1, nodes: [], edges: [] });
    expect(layout.nodes).toEqual([]);
    expect(layout.edges).toEqual([]);
    expect(layout.width).toBe(0);
    expect(layout.height).toBe(0);
  });

  it('collapses cycles into one layer and flags back edges', () => {
    const graph: MorphixGraph = {
      schemaVersion: 1,
      nodes: [node('A', 'widget'), node('B', 'widget'), node('C', 'widget'), node('T', 'token'), node('S', 'widget')],
      edges: [edge('A', 'B'), edge('B', 'A'), edge('C', 'A'), edge('A', 'T', 'token'), edge('S', 'S')],
    };
    const layout = layoutGraph(graph);
    const l = (n: string) => layout.byId.get(id(n))!;
    expect(l('A').layer).toBe(l('B').layer);
    expect(l('C').layer).toBe(l('A').layer + 1);
    expect(l('T').layer).toBeLessThan(l('A').layer);
    expect(l('A').inCycle && l('B').inCycle && l('S').inCycle).toBe(true);
    expect(l('C').inCycle).toBe(false);
    expect(findCycles(graph).map((c) => c.length).sort()).toEqual([1, 2]);
    const back = layout.edges.filter((e) => e.back).map((e) => `${e.edge.from}>${e.edge.to}`);
    expect(back).toContain(`${id('A')}>${id('B')}`);
    expect(back).toContain(`${id('S')}>${id('S')}`);
  });

  it('flags edges against the band order as back edges', () => {
    const graph: MorphixGraph = {
      schemaVersion: 1,
      nodes: [node('T', 'token'), node('W', 'widget')],
      edges: [edge('T', 'W')],
    };
    const layout = layoutGraph(graph);
    expect(layout.byId.get(id('T'))!.layer).toBe(0);
    expect(layout.edges[0].back).toBe(true);
  });

  it('wraps a tall layer into sub-columns without overlaps', () => {
    const nodes = Array.from({ length: 25 }, (_, i) => node(`W${i}`, 'widget'));
    const layout = layoutGraph({ schemaVersion: 1, nodes, edges: [] }, { maxRowsPerColumn: 10 });
    const xs = new Set(layout.nodes.map((n) => n.x));
    expect(xs.size).toBe(3);
    const seen = new Set(layout.nodes.map((n) => `${n.x},${n.y}`));
    expect(seen.size).toBe(25);
    for (const n of layout.nodes) {
      expect(n.x + n.width).toBeLessThanOrEqual(layout.width);
      expect(n.y + n.height).toBeLessThanOrEqual(layout.height);
    }
  });

  it('reduces crossings with barycenter ordering', () => {
    // Tokens T0..T3 each used by one widget, listed so that alphabetical order crosses.
    const graph: MorphixGraph = {
      schemaVersion: 1,
      nodes: [
        node('A0', 'token'), node('A1', 'token'), node('A2', 'token'), node('A3', 'token'),
        node('W0', 'widget'), node('W1', 'widget'), node('W2', 'widget'), node('W3', 'widget'),
      ],
      edges: [edge('W0', 'A3'), edge('W1', 'A2'), edge('W2', 'A1'), edge('W3', 'A0')],
    };
    const layout = layoutGraph(graph);
    for (const e of layout.edges) {
      const from = layout.byId.get(e.edge.from)!;
      const to = layout.byId.get(e.edge.to)!;
      expect(from.y).toBe(to.y);
    }
  });
});

describe('layoutImpact', () => {
  function impactGraph(): MorphixGraph {
    return {
      schemaVersion: 1,
      nodes: [
        node('Focus', 'widget', { component: 'focus' }),
        node('DirectToken', 'token'),
        node('_DirectHelper', 'symbol'),
        node('DeepToken', 'token'),
        node('_DeepHelper', 'symbol'),
        node('SignupFlow', 'widget', { component: 'signup_flow' }),
        node('_SignupFlowState', 'symbol', { component: 'signup_flow' }),
        node('_Intermediate', 'symbol'),
        node('DeepConsumer', 'widget', { component: 'deep_consumer' }),
      ],
      edges: [
        edge('Focus', 'DirectToken'),
        edge('Focus', '_DirectHelper'),
        edge('_DirectHelper', 'DeepToken'),
        edge('_DirectHelper', '_DeepHelper'),
        edge('SignupFlow', 'Focus'),
        edge('_SignupFlowState', 'Focus'),
        edge('_Intermediate', 'Focus'),
        edge('DeepConsumer', '_Intermediate'),
      ],
    };
  }

  it('uses three fixed columns and summarizes indirect paths to visible cards', () => {
    const index = indexGraph(impactGraph());
    const radius = blastRadius(index, id('Focus'))!;
    const layout = layoutImpact(index, radius, false);
    const get = (name: string) => layout.byId.get(id(name))!;
    const focus = get('Focus');
    const directDependency = get('DirectToken');
    const impact = get('DeepConsumer');

    expect([directDependency.layer, focus.layer, impact.layer]).toEqual([0, 1, 2]);
    expect(focus.x - (directDependency.x + directDependency.width)).toBe(70);
    expect(impact.x - (focus.x + focus.width)).toBe(70);
    expect(new Set(layout.nodes.map((n) => `${n.x},${n.y}`)).size).toBe(layout.nodes.length);
    expect(layout.nodes.every((n) => n.width === 212 && n.height === 68)).toBe(true);

    // All indirect dependencies are hidden by default; direct technical nodes remain.
    expect(layout.byId.has(id('DeepToken'))).toBe(false);
    expect(layout.byId.has(id('_DeepHelper'))).toBe(false);
    expect(layout.byId.has(id('_DirectHelper'))).toBe(true);

    // DeepConsumer gets one focus-to-card summary edge even though its path passes through _Intermediate.
    const summary = layout.edges.find((e) => e.edge.from === id('DeepConsumer'))!;
    expect(summary.edge.to).toBe(id('Focus'));
    expect(summary.edge.uncertain).toBe(false);
    expect(radius.edges.has(summary.index)).toBe(true);
    expect(summary.back).toBe(false);
    expect(summary.path.startsWith(`M${focus.x + focus.width},`)).toBe(true);
    expect(summary.path).toContain(' C');
    expect(summary.path.endsWith(` ${impact.x - 8},${impact.y + impact.height / 2}`)).toBe(true);

    const dependencySummary = layout.edges.find((e) => e.edge.to === id('DirectToken'))!;
    expect(dependencySummary.edge.from).toBe(id('Focus'));
    expect(dependencySummary.path.startsWith(`M${directDependency.x + directDependency.width},`)).toBe(true);
    expect(dependencySummary.path.endsWith(` ${focus.x - 8},${focus.y + focus.height / 2}`)).toBe(true);
  });

  it('expands technical dependencies and prefers a component widget over its symbol', () => {
    const index = indexGraph(impactGraph());
    const radius = blastRadius(index, id('Focus'))!;
    const layout = layoutImpact(index, radius, true);

    expect(layout.byId.has(id('_DeepHelper'))).toBe(true);
    expect(layout.byId.has(id('DeepToken'))).toBe(true);
    expect(layout.byId.has(id('SignupFlow'))).toBe(true);
    expect(layout.byId.has(id('_SignupFlowState'))).toBe(false);
    expect(layout.edges.some((e) => e.edge.from === id('SignupFlow') && e.edge.to === id('Focus'))).toBe(true);
  });
});

describe('blastRadius', () => {
  it('highlights consumers of a token and stops at the global theme', () => {
    const radius = blastRadius(dsGraph(), id('DsSpacing'))!;
    const deps = radius.dependents;
    expect([...deps.keys()].sort()).toEqual(
      [id('DsButton'), id('DsCard'), id('DsTheme'), id('_DsButtonState'), id('dsButtonLongLabel')].sort(),
    );
    expect(deps.get(id('_DsButtonState'))!.depth).toBe(1);
    expect(deps.get(id('DsCard'))!.depth).toBe(1);
    expect(deps.get(id('DsButton'))!.depth).toBe(2);
    expect(deps.get(id('DsButton'))!.via).toEqual([id('_DsButtonState')]);
    expect(deps.get(id('DsTheme'))!.global).toBe(true);
    expect(radius.globals).toEqual([id('DsTheme')]);
    expect(deps.has('morphix:theme')).toBe(false);
    expect(deps.has(id('DsBadge'))).toBe(false);
    expect(radius.dependencies.size).toBe(0);
  });

  it('walks through globals when asked', () => {
    const radius = blastRadius(dsGraph(), id('DsSpacing'), { throughGlobals: true })!;
    expect(radius.dependents.has(id('DsBadge'))).toBe(true);
    expect(radius.dependents.get(id('DsBadge'))!.depth).toBe(3); // DsTheme → morphix:theme → DsBadge
  });

  it('expands from a selected global node', () => {
    const radius = blastRadius(dsGraph(), 'morphix:theme')!;
    expect(radius.dependents.has(id('DsBadge'))).toBe(true);
    expect(radius.dependencies.has(id('DsSpacing'))).toBe(true);
  });

  it('returns dependencies through the theme and respects maxDepth', () => {
    const radius = blastRadius(dsGraph(), id('DsCard'))!;
    expect(radius.dependencies.get(id('DsButton'))!.depth).toBe(1);
    expect(radius.dependencies.get(id('DsSpacing'))!.depth).toBe(1);
    expect(radius.dependencies.get(id('DsRadius'))!.depth).toBe(3);
    const shallow = blastRadius(dsGraph(), id('DsCard'), { maxDepth: 1 })!;
    expect(shallow.dependencies.has(id('DsRadius'))).toBe(false);
    expect(shallow.dependencies.has(id('DsButton'))).toBe(true);
  });

  it('marks nodes reachable only through uncertain edges and prefers certain paths', () => {
    const graph: MorphixGraph = {
      schemaVersion: 1,
      nodes: [node('X', 'widget'), node('A', 'widget'), node('B', 'widget'), node('C', 'widget'), node('D', 'widget')],
      edges: [
        edge('A', 'X', 'uses', true), // A reaches X only through an uncertain edge
        edge('B', 'X', 'uses', true), // B: uncertain at depth 1, certain at depth 2
        edge('C', 'X'),
        edge('B', 'C'),
        edge('D', 'A'), // D inherits the uncertainty of A
      ],
    };
    const radius = blastRadius(graph, id('X'))!;
    const r = (n: string) => radius.dependents.get(id(n))!;
    expect(r('A')).toMatchObject({ depth: 1, uncertain: true, via: [id('X')] });
    expect(r('B')).toMatchObject({ depth: 2, uncertain: false, via: [id('C')] });
    expect(r('C')).toMatchObject({ depth: 1, uncertain: false });
    expect(r('D')).toMatchObject({ depth: 2, uncertain: true, via: [id('A')] });
    const index = indexGraph(graph);
    const highlighted = [...radius.edges].map((i) => `${index.edges[i].from}>${index.edges[i].to}`);
    expect(highlighted).not.toContain(`${id('B')}>${id('X')}`);
    expect(highlighted).toContain(`${id('B')}>${id('C')}`);
    expect(highlighted).toContain(`${id('A')}>${id('X')}`);
  });

  it('terminates on cycles', () => {
    const graph: MorphixGraph = {
      schemaVersion: 1,
      nodes: [node('A', 'widget'), node('B', 'widget'), node('C', 'widget')],
      edges: [edge('A', 'B'), edge('B', 'C'), edge('C', 'A')],
    };
    const radius = blastRadius(graph, id('A'))!;
    expect(radius.dependents.get(id('C'))!.depth).toBe(1);
    expect(radius.dependents.get(id('B'))!.depth).toBe(2);
    expect(radius.dependents.has(id('A'))).toBe(false);
  });

  it('returns null for an unknown node', () => {
    expect(blastRadius(dsGraph(), 'nope')).toBeNull();
  });
});

describe('prOverlay', () => {
  const impact: MorphixImpact = {
    schemaVersion: 1,
    changed: [{ id: id('DsButton'), name: 'DsButton', kind: 'widget', change: 'modified', component: 'ds_button' }],
    dependents: [
      { id: id('DsCard'), name: 'DsCard', kind: 'widget', component: 'ds_card', depth: 1, path: ['DsCard', 'DsButton'], via: [id('DsButton')] },
      { id: id('dsButtonLongLabel'), name: 'dsButtonLongLabel', kind: 'story', depth: 1, path: [], via: [], uncertain: true },
    ],
    globals: [{ id: id('DsTheme'), name: 'DsTheme', reason: 'dependent', path: ['DsTheme'], components: ['ds_badge'] }],
  };

  it('colours nodes from impact.json', () => {
    const overlay = prOverlay(dsGraph(), impact, null);
    expect(overlay.source).toBe('impact');
    expect(overlay.status.get(id('DsButton'))).toBe('changed');
    expect(overlay.status.get(id('DsCard'))).toBe('dependent');
    expect(overlay.status.get(id('dsButtonLongLabel'))).toBe('uncertain');
    expect(overlay.status.get(id('DsTheme'))).toBe('global');
    expect(overlay.counts).toEqual({ changed: 1, dependent: 1, global: 1, uncertain: 1 });
    expect(overlay.globals).toHaveLength(1);
  });

  it('lets a global outrank changed when the theme itself changed', () => {
    const both: MorphixImpact = {
      ...impact,
      changed: [{ id: id('DsTheme'), name: 'DsTheme', kind: 'theme', change: 'modified' }],
    };
    expect(prOverlay(dsGraph(), both, null).status.get(id('DsTheme'))).toBe('global');
  });

  it('falls back to components.<id>.impact of the review', () => {
    const review: MorphixReview = {
      schemaVersion: 1,
      sha: 'a',
      baseSha: 'b',
      axes: { impact: { enabled: true } },
      components: {
        ds_button: { impact: { role: 'changed', via: [], path: ['DsButton'], depth: 0, visual: 'changed' } },
        ds_card: { impact: { role: 'dependent', via: ['ds_button'], depth: 1, uncertain: true } },
        ds_badge: { impact: { role: 'global' } },
        ds_ghost: { impact: { role: 'dependent' } },
        ds_plain: { impact: null },
      },
    };
    const overlay = prOverlay(dsGraph(), null, review);
    expect(overlay.source).toBe('review');
    // The widget stands for the component, not its State or stories.
    expect(overlay.status.get(id('DsButton'))).toBe('changed');
    expect(overlay.status.has(id('_DsButtonState'))).toBe(false);
    expect(overlay.status.has(id('dsButtonLongLabel'))).toBe(false);
    expect(overlay.status.get(id('DsCard'))).toBe('uncertain');
    expect(overlay.status.get(id('DsBadge'))).toBe('global');
    expect(overlay.visual.get(id('DsButton'))).toBe('changed');
  });

  it('keeps symbol-level data over the component summary', () => {
    const withComponents: MorphixImpact = {
      ...impact,
      components: { ds_card: { role: 'changed', via: [], path: [], depth: 0 } },
    };
    const overlay = prOverlay(dsGraph(), withComponents, null);
    expect(overlay.status.get(id('DsCard'))).toBe('dependent');
  });

  it('is empty without data', () => {
    const overlay = prOverlay(dsGraph(), null, null);
    expect(overlay.source).toBe('none');
    expect(overlay.status.size).toBe(0);
  });
});

describe('resolveFocus and searchNodes', () => {
  it('resolves symbol by id, exact name, case-insensitive name, then component', () => {
    const graph = dsGraph();
    expect(resolveFocus(graph, { symbol: id('DsCard') })).toBe(id('DsCard'));
    expect(resolveFocus(graph, { symbol: 'DsSpacing' })).toBe(id('DsSpacing'));
    expect(resolveFocus(graph, { symbol: 'dsspacing' })).toBe(id('DsSpacing'));
    expect(resolveFocus(graph, { symbol: 'Nope', componentId: 'ds_button' })).toBe(id('DsButton'));
    expect(resolveFocus(graph, { componentId: 'ds_missing' })).toBeNull();
    expect(resolveFocus(graph, {})).toBeNull();
  });

  it('ranks exact, prefix, substring, component and file matches', () => {
    const hits = searchNodes(dsGraph(), 'ds');
    expect(hits[0].score).toBe(1);
    expect(searchNodes(dsGraph(), 'DsCard')[0]).toMatchObject({ id: id('DsCard'), score: 0 });
    expect(searchNodes(dsGraph(), 'badge').map((h) => h.node.name)).toEqual(['DsBadge']);
    expect(searchNodes(dsGraph(), 'ds_card.dart')[0].node.kind).toBe('file');
    expect(searchNodes(dsGraph(), '  ')).toEqual([]);
    expect(searchNodes(dsGraph(), 'd', 2)).toHaveLength(2);
  });
});

describe('graphHealth and findCycles', () => {
  it('summarises kinds, token usage and uncatalogued widgets', () => {
    const graph = dsGraph();
    graph.nodes.push(node('DsUnused', 'token'), node('_Helper', 'widget'));
    const health = graphHealth(graph);
    expect(health.counts.widget).toBe(4);
    expect(health.counts.token).toBe(3);
    expect(health.topTokens[0]).toEqual({ id: id('DsSpacing'), dependents: 3 });
    expect(health.unusedTokens).toEqual([id('DsUnused')]);
    expect(health.uncatalogedWidgets).toEqual([id('_Helper')]);
    expect(health.cycles).toEqual([]);
    expect(health.errors).toBe(0);
  });

  it('reports components without stories and components only stories use', () => {
    const health = graphHealth(dsGraph());
    expect(health.uncoveredComponents).toEqual(['ds_badge', 'ds_card']);
    expect(health.unusedComponents).toEqual(['ds_badge', 'ds_card']);
    const used: MorphixGraph = {
      ...dsGraph(),
      nodes: [...dsGraph().nodes, node('DsScreen', 'widget', { component: 'ds_screen' })],
      edges: [...dsGraph().edges, edge('DsScreen', 'DsCard')],
    };
    expect(graphHealth(used).unusedComponents).toEqual(['ds_badge', 'ds_screen']);
  });

  it('lists cycles sorted by name', () => {
    const graph: MorphixGraph = {
      schemaVersion: 1,
      nodes: [node('B', 'widget'), node('A', 'widget'), node('C', 'widget')],
      edges: [edge('B', 'A'), edge('A', 'B'), edge('C', 'A')],
    };
    expect(findCycles(graph)).toEqual([[id('A'), id('B')]]);
  });
});

describe('performance', () => {
  function bigGraph(widgets: number): MorphixGraph {
    const nodes: GraphNode[] = [];
    const edges: GraphEdge[] = [];
    const tokens = Math.max(10, Math.round(widgets / 5));
    for (let t = 0; t < tokens; t++) nodes.push(node(`T${t}`, 'token'));
    nodes.push(node('Theme', 'theme', { global: true }));
    nodes.push({ id: 'morphix:theme', kind: 'theme', name: 'Theme.of(context)', global: true });
    edges.push(edge('morphix:theme', 'Theme', 'theme'));
    for (let t = 0; t < tokens; t += 3) edges.push(edge('Theme', `T${t}`, 'token'));
    let seed = 7;
    const rand = (n: number) => {
      seed = (seed * 1103515245 + 12345) % 2147483648;
      return seed % n;
    };
    for (let w = 0; w < widgets; w++) {
      nodes.push(node(`W${w}`, 'widget', { component: `w_${w}` }));
      nodes.push(node(`s${w}`, 'story', { component: `w_${w}` }));
      edges.push(edge(`s${w}`, `W${w}`));
      edges.push(edge(`W${w}`, 'morphix:theme', 'theme'));
      for (let k = 0; k < 3; k++) edges.push(edge(`W${w}`, `T${rand(tokens)}`, 'token'));
      // Composition: mostly earlier widgets, with a few cycles and uncertain edges.
      if (w > 0) edges.push(edge(`W${w}`, `W${rand(w)}`, 'uses', rand(10) === 0));
      if (w > 10 && rand(25) === 0) edges.push(edge(`W${rand(w)}`, `W${w}`));
    }
    return { schemaVersion: 1, nodes, edges };
  }

  it('lays out and highlights 200+ nodes well under 2 s', () => {
    const graph = bigGraph(120); // 24 tokens + 2 themes + 120 widgets + 120 stories = 266 nodes
    expect(graph.nodes.length).toBeGreaterThan(200);
    const start = performance.now();
    const index = indexGraph(graph);
    const layout = layoutGraph(index);
    const radius = blastRadius(index, id('T0'));
    const health = graphHealth(index);
    const elapsed = performance.now() - start;
    expect(layout.nodes).toHaveLength(graph.nodes.length);
    expect(radius!.dependents.size).toBeGreaterThan(0);
    expect(health.counts.widget).toBe(120);
    expect(elapsed).toBeLessThan(2000);
  });

  it('copes with a 5,000-node graph', () => {
    const graph = bigGraph(2400);
    const start = performance.now();
    const layout = layoutGraph(graph);
    blastRadius(layout.index, id('T1'), { throughGlobals: true });
    expect(performance.now() - start).toBeLessThan(2000);
    const positions = new Set(layout.nodes.map((n) => `${n.x},${n.y}`));
    expect(positions.size).toBe(layout.nodes.length);
  });
});
