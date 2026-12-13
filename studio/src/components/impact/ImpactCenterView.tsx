import React, { Suspense, useEffect, useState } from 'react';
import {
  GitCompareArrows,
  GitPullRequest,
  LayoutGrid,
  Network,
  Settings,
} from 'lucide-react';
import { useT } from '../../lib/i18n';
import {
  fetchImpactPrDetail,
  loadImpactCenterData,
  type ImpactCenterData,
} from '../../lib/impactLoader';
import type {
  ImpactPrDetail as ImpactPrDetailType,
  ImpactSection,
  MorphixManifest,
  MorphixReview,
} from '../../types/morphix';
import '../../styles/impact.css';
import {
  formatRelativeDate,
  riskLabelKey,
  riskTone,
} from '../../lib/impactFormat';
import { ImpactOverview } from './ImpactOverview';
import { ImpactPrDetail } from './ImpactPrDetail';
import { ImpactPrList } from './ImpactPrList';
import { ImpactSettingsView } from './ImpactSettingsView';

const GraphView = React.lazy(() => import('../GraphView'));

export interface ImpactCenterViewProps {
  section: ImpactSection;
  selectedPrNumber?: string;
  sidebarOpen: boolean;
  isStandaloneDemo: boolean;
  graphBranch: string;
  graphVersion: string;
  graphUrlOverride?: string;
  graphManifest: MorphixManifest | null;
  graphReview: MorphixReview | null;
  focusComponentId: string;
  focusSymbol: string;
  onChangeSection: (section: ImpactSection) => void;
  onSelectPr: (prNumber?: string) => void;
  onFocusGraph: (componentId?: string, symbol?: string) => void;
  onOpenCompareFromPr: (pr: ImpactPrDetailType, componentId?: string) => void;
  onOpenComponentFromGraph: (componentId: string, view: 'catalog' | 'compare') => void;
  onCloseMobileNav: () => void;
  onNotify: (message: string) => void;
}

export const ImpactCenterView: React.FC<ImpactCenterViewProps> = ({
  section,
  selectedPrNumber,
  sidebarOpen,
  isStandaloneDemo,
  graphBranch,
  graphVersion,
  graphUrlOverride,
  graphManifest,
  graphReview,
  focusComponentId,
  focusSymbol,
  onChangeSection,
  onSelectPr,
  onFocusGraph,
  onOpenCompareFromPr,
  onOpenComponentFromGraph,
  onCloseMobileNav,
  onNotify,
}) => {
  const t = useT();
  const [dataState, setDataState] = useState<{
    key: boolean;
    data: ImpactCenterData;
  } | null>(null);
  const [prState, setPrState] = useState<{
    key: string;
    detail: ImpactPrDetailType | null;
  } | null>(null);

  useEffect(() => {
    let active = true;
    loadImpactCenterData({ isStandaloneDemo }).then((loaded) => {
      if (!active) return;
      setDataState({ key: isStandaloneDemo, data: loaded });
    });
    return () => {
      active = false;
    };
  }, [isStandaloneDemo]);

  const data = dataState?.key === isStandaloneDemo ? dataState.data : null;
  const loading = data === null;
  const prKey =
    section === 'prs' && selectedPrNumber && data
      ? `${data.isDemo ? 'demo' : 'live'}:${selectedPrNumber}`
      : null;

  useEffect(() => {
    if (!prKey || !selectedPrNumber || !data) return;
    let active = true;
    fetchImpactPrDetail(selectedPrNumber, { isDemo: data.isDemo }).then(
      (detail) => {
        if (!active) return;
        setPrState({ key: prKey, detail });
      },
    );
    return () => {
      active = false;
    };
  }, [prKey, selectedPrNumber, data]);

  const prLoading = prKey !== null && prState?.key !== prKey;
  const prDetail = prKey !== null && prState?.key === prKey ? prState.detail : null;

  const index = data?.index ?? null;
  const inventory = data?.inventory ?? null;
  const openPrCount =
    index?.prs.filter((p) => p.state === 'open').length ?? 0;
  const cutCount = index?.cuts.length ?? 0;

  const navItems: Array<{
    id: ImpactSection;
    label: string;
    icon: React.ReactNode;
    count?: number;
  }> = [
    { id: 'overview', label: t('Overview'), icon: <LayoutGrid size={15} /> },
    { id: 'graph', label: t('Graph'), icon: <Network size={15} /> },
    {
      id: 'prs',
      label: t('Pull requests'),
      icon: <GitPullRequest size={15} />,
      count: index ? openPrCount : undefined,
    },
    {
      id: 'cuts',
      label: t('RC Cuts'),
      icon: <GitCompareArrows size={15} />,
      count: index && cutCount > 0 ? cutCount : undefined,
    },
    { id: 'settings', label: t('Settings'), icon: <Settings size={15} /> },
  ];

  const renderBody = () => {
    if (section === 'graph') {
      return (
        <Suspense
          fallback={<div className="graph-loading">{t('Loading graph…')}</div>}
        >
          <GraphView
            branchSlug={graphBranch}
            version={graphVersion}
            urlOverride={graphUrlOverride}
            manifest={graphManifest}
            review={graphReview}
            focusComponentId={focusComponentId}
            focusSymbol={focusSymbol}
            onFocusChange={({ componentId, symbol }) =>
              onFocusGraph(componentId, symbol || undefined)
            }
            onOpenComponent={onOpenComponentFromGraph}
          />
        </Suspense>
      );
    }

    if (section === 'settings') {
      return (
        <div className="impact-scroll">
          <ImpactSettingsView
            config={index?.config}
            source={data?.source ?? 'static'}
            onNotify={onNotify}
          />
        </div>
      );
    }

    if (loading) {
      return (
        <div className="impact-scroll">
          <div className="impact-empty">
            <p>{t('Loading…')}</p>
          </div>
        </div>
      );
    }

    if (!index) {
      return (
        <div className="impact-scroll">
          <div className="impact-card">
            <div className="impact-empty">
              <h3>{t('Impact Center is not enabled yet')}</h3>
              <p>
                {t(
                  'Enable impact_center in morphix.yaml to track inventory, PR impact history and RC cuts.',
                )}
              </p>
              <div className="impact-page-actions">
                <button
                  type="button"
                  className="action-btn primary"
                  onClick={() => onChangeSection('settings')}
                >
                  {t('Configure morphix.yaml')}
                </button>
                <button
                  type="button"
                  className="action-btn"
                  onClick={() => onChangeSection('graph')}
                >
                  <Network size={13} />
                  <span>{t('Open graph')}</span>
                </button>
              </div>
            </div>
          </div>
        </div>
      );
    }

    if (section === 'overview') {
      return (
        <div className="impact-scroll">
          {inventory ? (
            <ImpactOverview
              inventory={inventory}
              onOpenGraph={(compId, symbol) => {
                onFocusGraph(compId, symbol);
                onChangeSection('graph');
              }}
              onNotify={onNotify}
            />
          ) : (
            <div className="impact-empty">
              <p>{t('No items match these filters.')}</p>
            </div>
          )}
        </div>
      );
    }

    if (section === 'prs') {
      if (selectedPrNumber) {
        return (
          <div className="impact-scroll">
            {prLoading ? (
              <div className="impact-empty">
                <p>{t('Loading…')}</p>
              </div>
            ) : prDetail ? (
              <ImpactPrDetail
                pr={prDetail}
                onBack={() => onSelectPr(undefined)}
                onOpenCompare={onOpenCompareFromPr}
                onOpenGraph={(compId, symbol) => {
                  onFocusGraph(compId, symbol);
                  onChangeSection('graph');
                }}
                onNotify={onNotify}
              />
            ) : (
              <div className="impact-card">
                <div className="impact-empty">
                  <p>{t('No pull requests match these filters.')}</p>
                  <button
                    type="button"
                    className="action-btn"
                    onClick={() => onSelectPr(undefined)}
                  >
                    {t('Back to PRs')}
                  </button>
                </div>
              </div>
            )}
          </div>
        );
      }

      return (
        <div className="impact-scroll">
          <ImpactPrList
            title={index.title}
            prs={index.prs}
            retentionDays={index.retentionDays}
            onSelectPr={(num) => onSelectPr(num)}
            onNotify={onNotify}
          />
        </div>
      );
    }

    // section === 'cuts' (list of published cuts; full RC comparator arrives in IC3–IC4)
    return (
      <div className="impact-scroll">
        <div className="impact-container">
          <div className="impact-page-head">
            <div className="impact-page-title-wrap">
              <h2 className="impact-page-title">{t('RC Cuts')}</h2>
              <p className="impact-page-sub">
                {t('Release cuts & RC comparisons')}
              </p>
            </div>
          </div>

          <div className="impact-card">
            {index.cuts.length === 0 ? (
              <div className="impact-empty">
                <h3>{t('No RC cuts recorded yet.')}</h3>
                <p>
                  {t(
                    'Run dart run morphix ci cut or push a tag matching ref_patterns to compare cuts.',
                  )}
                </p>
              </div>
            ) : (
              <div className="impact-table-wrap">
                <table className="impact-table">
                  <thead>
                    <tr>
                      <th>{t('Target RC')}</th>
                      <th>{t('Base RC')}</th>
                      <th>{t('Risk')}</th>
                      <th>{t('PRs included')}</th>
                      <th>{t('Changed')}</th>
                      <th>{t('Impacted')}</th>
                      <th>{t('Updated')}</th>
                    </tr>
                  </thead>
                  <tbody>
                    {index.cuts.map((cut) => (
                      <tr key={cut.id}>
                        <td className="impact-cell-num">
                          <span className="ic-pill info">{cut.label}</span>
                        </td>
                        <td className="impact-cell-num impact-cell-muted">
                          {cut.previousCutId ?? '—'}
                        </td>
                        <td>
                          {cut.summary ? (
                            <span className={`ic-pill ${riskTone(cut.summary.risk)}`}>
                              <span className="ic-pill-dot" />
                              {t(riskLabelKey(cut.summary.risk))}
                            </span>
                          ) : (
                            '—'
                          )}
                        </td>
                        <td className="impact-cell-num">
                          {cut.summary?.prsCount ?? 0}
                        </td>
                        <td className="impact-cell-num">
                          {cut.summary
                            ? `+${cut.summary.componentsAdded} / ~${cut.summary.componentsModified} / -${cut.summary.componentsRemoved}`
                            : '—'}
                        </td>
                        <td className="impact-cell-num">
                          {cut.summary?.impactedCount ?? 0}
                        </td>
                        <td className="impact-cell-num impact-cell-muted">
                          {formatRelativeDate(cut.createdAt)}
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            )}
          </div>
        </div>
      </div>
    );
  };

  return (
    <div className="impact-center-shell">
      <aside className={`impact-nav ${sidebarOpen ? '' : 'collapsed'}`}>
        <div className="impact-nav-header">{t('Impact Center')}</div>
        <nav className="impact-nav-list" aria-label={t('Impact Center')}>
          {navItems.map((item) => (
            <button
              key={item.id}
              type="button"
              className={`impact-nav-item ${section === item.id ? 'active' : ''}`}
              aria-current={section === item.id ? 'page' : undefined}
              onClick={() => {
                onChangeSection(item.id);
                if (window.innerWidth <= 840) onCloseMobileNav();
              }}
            >
              {item.icon}
              <span>{item.label}</span>
              {item.count !== undefined && (
                <span className="impact-nav-count">{item.count}</span>
              )}
            </button>
          ))}
        </nav>
        <div className="impact-nav-footer">
          <span className="impact-nav-meta">
            {index?.defaultBranch ?? graphBranch}
            {index?.inventory?.sha
              ? ` · ${index.inventory.sha.slice(0, 7)}`
              : ''}
          </span>
          <span
            className={`impact-mode-pill ${data?.source === 'demo' ? 'demo' : ''}`}
          >
            {data?.source === 'api'
              ? t('API connected')
              : data?.source === 'demo'
                ? t('Demo data')
                : t('Read-only')}
          </span>
        </div>
      </aside>
      <div className="impact-main">{renderBody()}</div>
    </div>
  );
};

export default ImpactCenterView;
