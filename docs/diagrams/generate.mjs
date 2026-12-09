#!/usr/bin/env node
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = dirname(fileURLToPath(import.meta.url));
const OUT_DIR = resolve(__dirname, '../assets/diagrams');

const FONT_SANS = "-apple-system, BlinkMacSystemFont, 'Segoe UI', Helvetica, Arial, sans-serif";
const FONT_MONO = "ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace";

const THEMES = {
  dark: {
    name: 'dark',
    bgCanvas: '#0B0B0D',
    bgHeader: '#101014',
    bgCard: '#111114',
    bgElevated: '#17171B',
    bgZone: '#0E0E12',
    borderSubtle: 'rgba(255,255,255,0.08)',
    borderStrong: 'rgba(255,255,255,0.14)',
    dotGrid: 'rgba(255,255,255,0.055)',
    textPrimary: '#EDEDEF',
    textSecondary: '#A1A1AA',
    textMuted: '#71717A',
    connector: '#52525B',
    connectorHighlight: '#7C83FF',
    glowTop: 'rgba(124,131,255,0.09)',
    bandIndigo: 'rgba(124,131,255,0.055)',
    bandTeal: 'rgba(45,212,191,0.045)',
    accents: {
      indigo: {
        stroke: '#7C83FF',
        soft: 'rgba(124,131,255,0.14)',
        border: 'rgba(124,131,255,0.38)',
        text: '#A5ABFF',
      },
      teal: {
        stroke: '#2DD4BF',
        soft: 'rgba(45,212,191,0.13)',
        border: 'rgba(45,212,191,0.36)',
        text: '#5EEAD4',
      },
      orange: {
        stroke: '#FB923C',
        soft: 'rgba(251,146,60,0.13)',
        border: 'rgba(251,146,60,0.36)',
        text: '#FDBA74',
      },
      pink: {
        stroke: '#F472B6',
        soft: 'rgba(244,114,182,0.13)',
        border: 'rgba(244,114,182,0.38)',
        text: '#F9A8D4',
      },
      green: {
        stroke: '#4ADE80',
        soft: 'rgba(74,222,128,0.13)',
        border: 'rgba(74,222,128,0.36)',
        text: '#86EFAC',
      },
      amber: {
        stroke: '#F59E0B',
        soft: 'rgba(245,158,11,0.14)',
        border: 'rgba(245,158,11,0.38)',
        text: '#FCD34D',
      },
    },
  },
  light: {
    name: 'light',
    bgCanvas: '#F7F7F8',
    bgHeader: '#FFFFFF',
    bgCard: '#FFFFFF',
    bgElevated: '#F1F1F4',
    bgZone: '#EFEFF3',
    borderSubtle: 'rgba(9,9,11,0.09)',
    borderStrong: 'rgba(9,9,11,0.16)',
    dotGrid: 'rgba(9,9,11,0.075)',
    textPrimary: '#18181B',
    textSecondary: '#52525B',
    textMuted: '#71717A',
    connector: '#A1A1AA',
    connectorHighlight: '#5B61F0',
    glowTop: 'rgba(91,97,240,0.06)',
    bandIndigo: 'rgba(91,97,240,0.045)',
    bandTeal: 'rgba(13,148,136,0.04)',
    accents: {
      indigo: {
        stroke: '#5B61F0',
        soft: 'rgba(91,97,240,0.10)',
        border: 'rgba(91,97,240,0.32)',
        text: '#4338CA',
      },
      teal: {
        stroke: '#0D9488',
        soft: 'rgba(13,148,136,0.10)',
        border: 'rgba(13,148,136,0.30)',
        text: '#0F766E',
      },
      orange: {
        stroke: '#EA580C',
        soft: 'rgba(234,88,12,0.10)',
        border: 'rgba(234,88,12,0.30)',
        text: '#C2410C',
      },
      pink: {
        stroke: '#BE185D',
        soft: 'rgba(219,39,119,0.10)',
        border: 'rgba(219,39,119,0.30)',
        text: '#9D174D',
      },
      green: {
        stroke: '#16A34A',
        soft: 'rgba(22,163,74,0.10)',
        border: 'rgba(22,163,74,0.30)',
        text: '#15803D',
      },
      amber: {
        stroke: '#D97706',
        soft: 'rgba(217,119,6,0.10)',
        border: 'rgba(217,119,6,0.32)',
        text: '#B45309',
      },
    },
  },
};

function esc(value) {
  return String(value)
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;');
}

function estimateTextWidth(text, fontSize, mono = false, bold = false) {
  let units = 0;
  for (const ch of text) {
    if (mono) {
      units += 0.62;
    } else if ('ijlI.,:;|!· '.includes(ch)) {
      units += 0.35;
    } else if ('mwMW@%&QOGD'.includes(ch)) {
      units += 0.82;
    } else if (ch >= 'A' && ch <= 'Z') {
      units += 0.70;
    } else {
      units += 0.58;
    }
  }
  const factor = bold ? 1.06 : 1.0;
  return Math.ceil(units * fontSize * factor);
}

function drawIcon(name, x, y, color) {
  const g = (paths) =>
    `<g transform="translate(${x}, ${y})" fill="none" stroke="${color}" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round">${paths}</g>`;
  switch (name) {
    case 'code':
      return g(
        `<polyline points="5 4 1.5 8 5 12"/><polyline points="11 4 14.5 8 11 12"/><line x1="9.5" y1="2.5" x2="6.5" y2="13.5"/>`
      );
    case 'terminal':
      return g(
        `<rect x="1.5" y="2.5" width="13" height="11" rx="2"/><polyline points="4.5 6.5 7 8.5 4.5 10.5"/><line x1="8.5" y1="10.5" x2="11.5" y2="10.5"/>`
      );
    case 'git-pr':
      return g(
        `<circle cx="4.5" cy="4" r="1.8"/><circle cx="4.5" cy="12" r="1.8"/><circle cx="11.5" cy="12" r="1.8"/><line x1="4.5" y1="5.8" x2="4.5" y2="10.2"/><path d="M8.5 4H10a1.5 1.5 0 0 1 1.5 1.5v4.7"/><polyline points="9.5 2.5 8 4 9.5 5.5"/>`
      );
    case 'ci':
      return g(
        `<polygon points="9 1.5 3.5 9 8 9 7 14.5 12.5 7 8 7 9 1.5"/>`
      );
    case 'studio':
      return g(
        `<rect x="1.5" y="2.5" width="13" height="11" rx="2"/><line x1="8" y1="2.5" x2="8" y2="13.5"/><rect x="3.8" y="5.8" width="2.2" height="4.4" rx="0.6"/><rect x="10" y="5.8" width="2.2" height="4.4" rx="0.6"/>`
      );
    case 'sliders':
      return g(
        `<line x1="2" y1="4.5" x2="14" y2="4.5"/><circle cx="5.5" cy="4.5" r="1.6" fill="${color}"/><line x1="2" y1="8" x2="14" y2="8"/><circle cx="10.5" cy="8" r="1.6" fill="${color}"/><line x1="2" y1="11.5" x2="14" y2="11.5"/><circle cx="6.5" cy="11.5" r="1.6" fill="${color}"/>`
      );
    case 'decision':
      return g(
        `<path d="M8 1.8L14.2 8 8 14.2 1.8 8Z"/><circle cx="8" cy="8" r="1.4" fill="${color}"/>`
      );
    case 'retry':
      return g(
        `<path d="M3 8a5 5 0 0 1 8.6-3.5L13.5 6.5"/><polyline points="13.5 3 13.5 6.5 10 6.5"/><path d="M13 8a5 5 0 0 1-8.6 3.5L2.5 9.5"/><polyline points="2.5 13 2.5 9.5 6 9.5"/>`
      );
    case 'check':
      return g(
        `<circle cx="8" cy="8" r="6"/><polyline points="5.3 8.2 7.2 10.1 10.9 6.2"/>`
      );
    case 'shield':
      return g(
        `<path d="M8 1.8L13.2 4v4c0 3.2-2.2 5.4-5.2 6.4-3-1-5.2-3.2-5.2-6.4V4L8 1.8Z"/><polyline points="5.6 8.2 7.3 9.9 10.6 6.4"/>`
      );
    case 'merge':
      return g(
        `<circle cx="4.5" cy="3.8" r="1.7"/><circle cx="4.5" cy="12.2" r="1.7"/><circle cx="11.5" cy="10.2" r="1.7"/><line x1="4.5" y1="5.5" x2="4.5" y2="10.5"/><path d="M4.5 5.8c0 2.5 2 3.8 5.3 4.2"/>`
      );
    case 'trash':
      return g(
        `<line x1="2.5" y1="4.2" x2="13.5" y2="4.2"/><path d="M5.8 4.2V2.6a.8.8 0 0 1 .8-.8h2.8a.8.8 0 0 1 .8.8v1.6"/><path d="M4 4.2l.7 8.8a1.2 1.2 0 0 0 1.2 1.1h4.2a1.2 1.2 0 0 0 1.2-1.1L12 4.2"/>`
      );
    case 'folder':
      return g(
        `<path d="M1.8 4.2a1.4 1.4 0 0 1 1.4-1.4h3.1l1.4 1.6h5.1a1.4 1.4 0 0 1 1.4 1.4v6.2a1.4 1.4 0 0 1-1.4 1.4H3.2a1.4 1.4 0 0 1-1.4-1.4V4.2Z"/>`
      );
    case 'config':
      return g(
        `<rect x="2.2" y="2.2" width="11.6" height="11.6" rx="2.2"/><line x1="5" y1="5.8" x2="11" y2="5.8"/><line x1="5" y1="8.3" x2="11" y2="8.3"/><line x1="5" y1="10.8" x2="8.5" y2="10.8"/>`
      );
    case 'camera':
      return g(
        `<path d="M2 5.5a1.5 1.5 0 0 1 1.5-1.5h1.8l1-1.5h3.4l1 1.5h1.8A1.5 1.5 0 0 1 14 5.5v6.5a1.5 1.5 0 0 1-1.5 1.5h-9A1.5 1.5 0 0 1 2 12V5.5Z"/><circle cx="8" cy="8.7" r="2.2"/>`
      );
    case 'corners':
      return g(
        `<path d="M2.2 5.5V3.4a1.2 1.2 0 0 1 1.2-1.2h2.1"/><path d="M10.5 2.2h2.1a1.2 1.2 0 0 1 1.2 1.2v2.1"/><path d="M13.8 10.5v2.1a1.2 1.2 0 0 1-1.2 1.2h-2.1"/><path d="M5.5 13.8H3.4a1.2 1.2 0 0 1-1.2-1.2v-2.1"/><rect x="5.5" y="5.5" width="5" height="5" rx="1"/>`
      );
    case 'crop':
      return g(
        `<path d="M4.5 1.8v9.7h9.7"/><path d="M1.8 4.5h9.7v9.7"/>`
      );
    case 'grid':
      return g(
        `<rect x="2" y="2" width="5" height="5" rx="1"/><rect x="9" y="2" width="5" height="5" rx="1"/><rect x="2" y="9" width="5" height="5" rx="1"/><rect x="9" y="9" width="5" height="5" rx="1"/>`
      );
    case 'chart':
      return g(
        `<line x1="2.2" y1="13.5" x2="13.8" y2="13.5"/><rect x="3.2" y="8.2" width="2.4" height="5.3" rx="0.6"/><rect x="6.8" y="4.5" width="2.4" height="9" rx="0.6"/><rect x="10.4" y="6.3" width="2.4" height="7.2" rx="0.6"/>`
      );
    case 'file':
      return g(
        `<path d="M3.5 2h6l3 3v9a1 1 0 0 1-1 1h-8a1 1 0 0 1-1-1V3a1 1 0 0 1 1-1Z"/><polyline points="9.5 2 9.5 5 12.5 5"/><line x1="5.2" y1="8.2" x2="10.8" y2="8.2"/><line x1="5.2" y1="11" x2="9.2" y2="11"/>`
      );
    case 'publish':
      return g(
        `<path d="M8 10.5V2.5"/><polyline points="4.8 5.7 8 2.5 11.2 5.7"/><path d="M2.5 10.5v1.8a1.2 1.2 0 0 0 1.2 1.2h8.6a1.2 1.2 0 0 0 1.2-1.2v-1.8"/>`
      );
    case 'comment':
      return g(
        `<path d="M2.2 3.2a1.4 1.4 0 0 1 1.4-1.4h8.8a1.4 1.4 0 0 1 1.4 1.4v6.6a1.4 1.4 0 0 1-1.4 1.4H6.5L3 13.8v-2.6h-.8V3.2Z"/>`
      );
    case 'clock':
      return g(
        `<circle cx="8" cy="8" r="6"/><polyline points="8 4.6 8 8.2 10.4 9.6"/>`
      );
    default:
      return g(`<circle cx="8" cy="8" r="5"/>`);
  }
}

function renderLegend(legend, width, theme) {
  let cursorX = width - 20;
  const parts = [];
  for (let i = legend.length - 1; i >= 0; i--) {
    const item = legend[i];
    const acc = theme.accents[item.accent];
    const textW = estimateTextWidth(item.label, 11, false, false);
    const pillW = textW + 36;
    const px = cursorX - pillW;
    parts.push(`
      <g>
        <rect x="${px}" y="12" width="${pillW}" height="24" rx="12" fill="${theme.bgElevated}" stroke="${theme.borderSubtle}" stroke-width="1"/>
        <circle cx="${px + 13}" cy="24" r="3.5" fill="${acc.stroke}"/>
        <text x="${px + 22}" y="27.5" fill="${theme.textSecondary}" font-family="${FONT_SANS}" font-size="11" font-weight="500">${esc(item.label)}</text>
      </g>
    `);
    cursorX = px - 8;
  }
  return parts.join('');
}

function canvasShell({ idPrefix, width, height, theme, eyebrow, legend = [], body }) {
  const accentKeys = Object.keys(theme.accents);
  const markers = [
    `<marker id="${idPrefix}-arr-default" viewBox="0 0 10 10" refX="8.5" refY="5" markerWidth="6.5" markerHeight="6.5" orient="auto-start-reverse">
      <path d="M 1.5 1.5 L 8.5 5 L 1.5 8.5 z" fill="${theme.connector}"/>
    </marker>`,
    ...accentKeys.map((k) => {
      const color = theme.accents[k].stroke;
      return `<marker id="${idPrefix}-arr-${k}" viewBox="0 0 10 10" refX="8.5" refY="5" markerWidth="6.5" markerHeight="6.5" orient="auto-start-reverse">
        <path d="M 1.5 1.5 L 8.5 5 L 1.5 8.5 z" fill="${color}"/>
      </marker>`;
    }),
  ].join('\n    ');

  const cardFilter =
    theme.name === 'light'
      ? `<filter id="${idPrefix}-card-shadow" x="-6%" y="-6%" width="112%" height="120%">
      <feDropShadow dx="0" dy="1" stdDeviation="2.5" flood-color="#0F172A" flood-opacity="0.06"/>
    </filter>`
      : `<filter id="${idPrefix}-card-shadow" x="-6%" y="-6%" width="112%" height="120%">
      <feDropShadow dx="0" dy="2" stdDeviation="3.5" flood-color="#000000" flood-opacity="0.32"/>
    </filter>`;

  const eyebrowW = estimateTextWidth(eyebrow, 11, true, true) + eyebrow.length * 0.6;
  const liveDotX = 48 + eyebrowW + 14;

  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${width} ${height}" width="${width}" height="${height}" role="img" aria-label="${esc(eyebrow)}">
  <style>
    @keyframes flowDash {
      from { stroke-dashoffset: 32; }
      to { stroke-dashoffset: 0; }
    }
    @keyframes pulseDot {
      0%, 100% { opacity: 0.42; }
      50% { opacity: 1; }
    }
    @keyframes cardWave {
      0%, 100% { opacity: 0; }
      8%, 20% { opacity: 0.95; }
      32% { opacity: 0; }
    }
    .dash-flow {
      animation: flowDash 1.5s linear infinite;
    }
    .dash-flow-slow {
      animation: flowDash 2.2s linear infinite;
    }
    .live-dot {
      animation: pulseDot 2.4s ease-in-out infinite;
    }
    .step-glow {
      opacity: 0;
      animation: cardWave 9s ease-in-out infinite;
    }
    @media (prefers-reduced-motion: reduce) {
      *, *::before, *::after {
        animation: none !important;
      }
      .motion-pulse {
        display: none !important;
      }
      .step-glow {
        opacity: 0 !important;
      }
      .live-dot {
        opacity: 0.85 !important;
      }
    }
  </style>

  <defs>
    <clipPath id="${idPrefix}-clip">
      <rect x="0.5" y="0.5" width="${width - 1}" height="${height - 1}" rx="16"/>
    </clipPath>
    <pattern id="${idPrefix}-dots" width="18" height="18" patternUnits="userSpaceOnUse">
      <circle cx="9" cy="9" r="1" fill="${theme.dotGrid}"/>
    </pattern>
    <radialGradient id="${idPrefix}-glow" cx="50%" cy="0%" r="75%">
      <stop offset="0%" stop-color="${theme.glowTop}"/>
      <stop offset="100%" stop-color="${theme.bgCanvas}" stop-opacity="0"/>
    </radialGradient>
    ${cardFilter}
    ${markers}
  </defs>

  <g clip-path="url(#${idPrefix}-clip)">
    <rect width="${width}" height="${height}" fill="${theme.bgCanvas}"/>
    <rect width="${width}" height="${height}" fill="url(#${idPrefix}-dots)"/>
    <rect width="${width}" height="240" fill="url(#${idPrefix}-glow)"/>

    <!-- Header bar -->
    <rect x="0" y="0" width="${width}" height="48" fill="${theme.bgHeader}"/>
    <line x1="0" y1="48" x2="${width}" y2="48" stroke="${theme.borderSubtle}" stroke-width="1"/>
    <!-- Morphix mini mark -->
    <g transform="translate(20, 15)">
      <rect width="18" height="18" rx="5" fill="${theme.accents.indigo.stroke}"/>
      <rect width="9" height="18" rx="5" fill="${theme.name === 'dark' ? '#5B61F0' : '#4338CA'}" opacity="0.45"/>
      <line x1="9" y1="3" x2="9" y2="15" stroke="#FFFFFF" stroke-opacity="0.55" stroke-width="1"/>
      <path d="M5 12.8V5.6l4 4.4 4-4.4v7.2" fill="none" stroke="#FFFFFF" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/>
    </g>
    <text x="48" y="28" fill="${theme.textSecondary}" font-family="${FONT_MONO}" font-size="11" font-weight="600" letter-spacing="0.6">${esc(eyebrow)}</text>
    <circle cx="${liveDotX}" cy="24" r="3.4" fill="${theme.accents.green.stroke}" class="live-dot"/>
    ${renderLegend(legend, width, theme)}

    ${body}
  </g>

  <rect x="0.5" y="0.5" width="${width - 1}" height="${height - 1}" rx="16" fill="none" stroke="${theme.borderStrong}" stroke-width="1"/>
</svg>
`;
}

function drawSwimlane({ x, y, w, h, label, accent, theme, dashed = false }) {
  const acc = theme.accents[accent];
  const dashAttr = dashed ? ' stroke-dasharray="5 4"' : '';
  const cx = x + w / 2;
  const lw = estimateTextWidth(label, 10.2, true, true) + 26;

  return `
  <g>
    <rect x="${x}" y="${y}" width="${w}" height="${h}" rx="13" fill="${theme.bgZone}" stroke="${acc.border}" stroke-width="1"${dashAttr}/>
    <rect x="${cx - lw / 2}" y="${y - 11}" width="${lw}" height="22" rx="11" fill="${theme.bgCanvas}"/>
    <rect x="${cx - lw / 2}" y="${y - 11}" width="${lw}" height="22" rx="11" fill="${acc.soft}" stroke="${acc.border}" stroke-width="1"/>
    <text x="${cx}" y="${y + 3.5}" text-anchor="middle" fill="${acc.text}" font-family="${FONT_MONO}" font-size="10.2" font-weight="700">${esc(label)}</text>
  </g>`;
}

function drawChip({ x, y, text, theme, accent, mono = true }) {
  const acc = accent ? theme.accents[accent] : null;
  const fontSize = 10;
  const textW = estimateTextWidth(text, fontSize, mono, false);
  const w = textW + 18;
  const h = 20;
  const fill = acc ? acc.soft : theme.bgElevated;
  const stroke = acc ? acc.border : theme.borderSubtle;
  const color = acc ? acc.text : theme.textSecondary;
  const svg = `
    <g>
      <rect x="${x}" y="${y}" width="${w}" height="${h}" rx="5.5" fill="${fill}" stroke="${stroke}" stroke-width="1"/>
      <text x="${x + w / 2}" y="${y + 13.5}" text-anchor="middle" fill="${color}" font-family="${mono ? FONT_MONO : FONT_SANS}" font-size="${fontSize}" font-weight="500">${esc(text)}</text>
    </g>`;
  return { svg, width: w };
}

function drawStepGlow({ x, y, w, h, rx = 11, accent, theme, delaySec, durSec }) {
  const acc = theme.accents[accent];
  return `
  <g class="step-glow" style="animation-duration:${durSec}s;animation-delay:${delaySec}s">
    <rect x="${x}" y="${y}" width="${w}" height="${h}" rx="${rx}" fill="none" stroke="${acc.stroke}" stroke-width="1.8"/>
  </g>`;
}

function drawCard({
  idPrefix,
  x,
  y,
  w,
  h,
  theme,
  accent,
  step,
  icon,
  title,
  lines = [],
  chips = [],
  highlighted = false,
  dashed = false,
  waveDelay = null,
  waveDur = 9,
}) {
  const acc = theme.accents[accent];
  const borderStroke = highlighted ? acc.stroke : acc.border;
  const borderWidth = highlighted ? 1.5 : 1;
  const dashAttr = dashed ? ' stroke-dasharray="4 3"' : '';
  const padX = 14;

  const baseCard = `<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="11" fill="${theme.bgCard}" filter="url(#${idPrefix}-card-shadow)"/>`;
  const highlightTint = highlighted
    ? `<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="11" fill="${acc.soft}" opacity="${theme.name === 'dark' ? '0.28' : '0.35'}"/>`
    : '';
  const borderRect = `<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="11" fill="none" stroke="${borderStroke}" stroke-width="${borderWidth}"${dashAttr}/>`;
  const topAccent = `<rect x="${x + 14}" y="${y}" width="${highlighted ? 40 : 32}" height="2.5" rx="1.25" fill="${acc.stroke}" opacity="0.95"/>`;

  const iconBox = icon
    ? `<rect x="${x + padX}" y="${y + 12}" width="24" height="24" rx="6.5" fill="${acc.soft}" stroke="${acc.border}" stroke-width="1"/>
       ${drawIcon(icon, x + padX + 4, y + 16, acc.stroke)}`
    : '';

  const stepBadge = step
    ? (() => {
        const bw = 28;
        const bx = x + w - padX - bw;
        const by = y + 14;
        return `<rect x="${bx}" y="${by}" width="${bw}" height="20" rx="6" fill="${acc.soft}" stroke="${acc.border}" stroke-width="1"/>
          <text x="${bx + bw / 2}" y="${by + 13.5}" text-anchor="middle" fill="${acc.text}" font-family="${FONT_MONO}" font-size="10.5" font-weight="700">${esc(step)}</text>`;
      })()
    : '';

  const titleY = y + 50;
  const lineStartY = y + 66;
  const lineGap = 14;

  const linesSvg = lines
    .map(
      (line, idx) =>
        `<text x="${x + padX}" y="${lineStartY + idx * lineGap}" fill="${theme.textSecondary}" font-family="${FONT_SANS}" font-size="11.1">${esc(line)}</text>`
    )
    .join('\n    ');

  let chipsSvg = '';
  if (chips.length > 0) {
    let cx = x + padX;
    const cy = y + h - 29;
    const built = [];
    for (const chip of chips) {
      const spec = typeof chip === 'string' ? { text: chip } : chip;
      const res = drawChip({
        x: cx,
        y: cy,
        text: spec.text,
        theme,
        accent: spec.accent,
        mono: spec.mono ?? true,
      });
      built.push(res.svg);
      cx += res.width + 6;
    }
    chipsSvg = built.join('');
  }

  const glow =
    waveDelay !== null
      ? drawStepGlow({ x, y, w, h, rx: 11, accent, theme, delaySec: waveDelay, durSec: waveDur })
      : '';

  return `
  <g>
    ${baseCard}
    ${highlightTint}
    ${borderRect}
    ${topAccent}
    ${iconBox}
    ${stepBadge}
    <text x="${x + padX}" y="${titleY}" fill="${theme.textPrimary}" font-family="${FONT_SANS}" font-size="12.6" font-weight="700">${esc(title)}</text>
    ${linesSvg}
    ${chipsSvg}
    ${glow}
  </g>`;
}

function drawCompactCard({ idPrefix, x, y, w, h, theme, accent, icon, title, subtitle, monoSub = false }) {
  const acc = theme.accents[accent];
  const padX = 14;
  return `
  <g>
    <rect x="${x}" y="${y}" width="${w}" height="${h}" rx="10" fill="${theme.bgCard}" stroke="${acc.border}" stroke-width="1" filter="url(#${idPrefix}-card-shadow)"/>
    <rect x="${x + padX}" y="${y + Math.round((h - 28) / 2)}" width="28" height="28" rx="7" fill="${acc.soft}" stroke="${acc.border}" stroke-width="1"/>
    ${drawIcon(icon, x + padX + 6, y + Math.round((h - 28) / 2) + 6, acc.stroke)}
    <text x="${x + padX + 38}" y="${y + 23.5}" fill="${theme.textPrimary}" font-family="${FONT_SANS}" font-size="12.4" font-weight="700">${esc(title)}</text>
    <text x="${x + padX + 38}" y="${y + 40.5}" fill="${theme.textSecondary}" font-family="${monoSub ? FONT_MONO : FONT_SANS}" font-size="${monoSub ? 10.7 : 11.1}">${esc(subtitle)}</text>
  </g>`;
}

function roundedOrthogonalPath(points, radius = 10) {
  if (points.length < 2) return '';
  if (points.length === 2) {
    return `M ${points[0][0]} ${points[0][1]} L ${points[1][0]} ${points[1][1]}`;
  }
  const segs = [`M ${points[0][0]} ${points[0][1]}`];
  for (let i = 1; i < points.length - 1; i++) {
    const [x0, y0] = points[i - 1];
    const [x1, y1] = points[i];
    const [x2, y2] = points[i + 1];
    const dx1 = x1 - x0;
    const dy1 = y1 - y0;
    const dx2 = x2 - x1;
    const dy2 = y2 - y1;
    const len1 = Math.hypot(dx1, dy1);
    const len2 = Math.hypot(dx2, dy2);
    const r = Math.min(radius, len1 / 2, len2 / 2);
    const ux1 = dx1 / len1;
    const uy1 = dy1 / len1;
    const ux2 = dx2 / len2;
    const uy2 = dy2 / len2;
    const p1x = x1 - ux1 * r;
    const p1y = y1 - uy1 * r;
    const p2x = x1 + ux2 * r;
    const p2y = y1 + uy2 * r;
    segs.push(`L ${p1x.toFixed(1)} ${p1y.toFixed(1)}`);
    segs.push(`Q ${x1} ${y1} ${p2x.toFixed(1)} ${p2y.toFixed(1)}`);
  }
  const last = points[points.length - 1];
  segs.push(`L ${last[0]} ${last[1]}`);
  return segs.join(' ');
}

function drawConnector({
  idPrefix,
  points,
  theme,
  accent = null,
  dashed = false,
  arrow = true,
  width = 1.6,
  radius = 10,
  flowAnim = false,
}) {
  const color = accent ? theme.accents[accent].stroke : theme.connector;
  const marker = arrow ? ` marker-end="url(#${idPrefix}-arr-${accent ?? 'default'})"` : '';
  const d = roundedOrthogonalPath(points, radius);

  if (dashed) {
    const cls = flowAnim ? ' class="dash-flow"' : '';
    return `<path d="${d}" fill="none" stroke="${color}" stroke-width="${width}" stroke-dasharray="5 4" stroke-linecap="round" stroke-linejoin="round"${cls}${marker}/>`;
  }

  const base = `<path d="${d}" fill="none" stroke="${color}" stroke-width="${width}" stroke-linecap="round" stroke-linejoin="round"${marker}/>`;
  if (!flowAnim) return base;

  const streamColor = accent ? theme.accents[accent].text : theme.connectorHighlight;
  const overlay = `<path d="${d}" fill="none" stroke="${streamColor}" stroke-width="${width}" stroke-dasharray="6 10" stroke-linecap="round" opacity="0.6" class="dash-flow-slow"/>`;
  return `${base}\n${overlay}`;
}

function drawSignalPulse({ points, radius = 10, color, durSec = 2.4, beginSec = 0 }) {
  const d = roundedOrthogonalPath(points, radius);
  return `
  <g class="motion-pulse" opacity="0">
    <circle r="5.5" fill="${color}" opacity="0.26"/>
    <circle r="2.6" fill="${color}"/>
    <animateMotion path="${d}" dur="${durSec}s" begin="${beginSec}s" repeatCount="indefinite"/>
    <animate attributeName="opacity" values="0;1;1;0" keyTimes="0;0.12;0.88;1" dur="${durSec}s" begin="${beginSec}s" repeatCount="indefinite"/>
  </g>`;
}

function drawEdgePill({ cx, cy, text, theme, accent = null, mono = false, bgOverride = null }) {
  const acc = accent ? theme.accents[accent] : null;
  const fontSize = mono ? 10 : 10.5;
  const tw = estimateTextWidth(text, fontSize, mono, true);
  const w = tw + 18;
  const h = 21;
  const x = cx - w / 2;
  const y = cy - h / 2;
  const fill = bgOverride ?? theme.bgCard;
  const stroke = acc ? acc.border : theme.borderStrong;
  const color = acc ? acc.text : theme.textPrimary;
  return `
  <g>
    <rect x="${x}" y="${y}" width="${w}" height="${h}" rx="10.5" fill="${fill}" stroke="${stroke}" stroke-width="1"/>
    <text x="${cx}" y="${cy + 3.6}" text-anchor="middle" fill="${color}" font-family="${mono ? FONT_MONO : FONT_SANS}" font-size="${fontSize}" font-weight="600">${esc(text)}</text>
  </g>`;
}

// ============================================================================
// 1. PRODUCT FLOW (960 x 634)
// ============================================================================
function buildProductFlow(theme) {
  const idPrefix = `pf-${theme.name}`;
  const width = 960;
  const height = 634;

  const lane1 = { x: 20, y: 74, w: 920, h: 152 };
  const lane2 = { x: 20, y: 268, w: 920, h: 152 };
  const lane3 = { x: 20, y: 462, w: 920, h: 148 };

  const row1Y = 94;
  const rowH = 120;
  const row2Y = 288;
  const row2H = 120;
  const row3Y = 482;
  const row3H = 116;

  const swimlanes = [
    drawSwimlane({
      ...lane1,
      label: 'FASE 1 · DESENVOLVIMENTO & PR (LOCAL → CI)',
      accent: 'teal',
      theme,
    }),
    drawSwimlane({
      ...lane2,
      label: 'FASE 2 · REVISÃO VISUAL NO STUDIO',
      accent: 'indigo',
      theme,
    }),
    drawSwimlane({
      ...lane3,
      label: 'FASE 3 · APROVAÇÃO, MERGE & LIMPEZA',
      accent: 'green',
      theme,
    }),
  ].join('\n');

  const waveDur = 10;
  const cards = [
    // Row 1 (w=206, gap=21 -> 36, 263, 490, 717)
    drawCard({
      idPrefix,
      x: 36,
      y: row1Y,
      w: 206,
      h: rowH,
      theme,
      accent: 'teal',
      step: '01',
      icon: 'code',
      title: 'Edita widget ou token',
      lines: ['Altera componente no', 'Design System'],
      chips: [{ text: 'lib/widgets/' }],
      waveDelay: 0.0,
      waveDur,
    }),
    drawCard({
      idPrefix,
      x: 263,
      y: row1Y,
      w: 206,
      h: rowH,
      theme,
      accent: 'teal',
      step: '02',
      icon: 'terminal',
      title: 'Valida localmente',
      lines: ['Catálogo local e checagem', 'da configuração'],
      chips: [{ text: 'morphix serve · doctor' }],
      waveDelay: 0.9,
      waveDur,
    }),
    drawCard({
      idPrefix,
      x: 490,
      y: row1Y,
      w: 206,
      h: rowH,
      theme,
      accent: 'orange',
      step: '03',
      icon: 'git-pr',
      title: 'Abre Pull Request',
      lines: ['GitHub, Azure DevOps', 'ou GitLab CI'],
      chips: [{ text: 'Base × Head', accent: 'orange' }],
      waveDelay: 1.8,
      waveDur,
    }),
    drawCard({
      idPrefix,
      x: 717,
      y: row1Y,
      w: 206,
      h: rowH,
      theme,
      accent: 'indigo',
      step: '04',
      icon: 'ci',
      title: 'Pipeline CI',
      lines: ['Flutter Web, Diff Light+Dark,', 'comentário e Check Run'],
      chips: [{ text: 'dart run morphix ci', accent: 'indigo' }],
      waveDelay: 2.7,
      waveDur,
    }),

    // Row 2
    drawCard({
      idPrefix,
      x: 36,
      y: row2Y,
      w: 222,
      h: row2H,
      theme,
      accent: 'indigo',
      step: '05',
      icon: 'studio',
      title: 'Abre o Morphix Studio',
      lines: ['Acessa pelo link publicado', 'no comentário da PR'],
      chips: [{ text: '?compare=1', accent: 'indigo' }],
      waveDelay: 3.6,
      waveDur,
    }),
    drawCard({
      idPrefix,
      x: 282,
      y: row2Y,
      w: 254,
      h: row2H,
      theme,
      accent: 'pink',
      step: '06',
      icon: 'sliders',
      title: 'Inspeciona mudanças',
      lines: ['Pendentes, modos 1–6, Knobs,', 'Light/Dark e spec do Figma'],
      chips: [{ text: 'Side by side · Swipe · Diff', accent: 'pink' }],
      waveDelay: 4.5,
      waveDur,
    }),
    drawCard({
      idPrefix,
      x: 560,
      y: row2Y,
      w: 166,
      h: row2H,
      theme,
      accent: 'amber',
      icon: 'decision',
      title: 'Visual aprovado?',
      lines: ['Revisão de Design', 'e Engenharia'],
      chips: [{ text: 'gate visual', accent: 'amber' }],
      highlighted: true,
      waveDelay: 5.4,
      waveDur,
    }),
    drawCard({
      idPrefix,
      x: 786,
      y: row2Y,
      w: 138,
      h: row2H,
      theme,
      accent: 'orange',
      icon: 'retry',
      title: 'Ajuste na PR',
      lines: ['Solicita revisão', 'e novo commit'],
      chips: [{ text: 're-executa CI', accent: 'orange' }],
      dashed: true,
    }),

    // Row 3
    drawCard({
      idPrefix,
      x: 36,
      y: row3Y,
      w: 206,
      h: row3H,
      theme,
      accent: 'green',
      step: '07',
      icon: 'check',
      title: 'Aprova o gate',
      lines: ['Comenta na PR ou aplica', 'label de aprovação'],
      chips: [{ text: '/morphix approve', accent: 'green' }],
      waveDelay: 6.3,
      waveDur,
    }),
    drawCard({
      idPrefix,
      x: 263,
      y: row3Y,
      w: 206,
      h: row3H,
      theme,
      accent: 'green',
      step: '08',
      icon: 'shield',
      title: 'Check Run aprovado',
      lines: ['Morphix Visual Review', 'passa para concluído'],
      chips: [{ text: 'status: success', accent: 'green' }],
      waveDelay: 7.2,
      waveDur,
    }),
    drawCard({
      idPrefix,
      x: 490,
      y: row3Y,
      w: 206,
      h: row3H,
      theme,
      accent: 'indigo',
      step: '09',
      icon: 'merge',
      title: 'Merge da PR',
      lines: ['Mudanças entram na', 'branch principal'],
      chips: [{ text: 'main', accent: 'indigo' }],
      waveDelay: 8.1,
      waveDur,
    }),
    drawCard({
      idPrefix,
      x: 717,
      y: row3Y,
      w: 206,
      h: row3H,
      theme,
      accent: 'teal',
      step: '10',
      icon: 'trash',
      title: 'Limpeza automática',
      lines: ['Remove preview da branch', '(PR fechada ou agendada)'],
      chips: [{ text: 'morphix ci prune', accent: 'teal' }],
      waveDelay: 9.0,
      waveDur,
    }),
  ].join('\n');

  const row1MidY = row1Y + rowH / 2;
  const row2MidY = row2Y + row2H / 2;
  const row3MidY = row3Y + row3H / 2;

  const bus12 = [
    [768, row1Y + rowH],
    [768, 246],
    [147, 246],
    [147, row2Y - 3],
  ];
  const bus23 = [
    [643, row2Y + row2H],
    [643, 440],
    [139, 440],
    [139, row3Y - 3],
  ];
  const loopBack = [
    [855, row2Y],
    [855, row1Y + rowH + 3],
  ];

  const connectors = [
    // Row 1 arrows
    drawConnector({ idPrefix, points: [[242, row1MidY], [260, row1MidY]], theme }),
    drawConnector({ idPrefix, points: [[469, row1MidY], [487, row1MidY]], theme }),
    drawConnector({ idPrefix, points: [[696, row1MidY], [714, row1MidY]], theme }),

    // Bus 1 -> 2 (x=768 -> 147, zero crossings)
    drawConnector({ idPrefix, points: bus12, theme, accent: 'indigo', flowAnim: true }),

    // Row 2 arrows
    drawConnector({ idPrefix, points: [[258, row2MidY], [279, row2MidY]], theme }),
    drawConnector({ idPrefix, points: [[536, row2MidY], [557, row2MidY]], theme }),

    // Decision -> Adjust (Não)
    drawConnector({
      idPrefix,
      points: [[726, row2MidY + 8], [783, row2MidY + 8]],
      theme,
      accent: 'orange',
    }),

    // Animated dashed loop Adjust -> 04 Pipeline CI (straight UP at x=855)
    drawConnector({
      idPrefix,
      points: loopBack,
      theme,
      accent: 'orange',
      dashed: true,
      flowAnim: true,
    }),

    // Bus 2 -> 3
    drawConnector({ idPrefix, points: bus23, theme, accent: 'green', flowAnim: true }),

    // Row 3 arrows
    drawConnector({ idPrefix, points: [[242, row3MidY], [260, row3MidY]], theme, accent: 'green' }),
    drawConnector({ idPrefix, points: [[469, row3MidY], [487, row3MidY]], theme }),
    drawConnector({ idPrefix, points: [[696, row3MidY], [714, row3MidY]], theme }),
  ].join('\n');

  const edgePills = [
    drawEdgePill({
      cx: 755,
      cy: row2MidY - 15,
      text: 'Não',
      theme,
      accent: 'orange',
    }),
    drawEdgePill({
      cx: 391,
      cy: 440,
      text: 'Sim · aprovar gate',
      theme,
      accent: 'green',
    }),
  ].join('\n');

  const pulses = [
    drawSignalPulse({ points: bus12, color: theme.accents.indigo.stroke, durSec: 2.8, beginSec: 0.2 }),
    drawSignalPulse({ points: loopBack, color: theme.accents.orange.stroke, durSec: 2.2, beginSec: 1.4 }),
    drawSignalPulse({ points: bus23, color: theme.accents.green.stroke, durSec: 2.8, beginSec: 2.6 }),
  ].join('\n');

  return canvasShell({
    idPrefix,
    width,
    height,
    theme,
    eyebrow: 'FLUXO DO PRODUTO · DO CÓDIGO AO MERGE',
    legend: [
      { label: 'Dev / Local', accent: 'teal' },
      { label: 'PR / Pipeline', accent: 'indigo' },
      { label: 'Diff / Ajuste', accent: 'pink' },
      { label: 'Gate aprovado', accent: 'green' },
    ],
    body: `${swimlanes}\n${connectors}\n${pulses}\n${edgePills}\n${cards}`,
  });
}

// ============================================================================
// 2. CI PIPELINE & ARCHITECTURE (980 x 632)
// ============================================================================
function buildCiPipeline(theme) {
  const idPrefix = `ci-${theme.name}`;
  const width = 980;
  const height = 632;

  const z1 = { x: 24, y: 74, w: 932, h: 94 };
  const z2 = { x: 24, y: 208, w: 932, h: 170 };
  const z3 = { x: 24, y: 426, w: 932, h: 184 };

  const lanes = [
    drawSwimlane({
      ...z1,
      label: '1 · REPOSITÓRIO FLUTTER DO TIME',
      accent: 'teal',
      theme,
    }),
    drawSwimlane({
      ...z2,
      label: '2 · DART RUN MORPHIX CI · NA CI DO TIME',
      accent: 'indigo',
      theme,
    }),
    drawSwimlane({
      ...z3,
      label: '3 · EVENTOS SEM REBUILD',
      accent: 'amber',
      theme,
      dashed: true,
    }),
  ].join('\n');

  // Sub-lane containers inside Zone 3 (labels aligned right over second cards, clear of drop arrows)
  const subLanes = `
    <rect x="40" y="458" width="440" height="138" rx="11" fill="${theme.bgCanvas}" stroke="${theme.accents.amber.border}" stroke-width="1" stroke-opacity="0.7"/>
    <text x="466" y="478" text-anchor="end" fill="${theme.accents.amber.text}" font-family="${FONT_MONO}" font-size="9.5" font-weight="700" letter-spacing="0.4">GATE DE APROVAÇÃO</text>
    <rect x="500" y="458" width="440" height="138" rx="11" fill="${theme.bgCanvas}" stroke="${theme.accents.teal.border}" stroke-width="1" stroke-opacity="0.7"/>
    <text x="926" y="478" text-anchor="end" fill="${theme.accents.teal.text}" font-family="${FONT_MONO}" font-size="9.5" font-weight="700" letter-spacing="0.4">LIMPEZA DE PREVIEW</text>
  `;

  // Zone 1 cards
  const z1Cards = [
    drawCompactCard({
      idPrefix,
      x: 42,
      y: 100,
      w: 438,
      h: 56,
      theme,
      accent: 'teal',
      icon: 'code',
      title: 'Widgets anotados',
      subtitle: '@Morphix, @Story e @MorphixTheme',
      monoSub: true,
    }),
    drawCompactCard({
      idPrefix,
      x: 500,
      y: 100,
      w: 438,
      h: 56,
      theme,
      accent: 'indigo',
      icon: 'config',
      title: 'Configuração e workflow da CI',
      subtitle: 'morphix.yaml + Action, Azure Pipelines ou GitLab CI',
      monoSub: false,
    }),
  ].join('\n');

  // Zone 2 cards (5 x 166w, gap 16.5px -> 42, 224.5, 407, 589.5, 772)
  const z2Y = 240;
  const z2H = 124;
  const z2W = 166;
  const z2Gap = 16.5;
  const z2Xs = [0, 1, 2, 3, 4].map((i) => Math.round((42 + i * (z2W + z2Gap)) * 10) / 10);
  const waveDur = 8;

  const z2Cards = [
    drawCard({
      idPrefix,
      x: z2Xs[0],
      y: z2Y,
      w: z2W,
      h: z2H,
      theme,
      accent: 'indigo',
      step: '01',
      icon: 'folder',
      title: 'Gera catálogo',
      lines: ['App oculto gerado', 'das anotações'],
      chips: [{ text: '.dart_tool/morphix', accent: 'indigo' }],
      waveDelay: 0.0,
      waveDur,
    }),
    drawCard({
      idPrefix,
      x: z2Xs[1],
      y: z2Y,
      w: z2W,
      h: z2H,
      theme,
      accent: 'teal',
      step: '02',
      icon: 'studio',
      title: 'Build Flutter Web',
      lines: ['Compila Head e usa', 'ou compila a Base'],
      chips: [{ text: 'Base × Head', accent: 'teal' }],
      waveDelay: 1.2,
      waveDur,
    }),
    drawCard({
      idPrefix,
      x: z2Xs[2],
      y: z2Y,
      w: z2W,
      h: z2H,
      theme,
      accent: 'pink',
      step: '03',
      icon: 'camera',
      title: 'Visual Diff',
      lines: ['Captura e pixelmatch', 'em múltiplos temas'],
      chips: [{ text: 'Light + Dark', accent: 'pink' }],
      waveDelay: 2.4,
      waveDur,
    }),
    drawCard({
      idPrefix,
      x: z2Xs[3],
      y: z2Y,
      w: z2W,
      h: z2H,
      theme,
      accent: 'indigo',
      step: '04',
      icon: 'publish',
      title: 'Publica preview',
      lines: ['Studio, branch/ e', 'branches.json'],
      chips: [{ text: 'gh-pages · bucket', accent: 'indigo' }],
      waveDelay: 3.6,
      waveDur,
    }),
    drawCard({
      idPrefix,
      x: z2Xs[4],
      y: z2Y,
      w: z2W,
      h: z2H,
      theme,
      accent: 'green',
      step: '05',
      icon: 'comment',
      title: 'Feedback na PR',
      lines: ['Comentário visual e', 'status de revisão'],
      chips: [{ text: 'Visual Review', accent: 'green' }],
      waveDelay: 4.8,
      waveDur,
    }),
  ].join('\n');

  // Zone 3 cards inside left/right sub-lanes
  const z3Y = 492;
  const z3H = 92;
  const z3Cards = [
    drawCard({
      idPrefix,
      x: 52,
      y: z3Y,
      w: 200,
      h: z3H,
      theme,
      accent: 'amber',
      icon: 'check',
      title: 'Aprovação / Reset',
      lines: ['label morphix-approved', 'ou /morphix approve | reset'],
    }),
    drawCard({
      idPrefix,
      x: 274,
      y: z3Y,
      w: 194,
      h: z3H,
      theme,
      accent: 'green',
      icon: 'shield',
      title: 'Reavalia status',
      lines: ['Atualiza Check Run pelo', 'estado salvo na PR'],
    }),
    drawCard({
      idPrefix,
      x: 512,
      y: z3Y,
      w: 200,
      h: z3H,
      theme,
      accent: 'orange',
      icon: 'clock',
      title: 'PR fechada / Cron',
      lines: ['Evento closed na PR ou', 'pipeline agendado'],
    }),
    drawCard({
      idPrefix,
      x: 734,
      y: z3Y,
      w: 194,
      h: z3H,
      theme,
      accent: 'teal',
      icon: 'trash',
      title: 'Remove preview',
      lines: ['Apaga arquivos antigos', 'da branch publicada'],
    }),
  ].join('\n');

  const card1CenterX = z2Xs[0] + z2W / 2; // 125
  const card5CenterX = z2Xs[4] + z2W / 2; // 855
  const z2MidY = z2Y + z2H / 2;
  const z3MidY = z3Y + z3H / 2;

  const repoFeedLeft = [
    [card1CenterX, 156],
    [card1CenterX, 186],
  ];
  const repoFeedRight = [
    [719, 156],
    [719, 186],
    [card1CenterX, 186],
  ];
  const gateDrop = [
    [card5CenterX, z2Y + z2H],
    [card5CenterX, 401],
    [152, 401],
    [152, z3Y - 3],
  ];
  const pruneDrop = [
    [612, 401],
    [612, z3Y - 3],
  ];

  const connectors = [
    // Zone 1 -> unified junction -> 01 Gera catálogo
    drawConnector({ idPrefix, points: repoFeedLeft, theme, accent: 'teal', arrow: false }),
    drawConnector({ idPrefix, points: repoFeedRight, theme, accent: 'indigo', arrow: false }),
    `<circle cx="${card1CenterX}" cy="186" r="3.5" fill="${theme.accents.indigo.stroke}"/>`,
    drawConnector({
      idPrefix,
      points: [
        [card1CenterX, 186],
        [card1CenterX, z2Y - 3],
      ],
      theme,
      accent: 'indigo',
      arrow: true,
    }),

    // Zone 2 horizontal arrows
    drawConnector({ idPrefix, points: [[z2Xs[0] + z2W, z2MidY], [z2Xs[1] - 3, z2MidY]], theme }),
    drawConnector({ idPrefix, points: [[z2Xs[1] + z2W, z2MidY], [z2Xs[2] - 3, z2MidY]], theme }),
    drawConnector({ idPrefix, points: [[z2Xs[2] + z2W, z2MidY], [z2Xs[3] - 3, z2MidY]], theme }),
    drawConnector({ idPrefix, points: [[z2Xs[3] + z2W, z2MidY], [z2Xs[4] - 3, z2MidY]], theme }),

    // Zone 2 (05) -> Zone 3 (animated dashed events)
    drawConnector({ idPrefix, points: gateDrop, theme, accent: 'amber', dashed: true, flowAnim: true }),
    `<circle cx="612" cy="401" r="3.2" fill="${theme.accents.orange.stroke}"/>`,
    drawConnector({ idPrefix, points: pruneDrop, theme, accent: 'orange', dashed: true, flowAnim: true }),

    // Zone 3 internal arrows
    drawConnector({ idPrefix, points: [[252, z3MidY], [271, z3MidY]], theme, accent: 'green' }),
    drawConnector({ idPrefix, points: [[712, z3MidY], [731, z3MidY]], theme, accent: 'teal' }),
  ].join('\n');

  const edgePills = drawEdgePill({
    cx: 382,
    cy: 401,
    text: 'disparo por evento · sem rebuild',
    theme,
    accent: 'amber',
  });

  const pulses = [
    drawSignalPulse({
      points: [
        [719, 156],
        [719, 186],
        [card1CenterX, 186],
        [card1CenterX, z2Y - 3],
      ],
      color: theme.accents.indigo.stroke,
      durSec: 2.4,
      beginSec: 0,
    }),
    drawSignalPulse({
      points: gateDrop,
      color: theme.accents.amber.stroke,
      durSec: 2.8,
      beginSec: 1.4,
    }),
    drawSignalPulse({
      points: [
        [card5CenterX, z2Y + z2H],
        [card5CenterX, 401],
        [612, 401],
        [612, z3Y - 3],
      ],
      color: theme.accents.orange.stroke,
      durSec: 2.2,
      beginSec: 2.2,
    }),
  ].join('\n');

  return canvasShell({
    idPrefix,
    width,
    height,
    theme,
    eyebrow: 'ARQUITETURA & PIPELINE DE PR · DART RUN MORPHIX CI',
    legend: [
      { label: 'Repositório', accent: 'teal' },
      { label: 'Pipeline CI', accent: 'indigo' },
      { label: 'Visual Diff', accent: 'pink' },
      { label: 'Sem rebuild', accent: 'amber' },
    ],
    body: `${lanes}\n${subLanes}\n${connectors}\n${pulses}\n${edgePills}\n${z1Cards}\n${z2Cards}\n${z3Cards}`,
  });
}

// ============================================================================
// 3. RUNTIME PROTOCOL: STUDIO x IFRAMES FLUTTER (980 x 674)
// ============================================================================
function buildRuntimeProtocol(theme) {
  const idPrefix = `rp-${theme.name}`;
  const width = 980;
  const height = 674;

  const participants = [
    { id: 'P1', title: 'Revisor', sub: 'Navegador', accent: 'teal', x: 24 },
    { id: 'P2', title: 'Morphix Studio', sub: 'App React', accent: 'indigo', x: 217 },
    { id: 'P3', title: 'Artefatos', sub: 'gh-pages · JSON', accent: 'pink', x: 410 },
    { id: 'P4', title: 'Iframe Base', sub: 'Flutter (?embed=1)', accent: 'teal', x: 603 },
    { id: 'P5', title: 'Iframe Head', sub: 'Flutter (?embed=1)', accent: 'orange', x: 796 },
  ];
  const cardW = 160;
  const cardH = 50;
  const cardY = 66;
  const lifelineTop = cardY + cardH;
  const lifelineBottom = 626;

  const centerOf = (id) => {
    const p = participants.find((item) => item.id === id);
    return p.x + cardW / 2;
  };

  const phase1 = { x: 18, y: 132, w: 944, h: 274 };
  const phase2 = { x: 18, y: 422, w: 944, h: 186 };

  const phaseBg = (band, accent, bgFill) => {
    const acc = theme.accents[accent];
    return `<rect x="${band.x}" y="${band.y}" width="${band.w}" height="${band.h}" rx="12" fill="${bgFill}" stroke="${acc.border}" stroke-width="1"/>`;
  };

  const phaseHeader = (band, label, subtitle, accent) => {
    const acc = theme.accents[accent];
    const lw = estimateTextWidth(label, 10, true, true) + 22;
    const sw = estimateTextWidth(subtitle, 10, true, false) + 18;
    const sx = band.x + band.w - 14 - sw;
    return `
    <g>
      <rect x="${band.x + 12}" y="${band.y + 10}" width="${lw}" height="21" rx="6" fill="${theme.bgCard}"/>
      <rect x="${band.x + 12}" y="${band.y + 10}" width="${lw}" height="21" rx="6" fill="${acc.soft}" stroke="${acc.border}" stroke-width="1"/>
      <text x="${band.x + 23}" y="${band.y + 24}" fill="${acc.text}" font-family="${FONT_MONO}" font-size="10" font-weight="700">${esc(label)}</text>
      <rect x="${sx}" y="${band.y + 10}" width="${sw}" height="21" rx="6" fill="${theme.bgCard}"/>
      <rect x="${sx}" y="${band.y + 10}" width="${sw}" height="21" rx="6" fill="${theme.bgElevated}" stroke="${theme.borderSubtle}" stroke-width="1"/>
      <text x="${sx + sw / 2}" y="${band.y + 24}" text-anchor="middle" fill="${theme.textSecondary}" font-family="${FONT_MONO}" font-size="10" font-weight="500">${esc(subtitle)}</text>
    </g>`;
  };

  const bandBackgrounds = [
    phaseBg(phase1, 'indigo', theme.bandIndigo),
    phaseBg(phase2, 'teal', theme.bandTeal),
  ].join('\n');

  const bandBadges = [
    phaseHeader(phase1, '1 · BOOTSTRAP ÚNICO', 'carrega CanvasKit 1×', 'indigo'),
    phaseHeader(phase2, '2 · SINCRONIZAÇÃO EM MEMÓRIA', '0 ms reload · postMessage', 'teal'),
  ].join('\n');

  const lifelineLines = participants
    .map((p) => {
      const cx = p.x + cardW / 2;
      return `<line x1="${cx}" y1="${lifelineTop}" x2="${cx}" y2="${lifelineBottom}" stroke="${theme.borderStrong}" stroke-width="1.2" stroke-dasharray="4 4"/>`;
    })
    .join('\n');

  // Subtle vertical activation bars along active participants
  const activationBar = (participantId, y1, y2, accent) => {
    const cx = centerOf(participantId);
    const acc = theme.accents[accent];
    return `<rect x="${cx - 3.5}" y="${y1}" width="7" height="${y2 - y1}" rx="3.5" fill="${theme.bgCard}" stroke="${acc.border}" stroke-width="1"/>`;
  };
  const activations = [
    activationBar('P2', 188, 392, 'indigo'),
    activationBar('P3', 222, 264, 'pink'),
    activationBar('P4', 290, 362, 'teal'),
    activationBar('P5', 322, 392, 'orange'),
    activationBar('P2', 472, 546, 'indigo'),
    activationBar('P4', 504, 580, 'teal'),
    activationBar('P5', 536, 580, 'orange'),
  ].join('\n');

  const participantCards = participants
    .map((p) => {
      const cx = p.x + cardW / 2;
      const acc = theme.accents[p.accent];
      return `
      <rect x="${p.x}" y="${cardY}" width="${cardW}" height="${cardH}" rx="10" fill="${theme.bgCard}" stroke="${acc.border}" stroke-width="1.2" filter="url(#${idPrefix}-card-shadow)"/>
      <rect x="${p.x + 14}" y="${cardY}" width="36" height="2.5" rx="1.25" fill="${acc.stroke}"/>
      <text x="${cx}" y="${cardY + 22}" text-anchor="middle" fill="${theme.textPrimary}" font-family="${FONT_SANS}" font-size="12.5" font-weight="700">${esc(p.title)}</text>
      <text x="${cx}" y="${cardY + 38}" text-anchor="middle" fill="${acc.text}" font-family="${FONT_MONO}" font-size="10.2" font-weight="500">${esc(p.sub)}</text>`;
    })
    .join('\n');

  const footerPills = participants
    .map((p) => {
      const cx = p.x + cardW / 2;
      const acc = theme.accents[p.accent];
      const fw = 128;
      return `
      <rect x="${cx - fw / 2}" y="626" width="${fw}" height="26" rx="8" fill="${theme.bgCard}" stroke="${acc.border}" stroke-width="1"/>
      <circle cx="${cx - fw / 2 + 12}" cy="639" r="3" fill="${acc.stroke}"/>
      <text x="${cx + 5}" y="642.5" text-anchor="middle" fill="${theme.textSecondary}" font-family="${FONT_SANS}" font-size="10.5" font-weight="600">${esc(p.title)}</text>`;
    })
    .join('\n');

  const seqMessage = ({
    from,
    to,
    y,
    label,
    accent,
    dashed = false,
    mono = false,
    labelCx = null,
    fontSize = null,
    pulseDur = 2.2,
    pulseBegin = null,
  }) => {
    const x1 = centerOf(from);
    const x2 = centerOf(to);
    const dir = x2 >= x1 ? 1 : -1;
    const startX = x1 + dir * 4;
    const endX = x2 - dir * 6;
    const acc = theme.accents[accent];
    const dash = dashed ? ' stroke-dasharray="5 4"' : '';
    const dashCls = dashed ? ' class="dash-flow"' : '';

    const cx = labelCx ?? (x1 + x2) / 2;
    const fz = fontSize ?? (mono ? 9.8 : 10.3);
    const tw = estimateTextWidth(label, fz, mono, true);
    const pw = tw + 16;
    const ph = 18;
    const px = cx - pw / 2;
    const py = y - 22;

    const pulse =
      pulseBegin !== null
        ? drawSignalPulse({
            points: [
              [startX, y],
              [endX, y],
            ],
            color: acc.stroke,
            durSec: pulseDur,
            beginSec: pulseBegin,
          })
        : '';

    return `
    <g>
      <circle cx="${x1}" cy="${y}" r="3" fill="${acc.stroke}"/>
      <line x1="${startX}" y1="${y}" x2="${endX}" y2="${y}" stroke="${acc.stroke}" stroke-width="1.6"${dash}${dashCls} marker-end="url(#${idPrefix}-arr-${accent})"/>
      ${pulse}
      <rect x="${px}" y="${py}" width="${pw}" height="${ph}" rx="5.5" fill="${theme.bgCard}" stroke="${acc.border}" stroke-width="1"/>
      <text x="${cx}" y="${py + 12.2}" text-anchor="middle" fill="${theme.textPrimary}" font-family="${mono ? FONT_MONO : FONT_SANS}" font-size="${fz}" font-weight="600">${esc(label)}</text>
    </g>`;
  };

  const messages = [
    // Phase 1
    seqMessage({
      from: 'P1',
      to: 'P2',
      y: 192,
      label: 'Abre URL (?base&head&pr=5)',
      accent: 'indigo',
      mono: true,
      fontSize: 9.2,
      pulseDur: 2.0,
      pulseBegin: 0.0,
    }),
    seqMessage({
      from: 'P2',
      to: 'P3',
      y: 226,
      label: 'GET branches & manifest.json',
      accent: 'pink',
      mono: true,
      fontSize: 9.4,
      pulseDur: 2.0,
      pulseBegin: 0.5,
    }),
    seqMessage({
      from: 'P2',
      to: 'P3',
      y: 260,
      label: 'GET diff/report.json + PNGs',
      accent: 'pink',
      mono: true,
      fontSize: 9.4,
      pulseDur: 2.0,
      pulseBegin: 0.9,
    }),
    seqMessage({
      from: 'P2',
      to: 'P4',
      y: 294,
      label: 'Monta iframe Base (?embed=1&component=...&story=...)',
      accent: 'teal',
      mono: true,
      pulseDur: 2.4,
      pulseBegin: 1.3,
    }),
    seqMessage({
      from: 'P2',
      to: 'P5',
      y: 326,
      label: 'Monta iframe Head (?embed=1&component=...&story=...)',
      accent: 'orange',
      mono: true,
      labelCx: 626,
      pulseDur: 2.4,
      pulseBegin: 1.6,
    }),
    seqMessage({
      from: 'P4',
      to: 'P2',
      y: 358,
      label: 'postMessage ready (component, story, theme, brand, knobs)',
      accent: 'teal',
      dashed: true,
      mono: true,
      pulseDur: 2.2,
      pulseBegin: 2.1,
    }),
    seqMessage({
      from: 'P5',
      to: 'P2',
      y: 388,
      label: 'postMessage ready (component, story, theme, brand, knobs)',
      accent: 'orange',
      dashed: true,
      mono: true,
      labelCx: 626,
      pulseDur: 2.2,
      pulseBegin: 2.4,
    }),

    // Phase 2
    seqMessage({
      from: 'P1',
      to: 'P2',
      y: 476,
      label: 'Altera knob, tema ou story',
      accent: 'indigo',
      mono: false,
      pulseDur: 2.0,
      pulseBegin: 0.0,
    }),
    seqMessage({
      from: 'P2',
      to: 'P4',
      y: 510,
      label: 'postMessage sync (story, theme, textScale, bg, zoom, knobs)',
      accent: 'teal',
      mono: true,
      pulseDur: 2.0,
      pulseBegin: 0.6,
    }),
    seqMessage({
      from: 'P2',
      to: 'P5',
      y: 542,
      label: 'postMessage sync (story, theme, textScale, bg, zoom, knobs)',
      accent: 'orange',
      mono: true,
      labelCx: 626,
      pulseDur: 2.0,
      pulseBegin: 0.8,
    }),
  ].join('\n');

  // Final combined return message from P5 + P4 -> P1
  const p5x = centerOf('P5');
  const p4x = centerOf('P4');
  const p1x = centerOf('P1');
  const finalY = 578;
  const finalLabel = 'Base e Head re-renderizam os widgets sem reload de CanvasKit';
  const finalTw = estimateTextWidth(finalLabel, 10.3, false, true);
  const finalPw = finalTw + 20;
  const finalCx = 394;
  const finalPulse = drawSignalPulse({
    points: [
      [p5x - 4, finalY],
      [p1x + 6, finalY],
    ],
    color: theme.accents.green.stroke,
    durSec: 2.4,
    beginSec: 1.5,
  });
  const finalReturn = `
  <g>
    <circle cx="${p5x}" cy="${finalY}" r="3" fill="${theme.accents.green.stroke}"/>
    <circle cx="${p4x}" cy="${finalY}" r="3.5" fill="${theme.accents.green.stroke}"/>
    <line x1="${p5x - 4}" y1="${finalY}" x2="${p1x + 6}" y2="${finalY}" stroke="${theme.accents.green.stroke}" stroke-width="1.6" stroke-dasharray="5 4" class="dash-flow" marker-end="url(#${idPrefix}-arr-green)"/>
    ${finalPulse}
    <rect x="${finalCx - finalPw / 2}" y="${finalY - 22}" width="${finalPw}" height="18" rx="5.5" fill="${theme.bgCard}" stroke="${theme.accents.green.border}" stroke-width="1"/>
    <text x="${finalCx}" y="${finalY - 9.8}" text-anchor="middle" fill="${theme.accents.green.text}" font-family="${FONT_SANS}" font-size="10.3" font-weight="600">${esc(finalLabel)}</text>
  </g>`;

  return canvasShell({
    idPrefix,
    width,
    height,
    theme,
    eyebrow: 'PROTOCOLO RUNTIME · STUDIO × IFRAMES FLUTTER (POSTMESSAGE)',
    legend: [
      { label: 'Sync / Montagem', accent: 'indigo' },
      { label: 'Base', accent: 'teal' },
      { label: 'Head', accent: 'orange' },
      { label: 'Artefatos', accent: 'pink' },
    ],
    body: `${bandBackgrounds}\n${lifelineLines}\n${activations}\n${participantCards}\n${footerPills}\n${bandBadges}\n${messages}\n${finalReturn}`,
  });
}

// ============================================================================
// 4. VISUAL DIFF ENGINE V2 (960 x 514)
// ============================================================================
function buildVisualDiffEngine(theme) {
  const idPrefix = `vd-${theme.name}`;
  const width = 960;
  const height = 514;

  const lane1 = { x: 20, y: 74, w: 920, h: 152 };
  const lane2 = { x: 20, y: 268, w: 920, h: 152 };

  const row1Y = 94;
  const row2Y = 288;
  const cardW = 272;
  const cardH = 120;
  const xs = [36, 344, 652];
  const waveDur = 8.4;

  const swimlanes = [
    drawSwimlane({
      ...lane1,
      label: 'ETAPA 1 · CAPTURA & ISOLAMENTO DO COMPONENTE',
      accent: 'indigo',
      theme,
    }),
    drawSwimlane({
      ...lane2,
      label: 'ETAPA 2 · COMPARAÇÃO PIXEL A PIXEL & SAÍDA',
      accent: 'pink',
      theme,
    }),
  ].join('\n');

  const cards = [
    drawCard({
      idPrefix,
      x: xs[0],
      y: row1Y,
      w: cardW,
      h: cardH,
      theme,
      accent: 'indigo',
      step: '01',
      icon: 'camera',
      title: 'Captura Base e Head',
      lines: ['Renderiza PNGs headless em', 'Playwright para cada tema'],
      chips: [
        { text: '600×380', accent: 'indigo' },
        { text: 'Light' },
        { text: 'Dark' },
      ],
      waveDelay: 0.0,
      waveDur,
    }),
    drawCard({
      idPrefix,
      x: xs[1],
      y: row1Y,
      w: cardW,
      h: cardH,
      theme,
      accent: 'teal',
      step: '02',
      icon: 'corners',
      title: 'Detecta cor de fundo',
      lines: ['Amostra os 4 cantos de cada', 'screenshot para isolar o fundo'],
      chips: [{ text: '4-corner sampling', accent: 'teal' }],
      waveDelay: 1.2,
      waveDur,
    }),
    drawCard({
      idPrefix,
      x: xs[2],
      y: row1Y,
      w: cardW,
      h: cardH,
      theme,
      accent: 'pink',
      step: '03',
      icon: 'crop',
      title: 'Bounding-box união',
      lines: ['Calcula o retângulo mínimo dos', 'pixels de conteúdo do widget'],
      chips: [{ text: 'área real do widget', accent: 'pink' }],
      waveDelay: 2.4,
      waveDur,
    }),
    drawCard({
      idPrefix,
      x: xs[0],
      y: row2Y,
      w: cardW,
      h: cardH,
      theme,
      accent: 'pink',
      step: '04',
      icon: 'grid',
      title: 'Executa pixelmatch',
      lines: ['Compara Base × Head pixel a', 'pixel com tolerância RGB'],
      chips: [{ text: 'threshold configurável', accent: 'pink' }],
      waveDelay: 3.6,
      waveDur,
    }),
    drawCard({
      idPrefix,
      x: xs[1],
      y: row2Y,
      w: cardW,
      h: cardH,
      theme,
      accent: 'orange',
      step: '05',
      icon: 'chart',
      title: 'Calcula métrica dupla',
      lines: ['Percentual na área do widget', 'e na tela inteira'],
      chips: [
        { text: 'contentDiffPercent', accent: 'orange' },
        { text: 'diffPercent' },
      ],
      waveDelay: 4.8,
      waveDur,
    }),
    drawCard({
      idPrefix,
      x: xs[2],
      y: row2Y,
      w: cardW,
      h: cardH,
      theme,
      accent: 'green',
      step: '06',
      icon: 'file',
      title: 'Grava relatório e PNGs',
      lines: ['Salva métricas e tríptico por', 'story e tema em morphix-diff/'],
      chips: [
        { text: 'report.json', accent: 'green' },
        { text: 'base · diff · head' },
      ],
      waveDelay: 6.0,
      waveDur,
    }),
  ].join('\n');

  const row1MidY = row1Y + cardH / 2;
  const row2MidY = row2Y + cardH / 2;
  const bus12 = [
    [xs[2] + cardW / 2, row1Y + cardH],
    [xs[2] + cardW / 2, 240],
    [xs[0] + cardW / 2, 240],
    [xs[0] + cardW / 2, row2Y - 3],
  ];

  const connectors = [
    drawConnector({ idPrefix, points: [[xs[0] + cardW, row1MidY], [xs[1] - 3, row1MidY]], theme, accent: 'indigo' }),
    drawConnector({ idPrefix, points: [[xs[1] + cardW, row1MidY], [xs[2] - 3, row1MidY]], theme, accent: 'teal' }),
    drawConnector({ idPrefix, points: bus12, theme, accent: 'pink', flowAnim: true }),
    drawConnector({ idPrefix, points: [[xs[0] + cardW, row2MidY], [xs[1] - 3, row2MidY]], theme, accent: 'pink' }),
    drawConnector({ idPrefix, points: [[xs[1] + cardW, row2MidY], [xs[2] - 3, row2MidY]], theme, accent: 'orange' }),
  ].join('\n');

  const pulses = [
    drawSignalPulse({ points: bus12, color: theme.accents.pink.stroke, durSec: 2.6, beginSec: 0.4 }),
  ].join('\n');

  // Compact real-example metric footer bar
  const barY = 440;
  const barH = 52;
  const barCy = barY + barH / 2;
  let cx = 36;
  const exBadge = drawChip({ x: cx, y: barCy - 10, text: 'EXEMPLO · DsButton', theme, accent: 'indigo', mono: true });
  cx += exBadge.width + 16;
  const cdpBadge = drawChip({ x: cx, y: barCy - 10, text: 'contentDiffPercent: 77.7%', theme, accent: 'pink', mono: true });
  cx += cdpBadge.width + 8;
  const cdpLabel = `<text x="${cx}" y="${barCy + 3.5}" fill="${theme.textSecondary}" font-family="${FONT_SANS}" font-size="11">widget</text>`;
  cx += estimateTextWidth('widget', 11) + 18;
  const dpBadge = drawChip({ x: cx, y: barCy - 10, text: 'diffPercent: 1.07%', theme, accent: 'orange', mono: true });
  cx += dpBadge.width + 8;
  const dpLabel = `<text x="${cx}" y="${barCy + 3.5}" fill="${theme.textSecondary}" font-family="${FONT_SANS}" font-size="11">tela inteira</text>`;

  const outText = 'morphix-diff/report.json + tríptico';
  const outW = estimateTextWidth(outText, 10, true, false) + 18;
  const outBadge = drawChip({ x: 924 - outW, y: barCy - 10, text: outText, theme, accent: 'green', mono: true });

  const footerBar = `
  <g>
    <rect x="20" y="${barY}" width="920" height="${barH}" rx="11" fill="${theme.bgCard}" stroke="${theme.borderStrong}" stroke-width="1" filter="url(#${idPrefix}-card-shadow)"/>
    ${exBadge.svg}
    ${cdpBadge.svg}
    ${cdpLabel}
    ${dpBadge.svg}
    ${dpLabel}
    ${outBadge.svg}
  </g>`;

  return canvasShell({
    idPrefix,
    width,
    height,
    theme,
    eyebrow: 'MOTOR DE VISUAL DIFF V2 · BOUNDING-BOX (TOOLS/VISUAL-DIFF)',
    legend: [
      { label: 'Captura', accent: 'indigo' },
      { label: 'Visual Diff', accent: 'pink' },
      { label: 'Métricas', accent: 'orange' },
      { label: 'Saída', accent: 'green' },
    ],
    body: `${swimlanes}\n${connectors}\n${cards}\n${pulses}\n${footerBar}`,
  });
}

// ============================================================================
// GENERATE ALL SVGS
// ============================================================================
const DIAGRAMS = [
  { name: 'product-flow', build: buildProductFlow },
  { name: 'ci-pipeline', build: buildCiPipeline },
  { name: 'runtime-protocol', build: buildRuntimeProtocol },
  { name: 'visual-diff-engine', build: buildVisualDiffEngine },
];

mkdirSync(OUT_DIR, { recursive: true });

for (const { name, build } of DIAGRAMS) {
  for (const themeKey of ['dark', 'light']) {
    const svg = build(THEMES[themeKey]);
    const filePath = resolve(OUT_DIR, `${name}-${themeKey}.svg`);
    writeFileSync(filePath, svg, 'utf8');
    console.log(`Generated ${name}-${themeKey}.svg`);
  }
}
