import { expect, test } from '@playwright/test';

test('groups catalog metadata, opens search results and restores linked selection', async ({ page, isMobile }) => {
  const item = (id: string, category: string, kind?: string, tags: string[] = []) => ({
    id, title: id, category, kind, tags, sourcePaths: [], previewFiles: [],
    stories: [{ id: 'default', name: 'Default' }, { id: 'second', name: 'Second' }],
  });
  await page.route('**/morphix_manifest.json*', route => route.fulfill({ json: {
    schemaVersion: 1, build: { branch: 'test', branchSlug: 'test', shortSha: 'abc123' },
    components: [item('Button', 'Actions'), ...Array.from({ length: 12 }, (_, i) => item(`Widget${i}`, 'Actions')), item('Tracking', 'Pages', 'page'), item('Signup', 'Flows', 'page', ['morphix:flow'])],
  } }));
  await page.goto('/?compare=0&component=Button');
  if (isMobile && !(await page.locator('.sidebar').isVisible())) await page.locator('#toggle-sidebar-btn').click();
  const sidebar = page.locator('.sidebar');
  const components = sidebar.getByRole('button', { name: 'Componentes 13' });
  const pages = sidebar.getByRole('button', { name: 'Páginas 1' });
  const flows = sidebar.getByRole('button', { name: 'Fluxos 1' });
  await expect(components).toHaveAttribute('aria-expanded', 'true');
  await expect(pages).toHaveAttribute('aria-expanded', 'false');
  await expect(flows).toBeInViewport();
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
