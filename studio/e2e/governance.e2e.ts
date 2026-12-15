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
    await expect(view.locator('.governance-module')).toHaveCount(2);
    await expect(view.getByText('Usos depreciados')).toHaveCount(0);
    expect(await view.evaluate(el => el.scrollWidth <= el.clientWidth)).toBe(true);
    await view.getByLabel('Módulo').selectOption(checkout.path);
    const metrics = view.locator('.governance-module dd');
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

test('team summary and deprecated findings filter together', async ({ page }) => {
  const reports = [
    { ...first, modules: [{ ...checkout, team: 'Checkout', deprecated: 1 }, { ...stable, deprecated: 0 }],
      findings: [...first.findings, { ...finding, rule: 'deprecated', value: 'Theme.old' }] },
    { ...last, modules: [{ ...stable, deprecated: 0, delta: { usages: 0, candidates: 0 } },
      { ...checkout, team: 'Checkout', deprecated: 0, usages: 2, candidates: 0, delta: { usages: 1, candidates: -1 } }] },
  ];
  await page.route('**/governance.json*', route => route.fulfill({ json: { schemaVersion: 1, reports } }));
  await page.goto('/?view=impact&section=governance&head=test');
  const view = page.locator('.governance-view');
  await view.getByLabel('Time').selectOption('team:Checkout');
  await expect(view.locator('.governance-team dd')).toHaveText(['2', '0', '0', '1']);
  await expect(view.locator('.governance-module dd').nth(2)).toHaveText('1 → 0-1');
  await view.getByLabel('Regra').selectOption('deprecated');
  await expect(view.locator('li')).toHaveCount(0);
  await view.getByLabel('Versão candidata').selectOption('0');
  await expect(view.locator('li')).toContainText(['checkout.dart:1:1']);
  await expect(view.locator('li')).toContainText(['Theme.old']);
  await view.getByLabel('Time').selectOption('unassigned');
  await expect(view.locator('.governance-team h3')).toHaveText('Sem time');
  await expect(view.locator('li')).toHaveCount(0);
});

const base = {
  ...first, label: 'a'.repeat(40),
  modules: [{ ...checkout, team: 'Checkout' }, stable],
};
const head = {
  ...last, label: 'b'.repeat(40), baseLabel: base.label,
  modules: last.modules.map(m => m.path === checkout.path ? { ...m, team: 'Checkout' } : m),
  findings: [...last.findings, { ...first.findings[1], line: 20 }],
};

for (const theme of ['light', 'dark']) {
  test('PR findings and independent RC history in ' + theme, async ({ page }) => {
    await page.addInitScript(value => localStorage.setItem('morphix_studio_theme', value), theme);
    await page.route('**/morphix-governance/pr.json*', route =>
      route.fulfill({ json: { schemaVersion: 1, reports: [base, head] } }));
    await page.route('**/governance.json*', route =>
      route.fulfill({ json: { schemaVersion: 1, reports: [first, last] } }));
    await page.goto('/?view=impact&section=governance&head=test');
    const view = page.locator('.governance-view');
    const rows = view.locator('li');
    await expect(rows).toHaveCount(1);
    await expect(rows).toContainText(['NovoCheckoutcheckout.dart:1:1']);
    await expect(rows).toContainText(['EdgeInsets.all(8)']);
    await view.getByRole('button', { name: 'Resolvidos' }).click();
    await expect(rows).toContainText(['Card']);
    await view.getByRole('button', { name: 'Todos', exact: true }).click();
    await expect(rows).toHaveCount(3);
    await view.getByLabel('Time').selectOption('team:Checkout');
    await view.getByLabel('Módulo').selectOption(checkout.path);
    await view.getByLabel('Regra').selectOption('color');
    await expect(rows).toContainText(['PreexistenteCheckoutcheckout.dart:20:1']);
    expect(await view.evaluate(el => el.scrollWidth <= el.clientWidth)).toBe(true);
    await view.getByRole('button', { name: 'Histórico de RCs' }).click();
    await expect(view.getByLabel('Versão candidata')).toHaveValue('1');
    await expect(rows).toHaveCount(1);
    await view.getByRole('button', { name: 'PR atual' }).click();
    await expect(view.getByRole('button', { name: 'Novos' })).toHaveAttribute('aria-pressed', 'true');
  });
}

test('incompatible PR coverage is not presented as new findings', async ({ page }) => {
  const mixed = { ...head, modules: head.modules.map(m => ({ ...m, deprecated: 0 })) };
  await page.route('**/morphix-governance/pr.json*', route =>
    route.fulfill({ json: { schemaVersion: 1, reports: [base, mixed] } }));
  await page.route('**/governance.json*', route =>
    route.fulfill({ json: { schemaVersion: 1, reports: [first] } }));
  await page.goto('/?view=impact&section=governance&head=test');
  await expect(page.getByText('Comparação da PR indisponível.', { exact: false })).toBeVisible();
  await expect(page.getByLabel('Versão candidata')).toHaveValue('0');
  await expect(page.getByRole('button', { name: 'Novos' })).toHaveCount(0);
});
