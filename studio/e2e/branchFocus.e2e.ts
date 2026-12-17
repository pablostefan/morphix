import { expect, test } from '@playwright/test';

for (const theme of ['light', 'dark'] as const) {
  test(`branch selectors show an unclipped keyboard focus in ${theme}`, async ({ page, baseURL }) => {
    await page.addInitScript(value => localStorage.setItem('morphix_studio_theme', value), theme);
    await page.route('**/*', route => new URL(route.request().url()).origin === baseURL
      ? route.continue() : route.abort());
    await page.goto('/?compare=0&component=ds_button');

    const checkFocus = async (id: string) => {
      const select = page.locator(`button${id}`);
      await expect(select).toBeVisible();
      await select.focus();
      await page.keyboard.press('Tab');
      await page.keyboard.press('Shift+Tab');
      await expect(select).toBeFocused();
      expect(await select.evaluate(el => el.matches(':focus-visible'))).toBe(true);
      await expect(select).toHaveCSS('outline-style', 'none');
      await expect(select.locator('..')).toHaveCSS('box-shadow', /inset/);
      await select.click();
      const menu = page.locator('.pg-options:popover-open');
      const current = menu.getByRole('menuitemradio', { checked: true });
      await expect(current).toBeFocused();
      await expect(current.locator('svg')).toBeVisible();
      const anchor = (await select.boundingBox())!;
      expect((await menu.boundingBox())!.y).toBeGreaterThanOrEqual(anchor.y + anchor.height);
      await page.keyboard.press('Escape');
      await expect(menu).toBeHidden();
      await expect(select).toBeFocused();
    };

    await checkFocus('#select-base-branch');
    await checkFocus('#select-head-branch');
  });
}
