import React, { useLayoutEffect, useRef } from 'react';
import {
  ALL_STORIES_ID,
  type KnobValues,
  type StageBackground,
  type StageTheme,
} from '../types/morphix';

interface StandaloneDemoRendererProps {
  role: 'base' | 'head' | 'catalog';
  componentId: string;
  storyId: string;
  stageTheme: StageTheme;
  textScale: number;
  background: StageBackground;
  zoom: number;
  knobValues: KnobValues;
  onContentSize?: (width: number, height: number) => void;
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
  knobValues,
  onContentSize,
}) => {
  const contentRef = useRef<HTMLDivElement | null>(null);
  useLayoutEffect(() => {
    const el = contentRef.current;
    if (!el || !onContentSize) return;
    onContentSize(el.offsetWidth, el.offsetHeight);
  });
  const isDark = stageTheme === 'dark';
  const isBase = role === 'base';
  const stageClass = resolveStageClass(background, stageTheme);

  const renderButton = (
    variantOrStory: string,
    overrides?: { label?: string; loading?: boolean; disabled?: boolean },
  ) => {
    const normalized = variantOrStory || 'primary';
    const isDisabled = overrides?.disabled ?? normalized === 'disabled';
    const isLoading = overrides?.loading ?? normalized === 'loading';
    const isSecondary = normalized === 'secondary';
    const isDanger = normalized === 'danger';

    const labelMap: Record<string, string> = {
      primary: 'Continue',
      secondary: 'Cancel',
      danger: 'Delete account',
      disabled: 'Unavailable',
      loading: 'Saving...',
    };
    const label = overrides?.label ?? labelMap[normalized] ?? 'Continue';

    let bg = isBase
      ? isDark
        ? '#3B82F6'
        : '#2563EB'
      : isDark
        ? '#10B981'
        : '#059669';
    let color = isBase && !isDark ? '#FFFFFF' : 'var(--demo-button-ink)';
    let border = 'none';

    if (isSecondary) {
      bg = isDark ? '#1E293B' : '#F1F5F9';
      color = isDark ? '#F1F5F9' : '#0F172A';
      border = `1px solid ${isDark ? '#334155' : '#CBD5E1'}`;
    } else if (isDanger) {
      bg = isDark ? '#EF4444' : '#DC2626';
      color = isDark ? 'var(--demo-button-ink)' : '#FFFFFF';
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
          padding: isBase
            ? `${12 * textScale}px ${18 * textScale}px`
            : `${13 * textScale}px ${24 * textScale}px`,
          borderRadius: isBase ? '10px' : '999px',
          background: bg,
          color,
          border,
          fontSize: `${14 * textScale}px`,
          fontWeight: 600,
          letterSpacing: '0.01em',
          cursor: isDisabled || isLoading ? 'not-allowed' : 'pointer',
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
  };

  const renderBadge = (toneOrStory: string, customLabel?: string) => {
    const normalized = toneOrStory || 'neutral';
    const labels: Record<string, string> = {
      neutral: 'Novo',
      success: 'Aprovado',
      warning: 'Em revisao',
      error: 'Bloqueado',
    };
    const label = customLabel ?? labels[normalized] ?? 'Novo';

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
  };

  const renderWidget = () => {
    if (storyId === ALL_STORIES_ID) {
      const stories =
        componentId === 'ds_button'
          ? [
              { id: 'primary', name: 'Primary', node: renderButton('primary') },
              {
                id: 'secondary',
                name: 'Secondary',
                node: renderButton('secondary'),
              },
              { id: 'danger', name: 'Danger', node: renderButton('danger') },
              {
                id: 'disabled',
                name: 'Disabled',
                node: renderButton('disabled'),
              },
              { id: 'loading', name: 'Loading', node: renderButton('loading') },
            ]
          : [
              { id: 'neutral', name: 'Neutral', node: renderBadge('neutral') },
              { id: 'success', name: 'Success', node: renderBadge('success') },
              { id: 'warning', name: 'Warning', node: renderBadge('warning') },
              { id: 'error', name: 'Error', node: renderBadge('error') },
            ];

      return (
        <div className="demo-gallery-grid">
          {stories.map((s) => (
            <div key={s.id} className="demo-gallery-card">
              <span className="demo-gallery-pill">{s.name}</span>
              {s.node}
            </div>
          ))}
        </div>
      );
    }

    if (componentId === 'ds_button') {
      if (storyId === 'playground') {
        const variant = String(knobValues.variant ?? 'primary');
        const label = String(knobValues.label ?? 'Continue');
        const loading = Boolean(knobValues.loading ?? false);
        const disabled = Boolean(knobValues.disabled ?? false);
        return renderButton(variant, { label, loading, disabled });
      }
      const labels: Record<string, string> = {
        primary: 'Continue',
        secondary: 'Cancel',
        danger: 'Delete account',
        disabled: 'Unavailable',
        loading: 'Saving...',
      };
      const defaultVariant =
        storyId === 'secondary' || storyId === 'danger' ? storyId : 'primary';
      return renderButton(String(knobValues.variant ?? defaultVariant), {
        label: String(knobValues.label ?? labels[storyId] ?? 'Continue'),
        loading: Boolean(knobValues.loading ?? storyId === 'loading'),
        disabled: Boolean(knobValues.disabled ?? storyId === 'disabled'),
      });
    }

    if (componentId === 'ds_badge') {
      if (storyId === 'playground') {
        const tone = String(knobValues.tone ?? 'neutral');
        const label = String(knobValues.label ?? 'Beta');
        return renderBadge(tone, label);
      }
      const labels: Record<string, string> = {
        neutral: 'Novo',
        success: 'Aprovado',
        warning: 'Em revisao',
        error: 'Bloqueado',
      };
      return renderBadge(
        String(knobValues.tone ?? storyId),
        String(knobValues.label ?? labels[storyId] ?? 'Novo'),
      );
    }

    return (
      <div style={{ fontSize: 13, opacity: 0.75 }}>
        Component &quot;{componentId}&quot; ({storyId || 'default'})
      </div>
    );
  };

  return (
    <div className={`demo-stage ${stageClass}`}>
      <div
        ref={contentRef}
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
