import type {
  ImpactCutDiff,
  ImpactInventory,
  ImpactPrDetail,
  ImpactPrIndexEntry,
} from '../types/morphix';

const CSV_BOM = '\uFEFF';
const FORMULA_PREFIX_RE = /^[=+\-@\t\r]/;
const CSV_QUOTE_RE = /[,"\n\r]/;
const MAX_NON_COMPONENT_FILES = 30;

export function escapeMarkdownCell(value: string): string {
  return String(value ?? '')
    .replace(/\r\n|\r|\n/g, ' ')
    .replace(/\|/g, '\\|')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;');
}

function escapeMarkdownText(value: string | null | undefined): string {
  if (value === null || value === undefined) {
    return '';
  }
  return String(value)
    .replace(/\r\n|\r|\n/g, ' ')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;');
}

function escapeInlineCode(value: string | null | undefined): string {
  return escapeMarkdownText(value).replace(/`/g, "'");
}

function safeHttpsUrl(rawUrl?: string | null): string | null {
  if (!rawUrl) {
    return null;
  }
  const trimmed = rawUrl.trim();
  if (!trimmed.startsWith('https://')) {
    return null;
  }
  try {
    const parsed = new URL(trimmed);
    if (parsed.protocol !== 'https:') {
      return null;
    }
    return trimmed.replace(/[()<>\\\s]/g, (ch) => encodeURIComponent(ch));
  } catch {
    return null;
  }
}

function formatComponentLabel(title?: string | null, id?: string | null): string {
  const safeTitle = (title ?? '').trim();
  const safeId = (id ?? '').trim();
  if (safeTitle && safeId && safeTitle !== safeId) {
    return `${escapeMarkdownCell(safeTitle)} (\`${escapeInlineCode(safeId)}\`)`;
  }
  return escapeMarkdownCell(safeTitle || safeId || '—');
}

export function escapeCsvCell(
  value: string | number | boolean | null | undefined,
): string {
  if (value === null || value === undefined) {
    return '';
  }
  let str = String(value);
  if (FORMULA_PREFIX_RE.test(str)) {
    str = `'${str}`;
  }
  if (CSV_QUOTE_RE.test(str)) {
    return `"${str.replace(/"/g, '""')}"`;
  }
  return str;
}

export function toCsv(
  headers: string[],
  rows: Array<Array<string | number | boolean | null | undefined>>,
): string {
  const headerLine = headers.map(escapeCsvCell).join(',');
  const dataLines = rows.map((row) => row.map(escapeCsvCell).join(','));
  return `${CSV_BOM}${[headerLine, ...dataLines].join('\r\n')}\r\n`;
}

export function exportInventoryMarkdown(inventory: ImpactInventory): string {
  const lines: string[] = [
    '# Design System Inventory',
    '',
    `Branch: \`${escapeInlineCode(inventory.branch)}\` · SHA: \`${escapeInlineCode(inventory.sha)}\` · Generated: ${escapeMarkdownText(inventory.generatedAt)}`,
    '',
    '## Summary',
    '',
    '| Metric | Value |',
    '| --- | --- |',
    `| Components | ${inventory.counts.components} |`,
    `| Tokens | ${inventory.counts.tokens} |`,
    `| Pages | ${inventory.counts.pages} |`,
    `| Consumers | ${inventory.counts.consumers} |`,
    '',
    '## Components',
    '',
  ];

  if (inventory.items.length === 0) {
    lines.push('_No components in inventory._');
  } else {
    lines.push(
      '| Component | Package | Kind | Category | Documentation | Preview | Stories | Dependents |',
      '| --- | --- | --- | --- | --- | --- | --- | --- |',
    );
    for (const item of inventory.items) {
      lines.push(
        `| ${formatComponentLabel(item.title, item.id)} | ${escapeMarkdownCell(item.package)} | ${escapeMarkdownCell(item.kind)} | ${escapeMarkdownCell(item.category)} | ${item.documented ? 'Yes' : 'No'} | ${item.hasPreview ? 'Yes' : 'No'} | ${item.storyCount} | ${item.dependentsCount} |`,
      );
    }
  }

  return `${lines.join('\n')}\n`;
}

export function exportInventoryCsv(inventory: ImpactInventory): string {
  const headers = [
    'id',
    'title',
    'package',
    'kind',
    'category',
    'documented',
    'hasPreview',
    'storyCount',
    'dependentsCount',
  ];
  const rows = inventory.items.map((item) => [
    item.id,
    item.title,
    item.package,
    item.kind,
    item.category,
    item.documented,
    item.hasPreview,
    item.storyCount,
    item.dependentsCount,
  ]);
  return toCsv(headers, rows);
}

export function exportPrListMarkdown(
  prs: ImpactPrIndexEntry[],
  meta?: { title?: string; filterSummary?: string },
): string {
  const title = meta?.title?.trim() || 'Pull Requests Impact Report';
  const lines: string[] = [`# ${escapeMarkdownText(title)}`, ''];

  const filterSummary = meta?.filterSummary?.trim();
  if (filterSummary) {
    lines.push(`Filters: ${escapeMarkdownText(filterSummary)}`, '');
  }

  lines.push(`Count: ${prs.length}`, '');

  if (prs.length === 0) {
    lines.push('_No pull requests found._');
  } else {
    lines.push(
      '| PR | Title | Branch | Author | State | Risk | Changed | Impacted | Visual | Updated |',
      '| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |',
    );
    for (const pr of prs) {
      const safeUrl = safeHttpsUrl(pr.prUrl);
      const prLabel = `#${escapeMarkdownCell(pr.number)}`;
      const prCell = safeUrl ? `[${prLabel}](${safeUrl})` : prLabel;
      lines.push(
        `| ${prCell} | ${escapeMarkdownCell(pr.title)} | \`${escapeInlineCode(pr.branch)}\` | ${escapeMarkdownCell(pr.author)} | ${escapeMarkdownCell(pr.state)} | ${escapeMarkdownCell(pr.risk)} | ${pr.changedCount} | ${pr.impactedCount} | ${pr.visuallyChanged} | ${escapeMarkdownCell(pr.updatedAt)} |`,
      );
    }
  }

  return `${lines.join('\n')}\n`;
}

export function exportPrListCsv(prs: ImpactPrIndexEntry[]): string {
  const headers = [
    'number',
    'title',
    'branch',
    'baseBranch',
    'author',
    'state',
    'risk',
    'changedCount',
    'impactedCount',
    'pagesImpacted',
    'visuallyChanged',
    'globalChange',
    'updatedAt',
    'prUrl',
  ];
  const rows = prs.map((pr) => [
    pr.number,
    pr.title,
    pr.branch,
    pr.baseBranch,
    pr.author,
    pr.state,
    pr.risk,
    pr.changedCount,
    pr.impactedCount,
    pr.pagesImpacted,
    pr.visuallyChanged,
    pr.globalChange,
    pr.updatedAt,
    pr.prUrl,
  ]);
  return toCsv(headers, rows);
}

export function exportPrDetailMarkdown(pr: ImpactPrDetail): string {
  const safeUrl = safeHttpsUrl(pr.prUrl);
  const metaParts = [
    `\`${escapeInlineCode(pr.branch)}\` → \`${escapeInlineCode(pr.baseBranch)}\``,
    `Author: ${escapeMarkdownText(pr.author)}`,
    `State: ${escapeMarkdownText(pr.state)}`,
    `SHA: \`${escapeInlineCode(pr.sha)}\``,
    `Updated: ${escapeMarkdownText(pr.updatedAt)}`,
  ];
  if (safeUrl) {
    metaParts.push(`[View PR](${safeUrl})`);
  }

  const lines: string[] = [
    `# PR #${escapeMarkdownText(pr.number)} — ${escapeMarkdownText(pr.title)}`,
    '',
    metaParts.join(' · '),
    '',
    `## Risk: ${escapeMarkdownText(pr.risk.level)}`,
    '',
  ];

  if (pr.risk.reasons.length > 0) {
    for (const reason of pr.risk.reasons) {
      lines.push(`- ${escapeMarkdownText(reason)}`);
    }
    lines.push('');
  }

  lines.push(
    '## Summary',
    '',
    '| Metric | Value |',
    '| --- | --- |',
    `| Changed components | ${pr.summary.changedComponents} |`,
    `| Internal impacted | ${pr.summary.internalImpacted} |`,
    `| Pages impacted | ${pr.summary.pagesImpacted} |`,
    `| Tokens changed | ${pr.summary.tokensChanged} |`,
    `| Visually changed | ${pr.summary.visuallyChanged} |`,
    `| Non-component files | ${pr.summary.nonComponentFiles} |`,
    `| A11y findings | ${pr.summary.a11yFindings} |`,
    `| Fuzz findings | ${pr.summary.fuzzFindings} |`,
    `| Global change | ${pr.summary.globalChange ? 'Yes' : 'No'} |`,
    '',
    '## Changed Components',
    '',
  );

  if (pr.changedComponents.length === 0) {
    lines.push('_None._', '');
  } else {
    lines.push(
      '| Component | Kind | Change | Impacted | Visual | Diff % | Explanation |',
      '| --- | --- | --- | --- | --- | --- | --- |',
    );
    for (const comp of pr.changedComponents) {
      const visual = comp.visualStatus ? escapeMarkdownCell(comp.visualStatus) : '—';
      const diffPct =
        typeof comp.maxVisualDiffPercent === 'number' &&
        Number.isFinite(comp.maxVisualDiffPercent)
          ? `${comp.maxVisualDiffPercent.toFixed(2)}%`
          : '—';
      const explanation = comp.explainHeadline
        ? escapeMarkdownCell(comp.explainHeadline)
        : '—';
      lines.push(
        `| ${formatComponentLabel(comp.title, comp.id)} | ${escapeMarkdownCell(comp.kind)} | ${escapeMarkdownCell(comp.change)} | ${comp.impactedCount} | ${visual} | ${diffPct} | ${explanation} |`,
      );
    }
    lines.push('');
  }

  lines.push('## Impacted Dependents', '');
  if (pr.impacted.length === 0) {
    lines.push('_None._', '');
  } else {
    lines.push(
      '| Component | Kind | Depth | Chain | Visual | Uncertain |',
      '| --- | --- | --- | --- | --- | --- |',
    );
    for (const dep of pr.impacted) {
      const chain =
        dep.chain.length > 0
          ? dep.chain.map((step) => escapeMarkdownCell(step)).join(' → ')
          : '—';
      const visual = dep.visualStatus ? escapeMarkdownCell(dep.visualStatus) : '—';
      lines.push(
        `| ${formatComponentLabel(dep.title, dep.id)} | ${escapeMarkdownCell(dep.kind)} | ${dep.depth} | ${chain} | ${visual} | ${dep.uncertain ? 'Yes' : 'No'} |`,
      );
    }
    lines.push('');
  }

  if (pr.globals.length > 0) {
    lines.push('## Globals', '');
    for (const globalItem of pr.globals) {
      lines.push(
        `- **${escapeMarkdownText(globalItem.name)}** (\`${escapeInlineCode(globalItem.id)}\`) — ${escapeMarkdownText(globalItem.reason)} (${globalItem.components.length} components)`,
      );
    }
    lines.push('');
  }

  lines.push(`## Non-component Files (${pr.nonComponentFiles.length})`, '');
  if (pr.nonComponentFiles.length === 0) {
    lines.push('_None._');
  } else {
    const visibleFiles = pr.nonComponentFiles.slice(0, MAX_NON_COMPONENT_FILES);
    for (const file of visibleFiles) {
      lines.push(`- \`${escapeInlineCode(file)}\``);
    }
    const remaining = pr.nonComponentFiles.length - visibleFiles.length;
    if (remaining > 0) {
      lines.push(`- ... +${remaining} more`);
    }
  }

  return `${lines.join('\n')}\n`;
}

export function exportPrDetailCsv(pr: ImpactPrDetail): string {
  const headers = [
    'relation',
    'id',
    'title',
    'kind',
    'changeOrDepth',
    'viaOrCategory',
    'chain',
    'visualStatus',
  ];
  const changedRows = pr.changedComponents.map((comp) => [
    'changed',
    comp.id,
    comp.title,
    comp.kind,
    comp.change,
    comp.category,
    '',
    comp.visualStatus ?? '',
  ]);
  const impactedRows = pr.impacted.map((dep) => [
    'impacted',
    dep.id,
    dep.title,
    dep.kind,
    dep.depth,
    dep.via.join(', '),
    dep.chain.join(' → '),
    dep.visualStatus ?? '',
  ]);
  return toCsv(headers, [...changedRows, ...impactedRows]);
}

function formatCutChangeStatus(change: 'added' | 'modified' | 'removed'): string {
  switch (change) {
    case 'added':
      return '+ added';
    case 'modified':
      return '~ modified';
    case 'removed':
      return '- removed';
  }
}

function shortSha(sha?: string | null): string {
  return (sha ?? '').trim().slice(0, 7);
}

export function exportCutDiffMarkdown(diff: ImpactCutDiff): string {
  const fromLabel = diff.from
    ? diff.from.label.trim() || diff.from.ref.trim() || 'Initial'
    : 'Initial';
  const toLabel = diff.to.label.trim() || diff.to.ref.trim();

  const lines: string[] = [
    `# Release Cut Impact: ${escapeMarkdownText(fromLabel)} → ${escapeMarkdownText(toLabel)}`,
    '',
  ];

  if (diff.from) {
    const fromSha = shortSha(diff.from.sha);
    const fromShaPart = fromSha ? ` (\`${escapeInlineCode(fromSha)}\`)` : '';
    lines.push(`- **From:** \`${escapeInlineCode(diff.from.ref)}\`${fromShaPart}`);
  } else {
    lines.push('- **From:** Initial');
  }

  const toSha = shortSha(diff.to.sha);
  const toShaPart = toSha ? ` (\`${escapeInlineCode(toSha)}\`)` : '';
  lines.push(`- **To:** \`${escapeInlineCode(diff.to.ref)}\`${toShaPart}`);

  const riskReasons =
    diff.risk.reasons.length > 0
      ? ` (${diff.risk.reasons.map((r) => escapeMarkdownText(r)).join('; ')})`
      : '';
  lines.push(
    `- **Risk:** ${escapeMarkdownText(diff.risk.level)}${riskReasons}`,
    `- **Generated:** ${escapeMarkdownText(diff.generatedAt)}`,
    ...(diff.summary.prsCount === null
      ? ['- **Git history:** unavailable for this snapshot comparison']
      : [
          `- **Commits & authors:** ${diff.summary.commitsCount} commits · ${diff.summary.authorsCount} authors`,
          `- **PRs included:** ${diff.summary.prsCount}`,
        ]),
    `- **Components:** +${diff.summary.componentsAdded} / ~${diff.summary.componentsModified} / -${diff.summary.componentsRemoved}`,
    `- **Tokens changed:** ${diff.summary.tokensChanged}`,
    `- **Internal impacted:** ${diff.summary.internalImpacted}`,
    '',
    '## Included Pull Requests',
    '',
  );

  if (diff.summary.prsCount === null) {
    lines.push('_PR history unavailable._');
  } else if (diff.prs.length === 0) {
    lines.push('_No pull requests detected in this range._');
  } else {
    lines.push(
      '| # | Title | Author | Risk | Changed Components | Impacted |',
      '| --- | --- | --- | --- | --- | --- |',
    );
    for (const pr of diff.prs) {
      const safeUrl = safeHttpsUrl(pr.prUrl);
      const prLabel = `#${escapeMarkdownCell(pr.number)}`;
      const prCell = safeUrl ? `[${prLabel}](${safeUrl})` : prLabel;
      lines.push(
        `| ${prCell} | ${escapeMarkdownCell(pr.title)} | ${escapeMarkdownCell(pr.author)} | ${escapeMarkdownCell(pr.risk)} | ${pr.changedCount} | ${pr.impactedCount} |`,
      );
    }
  }

  lines.push('', '## Component Changes', '');
  if (diff.components.length === 0) {
    lines.push('_No component changes._');
  } else {
    lines.push(
      '| Status | Component | Kind | Impacted | PRs |',
      '| --- | --- | --- | --- | --- |',
    );
    for (const comp of diff.components) {
      const prsCell =
        comp.prs.length > 0
          ? comp.prs
              .map((p) => `#${escapeMarkdownCell(p.replace(/^#/, ''))}`)
              .join(', ')
          : '—';
      lines.push(
        `| ${escapeMarkdownCell(formatCutChangeStatus(comp.change))} | ${formatComponentLabel(comp.title, comp.id)} | ${escapeMarkdownCell(comp.kind)} | ${comp.impactedCount} | ${prsCell} |`,
      );
    }
  }

  if (diff.tokens.length > 0 || diff.globals.length > 0) {
    lines.push('', '## Token & Global Changes', '');
    if (diff.tokens.length > 0) {
      lines.push(
        '| Status | Token | Impacted |',
        '| --- | --- | --- |',
      );
      for (const token of diff.tokens) {
        lines.push(
          `| ${escapeMarkdownCell(formatCutChangeStatus(token.change))} | ${escapeMarkdownCell(token.name)} | ${token.impactedCount} |`,
        );
      }
    }
    if (diff.globals.length > 0) {
      if (diff.tokens.length > 0) {
        lines.push('');
      }
      for (const globalItem of diff.globals) {
        lines.push(
          `- **${escapeMarkdownText(globalItem.name)}** (\`${escapeInlineCode(globalItem.id)}\`) — ${escapeMarkdownText(globalItem.reason)} (${globalItem.components.length} components)`,
        );
      }
    }
  }

  if (diff.impacted.length > 0) {
    lines.push(
      '',
      '## Consolidated Blast Radius',
      '',
      '| Component | Kind | Depth | Via | Chain |',
      '| --- | --- | --- | --- | --- |',
    );
    for (const dep of diff.impacted) {
      const viaCell =
        dep.via.length > 0
          ? dep.via.map((v) => escapeMarkdownCell(v)).join(', ')
          : '—';
      const chainCell =
        dep.chain.length > 0
          ? dep.chain.map((step) => escapeMarkdownCell(step)).join(' → ')
          : '—';
      lines.push(
        `| ${formatComponentLabel(dep.title, dep.id)} | ${escapeMarkdownCell(dep.kind)} | ${dep.depth} | ${viaCell} | ${chainCell} |`,
      );
    }
  }

  if (diff.fuzz) {
    lines.push('', '## Visual limits', '', `- **Comparison:** ${diff.fuzz.comparison}`);
    if (diff.fuzz.storiesRun !== null && diff.fuzz.casesRun !== null && diff.fuzz.casesRun > 0)
      lines.push(`- **Target coverage:** ${diff.fuzz.storiesRun} stories · ${diff.fuzz.casesRun} cases`);
    if (diff.fuzz.findings.length) {
      lines.push('', '| Status | Component | Story | Kind |', '| --- | --- | --- | --- |');
      for (const finding of diff.fuzz.findings)
        lines.push(`| ${escapeMarkdownCell(finding.status)} | ${escapeMarkdownCell(finding.component)} | ${escapeMarkdownCell(finding.story)} | ${escapeMarkdownCell(finding.kind)} |`);
    }
  }
  return `${lines.join('\n')}\n`;
}

export function exportCutDiffCsv(diff: ImpactCutDiff): string {
  const headers = [
    'section',
    'status',
    'id',
    'title',
    'category_or_kind',
    'author_or_depth',
    'risk_or_via',
    'prs_or_chain',
    'impacted_count',
  ];

  const prRows = diff.prs.map((pr) => [
    'pr',
    '',
    pr.number,
    pr.title,
    '',
    pr.author,
    pr.risk,
    pr.prUrl ?? '',
    pr.impactedCount,
  ]);

  const componentRows = diff.components.map((comp) => [
    'component',
    comp.change,
    comp.id,
    comp.title,
    comp.kind,
    '',
    '',
    comp.prs.join(', '),
    comp.impactedCount,
  ]);

  const tokenRows = diff.tokens.map((token) => [
    'token',
    token.change,
    token.name,
    token.name,
    'token',
    '',
    '',
    '',
    token.impactedCount,
  ]);

  const impactedRows = diff.impacted.map((dep) => [
    'impacted',
    '',
    dep.id,
    dep.title,
    dep.kind,
    dep.depth,
    dep.via.join(', '),
    dep.chain.join(' → '),
    '',
  ]);

  return toCsv(headers, [
    ...(diff.summary.prsCount === null ? [['git_history', 'unavailable', '', '', '', '', '', '', '']] : []),
    ...prRows,
    ...componentRows,
    ...tokenRows,
    ...impactedRows,
    ...(diff.fuzz ? [
      ['visual_limits_coverage', diff.fuzz.comparison, '', diff.fuzz.casesRun ? `${diff.fuzz.storiesRun} stories · ${diff.fuzz.casesRun} cases` : '', '', '', '', '', ''],
      ...diff.fuzz.findings.map(finding => ['visual_limits', finding.status, finding.component, finding.story, finding.kind, '', '', '', '']),
    ] : []),
  ]);
}

export function exportJson(data: unknown): string {
  return `${JSON.stringify(data, null, 2)}\n`;
}

export function downloadTextFile(
  content: string,
  filename: string,
  mimeType: string,
): void {
  if (typeof document === 'undefined' || typeof URL === 'undefined') {
    return;
  }
  const blob = new Blob([content], { type: mimeType });
  const url = URL.createObjectURL(blob);
  const link = document.createElement('a');
  link.href = url;
  link.download = filename;
  link.style.display = 'none';
  document.body?.appendChild(link);
  try {
    link.click();
  } finally {
    if (link.parentNode) {
      link.parentNode.removeChild(link);
    }
    URL.revokeObjectURL(url);
  }
}
