import React, { Suspense, useEffect, useState } from 'react';
import { AgentSetup } from './AgentSetup';
import { ImpactAnalytics } from './ImpactAnalytics';
import { ImpactGovernance } from './ImpactGovernance';
import { previewFileUrl } from '../../lib/manifestLoader';
import { Activity, ChartNoAxesColumn, GitCompareArrows, GitPullRequest, LifeBuoy, Network } from 'lucide-react';
import { useT } from '../../lib/i18n';
import {
  DEMO_IMPACT_GRAPH,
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
import { ImpactSupport, type SupportFilters } from './ImpactSupport';
import { useSupportSource } from './useSupportSource';
import type { SupportFile } from '../../lib/support';
import { ImpactCutsView } from './ImpactCutsView';
import { ImpactPrDetail } from './ImpactPrDetail';
import { ImpactPrList } from './ImpactPrList';
import { TeamScopeBadge } from '../TeamScopeBadge';

const GraphView = React.lazy(() => import('../GraphView'));

export interface ImpactCenterViewProps {
  section?: ImpactSection;
  selectedPrNumber?: string;
  cutFrom?: string;
  cutTo?: string;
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
  onChangeCuts: (fromId?: string, toId?: string) => void;
  onFocusGraph: (componentId?: string, symbol?: string) => void;
  onOpenCompareFromPr: (pr: ImpactPrDetailType, componentId?: string) => void;
  onOpenComponentFromGraph: (componentId: string, view: 'catalog' | 'compare') => void;
  onNotify: (message: string) => void;
}

const emptySupportFilters = { query: '', status: '', component: '', cut: '' };

export const ImpactCenterView: React.FC<ImpactCenterViewProps> = ({
  section: requestedSection,
  selectedPrNumber,
  cutFrom,
  cutTo,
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
  onChangeCuts,
  onFocusGraph,
  onOpenCompareFromPr,
  onOpenComponentFromGraph,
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
  const index = data?.index;
  const section =
    requestedSection ?? (index?.cuts.length ? 'cuts' : index?.prs.length ? 'prs' : 'graph');
  const [origin, setOrigin] = useState<ImpactSection | null>(null);
  const [supportSession, setSupportSession] = useState<{
    index: NonNullable<ImpactCenterData['index']>;
    file?: SupportFile;
    filters: SupportFilters;
  }>();
  const session = supportSession?.index === index ? supportSession : undefined;
  const support = useSupportSource(section === 'graph' || section === 'analytics' || section === 'governance' ? undefined : index, !!data?.isDemo, session?.file);
  const [fromVersion, setFromVersion] = useState(false);
  const [query, setQuery] = useState('');
  const [filter, setFilter] = useState('all');
  const prs = React.useMemo(() => {
    const search = query.trim().toLowerCase();
    return (index?.prs ?? [])
      .filter(
        (pr) =>
          (filter === 'all' || pr.state === filter) &&
          [`#${pr.number}`, pr.title, pr.branch, pr.author, ...(pr.componentNames ?? [])].some(
            (value) => value.toLowerCase().includes(search),
          ),
      )
      .sort((a, b) => b.updatedAt.localeCompare(a.updatedAt));
  }, [index, query, filter]);
  const number = selectedPrNumber ?? prs[0]?.number;
  const prKey = section === 'prs' && number && data ? `${data.source}:${number}` : null;

  useEffect(() => {
    if (!prKey || !number || !data) return;
    let active = true;
    fetchImpactPrDetail(number, { isDemo: data.isDemo }).then((detail) => {
      if (active) setPrState({ key: prKey, detail });
    });
    return () => {
      active = false;
    };
  }, [prKey, number, data]);

  const navItems = [
    { id: 'cuts', label: t('Versions'), icon: <GitCompareArrows size={15} /> },
    { id: 'prs', label: t('Changes'), icon: <GitPullRequest size={15} /> },
    { id: 'graph', label: t('Graph'), icon: <Network size={15} /> },
    { id: 'analytics', label: t('Analytics'), icon: <Activity size={15} /> },
    { id: 'governance', label: t('Governance'), icon: <ChartNoAxesColumn size={15} /> },
    ...(index ? [{ id: 'support' as const, label: t('Support'), icon: <LifeBuoy size={15} /> }] : []),
  ] as const;
  const openGraph = (componentId?: string, symbol?: string) => {
    setOrigin(section);
    onFocusGraph(componentId, symbol);
    onChangeSection('graph');
  };

  const renderBody = () => {
    if (section === 'governance') {
      const url = previewFileUrl(graphBranch, graphVersion, 'morphix-governance/governance.json', graphUrlOverride);
      const prUrl = previewFileUrl(graphBranch, graphVersion, 'morphix-governance/pr.json', graphUrlOverride);
      return <ImpactGovernance key={url} branch={graphBranch} url={url} prUrl={prUrl}
        baseSha={graphReview?.baseSha} headSha={graphReview?.sha || graphManifest?.build?.sha} />;
    }
    if (section === 'analytics') {
      const url = previewFileUrl(graphBranch, graphVersion, 'morphix-analytics/analytics.json', graphUrlOverride);
      return <ImpactAnalytics key={url} branch={graphBranch} url={url} />;
    }
    if (section === 'graph' && (requestedSection || !loading)) {
      return (
        <Suspense fallback={<div className="graph-loading">{t('Loading graph…')}</div>}>
          <GraphView
            demoGraph={data?.isDemo && !graphUrlOverride ? DEMO_IMPACT_GRAPH : undefined}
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

    if (section === 'support') {
      return (
        <ImpactSupport
          index={index}
          source={support}
          filters={session?.filters ?? emptySupportFilters}
          onFilters={(filters = emptySupportFilters) => setSupportSession({ index, file: session?.file, filters })}
          onImport={(file) => setSupportSession({ index, file, filters: emptySupportFilters })}
          onGraph={openGraph}
          onPr={(pr) => {
            setQuery('');
            setFilter('all');
            setFromVersion(false);
            onSelectPr(pr);
          }}
          onCut={onChangeCuts}
        />
      );
    }

    if (section === 'prs') {
      return (
        <div className={`impact-split ${selectedPrNumber ? 'has-selection' : ''}`}>
          <ImpactPrList
            prs={prs}
            selected={number}
            query={query}
            filter={filter}
            onQuery={(value) => {
              setQuery(value);
              onSelectPr();
              setFromVersion(false);
            }}
            onFilter={(value) => {
              setFilter(value);
              onSelectPr();
              setFromVersion(false);
            }}
            onSelectPr={(num) => {
              setFromVersion(false);
              onSelectPr(num);
            }}
          />
          <div className="impact-scroll impact-report" key={number}>
            <div className="impact-return">
              <button className="text-btn impact-mobile" onClick={() => onSelectPr()}>
                ← {t('Changes')}
              </button>
              {fromVersion && (
                <button className="text-btn" onClick={() => onChangeSection('cuts')}>
                  ← {t('Back to version')}
                </button>
              )}
            </div>
            {!number ? (
              <p className="impact-empty">{t('Select a change to see its impact.')}</p>
            ) : prState?.key !== prKey ? (
              <p role="status">{t('Loading…')}</p>
            ) : prState?.detail ? (
              <ImpactPrDetail
                pr={prState.detail}
                support={support}
                onOpenCompare={onOpenCompareFromPr}
                onOpenGraph={openGraph}
                onNotify={onNotify}
              />
            ) : (
              <p className="impact-empty">
                {t('Report unavailable for PR #{number}.', { number })}
              </p>
            )}
          </div>
        </div>
      );
    }

    const trackedPrNumbers = new Set(index.prs.map((p) => p.number));
    return (
      <div className="impact-scroll impact-versions">
        <ImpactCutsView
          cuts={index.cuts}
          support={support}
          trackedPrNumbers={trackedPrNumbers}
          fromCutId={cutFrom}
          toCutId={cutTo}
          isDemo={data?.isDemo ?? false}
          config={index.config}
          onChangeCuts={onChangeCuts}
          onSelectPr={(num) => {
            setQuery('');
            setFilter('all');
            setFromVersion(true);
            onSelectPr(num);
          }}
          onOpenGraph={openGraph}
          onNotify={onNotify}
        />
      </div>
    );
  };

  return (
    <main className="impact-center-shell">
      <nav className="impact-nav" aria-label={t('Impact')}>
        {navItems.map((item) => (
          <button
            key={item.id}
            type="button"
            className={`impact-nav-item ${section === item.id && (requestedSection || data) ? 'active' : ''}`}
            aria-current={section === item.id && (requestedSection || data) ? 'page' : undefined}
            onClick={() => {
              setOrigin(null);
              setFromVersion(false);
              onChangeSection(item.id);
            }}
          >
            {item.icon}
            {item.label}
          </button>
        ))}
        {data?.isDemo && section !== 'analytics' && section !== 'governance' && <span className="impact-mode-pill">{t('Demo data')}</span>}
        {index && <TeamScopeBadge scope={index.teamScope} />}
        <AgentSetup />
      </nav>
      {section === 'graph' && origin && (
        <div className="impact-graph-context">
          <button
            className="text-btn"
            onClick={() => {
              onChangeSection(origin);
              setOrigin(null);
            }}
          >
            ← {origin === 'support' ? t('Back to support') : origin === 'cuts' ? t('Back to version') : t('Back to change')}
          </button>
          <span>
            {t('Graph for {branch} · may differ from the report', { branch: graphBranch })}
          </span>
        </div>
      )}
      <div className="impact-main">
        {section === 'support' && index ? null : (
          <h1 className="impact-section-heading">
            {navItems.find(item => item.id === section)?.label ?? t('Impact')}
          </h1>
        )}
        {renderBody()}
      </div>
    </main>
  );
};

export default ImpactCenterView;
