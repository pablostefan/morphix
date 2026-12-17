import { useT, type TFn } from '../lib/i18n';
import React from 'react';
import { Check, CircleCheck, MessageSquareText } from 'lucide-react';
import type { ComponentWithDiff } from '../lib/manifestLoader';
import { formatPercent } from '../lib/format';

interface ReviewBarProps {
  entry: ComponentWithDiff | null;
  isReviewed: boolean;
  hasInvite: boolean;
  inviteControl: React.ReactNode;
  requested: boolean;
  onShowRequests: () => void;
  pending: boolean;
  reviewedCount: number;
  totalTargetsCount: number;
  onToggleReviewed: () => void;
  onApprove: () => void;
}

function describeChange(entry: ComponentWithDiff | null, t: TFn): {
  tone: 'changed' | 'added' | 'removed' | 'neutral';
  text: string;
} {
  if (!entry) return { tone: 'neutral', text: t('Nothing selected') };
  const diff = entry.visualDiff;
  if (entry.captureIssues?.length) {
    return { tone: 'changed', text: t('Capture issues found · comparison is unreliable') };
  }
  if (entry.status === 'added') {
    return { tone: 'added', text: t('New component in this branch') };
  }
  if (entry.status === 'removed') {
    return { tone: 'removed', text: t('Component removed in this branch') };
  }
  if (diff && diff.changedStories > 0) {
    const pct = diff.maxContentDiffPercent ?? diff.maxDiffPercent;
    return {
      tone: 'changed',
      text:
        diff.totalStories === 1
          ? t('{changed} of {total} story changed · up to {pct}', {
              changed: diff.changedStories,
              total: diff.totalStories,
              pct: formatPercent(pct),
            })
          : t('{changed} of {total} stories changed · up to {pct}', {
              changed: diff.changedStories,
              total: diff.totalStories,
              pct: formatPercent(pct),
            }),
    };
  }
  if (entry.status === 'modified') {
    return { tone: 'changed', text: t('Source changed, no pixel report yet') };
  }
  return { tone: 'neutral', text: t('No visual changes') };
}

export const ReviewBar: React.FC<ReviewBarProps> = ({
  entry,
  isReviewed, hasInvite, inviteControl, requested, onShowRequests, pending,
  reviewedCount,
  totalTargetsCount,
  onToggleReviewed,
  onApprove,
}) => {
  const t = useT();
  const change = describeChange(entry, t);
  const allReviewed =
    totalTargetsCount > 0 && reviewedCount >= totalTargetsCount;

  return (
    <footer className="review-bar" aria-label={t('Review')}>
      <div className="review-bar-note">
        <span className={`review-dot ${change.tone}`} aria-hidden="true" />
        <span className="review-bar-text">{change.text}</span>
      </div>
      <div className="review-bar-actions">
        {requested ? (
          <button type="button" className="action-btn review-request-status" aria-haspopup="dialog" onClick={onShowRequests}>
            <MessageSquareText size={14} />{t('Changes requested')}
          </button>
        ) : <button
          id="mark-reviewed-btn"
          type="button"
          className={`action-btn ${isReviewed ? 'reviewed' : ''}`}
          aria-pressed={isReviewed}
          disabled={!entry}
          onClick={onToggleReviewed}
        >
          <Check size={13} />
          {pending ? t('Awaiting re-review') :
            isReviewed ? t('No changes needed') : t('Mark reviewed')}
          <kbd className="kbd">R</kbd>
        </button>}
        {inviteControl}
        {!hasInvite && <button
          id="approve-btn"
          type="button"
          className="action-btn primary"
          title={
            allReviewed
              ? t('Copy /morphix approve and open the pull request')
              : t('{done} of {total} reviewed. You can still approve.', { done: reviewedCount, total: totalTargetsCount })
          }
          onClick={onApprove}
        >
          <CircleCheck size={13} />
          {t('Approve changes')}
        </button>}
      </div>
    </footer>
  );
};
