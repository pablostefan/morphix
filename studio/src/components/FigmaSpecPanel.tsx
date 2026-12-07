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
  const embedUrl = buildFigmaEmbedUrl(figmaUrl);
  if (!embedUrl) {
    return null;
  }

  return (
    <div
      id="figma-spec-panel"
      className="figma-panel"
      aria-label={`Figma spec · ${componentTitle}`}
    >
      <div className="figma-panel-header">
        <a
          id="figma-panel-external-link"
          href={figmaUrl}
          target="_blank"
          rel="noreferrer"
          className="action-btn"
          title="Open the file in Figma"
        >
          <ExternalLink size={12} />
          Open in Figma
        </a>
      </div>

      <div className="figma-panel-hint">
        <Info size={12} />
        <span>
          Private Figma files need a signed-in browser session. If the embed asks you to log in, use <strong>Open in Figma</strong>.
        </span>
      </div>

      <div className="figma-iframe-wrap">
        <iframe
          className="figma-iframe"
          src={embedUrl}
          aria-label={`Figma spec for ${componentTitle}`}
          allowFullScreen
        />
      </div>
    </div>
  );
};
