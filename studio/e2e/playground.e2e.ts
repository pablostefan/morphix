import { expect, test } from '@playwright/test';

test('Playground stays on the published catalog and matches code and readings to its story', async ({ page, baseURL }) => {
  const requests: string[] = [];
  await page.route('**/*', route => {
    const url = new URL(route.request().url());
    if (url.origin !== baseURL) return route.abort();
    if (url.pathname.endsWith('.json') || url.searchParams.has('embed')) requests.push(url.pathname);
    if (url.pathname.endsWith('/morphix_manifest.json')) return route.fulfill({ json: {
      schemaVersion: 1, build: { branch: 'release', sha: '12345678' },
      tokens: [
        { ref: 'DsSpacing.md', category: 'spacing', value: '16' },
        { ref: 'DsColor.primary', category: 'color', value: '0xFF336699' },
        { ref: 'DsRadius.sm', category: 'radius', value: '6' },
        { ref: 'DsDuration.fast', category: 'duration', value: '150ms' },
      ],
      components: [{ id: 'button', importUri: 'package:ui/button.dart', title: 'Button', category: 'UI', stories: [
        { id: 'primary', name: 'Primary', code: "Button(label: 'OK')",
          codeBindings: [{ id: 'label', start: 14, end: 18, kind: 'string' }] }, { id: 'icon', name: 'Icon' },
      ] }, { id: 'orders', title: 'Orders', kind: 'page', stories: [] },
        { id: 'flow', title: 'Signup', kind: 'page', tags: ['morphix:flow'], stories: [] },
        { id: 'card', title: 'Card', stories: [] }, { id: 'avatar', title: 'Avatar', stories: [{ id: 'basic', name: 'Basic' }] }],
    } });
    if (url.pathname.endsWith('/a11y.json')) return route.fulfill({ json: {
      schemaVersion: 1, stories: [{ component: 'button', story: 'primary', textScale: 1,
        nodes: [], findings: [], reading: ['Continuar, botão'] }, { component: 'button', story: 'primary', textScale: 2,
        nodes: [], findings: [], reading: ['Grande'] }],
    } });
    if (url.searchParams.has('gallery')) return route.fulfill({ contentType: 'text/html', body: '' });
    if (url.searchParams.has('embed')) return route.fulfill({ contentType: 'text/html', body: `<script>
      parent.postMessage(JSON.stringify({ source: 'morphix-flutter', type: 'ready',
        componentId: new URLSearchParams(location.search).get('component'),
        storyId: new URLSearchParams(location.search).get('story'),
        knobs: [{ id: 'label', label: 'Label', type: 'text', defaultValue: 'OK' }] }), '*');
    </script>` });
    return route.continue();
  });
  await page.goto('/playground.html?head=feature&compare=1#component=button');
  await expect(page.locator('.pg-version')).toHaveText('release');
  const menu = page.locator('.pg-menu');
  if (await menu.isVisible()) await menu.click();
  await expect(page.locator('nav h2')).toHaveText(['Fundamentos', 'Componentes', 'Páginas', 'Fluxos']);
  await expect(page.locator('nav .catalog-kind').first().locator('a')).toHaveText(
    ['Cores', 'Espaçamento', 'Raio dos cantos', 'Duração']);
  const icons = await page.locator('nav .catalog-kind').evaluateAll(groups =>
    groups.map(group => group.querySelector('a svg')?.getAttribute('class')));
  expect(icons).toEqual(['layers', 'box', 'smartphone', 'workflow'].map(name => expect.stringContaining('lucide-' + name)));
  const group = page.locator('nav').getByRole('button', { name: 'Componentes' });
  await group.click();
  await expect(page.getByRole('link', { name: 'Card' })).toBeHidden();
  await page.getByRole('searchbox').fill('card');
  await expect(page.getByRole('link', { name: 'Card' })).toBeVisible();
  await page.getByRole('searchbox').clear();
  await expect(group).toHaveAttribute('aria-expanded', 'false');
  await group.click();
  if (await menu.isVisible()) await menu.click();
  await expect(page.locator('iframe')).toHaveCSS('width', '390px');
  await expect(page.locator('iframe')).toHaveAttribute('src', /morphix-playground-static.*story=primary/);
  await page.getByLabel('Label').fill('Next');
  await expect(page.locator('.knobs-panel')).toHaveCSS('position', 'static');
  await expect(page.locator('.knobs-panel')).not.toContainText('Head');
  await page.getByRole('tab', { name: 'Propriedades', selected: true }).press('ArrowRight');
  await expect(page.getByRole('tab', { name: 'Implementação' })).toBeFocused();
  await expect(page.locator('.knobs-panel')).toBeHidden();
  await expect(page.locator('pre')).toHaveText("Button(label: 'Next')");
  await page.evaluate(() => Object.defineProperty(navigator, 'clipboard', {
    value: { writeText: async (text: string) => { document.body.dataset.copied = text; } },
  }));
  await page.getByRole('button', { name: 'Copiar código' }).click();
  await expect(page.locator('body')).toHaveAttribute('data-copied', "Button(label: 'Next')");
  await page.getByRole('tab', { name: 'Implementação' }).focus();
  await page.keyboard.press('Home');
  await expect(page.getByLabel('Label')).toHaveValue('Next');
  await page.keyboard.press('End');
  await expect(page.getByRole('tab', { name: 'Acessibilidade' })).toBeFocused();
  await expect(page.locator('.a11y-scales')).toHaveCount(0);
  await expect(page.locator('.a11y-reading')).toContainText('Continuar');
  const story = page.getByRole('button', { name: /^Story / });
  await story.focus();
  await page.keyboard.press('Enter');
  await expect(page.getByRole('menuitemradio', { name: 'Primary' })).toBeFocused();
  const menuBox = await page.getByRole('menu').boundingBox();
  const field = (await story.boundingBox())!;
  expect(menuBox!.y).toBeGreaterThan(field.y + field.height);
  await page.keyboard.press('ArrowDown');
  await page.keyboard.press('Enter');
  await expect(page.locator('pre, .a11y-reading')).toHaveCount(0);
  await expect(page.locator('main')).toContainText('Esta story ainda não tem relatório');
  await expect(story).toBeFocused({ timeout: 1000 });
  if (await menu.isVisible()) await menu.click();
  await page.getByRole('searchbox').fill('ava');
  await page.getByRole('link', { name: 'Avatar' }).click();
  await expect(page.locator('h1')).toHaveText('Avatar');
  await page.getByRole('button', { name: 'EN', exact: true }).click();
  await expect(page.getByRole('tab', { name: 'Implementation' })).toBeVisible();
  await page.goBack();
  await expect(story).toHaveText('Icon');
  if (await menu.isVisible()) await menu.click();
  await page.getByRole('searchbox').fill('');
  await expect(page.locator('.pg-search')).toHaveCSS('outline-color', 'rgb(180, 186, 196)');
  await page.getByRole('searchbox').fill('DsSpacing.md');
  await expect(page.locator('nav .pg-list a')).toHaveText(['Spacing']);
  await page.getByRole('link', { name: 'Spacing' }).click();
  await expect(page.locator('main code')).toHaveText(['DsSpacing.md']);
  await expect(page).toHaveURL(/#view=tokens&category=spacing$/);
  if (await menu.isVisible()) await menu.click();
  await page.getByRole('searchbox').clear();
  await page.getByRole('link', { name: 'Colors' }).click();
  await expect(page.locator('main code')).toHaveText(['DsColor.primary']);
  await expect(page.locator('main i')).toHaveCSS('background-color', 'rgb(51, 102, 153)');
  await page.goBack();
  await expect(page.locator('h1')).toHaveText('Spacing');
  await page.goto('/playground.html#view=tokens');
  await expect(page.locator('main code')).toHaveCount(4);
  await page.getByRole('link', { name: 'Gallery' }).click();
  const foundations = page.locator('.pg-gallery section').first();
  await expect(foundations.locator('strong')).toHaveText(['Colors', 'Spacing', 'Corner radius', 'Duration']);
  await expect(foundations.locator('.pg-token-preview i').first()).toHaveCSS('background-color', 'rgb(51, 102, 153)');
  await page.getByRole('searchbox').fill('DsSpacing.md');
  await expect(page.locator('.pg-gallery .pg-card')).toHaveCount(1);
  await expect(page.locator('.pg-gallery [role=status]')).toHaveCount(0);
  await expect(foundations.locator('i')).toHaveCSS('height', '16px');
  await foundations.getByRole('link', { name: 'Spacing' }).click();
  await expect(page.locator('main code')).toHaveText(['DsSpacing.md']);
  expect(requests.every(path => path.startsWith('/morphix-playground-static/'))).toBe(true);
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true);
});

test('missing snapshot never opens a PR or demo', async ({ page }) => {
  await page.route('**/morphix_manifest.json*', route => route.fulfill({ status: 404 }));
  await page.goto('/playground.html?lang=en');
  await expect(page.getByRole('status')).toContainText('No published Playground');
  await expect(page.locator('iframe')).toHaveCount(0);
});

test('page preview fits both dimensions and expands without remounting', async ({ page }) => {
  await page.route('**/morphix_manifest.json*', route => route.fulfill({ json: {
    schemaVersion: 1, components: [{ id: 'orders', title: 'Orders', kind: 'page', viewport: { width: 390, height: 844 },
      stories: [{ id: 'default', name: 'Default', code: 'Orders()' }] }],
  } }));
  await page.route('**/*embed=1*', route => route.fulfill({ contentType: 'text/html', body: 'Orders' }));
  await page.route('**/*gallery=1*', route => route.fulfill({ contentType: 'text/html', body: '' }));
  await page.goto('/playground.html?lang=en');
  const well = page.locator('.pg-screen-well');
  await expect(well).toBeVisible();
  expect(await well.evaluate(el => {
    const outer = el.getBoundingClientRect();
    const inner = el.querySelector('.pg-thumb')!.getBoundingClientRect();
    return inner.height > inner.width && inner.height < outer.height &&
      Math.abs(inner.left + inner.right - outer.left - outer.right) < 2 &&
      Math.abs(inner.top + inner.bottom - outer.top - outer.bottom) < 2;
  })).toBe(true);
  await page.locator('.pg-card').click();
  const screen = page.locator('.preview-screen');
  await page.getByRole('tab', { name: 'Implementation' }).click();
  await expect(page.locator('pre')).toHaveText('Orders()');
  await expect(page.getByRole('button', { name: 'Story' })).toHaveCount(0);
  await expect.poll(async () => screen.evaluate(el => {
    const r = el.getBoundingClientRect();
    const pane = el.parentElement!.getBoundingClientRect();
    return r.width > 200 && r.width <= 390 && r.width <= pane.width && r.bottom <= innerHeight
      && r.top - pane.top >= 23 && pane.bottom - r.bottom >= 23;
  })).toBe(true);
  const iframe = await page.locator('iframe').elementHandle();
  await page.getByRole('button', { name: 'Expand preview' }).click();
  await expect(page.locator('.pg-docs')).toBeHidden();
  const zoom = page.getByRole('button', { name: 'Zoom' });
  await zoom.click();
  await page.keyboard.press('Escape');
  await expect(page.locator('.pg-docs')).toBeHidden();
  await zoom.click();
  await page.getByRole('menuitemradio', { name: '100%', exact: true }).click();
  await expect(screen).toHaveCSS('width', '390px');
  await page.keyboard.press('Escape');
  await expect(page.locator('.pg-docs')).toBeVisible();
  expect(await iframe?.evaluate(element => element.isConnected)).toBe(true);
});

test('improvement requests send a marked preview directly and preserve answers on failure', async ({ page }) => {
  await page.route('**/morphix_manifest.json*', route => route.fulfill({ json: {
    schemaVersion: 1, build: { sha: '12345678' }, components: [{ id: 'button', title: 'Button',
      stories: [{ id: 'primary', name: 'Primary' }] }],
  } }));
  await page.route('**/*embed=1*', route => route.fulfill({ contentType: 'text/html', body: `<script>
    parent.postMessage(JSON.stringify({ source: 'morphix-flutter', type: 'ready',
      componentId: 'button', storyId: 'primary',
      knobs: [{ id: 'label', label: 'Label', type: 'text', defaultValue: 'OK' }] }), '*');
  </script>` }));
  const teams: string[] = [];
  await page.route('https://teams.microsoft.com/**', route => { teams.push(route.request().url()); return route.abort(); });
  await page.goto('/playground.html?lang=en&private=secret#component=button');
  await page.getByLabel('Label').fill('New text');
  await page.getByRole('button', { name: 'Request an improvement' }).click();
  const overlay = page.locator('.pg-mark');
  await overlay.click();
  await expect(overlay.locator('.review-capture-pin')).toBeVisible();
  await page.getByRole('button', { name: 'Clear mark' }).click();
  await expect(overlay.locator('.review-capture-pin')).toHaveCount(0);
  await overlay.scrollIntoViewIfNeeded();
  const box = (await overlay.boundingBox())!;
  await page.mouse.move(box.x + 30, box.y + 60);
  await page.mouse.down();
  await page.mouse.move(box.x + 100, box.y + 110);
  await page.mouse.up();
  await expect(overlay.locator('.review-capture-region')).toBeVisible();
  const requests: { link: string; problem: string; expected: string }[] = [];
  await page.route('**/api/playground/requests', route => {
    expect(route.request().method()).toBe('POST');
    requests.push(route.request().postDataJSON());
    return requests.length === 1 ? route.fulfill({ status: 502 }) : route.fulfill({ json: { accepted: true } });
  });
  const send = page.getByRole('button', { name: 'Send to Teams' });
  await expect(send).toBeDisabled();
  await page.getByLabel('What problem did you find?').fill('Low contrast');
  await expect(send).toBeDisabled();
  await page.getByLabel('How should it work?').fill('Increase contrast');
  await send.click();
  await expect(page.getByRole('alert')).toContainText('could not be confirmed');
  expect(requests[0].link).not.toMatch(/props=|secret/);
  await page.getByRole('checkbox').check();
  await send.click();
  await expect(page.getByRole('dialog')).toContainText('workflow accepted');
  expect(requests).toHaveLength(2);
  const { link } = requests[1];
  expect(requests[1]).toEqual({ link, problem: 'Low contrast', expected: 'Increase contrast' });
  await page.keyboard.press('Escape');
  await expect(page.getByRole('button', { name: 'Request an improvement' })).toBeFocused();
  await page.getByRole('button', { name: 'Request an improvement' }).click();
  await expect(overlay).toBeFocused();
  await page.keyboard.press('Enter');
  await page.keyboard.press('ArrowRight');
  await expect(overlay.locator('.review-capture-pin')).toBeVisible();
  await page.keyboard.press('Escape');
  await page.goto(link);
  await expect(page.locator('.review-capture-region')).toBeVisible();
  await expect(page.getByLabel('Label')).toHaveValue('New text');
  await page.goto(link.replace('version=12345678', 'version=old'));
  await expect(page.locator('.review-capture-region')).toHaveCount(0);
  await expect(page.locator('.pg-docs')).toContainText('outra versão');
  expect(teams).toEqual([]);
});

test('gallery previews visible stories, matches both names and restores results', async ({ page, isMobile }) => {
  await page.emulateMedia({ reducedMotion: 'reduce' });
  await page.route('**/morphix_manifest.json*', route => route.fulfill({ json: {
    schemaVersion: 1, components: [
      { id: 'cta', title: 'Action', className: 'DsButton', figmaName: 'Botão de ação', stories: [{ id: 'main', name: 'Main' }] },
      ...Array.from({ length: 40 }, (_, i) => ({ id: 'card' + i, title: 'Card ' + i, stories: [{ id: 'basic', name: 'Basic' }] })),
    ],
  } }));
  let loads = 0;
  await page.route('**/*gallery=1*', route => {
    loads++;
    return route.fulfill({ contentType: 'text/html', body: `<script>
      let next = 0;
      const views = new Map();
      window.morphixGallery = {
        addView({hostElement, initialData}) {
          const id = ++next;
          hostElement.dataset.preview = initialData;
          views.set(id, hostElement);
          return id;
        },
        removeView(id) {
          delete views.get(id).dataset.preview;
          views.delete(id);
        }
      };
      parent.postMessage('morphix-gallery-ready', location.origin);
    </script>` });
  });
  await page.route('**/*embed=1*', route => route.fulfill({ contentType: 'text/html', body: `<script>
    parent.postMessage(JSON.stringify({ source: 'morphix-flutter', type: 'ready',
      componentId: 'cta', storyId: 'main', knobs: [] }), '*');
  </script>` }));
  await page.goto('/playground.html');
  const cards = page.locator('.pg-card');
  await expect(cards).toHaveCount(41);
  await expect(cards.locator('.pg-screen-well')).toHaveCount(0);
  await expect(page.locator('.pg-engine')).toHaveCount(1);
  await expect(cards.locator('iframe')).toHaveCount(0);
  const first = cards.first().locator('.pg-thumb');
  const last = cards.last().locator('.pg-thumb');
  await expect(first).toHaveAttribute('data-preview', /component=cta&story=main.*pauseMotion=1.*thumbnail=1/);
  await expect(last).not.toHaveAttribute('data-preview');
  await page.getByRole('button', { name: 'Reproduzir animações' }).click();
  await expect(first).toHaveAttribute('data-preview', /thumbnail=1/);
  await expect(first).not.toHaveAttribute('data-preview', /pauseMotion/);
  await cards.last().scrollIntoViewIfNeeded();
  await expect(last).toHaveAttribute('data-preview', /component=card[0-9]+/);
  await expect(first).not.toHaveAttribute('data-preview');
  await cards.first().scrollIntoViewIfNeeded();
  await expect(first).toHaveAttribute('data-preview', /component=cta/);
  expect(loads).toBe(1);
  const search = page.getByRole('searchbox');
  await search.fill('ds_button');
  await expect(cards).toHaveCount(1);
  await search.fill('botao de acao');
  await expect(cards).toHaveText(['DsButtonFigma · Botão de ação']);
  await cards.press('Enter');
  await expect(page.locator('h1')).toHaveText('Action');
  await expect(page.locator('.pg-title button svg')).toHaveCSS('color', 'rgb(255, 90, 31)');
  await expect(page.locator(isMobile ? 'header .pg-return' : 'nav .pg-return')).toBeVisible();
  await page.getByRole('link', { name: 'Galeria' }).click();
  await expect(search).toHaveValue('botao de acao');
  await search.clear();
  await cards.last().click();
  await page.goBack();
  await expect(cards.last()).toBeInViewport();
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true);
});
