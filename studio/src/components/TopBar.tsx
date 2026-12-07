import React from 'react';
import {
  ArrowLeftRight,
  CheckCircle2,
  Columns2,
  HelpCircle,
  Layers,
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
  onToggleSidebar: () => void;
  onChangeView: (view: StudioView) => void;
  onChangeBaseBranch: (slug: string) => void;
  onChangeHeadBranch: (slug: string) => void;
  onSwapBranches: () => void;
  onCopyShareLink: () => void;
  onReloadFrames: () => void;
  onToggleStudioTheme: () => void;
  onOpenShortcuts: () => void;
}

function shortVersion(version: string, branchMeta?: BranchEntry): string {
  const candidate =
    version && version !== 'latest' ? version : branchMeta?.shortSha;
  if (!candidate) return 'latest';
  return candidate.slice(0, 7);
}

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
  onToggleSidebar,
  onChangeView,
  onChangeBaseBranch,
  onChangeHeadBranch,
  onSwapBranches,
  onCopyShareLink,
  onReloadFrames,
  onToggleStudioTheme,
  onOpenShortcuts,
}) => {
  const baseMeta = branches.find((b) => b.slug === baseBranch);
  const headMeta = branches.find((b) => b.slug === headBranch);
  const allReviewed =
    totalTargetsCount > 0 && reviewedCount >= totalTargetsCount;

  return (
    <header className="topbar">
      <div className="topbar-left">
        <button
          id="toggle-sidebar-btn"
          type="button"
          className="icon-btn"
          title={sidebarOpen ? 'Recolher sidebar ([)' : 'Expandir sidebar ([)'}
          aria-label="Alternar barra lateral"
          onClick={onToggleSidebar}
        >
          <PanelLeft size={15} />
        </button>

        <div className="brand">
          <svg
            width="24"
            height="24"
            viewBox="0 0 32 32"
            aria-hidden="true"
          >
            <rect
              width="32"
              height="32"
              rx="8"
              fill={studioTheme === 'dark' ? '#1A1E26' : '#0F172A'}
            />
            <path
              d="M7 22V10l5.5 6L18 10v12"
              stroke="#14B8A6"
              strokeWidth="2.5"
              strokeLinecap="round"
              strokeLinejoin="round"
              fill="none"
            />
            <path
              d="M18.5 10l6.5 12m0-12l-6.5 12"
              stroke="#F97316"
              strokeWidth="2.5"
              strokeLinecap="round"
              fill="none"
            />
          </svg>
          <h1 className="brand-title">Morphix</h1>
        </div>

        {isStandaloneDemo && (
          <span
            className="demo-pill"
            title="Sem build Flutter montado nesta URL — exibindo demo interativo"
          >
            Demo local
          </span>
        )}

        <nav className="view-tabs" aria-label="Modo do Studio">
          <button
            id="view-tab-compare"
            type="button"
            className={`view-tab ${view === 'compare' ? 'active' : ''}`}
            onClick={() => onChangeView('compare')}
          >
            <Columns2 size={13} />
            Compare
          </button>
          <button
            id="view-tab-catalog"
            type="button"
            className={`view-tab ${view === 'catalog' ? 'active' : ''}`}
            onClick={() => onChangeView('catalog')}
          >
            <Layers size={13} />
            Catálogo
          </button>
        </nav>
      </div>

      <div className="topbar-center">
        {view === 'compare' && (
          <>
            <div className="branch-selector-pill">
              <span className="branch-dot base" />
              <span className="branch-role">Base</span>
              <select
                id="select-base-branch"
                className="branch-select"
                aria-label="Selecionar branch Base"
                value={baseBranch}
                onChange={(e) => onChangeBaseBranch(e.target.value)}
              >
                {branches.map((b) => (
                  <option key={`base-${b.slug}`} value={b.slug}>
                    {b.branch}
                  </option>
                ))}
              </select>
              <span className="sha-chip">
                {shortVersion(baseVersion, baseMeta)}
              </span>
            </div>

            <button
              id="swap-branches-btn"
              type="button"
              className="icon-btn"
              title="Inverter Base ↔ Head"
              aria-label="Inverter Base e Head"
              onClick={onSwapBranches}
            >
              <ArrowLeftRight size={14} />
            </button>

            <div className="branch-selector-pill">
              <span className="branch-dot head" />
              <span className="branch-role">Head</span>
              <select
                id="select-head-branch"
                className="branch-select"
                aria-label="Selecionar branch Head"
                value={headBranch}
                onChange={(e) => onChangeHeadBranch(e.target.value)}
              >
                {branches.map((b) => (
                  <option key={`head-${b.slug}`} value={b.slug}>
                    {b.branch}
                  </option>
                ))}
              </select>
              <span className="sha-chip">
                {shortVersion(headVersion, headMeta)}
              </span>
            </div>
          </>
        )}

        {view === 'catalog' && (
          <div className="branch-selector-pill">
            <span className="branch-dot head" />
            <span className="branch-role">Branch</span>
            <select
              id="select-catalog-branch"
              className="branch-select"
              aria-label="Selecionar branch do catálogo"
              value={headBranch}
              onChange={(e) => onChangeHeadBranch(e.target.value)}
            >
              {branches.map((b) => (
                <option key={`cat-${b.slug}`} value={b.slug}>
                  {b.branch}
                </option>
              ))}
            </select>
            <span className="sha-chip">
              {shortVersion(headVersion, headMeta)}
            </span>
          </div>
        )}
      </div>

      <div className="topbar-right">
        {view === 'compare' && totalTargetsCount > 0 && (
          <div
            className={`review-progress-pill ${allReviewed ? 'complete' : ''}`}
            title="Progresso da revisão visual nesta PR"
          >
            <CheckCircle2 size={13} />
            <span>
              {reviewedCount}/{totalTargetsCount} revisados
            </span>
          </div>
        )}

        <button
          id="copy-share-link-btn"
          type="button"
          className="action-btn"
          title="Copiar link preservando modo, viewport e tema (C)"
          onClick={onCopyShareLink}
        >
          <Link2 size={13} />
          Copiar link
        </button>

        <button
          id="reload-frames-btn"
          type="button"
          className="icon-btn"
          title="Recarregar builds (R)"
          aria-label="Recarregar builds"
          onClick={onReloadFrames}
        >
          <RefreshCw size={14} />
        </button>

        <button
          id="shortcuts-modal-btn"
          type="button"
          className="icon-btn"
          title="Atalhos de teclado (?)"
          aria-label="Abrir atalhos de teclado"
          onClick={onOpenShortcuts}
        >
          <HelpCircle size={14} />
        </button>

        <button
          id="toggle-studio-theme-btn"
          type="button"
          className="icon-btn"
          title={
            studioTheme === 'dark'
              ? 'Mudar Studio para tema claro'
              : 'Mudar Studio para tema escuro'
          }
          aria-label="Alternar tema do Studio"
          onClick={onToggleStudioTheme}
        >
          {studioTheme === 'dark' ? <Sun size={14} /> : <Moon size={14} />}
        </button>
      </div>
    </header>
  );
};
