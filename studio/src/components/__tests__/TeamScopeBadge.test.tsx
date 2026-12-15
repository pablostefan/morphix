import { renderToStaticMarkup } from 'react-dom/server';
import { expect, it } from 'vitest';
import { TeamScopeBadge } from '../TeamScopeBadge';

it('keeps the original badge when no valid directory is configured', () => {
  const html = renderToStaticMarkup(<TeamScopeBadge scope="design" />);
  expect(html).toContain('Escopo da equipe: design');
  expect(html).not.toContain('<button');
  expect(renderToStaticMarkup(<TeamScopeBadge scope="design" teamSites={{ other: 'https://example.com' }} />)).not.toContain('<dialog');
});

it('renders a directory of clean links and identifies the current team', () => {
  const html = renderToStaticMarkup(<TeamScopeBadge scope="design" teamSites={{ design: 'https://example.com/design', checkout: 'https://example.com/checkout' }} />);
  expect(html).toContain('aria-haspopup="dialog"');
  expect(html).toContain('Equipe atual');
  expect(html).toContain('href="https://example.com/checkout"');
  expect(html).toContain('referrerPolicy="no-referrer"');
});
