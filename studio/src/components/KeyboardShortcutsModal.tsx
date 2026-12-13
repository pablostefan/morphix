import { useT } from '../lib/i18n';
import React from 'react';
import { X } from 'lucide-react';

interface KeyboardShortcutsModalProps {
  open: boolean;
  onClose: () => void;
}

const SHORTCUTS: Array<{ keys: string[]; label: string }> = [
  { keys: ['1', '2', '3'], label: 'Side by side, Swipe, Visual difference' },
  { keys: ['4', '5', '6'], label: 'Stacked, Onion skin, Blink' },
  { keys: ['Space'], label: 'Toggle Base / Head in Blink' },
  { keys: ['T'], label: 'Toggle component Light / Dark' },
  { keys: ['J', '/', 'K'], label: 'Next / previous component' },
  { keys: ['R'], label: 'Mark component as reviewed' },
  { keys: ['/'], label: 'Search components' },
  { keys: ['['], label: 'Show or hide the sidebar' },
  { keys: ['I'], label: 'Show or hide the inspector' },
  { keys: ['Shift', 'R'], label: 'Reload Base and Head builds' },
  { keys: ['G'], label: 'Toggle the dependency graph' },
  { keys: ['C'], label: 'Copy a link to this view' },
  { keys: ['?'], label: 'Show or hide this list' },
];

export const KeyboardShortcutsModal: React.FC<KeyboardShortcutsModalProps> = ({
  open,
  onClose,
}) => {
  const t = useT();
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
            {t('Keyboard shortcuts')}
          </h2>
          <button
            type="button"
            className="icon-btn ghost"
            aria-label={t('Close shortcuts')}
            onClick={onClose}
          >
            <X size={15} />
          </button>
        </div>
        <div className="modal-body">
          {SHORTCUTS.map((item) => (
            <div key={item.label} className="shortcut-row">
              <span>{t(item.label)}</span>
              <span style={{ display: 'inline-flex', gap: 4 }}>
                {item.keys.map((k, idx) =>
                  (k === '/' && item.keys.length > 1) ? (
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
