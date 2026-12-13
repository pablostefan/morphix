import React, { useEffect, useRef, useState } from 'react';
import { ChevronDown, Copy, Download, FileCode, FileSpreadsheet, FileText } from 'lucide-react';
import { useT } from '../../lib/i18n';
import { downloadTextFile } from '../../lib/impactExport';

export interface ExportReportMenuProps {
  filenameBase: string;
  getMarkdown: () => string;
  getJson: () => string;
  getCsv: () => string;
  onNotify: (message: string) => void;
  primary?: boolean;
}

export const ExportReportMenu: React.FC<ExportReportMenuProps> = ({
  filenameBase,
  getMarkdown,
  getJson,
  getCsv,
  onNotify,
  primary = false,
}) => {
  const t = useT();
  const [open, setOpen] = useState(false);
  const wrapRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    if (!open) return;
    const onPointerDown = (e: MouseEvent) => {
      if (wrapRef.current && !wrapRef.current.contains(e.target as Node)) {
        setOpen(false);
      }
    };
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') setOpen(false);
    };
    window.addEventListener('mousedown', onPointerDown);
    window.addEventListener('keydown', onKeyDown);
    return () => {
      window.removeEventListener('mousedown', onPointerDown);
      window.removeEventListener('keydown', onKeyDown);
    };
  }, [open]);

  const handleCopyMarkdown = async () => {
    const md = getMarkdown();
    try {
      await navigator.clipboard.writeText(md);
      onNotify(t('Markdown report copied!'));
    } catch {
      downloadTextFile(md, `${filenameBase}.md`, 'text/markdown;charset=utf-8');
      onNotify(t('Report downloaded!'));
    }
    setOpen(false);
  };

  const handleDownload = (
    content: string,
    ext: string,
    mimeType: string,
  ) => {
    downloadTextFile(content, `${filenameBase}.${ext}`, mimeType);
    onNotify(t('Report downloaded!'));
    setOpen(false);
  };

  return (
    <div className="impact-export-wrap" ref={wrapRef}>
      <button
        type="button"
        className={`action-btn ${primary ? 'primary' : ''}`}
        aria-haspopup="menu"
        aria-expanded={open}
        onClick={() => setOpen((prev) => !prev)}
      >
        <Download size={13} />
        <span>{t('Export')}</span>
        <ChevronDown size={12} />
      </button>
      {open && (
        <div className="impact-export-menu" role="menu">
          <button
            type="button"
            className="impact-export-item"
            role="menuitem"
            onClick={handleCopyMarkdown}
          >
            <Copy size={13} />
            <span>{t('Copy Markdown')}</span>
          </button>
          <button
            type="button"
            className="impact-export-item"
            role="menuitem"
            onClick={() =>
              handleDownload(
                getMarkdown(),
                'md',
                'text/markdown;charset=utf-8',
              )
            }
          >
            <FileText size={13} />
            <span>{t('Download Markdown (.md)')}</span>
          </button>
          <button
            type="button"
            className="impact-export-item"
            role="menuitem"
            onClick={() =>
              handleDownload(
                getJson(),
                'json',
                'application/json;charset=utf-8',
              )
            }
          >
            <FileCode size={13} />
            <span>{t('Download JSON (.json)')}</span>
          </button>
          <button
            type="button"
            className="impact-export-item"
            role="menuitem"
            onClick={() =>
              handleDownload(getCsv(), 'csv', 'text/csv;charset=utf-8')
            }
          >
            <FileSpreadsheet size={13} />
            <span>{t('Download CSV (.csv)')}</span>
          </button>
        </div>
      )}
    </div>
  );
};
