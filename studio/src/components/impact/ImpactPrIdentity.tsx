import { GitMerge, GitPullRequest, GitPullRequestClosed } from 'lucide-react';
import { useT } from '../../lib/i18n';
import type { ImpactPrState } from '../../types/morphix';
import './impact-pr-identity.css';

export function ImpactPrIdentity({ number, state }: { number: string; state: ImpactPrState }) {
  const t = useT();
  const Icon = state === 'merged' ? GitMerge : state === 'closed' ? GitPullRequestClosed : GitPullRequest;
  const label = state === 'merged' ? 'Merged PR' : state === 'closed' ? 'Closed PR' : 'Open change';

  return (
    <span className="impact-pr-identity">
      <Icon size={15} aria-hidden="true" />
      <span>PR #{number}</span>
      <span className="impact-pr-state">{t(label)}</span>
    </span>
  );
}
