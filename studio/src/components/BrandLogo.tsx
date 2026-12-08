import React from 'react';

/** Morphix mark in the Núcleo palette: Base (steel) and Head (orange) halves, joined by an M. */
export const BrandLogo: React.FC<{ size?: number }> = ({ size = 22 }) => (
  <svg width={size} height={size} viewBox="0 0 32 32" aria-hidden="true">
    <clipPath id="morphix-logo-tile">
      <rect width="32" height="32" rx="8" />
    </clipPath>
    <g clipPath="url(#morphix-logo-tile)">
      <rect width="32" height="32" fill="#FF5A1F" />
      <rect width="16" height="32" fill="#1B2029" />
    </g>
    <rect x="0.75" y="0.75" width="30.5" height="30.5" rx="7.25" fill="none" stroke="#2A2F38" strokeWidth="1.5" />
    <line x1="16" y1="4" x2="16" y2="28" stroke="#ECEBE6" strokeOpacity="0.4" strokeWidth="1.2" />
    <path d="M9 22.5V10l7 8" fill="none" stroke="#ECEBE6" strokeOpacity="0.8" strokeWidth="2.8" strokeLinecap="round" strokeLinejoin="round" />
    <path d="M16 18l7-8v12.5" fill="none" stroke="#0A0C10" strokeWidth="2.8" strokeLinecap="round" strokeLinejoin="round" />
    <circle cx="16" cy="18" r="2.7" fill="#ECEBE6" />
  </svg>
);
