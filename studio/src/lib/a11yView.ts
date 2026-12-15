import type { A11yFindingJson, A11yNodeJson, A11yReport, A11yStoryJson } from '../types/morphix';

/** Surface the nodes were measured on (see a11y_runner.dart). */
export const A11Y_SURFACE = { width: 390, height: 844 };

export interface A11yReadingLine {
  /** 1-based position VoiceOver would swipe to. */
  position: number;
  text: string;
  /** 'new' when the Base did not read this line; null without a Base reading. */
  change: 'new' | null;
  /** Kinds of the findings that name this position. */
  problems: string[];
}

export interface A11yFindingRow extends A11yFindingJson {
  /** The same problem (kind + elements) was not in the Base reading. */
  isNew: boolean;
}

export interface A11yPanelModel {
  readingLocale?: string;
  /** Text scales read for the story, ascending. */
  scales: number[];
  scale: number;
  story: string;
  stories: string[];
  error?: string;
  lines: A11yReadingLine[];
  /** Base lines that disappeared in the Head. */
  removed: string[];
  findings: A11yFindingRow[];
  nodes: A11yNodeJson[];
  hasBase: boolean;
}

function storiesOf(report: A11yReport | null, component: string): A11yStoryJson[] {
  return report?.stories.filter((s) => s.component === component) ?? [];
}

function findStory(
  report: A11yReport | null,
  component: string,
  story: string,
  scale: number,
): A11yStoryJson | undefined {
  return storiesOf(report, component).find((s) => s.story === story && s.textScale === scale);
}

function identity(f: A11yFindingJson, story: A11yStoryJson): string {
  const names = (f.positions ?? []).map((p) => {
    const n = story.nodes[p - 1];
    return n ? `${n.label}/${[...(n.flags ?? [])].sort().join('+')}` : `#${p}`;
  });
  return `${f.kind}|${names.join('~')}`;
}

/**
 * Builds what the VoiceOver tab shows for one story at one text scale,
 * marking what is new against the Base reading. Null when the Head has no
 * reading for the component.
 */
export function a11yPanelModel(
  head: A11yReport | null,
  base: A11yReport | null,
  component: string,
  story: string,
  scale?: number,
): A11yPanelModel | null {
  const all = storiesOf(head, component);
  if (all.length === 0) return null;

  const stories = [...new Set(all.map((s) => s.story))];
  const chosenStory = stories.includes(story) ? story : stories[0];
  const ofStory = all.filter((s) => s.story === chosenStory);
  const scales = [...new Set(ofStory.map((s) => s.textScale))].sort((a, b) => a - b);
  const chosenScale = scale !== undefined && scales.includes(scale) ? scale : scales[0];
  const current = ofStory.find((s) => s.textScale === chosenScale);
  if (!current) return null;

  const baseStory = findStory(base, component, chosenStory, chosenScale);
  const hasBase = Boolean(baseStory && !baseStory.error);

  const baseLines = new Map<string, number>();
  for (const line of baseStory?.reading ?? []) {
    baseLines.set(line, (baseLines.get(line) ?? 0) + 1);
  }
  const headLines = new Map<string, number>();
  for (const line of current.reading) {
    headLines.set(line, (headLines.get(line) ?? 0) + 1);
  }

  const problemsAt = new Map<number, string[]>();
  for (const f of current.findings) {
    for (const p of f.positions ?? []) {
      problemsAt.set(p, [...(problemsAt.get(p) ?? []), f.kind]);
    }
  }

  const remaining = new Map(baseLines);
  const lines: A11yReadingLine[] = current.reading.map((text, i) => {
    let change: 'new' | null = null;
    if (hasBase) {
      const left = remaining.get(text) ?? 0;
      if (left > 0) remaining.set(text, left - 1);
      else change = 'new';
    }
    return { position: i + 1, text, change, problems: problemsAt.get(i + 1) ?? [] };
  });

  const removed: string[] = [];
  if (hasBase) {
    for (const [text, count] of remaining) {
      const stillThere = headLines.get(text) ?? 0;
      if (count > 0 && stillThere === 0) removed.push(text);
    }
  }

  const baseIds = new Set(
    (baseStory?.findings ?? []).map((f) => identity(f, baseStory as A11yStoryJson)),
  );
  const findings = current.findings.map((f) => ({
    ...f,
    isNew: hasBase && !baseIds.has(identity(f, current)),
  }));

  return {
    readingLocale: head?.readingLocale === 'pt-BR' || head?.readingLocale === 'en-US'
      ? head.readingLocale : undefined,
    scales,
    scale: chosenScale,
    story: chosenStory,
    stories,
    error: current.error,
    lines,
    removed,
    findings,
    nodes: current.nodes,
    hasBase,
  };
}

/** Findings of a component across every story and scale, for a tab badge. */
export function a11yFindingCount(report: A11yReport | null, component: string): number {
  return storiesOf(report, component).reduce((sum, s) => sum + s.findings.length, 0);
}

export function formatScale(scale: number): string {
  return `${Math.round(scale * 100)}%`;
}

export interface A11yMapBox {
  position: number;
  x: number;
  y: number;
  w: number;
  h: number;
  hasProblem: boolean;
}

/** Rects of the nodes as percentages of the surface, clamped to it. */
export function a11yMapBoxes(nodes: A11yNodeJson[], problems: Set<number>): A11yMapBox[] {
  const clamp = (v: number) => Math.min(100, Math.max(0, v));
  return nodes.map((n, i) => {
    const [l, t, w, h] = n.rect;
    const x = clamp((l / A11Y_SURFACE.width) * 100);
    const y = clamp((t / A11Y_SURFACE.height) * 100);
    return {
      position: i + 1,
      x,
      y,
      w: clamp(((l + w) / A11Y_SURFACE.width) * 100) - x,
      h: clamp(((t + h) / A11Y_SURFACE.height) * 100) - y,
      hasProblem: problems.has(i + 1),
    };
  });
}
