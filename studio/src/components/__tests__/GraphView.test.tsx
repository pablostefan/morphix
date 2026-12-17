import { renderToStaticMarkup } from 'react-dom/server';
import { describe, expect, it, vi } from 'vitest';

import { GraphPanel, type GraphPanelProps } from '../GraphView';
import { I18nProvider, type Lang } from '../../lib/i18n';
import { PT } from '../../lib/pt';
import { dsGraph, id } from '../../lib/__tests__/dsGraph';
import type { ImpactVisual, MorphixImpact } from '../../types/morphix';

function render(overrides: Partial<GraphPanelProps> = {}, lang?: Lang): string {
  const panel = (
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
    />
  );
  if (!lang) return renderToStaticMarkup(panel);
  vi.stubGlobal('window', { location: { search: '?lang=' + lang } });
  try {
    return renderToStaticMarkup(<I18nProvider>{panel}</I18nProvider>);
  } finally {
    vi.unstubAllGlobals();
  }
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
    expect(classesOf(html, id('DsBadge'))).toBe('');
    expect(classesOf(html, id('DsCard'))).not.toContain('dimmed');
  });

  it('keeps the selected node’s visible label and describes the full truncated name', () => {
    const graph = dsGraph();
    const name = 'LongComponentNameVariant';
    Object.assign(graph.nodes.find(node => node.name === 'DsSpacing')!, { name, file: 'lib/tokens.dart' });
    const html = render({ graph, focusSymbol: name });
    expect(classesOf(html, id('DsSpacing'))).toContain('selected');
    expect(html).toContain('aria-label="LongComponentName…, Token"');
    expect(html).toContain('aria-description="LongComponentNameVariant"');
    expect(html).toContain('<title>LongComponentNameVariant (lib/tokens.dart)</title>');
  });

  it('summarizes catalog screens and flows without counting their State twice', () => {
    const entry = (id: string, category: string, kind?: string) => ({
      id, kind, category, title: id, description: '', tags: [], sourcePaths: [], previewFiles: [], stories: [],
    });
    const html = render({
      focusSymbol: 'DsSpacing',
      manifest: { schemaVersion: 1, components: [entry('ds_button', 'Flows', 'page'), entry('ds_card', 'Pages', 'page')] },
    });
    expect(html).toContain('<strong>1</strong>Fluxo<');
    expect(html).toContain('<strong>1</strong>Tela<');
    expect(html).not.toContain('<strong>0</strong>Componentes');
    expect(html).toContain('aria-label="Comparar DsCard, Tela"');
    expect(html).toContain(PT['Full graph']);
    expect(html).toContain(PT['Potential impact']);
  });

  it.each([
    ['changed', 'Pixels alterados', 'Pixels changed'],
    ['same', 'Sem mudança visual', 'No visual change'],
    ['unverified', 'Não comparado', 'Not compared'],
    ['unexpected', 'Alterado sem aresta no grafo', 'Changed without a graph edge'],
    ['future-status', 'future-status', 'future-status'],
  ])('localizes the selected visual status %s in both languages', (visual, pt, en) => {
    const impact: MorphixImpact = {
      schemaVersion: 1, changed: [], dependents: [], globals: [],
      components: { ds_button: { role: 'changed', visual: visual as ImpactVisual } },
    };
    const props = { focusSymbol: 'DsButton', impact };
    expect(render(props, 'pt')).toContain('Visual: ' + pt);
    expect(render(props, 'en')).toContain('Visual: ' + en);
  });

  it('explains an isolated selection without empty counters or lists', () => {
    const html = render({ graph: { ...dsGraph(), edges: [] }, focusSymbol: 'DsButton' }, 'en');
    expect(html).toContain('No other components, screens or flows');
    expect(html).not.toContain('Used by (0)');
    expect(html).not.toContain('<strong>0</strong>');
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

  it('lists components without stories and uses singular labels', () => {
    const html = render();
    expect(html).toContain('2 componentes sem stories: ds_badge, ds_card');
    expect(html).toContain('0 tokens sem uso');
    expect(render({ focusSymbol: 'DsSpacing' })).toContain('aria-pressed="true"');
  });

  it('groups deprecated usages by module and shows their locations and analysis coverage', () => {
    const html = render({
      graph: {
        ...dsGraph(),
        deprecatedUsages: [
          { from: id('DsCard'), to: id('DsButton'), symbol: 'DsButton.old', package: 'ds', module: 'cards', file: 'lib/card.dart', line: 12, column: 4, introduced: true },
          { from: id('DsBadge'), to: id('DsButton'), symbol: 'DsButton.old', package: 'ds', module: 'badges', file: 'lib/badge.dart', line: 8, column: 2 },
          { from: id('DsCard'), to: id('DsButton'), symbol: 'DsButton.old', package: 'ds', module: 'cards', file: 'lib/card.dart', line: 19, column: 4 },
        ],
        analyzedPackages: ['ds', 'tokens'],
        skippedPackages: ['legacy'],
        errors: 1,
        addedDeprecatedUsageCount: 2,
      },
    });
    expect(html).toContain(PT['Deprecated usages across the project']);
    expect(html).toContain('>cards</span><span class="graph-muted">2</span>');
    expect(html).toContain('>badges</span><span class="graph-muted">1</span>');
    expect(html).toContain('lib/card.dart:12:4');
    expect(html).toContain('DsButton.old');
    expect(html).toContain(PT['New in PR']);
    expect(html).toContain(PT['Analysis incomplete']);
    expect(html).toContain(PT['Analysis covers {n} packages'].replace('{n}', '2'));
    expect(html).toContain(PT['{n} skipped packages'].replace('{n}', '1'));
    expect(html).toContain(PT['{n} analysis errors'].replace('{n}', '1'));
    expect(html).toContain(PT['+{n} usages compared with base'].replace('{n}', '2'));
    expect(html).toContain(PT['Package {name}'].replace('{name}', 'ds'));
  });

  it('keeps old graphs free of the deprecated usages panel', () => {
    expect(render()).not.toContain(PT['Deprecated usages across the project']);
  });

  it('says so when every node type is switched off, not that the graph is empty', () => {
    expect(render({ graph: { schemaVersion: 1, nodes: [], edges: [] } })).toContain(PT['The graph is empty']);
  });
});
