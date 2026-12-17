import { expect, test, type BrowserContext, type Page } from '@playwright/test';

test('reviewers share one comment-only invite and both send requests', async ({ browser, baseURL }) => {
  const baseSha = 'a'.repeat(40);
  const headSha = 'b'.repeat(40);
  const events: Record<string, unknown>[] = [];
  const params = {
    repo: 'example/ui', pr: '1', base: 'main', head: 'test',
    baseUrl: 'https://preview.example/main/', headUrl: 'https://preview.example/test/',
  };
  const link = '/?compare=1&component=button&' + new URLSearchParams(params) + '#review=fixture';
  const contexts: BrowserContext[] = [];
  const attachBackend = async (page: Page) => {
    await page.route('**/*', route => new URL(route.request().url()).origin === baseURL
      ? route.continue() : route.abort());
    await page.route('**/morphix_manifest.json*', route => {
      const base = route.request().url().includes('/main/');
      return route.fulfill({ json: {
        schemaVersion: 1,
        build: { sha: base ? baseSha : headSha, branch: base ? 'main' : 'test' },
        components: [{
          id: 'button', title: 'Button', category: 'UI', sourcePaths: [], previewFiles: [],
          description: base ? 'Original Base description' : 'Updated Head description',
          stories: [{ id: 'primary', name: 'Primary' }],
        }],
      } });
    });
    await page.route('**/morphix-diff/report.json*', route => route.fulfill({ json: {
      schemaVersion: 1, headSha, baseSha: events.length ? 'c'.repeat(40) : baseSha,
      components: { button: { status: 'changed', totalStories: 1, changedStories: 1,
        stories: { primary: { status: 'changed', headImage: 'head.png', diffPercent: 1 } } } },
    } }));
    await page.route('**/head.png*', route => route.fulfill({
      contentType: 'image/svg+xml', body: '<svg xmlns="http://www.w3.org/2000/svg" width="300" height="150"/>',
    }));
    await page.route('**/api/review', route => {
      expect(route.request().headers().authorization).toBe('Bearer fixture');
      if (route.request().method() === 'POST') {
        const id = String(events.length + 1);
        events.push({ ...route.request().postDataJSON(), id, createdAt: new Date().toISOString() });
        return route.fulfill({ status: 201, json: { id } });
      }
      return route.fulfill({ json: {
        ...params, pr: 1, baseSha, headSha, allowApproval: false,
        allowComments: true, events, threads: [],
      } });
    });
  };

  try {
    const reviewerA = await browser.newContext({ baseURL, locale: 'pt-BR' });
    contexts.push(reviewerA);
    const pageA = await reviewerA.newPage();
    await attachBackend(pageA);
    await pageA.goto(link);
    await expect(pageA.locator('#review-invite-btn')).toBeVisible();
    await expect(pageA.locator('.review-approve')).toHaveCount(0);
    await pageA.locator('#review-invite-btn').click();
    const dialogA = pageA.getByRole('dialog');
    await dialogA.locator('.pg-mark').press('Enter');
    await dialogA.locator('#review-name').fill('Ana');
    await dialogA.locator('textarea').fill('Ajustar a descrição no Head.');
    await dialogA.getByRole('button', { name: 'Enviar solicitação' }).click();
    await expect.poll(() => events).toHaveLength(1);
    expect(events[0]).toMatchObject({ kind: 'request', capture: 'head.png',
      region: { x: 0.5, y: 0.5, width: 0, height: 0 }, text: 'Ajustar a descrição no Head.' });

    const reviewerB = await browser.newContext({ baseURL, locale: 'pt-BR' });
    contexts.push(reviewerB);
    const pageB = await reviewerB.newPage();
    await attachBackend(pageB);
    await pageB.goto(link);
    await expect(pageB.locator('#review-invite-btn')).toBeVisible();
    await pageB.locator('#review-invite-btn').click();
    await expect(pageB.getByRole('dialog').getByText('Ajustar a descrição no Head.')).toBeVisible();
    await expect(pageB.locator('.review-approve')).toHaveCount(0);
    await expect(pageB.locator('.pg-mark')).toHaveCount(0);
    await expect(pageB.getByRole('dialog')).toContainText('não correspondem ao convite');
    await pageB.getByRole('dialog').locator('#review-name').fill('Bruno');
    await pageB.getByRole('dialog').locator('textarea').fill('Rever o contraste.');
    await pageB.getByRole('button', { name: 'Enviar solicitação' }).click();
    await expect.poll(() => events.length).toBe(2);
    expect(events[1]).toMatchObject({ kind: 'request', component: 'button', text: 'Rever o contraste.' });
    expect(events.filter(event => event.kind === 'approve')).toHaveLength(0);
  } finally {
    await Promise.all(contexts.map(context => context.close()));
  }
});
