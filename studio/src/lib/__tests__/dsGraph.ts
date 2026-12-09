import type { GraphEdge, GraphNode, MorphixGraph } from '../../types/morphix';

export const P = 'package:ds/src';

export function node(name: string, kind: string, extra: Partial<GraphNode> = {}): GraphNode {
  return { id: `${P}#${name}`, kind, name, ...extra };
}

export function edge(from: string, to: string, kind = 'uses', uncertain = false): GraphEdge {
  return { from: id(from), to: id(to), kind, uncertain };
}

export const id = (name: string) => (name.includes(':') ? name : `${P}#${name}`);

/** Same shape as the dogfooding DS: tokens, theme, ambient theme, widgets, stories. */
export function dsGraph(): MorphixGraph {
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
      edge('dsButtonLongLabel', 'DsButton', 'uses', true),
    ],
  };
}

