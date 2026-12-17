import { expect, test } from '@playwright/test';

test('groups changed metadata, opens search results and restores linked selection', async ({ page, isMobile }) => {
  await page.route('**/morphix-branches.json*', route => route.fulfill({ json: {
    defaultBranch: 'main', branches: [{ slug: 'main' }, { slug: 'test' }],
  } }));
  const item = (id: string, category: string, kind?: string, tags: string[] = []) => ({
    id, title: id, category, kind, tags, sourcePaths: [], previewFiles: [],
    stories: [{ id: 'default', name: 'Default' }, { id: 'second', name: 'Second' }],
  });
  await page.route('**/morphix_manifest.json*', route => route.fulfill({ json: {
    schemaVersion: 1, build: { branch: 'test', branchSlug: 'test', shortSha: 'abc123' },
    components: [item('Button', 'Actions'), ...Array.from({ length: 24 }, (_, i) => item(`Widget${i}`, 'Actions')), item('Tracking', 'Pages', 'page'), item('Signup', 'Flows', 'page', ['morphix:flow'])],
  } }));
  await page.route('**/morphix-diff/report.json*', route => route.fulfill({ json: {
    schemaVersion: 1, components: Object.fromEntries(
      ['Button', ...Array.from({ length: 24 }, (_, i) => `Widget${i}`), 'Tracking', 'Signup']
        .map(id => [id, { status: 'changed', stories: {} }]),
    ),
  } }));
  await page.goto('/?compare=0&component=Button');
  if (isMobile && !(await page.locator('.sidebar').isVisible())) await page.locator('#toggle-sidebar-btn').click();
  const sidebar = page.locator('.sidebar');
  const components = sidebar.getByRole('button', { name: 'Componentes 25' });
  const pages = sidebar.getByRole('button', { name: 'Páginas 1' });
  const flows = sidebar.getByRole('button', { name: 'Fluxos 1' });
  await expect(components).toHaveAttribute('aria-expanded', 'true');
  await expect(pages).toHaveAttribute('aria-expanded', 'false');
  const list = sidebar.locator('.sidebar-list');
  expect(await list.evaluate(el => el.scrollHeight > el.clientHeight)).toBe(true);
  expect(await list.evaluate(el => [...el.querySelectorAll('*')].some(child =>
    /auto|scroll/.test(getComputedStyle(child).overflowY) && child.scrollHeight > child.clientHeight,
  ))).toBe(false);
  await flows.scrollIntoViewIfNeeded();
  await expect(flows).toBeInViewport();
  await expect(sidebar.locator('#sidebar-search')).toBeInViewport();
  expect(await list.evaluate(el => el.scrollTop)).toBeGreaterThan(0);
  await pages.click();
  await flows.click();
  await expect(sidebar.locator('#nav-component-Signup')).toBeVisible();
  await flows.click();
  await sidebar.locator('#sidebar-search').fill('Signup');
  await expect(sidebar.locator('#nav-component-Signup')).toBeVisible();
  await sidebar.locator('#nav-component-Signup').click();
  if (isMobile && !(await sidebar.isVisible())) await page.locator('#toggle-sidebar-btn').click();
  await sidebar.locator('#sidebar-search').fill('');
  await expect(components).toHaveAttribute('aria-expanded', 'true');
  await expect(pages).toHaveAttribute('aria-expanded', 'true');
  await expect(flows).toHaveAttribute('aria-expanded', 'true');
  await expect(sidebar.locator('#nav-component-Signup')).toBeVisible();
  await page.goto('/?compare=0&component=Tracking');
  if (isMobile && !(await page.locator('.sidebar').isVisible())) await page.locator('#toggle-sidebar-btn').click();
  await expect(sidebar.locator('#nav-component-Tracking')).toBeVisible();
  await expect(pages).toHaveAttribute('aria-expanded', 'true');
  await expect(components).toHaveAttribute('aria-expanded', 'false');
  await page.goto('/?compare=0&component=Widget9');
  if (isMobile && !(await sidebar.isVisible())) await page.locator('#toggle-sidebar-btn').click();
  await expect(sidebar.locator('#nav-component-Widget9')).toBeInViewport();
});

test('review excludes unchanged components from links, search and keyboard navigation', async ({ page, isMobile }) => {
  const item = (id: string) => ({
    id, title: id, category: 'Actions', tags: [], sourcePaths: [], previewFiles: [],
    stories: [{ id: 'default', name: 'Default' }],
  });
  await page.route('**/morphix-branches.json*', route => route.fulfill({ json: {
    defaultBranch: 'main', branches: [{ slug: 'main' }, { slug: 'test' }],
  } }));
  await page.route('**/morphix_manifest.json*', route => route.fulfill({ json: {
    schemaVersion: 1, build: { branch: 'test', branchSlug: 'test', shortSha: 'abc123' },
    components: ['Changed', 'Unchanged', 'CaptureIssue'].map(item),
  } }));
  await page.route('**/morphix-diff/report.json*', route => route.fulfill({ json: {
    schemaVersion: 1,
    components: {
      Changed: { status: 'changed', stories: {} },
      Unchanged: { status: 'unchanged', stories: {} },
      CaptureIssue: { status: 'changed', stories: {} },
    },
    captureIssues: [{ componentId: 'CaptureIssue', storyId: 'default', theme: 'light', side: 'head', reason: 'empty' }],
  } }));
  for (const url of ['/', '/?compare=0&component=Unchanged']) {
    await page.goto(url);
    await expect(page.locator('#view-tab-compare')).toHaveClass(/active/);
    await expect(page).not.toHaveURL(/component=Unchanged/);
    if (isMobile && !(await page.locator('.sidebar').isVisible())) await page.locator('#toggle-sidebar-btn').click();
    const sidebar = page.locator('.sidebar');
    await expect(sidebar.locator('#nav-component-Changed')).toBeVisible();
    await expect(sidebar.locator('#nav-component-CaptureIssue')).toBeVisible();
    await expect(sidebar.locator('#nav-component-Unchanged')).toHaveCount(0);
    await expect(sidebar.locator('.capture-issue-badge')).toContainText('Verificar captura');
    await expect(sidebar.locator('[id^="filter-"]')).toHaveCount(0);
    const check = sidebar.locator('#review-check-Changed');
    await check.click();
    await expect(check).toHaveAttribute('aria-pressed', 'true');
    await expect(sidebar.locator('#nav-component-Changed')).toBeVisible();
    await check.click();
    await expect(check).toHaveAttribute('aria-pressed', 'false');
    await expect(sidebar.locator('#sidebar-search')).toHaveAttribute('placeholder', 'Buscar alterações');
    await expect(sidebar.locator('kbd')).toHaveCount(0);
    await page.keyboard.press('/');
    await expect(sidebar.locator('#sidebar-search')).toBeFocused();
    await sidebar.locator('#sidebar-search').fill('Unchanged');
    await expect(sidebar.locator('#nav-component-Unchanged')).toHaveCount(0);
    await sidebar.locator('#sidebar-search').fill('');
    await sidebar.locator('#sidebar-search').blur();
    for (const key of ['j', 'j', 'k', 'k']) {
      await page.keyboard.press(key);
      await expect(page).not.toHaveURL(/component=Unchanged/);
    }
  }

  await page.route('**/morphix-diff/report.json*', route => route.fulfill({
    json: { schemaVersion: 1, components: {} },
  }));
  await page.goto('/?compare=1&component=Unchanged');
  await expect(page.getByText('Nenhuma alteração encontrada nesta comparação.')).toBeVisible();
  await expect(page.locator('.sidebar, .review-bar')).toHaveCount(0);
});
