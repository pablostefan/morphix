import { renderToStaticMarkup } from 'react-dom/server';
import { expect, it } from 'vitest';
import { a11yPanelModel } from '../../lib/a11yView';
import { A11yPanel } from '../A11yPanel';

function render(labels: string[]) {
  const model = a11yPanelModel({
    schemaVersion: 1,
    stories: [{
      component: 'button', story: 'default', textScale: 1, findings: [], reading: labels,
      nodes: labels.map((label, i) => ({ label, flags: [], rect: [0, i * 50, 100, 40] })),
    }],
  }, null, 'button', 'default');
  return renderToStaticMarkup(
    <A11yPanel model={model!} onChangeStory={() => undefined} onChangeScale={() => undefined} />,
  );
}

it('keeps the reading but skips the position map for a single element', () => {
  const html = render(['Salvar']);
  expect(html).toContain('Salvar');
  expect(html).not.toContain('a11y-map-details');
  expect(render(['Salvar', 'Cancelar'])).toContain('a11y-map-details');
});
