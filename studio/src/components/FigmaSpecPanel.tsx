import { useT } from '../lib/i18n';
import React from 'react';
import { ExternalLink, Info } from 'lucide-react';
import { buildFigmaEmbedUrl } from '../lib/figma';

interface FigmaSpecPanelProps {
  componentTitle: string;
  figmaUrl: string;
}

export const FigmaSpecPanel: React.FC<FigmaSpecPanelProps> = ({
  componentTitle,
  figmaUrl,
}) => {
  const t = useT();
  const embedUrl = buildFigmaEmbedUrl(figmaUrl);
  if (!embedUrl) {
    return null;
  }

  return (
    <div
      id="figma-spec-panel"
      className="figma-panel"
      aria-label={t('Figma spec · {name}', { name: componentTitle })}
    >
      <div className="figma-panel-header">
        <a
          id="figma-panel-external-link"
          href={figmaUrl}
          target="_blank"
          rel="noreferrer"
          className="action-btn"
          title={t('Open the file in Figma')}
        >
          <ExternalLink size={12} />
          {t('Open in Figma')}
        </a>
      </div>

      <div className="figma-panel-hint">
        <Info size={12} />
        <span>
          {t('Private Figma files need a signed-in browser session. If the embed asks you to log in, use the Open in Figma button.')}
        </span>
      </div>

      <div className="figma-iframe-wrap">
        <iframe
          className="figma-iframe"
          src={embedUrl}
          aria-label={t('Figma spec for {name}', { name: componentTitle })}
          allowFullScreen
        />
      </div>
    </div>
  );
};
