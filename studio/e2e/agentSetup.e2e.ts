import { expect, test } from '@playwright/test';

for (const theme of ['dark', 'light'] as const) {
  test(`agent setup works in ${theme} theme`, async ({ page, context, baseURL }) => {
    await context.grantPermissions(['clipboard-read', 'clipboard-write']);
    await page.addInitScript(value => localStorage.setItem('morphix_studio_theme', value), theme);
    await page.route('**/*', route => new URL(route.request().url()).origin === baseURL
      ? route.continue() : route.abort());
    await page.goto('/?view=impact');

    const trigger = page.getByRole('button', { name: 'Conectar agente' });
    await expect(trigger).toBeVisible();
    await expect(page.locator('html')).toHaveAttribute('data-studio-theme', theme);
    await trigger.click();

    const dialog = page.getByRole('dialog', { name: 'Conectar agente' });
    const client = dialog.getByRole('button', { name: /^Cliente / });
    await expect(dialog).toBeVisible();
    const close = dialog.locator('header button');
    await expect(close).toHaveCSS('border-top-color', 'rgba(0, 0, 0, 0)');
    await expect(close).toHaveCSS('background-color', 'rgba(0, 0, 0, 0)');
    await expect(client).toContainText('OpenCode');
    for (const [value, label] of [['opencode', 'OpenCode'], ['copilot', 'GitHub Copilot CLI'], ['codex', 'Codex'], ['claude', 'Claude Code']]) {
      await client.click();
      await page.getByRole('menuitemradio', { name: label, exact: true }).click();
      await expect(dialog.locator('pre')).toContainText(value === 'claude'
        ? '/plugin install morphix@morphix'
        : `agents install --client ${value} --profile dev,review`);
      if (value === 'copilot') {
        await expect(dialog.locator('pre')).toHaveText(/dev,review\ncopilot$/);
        await expect(dialog).toContainText('/mcp');
      }
      expect(await dialog.evaluate(el => el.scrollWidth <= el.clientWidth)).toBe(true);
    }

    const commands = await dialog.locator('pre').textContent();
    await dialog.getByRole('button', { name: 'Copiar comandos' }).click();
    await expect.poll(() => page.evaluate(() => navigator.clipboard.readText())).toBe(commands);
    await page.keyboard.press('Escape');
    await expect(dialog).toBeHidden();
    await expect(trigger).toBeFocused();
    expect(await page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth)).toBe(true);
  });
}
