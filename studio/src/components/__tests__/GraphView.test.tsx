import { renderToStaticMarkup } from 'react-dom/server';
import { describe, expect, it } from 'vitest';

import { GraphPanel, type GraphPanelProps } from '../GraphView';
import { PT } from '../../lib/pt';
import type { GraphEdge, GraphNode, MorphixGraph, MorphixImpact } from '../../types/morphix';

const P = 'package:ds/src';
const id = (name: string) => (name.includes(':') ? name : `${P}#${name}`);

function node(name: string, kind: string, extra: Partial<GraphNode> = {}): GraphNode {
  return { id: id(name), kind, name, ...extra };
}

function edge(from: string, to: string, kind = 'uses'): GraphEdge {
  return { from: id(from), to: id(to), kind };
}

function dsGraph(): MorphixGraph {
  return {
    schemaVersion: 1,
    nodes: [
      node('DsSpacing', 'token'),
      node('DsRadius', 'token'),
      node('DsTheme', 'theme', { global: true }),
      { id: 'morphix:theme', kind: 'theme', name: 'Theme.of(context)', global: true },
      node('DsButton', 'widget', { component: 'ds_button' }),
      node('_DsButtonState', 'symbol', { component: 'ds_button' }),
      node('DsBadge', 'widget', { component: 'ds_badge' }),
      node('DsCard', 'widget', { component: 'ds_card' }),
      node('dsButtonLongLabel', 'story', { component: 'ds_button' }),
      { id: 'package:ds/src/ds_card.dart', kind: 'file', name: 'ds_card.dart', file: 'lib/ds_card.dart' },
    ],
    edges: [
      edge('DsTheme', 'DsSpacing', 'token'),
      edge('DsTheme', 'DsRadius', 'token'),
      edge('morphix:theme', 'DsTheme', 'theme'),
      edge('DsButton', '_DsButtonState'),
      edge('_DsButtonState', 'DsSpacing', 'token'),
      edge('_DsButtonState', 'morphix:theme', 'theme'),
      edge('DsBadge', 'morphix:theme', 'theme'),
      edge('DsCard', 'DsButton'),
      edge('DsCard', 'DsSpacing', 'token'),
      edge('DsCard', 'morphix:theme', 'theme'),
      edge('dsButtonLongLabel', 'DsButton'),
    ],
  };
}

function render(overrides: Partial<GraphPanelProps> = {}): string {
  return renderToStaticMarkup(
    <GraphPanel
      graph={dsGraph()}
      impact={null}
      loading={false}
      manifest={null}
      review={null}
      focusComponentId=""
      focusSymbol=""
      onFocusChange={() => undefined}
      onOpenComponent={() => undefined}
      {...overrides}
    />,
  );
}

/** Class list of the node `<g>` with this `data-node-id`. */
function classesOf(html: string, nodeId: string): string {
  const match = new RegExp(`class="([^"]*)" data-node-id="${nodeId.replace(/[$()]/g, '\\$&')}"`).exec(html);
  return match ? match[1] : '';
}

describe('GraphPanel', () => {
  it('shows the empty state when there is no graph', () => {
    const html = render({ graph: null });
    expect(html).toContain(PT['No graph for this preview']);
    expect(html).toContain('<code>graph.enabled</code>');
    expect(html).toContain('<code>morphix-graph/graph.json</code>');
  });

  it('shows the loading text while fetching', () => {
    expect(render({ graph: null, loading: true })).toContain(PT['Loading graph…']);
  });

  it('draws one node per visible node and none for files', () => {
    const html = render();
    const ids = [...html.matchAll(/data-node-id="([^"]+)"/g)].map((m) => m[1]);
    expect(ids).toHaveLength(9);
    expect(ids).not.toContain('package:ds/src/ds_card.dart');
    expect(new Set(ids).size).toBe(9);
  });

  it('highlights the blast radius of the focused symbol', () => {
    const html = render({ focusSymbol: 'DsSpacing' });
    expect(classesOf(html, id('DsSpacing'))).toContain('selected');
    expect(classesOf(html, id('DsCard'))).toContain('dependent');
    expect(classesOf(html, id('DsButton'))).toContain('dependent');
    expect(classesOf(html, id('DsTheme'))).toContain('global');
    expect(classesOf(html, id('DsBadge'))).toContain('dimmed');
    expect(classesOf(html, id('DsCard'))).not.toContain('dimmed');
  });

  it('colours nodes with the PR impact', () => {
    const impact: MorphixImpact = {
      schemaVersion: 1,
      changed: [{ id: id('DsButton'), name: 'DsButton', kind: 'widget', change: 'modified' }],
      dependents: [],
      globals: [],
    };
    const html = render({ impact });
    expect(classesOf(html, id('DsButton'))).toContain('pr-changed');
    expect(html).toContain(PT['PR impact']);
    expect(render()).not.toContain(PT['PR impact']);
  });

  it('warns about a symbol that is not in the graph and selects nothing', () => {
    const html = render({ focusSymbol: 'Nope' });
    expect(html).toContain(PT['“{name}” is not in this graph'].replace('{name}', 'Nope'));
    expect(html).not.toContain('selected');
  });
});
