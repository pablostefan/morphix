import { useT } from '../lib/i18n';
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
    title: 'Add Morphix to your design system',
    desc: 'In the package with your widgets: the annotations in dependencies, the CLI in dev_dependencies.',
    code: `dependencies:\n  morphix_annotations:\n    git:\n      url: https://github.com/pablostefan/morphix.git\n      path: packages/morphix_annotations\n      ref: main\n\ndev_dependencies:\n  morphix:\n    git:\n      url: https://github.com/pablostefan/morphix.git\n      path: packages/morphix\n      ref: main`,
    copyLabel: 'pubspec.yaml snippet copied',
  },
  {
    step: '2',
    title: 'Annotate the widget with @Morphix',
    desc: 'Morphix builds the stories and a Playground with props from the constructor, no build_runner needed. Extra stories use @Story(Widget).',
    code: `/// Primary action button of the design system.\n@Morphix(\n  args: {'label': 'Continue'},\n  figmaUrl: 'https://www.figma.com/design/...',\n)\nclass DsButton extends StatelessWidget {\n  const DsButton({required this.label, required this.onPressed,\n      this.variant = DsButtonVariant.primary, this.isLoading = false});\n  // ...\n}`,
    copyLabel: '@Morphix example copied',
  },
  {
    step: '3',
    title: 'Create the config and the CI, check the setup',
    desc: 'init writes morphix.yaml and the CI pipeline; serve opens the catalog, generated in .dart_tool and never committed.',
    code: `dart run morphix init\ndart run morphix doctor\ndart run morphix serve`,
    copyLabel: 'CLI commands copied',
  },
  {
    step: '4',
    title: 'Visual diff and the PR approval gate',
    desc: 'CI compares Base and Head in Light and Dark using the widget bounds, sets the review status and lets you approve with the label or a comment.',
    code: `# On any PR with a visual change:\n/morphix approve\n# Or to withdraw the approval:\n/morphix reset`,
    copyLabel: '/morphix approve copied',
  },
];

export const ProductGuideModal: React.FC<ProductGuideModalProps> = ({
  open,
  onClose,
  onCopyText,
}) => {
  const t = useT();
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
              {t('Getting started with Morphix (v0.4)')}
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
              {t('Docs')}
            </a>
            <button
              id="close-guide-modal-btn"
              type="button"
              className="icon-btn ghost"
              aria-label={t('Close guide')}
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
                  <div className="guide-step-title">{t(item.title)}</div>
                  <div className="guide-step-desc">{t(item.desc)}</div>
                </div>
                <button
                  type="button"
                  className="icon-btn ghost"
                  title={t('Copy code')}
                  aria-label={t('Copy code for step {n}', { n: item.step })}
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
