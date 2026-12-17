import { expect, test } from '@playwright/test';

test('guide separates setup from review and keeps the selected component', async ({ page }) => {
  await page.route('**/morphix-branches.json*', route => route.fulfill({ json: {
    defaultBranch: 'main', branches: [{ slug: 'main' }, { slug: 'test' }],
  } }));
  await page.route('**/morphix_manifest.json*', route => route.fulfill({ json: {
    schemaVersion: 1, build: { branch: 'test', branchSlug: 'test', shortSha: 'abc123' },
    components: [{ id: 'Button', title: 'Button', category: 'Actions', tags: [], sourcePaths: [], previewFiles: [],
      stories: [{ id: 'default', name: 'Default' }] }],
  } }));
  await page.route('**/morphix-diff/report.json*', route => route.fulfill({ json: {
    schemaVersion: 1, components: { Button: { status: 'changed', stories: {} } },
  } }));
  await page.goto('/?compare=0&component=Button');
  const open = page.locator('#open-guide-btn');
  const guide = page.getByRole('dialog', { name: 'Como funciona o Morphix' });
  await open.click();
  await expect(guide.getByRole('listitem')).toHaveCount(3);
  await expect(guide.locator('pre')).toHaveCount(0);
  await page.keyboard.press('?');
  await expect(page.locator('[role=dialog],dialog[open]')).toHaveCount(1);
  await guide.getByText('Instalação para devs').click();
  await expect(guide.locator('pre')).toHaveCount(4);
  await page.keyboard.press('Escape');
  await expect(open).toBeFocused();
  await page.locator('#toggle-studio-theme-btn').click();
  for (const [label, tab] of [['Ir para revisão', 'compare'], ['Explorar impacto', 'graph']]) {
    await open.click();
    expect(await guide.evaluate(el => el.scrollWidth <= el.clientWidth)).toBe(true);
    await guide.getByText(label).click();
    await expect(guide).toBeHidden();
    await expect(page.locator('#view-tab-' + tab)).toHaveClass(/active/);
    if (tab !== 'graph') await expect(page).toHaveURL(/component=Button/);
  }
});
