import React, { useMemo, useState } from 'react';
import { Copy } from 'lucide-react';
import { useT } from '../../lib/i18n';
import type { ImpactPublicConfig } from '../../types/morphix';

interface ImpactSettingsViewProps {
  config?: ImpactPublicConfig | null;
  source: 'static' | 'api' | 'demo';
  onNotify: (message: string) => void;
}

export const ImpactSettingsView: React.FC<ImpactSettingsViewProps> = ({
  config,
  source,
  onNotify,
}) => {
  const t = useT();
  const ic = config?.impactCenter;
  const [enabled, setEnabled] = useState(ic?.enabled ?? true);
  const [storage, setStorage] = useState<'static' | 'api'>(
    ic?.storage ?? 'static',
  );
  const [retentionDays, setRetentionDays] = useState(ic?.retentionDays ?? 90);
  const [mediumImpacted, setMediumImpacted] = useState(
    ic?.risk?.mediumImpacted ?? 5,
  );
  const [highImpacted, setHighImpacted] = useState(
    ic?.risk?.highImpacted ?? 25,
  );
  const [cutsEnabled, setCutsEnabled] = useState(ic?.cuts?.enabled ?? true);
  const [refPatterns, setRefPatterns] = useState(
    (ic?.cuts?.refPatterns ?? ['v*-rc.*', 'rc/*', 'release/*']).join(', '),
  );
  const [maxCuts, setMaxCuts] = useState(ic?.cuts?.maxCuts ?? 30);
  const [teamsEnabled, setTeamsEnabled] = useState(ic?.teams?.enabled ?? false);
  const [webhookEnv, setWebhookEnv] = useState(
    ic?.teams?.webhookEnv ?? 'MORPHIX_TEAMS_WEBHOOK',
  );
  const [onPr, setOnPr] = useState<'always' | 'changed_only' | 'high_risk' | 'never'>(
    ic?.teams?.onPr ?? 'always',
  );
  const [onCut, setOnCut] = useState(ic?.teams?.onCut ?? true);
  const [maxItems, setMaxItems] = useState(ic?.teams?.maxItems ?? 8);

  const generatedYaml = useMemo(() => {
    const patterns = refPatterns
      .split(',')
      .map((s) => s.trim())
      .filter((s) => s.length > 0);
    const lines = [
      'impact_center:',
      `  enabled: ${enabled}`,
      `  storage: ${storage}`,
      ...(storage === 'api'
        ? [
            "  api_url: 'https://impact.your-company.com'",
            '  api_token_env: MORPHIX_IMPACT_TOKEN',
          ]
        : []),
      `  retention_days: ${retentionDays}`,
      '  risk:',
      `    medium_impacted: ${mediumImpacted}`,
      `    high_impacted: ${Math.max(mediumImpacted, highImpacted)}`,
      '  cuts:',
      `    enabled: ${cutsEnabled}`,
      '    ref_patterns:',
      ...(patterns.length > 0
        ? patterns.map((p) => `      - '${p}'`)
        : ["      - 'v*-rc.*'"]),
      `    max_cuts: ${maxCuts}`,
      '  notifications:',
      '    teams:',
      `      enabled: ${teamsEnabled}`,
      `      webhook_env: ${webhookEnv || 'MORPHIX_TEAMS_WEBHOOK'}`,
      `      on_pr: ${onPr}`,
      `      on_cut: ${onCut}`,
      `      max_items: ${maxItems}`,
    ];
    return `${lines.join('\n')}\n`;
  }, [
    enabled,
    storage,
    retentionDays,
    mediumImpacted,
    highImpacted,
    cutsEnabled,
    refPatterns,
    maxCuts,
    teamsEnabled,
    webhookEnv,
    onPr,
    onCut,
    maxItems,
  ]);

  const mcpSnippet = useMemo(
    () =>
      JSON.stringify(
        {
          mcpServers: {
            morphix: {
              command: '/path/to/dart',
              args: ['pub', 'global', 'run', 'morphix_mcp', '--catalog'],
            },
          },
        },
        null,
        2,
      ),
    [],
  );

  const copy = async (text: string, msg: string) => {
    try {
      await navigator.clipboard.writeText(text);
      onNotify(t(msg));
    } catch {
      onNotify(t(msg));
    }
  };

  return (
    <div className="impact-container">
      <div className="impact-page-head">
        <div className="impact-page-title-wrap">
          <h2 className="impact-page-title">
            <span>{t('Settings')}</span>
            <span className={`impact-mode-pill ${source === 'demo' ? 'demo' : ''}`}>
              {source === 'api'
                ? t('API connected')
                : source === 'demo'
                  ? t('Demo data')
                  : t('Read-only')}
            </span>
          </h2>
          <p className="impact-page-sub">
            {t('Visual configurator for morphix.yaml and MCP setup')}
          </p>
        </div>
        <div className="impact-page-actions">
          <button
            type="button"
            className="action-btn primary"
            onClick={() => copy(generatedYaml, 'morphix.yaml copied!')}
          >
            <Copy size={13} />
            <span>{t('Copy morphix.yaml')}</span>
          </button>
        </div>
      </div>

      <div className="impact-settings-grid">
        <div className="impact-card">
          <div className="impact-card-head">
            <h3 className="impact-card-title">{t('Impact Center & Risk')}</h3>
          </div>
          <div className="impact-form-body">
            <div className="impact-field-row">
              <label htmlFor="ic-enabled">{t('Impact Center')}</label>
              <input
                id="ic-enabled"
                type="checkbox"
                checked={enabled}
                onChange={(e) => setEnabled(e.target.checked)}
              />
            </div>
            <div className="impact-field">
              <label htmlFor="ic-storage">{t('Storage mode')}</label>
              <select
                id="ic-storage"
                value={storage}
                onChange={(e) => setStorage(e.target.value as 'static' | 'api')}
              >
                <option value="static">{t('Static (_morphix/impact/)')}</option>
                <option value="api">{t('Backend API')}</option>
              </select>
            </div>
            <div className="impact-field">
              <label htmlFor="ic-retention">{t('Retention (days)')}</label>
              <input
                id="ic-retention"
                type="number"
                min={0}
                value={retentionDays}
                onChange={(e) => setRetentionDays(Math.max(0, Number(e.target.value) || 0))}
              />
            </div>
            <div className="impact-field">
              <label htmlFor="ic-med">{t('Medium risk threshold')}</label>
              <input
                id="ic-med"
                type="number"
                min={0}
                value={mediumImpacted}
                onChange={(e) => setMediumImpacted(Math.max(0, Number(e.target.value) || 0))}
              />
            </div>
            <div className="impact-field">
              <label htmlFor="ic-high">{t('High risk threshold')}</label>
              <input
                id="ic-high"
                type="number"
                min={mediumImpacted}
                value={highImpacted}
                onChange={(e) => setHighImpacted(Math.max(mediumImpacted, Number(e.target.value) || 0))}
              />
            </div>
          </div>
        </div>

        <div className="impact-card">
          <div className="impact-card-head">
            <h3 className="impact-card-title">{t('Cuts / Release Candidates')}</h3>
          </div>
          <div className="impact-form-body">
            <div className="impact-field-row">
              <label htmlFor="ic-cuts-enabled">{t('Enable RC cuts')}</label>
              <input
                id="ic-cuts-enabled"
                type="checkbox"
                checked={cutsEnabled}
                onChange={(e) => setCutsEnabled(e.target.checked)}
              />
            </div>
            <div className="impact-field">
              <label htmlFor="ic-ref-patterns">
                {t('Ref patterns (comma separated)')}
              </label>
              <input
                id="ic-ref-patterns"
                type="text"
                value={refPatterns}
                onChange={(e) => setRefPatterns(e.target.value)}
              />
            </div>
            <div className="impact-field">
              <label htmlFor="ic-max-cuts">{t('Max saved cuts')}</label>
              <input
                id="ic-max-cuts"
                type="number"
                min={1}
                value={maxCuts}
                onChange={(e) => setMaxCuts(Math.max(1, Number(e.target.value) || 1))}
              />
            </div>
          </div>
        </div>

        <div className="impact-card">
          <div className="impact-card-head">
            <h3 className="impact-card-title">
              {t('Microsoft Teams Notifications')}
            </h3>
          </div>
          <div className="impact-form-body">
            <div className="impact-field-row">
              <label htmlFor="ic-teams-enabled">
                {t('Enable Teams notifications')}
              </label>
              <input
                id="ic-teams-enabled"
                type="checkbox"
                checked={teamsEnabled}
                onChange={(e) => setTeamsEnabled(e.target.checked)}
              />
            </div>
            <div className="impact-field">
              <label htmlFor="ic-webhook-env">{t('Webhook env var')}</label>
              <input
                id="ic-webhook-env"
                type="text"
                value={webhookEnv}
                onChange={(e) => setWebhookEnv(e.target.value)}
              />
              <span className="impact-field-hint">
                {t(
                  'Never paste the webhook URL in morphix.yaml — set it as a CI secret.',
                )}
              </span>
            </div>
            <div className="impact-field">
              <label htmlFor="ic-on-pr">{t('Notify on PR')}</label>
              <select
                id="ic-on-pr"
                value={onPr}
                onChange={(e) =>
                  setOnPr(
                    e.target.value as
                      | 'always'
                      | 'changed_only'
                      | 'high_risk'
                      | 'never',
                  )
                }
              >
                <option value="always">{t('Always (every PR)')}</option>
                <option value="changed_only">
                  {t('Changed components only')}
                </option>
                <option value="high_risk">{t('High risk only')}</option>
                <option value="never">{t('Never')}</option>
              </select>
            </div>
            <div className="impact-field-row">
              <label htmlFor="ic-on-cut">{t('Notify on new RC cut')}</label>
              <input
                id="ic-on-cut"
                type="checkbox"
                checked={onCut}
                onChange={(e) => setOnCut(e.target.checked)}
              />
            </div>
            <div className="impact-field">
              <label htmlFor="ic-max-items">{t('Max items per card')}</label>
              <input
                id="ic-max-items"
                type="number"
                min={1}
                value={maxItems}
                onChange={(e) => setMaxItems(Math.max(1, Number(e.target.value) || 1))}
              />
            </div>
          </div>
        </div>

        <div className="impact-card">
          <div className="impact-card-head">
            <h3 className="impact-card-title">{t('Active Axes & MCP')}</h3>
            <button
              type="button"
              className="action-btn"
              onClick={() => copy(mcpSnippet, 'MCP snippet copied!')}
            >
              <Copy size={13} />
              <span>{t('Copy MCP config')}</span>
            </button>
          </div>
          <div className="impact-form-body">
            <div className="impact-reasons">
              {(
                [
                  ['graph', config?.axes?.graph],
                  ['ai', config?.axes?.ai],
                  ['a11y', config?.axes?.a11y],
                  ['fuzz', config?.axes?.fuzz],
                  ['figma', config?.axes?.figma],
                ] as const
              ).map(([axis, active]) => (
                <span
                  key={axis}
                  className={`ic-pill ${active ? 'success' : 'muted'}`}
                >
                  <span className="ic-pill-dot" />
                  {axis}
                </span>
              ))}
            </div>
            <pre className="impact-code-block">{mcpSnippet}</pre>
          </div>
        </div>
      </div>

      <div className="impact-card">
        <div className="impact-card-head">
          <h3 className="impact-card-title">{t('Generated morphix.yaml')}</h3>
          <button
            type="button"
            className="action-btn"
            onClick={() => copy(generatedYaml, 'morphix.yaml copied!')}
          >
            <Copy size={13} />
            <span>{t('Copy morphix.yaml')}</span>
          </button>
        </div>
        <pre className="impact-code-block">{generatedYaml}</pre>
      </div>
    </div>
  );
};
