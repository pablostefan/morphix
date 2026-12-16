import { expect, test } from '@playwright/test';

for (const theme of ['light', 'dark'] as const) {
  test(`branch selectors show an unclipped keyboard focus in ${theme}`, async ({ page, baseURL }) => {
    await page.addInitScript(value => localStorage.setItem('morphix_studio_theme', value), theme);
    await page.route('**/*', route => new URL(route.request().url()).origin === baseURL
      ? route.continue() : route.abort());
    await page.goto('/?compare=0&component=ds_button');

    const checkFocus = async (id: string) => {
      const select = page.locator(id);
      await select.focus();
      await page.keyboard.press('Tab');
      await page.keyboard.press('Shift+Tab');
      await expect(select).toBeFocused();
      expect(await select.evaluate(el => el.matches(':focus-visible'))).toBe(true);
      await expect(select).toHaveCSS('outline-style', 'none');
      await expect(select.locator('..')).toHaveCSS('box-shadow', /inset/);
    };

    await checkFocus('#select-catalog-branch');
    await page.getByRole('button', { name: 'Comparar com outra branch' }).click();
    await checkFocus('#select-base-branch');
    await checkFocus('#select-head-branch');
  });
}
