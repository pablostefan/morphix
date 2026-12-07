import React from 'react';
import type { StageBackground, StageTheme } from '../types/morphix';

interface StandaloneDemoRendererProps {
  role: 'base' | 'head' | 'catalog';
  componentId: string;
  storyId: string;
  stageTheme: StageTheme;
  textScale: number;
  background: StageBackground;
  zoom: number;
}

function resolveStageClass(
  background: StageBackground,
  stageTheme: StageTheme,
): string {
  if (background === 'grid') {
    return stageTheme === 'dark' ? 'bg-grid-dark' : 'bg-grid-light';
  }
  if (background === 'light') return 'bg-light';
  if (background === 'dark') return 'bg-dark';
  return stageTheme === 'dark' ? 'bg-surface-dark' : 'bg-surface-light';
}

export const StandaloneDemoRenderer: React.FC<StandaloneDemoRendererProps> = ({
  role,
  componentId,
  storyId,
  stageTheme,
  textScale,
  background,
  zoom,
}) => {
  const isDark = stageTheme === 'dark';
  const isBase = role === 'base';
  const stageClass = resolveStageClass(background, stageTheme);

  const renderWidget = () => {
    if (componentId === 'ds_button') {
      const normalized = storyId || 'primary';
      const isDisabled = normalized === 'disabled';
      const isLoading = normalized === 'loading';
      const isSecondary = normalized === 'secondary';
      const isDanger = normalized === 'danger';

      const labelMap: Record<string, string> = {
        primary: 'Continuar',
        secondary: 'Cancelar',
        danger: 'Excluir conta',
        disabled: 'Indisponivel',
        loading: 'Salvando...',
      };
      const label = labelMap[normalized] ?? 'Continuar';

      // Base simulates previous pill-red style; Head simulates updated DS Blue tokens
      let bg = isBase ? '#DC2626' : isDark ? '#3B82F6' : '#2563EB';
      let color = '#FFFFFF';
      let border = 'none';

      if (isSecondary) {
        bg = isDark ? '#1E293B' : '#F1F5F9';
        color = isDark ? '#F1F5F9' : '#0F172A';
        border = `1px solid ${isDark ? '#334155' : '#CBD5E1'}`;
      } else if (isDanger) {
        bg = isDark ? '#EF4444' : '#DC2626';
      } else if (isDisabled || isLoading) {
        bg = isDark ? '#1E293B' : '#E2E8F0';
        color = isDark ? '#64748B' : '#94A3B8';
      }

      return (
        <button
          type="button"
          disabled={isDisabled || isLoading}
          style={{
            display: 'inline-flex',
            alignItems: 'center',
            gap: `${8 * textScale}px`,
            padding: `${12 * textScale}px ${18 * textScale}px`,
            borderRadius: isBase ? '999px' : '10px',
            background: bg,
            color,
            border,
            fontSize: `${14 * textScale}px`,
            fontWeight: 600,
            letterSpacing: '0.01em',
            cursor: isDisabled || isLoading ? 'not-allowed' : 'pointer',
            boxShadow: isBase ? '0 2px 6px rgba(0,0,0,0.18)' : 'none',
          }}
        >
          {isLoading && (
            <span
              style={{
                width: `${14 * textScale}px`,
                height: `${14 * textScale}px`,
                borderRadius: '50%',
                border: '2px solid currentColor',
                borderTopColor: 'transparent',
                display: 'inline-block',
              }}
            />
          )}
          <span>{label}</span>
        </button>
      );
    }

    if (componentId === 'ds_badge') {
      const normalized = storyId || 'neutral';
      const labels: Record<string, string> = {
        neutral: 'Novo',
        success: 'Aprovado',
        warning: 'Em revisao',
        error: 'Bloqueado',
      };
      const label = labels[normalized] ?? 'Novo';

      const palettes: Record<
        string,
        { bg: string; fg: string; border: string }
      > = {
        neutral: {
          bg: isDark ? '#1E293B' : '#F1F5F9',
          fg: isDark ? '#CBD5E1' : '#334155',
          border: isDark ? '#334155' : '#CBD5E1',
        },
        success: {
          bg: isDark ? '#052E16' : '#DCFCE7',
          fg: isDark ? '#4ADE80' : '#166534',
          border: isDark ? '#166534' : '#86EFAC',
        },
        warning: {
          bg: isDark ? '#451A03' : '#FEF3C7',
          fg: isDark ? '#FBBF24' : '#92400E',
          border: isDark ? '#92400E' : '#FCD34D',
        },
        error: {
          bg: isDark ? '#450A0A' : '#FEE2E2',
          fg: isDark ? '#F87171' : '#991B1B',
          border: isDark ? '#991B1B' : '#FCA5A5',
        },
      };

      const p = palettes[normalized] ?? palettes.neutral;
      return (
        <span
          style={{
            display: 'inline-flex',
            alignItems: 'center',
            padding: `${5 * textScale}px ${12 * textScale}px`,
            borderRadius: isBase ? '6px' : '999px',
            background: p.bg,
            color: p.fg,
            border: isBase ? '1px solid transparent' : `1px solid ${p.border}`,
            fontSize: `${12 * textScale}px`,
            fontWeight: 600,
            letterSpacing: '0.02em',
          }}
        >
          {label}
        </span>
      );
    }

    return (
      <div style={{ fontSize: 13, opacity: 0.75 }}>
        Componente &quot;{componentId}&quot; ({storyId || 'default'})
      </div>
    );
  };

  return (
    <div className={`demo-stage ${stageClass}`}>
      <div
        style={{
          transform: `scale(${zoom})`,
          transformOrigin: 'center center',
        }}
      >
        {renderWidget()}
      </div>
    </div>
  );
};
