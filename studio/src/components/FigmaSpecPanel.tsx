import React from 'react';
import { ExternalLink, Info, X } from 'lucide-react';
import { buildFigmaEmbedUrl } from '../lib/figma';

interface FigmaSpecPanelProps {
  componentTitle: string;
  figmaUrl: string;
  onClose: () => void;
}

export const FigmaSpecPanel: React.FC<FigmaSpecPanelProps> = ({
  componentTitle,
  figmaUrl,
  onClose,
}) => {
  const embedUrl = buildFigmaEmbedUrl(figmaUrl);
  if (!embedUrl) {
    return null;
  }

  return (
    <aside
      id="figma-spec-panel"
      className="figma-panel"
      aria-label={`Especificação Figma · ${componentTitle}`}
    >
      <div className="figma-panel-header">
        <div className="figma-panel-title-wrap">
          <svg
            width="14"
            height="14"
            viewBox="0 0 24 24"
            fill="none"
            stroke="currentColor"
            strokeWidth="2"
            strokeLinecap="round"
            strokeLinejoin="round"
            aria-hidden="true"
          >
            <path d="M5 5.5A3.5 3.5 0 0 1 8.5 2H12v7H8.5A3.5 3.5 0 0 1 5 5.5z" />
            <path d="M12 2h3.5a3.5 3.5 0 1 1 0 7H12V2z" />
            <path d="M12 12.5a3.5 3.5 0 1 1 7 0 3.5 3.5 0 1 1-7 0z" />
            <path d="M5 19.5A3.5 3.5 0 0 1 8.5 16H12v3.5a3.5 3.5 0 1 1-7 0z" />
            <path d="M5 12.5A3.5 3.5 0 0 1 8.5 9H12v7H8.5A3.5 3.5 0 0 1 5 12.5z" />
          </svg>
          <span className="figma-panel-title">Especificação Figma</span>
        </div>

        <div className="figma-panel-actions">
          <a
            id="figma-panel-external-link"
            href={figmaUrl}
            target="_blank"
            rel="noreferrer"
            className="action-btn"
            title="Abrir arquivo diretamente no Figma"
          >
            <ExternalLink size={12} />
            Abrir no Figma
          </a>
          <button
            id="figma-panel-close-btn"
            type="button"
            className="icon-btn ghost"
            aria-label="Fechar painel Figma"
            onClick={onClose}
          >
            <X size={14} />
          </button>
        </div>
      </div>

      <div className="figma-panel-hint">
        <Info size={12} />
        <span>
          Arquivos privados do Figma exigem sessão autenticada no navegador; caso o embed peça login, use <strong>Abrir no Figma</strong>.
        </span>
      </div>

      <div className="figma-iframe-wrap">
        <iframe
          className="figma-iframe"
          src={embedUrl}
          aria-label={`Especificação Figma de ${componentTitle}`}
          allowFullScreen
        />
      </div>
    </aside>
  );
};
