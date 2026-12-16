import { expect, test } from '@playwright/test';

test('shows logical capture sizes in the comparison and inspector', async ({ page, isMobile, baseURL }) => {
  const defaults = { width: 600, height: 380 };
  const phone = { width: 390, height: 844 };
  const cases = [
    { id: 'button', story: 'primary', theme: 'light', size: defaults },
    { id: 'history', story: 'orders', theme: 'light', size: phone },
    { id: 'signup', story: 'confirm', theme: 'dark', size: phone },
  ];
  await page.route('**/*', route => new URL(route.request().url()).origin === baseURL
    ? route.continue() : route.abort());
  await page.route('**/morphix_manifest.json*', route => route.fulfill({ json: {
    schemaVersion: 1, build: { branch: 'test', branchSlug: 'test', shortSha: 'abc123' },
    components: cases.map(({ id, story }) => ({
      id, title: id, category: 'Examples', sourcePaths: [], previewFiles: [],
      kind: id === 'button' ? 'component' : 'page',
      tags: id === 'signup' ? ['morphix:flow'] : [],
      stories: [...(id === 'signup' ? [{ id: 'start', name: 'Start' }] : []), { id: story, name: story }],
    })),
  } }));
  const snapshot = ({ width, height }: typeof defaults) => ({
    status: 'changed', width: width * 4, height: height * 4, diffPixels: 1,
    totalPixels: width * height * 16, diffPercent: 0.01, headImage: 'head.png',
  });
  await page.route('**/morphix-diff/report.json*', route => route.fulfill({ json: {
    schemaVersion: 1, viewport: defaults, scale: 4,
    components: Object.fromEntries(cases.map(({ id, story, size }) => [id, {
      status: 'changed', totalStories: 1, changedStories: 1,
      stories: { [story]: id === 'signup'
        ? { ...snapshot(defaults), variants: { dark: snapshot(size) } }
        : snapshot(size) },
    }])),
  } }));
  await page.route('**/head.png*', route => route.fulfill({
    contentType: 'image/svg+xml', body: '<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10"/>',
  }));
  for (const { id, story, theme, size } of cases) {
    await page.goto(`/?compare=1&base=main&head=test&mode=diff&component=${id}&story=${story}&theme=${theme}`);
    await expect(page.locator('.diff-inline-metrics')).toContainText(`${size.width}×${size.height}`);
    if (isMobile) await page.locator('#toggle-inspector-btn').click();
    await page.locator('#inspector-tab-changes').click();
    await expect(page.locator('.changes-panel')).toContainText(`${size.width} × ${size.height} px`);
  }
});

test('a draft can mark the matching side without reusing marks on a stale side', async ({ page, baseURL }) => {
  const headSha = 'b'.repeat(40);
  await page.route('**/*', route => new URL(route.request().url()).origin === baseURL
    ? route.continue() : route.abort());
  await page.route('**/morphix_manifest.json*', route => route.fulfill({ json: {
    schemaVersion: 1, build: { sha: route.request().url().includes('/main/') ? 'a'.repeat(40) : headSha },
    components: [{ id: 'banner', title: 'Banner', category: 'UI', sourcePaths: [], previewFiles: [],
      stories: [{ id: 'info', name: 'Info' }, { id: 'error', name: 'Error' }] }],
  } }));
  const capture = { status: 'changed', headImage: 'head.png', baseImage: 'base.png', diffPercent: 2 };
  await page.route('**/morphix-diff/report.json*', route => route.fulfill({ json: {
    schemaVersion: 1, headSha, baseSha: 'c'.repeat(40),
    components: { banner: { status: 'changed', totalStories: 2, changedStories: 2,
      stories: { info: capture, error: capture } } },
  } }));
  await page.route('**/head.png*', route => route.fulfill({
    contentType: 'image/svg+xml', body: '<svg xmlns="http://www.w3.org/2000/svg" width="300" height="150"/>',
  }));
  await page.goto('/?compare=1&base=main&head=test&component=banner&story=__all__');
  await page.locator('#review-invite-btn').click();
  const dialog = page.getByRole('dialog');
  await expect(dialog.getByRole('heading')).toBeFocused();
  await page.keyboard.press('Tab');
  await expect(dialog.locator('.icon-btn')).toBeFocused();
  const overlay = dialog.locator('.pg-mark');
  await overlay.click();
  await expect(dialog.locator('.review-capture-pin')).toBeVisible();
  await dialog.getByRole('button', { name: 'Antes', exact: true }).click();
  await expect(overlay).toHaveCount(0);
  await expect(dialog).toContainText('outra versão');
  await dialog.getByRole('button', { name: 'Depois', exact: true }).click();
  await expect(dialog.locator('.review-capture-pin')).toHaveCount(0);
  await overlay.press('Enter');
  await expect(dialog.locator('.review-capture-pin')).toBeVisible();
  await dialog.getByText('Limpar marcação').click();
  await expect(dialog.locator('.review-capture-pin')).toHaveCount(0);
  await overlay.dragTo(overlay, { sourcePosition: { x: 30, y: 25 }, targetPosition: { x: 90, y: 80 } });
  await expect(dialog.locator('.review-capture-region')).toBeVisible();
  await page.keyboard.press('Escape');
  await expect(dialog).toBeHidden();
});
