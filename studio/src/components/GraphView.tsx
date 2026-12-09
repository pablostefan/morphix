import React from 'react';

import type { MorphixManifest, MorphixReview } from '../types/morphix';

/**
 * Contract between the Graph page (task S-A) and App.tsx (task S-B).
 * App lazy-loads this module (`React.lazy(() => import('./components/GraphView'))`),
 * so it must keep a default export. S-A replaces the placeholder body.
 */
export interface GraphViewProps {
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
  /** "Open in Review" / "Open story": leave the graph for that component. */
  onOpenComponent: (componentId: string, view: 'compare' | 'catalog') => void;
}

const GraphView: React.FC<GraphViewProps> = () => (
  <div className="graph-view graph-view-placeholder" />
);

export default GraphView;
