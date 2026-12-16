import { expect, test } from '@playwright/test';

test('speech follows the Head script locale across UI changes, with legacy fallback', async ({ page, baseURL, isMobile }) => {
  let readingLocale: string | undefined = 'en-US';
  const script = () => readingLocale === 'en-US' ? 'Continue, button' : 'Continuar, botão';
  await page.addInitScript(() => {
    window.speechSynthesis.speak = utterance => {
      document.body.dataset.spoken = utterance.lang + ':' + utterance.text;
      utterance.dispatchEvent(new SpeechSynthesisEvent('end', { utterance }));
    };
  });
  await page.route('**/*', route => new URL(route.request().url()).origin === baseURL
    ? route.continue() : route.abort());
  await page.route('**/morphix_manifest.json*', route => route.fulfill({ json: {
    schemaVersion: 1, build: { branch: 'test', branchSlug: 'test', shortSha: 'abc123' },
    components: [{ id: 'button', title: 'Button', description: route.request().url().includes('/main/') ? 'Base' : 'Updated', category: 'UI', sourcePaths: [], previewFiles: [],
      stories: [{ id: 'primary', name: 'Primary' }] }],
  } }));
  await page.route('**/morphix-a11y/a11y.json*', route => route.fulfill({ json: {
    schemaVersion: 1, readingLocale: route.request().url().includes('/main/') ? 'en-US' : readingLocale,
    stories: [{ component: 'button', story: 'primary', textScale: 1, nodes: [], findings: [],
      reading: ['1. ' + script()] }],
  } }));
  const open = async () => {
    await page.goto('/?compare=1&base=main&head=test&component=button');
    if (isMobile) await page.locator('#toggle-inspector-btn').click();
    await page.locator('#inspector-tab-a11y').click();
  };
  const listen = async (locale: string) => {
    await page.locator('.a11y-play').click();
    expect(await page.locator('body').getAttribute('data-spoken')).toBe(locale + ':' + script());
    await page.locator('body').evaluate(body => body.removeAttribute('data-spoken'));
  };
  await open();
  await listen('en-US');
  readingLocale = 'pt-BR';
  await open();
  await listen('pt-BR');
  if (isMobile) await page.keyboard.press('Escape');
  await page.locator('#toggle-lang-btn').click();
  if (!await page.locator('.a11y-play').isVisible()) await page.locator('#toggle-inspector-btn').click();
  await listen('pt-BR');
  readingLocale = undefined;
  await open();
  await listen('en-US');
});
