import React from 'react';
import {
  ArrowLeftRight,
  BookOpen,
  GitPullRequest,
  HelpCircle,
  Link2,
  Moon,
  PanelLeft,
  RefreshCw,
  Sun,
} from 'lucide-react';
import type {
  BranchEntry,
  StudioTheme,
  StudioView,
} from '../types/morphix';

interface TopBarProps {
  view: StudioView;
  studioTheme: StudioTheme;
  sidebarOpen: boolean;
  isStandaloneDemo: boolean;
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
  const meta = branches.find((b) => b.slug === value);
  const sha = shortVersion(version, meta);
  return (
    <label className={`ref-pill ${role}`} title={sha ? `${label} · ${sha}` : label}>
      <span className="ref-dot" aria-hidden="true" />
      <select
        id={id}
        className="ref-select"
        aria-label={`${label} branch`}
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
  studioTheme,
  sidebarOpen,
  isStandaloneDemo,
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
  const prUrl =
    prUrlProp ??
    (prNumber && repoSlug
      ? `https://github.com/${repoSlug}/pull/${prNumber}`
      : null);
  const progress =
    totalTargetsCount > 0
      ? Math.min(100, Math.round((reviewedCount / totalTargetsCount) * 100))
      : 0;

  return (
    <header className="topbar">
      <div className="topbar-left">
        <button
          id="toggle-sidebar-btn"
          type="button"
          className="icon-btn ghost"
          title={sidebarOpen ? 'Hide sidebar ([)' : 'Show sidebar ([)'}
          aria-label="Toggle sidebar"
          onClick={onToggleSidebar}
        >
          <PanelLeft size={15} />
        </button>

        <div className="brand">
          <svg width="20" height="20" viewBox="0 0 32 32" aria-hidden="true">
            <clipPath id="morphix-logo-tile">
              <rect width="32" height="32" rx="8" />
            </clipPath>
            <g clipPath="url(#morphix-logo-tile)">
              <rect width="32" height="32" fill="#7C83FF" />
              <rect width="16" height="32" fill="#5B61F0" />
            </g>
            <line
              x1="16"
              y1="4"
              x2="16"
              y2="28"
              stroke="#fff"
              strokeOpacity="0.55"
              strokeWidth="1.4"
            />
            <path
              d="M9 22.5V10l7 8"
              fill="none"
              stroke="#fff"
              strokeOpacity="0.72"
              strokeWidth="2.8"
              strokeLinecap="round"
              strokeLinejoin="round"
            />
            <path
              d="M16 18l7-8v12.5"
              fill="none"
              stroke="#fff"
              strokeWidth="2.8"
              strokeLinecap="round"
              strokeLinejoin="round"
            />
            <circle cx="16" cy="18" r="2.7" fill="#fff" />
          </svg>
          <h1 className="brand-title">Morphix</h1>
        </div>

        <span className="topbar-sep" aria-hidden="true" />

        <nav className="view-tabs" aria-label="Studio view">
          <button
            id="view-tab-compare"
            type="button"
            className={`view-tab ${view === 'compare' ? 'active' : ''}`}
            onClick={() => onChangeView('compare')}
          >
            Review
          </button>
          <button
            id="view-tab-catalog"
            type="button"
            className={`view-tab ${view === 'catalog' ? 'active' : ''}`}
            onClick={() => onChangeView('catalog')}
          >
            Catalog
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
              title="Open pull request on GitHub"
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
            title="No Flutter build found at this URL, showing the interactive demo"
          >
            Demo
          </span>
        )}
      </div>

      <div className="topbar-center">
        {view === 'compare' ? (
          <div className="ref-group">
            <BranchPicker
              id="select-base-branch"
              role="base"
              label="Base"
              value={baseBranch}
              version={baseVersion}
              branches={branches}
              onChange={onChangeBaseBranch}
            />
            <button
              id="swap-branches-btn"
              type="button"
              className="ref-swap"
              title="Swap base and head"
              aria-label="Swap base and head"
              onClick={onSwapBranches}
            >
              <ArrowLeftRight size={12} />
            </button>
            <BranchPicker
              id="select-head-branch"
              role="head"
              label="Head"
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
              label="Catalog"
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
            title="Components marked as reviewed"
          >
            <span className="review-progress-text">
              {reviewedCount} of {totalTargetsCount} reviewed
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
          title="Copy a link to this exact view (C)"
          onClick={onCopyShareLink}
        >
          <Link2 size={13} />
          <span className="hide-sm">Share</span>
        </button>

        <div className="topbar-icons">
          <button
            id="reload-frames-btn"
            type="button"
            className="icon-btn ghost"
            title="Reload builds (Shift+R)"
            aria-label="Reload builds"
            onClick={onReloadFrames}
          >
            <RefreshCw size={14} />
          </button>
          <button
            id="open-guide-btn"
            type="button"
            className="icon-btn ghost hide-sm"
            title="Setup guide"
            aria-label="Open setup guide"
            onClick={onOpenGuide}
          >
            <BookOpen size={14} />
          </button>
          <button
            id="shortcuts-modal-btn"
            type="button"
            className="icon-btn ghost hide-sm"
            title="Keyboard shortcuts (?)"
            aria-label="Open keyboard shortcuts"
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
                ? 'Switch Studio to light theme'
                : 'Switch Studio to dark theme'
            }
            aria-label="Toggle Studio theme"
            onClick={onToggleStudioTheme}
          >
            {studioTheme === 'dark' ? <Sun size={14} /> : <Moon size={14} />}
          </button>
        </div>
      </div>
    </header>
  );
};
