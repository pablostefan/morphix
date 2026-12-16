import { expect, test } from '@playwright/test';

test('shared invite shows approval for this version and confirms another review', async ({ page, baseURL }) => {
  const baseSha = 'a'.repeat(40);
  let headSha = 'b'.repeat(40);
  const events: Record<string, unknown>[] = [];
  const params = {
    repo: 'example/ui', pr: '1', base: 'main', head: 'test',
    baseUrl: 'https://preview.example/main/', headUrl: 'https://preview.example/test/',
  };
  const link = '/?compare=1&component=button&' + new URLSearchParams(params) + '#review=fixture';
  await page.route('**/*', route => new URL(route.request().url()).origin === baseURL
    ? route.continue() : route.abort());
  await page.route('**/morphix_manifest.json*', route => {
    const base = route.request().url().includes('/main/');
    return route.fulfill({ json: {
      schemaVersion: 1, build: { sha: base ? baseSha : headSha, branch: base ? 'main' : 'test' },
      components: [{ id: 'button', title: 'Button', description: base ? 'Base' : 'Updated', category: 'UI', sourcePaths: [], previewFiles: [],
        stories: [{ id: 'primary', name: 'Primary' }] }],
    } });
  });
  await page.route('**/api/review', route => {
    if (route.request().method() === 'POST') {
      const id = String(events.length + 1);
      events.push({ ...route.request().postDataJSON(), id, createdAt: new Date().toISOString() });
      return route.fulfill({ status: 201, json: { id } });
    }
    return route.fulfill({ json: { ...params, pr: 1, baseSha, headSha, allowApproval: true,
      allowComments: false, events, threads: [] } });
  });
  const approve = page.locator('.review-approve');
  const status = page.locator('.review-bar [role=status]');
  const confirm = async (accept: boolean) => {
    const dialog = page.waitForEvent('dialog');
    const click = approve.click();
    const prompt = await dialog;
    if (accept) await prompt.accept();
    else await prompt.dismiss();
    await click;
    return prompt.message();
  };
  await page.goto(link);
  await expect(approve).toHaveText('Aprovar visualmente');
  expect(await confirm(true)).toContain('Confirma a aprovação visual');
  await expect(status).toHaveText('Versão aprovada visualmente', { timeout: 3000 });
  await page.goto(link);
  const viewport = page.viewportSize()!;
  for (const width of [601, 841, 1024, 1280, viewport.width]) {
    await page.setViewportSize({ ...viewport, width });
    await expect(status).toBeInViewport({ ratio: 1, timeout: 1000 });
    await expect(approve).toBeInViewport({ ratio: 1, timeout: 1000 });
  }
  await expect(page.locator('#mark-reviewed-btn')).toHaveAttribute('aria-pressed', 'false');
  expect(await confirm(false)).toContain('outra aprovação visual');
  expect(events).toHaveLength(1);
  await page.locator('#toggle-lang-btn').click();
  await expect(status).toHaveText('Version visually approved');
  expect(await confirm(true)).toContain('another visual approval');
  await expect.poll(() => events.length).toBe(2);
  headSha = 'c'.repeat(40);
  await page.goto(link);
  await expect(approve).toHaveText('Approve visually');
  await expect(status).toHaveCount(0);
  expect(await confirm(false)).toContain('Confirm visual approval');
});
