import { expect, test } from '@playwright/test';

test('visual limits keep the case, comparison and coverage together', async ({ page, baseURL, isMobile }) => {
  await page.route('**/*', route => new URL(route.request().url()).origin === baseURL
    ? route.continue() : route.abort());
  await page.route('**/morphix_manifest.json*', route => route.fulfill({ json: {
    schemaVersion: 1, build: { branch: 'test', branchSlug: 'test', shortSha: 'abc123' },
    components: [{ id: 'button', title: 'Button', category: 'UI', sourcePaths: [], previewFiles: [],
      stories: [{ id: 'primary', name: 'Primary' }] }],
  } }));
  await page.route('**/morphix-a11y/a11y.json*', route => route.fulfill({ json: {
    schemaVersion: 1, stories: [{ component: 'button', story: 'primary', textScale: 1, nodes: [], findings: [], reading: ['Button'] }],
  } }));
  await page.route('**/morphix-review.json*', route => route.fulfill({ json: {
    schemaVersion: 1, axes: { fuzz: { enabled: true } },
    components: { button: { impact: { role: 'changed' }, fuzz: { findings: 2 } } },
  } }));
  let comparison = 'available';
  await page.route('**/morphix-fuzz/fuzz.json*', route => route.fulfill({ json: {
    schemaVersion: 1, comparison, done: true, truncated: false,
    components: { button: { stories: { primary: {
      cases: 4, invalid: 0,
      findings: ['new', 'existing'].map(status => ({
        status, kind: 'overflow', cases: 1, message: 'A RenderFlex overflowed by 12 pixels',
        location: 'lib/' + 'a'.repeat(80) + '.dart:10',
        example: { label: 'narrow + large text', width: 320, textScale: 2 },
      })),
    } } } },
  } }));
  const open = async () => {
    await page.goto('/?compare=1&base=main&head=test&component=button');
    if (isMobile) await page.locator('#toggle-inspector-btn').click();
    await page.locator('#inspector-tab-fuzz').click();
  };
  await open();
  if (!isMobile) await expect(page.getByText('Limites visuais: 2')).toBeVisible();
  const panel = page.locator('.fuzz-panel');
  await expect(panel).toContainText('Novo');
  await expect(panel).toContainText('Preexistente');
  await expect(panel).toContainText('Tela estreita e texto ampliado · 320 px · Escala do texto: 2×');
  expect(await page.locator('.inspector-body').evaluate(el => el.scrollWidth <= el.clientWidth)).toBeTruthy();
  expect(await page.locator('.inspector-tab').evaluateAll(tabs => new Set(tabs.map(el => el.getBoundingClientRect().top)).size)).toBe(1);
  comparison = 'partial';
  await open();
  await expect(panel).toContainText('Sem comparação');
  await expect(panel).toContainText('cobertura dos testes está incompleta');
  await expect(panel).not.toContainText('Novo');
});
