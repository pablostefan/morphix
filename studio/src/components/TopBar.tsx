import { useI18n, useT } from '../lib/i18n';
import React from 'react';
import {
  ArrowLeftRight,
  BookOpen,
  GitPullRequest,
  HelpCircle,
  Link2,
  Moon,
  Network,
  PanelLeft,
  RefreshCw,
  Sun,
} from 'lucide-react';
import { BrandLogo } from './BrandLogo';
import { TeamScopeBadge } from './TeamScopeBadge';
import type {
  BranchEntry,
  StudioTheme,
  StudioView,
} from '../types/morphix';

interface TopBarProps {
  view: StudioView;
  brandAsHeading?: boolean;
  studioTheme: StudioTheme;
  sidebarOpen: boolean;
  isStandaloneDemo: boolean;
  teamScope?: string;
  teamSites?: Record<string, string>;
  branches: BranchEntry[];
  baseBranch: string;
  headBranch: string;
  baseVersion: string;
  headVersion: string;
  reviewedCount: number;
  totalTargetsCount: number;
  prNumber?: number;
  repoSlug?: string;
  prUrl?: string | null;
  onToggleSidebar: () => void;
  onChangeView: (view: StudioView) => void;
  onChangeBaseBranch: (slug: string) => void;
  onChangeHeadBranch: (slug: string) => void;
  onSwapBranches: () => void;
  onCopyShareLink: () => void;
  onReloadFrames: () => void;
  onToggleStudioTheme: () => void;
  onOpenShortcuts: () => void;
  onOpenGuide: () => void;
}

function shortVersion(version: string, branchMeta?: BranchEntry): string {
  const candidate =
    version && version !== 'latest' ? version : branchMeta?.shortSha;
  if (!candidate) return '';
  return candidate.slice(0, 7);
}

const BranchPicker: React.FC<{
  id: string;
  role: 'base' | 'head';
  label: string;
  value: string;
  version: string;
  branches: BranchEntry[];
  onChange: (slug: string) => void;
}> = ({ id, role, label, value, version, branches, onChange }) => {
  const t = useT();
  const meta = branches.find((b) => b.slug === value);
  const sha = shortVersion(version, meta);
  return (
    <label className={`ref-pill ${role}`} title={sha ? `${label} · ${sha}` : label}>
      <span className="ref-dot" aria-hidden="true" />
      <select
        id={id}
        className="ref-select"
        aria-label={t('{label} branch', { label })}
        value={value}
        onChange={(e) => onChange(e.target.value)}
      >
        {branches.map((b) => (
          <option key={`${role}-${b.slug}`} value={b.slug}>
            {b.branch}
          </option>
        ))}
      </select>
    </label>
  );
};

export const TopBar: React.FC<TopBarProps> = ({
  view,
  brandAsHeading = true,
  studioTheme,
  sidebarOpen,
  isStandaloneDemo,
  teamScope,
  teamSites,
  branches,
  baseBranch,
  headBranch,
  baseVersion,
  headVersion,
  reviewedCount,
  totalTargetsCount,
  prNumber,
  repoSlug,
  prUrl: prUrlProp,
  onToggleSidebar,
  onChangeView,
  onChangeBaseBranch,
  onChangeHeadBranch,
  onSwapBranches,
  onCopyShareLink,
  onReloadFrames,
  onToggleStudioTheme,
  onOpenShortcuts,
  onOpenGuide,
}) => {
  const t = useT();
  const { lang, setLang } = useI18n();
  const nextLang = lang === 'pt' ? 'en' : 'pt';
  const prUrl =
    prUrlProp ??
    (prNumber && repoSlug
      ? `https://github.com/${repoSlug}/pull/${prNumber}`
      : null);
  const progress =
    totalTargetsCount > 0
      ? Math.min(100, Math.round((reviewedCount / totalTargetsCount) * 100))
      : 0;

  const BrandTitle = brandAsHeading ? 'h1' : 'span';
  return (
    <header className="topbar">
      <div className="topbar-left">
        {view !== 'impact' && view !== 'graph' && <button
          id="toggle-sidebar-btn"
          type="button"
          className="icon-btn ghost"
          title={sidebarOpen ? t('Hide sidebar ([)') : t('Show sidebar ([)')}
          aria-label={t('Toggle sidebar')}
          onClick={onToggleSidebar}
        >
          <PanelLeft size={15} />
        </button>}

        <div className="brand">
          <BrandLogo size={22} />
          <BrandTitle className="brand-title">Morphix</BrandTitle>
        </div>

        <span className="topbar-sep" aria-hidden="true" />

        <nav className="view-tabs" aria-label={t('Studio view')}>
          <button
            id="view-tab-catalog"
            type="button"
            className={`view-tab ${view === 'catalog' ? 'active' : ''}`}
            title={t('Catalog')}
            onClick={() => onChangeView('catalog')}
          >
            {t('Catalog')}
          </button>
          <button
            id="view-tab-compare"
            type="button"
            className={`view-tab ${view === 'compare' ? 'active' : ''}`}
            title={t('Review')}
            onClick={() => onChangeView('compare')}
          >
            {t('Review')}
          </button>
          <button
            id="view-tab-graph"
            type="button"
            className={`view-tab ${view === 'graph' || view === 'impact' ? 'active' : ''}`}
            title={t('Impact Center')}
            onClick={() => onChangeView('impact')}
          >
            <Network size={14} />
            {t('Impact')}
          </button>
        </nav>

        {view === 'compare' && prNumber && (
          prUrl ? (
            <a
              id="open-pr-github-link"
              className="pr-context"
              href={prUrl}
              target="_blank"
              rel="noreferrer"
              title={t('Open pull request on GitHub')}
            >
              <GitPullRequest size={13} />
              <span className="pr-number">#{prNumber}</span>
            </a>
          ) : (
            <span className="pr-context">
              <GitPullRequest size={13} />
              <span className="pr-number">#{prNumber}</span>
            </span>
          )
        )}

        {isStandaloneDemo && (
          <span
            className="demo-pill"
            title={t('No Flutter build found at this URL, showing the interactive demo')}
          >
            {t('Demo')}
          </span>
        )}

        {(view === 'catalog' || view === 'compare') && (
          <TeamScopeBadge scope={teamScope} teamSites={teamSites} />
        )}
      </div>

      <div className="topbar-center">
        {view === 'compare' ? (
          <div className="ref-group">
            <BranchPicker
              id="select-base-branch"
              role="base"
              label={t('Base')}
              value={baseBranch}
              version={baseVersion}
              branches={branches}
              onChange={onChangeBaseBranch}
            />
            <button
              id="swap-branches-btn"
              type="button"
              className="ref-swap"
              title={t('Swap base and head')}
              aria-label={t('Swap base and head')}
              onClick={onSwapBranches}
            >
              <ArrowLeftRight size={12} />
            </button>
            <BranchPicker
              id="select-head-branch"
              role="head"
              label={t('Head')}
              value={headBranch}
              version={headVersion}
              branches={branches}
              onChange={onChangeHeadBranch}
            />
          </div>
        ) : (
          <div className="ref-group">
            <BranchPicker
              id="select-catalog-branch"
              role="head"
              label={view === 'graph' || view === 'impact' ? t('Impact') : t('Catalog')}
              value={headBranch}
              version={headVersion}
              branches={branches}
              onChange={onChangeHeadBranch}
            />
          </div>
        )}
      </div>

      <div className="topbar-right">
        {view === 'compare' && totalTargetsCount > 0 && (
          <div
            id="review-progress"
            className={`review-progress ${progress === 100 ? 'complete' : ''}`}
            title={t('Components marked as reviewed')}
          >
            <span className="review-progress-text">
              {t('{done} of {total} reviewed', { done: reviewedCount, total: totalTargetsCount })}
            </span>
            <span className="review-progress-bar" aria-hidden="true">
              <span style={{ width: `${progress}%` }} />
            </span>
          </div>
        )}

        <button
          id="copy-share-link-btn"
          type="button"
          className="action-btn"
          title={t('Copy a link to this exact view (C)')}
          onClick={onCopyShareLink}
        >
          <Link2 size={13} />
          <span className="hide-sm">{t('Share')}</span>
        </button>

        <div className="topbar-icons">
          <button
            id="reload-frames-btn"
            type="button"
            className="icon-btn ghost"
            title={t('Reload builds (Shift+R)')}
            aria-label={t('Reload builds')}
            onClick={onReloadFrames}
          >
            <RefreshCw size={14} />
          </button>
          <button
            id="open-guide-btn"
            type="button"
            className="icon-btn ghost"
            title={t('How Morphix works')}
            aria-label={t('How Morphix works')}
            onClick={onOpenGuide}
          >
            <BookOpen size={14} />
          </button>
          <button
            id="shortcuts-modal-btn"
            type="button"
            className="icon-btn ghost"
            title={t('Keyboard shortcuts (?)')}
            aria-label={t('Open keyboard shortcuts')}
            onClick={onOpenShortcuts}
          >
            <HelpCircle size={14} />
          </button>
          <button
            id="toggle-studio-theme-btn"
            type="button"
            className="icon-btn ghost"
            title={
              studioTheme === 'dark'
                ? t('Switch Studio to light theme')
                : t('Switch Studio to dark theme')
            }
            aria-label={t('Toggle Studio theme')}
            onClick={onToggleStudioTheme}
          >
            {studioTheme === 'dark' ? <Sun size={14} /> : <Moon size={14} />}
          </button>
          <button
            id="toggle-lang-btn"
            type="button"
            className="icon-btn ghost lang-btn"
            title={t('Change language')}
            aria-label={`${nextLang.toUpperCase()} — ${t('Change language')}`}
            onClick={() => setLang(nextLang)}
          >
            {nextLang.toUpperCase()}
          </button>
        </div>
      </div>
    </header>
  );
};
