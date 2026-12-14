import type { ManifestComponent, ManifestStory } from '../types/morphix';

export function isFlow(component: ManifestComponent | null | undefined) {
  return component?.kind === 'page' && component.tags?.includes('morphix:flow') && component.stories.length > 1;
}

type Step = ManifestStory & { change?: 'new-step' | 'removed-step' };

// The first story starts the interactive flow. Subsequent stories are entry points.
export function flowSteps(component: ManifestComponent | null, base?: ManifestComponent) {
  if (!component || !isFlow(component)) return null;
  const [start, ...current] = component.stories;
  const navigation: Step = base && base.stories[0]?.id !== start.id
    ? { ...start, change: 'new-step' }
    : start;
  const previous = base && isFlow(base) ? base.stories.slice(1) : [];
  const steps: Step[] = current.map(step =>
    base && !previous.some(old => old.id === step.id) ? { ...step, change: 'new-step' } : step,
  );
  for (const old of previous) {
    if (!component.stories.some(story => story.id === old.id)) {
      steps.push({ ...old, change: 'removed-step' });
    }
  }
  return { navigation, steps };
}
