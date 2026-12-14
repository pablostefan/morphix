import React from 'react';
import { Users } from 'lucide-react';
import { useT } from '../lib/i18n';
import { isValidTeamScope } from '../lib/teamScope';

export const TeamScopeBadge: React.FC<{ scope?: unknown }> = ({ scope }) => {
  const t = useT();
  if (!isValidTeamScope(scope)) return null;

  const label = t('Team scope: {scope}', { scope });
  return (
    <span className="team-scope-pill" title={label} aria-label={label}>
      <Users size={12} aria-hidden="true" />
      <span>{scope}</span>
    </span>
  );
};
