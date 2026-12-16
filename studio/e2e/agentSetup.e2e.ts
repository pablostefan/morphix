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
    const client = dialog.getByLabel('Cliente');
    await expect(dialog).toBeVisible();
    await expect(client).toHaveValue('opencode');
    await expect(client.locator('option')).toHaveText([
      'OpenCode', 'GitHub Copilot CLI', 'Codex', 'Claude Code',
    ]);
    for (const value of ['opencode', 'copilot', 'codex', 'claude']) {
      await client.selectOption(value);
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
