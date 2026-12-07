import React from 'react';
import { X } from 'lucide-react';

interface KeyboardShortcutsModalProps {
  open: boolean;
  onClose: () => void;
}

const SHORTCUTS: Array<{ keys: string[]; label: string }> = [
  { keys: ['1', '–', '5'], label: 'Alternar modo de comparação' },
  { keys: ['Espaço'], label: 'Alternar Base / Head no modo A/B' },
  { keys: ['T'], label: 'Alternar Light / Dark do componente' },
  { keys: ['J', '/', 'K'], label: 'Próximo / anterior componente' },
  { keys: ['['], label: 'Recolher ou expandir sidebar' },
  { keys: ['R'], label: 'Recarregar builds Base e Head' },
  { keys: ['C'], label: 'Copiar link com estado atual' },
  { keys: ['?'], label: 'Abrir ou fechar este guia' },
];

export const KeyboardShortcutsModal: React.FC<KeyboardShortcutsModalProps> = ({
  open,
  onClose,
}) => {
  if (!open) return null;

  return (
    <div
      className="modal-backdrop"
      role="dialog"
      aria-modal="true"
      aria-labelledby="shortcuts-modal-title"
      onClick={onClose}
    >
      <div className="modal-card" onClick={(e) => e.stopPropagation()}>
        <div className="modal-header">
          <h2 id="shortcuts-modal-title" className="modal-title">
            Atalhos de teclado
          </h2>
          <button
            type="button"
            className="icon-btn ghost"
            aria-label="Fechar atalhos"
            onClick={onClose}
          >
            <X size={15} />
          </button>
        </div>
        <div className="modal-body">
          {SHORTCUTS.map((item) => (
            <div key={item.label} className="shortcut-row">
              <span>{item.label}</span>
              <span style={{ display: 'inline-flex', gap: 4 }}>
                {item.keys.map((k, idx) =>
                  k === '–' || k === '/' ? (
                    <span key={idx}>{k}</span>
                  ) : (
                    <kbd key={idx} className="kbd">
                      {k}
                    </kbd>
                  ),
                )}
              </span>
            </div>
          ))}
        </div>
      </div>
    </div>
  );
};
