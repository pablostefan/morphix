import React, { useRef } from 'react';
import { Users, X } from 'lucide-react';
import { useT } from '../lib/i18n';
import { isValidTeamScope, parseTeamSites } from '../lib/teamScope';

export const TeamScopeBadge: React.FC<{ scope?: unknown; teamSites?: unknown }> = ({ scope, teamSites }) => {
  const t = useT();
  const dialog = useRef<HTMLDialogElement>(null);
  const sites = parseTeamSites(teamSites, scope);
  if (!isValidTeamScope(scope)) return null;

  const label = t('Team scope: {scope}', { scope });
  const content = <><Users size={12} aria-hidden="true" /><span>{scope}</span></>;
  if (!sites) return <span className="team-scope-pill" title={label} aria-label={label}>{content}</span>;

  return <>
    <button type="button" className="team-scope-pill team-scope-trigger" title={label}
      aria-label={t('Teams: {scope}', { scope })} aria-haspopup="dialog" onClick={() => dialog.current?.showModal()}>
      {content}
    </button>
    <dialog ref={dialog} className="team-directory" aria-labelledby="team-directory-title"
      onKeyDown={event => event.stopPropagation()}>
      <header>
        <h2 id="team-directory-title">{t('Teams')}</h2>
        <button type="button" className="icon-btn ghost" aria-label={t('Close')}
          onClick={() => dialog.current?.close()}><X size={16} aria-hidden="true" /></button>
      </header>
      <p>{t('Open a team Studio')}</p>
      <ul>{sites.map(([id, url]) => <li key={id}>
        <a href={url} referrerPolicy="no-referrer" rel="noreferrer">{id}</a>
        {id === scope && <span>{t('Current team')}</span>}
      </li>)}</ul>
    </dialog>
  </>;
};
