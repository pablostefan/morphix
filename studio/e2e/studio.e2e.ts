import { expect, test } from '@playwright/test';
import AxeBuilder from '@axe-core/playwright';

test.beforeEach(async ({ page, baseURL }) => {
  // Keep the built-in demo offline, including third-party fonts.
  await page.route('**/*', route => new URL(route.request().url()).origin === baseURL
    ? route.continue() : route.abort());
  await page.goto('/?compare=0&component=ds_button');
  await expect(page.getByRole('button', { name: 'Comparar com outra branch' })).toBeVisible();
});

test('review the selected catalog component', async ({ page, isMobile }) => {
  const catalog = page.getByRole('button', { name: 'Catálogo', exact: true });
  if (isMobile) {
    await page.getByRole('button', { name: 'Comparar com outra branch' }).tap();
  } else {
    await catalog.focus();
    await page.keyboard.press('Tab');
    await expect(page.getByRole('button', { name: 'Revisar', exact: true })).toBeFocused();
    await page.keyboard.press('Enter');
  }
  await expect(page).toHaveURL(/compare=1/);
  await expect(page).toHaveURL(/component=ds_button/);
  for (const name of ['Painel Antes', 'Painel Depois']) {
    await expect(page.getByRole('region', { name })).toBeVisible();
  }
  if (!isMobile) {
    await page.keyboard.press('Tab');
    await expect(page.getByRole('button', { name: 'Impacto', exact: true })).toBeFocused();
    await page.keyboard.press('Enter');
    await expect(page).toHaveURL(/view=impact/);
    await catalog.click();
    await expect(page).toHaveURL(/compare=0/);
  }
  expect(await page.pageErrors()).toEqual([]);
});

test('catalog accessibility and document width', async ({ page }, info) => {
  const { violations } = await new AxeBuilder({ page })
    .withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa', 'wcag22aa'])
    .analyze();
  await info.attach('axe.json', { body: JSON.stringify(violations, null, 2), contentType: 'application/json' });
  for (const { id, impact, nodes } of violations) {
    console.log('axe', impact, id, nodes.map(node => node.target));
    info.annotations.push({ type: 'axe', description: `${impact}: ${id} (${nodes.length})` });
  }
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth)).toBe(true);
  // Remove each exact exception with its fix (docs/testing/coverage.md).
  const known = new Set([
    'serious:color-contrast:.demo-stage > div > button > span',
    'serious:label-content-name-mismatch:#toggle-lang-btn',
  ]);
  const unexpected = violations
    .filter(v => v.impact === 'critical' || v.impact === 'serious')
    .flatMap(v => v.nodes.map(node => [v.impact, v.id, ...node.target].join(':')))
    .filter(key => !known.delete(key));
  expect(unexpected).toEqual([]);
});
