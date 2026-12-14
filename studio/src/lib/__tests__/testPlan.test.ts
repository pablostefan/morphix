import { describe, expect, it } from 'vitest';
import fixture from '../../../../test/fixtures/impact-test-plan.json';
import { parseSupport } from '../support';
import { buildTestPlan } from '../testPlan';

describe('test plans', () => {
  it('matches the shared MCP priorities and preserves graph evidence on direct changes', () => {
    const plan = buildTestPlan(fixture.pr, parseSupport(fixture.support));
    expect(plan.map(({ id, priority }) => [id, priority])).toEqual(fixture.expected);
    expect(plan[0]).toMatchObject({ change: 'modified', dependency: { via: ['badge'] } });
    expect(plan.flatMap((item) => item.issues.map((i) => i.scenario))).toEqual(['Large text']);
  });

  it('uses the selected cut diff, merges token names and works without history', () => {
    const { changedComponents, globals } = fixture.pr;
    const plan = buildTestPlan({
      components: changedComponents, globals, tokens: [{ name: 'Color' }, { name: 'Spacing' }],
      impacted: [{ id: 'home', title: 'Home', kind: 'page', depth: 2, via: ['button'], chain: [] }],
    }, []);
    expect(plan.map((item) => item.id)).toEqual([
      'global:Color', 'global:Spacing', 'home', 'legacy', 'badge', 'button',
    ]);
    expect(plan.at(-1)?.priority).toBe('medium');
  });

  it('does not create tasks from unrelated issues alone', () => {
    expect(buildTestPlan({ changedComponents: [], impacted: [], globals: [] },
      parseSupport(fixture.support))).toEqual([]);
  });
});
