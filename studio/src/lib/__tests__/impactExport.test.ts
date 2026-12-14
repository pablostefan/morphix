import { afterEach, describe, expect, it, vi } from 'vitest';

import {
  downloadTextFile,
  escapeCsvCell,
  escapeMarkdownCell,
  exportCutDiffCsv,
  exportCutDiffMarkdown,
  exportInventoryCsv,
  exportInventoryMarkdown,
  exportJson,
  exportPrDetailCsv,
  exportPrDetailMarkdown,
  exportPrListCsv,
  exportPrListMarkdown,
  toCsv,
} from '../impactExport';
import type {
  ImpactCutDiff,
  ImpactInventory,
  ImpactPrDetail,
  ImpactPrIndexEntry,
} from '../../types/morphix';

afterEach(() => {
  vi.unstubAllGlobals();
  vi.restoreAllMocks();
});

const sampleInventory: ImpactInventory = {
  schemaVersion: 1,
  generatedAt: '2026-12-13T12:00:00Z',
  branch: 'main',
  sha: 'abc1234',
  counts: {
    components: 42,
    tokens: 18,
    pages: 6,
    consumers: 3,
  },
  items: [
    {
      id: 'ds_button',
      title: 'Button | Primary',
      package: 'design_system',
      kind: 'component',
      category: 'Actions\nCore',
      documented: true,
      hasPreview: true,
      storyCount: 5,
      dependentsCount: 12,
    },
    {
      id: 'ds_alert',
      title: '<script>alert(1)</script>',
      package: 'design_system',
      kind: 'page',
      category: 'Feedback',
      documented: false,
      hasPreview: false,
      storyCount: 1,
      dependentsCount: 0,
    },
  ],
  tokens: [
    {
      id: 'tok_primary',
      name: 'colorPrimary',
      package: 'design_tokens',
      file: 'lib/tokens/colors.dart',
      dependentsCount: 9,
    },
  ],
};

const samplePrList: ImpactPrIndexEntry[] = [
  {
    number: '42',
    title: 'Update Button | padding <script>xss</script>\nnext line',
    branch: 'feat/button-padding',
    branchSlug: 'feat-button-padding',
    baseBranch: 'main',
    author: 'alice',
    state: 'open',
    sha: 'deadbeef',
    prUrl: 'https://github.com/acme/ui/pull/42',
    updatedAt: '2026-12-13T10:00:00Z',
    closedAt: null,
    previewAvailable: true,
    risk: 'high',
    changedCount: 2,
    impactedCount: 7,
    pagesImpacted: 2,
    visuallyChanged: 3,
    globalChange: false,
  },
  {
    number: '43',
    title: '=SUM(A1)',
    branch: '+cmd',
    branchSlug: 'cmd',
    baseBranch: 'main',
    author: '@bob',
    state: 'merged',
    sha: 'cafebabe',
    prUrl: 'javascript:alert(1)',
    updatedAt: '2026-12-12T08:00:00Z',
    closedAt: '2026-12-12T09:00:00Z',
    previewAvailable: false,
    risk: 'low',
    changedCount: 1,
    impactedCount: 0,
    pagesImpacted: 0,
    visuallyChanged: 0,
    globalChange: false,
  },
];

const samplePrDetail: ImpactPrDetail = {
  schemaVersion: 1,
  number: '42',
  title: 'Refine <script>DsButton</script> | spacing',
  branch: 'feat/button-spacing',
  branchSlug: 'feat-button-spacing',
  baseBranch: 'main',
  author: 'alice',
  state: 'open',
  sha: '11223344',
  baseSha: '00998877',
  prUrl: 'https://github.com/acme/ui/pull/42',
  updatedAt: '2026-12-13T11:30:00Z',
  closedAt: null,
  previewAvailable: true,
  risk: {
    level: 'high',
    reasons: ['Touches high-fanout component DsButton', 'Affects <page> Checkout'],
  },
  summary: {
    changedComponents: 2,
    internalImpacted: 2,
    pagesImpacted: 1,
    tokensChanged: 1,
    nonComponentFiles: 35,
    visuallyChanged: 1,
    a11yFindings: 0,
    fuzzFindings: 1,
    globalChange: true,
  },
  changedComponents: [
    {
      id: 'ds_button',
      title: 'Button',
      kind: 'component',
      category: 'Actions',
      change: 'modified',
      impactedCount: 4,
      visualStatus: 'changed',
      maxVisualDiffPercent: 2.5,
      explainHeadline: 'Padding | changed\non primary',
    },
    {
      id: 'ds_badge',
      title: 'Badge',
      kind: 'component',
      category: 'Display',
      change: 'added',
      impactedCount: 0,
    },
  ],
  impacted: [
    {
      id: 'ds_card',
      title: 'Card',
      kind: 'component',
      depth: 1,
      via: ['DsButton'],
      chain: ['DsCard', 'DsButton'],
      visualStatus: 'same',
      uncertain: false,
    },
    {
      id: 'checkout_page',
      title: 'Checkout Page',
      kind: 'page',
      depth: 2,
      via: ['DsCard', 'DsButton'],
      chain: ['CheckoutPage', 'DsCard', 'DsButton'],
      uncertain: true,
    },
  ],
  globals: [
    {
      id: 'morphix:theme',
      name: 'AppTheme',
      reason: 'changed',
      components: ['ds_button', 'ds_card'],
    },
  ],
  nonComponentFiles: Array.from({ length: 35 }, (_, i) => `lib/file_${i + 1}.dart`),
  externalImpact: null,
};

describe('escapeMarkdownCell', () => {
  it('escapes pipes, newlines and HTML angle brackets', () => {
    expect(escapeMarkdownCell('a | b\nc\r\nd <script>alert(1)</script>')).toBe(
      'a \\| b c d &lt;script&gt;alert(1)&lt;/script&gt;',
    );
  });
});

describe('escapeCsvCell and toCsv', () => {
  it('neutralizes leading formula characters', () => {
    expect(escapeCsvCell('=SUM(A1)')).toBe("'=SUM(A1)");
    expect(escapeCsvCell('+cmd')).toBe("'+cmd");
    expect(escapeCsvCell('-1')).toBe("'-1");
    expect(escapeCsvCell(-1)).toBe("'-1");
    expect(escapeCsvCell('@foo')).toBe("'@foo");
    expect(escapeCsvCell('\tcmd')).toBe("'\tcmd");
    expect(escapeCsvCell('\rcmd')).toBe("\"'\rcmd\"");
  });

  it('quotes cells according to RFC-4180 and handles nullish/booleans', () => {
    expect(escapeCsvCell(null)).toBe('');
    expect(escapeCsvCell(undefined)).toBe('');
    expect(escapeCsvCell(true)).toBe('true');
    expect(escapeCsvCell('hello, world')).toBe('"hello, world"');
    expect(escapeCsvCell('say "hi"')).toBe('"say ""hi"""');
    expect(escapeCsvCell('line1\nline2')).toBe('"line1\nline2"');
    expect(escapeCsvCell('=1,2')).toBe("\"'=1,2\"");
  });

  it('prefixes UTF-8 BOM and joins rows with CRLF and trailing CRLF', () => {
    const csv = toCsv(['col1', 'col2'], [
      ['a,b', '=1'],
      ['c', 42],
    ]);
    expect(csv.startsWith('\uFEFF')).toBe(true);
    expect(csv).toBe('\uFEFFcol1,col2\r\n"a,b",\'=1\r\nc,42\r\n');
  });
});

describe('exportInventoryMarkdown & exportInventoryCsv', () => {
  it('renders inventory markdown with KPIs, escaped items, and no undefined', () => {
    const md = exportInventoryMarkdown(sampleInventory);
    expect(md).toContain('# Design System Inventory');
    expect(md).toContain('`main`');
    expect(md).toContain('`abc1234`');
    expect(md).toContain('| Components | 42 |');
    expect(md).toContain('| Tokens | 18 |');
    expect(md).toContain('| Pages | 6 |');
    expect(md).toContain('| Consumers | 3 |');
    expect(md).toContain(
      '| Component | Package | Kind | Category | Documentation | Preview | Stories | Dependents |',
    );
    expect(md).toContain('Button \\| Primary');
    expect(md).toContain('Actions Core');
    expect(md).toContain('&lt;script&gt;alert(1)&lt;/script&gt;');
    expect(md).not.toContain('<script>');
    expect(md).not.toContain('undefined');
  });

  it('renders inventory CSV with exact headers and values', () => {
    const csv = exportInventoryCsv(sampleInventory);
    expect(csv.startsWith('\uFEFF')).toBe(true);
    const lines = csv.slice(1).split('\r\n');
    expect(lines[0]).toBe(
      'id,title,package,kind,category,documented,hasPreview,storyCount,dependentsCount',
    );
    expect(lines[1]).toBe(
      'ds_button,Button | Primary,design_system,component,"Actions\nCore",true,true,5,12',
    );
    expect(lines[2]).toBe(
      'ds_alert,<script>alert(1)</script>,design_system,page,Feedback,false,false,1,0',
    );
  });
});

describe('exportPrListMarkdown & exportPrListCsv', () => {
  it('renders PR list markdown with safe https links only and escapes content', () => {
    const md = exportPrListMarkdown(samplePrList, {
      title: 'Open PRs <script>',
      filterSummary: 'risk=high | state=open',
    });
    expect(md).toContain('# Open PRs &lt;script&gt;');
    expect(md).toContain('Filters: risk=high | state=open');
    expect(md).toContain('Count: 2');
    expect(md).toContain(
      '| PR | Title | Branch | Author | State | Risk | Changed | Impacted | Visual | Updated |',
    );
    expect(md).toContain('[#42](https://github.com/acme/ui/pull/42)');
    expect(md).toContain('Update Button \\| padding &lt;script&gt;xss&lt;/script&gt; next line');
    expect(md).toContain('| #43 |');
    expect(md).not.toContain('javascript:');
    expect(md).not.toContain('<script>');
    expect(md).not.toContain('undefined');
  });

  it('renders PR list CSV with formula neutralization and exact headers', () => {
    const csv = exportPrListCsv(samplePrList);
    expect(csv.startsWith('\uFEFF')).toBe(true);
    const lines = csv.slice(1).split('\r\n');
    expect(lines[0]).toBe(
      'number,title,branch,baseBranch,author,state,risk,changedCount,impactedCount,pagesImpacted,visuallyChanged,globalChange,updatedAt,prUrl',
    );
    expect(lines[2]).toContain("'=SUM(A1),'+cmd,main,'@bob");
  });
});

describe('exportPrDetailMarkdown & exportPrDetailCsv', () => {
  it('renders full PR detail markdown with all sections, 30-file cap, and zero undefined', () => {
    const md = exportPrDetailMarkdown(samplePrDetail);
    expect(md).toContain('# PR #42 — Refine &lt;script&gt;DsButton&lt;/script&gt; | spacing');
    expect(md).toContain('`feat/button-spacing` → `main`');
    expect(md).toContain('Author: alice');
    expect(md).toContain('State: open');
    expect(md).toContain('SHA: `11223344`');
    expect(md).toContain('[View PR](https://github.com/acme/ui/pull/42)');
    expect(md).toContain('## Risk: high');
    expect(md).toContain('- Touches high-fanout component DsButton');
    expect(md).toContain('- Affects &lt;page&gt; Checkout');
    expect(md).toContain('| Changed components | 2 |');
    expect(md).toContain(
      '| Component | Kind | Change | Impacted | Visual | Diff % | Explanation |',
    );
    expect(md).toContain('2.50%');
    expect(md).toContain('Padding \\| changed on primary');
    expect(md).toContain(
      '| Component | Kind | Depth | Chain | Visual | Uncertain |',
    );
    expect(md).toContain('CheckoutPage → DsCard → DsButton');
    expect(md).toContain('## Globals');
    expect(md).toContain('AppTheme');
    expect(md).toContain('## Non-component Files (35)');
    expect(md).toContain('`lib/file_30.dart`');
    expect(md).not.toContain('`lib/file_31.dart`');
    expect(md).toContain('... +5 more');
    expect(md).not.toContain('<script>');
    expect(md).not.toContain('undefined');
  });

  it('rejects unsafe PR URLs and omits globals section when empty', () => {
    const safePr: ImpactPrDetail = {
      ...samplePrDetail,
      prUrl: 'javascript:alert(1)',
      globals: [],
      nonComponentFiles: [],
    };
    const md = exportPrDetailMarkdown(safePr);
    expect(md).not.toContain('javascript:');
    expect(md).not.toContain('[View PR]');
    expect(md).not.toContain('## Globals');
    expect(md).toContain('## Non-component Files (0)');
    expect(md).not.toContain('undefined');
  });

  it('renders flat PR detail CSV for changed and impacted rows', () => {
    const csv = exportPrDetailCsv(samplePrDetail);
    expect(csv.startsWith('\uFEFF')).toBe(true);
    const lines = csv.slice(1).split('\r\n');
    expect(lines[0]).toBe(
      'relation,id,title,kind,changeOrDepth,viaOrCategory,chain,visualStatus',
    );
    expect(lines[1]).toBe(
      'changed,ds_button,Button,component,modified,Actions,,changed',
    );
    expect(lines[2]).toBe(
      'changed,ds_badge,Badge,component,added,Display,,',
    );
    expect(lines[3]).toBe(
      'impacted,ds_card,Card,component,1,DsButton,DsCard → DsButton,same',
    );
    expect(lines[4]).toBe(
      'impacted,checkout_page,Checkout Page,page,2,"DsCard, DsButton",CheckoutPage → DsCard → DsButton,',
    );
  });
});

describe('exportJson & downloadTextFile', () => {
  it('formats JSON with 2-space indentation and trailing newline', () => {
    expect(exportJson({ schemaVersion: 1, ok: true })).toBe(
      '{\n  "schemaVersion": 1,\n  "ok": true\n}\n',
    );
  });

  it('no-ops cleanly when document is undefined', () => {
    vi.stubGlobal('document', undefined);
    expect(() =>
      downloadTextFile('hello', 'report.txt', 'text/plain'),
    ).not.toThrow();
  });

  it('creates an anchor, triggers click, and revokes the object URL in DOM mode', () => {
    const click = vi.fn();
    const removeChild = vi.fn();
    const appendChild = vi.fn();
    const link = {
      href: '',
      download: '',
      style: { display: '' },
      click,
      parentNode: { removeChild },
    };
    vi.stubGlobal('document', {
      createElement: vi.fn(() => link),
      body: { appendChild },
    });
    const createObjectURL = vi.fn(() => 'blob:mock-url');
    const revokeObjectURL = vi.fn();
    vi.stubGlobal('URL', { createObjectURL, revokeObjectURL });

    downloadTextFile('content', 'impact.csv', 'text/csv');

    expect(createObjectURL).toHaveBeenCalledTimes(1);
    expect(link.href).toBe('blob:mock-url');
    expect(link.download).toBe('impact.csv');
    expect(appendChild).toHaveBeenCalledWith(link);
    expect(click).toHaveBeenCalledTimes(1);
    expect(removeChild).toHaveBeenCalledWith(link);
    expect(revokeObjectURL).toHaveBeenCalledWith('blob:mock-url');
  });
});

const sampleCutDiff: ImpactCutDiff = {
  schemaVersion: 1,
  generatedAt: '2026-12-13T18:00:00Z',
  from: {
    id: 'v1-4-0-rc-1',
    label: 'v1.4.0-rc.1',
    ref: 'refs/tags/v1.4.0-rc.1',
    sha: '1234567890abcdef',
  },
  to: {
    id: 'v1-4-0-rc-2',
    label: 'v1.4.0-rc.2',
    ref: 'refs/tags/v1.4.0-rc.2',
    sha: 'fedcba0987654321',
  },
  risk: {
    level: 'high',
    reasons: ['removed_components', 'impacted_high_threshold'],
  },
  summary: {
    commitsCount: 14,
    prsCount: 2,
    authorsCount: 3,
    componentsAdded: 1,
    componentsModified: 1,
    componentsRemoved: 1,
    tokensChanged: 2,
    internalImpacted: 2,
    pagesImpacted: 1,
    globalChange: true,
  },
  prs: [
    {
      number: '101',
      title: 'Button | spacing\nfix <script>xss</script>',
      author: 'alice',
      risk: 'high',
      changedCount: 2,
      impactedCount: 4,
      prUrl: 'https://github.com/acme/ui/pull/101',
    },
    {
      number: '102',
      title: '=CMD|calc',
      author: '@bob',
      risk: 'low',
      changedCount: 1,
      impactedCount: 0,
      prUrl: 'javascript:alert(1)',
    },
  ],
  components: [
    {
      id: 'ds_badge',
      title: 'Badge | New',
      kind: 'component',
      change: 'added',
      impactedCount: 0,
      prs: ['101'],
    },
    {
      id: 'ds_button',
      title: 'Button\nPrimary',
      kind: 'component',
      change: 'modified',
      impactedCount: 2,
      prs: ['101', '#102'],
    },
    {
      id: 'ds_legacy',
      title: 'LegacyTag',
      kind: 'component',
      change: 'removed',
      impactedCount: 0,
      prs: [],
    },
  ],
  tokens: [
    {
      name: 'color | Primary\nMain',
      change: 'modified',
      impactedCount: 5,
    },
    {
      name: '+1',
      change: 'added',
      impactedCount: 0,
    },
  ],
  impacted: [
    {
      id: 'ds_card',
      title: 'Card | Header',
      kind: 'component',
      depth: 1,
      via: ['DsButton'],
      chain: ['DsCard', 'DsButton\nBase'],
    },
    {
      id: 'checkout_page',
      title: '-1',
      kind: 'page',
      depth: 2,
      via: ['DsCard', '@SUM'],
      chain: ['CheckoutPage', 'DsCard', 'DsButton'],
    },
  ],
  globals: [
    {
      id: 'morphix:theme',
      name: 'AppTheme',
      reason: 'changed',
      components: ['ds_button', 'ds_card'],
    },
  ],
  nonComponentFilesCount: 4,
};

describe('exportCutDiffMarkdown & exportCutDiffCsv', () => {
  it('renders cut diff markdown with all sections, short SHAs, and escaped cells', () => {
    const md = exportCutDiffMarkdown(sampleCutDiff);

    expect(md).toContain('# Release Cut Impact: v1.4.0-rc.1 → v1.4.0-rc.2');
    expect(md).toContain('- **From:** `refs/tags/v1.4.0-rc.1` (`1234567`)');
    expect(md).toContain('- **To:** `refs/tags/v1.4.0-rc.2` (`fedcba0`)');
    expect(md).toContain(
      '- **Risk:** high (removed_components; impacted_high_threshold)',
    );
    expect(md).toContain('- **Generated:** 2026-12-13T18:00:00Z');
    expect(md).toContain('- **Commits & authors:** 14 commits · 3 authors');
    expect(md).toContain('- **PRs included:** 2');
    expect(md).toContain('- **Components:** +1 / ~1 / -1');
    expect(md).toContain('- **Tokens changed:** 2');
    expect(md).toContain('- **Internal impacted:** 2');

    expect(md).toContain('## Included Pull Requests');
    expect(md).toContain('[#101](https://github.com/acme/ui/pull/101)');
    expect(md).toContain(
      'Button \\| spacing fix &lt;script&gt;xss&lt;/script&gt;',
    );
    expect(md).toContain('| #102 |');
    expect(md).not.toContain('javascript:');

    expect(md).toContain('## Component Changes');
    expect(md).toContain('| + added | Badge \\| New (`ds_badge`) | component | 0 | #101 |');
    expect(md).toContain('| ~ modified | Button Primary (`ds_button`) | component | 2 | #101, #102 |');
    expect(md).toContain('| - removed | LegacyTag (`ds_legacy`) | component | 0 | — |');

    expect(md).toContain('## Token & Global Changes');
    expect(md).toContain('| ~ modified | color \\| Primary Main | 5 |');
    expect(md).toContain('AppTheme');

    expect(md).toContain('## Consolidated Blast Radius');
    expect(md).toContain(
      '| Card \\| Header (`ds_card`) | component | 1 | DsButton | DsCard → DsButton Base |',
    );
    expect(md).toContain('CheckoutPage → DsCard → DsButton');

    expect(md).not.toContain('<script>');
    expect(md).not.toContain('undefined');
  });

  it('handles initial cut, empty label fallback, and empty sections cleanly', () => {
    const emptyCut: ImpactCutDiff = {
      schemaVersion: 1,
      generatedAt: '2026-12-13T18:00:00Z',
      from: null,
      to: {
        id: 'v1-0-0-rc-1',
        label: '',
        ref: 'refs/tags/v1.0.0-rc.1',
        sha: 'abcdef123456',
      },
      risk: { level: 'low', reasons: [] },
      summary: {
        commitsCount: 0,
        prsCount: 0,
        authorsCount: 0,
        componentsAdded: 0,
        componentsModified: 0,
        componentsRemoved: 0,
        tokensChanged: 0,
        internalImpacted: 0,
        pagesImpacted: 0,
        globalChange: false,
      },
      prs: [],
      components: [],
      tokens: [],
      impacted: [],
      globals: [],
      nonComponentFilesCount: 0,
    };

    const md = exportCutDiffMarkdown(emptyCut);
    expect(md).toContain(
      '# Release Cut Impact: Initial → refs/tags/v1.0.0-rc.1',
    );
    expect(md).toContain('- **From:** Initial');
    expect(md).toContain('- **To:** `refs/tags/v1.0.0-rc.1` (`abcdef1`)');
    expect(md).toContain('- **Risk:** low');
    expect(md).toContain('_No pull requests detected in this range._');
    expect(md).toContain('_No component changes._');
    expect(md).not.toContain('## Token & Global Changes');
    expect(md).not.toContain('## Consolidated Blast Radius');
    expect(md).not.toContain('undefined');
  });

  it('renders cut diff CSV with UTF-8 BOM, all four sections, and formula neutralization', () => {
    const csv = exportCutDiffCsv(sampleCutDiff);
    expect(csv.startsWith('\uFEFF')).toBe(true);
    expect(csv.endsWith('\r\n')).toBe(true);

    const lines = csv.slice(1, -2).split('\r\n');
    expect(lines[0]).toBe(
      'section,status,id,title,category_or_kind,author_or_depth,risk_or_via,prs_or_chain,impacted_count',
    );
    expect(lines[1]).toBe(
      'pr,,101,"Button | spacing\nfix <script>xss</script>",,alice,high,https://github.com/acme/ui/pull/101,4',
    );
    expect(lines[2]).toBe(
      "pr,,102,'=CMD|calc,,'@bob,low,javascript:alert(1),0",
    );
    expect(lines[3]).toBe(
      'component,added,ds_badge,Badge | New,component,,,101,0',
    );
    expect(lines[4]).toBe(
      'component,modified,ds_button,"Button\nPrimary",component,,,"101, #102",2',
    );
    expect(lines[5]).toBe(
      'component,removed,ds_legacy,LegacyTag,component,,,,0',
    );
    expect(lines[6]).toBe(
      'token,modified,"color | Primary\nMain","color | Primary\nMain",token,,,,5',
    );
    expect(lines[7]).toBe(
      "token,added,'+1,'+1,token,,,,0",
    );
    expect(lines[8]).toBe(
      'impacted,,ds_card,Card | Header,component,1,DsButton,"DsCard → DsButton\nBase",',
    );
    expect(lines[9]).toBe(
      'impacted,,checkout_page,\'-1,page,2,"DsCard, @SUM",CheckoutPage → DsCard → DsButton,',
    );
  });
});
