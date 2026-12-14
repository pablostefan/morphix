import type {
  ComponentImpact,
  DeprecatedUsage,
  GraphEdge,
  GraphNode,
  ImpactChangedSymbol,
  ImpactDependent,
  ImpactGlobal,
  MorphixGraph,
  MorphixImpact,
} from '../types/morphix';
import { resolveBranchBaseUrl } from './iframeBridge';
import { fetchJsonSafe } from './manifestLoader';

function previewFileUrl(
  branchSlug: string,
  version: string,
  path: string,
  overrideUrl?: string,
): string {
  const baseUrl = resolveBranchBaseUrl(branchSlug, overrideUrl);
  const url = new URL(path, new URL(baseUrl, window.location.href));
  if (version && version !== 'latest') {
    url.searchParams.set('v', version);
  }
  return url.toString();
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

/**
 * Validates and normalizes a parsed graph.json. Returns null when the file is not
 * a schemaVersion 1 graph with a `nodes` array. Invalid nodes/edges are dropped,
 * duplicate node ids keep the first entry and a missing `edges` means no edges.
 */
export function normalizeGraph(raw: unknown): MorphixGraph | null {
  if (!isRecord(raw) || raw.schemaVersion !== 1 || !Array.isArray(raw.nodes)) {
    return null;
  }
  const seen = new Set<string>();
  const nodes: GraphNode[] = [];
  for (const item of raw.nodes) {
    if (!isRecord(item) || typeof item.id !== 'string' || item.id === '') continue;
    if (seen.has(item.id)) continue;
    seen.add(item.id);
    const node: GraphNode = {
      id: item.id,
      kind: typeof item.kind === 'string' ? item.kind : 'symbol',
      name: typeof item.name === 'string' && item.name ? item.name : item.id,
    };
    if (typeof item.file === 'string') node.file = item.file;
    if (typeof item.component === 'string') node.component = item.component;
    if (typeof item.hash === 'string') node.hash = item.hash;
    if (item.global === true) node.global = true;
    nodes.push(node);
  }
  const edges: GraphEdge[] = [];
  for (const item of Array.isArray(raw.edges) ? raw.edges : []) {
    if (!isRecord(item) || typeof item.from !== 'string' || typeof item.to !== 'string') {
      continue;
    }
    edges.push({
      from: item.from,
      to: item.to,
      kind: typeof item.kind === 'string' ? item.kind : 'uses',
      uncertain: item.uncertain === true,
    });
  }
  const deprecatedUsages: DeprecatedUsage[] = [];
  for (const item of Array.isArray(raw.deprecatedUsages) ? raw.deprecatedUsages : []) {
    if (!isRecord(item) || typeof item.from !== 'string' || typeof item.to !== 'string'
      || typeof item.symbol !== 'string' || typeof item.package !== 'string'
      || typeof item.module !== 'string' || typeof item.file !== 'string'
      || typeof item.line !== 'number' || typeof item.column !== 'number') continue;
    deprecatedUsages.push({
      from: item.from,
      to: item.to,
      symbol: item.symbol,
      package: item.package,
      module: item.module,
      file: item.file,
      line: item.line,
      column: item.column,
      ...(item.introduced === true ? { introduced: true } : {}),
    });
  }
  return {
    schemaVersion: 1,
    sha: typeof raw.sha === 'string' ? raw.sha : undefined,
    analyzer: typeof raw.analyzer === 'string' ? raw.analyzer : undefined,
    package: typeof raw.package === 'string' ? raw.package : undefined,
    errors: typeof raw.errors === 'number' ? raw.errors : undefined,
    deprecatedUsages: Array.isArray(raw.deprecatedUsages) ? deprecatedUsages : undefined,
    addedDeprecatedUsageCount: typeof raw.addedDeprecatedUsageCount === 'number' ? raw.addedDeprecatedUsageCount : undefined,
    analyzedPackages: Array.isArray(raw.analyzedPackages) ? strings(raw.analyzedPackages) : undefined,
    skippedPackages: Array.isArray(raw.skippedPackages) ? strings(raw.skippedPackages) : undefined,
    nodes,
    edges,
  };
}

/** `morphix-graph/graph.json` of a branch preview; null when absent (old preview, graph off) or invalid. */
export async function fetchGraph(
  branchSlug: string,
  version: string,
  overrideUrl?: string,
): Promise<MorphixGraph | null> {
  const parsed = await fetchJsonSafe<unknown>(
    previewFileUrl(branchSlug, version, 'morphix-graph/graph.json', overrideUrl),
  );
  return normalizeGraph(parsed);
}

const strings = (value: unknown): string[] =>
  Array.isArray(value) ? value.filter((v): v is string => typeof v === 'string') : [];

const records = (value: unknown): Array<Record<string, unknown>> =>
  Array.isArray(value) ? value.filter(isRecord) : [];

const hasId = (item: Record<string, unknown>): item is Record<string, unknown> & { id: string } =>
  typeof item.id === 'string' && item.id !== '';

const nameOf = (item: Record<string, unknown> & { id: string }) =>
  typeof item.name === 'string' && item.name ? item.name : item.id;

/**
 * Validates and normalizes a parsed impact.json. Returns null when it is not a
 * schemaVersion 1 object. Items without a string `id` are dropped and missing or
 * mistyped fields get the same defaults the Studio relies on (empty lists, depth 1).
 */
export function normalizeImpact(raw: unknown): MorphixImpact | null {
  if (!isRecord(raw) || raw.schemaVersion !== 1) return null;
  const changed: ImpactChangedSymbol[] = records(raw.changed)
    .filter(hasId)
    .map((item) => {
      const symbol: ImpactChangedSymbol = {
        id: item.id,
        name: nameOf(item),
        kind: typeof item.kind === 'string' ? item.kind : 'symbol',
        change:
          item.change === 'added' || item.change === 'removed' || item.change === 'file'
            ? item.change
            : 'modified',
      };
      if (typeof item.file === 'string') symbol.file = item.file;
      if (typeof item.component === 'string') symbol.component = item.component;
      return symbol;
    });
  const dependents: ImpactDependent[] = records(raw.dependents)
    .filter(hasId)
    .map((item) => {
      const dependent: ImpactDependent = {
        id: item.id,
        name: nameOf(item),
        kind: typeof item.kind === 'string' ? item.kind : 'symbol',
        depth: typeof item.depth === 'number' ? item.depth : 1,
        path: strings(item.path),
        via: strings(item.via),
      };
      if (typeof item.component === 'string') dependent.component = item.component;
      if (item.uncertain === true) dependent.uncertain = true;
      return dependent;
    });
  const globals: ImpactGlobal[] = records(raw.globals)
    .filter(hasId)
    .map((item) => {
      const global: ImpactGlobal = {
        id: item.id,
        name: nameOf(item),
        reason: item.reason === 'changed' ? 'changed' : 'dependent',
        path: strings(item.path),
        components: strings(item.components),
      };
      if (Array.isArray(item.feeders)) global.feeders = strings(item.feeders);
      return global;
    });
  let components: Record<string, ComponentImpact> | undefined;
  if (isRecord(raw.components)) {
    components = {};
    for (const [id, value] of Object.entries(raw.components)) {
      if (isRecord(value)) components[id] = value as unknown as ComponentImpact;
    }
  }
  return {
    schemaVersion: 1,
    baseAvailable: typeof raw.baseAvailable === 'boolean' ? raw.baseAvailable : undefined,
    maxDepth: typeof raw.maxDepth === 'number' ? raw.maxDepth : undefined,
    changed,
    dependents,
    globals,
    components,
  };
}

/** `morphix-graph/impact.json` of a PR preview; null when absent or invalid. */
export async function fetchImpact(
  branchSlug: string,
  version: string,
  overrideUrl?: string,
): Promise<MorphixImpact | null> {
  const parsed = await fetchJsonSafe<unknown>(
    previewFileUrl(branchSlug, version, 'morphix-graph/impact.json', overrideUrl),
  );
  return normalizeImpact(parsed);
}
