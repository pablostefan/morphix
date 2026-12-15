import { expect, test } from '@playwright/test';

const checkout = { path: 'apps/checkout', files: 2, usages: 1, candidates: 1 };
const stable = { path: 'lib/widgets', files: 1, usages: 3, candidates: 0 };
const finding = { module: checkout.path, file: 'checkout.dart', line: 1, column: 1 };
const first = {
  schemaVersion: 1, scope: '', policyHash: 'b'.repeat(64), label: 'rc4',
  modules: [checkout, stable],
  findings: [
    { ...finding, rule: 'equivalent', value: 'Card', replacement: 'DsCard' },
    { ...finding, rule: 'color', value: 'Color(0xff000000)' },
  ],
};
const last = {
  ...first, label: 'rc5', baseLabel: 'rc4',
  modules: [
    { ...stable, delta: { usages: 0, candidates: 0 } },
    { ...checkout, usages: 2, candidates: 0, delta: { usages: 1, candidates: -1 } },
  ],
  findings: [{ ...finding, rule: 'spacing', value: 'EdgeInsets.all(8)' }],
};

for (const theme of ['dark', 'light']) {
  test('governance compares modules by path in ' + theme, async ({ page }) => {
    await page.addInitScript(value => localStorage.setItem('morphix_studio_theme', value), theme);
    await page.route('**/governance.json*', route =>
      route.fulfill({ json: { schemaVersion: 1, reports: [first, last] } }));
    await page.goto('/?view=impact&section=governance&head=test');
    const view = page.locator('.governance-view');
    await expect(view.locator('.governance-metrics')).toHaveCount(2);
    expect(await view.evaluate(el => el.scrollWidth <= el.clientWidth)).toBe(true);
    await view.getByLabel('Módulo').selectOption(checkout.path);
    const metrics = view.locator('dd');
    await expect(metrics).toHaveText(['1 → 2+1', '1 → 0-1', '1 → 0-1', '0 → 1+1', '0 → 0']);
    await expect(view.locator('.gov-positive')).toHaveCount(3);
    await expect(view.locator('.gov-negative')).toHaveText('+1');
    await view.getByLabel('Regra').selectOption('color');
    await expect(view.locator('li')).toHaveCount(0);
    await expect(metrics.nth(3)).toHaveText('0 → 1+1');
    await view.getByLabel('Versão candidata').selectOption('0');
    await expect(metrics).toHaveText(['1', '1', '1', '0', '0']);
    await expect(view.locator('li')).toHaveCount(1);
  });
}
