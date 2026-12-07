import React from 'react';
import { BookOpen, Copy, ExternalLink, X } from 'lucide-react';

interface ProductGuideModalProps {
  open: boolean;
  onClose: () => void;
  onCopyText: (text: string, label: string) => void;
}

const GUIDE_STEPS: Array<{
  step: string;
  title: string;
  desc: string;
  code: string;
  copyLabel: string;
}> = [
  {
    step: '1',
    title: 'Instalar o SDK no catálogo Flutter',
    desc: 'Adicione o pacote Morphix nas dependências do app de catálogo do seu Design System.',
    code: `dependencies:\n  morphix:\n    git:\n      url: https://github.com/pablostefan/morphix.git\n      path: packages/morphix\n      ref: main`,
    copyLabel: 'Trecho do pubspec.yaml copiado',
  },
  {
    step: '2',
    title: 'Anotar o widget com @Morphix',
    desc: 'O Morphix gera as stories e o Playground com Knobs a partir do construtor, sem build_runner. Stories extras usam @Story(Widget).',
    code: `/// Botão de ação principal do design system.\n@Morphix(\n  args: {'label': 'Continuar'},\n  figmaUrl: 'https://www.figma.com/design/...',\n)\nclass DsButton extends StatelessWidget {\n  const DsButton({required this.label, required this.onPressed,\n      this.variant = DsButtonVariant.primary, this.isLoading = false});\n  // ...\n}`,
    copyLabel: 'Exemplo @Morphix copiado',
  },
  {
    step: '3',
    title: 'Gerar manifesto, workflow e validar setup',
    desc: 'Use o CLI para gerar o catálogo, criar morphix.yaml + Actions e diagnosticar tudo antes do primeiro PR.',
    code: `dart run morphix init --with-example\ncd morphix_ds_catalog && dart run morphix generate\ncd .. && dart run morphix doctor`,
    copyLabel: 'Comandos CLI copiados',
  },
  {
    step: '4',
    title: 'Visual Diff v2 & Gate de aprovação na PR',
    desc: 'O CI compara Base × Head em Light + Dark pelo bounding-box real do widget, publica Check Run e libera revisão via comentário.',
    code: `# Em qualquer PR com alteração visual:\n/morphix approve\n# Ou para remover a aprovação:\n/morphix reset`,
    copyLabel: 'Comando /morphix approve copiado',
  },
];

export const ProductGuideModal: React.FC<ProductGuideModalProps> = ({
  open,
  onClose,
  onCopyText,
}) => {
  if (!open) return null;

  return (
    <div
      className="modal-backdrop"
      role="dialog"
      aria-modal="true"
      aria-labelledby="guide-modal-title"
      onClick={onClose}
    >
      <div
        id="product-guide-modal"
        className="modal-card wide"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="modal-header">
          <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
            <BookOpen size={16} color="var(--accent-primary)" />
            <h2 id="guide-modal-title" className="modal-title">
              Morphix — Guia rápido de adoção (v0.3.0)
            </h2>
          </div>
          <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
            <a
              href="https://github.com/pablostefan/morphix#readme"
              target="_blank"
              rel="noreferrer"
              className="action-btn"
            >
              <ExternalLink size={12} />
              Documentação
            </a>
            <button
              id="close-guide-modal-btn"
              type="button"
              className="icon-btn ghost"
              aria-label="Fechar guia rápido"
              onClick={onClose}
            >
              <X size={15} />
            </button>
          </div>
        </div>

        <div className="modal-body guide-steps">
          {GUIDE_STEPS.map((item) => (
            <div key={item.step} className="guide-step-card">
              <div className="guide-step-header">
                <span className="guide-step-badge">{item.step}</span>
                <div className="guide-step-text">
                  <div className="guide-step-title">{item.title}</div>
                  <div className="guide-step-desc">{item.desc}</div>
                </div>
                <button
                  type="button"
                  className="icon-btn ghost"
                  title="Copiar código"
                  aria-label={`Copiar código do passo ${item.step}`}
                  onClick={() => onCopyText(item.code, item.copyLabel)}
                >
                  <Copy size={13} />
                </button>
              </div>
              <pre className="guide-code-block">
                <code>{item.code}</code>
              </pre>
            </div>
          ))}
        </div>
      </div>
    </div>
  );
};
