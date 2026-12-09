// G2 of docs/plans/impact-graph.md: the Impact tab of the Inspector and the impact badge of
// the ComponentSidebar, from `components.<id>.impact` of morphix-review.json.
// Pure functions; the labels are English source strings for `t()` (entries in pt.ts).

import type {
  ComponentImpact,
  ImpactRole,
  ImpactVisual,
  MorphixReview,
} from '../types/morphix';

/** Badge and row colors, from the strongest signal down. */
export type ImpactTone = 'danger' | 'warning' | 'neutral' | 'muted';

const ROLES: readonly string[] = ['changed', 'dependent', 'global', 'none'];
const VISUALS: readonly string[] = ['changed', 'same', 'unverified', 'unexpected'];

/** Label of each `visual` value. */
export const VISUAL_LABEL: Record<ImpactVisual, string> = {
  changed: 'Pixels changed',
  same: 'No visual change',
  unverified: 'Not compared',
  unexpected: 'Changed without a graph edge',
};

/** Label of each role. */
export const ROLE_LABEL: Record<ImpactRole, string> = {
  changed: 'Changed in this PR',
  dependent: 'Depends on a change',
  global: 'Reached by a global change',
  none: 'Not linked to the change',
};

/**
 * `unexpected` is the strongest regression signal; an expected pixel change asks for a look;
 * a verified "no change" is neutral; "not compared" is muted.
 */
export function visualTone(visual: ImpactVisual | null | undefined): ImpactTone {
  switch (visual) {
    case 'unexpected':
      return 'danger';
    case 'changed':
      return 'warning';
    case 'same':
      return 'neutral';
    default:
      return 'muted';
  }
}

/** The `impact` of a review entry, or null when absent or malformed (never throws). */
export function readImpact(value: unknown): ComponentImpact | null {
  if (typeof value !== 'object' || value === null) return null;
  const v = value as Partial<ComponentImpact>;
  if (typeof v.role !== 'string' || !ROLES.includes(v.role)) return null;
  const strings = (x: unknown) =>
    Array.isArray(x) ? x.filter((s): s is string => typeof s === 'string') : [];
  return {
    role: v.role,
    via: strings(v.via),
    path: strings(v.path),
    depth: typeof v.depth === 'number' ? v.depth : 0,
    uncertain: v.uncertain === true,
    ...(typeof v.visual === 'string' && VISUALS.includes(v.visual) ? { visual: v.visual } : {}),
    ...(Array.isArray(v.dependents) ? { dependents: strings(v.dependents) } : {}),
  };
}

export interface ImpactDependentRow {
  id: string;
  title: string;
  visual: ImpactVisual | null;
  tone: ImpactTone;
}

export interface ImpactPanelModel {
  role: ImpactRole;
  roleLabel: string;
  visual: ImpactVisual | null;
  visualLabel: string | null;
  tone: ImpactTone;
  /** Causes, as titles when they are components (`DsButton`), else symbol names (`DsSpacing`). */
  via: string[];
  /** From this component to the change, e.g. `['DsCard', 'DsButton']`. */
  path: string[];
  depth: number;
  uncertain: boolean;
  /** For a changed component: who depends on it, strongest visual signal first. */
  dependents: ImpactDependentRow[];
}

const VISUAL_RANK: Record<ImpactVisual, number> = {
  unexpected: 0,
  changed: 1,
  unverified: 2,
  same: 3,
};

/**
 * Model of the Inspector "Impact" tab for `componentId`. Null when the review has no impact
 * for it (graph off, preview before G1, component outside the impact): the tab is hidden then.
 */
export function impactPanelModel(
  review: MorphixReview | null | undefined,
  componentId: string,
  titles: Record<string, string> = {},
): ImpactPanelModel | null {
  const impact = readImpact(review?.components?.[componentId]?.impact);
  if (!impact) return null;
  const title = (id: string) => titles[id] ?? id;
  const visual = impact.visual ?? null;

  let dependentIds: string[] = [];
  if (impact.role === 'changed') {
    dependentIds = impact.dependents ?? [];
    if (dependentIds.length === 0) {
      for (const [id, entry] of Object.entries(review?.components ?? {})) {
        const other = readImpact(entry?.impact);
        if (id !== componentId && other?.role === 'dependent' && other.via?.includes(componentId)) {
          dependentIds.push(id);
        }
      }
    }
  }
  const dependents = [...new Set(dependentIds)]
    .map((id) => {
      const v = readImpact(review?.components?.[id]?.impact)?.visual ?? null;
      return { id, title: title(id), visual: v, tone: visualTone(v) };
    })
    .sort(
      (a, b) =>
        (a.visual ? VISUAL_RANK[a.visual] : 2) - (b.visual ? VISUAL_RANK[b.visual] : 2) ||
        a.title.localeCompare(b.title),
    );

  return {
    role: impact.role,
    roleLabel: ROLE_LABEL[impact.role],
    visual,
    visualLabel: visual ? VISUAL_LABEL[visual] : null,
    tone: visualTone(visual),
    via: (impact.via ?? []).map(title),
    path: impact.path ?? [],
    depth: impact.depth ?? 0,
    uncertain: impact.uncertain === true,
    dependents,
  };
}

export interface ImpactBadge {
  /** English source string for `t()`. */
  label: string;
  params?: Record<string, string>;
  tone: ImpactTone;
  /** Full text for the tooltip (`title`), untranslated names included. */
  hint?: string;
}

const MAX_BADGE_NAMES = 2;

/**
 * Sidebar badge for a component: "No graph edge" (danger) for a change without an edge,
 * "via DsButton" / "maybe via DsButton" for a dependent, "Global change" for a global reader,
 * colored by the visual cross-check. Null for a changed component (the row already says it)
 * and when there is no impact.
 */
export function impactBadge(
  value: ComponentImpact | null | undefined,
  titles: Record<string, string> = {},
): ImpactBadge | null {
  const impact = readImpact(value);
  if (!impact) return null;
  const tone = visualTone(impact.visual);
  switch (impact.role) {
    case 'none':
      return impact.visual === 'unexpected'
        ? { label: 'No graph edge', tone: 'danger', hint: VISUAL_LABEL.unexpected }
        : null;
    case 'global':
      return { label: 'Global change', tone, hint: (impact.via ?? []).join(', ') || undefined };
    case 'dependent': {
      const names = (impact.via ?? []).map((id) => titles[id] ?? id);
      if (names.length === 0) return null;
      const shown = names.slice(0, MAX_BADGE_NAMES).join(', ');
      const more = names.length > MAX_BADGE_NAMES ? ` +${names.length - MAX_BADGE_NAMES}` : '';
      return {
        label: impact.uncertain ? 'maybe via {names}' : 'via {names}',
        params: { names: `${shown}${more}` },
        tone,
        hint: (impact.path ?? []).join(' → ') || undefined,
      };
    }
    default:
      return null;
  }
}
