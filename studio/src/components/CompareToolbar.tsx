import React from 'react';
import {
  Blend,
  Columns2,
  Diff,
  Eye,
  Monitor,
  Moon,
  RotateCw,
  Rows2,
  SlidersHorizontal,
  Smartphone,
  SplitSquareHorizontal,
  Sun,
  Tablet,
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

interface CompareToolbarProps {
  view: StudioView;
  urlState: UrlState;
  availableBrands: BrandPresetOption[];
  knobsCount: number;
  knobsOpen: boolean;
  onToggleKnobs: () => void;
  onChangeMode: (mode: CompareMode) => void;
  onChangeViewport: (preset: ViewportPreset) => void;
  onToggleRotate: () => void;
  onChangeStageTheme: (theme: StageTheme) => void;
  onChangeBrand: (brand: string) => void;
  onChangeTextScale: (scale: number) => void;
  onChangeBackground: (bg: StageBackground) => void;
  onChangeZoom: (zoom: number) => void;
}

const COMPARE_MODES: Array<{
  id: CompareMode;
  label: string;
  shortcut: string;
  Icon: React.FC<{ size?: number }>;
}> = [
  { id: 'side-by-side', label: 'Lado a lado', shortcut: '1', Icon: Columns2 },
  { id: 'stacked', label: 'Empilhado', shortcut: '2', Icon: Rows2 },
  {
    id: 'curtain',
    label: 'Cortina',
    shortcut: '3',
    Icon: SplitSquareHorizontal,
  },
  { id: 'onion', label: 'Sobreposição', shortcut: '4', Icon: Blend },
  { id: 'blink', label: 'Alternar A/B', shortcut: '5', Icon: Eye },
  { id: 'diff', label: 'Diff', shortcut: '6', Icon: Diff },
];

export const CompareToolbar: React.FC<CompareToolbarProps> = ({
  view,
  urlState,
  availableBrands,
  knobsCount,
  knobsOpen,
  onToggleKnobs,
  onChangeMode,
  onChangeViewport,
  onToggleRotate,
  onChangeStageTheme,
  onChangeBrand,
  onChangeTextScale,
  onChangeBackground,
  onChangeZoom,
}) => {
  const dims = resolveViewportDimensions(urlState);

  return (
    <div
      className="compare-toolbar"
      role="toolbar"
      aria-label="Controles de inspeção"
    >
      <div className="toolbar-group">
        {view === 'compare' && (
          <div className="segmented" aria-label="Modo de comparação">
            {COMPARE_MODES.map(({ id, label, shortcut, Icon }) => (
              <button
                key={id}
                id={`mode-${id}`}
                type="button"
                className={`seg-btn ${urlState.mode === id ? 'active' : ''}`}
                title={`${label} (${shortcut})`}
                aria-pressed={urlState.mode === id}
                onClick={() => onChangeMode(id)}
              >
                <Icon size={13} />
                <span>{label}</span>
              </button>
            ))}
          </div>
        )}
      </div>

      <div className="toolbar-group">
        <div className="segmented" aria-label="Viewport">
          <button
            id="vp-auto"
            type="button"
            className={`seg-btn ${urlState.viewport === 'auto' ? 'active' : ''}`}
            title="Largura automática"
            onClick={() => onChangeViewport('auto')}
          >
            Auto
          </button>
          <button
            id="vp-mobile"
            type="button"
            className={`seg-btn ${urlState.viewport === 'mobile' ? 'active' : ''}`}
            title="Mobile 375×667"
            onClick={() => onChangeViewport('mobile')}
          >
            <Smartphone size={13} />
            Mobile
          </button>
          <button
            id="vp-tablet"
            type="button"
            className={`seg-btn ${urlState.viewport === 'tablet' ? 'active' : ''}`}
            title="Tablet 768×1024"
            onClick={() => onChangeViewport('tablet')}
          >
            <Tablet size={13} />
            Tablet
          </button>
          <button
            id="vp-desktop"
            type="button"
            className={`seg-btn ${urlState.viewport === 'desktop' ? 'active' : ''}`}
            title="Desktop 1280×800"
            onClick={() => onChangeViewport('desktop')}
          >
            <Monitor size={13} />
            Desktop
          </button>
        </div>

        {urlState.viewport !== 'auto' && (
          <>
            <button
              id="vp-rotate-btn"
              type="button"
              className="icon-btn"
              title="Alternar orientação (retrato/paisagem)"
              aria-label="Alternar orientação"
              onClick={onToggleRotate}
            >
              <RotateCw size={13} />
            </button>
            <span className="vp-readout">{dims.label}</span>
          </>
        )}

        <div className="segmented" aria-label="Tema do componente">
          <button
            id="stage-theme-light"
            type="button"
            className={`seg-btn ${urlState.stageTheme === 'light' ? 'active' : ''}`}
            title="Componente em Light Mode (T)"
            onClick={() => onChangeStageTheme('light')}
          >
            <Sun size={13} />
            Light
          </button>
          <button
            id="stage-theme-dark"
            type="button"
            className={`seg-btn ${urlState.stageTheme === 'dark' ? 'active' : ''}`}
            title="Componente em Dark Mode (T)"
            onClick={() => onChangeStageTheme('dark')}
          >
            <Moon size={13} />
            Dark
          </button>
        </div>

        {availableBrands.length > 1 && (
          <select
            id="select-stage-brand"
            className="toolbar-select"
            aria-label="Marca / tema"
            title="Marca / preset de tema"
            value={urlState.brand ?? availableBrands[0].id}
            onChange={(e) => onChangeBrand(e.target.value)}
          >
            {availableBrands.map((b) => (
              <option key={b.id} value={b.id}>
                Marca: {b.name}
              </option>
            ))}
          </select>
        )}

        <select
          id="select-text-scale"
          className="toolbar-select"
          aria-label="Escala de fonte"
          title="Escala de fonte (acessibilidade)"
          value={String(urlState.textScale)}
          onChange={(e) => onChangeTextScale(Number(e.target.value))}
        >
          <option value="1">Texto 1.0x</option>
          <option value="1.25">Texto 1.25x</option>
          <option value="1.5">Texto 1.5x</option>
          <option value="2">Texto 2.0x</option>
        </select>

        <select
          id="select-stage-bg"
          className="toolbar-select"
          aria-label="Fundo do palco"
          title="Fundo do palco"
          value={urlState.background}
          onChange={(e) => onChangeBackground(e.target.value as StageBackground)}
        >
          <option value="surface">Fundo: Tema</option>
          <option value="light">Fundo: Claro</option>
          <option value="dark">Fundo: Escuro</option>
          <option value="grid">Fundo: Grid</option>
        </select>

        <select
          id="select-stage-zoom"
          className="toolbar-select"
          aria-label="Zoom do palco"
          title="Zoom do componente"
          value={String(urlState.zoom)}
          onChange={(e) => onChangeZoom(Number(e.target.value))}
        >
          <option value="0.75">Zoom 75%</option>
          <option value="1">Zoom 100%</option>
          <option value="1.25">Zoom 125%</option>
          <option value="1.5">Zoom 150%</option>
        </select>

        {knobsCount > 0 && (
          <button
            id="toggle-knobs-btn"
            type="button"
            className={`action-btn ${knobsOpen ? 'primary' : ''}`}
            title="Abrir/fechar controles interativos (Knobs)"
            aria-pressed={knobsOpen}
            onClick={onToggleKnobs}
          >
            <SlidersHorizontal size={13} />
            Knobs ({knobsCount})
          </button>
        )}
      </div>
    </div>
  );
};
