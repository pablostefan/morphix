import { renderToStaticMarkup } from 'react-dom/server';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { CompareStage } from '../CompareStage';
import { parseUrlState } from '../../lib/urlState';
import { PT } from '../../lib/pt';
import type { ManifestComponent, VisualDiffReport } from '../../types/morphix';

vi.mock('../PreviewFrame', () => ({ PreviewFrame: ({ role }: { role: string }) => <div data-preview={role} /> }));
afterEach(() => vi.unstubAllGlobals());

function render(
  report: VisualDiffReport | null,
  headOnlyReason: 'base-unavailable' | 'new-component' | null = null,
  inspectorOpen?: boolean,
) {
  vi.stubGlobal('window', { location: { href: 'http://localhost/' } });
  const component = { id: 'button', title: 'Button', stories: [{ id: 'default', name: 'Default' }] } as ManifestComponent;
  const noop = () => undefined;
  return renderToStaticMarkup(<CompareStage component={component} storyId="default" urlState={parseUrlState('?mode=diff')} diffReport={report} reloadKey={0} isStandaloneDemo={false} headOnlyReason={headOnlyReason} inspectorOpen={inspectorOpen} blinkShowHead={false} knobValues={{}} onKnobsDiscovered={noop} onToggleBlink={noop} onEffectiveZoomChange={noop} onResizeCustomViewport={noop} onCopyText={noop} onRetryFrames={noop} />);
}

describe('visual difference', () => {
  it('shows interactive previews and an explanation when CI images are missing', () => {
    const html = render(null);
    expect(html).toContain(PT['No CI images are available for this example. Showing the interactive previews side by side.']);
    expect(html).toContain('panes-grid side-by-side');
    expect(html).toContain('data-preview="base"');
    expect(html).toContain('data-preview="head"');
    expect(html).not.toContain('live-diff');
  });

  it('shows the CI comparison when images exist', () => {
    const report = { components: { button: { stories: { default: { baseImage: 'base.png', headImage: 'head.png', diffPixels: 1, totalPixels: 100, width: 10, height: 10 } } } } } as unknown as VisualDiffReport;
    const html = render(report);
    expect(html).toContain('pixel-diff-view');
    expect(html).toContain('base.png');
    expect(html).not.toContain('diff-source-live');
  });

  it('shows one Head preview and explains when the Base manifest is unavailable', () => {
    const html = render(null, 'base-unavailable');
    expect(html).toContain(PT['The Base manifest is unavailable. Showing the Head preview and component properties without a comparison.']);
    expect(html).toContain('head-only-stage');
    expect(html).toContain('data-preview="head"');
    expect(html).not.toContain('data-preview="base"');
    expect(html).not.toContain('pixel-diff-view');
  });

  it('shows one Head preview with the new component explanation', () => {
    const html = render(null, 'new-component');
    expect(html).toContain(PT['This component is new in Head and has no Base preview. Showing its preview and properties.']);
    expect(html).toContain('data-preview="head"');
    expect(html).not.toContain('data-preview="base"');
  });

  it('omits properties mention when inspector is closed on head-only stages', () => {
    const html = render(null, 'new-component', false);
    expect(html).toContain(PT['This component is new in Head and has no Base preview.']);
    expect(html).not.toContain(PT['This component is new in Head and has no Base preview. Showing its preview and properties.']);
  });
});
