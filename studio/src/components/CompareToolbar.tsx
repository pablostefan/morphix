import { useT } from '../lib/i18n';
import React from 'react';
import {
  Blend,
  Check,
  ChevronDown,
  Columns2,
  Images,
  Eye,
  Maximize,
  Moon,
  MoreHorizontal,
  PanelRight,
  RotateCw,
  Rows2,
  SlidersHorizontal,
  SplitSquareHorizontal,
  Sun,
} from 'lucide-react';
import type {
  BrandPresetOption,
  CompareMode,
  StageBackground,
  StageTheme,
  StudioView,
  UrlState,
  ViewportPreset,
} from '../types/morphix';
import { resolveViewportDimensions } from '../lib/urlState';
import { Popover } from './Popover';

interface CompareToolbarProps {
  view: StudioView;
  comparisonAvailable?: boolean;
  urlState: UrlState;
  availableBrands: BrandPresetOption[];
  effectiveZoom: number;
  inspectorOpen: boolean;
  onToggleInspector: () => void;
  onChangeMode: (mode: CompareMode) => void;
  onChangeViewport: (preset: ViewportPreset) => void;
  onToggleRotate: () => void;
  onChangeStageTheme: (theme: StageTheme) => void;
  onChangeBrand: (brand: string) => void;
  onChangeTextScale: (scale: number) => void;
  onChangeBackground: (bg: StageBackground) => void;
  onChangeZoom: (zoom: number) => void;
}

type ModeDef = {
  id: CompareMode;
  label: string;
  shortcut: string;
  Icon: React.FC<{ size?: number }>;
};

const PRIMARY_MODES: ModeDef[] = [
  { id: 'side-by-side', label: 'Side by side', shortcut: '1', Icon: Columns2 },
  { id: 'curtain', label: 'Swipe', shortcut: '2', Icon: SplitSquareHorizontal },
  { id: 'diff', label: 'Visual difference', shortcut: '3', Icon: Images },
];

const MORE_MODES: ModeDef[] = [
  { id: 'stacked', label: 'Stacked', shortcut: '4', Icon: Rows2 },
  { id: 'onion', label: 'Onion skin', shortcut: '5', Icon: Blend },
  { id: 'blink', label: 'Blink A/B', shortcut: '6', Icon: Eye },
];

const ZOOM_OPTIONS = [0.5, 0.75, 1, 1.5, 2, 3];

const VIEWPORTS: Array<{ id: ViewportPreset; label: string; hint: string }> = [
  { id: 'auto', label: 'Fill', hint: 'Use the whole pane' },
  { id: 'mobile', label: 'Mobile', hint: '390 × 844' },
  { id: 'tablet', label: 'Tablet', hint: '768 × 1024' },
  { id: 'desktop', label: 'Desktop', hint: '1280 × 800' },
];

const BACKGROUNDS: Array<{ id: StageBackground; label: string }> = [
  { id: 'surface', label: 'Theme' },
  { id: 'light', label: 'Light' },
  { id: 'dark', label: 'Dark' },
  { id: 'grid', label: 'Grid' },
];

const TEXT_SCALES = [1, 1.25, 1.5, 2];

export const CompareToolbar: React.FC<CompareToolbarProps> = ({
  view,
  comparisonAvailable = true,
  urlState,
  availableBrands,
  effectiveZoom,
  inspectorOpen,
  onToggleInspector,
  onChangeMode,
  onChangeViewport,
  onToggleRotate,
  onChangeStageTheme,
  onChangeBrand,
  onChangeTextScale,
  onChangeBackground,
  onChangeZoom,
}) => {
  const t = useT();
  const dims = resolveViewportDimensions(urlState);
  const moreActive = MORE_MODES.find((m) => m.id === urlState.mode);
  const zoomLabel = `${Math.round(effectiveZoom * 100)}%`;
  const isFit = urlState.zoom <= 0;

  return (
    <div className="compare-toolbar" role="toolbar" aria-label={t('Stage controls')}>
      <div className="toolbar-group">
        {view === 'compare' && comparisonAvailable && (
          <>
            <div className="segmented" role="group" aria-label={t('Compare mode')}>
              {PRIMARY_MODES.map(({ id, label, shortcut, Icon }) => (
                <button
                  key={id}
                  id={`mode-${id}`}
                  type="button"
                  className={`seg-btn ${urlState.mode === id ? 'active' : ''}`}
                  title={`${t(label)} (${shortcut})`}
                  aria-label={t(label)}
                  aria-keyshortcuts={shortcut}
                  aria-pressed={urlState.mode === id}
                  onClick={() => onChangeMode(id)}
                >
                  <Icon size={13} />
                  <span className="seg-label">{t(label)}</span>
                </button>
              ))}
              {moreActive && (
                <button
                  id={`mode-${moreActive.id}`}
                  type="button"
                  className="seg-btn active"
                  aria-pressed
                  title={`${t(moreActive.label)} (${moreActive.shortcut})`}
                >
                  <moreActive.Icon size={13} />
                  <span className="seg-label">{t(moreActive.label)}</span>
                </button>
              )}
            </div>
            <Popover
              id="more-modes-menu"
              trigger={({ open, toggle }) => (
                <button
                  id="more-modes-btn"
                  type="button"
                  className={`icon-btn ${open ? 'active' : ''}`}
                  title={t('More compare modes')}
                  aria-label={t('More compare modes')}
                  aria-expanded={open}
                  onClick={toggle}
                >
                  <MoreHorizontal size={14} />
                </button>
              )}
            >
              {(close) =>
                MORE_MODES.map(({ id, label, shortcut, Icon }) => (
                  <button
                    key={id}
                    id={`mode-menu-${id}`}
                    type="button"
                    role="menuitemradio"
                    aria-checked={urlState.mode === id}
                    className="menu-item"
                    onClick={() => {
                      onChangeMode(id);
                      close();
                    }}
                  >
                    <Icon size={13} />
                    <span className="menu-item-label">{t(label)}</span>
                    <kbd className="kbd">{shortcut}</kbd>
                  </button>
                ))
              }
            </Popover>
          </>
        )}
      </div>

      <div className="toolbar-group">
        <div className="segmented" role="group" aria-label={t('Component theme')}>
          <button
            id="stage-theme-light"
            aria-label={t('Light')}
            aria-pressed={urlState.stageTheme === 'light'}
            type="button"
            className={`seg-btn ${urlState.stageTheme === 'light' ? 'active' : ''}`}
            title={t('Light theme (T)')}
            onClick={() => onChangeStageTheme('light')}
          >
            <Sun size={13} />
            <span className="seg-label">{t('Light')}</span>
          </button>
          <button
            id="stage-theme-dark"
            aria-label={t('Dark')}
            aria-pressed={urlState.stageTheme === 'dark'}
            type="button"
            className={`seg-btn ${urlState.stageTheme === 'dark' ? 'active' : ''}`}
            title={t('Dark theme (T)')}
            onClick={() => onChangeStageTheme('dark')}
          >
            <Moon size={13} />
            <span className="seg-label">{t('Dark')}</span>
          </button>
        </div>

        <Popover
          id="zoom-menu"
          align="right"
          trigger={({ open, toggle }) => (
            <button
              id="zoom-menu-btn"
              type="button"
              className={`action-btn ${open ? 'active' : ''}`}
              title={t('Zoom')}
              aria-expanded={open}
              onClick={toggle}
            >
              <Maximize size={13} className="zoom-icon" />
              <span>{isFit ? `Fit · ${zoomLabel}` : zoomLabel}</span>
              <ChevronDown size={12} className="chevron" />
            </button>
          )}
        >
          {(close) => (
            <>
              <button
                id="zoom-fit"
                type="button"
                role="menuitemradio"
                aria-checked={isFit}
                className="menu-item"
                onClick={() => {
                  onChangeZoom(0);
                  close();
                }}
              >
                <span className="menu-check">{isFit && <Check size={12} />}</span>
                <span className="menu-item-label">{t('Fit to component')}</span>
              </button>
              <div className="menu-sep" />
              {ZOOM_OPTIONS.map((z) => (
                <button
                  key={z}
                  id={`zoom-${z}`}
                  type="button"
                  role="menuitemradio"
                  aria-checked={!isFit && urlState.zoom === z}
                  className="menu-item"
                  onClick={() => {
                    onChangeZoom(z);
                    close();
                  }}
                >
                  <span className="menu-check">
                    {!isFit && urlState.zoom === z && <Check size={12} />}
                  </span>
                  <span className="menu-item-label">{Math.round(z * 100)}%</span>
                </button>
              ))}
            </>
          )}
        </Popover>

        <Popover
          id="view-options-menu"
          align="right"
          trigger={({ open, toggle }) => (
            <button
              id="view-options-btn"
              type="button"
              className={`action-btn ${open ? 'active' : ''}`}
              title={t('Viewport, text scale, background and brand')}
              aria-expanded={open}
              onClick={toggle}
            >
              <SlidersHorizontal size={13} />
              <span className="seg-label">{t('View')}</span>
              <ChevronDown size={12} className="chevron" />
            </button>
          )}
        >
          {() => (
            <div className="view-menu">
              <div className="menu-section-label">{t('Viewport')}</div>
              <div className="menu-chip-row">
                {VIEWPORTS.map((vp) => (
                  <button
                    key={vp.id}
                    id={`vp-${vp.id}`}
                    type="button"
                    title={vp.hint ? t(vp.hint) : undefined}
                    className={`menu-chip ${urlState.viewport === vp.id ? 'active' : ''}`}
                    onClick={() => onChangeViewport(vp.id)}
                  >
                    {t(vp.label)}
                  </button>
                ))}
                {urlState.viewport !== 'auto' && (
                  <button
                    id="vp-rotate-btn"
                    type="button"
                    className="menu-chip"
                    title={t('Rotate (portrait / landscape)')}
                    aria-label={t('Rotate viewport')}
                    onClick={onToggleRotate}
                  >
                    <RotateCw size={12} />
                  </button>
                )}
              </div>
              {urlState.viewport !== 'auto' && (
                <div className="menu-hint">{dims.label}</div>
              )}

              <div className="menu-section-label">{t('Text scale')}</div>
              <div className="menu-chip-row">
                {TEXT_SCALES.map((s) => (
                  <button
                    key={s}
                    id={`text-scale-${s}`}
                    type="button"
                    className={`menu-chip ${urlState.textScale === s ? 'active' : ''}`}
                    onClick={() => onChangeTextScale(s)}
                  >
                    {s}×
                  </button>
                ))}
              </div>

              <div className="menu-section-label">{t('Background')}</div>
              <div className="menu-chip-row">
                {BACKGROUNDS.map((bg) => (
                  <button
                    key={bg.id}
                    id={`bg-${bg.id}`}
                    type="button"
                    className={`menu-chip ${urlState.background === bg.id ? 'active' : ''}`}
                    onClick={() => onChangeBackground(bg.id)}
                  >
                    {t(bg.label)}
                  </button>
                ))}
              </div>

              {availableBrands.length > 1 && (
                <>
                  <div className="menu-section-label">{t('Brand')}</div>
                  <div className="menu-chip-row">
                    {availableBrands.map((b) => (
                      <button
                        key={b.id}
                        id={`brand-${b.id}`}
                        type="button"
                        className={`menu-chip ${(urlState.brand ?? availableBrands[0].id) === b.id ? 'active' : ''}`}
                        onClick={() => onChangeBrand(b.id)}
                      >
                        {b.name}
                      </button>
                    ))}
                  </div>
                </>
              )}
            </div>
          )}
        </Popover>

        <button
          id="toggle-inspector-btn"
          type="button"
          className={`icon-btn ${inspectorOpen ? 'active' : ''}`}
          title={t('Toggle inspector (I)')}
          aria-label={t('Toggle inspector')}
          aria-pressed={inspectorOpen}
          onClick={onToggleInspector}
        >
          <PanelRight size={14} />
        </button>
      </div>
    </div>
  );
};
