import { expect, test } from '@playwright/test';
import AxeBuilder from '@axe-core/playwright';

test.beforeEach(async ({ page, baseURL }) => {
  // Keep the built-in demo offline, including third-party fonts.
  await page.route('**/*', route => new URL(route.request().url()).origin === baseURL
    ? route.continue() : route.abort());
  await page.goto('/?compare=0&component=ds_button');
  await expect(page.locator('#view-tab-compare')).toHaveClass(/active/);
});

test('opens review for the selected component', async ({ page }) => {
  await expect(page.locator('#view-tab-compare')).toHaveClass(/active/);
  await expect(page.locator('#view-tab-catalog')).toHaveCount(0);
  await expect(page).toHaveURL(/component=ds_button/);
  for (const name of ['Painel Antes', 'Painel Depois']) {
    await expect(page.getByRole('region', { name })).toBeVisible();
  }
  const screens = page.locator('.pane-stage-body .preview-screen');
  await expect(screens).toHaveCount(2);
  for (const screen of await screens.all()) {
    await expect.poll(() => screen.evaluate(element => {
      const frame = element.getBoundingClientRect();
      const pane = element.closest('.pane-stage-body')!.getBoundingClientRect();
      return frame.height > 0 && Math.abs(frame.width - frame.height * 390 / 844) < 1
        && frame.top - pane.top >= 23 && pane.bottom - frame.bottom >= 23
        && Math.abs(frame.left + frame.right - pane.left - pane.right) < 2
        && Math.abs(frame.top + frame.bottom - pane.top - pane.bottom) < 2;
    })).toBe(true);
  }
  const frameSizes = () => screens.evaluateAll(elements => elements.map(element => [element.clientWidth, element.clientHeight]));
  const initialSizes = await frameSizes();
  if (!await page.locator('.sidebar').isVisible()) await page.locator('#toggle-sidebar-btn').click();
  await page.locator('#nav-story-ds_button-__all__').click();
  await expect(screens.locator('.demo-gallery-grid')).toHaveCount(2);
  await expect.poll(frameSizes).toEqual(initialSizes);
  expect(await page.pageErrors()).toEqual([]);
});

test('review accessibility and document width', async ({ page }, info) => {
  const { violations } = await new AxeBuilder({ page })
    .withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa', 'wcag22aa'])
    .analyze();
  await info.attach('axe.json', { body: JSON.stringify(violations, null, 2), contentType: 'application/json' });
  for (const { id, impact, nodes } of violations) {
    console.log('axe', impact, id, nodes.map(node => node.target));
    info.annotations.push({ type: 'axe', description: `${impact}: ${id} (${nodes.length})` });
  }
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth)).toBe(true);
  const unexpected = violations
    .filter(v => v.impact === 'critical' || v.impact === 'serious')
    .flatMap(v => v.nodes.map(node => [v.impact, v.id, ...node.target].join(':')));
  expect(unexpected).toEqual([]);
});

test('review preview header keeps status and actions separate at narrow widths', async ({ page, isMobile }) => {
  if (!isMobile) return;
  for (const width of [320, 390, 600, 841]) {
    await page.setViewportSize({ width, height: 850 });
    const backdrop = page.locator('.sidebar-backdrop');
    if (await backdrop.isVisible()) await backdrop.click({ position: { x: 5, y: 5 } });
    const header = page.locator('.pane-header').first();
    const left = header.locator('.pane-header-left');
    const right = header.locator('.pane-header-right');
    await expect(header.locator('.status-pill.ready')).toBeVisible();
    const a = (await left.boundingBox())!;
    const b = (await right.boundingBox())!;
    expect(a.x + a.width <= b.x || a.y + a.height <= b.y).toBe(true);
    for (const element of await header.locator('.pane-header-left > *, .pane-header-right > *').all()) {
      const box = (await element.boundingBox())!;
      expect(box.x).toBeGreaterThanOrEqual(0);
      expect(box.x + box.width).toBeLessThanOrEqual(width);
    }
  }
});

test('language switch includes the visible destination in both languages', async ({ page }) => {
  const toggle = page.locator('#toggle-lang-btn');
  await expect(toggle).toHaveText('EN');
  await expect(toggle).toHaveAccessibleName(/\bEN\b/);
  await toggle.click();
  await expect(toggle).toHaveText('PT');
  await expect(toggle).toHaveAccessibleName(/\bPT\b/);
  await toggle.click();
  await expect(toggle).toHaveText('EN');
});

test('dark preview buttons meet AA contrast on both sides', async ({ page }) => {
  await page.goto('/?compare=1&component=ds_button&theme=dark');
  await expect(page.getByRole('button', { name: 'Continue', exact: true })).toHaveCount(2);
  const { violations, incomplete } = await new AxeBuilder({ page })
    .include('.demo-stage button')
    .withRules(['color-contrast'])
    .analyze();
  expect([...violations, ...incomplete].map(rule => rule.id)).toEqual([]);
});

test.describe('touch navigation', () => {
  test.use({ hasTouch: true });

  test('navigate all Studio views by touch across the compact breakpoint', async ({ page, isMobile }) => {
    const tabs = page.locator('.view-tabs');
    for (const width of isMobile ? [390, 840] : [841, 1440]) {
      await page.setViewportSize({ width, height: width === 1440 ? 900 : 844 });
      for (const [name, url] of [
        ['Revisar', /compare=1/],
        ['Impacto', /view=impact/],
      ] as const) {
        const target = tabs.getByRole('button', { name, exact: true });
        await expect(target).toBeInViewport({ ratio: 1 });
        await target.tap();
        await expect(page).toHaveURL(url);
        await expect(tabs).toBeInViewport({ ratio: 1 });
        expect(await tabs.locator('button').evaluateAll(buttons =>
          buttons.every(button => button.scrollWidth <= button.clientWidth)
        )).toBe(true);
      }
      await expect(page).toHaveURL(/component=ds_button/);
    }
  });
});

test('static captures explain how to edit properties on navigation and reload', async ({ page, isMobile }) => {
  await page.route('**/morphix_manifest.json*', route => route.fulfill({ json: {
    schemaVersion: 1, build: { branch: 'test', branchSlug: 'test', shortSha: 'abc123' },
    components: [{
      id: 'ds_button', title: 'DS Button', category: 'Actions', tags: [], sourcePaths: [], previewFiles: [],
      stories: [
        { id: 'primary', name: 'Primary', kind: 'variant' },
        { id: 'secondary', name: 'Secondary', kind: 'variant' },
      ],
    }],
  } }));
  await page.route('**/morphix-diff/report.json*', route => route.fulfill({ json: {
    schemaVersion: 1,
    components: { ds_button: { status: 'changed', stories: { primary: {
      status: 'changed', diffPercent: 1, diffPixels: 1, totalPixels: 100,
      baseImage: 'base.png', headImage: 'head.png', diffImage: 'diff.png',
    } } } },
  } }));
  await page.route('**/*.png*', route => route.fulfill({
    contentType: 'image/svg+xml', body: '<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10"/>',
  }));
  await page.route(url => url.searchParams.get('embed') === '1', route => route.fulfill({
    contentType: 'text/html',
    body: `<script>parent.postMessage(JSON.stringify({
      source: 'morphix-flutter', type: 'ready', componentId: 'ds_button',
      storyId: new URLSearchParams(location.search).get('story'),
      knobs: [{type: 'text', id: 'label', label: 'Label', defaultValue: 'Continue'}]
    }), '*')</script>`,
  }));
  await page.goto('/?compare=0&component=ds_button&story=primary&base=main&head=test');
  const label = page.locator('#knob-input-label');
  const variation = page.locator('#scenario-select-0');
  const notice = page.locator('.inspector-empty').filter({ hasText: /imagens fixas.*Lado a lado/i });
  const openProps = async () => {
    if (isMobile) await page.locator('#toggle-inspector-btn').click();
    await expect(variation).toContainText('Primary');
  };
  const switchMode = async (mode: string) => {
    if (isMobile) await page.locator('.inspector-backdrop').click({ position: { x: 5, y: 20 } });
    await page.locator('#mode-' + mode).click();
    await openProps();
  };
  await page.locator('#view-tab-compare').click();
  await openProps();
  await label.fill('Edited');
  await switchMode('diff');
  await expect(notice).toBeVisible();
  await expect(label).toHaveCount(0);
  await expect(page.locator('#inspector-tab-props')).toHaveAccessibleName('Propriedades');
  if (!isMobile) {
    await page.locator('#toggle-lang-btn').click();
    await expect(page.locator('.inspector-empty')).toContainText('Switch to Side by side');
    await page.locator('#toggle-lang-btn').click();
  }
  await switchMode('side-by-side');
  await expect(label).toHaveValue('Edited');
  await switchMode('diff');
  await page.reload();
  await openProps();
  await expect(notice).toBeVisible();
  await variation.click();
  await page.getByRole('menuitemradio', { name: 'Secondary', exact: true }).click();
  await expect(label).toBeVisible();
  await expect(notice).toHaveCount(0);
});

test('Impact views expose one main landmark and no duplicate banners', async ({ page }, info) => {
  await page.setViewportSize({ width: info.project.name === 'mobile' ? 390 : 1440, height: 850 });
  await page.goto('/?view=impact&section=cuts&to=v1-4-0-rc-2');
  await expect(page.locator('.cuts-section-heading')).toBeVisible();
  for (const section of ['cuts', 'prs', 'support', 'graph', 'analytics'] as const) {
    if (section !== 'cuts') {
      await page.locator('.impact-nav-item').filter({ hasText: {
        prs: 'Alterações', support: 'Suporte', graph: 'Grafo', analytics: 'Analytics',
      }[section] }).click();
    }
    const { violations } = await new AxeBuilder({ page })
      .withRules(['landmark-no-duplicate-banner', 'landmark-unique', 'landmark-one-main', 'region'])
      .analyze();
    expect(violations.map(({ id, nodes }) => ({ id, targets: nodes.map(node => node.target) }))).toEqual([]);
    await expect(page.getByRole('main')).toHaveCount(1);
    await expect(page.getByRole('heading', { level: 1 })).toHaveCount(1);
  }
});

test('Support has a primary heading and readable statuses in both themes', async ({ page, isMobile }) => {
  await page.setViewportSize({ width: isMobile ? 390 : 1440, height: 850 });
  await page.goto('/?view=impact&section=support');
  await expect(page.locator('.support-table tbody tr')).toHaveCount(4);
  await page.addStyleTag({ content: '* { transition: none !important; }' });
  for (const theme of ['dark', 'light']) {
    if (theme === 'light') await page.locator('#toggle-studio-theme-btn').click();
    await expect(page.locator('html')).toHaveAttribute('data-studio-theme', theme);
    const { violations } = await new AxeBuilder({ page })
      .withRules(['color-contrast', 'page-has-heading-one']).analyze();
    expect.soft(violations.flatMap(v => v.nodes.map(n => [v.id, n.target, n.failureSummary])), theme).toEqual([]);
  }
  const title = page.getByRole('heading', { level: 1 });
  await expect(title).toHaveText('Chamados de suporte');
  await page.locator('#toggle-lang-btn').click();
  await expect(title).toHaveText('Support requests');
});

test('Support keeps filters through graph navigation and resets them on file changes', async ({ page }) => {
  await page.goto('/?view=impact&section=support');
  const search = page.getByRole('searchbox');
  const status = page.getByRole('button', { name: /^Status / });
  const rows = page.locator('.support-table tbody tr');
  await search.fill('#106');
  await status.click();
  await page.getByRole('menuitemradio', { name: 'Defeito confirmado' }).click();
  await expect(rows).toHaveCount(1);
  await rows.getByRole('button', { name: 'ds_badge' }).click();
  await expect(page).not.toHaveURL(/106/);
  await page.getByRole('button', { name: /Voltar ao suporte/ }).click();
  await expect(search).toHaveValue('#106');
  await expect(status).toContainText('Defeito confirmado');
  await expect(rows).toHaveCount(1);
  await expect(page).not.toHaveURL(/106/);
  await page.locator('.impact-page-actions input[type=file]').setInputFiles({
    name: 'support.json', mimeType: 'application/json',
    buffer: Buffer.from(JSON.stringify({ schemaVersion: 1, issues: [
      { id: 'LOCAL', componentId: 'ds_button', scenario: 'Example', status: 'pending' },
    ] })),
  });
  await expect(search).toHaveValue('');
  await expect(status).toContainText('Todos os status');
  await expect(rows).toContainText('LOCAL');
  await search.fill('LOCAL');
  await page.getByRole('button', { name: 'Fechar arquivo local' }).click();
  await expect(search).toHaveValue('');
  await expect(rows).toHaveCount(4);
});

test('Impact analytics and graph expose localized headings and graph labels', async ({ page, isMobile }) => {
  await page.setViewportSize({ width: isMobile ? 390 : 1440, height: 850 });
  for (const section of ['analytics', 'graph']) {
    await page.goto('/?view=impact&section=' + section + '&component=ds_button');
    const heading = page.getByRole('heading', { level: 1 });
    const nodes = page.locator('g.graph-node');
    if (section === 'graph') await expect(nodes.first()).toBeVisible();
    for (const lang of ['pt', 'en']) {
      const title = section === 'graph' ? (lang === 'pt' ? 'Grafo' : 'Graph') : 'Analytics';
      await expect(heading).toHaveText([title]);
      const { violations } = await new AxeBuilder({ page })
        .withRules(['page-has-heading-one', 'label-content-name-mismatch']).analyze();
      expect.soft(violations.map(v => [v.id, v.nodes.length])).toEqual([]);
      if (lang === 'pt') await page.locator('#toggle-lang-btn').click();
    }
    await page.locator('#toggle-lang-btn').click();
  }
});

test('review actions fit narrow screens in both themes', async ({ page, isMobile }) => {
  if (!isMobile) return;
  await page.setViewportSize({ width: 320, height: 800 });
  for (const theme of ['light', 'dark']) {
    await page.goto(`/?compare=1&component=ds_button&theme=${theme}`);
    const bar = page.locator('.review-bar');
    await expect(bar).toBeVisible();
    for (const button of await bar.getByRole('button').all()) {
      const box = (await button.boundingBox())!;
      expect(box.x).toBeGreaterThanOrEqual(0);
      expect(box.x + box.width).toBeLessThanOrEqual(320);
      expect(await button.evaluate(el => el.scrollWidth <= el.clientWidth)).toBe(true);
      expect(await button.evaluate(el => el.scrollHeight <= el.clientHeight)).toBe(true);
    }
  }
  await page.locator('#toggle-lang-btn').tap();
  await page.locator('#toggle-inspector-btn').tap();
  await expect(page.getByRole('button', { name: 'Close inspector', exact: true })).toBeVisible();
});

test('desktop inspector does not duplicate the existing toggle', async ({ page, isMobile }) => {
  if (isMobile) return;
  await expect(page.locator('#toggle-inspector-btn')).toBeVisible();
  await expect(page.locator('.inspector-close')).toBeHidden();
});

test('overlay inspector closes by touch and Escape', async ({ page, isMobile }) => {
  if (!isMobile) return;
  for (const [width, height, compare] of [[320, 800, 0], [768, 1024, 1], [1024, 768, 1]] as const) {
    await page.setViewportSize({ width, height });
    await page.goto(`/?compare=${compare}&component=ds_button`);
    const inspector = page.getByRole('complementary', { name: 'Inspetor' });
    const toggle = page.locator('#toggle-inspector-btn');
    if (!await inspector.isVisible()) await toggle.tap();
    const close = inspector.getByRole('button', { name: 'Fechar inspetor' });
    await expect(close).toBeVisible();
    await close.tap();
    await expect(inspector).toHaveCount(0);
    await toggle.tap();
    await expect(inspector).toBeVisible();
    await page.keyboard.press('Escape');
    await expect(inspector).toHaveCount(0);
  }
});

test('direct review prepares a request without sending it', async ({ page, context }) => {
  await context.grantPermissions(['clipboard-read', 'clipboard-write']);
  const request = page.getByRole('button', { name: 'Solicitar alterações' });
  await expect(request).toBeInViewport({ ratio: 1 });
  await request.click();
  const dialog = page.getByRole('dialog');
  await expect(dialog.getByText('Enviar solicitação')).toHaveCount(0);
  const copy = dialog.getByRole('button', { name: 'Copiar solicitação' });
  await expect(copy).toBeDisabled();
  await dialog.locator('textarea').fill('Ajustar o espaçamento');
  await copy.click();
  await expect(dialog).toBeHidden();
  const draft = await page.evaluate(() => navigator.clipboard.readText());
  expect(draft).toContain('ds_button');
  expect(draft).toContain('Ajustar o espaçamento');
});
