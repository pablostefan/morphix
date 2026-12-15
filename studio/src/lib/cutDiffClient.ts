import { compareCutFuzz } from './cutFuzz';
import type {
  ImpactCutComponentSnapshot,
  ImpactCutDiff,
  ImpactCutDiffComponent,
  ImpactCutDiffDependent,
  ImpactCutDiffToken,
  ImpactCutSnapshot,
  ImpactCutTokenSnapshot,
  ImpactRiskResult,
} from '../types/morphix';

export interface CutDiffClientOptions {
  mediumImpacted?: number;
  highImpacted?: number;
}

const DEFAULT_MEDIUM_IMPACTED = 5;
const DEFAULT_HIGH_IMPACTED = 25;
const MAX_BFS_DEPTH = 3;

function stableHashesJson(hashes: Record<string, string>): string {
  const keys = Object.keys(hashes).sort();
  return JSON.stringify(keys.map((k) => [k, hashes[k]]));
}

function compareText(a: string, b: string): number {
  const al = a.toLowerCase();
  const bl = b.toLowerCase();
  if (al < bl) return -1;
  if (al > bl) return 1;
  if (a < b) return -1;
  if (a > b) return 1;
  return 0;
}

function evaluateCutRisk(params: {
  removedComponents: number;
  internalImpacted: number;
  changedComponents: number;
  tokensChanged: number;
  mediumImpacted: number;
  highImpacted: number;
}): ImpactRiskResult {
  const highReasons: string[] = [];
  if (params.removedComponents > 0) {
    highReasons.push('removed_components');
  }
  if (params.internalImpacted >= params.highImpacted) {
    highReasons.push('impacted_high_threshold');
  }
  if (highReasons.length > 0) {
    return { level: 'high', reasons: highReasons };
  }

  const mediumReasons: string[] = [];
  if (params.internalImpacted >= params.mediumImpacted) {
    mediumReasons.push('impacted_medium_threshold');
  }
  if (params.changedComponents > 0) {
    mediumReasons.push('changed_components');
  }
  if (params.tokensChanged > 0) {
    mediumReasons.push('tokens_changed');
  }
  if (mediumReasons.length > 0) {
    return { level: 'medium', reasons: mediumReasons };
  }

  return { level: 'low', reasons: [] };
}

export function computeCutDiffClient(
  from: ImpactCutSnapshot | null,
  to: ImpactCutSnapshot,
  options?: CutDiffClientOptions,
): ImpactCutDiff {
  const mediumImpacted = options?.mediumImpacted ?? DEFAULT_MEDIUM_IMPACTED;
  const highImpacted = options?.highImpacted ?? DEFAULT_HIGH_IMPACTED;

  const fromCompById = new Map<string, ImpactCutComponentSnapshot>();
  for (const c of from?.components ?? []) {
    fromCompById.set(c.id, c);
  }
  const toCompById = new Map<string, ImpactCutComponentSnapshot>();
  for (const c of to.components) {
    toCompById.set(c.id, c);
  }

  const fromTokByKey = new Map<string, ImpactCutTokenSnapshot>();
  for (const t of from?.tokens ?? []) {
    fromTokByKey.set(t.name || t.id, t);
  }
  const toTokByKey = new Map<string, ImpactCutTokenSnapshot>();
  for (const t of to.tokens) {
    toTokByKey.set(t.name || t.id, t);
  }

  const changedCompMap = new Map<string, 'added' | 'modified' | 'removed'>();
  const changedCompMeta = new Map<string, ImpactCutComponentSnapshot>();

  if (from !== null) {
    for (const c of to.components) {
      const prev = fromCompById.get(c.id);
      if (!prev) {
        changedCompMap.set(c.id, 'added');
        changedCompMeta.set(c.id, c);
      } else if (
        stableHashesJson(prev.symbolHashes) !== stableHashesJson(c.symbolHashes) ||
        prev.storyCount !== c.storyCount
      ) {
        changedCompMap.set(c.id, 'modified');
        changedCompMeta.set(c.id, c);
      }
    }
    for (const prev of from.components) {
      if (!toCompById.has(prev.id)) {
        changedCompMap.set(prev.id, 'removed');
        changedCompMeta.set(prev.id, prev);
      }
    }
  } else {
    for (const c of to.components) {
      changedCompMap.set(c.id, 'added');
      changedCompMeta.set(c.id, c);
    }
  }

  const changedTokMap = new Map<string, 'added' | 'modified' | 'removed'>();
  const changedTokMeta = new Map<string, ImpactCutTokenSnapshot>();

  for (const t of to.tokens) {
    const key = t.name || t.id;
    const prev = fromTokByKey.get(key);
    if (!prev) {
      changedTokMap.set(key, 'added');
      changedTokMeta.set(key, t);
    } else if (prev.hash !== t.hash) {
      changedTokMap.set(key, 'modified');
      changedTokMeta.set(key, t);
    }
  }
  if (from !== null) {
    for (const prev of from.tokens) {
      const key = prev.name || prev.id;
      if (!toTokByKey.has(key)) {
        changedTokMap.set(key, 'removed');
        changedTokMeta.set(key, prev);
      }
    }
  }

  const reverseAdj = new Map<string, Set<string>>();
  for (const edge of to.edges) {
    let dependents = reverseAdj.get(edge.to);
    if (!dependents) {
      dependents = new Set<string>();
      reverseAdj.set(edge.to, dependents);
    }
    dependents.add(edge.from);
  }

  const impactedById = new Map<string, ImpactCutDiffDependent>();
  const impactedBySeed = new Map<string, Set<string>>();

  const walkSeed = (
    seedId: string,
    seedLabel: string,
    startKeys: string[],
  ): void => {
    const visited = new Set<string>(startKeys);
    const queue: Array<{ id: string; depth: number; chain: string[] }> =
      startKeys.map((id) => ({ id, depth: 0, chain: [seedLabel] }));

    let head = 0;
    while (head < queue.length) {
      const curr = queue[head++];
      if (curr.depth >= MAX_BFS_DEPTH) continue;
      const incoming = reverseAdj.get(curr.id);
      if (!incoming) continue;

      for (const nextId of incoming) {
        if (visited.has(nextId)) continue;
        visited.add(nextId);

        const meta = toCompById.get(nextId);
        const title = meta?.title ?? nextId;
        const nextDepth = curr.depth + 1;
        const nextChain = [title, ...curr.chain];

        if (!changedCompMap.has(nextId)) {
          let seedSet = impactedBySeed.get(seedId);
          if (!seedSet) {
            seedSet = new Set<string>();
            impactedBySeed.set(seedId, seedSet);
          }
          seedSet.add(nextId);

          const existing = impactedById.get(nextId);
          if (!existing) {
            impactedById.set(nextId, {
              id: nextId,
              title,
              kind: meta?.kind ?? 'widget',
              depth: nextDepth,
              via: [seedId],
              chain: nextChain,
            });
          } else {
            const nextVia = existing.via.includes(seedId)
              ? existing.via
              : [...existing.via, seedId].sort();
            if (nextDepth < existing.depth) {
              impactedById.set(nextId, {
                id: existing.id,
                title: existing.title,
                kind: existing.kind,
                depth: nextDepth,
                via: nextVia,
                chain: nextChain,
              });
            } else if (nextVia !== existing.via) {
              impactedById.set(nextId, {
                ...existing,
                via: nextVia,
              });
            }
          }
        }

        queue.push({ id: nextId, depth: nextDepth, chain: nextChain });
      }
    }
  };

  for (const [compId, change] of changedCompMap.entries()) {
    if (change === 'removed') continue;
    const meta = changedCompMeta.get(compId);
    walkSeed(compId, meta?.title ?? compId, [compId]);
  }

  for (const [tokKey, tokMeta] of changedTokMeta.entries()) {
    const startKeys = Array.from(
      new Set([tokMeta.name, tokMeta.id, tokKey].filter((k) => k.length > 0)),
    );
    walkSeed(tokKey, tokKey, startKeys);
  }

  const components: ImpactCutDiffComponent[] = Array.from(
    changedCompMap.entries(),
  )
    .map(([id, change]) => {
      const meta = changedCompMeta.get(id);
      return {
        id,
        title: meta?.title ?? id,
        kind: meta?.kind ?? 'component',
        change,
        impactedCount: impactedBySeed.get(id)?.size ?? 0,
        prs: [],
      };
    })
    .sort((a, b) => compareText(a.title, b.title));

  const tokens: ImpactCutDiffToken[] = Array.from(changedTokMap.entries())
    .map(([name, change]) => ({
      name,
      change,
      impactedCount: impactedBySeed.get(name)?.size ?? 0,
    }))
    .sort((a, b) => compareText(a.name, b.name));

  const impacted: ImpactCutDiffDependent[] = Array.from(
    impactedById.values(),
  ).sort((a, b) =>
    a.depth !== b.depth ? a.depth - b.depth : compareText(a.title, b.title),
  );

  const componentsAdded = components.filter((c) => c.change === 'added').length;
  const componentsModified = components.filter(
    (c) => c.change === 'modified',
  ).length;
  const componentsRemoved = components.filter(
    (c) => c.change === 'removed',
  ).length;

  const pageIds = new Set<string>();
  for (const c of components) {
    if (c.kind === 'page') pageIds.add(c.id);
  }
  for (const d of impacted) {
    if (d.kind === 'page') pageIds.add(d.id);
  }

  const risk = evaluateCutRisk({
    removedComponents: componentsRemoved,
    internalImpacted: impacted.length,
    changedComponents: components.length,
    tokensChanged: tokens.length,
    mediumImpacted,
    highImpacted,
  });

  return {
    fuzz: compareCutFuzz(from?.fuzz, to.fuzz),
    schemaVersion: 1,
    generatedAt: new Date().toISOString(),
    from: from
      ? { id: from.id, label: from.label, ref: from.ref, sha: from.sha }
      : null,
    to: { id: to.id, label: to.label, ref: to.ref, sha: to.sha },
    risk,
    summary: {
      commitsCount: null,
      prsCount: null,
      authorsCount: null,
      componentsAdded,
      componentsModified,
      componentsRemoved,
      tokensChanged: tokens.length,
      internalImpacted: impacted.length,
      pagesImpacted: pageIds.size,
      globalChange: false,
    },
    prs: [],
    components,
    tokens,
    impacted,
    globals: [],
    nonComponentFilesCount: 0,
  };
}
