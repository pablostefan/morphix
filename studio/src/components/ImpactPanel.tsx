import React from 'react';
import { useT } from '../lib/i18n';
import { VISUAL_LABEL, type ImpactPanelModel } from '../lib/impactView';

interface ImpactPanelProps {
  model: ImpactPanelModel;
  onSelectComponent?: (id: string) => void;
}

export const ImpactPanel: React.FC<ImpactPanelProps> = ({ model, onSelectComponent }) => {
  const t = useT();
  const unexpectedWithoutEdge = model.role === 'none' && model.visual === 'unexpected';

  return (
    <div className="impact-panel">
      <div className="impact-panel-head">
        <span className="impact-role">{t(model.roleLabel)}</span>
        {model.visualLabel && (
          <span className={`impact-pill tone-${model.tone}`}>{t(model.visualLabel)}</span>
        )}
      </div>

      {unexpectedWithoutEdge && (
        <p className="impact-note">
          {t('Pixels changed but nothing this PR changed reaches it in the graph: possible regression (font, asset, external package or rendering).')}
        </p>
      )}

      <dl className="changes-meta">
        {model.via.length > 0 && (
          <div>
            <dt>{t('Via')}</dt>
            <dd>{model.via.join(', ')}</dd>
          </div>
        )}
        {model.path.length > 0 && (
          <div>
            <dt>{t('Path')}</dt>
            <dd>{model.path.join(' → ')}</dd>
          </div>
        )}
        {model.depth > 0 && (
          <div>
            <dt>{t('Depth')}</dt>
            <dd>{model.depth}</dd>
          </div>
        )}
      </dl>

      {model.uncertain && (
        <p className="impact-note">
          {t('Uncertain edge: the graph could not confirm this dependency, so it may not be real.')}
        </p>
      )}

      {model.dependents.length > 0 && (
        <div className="changes-list">
          <div className="changes-list-label">{t('Dependents')}</div>
          {model.dependents.map((row) => (
            <button
              key={row.id}
              type="button"
              className="impact-dependent"
              onClick={() => onSelectComponent?.(row.id)}
            >
              <span className="impact-dependent-title">{row.title}</span>
              <span className={`impact-pill tone-${row.tone}`}>
                {t(row.visual ? VISUAL_LABEL[row.visual] : 'Not compared')}
              </span>
            </button>
          ))}
        </div>
      )}
    </div>
  );
};
