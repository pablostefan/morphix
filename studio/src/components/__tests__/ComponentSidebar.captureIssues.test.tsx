import { renderToStaticMarkup } from 'react-dom/server';
import { describe, expect, it } from 'vitest';
import { ComponentSidebar } from '../ComponentSidebar';
import { Inspector } from '../Inspector';
import type { ComponentWithDiff } from '../../lib/manifestLoader';

describe('ComponentSidebar capture diagnostics', () => {
  it('keeps unchanged items in changed review and replaces the zero-diff badge', () => {
    const item: ComponentWithDiff = {
      component: {
        id: 'button',
        title: 'Button',
        description: '',
        category: 'Actions',
        tags: [],
        sourcePaths: [],
        previewFiles: [],
        stories: [{ id: 'default', name: 'Default' }],
      },
      status: 'unchanged',
      inBase: true,
      inHead: true,
      visualDiff: {
        status: 'unchanged',
        maxDiffPercent: 0,
        changedStories: 0,
        totalStories: 1,
        stories: { default: { status: 'unchanged', diffPixels: 0, totalPixels: 100, diffPercent: 0, width: 10, height: 10 } },
      },
      captureIssues: [{
        componentId: 'button',
        storyId: 'default',
        theme: 'light',
        side: 'head',
        reason: 'empty',
      }],
    };

    const markup = renderToStaticMarkup(
      <ComponentSidebar
        open
        view="compare"
        items={[item]}
        selectedComponentId="button"
        selectedStoryId="default"
        reviewedIds={new Set()}
        requested={new Set()}
        pending={new Set()}
        onSelectComponent={() => undefined}
        onShowRequests={() => undefined}
        onToggleReviewed={() => undefined}
      />,
    );

    expect(markup).toContain('capture-issue-badge');
    expect(markup).toContain('Verificar captura');
    expect(markup).not.toContain('diff-pct-button');
    expect(markup).toContain('nav-story-button-default');
  });

  it('explains the affected capture side, theme, and reason in the detail', () => {
    const item: ComponentWithDiff = {
      component: {
        id: 'button',
        title: 'Button',
        description: '',
        category: 'Actions',
        tags: [],
        sourcePaths: [],
        previewFiles: [],
        stories: [{ id: 'default', name: 'Default' }],
      },
      status: 'unchanged',
      inBase: true,
      inHead: true,
    };
    const markup = renderToStaticMarkup(
      <Inspector
        view="compare"
        tab="changes"
        entry={item}
        storyId="default"
        stageTheme="light"
        diffReport={{ captureIssues: [{
          componentId: 'button',
          storyId: 'default',
          theme: 'dark',
          side: 'head',
          reason: 'notReady',
        }] } as never}
        knobs={[]}
        knobValues={{}}
        review={null}
        titles={{}}
        onChangeTab={() => undefined}
        onSelectStory={() => undefined}
        onKnobChange={() => undefined}
        onKnobsReset={() => undefined}
        onClose={() => undefined}
      />,
    );

    expect(markup).toContain('Comparação inconclusiva');
    expect(markup).toContain('Depois · Escuro · Prévia não ficou pronta');
  });
});
