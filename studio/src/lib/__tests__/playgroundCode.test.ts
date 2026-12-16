import { describe, expect, it } from 'vitest';
import { playgroundCode } from '../playgroundCode';
import type { CodeBinding, ManifestStory } from '../../types/morphix';

const code = "Button('OK', Variant.primary, () {}, false)";
function binding(id: string, kind: CodeBinding['kind'], text: string) {
  const start = code.indexOf(text);
  return { id, kind, start, end: start + text.length };
}
const story: ManifestStory = {
  id: 'primary', name: 'Primary', code,
  codeBindings: [
    binding('label', 'string', "'OK'"), binding('variant', 'enumeration', 'primary'),
    binding('tap', 'callback0', '() {}'), binding('loading', 'boolean', 'false'),
  ],
};

describe('playgroundCode', () => {
  it('applies edits in source order, escapes Dart strings and resets', () => {
    expect(playgroundCode(story, {
      tap: false, loading: true, variant: 'secondary', label: "⭐ d'água\\\n$total",
    })).toBe("Button('⭐ d\\'água\\\\\\n\\$total', Variant.secondary, null, true)");
    expect(playgroundCode(story, { label: '', loading: false })).toBe("Button('', Variant.primary, () {}, false)");
    expect(playgroundCode(story, {})).toBe(code);
  });

  it('matches Dart rounding and callback arity', () => {
    const render = (kind: CodeBinding['kind'], value: boolean | number) => playgroundCode({
      ...story, code: 'Box(null)', codeBindings: [{ id: 'x', start: 4, end: 8, kind }],
    }, { x: value });
    expect(render('integer', -1.5)).toBe('Box(-2)');
    expect(render('decimal', 0)).toBe('Box(0)');
    expect(render('decimal', 0.25)).toBe('Box(0.25)');
    expect(render('callback0', true)).toBe('Box(() {})');
    expect(render('callback1', true)).toBe('Box((_) {})');
    expect(render('decimal', Infinity)).toBeUndefined();
  });

  it('does not present stale or unsafe code after an unsupported edit', () => {
    expect(playgroundCode({ ...story, codeBindings: undefined }, {})).toBe(code);
    expect(playgroundCode({ ...story, codeBindings: undefined }, { tap: true })).toBeUndefined();
    expect(playgroundCode(story, { label: 'A', extra: true })).toBeUndefined();
    expect(playgroundCode(story, { variant: 'x); run(' })).toBeUndefined();
    expect(playgroundCode(story, { loading: 'false' })).toBeUndefined();
    expect(playgroundCode({ ...story, codeBindings: [binding('label', 'string', 'missing')] },
      { label: 'A' })).toBeUndefined();
  });
});
