import { expect, test } from '@playwright/test';

test('Playground stays on the published catalog and matches code and readings to its story', async ({ page, baseURL }) => {
  const requests: string[] = [];
  await page.route('**/*', route => {
    const url = new URL(route.request().url());
    if (url.origin !== baseURL) return route.abort();
    if (url.pathname.endsWith('.json') || url.searchParams.has('embed')) requests.push(url.pathname);
    if (url.pathname.endsWith('/morphix_manifest.json')) return route.fulfill({ json: {
      schemaVersion: 1, build: { branch: 'release', sha: '12345678' },
      components: [{ id: 'button', title: 'Button', category: 'UI', stories: [
        { id: 'primary', name: 'Primary', code: 'Button()' }, { id: 'icon', name: 'Icon' },
      ] }, { id: 'avatar', title: 'Avatar', stories: [{ id: 'basic', name: 'Basic' }] }],
    } });
    if (url.pathname.endsWith('/a11y.json')) return route.fulfill({ json: {
      schemaVersion: 1, stories: [{ component: 'button', story: 'primary', textScale: 1,
        nodes: [], findings: [], reading: ['Continuar, botão'] }],
    } });
    if (url.searchParams.has('embed')) return route.fulfill({ contentType: 'text/html', body: `<script>
      parent.postMessage(JSON.stringify({ source: 'morphix-flutter', type: 'ready',
        componentId: new URLSearchParams(location.search).get('component'),
        storyId: new URLSearchParams(location.search).get('story'),
        knobs: [{ id: 'label', label: 'Label', type: 'text', defaultValue: 'OK' }] }), '*');
    </script>` });
    return route.continue();
  });
  await page.goto('/playground.html?head=feature&compare=1#component=button');
  await expect(page.locator('pre')).toHaveText('Button()');
  await expect(page.locator('.a11y-reading')).toContainText('Continuar');
  await expect(page.locator('iframe')).toHaveAttribute('src', /morphix-playground-static.*story=primary/);
  await page.getByLabel('Label').fill('Next');
  await expect(page.locator('.knobs-panel')).toHaveCSS('position', 'static');
  await expect(page.locator('.knobs-panel')).not.toContainText('Head');
  await page.getByLabel('Story').focus();
  await page.getByLabel('Story').selectOption('icon');
  await expect(page.locator('pre, .a11y-reading')).toHaveCount(0);
  await expect(page.locator('main')).toContainText('Esta story ainda não tem relatório');
  await expect(page.getByLabel('Story')).toBeFocused({ timeout: 1000 });
  await page.getByRole('searchbox').fill('ava');
  await page.getByRole('link', { name: 'Avatar' }).click();
  await expect(page.locator('h1')).toHaveText('Avatar');
  await page.getByRole('button', { name: 'EN', exact: true }).click();
  await expect(page.locator('main')).toContainText('Implementation');
  await page.goBack();
  await expect(page.getByLabel('Story')).toHaveValue('icon');
  expect(requests.every(path => path.startsWith('/morphix-playground-static/'))).toBe(true);
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true);
});

test('missing snapshot never opens a PR or demo', async ({ page }) => {
  await page.route('**/morphix_manifest.json*', route => route.fulfill({ status: 404 }));
  await page.goto('/playground.html?lang=en');
  await expect(page.getByRole('status')).toContainText('No published Playground');
  await expect(page.locator('iframe')).toHaveCount(0);
});
