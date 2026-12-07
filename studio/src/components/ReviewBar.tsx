import React from 'react';
import { Check, CircleCheck } from 'lucide-react';
import type { ComponentWithDiff } from '../lib/manifestLoader';
import { formatPercent } from '../lib/format';

interface ReviewBarProps {
  entry: ComponentWithDiff | null;
  isReviewed: boolean;
  reviewedCount: number;
  totalTargetsCount: number;
  onToggleReviewed: () => void;
  onApprove: () => void;
}

function describeChange(entry: ComponentWithDiff | null): {
  tone: 'changed' | 'added' | 'removed' | 'neutral';
  text: string;
} {
  if (!entry) return { tone: 'neutral', text: 'Nothing selected' };
  const diff = entry.visualDiff;
  if (entry.status === 'added') {
    return { tone: 'added', text: 'New component in this branch' };
  }
  if (entry.status === 'removed') {
    return { tone: 'removed', text: 'Component removed in this branch' };
  }
  if (diff && diff.changedStories > 0) {
    const pct = diff.maxContentDiffPercent ?? diff.maxDiffPercent;
    return {
      tone: 'changed',
      text: `${diff.changedStories} of ${diff.totalStories} ${diff.totalStories === 1 ? 'story' : 'stories'} changed · up to ${formatPercent(pct)}`,
    };
  }
  if (entry.status === 'modified') {
    return { tone: 'changed', text: 'Source changed, no pixel report yet' };
  }
  return { tone: 'neutral', text: 'No visual changes' };
}

export const ReviewBar: React.FC<ReviewBarProps> = ({
  entry,
  isReviewed,
  reviewedCount,
  totalTargetsCount,
  onToggleReviewed,
  onApprove,
}) => {
  const change = describeChange(entry);
  const allReviewed =
    totalTargetsCount > 0 && reviewedCount >= totalTargetsCount;

  return (
    <footer className="review-bar" aria-label="Review">
      <div className="review-bar-note">
        <span className={`review-dot ${change.tone}`} aria-hidden="true" />
        <span className="review-bar-text">{change.text}</span>
      </div>
      <div className="review-bar-actions">
        <button
          id="mark-reviewed-btn"
          type="button"
          className={`action-btn ${isReviewed ? 'reviewed' : ''}`}
          aria-pressed={isReviewed}
          disabled={!entry}
          onClick={onToggleReviewed}
        >
          <Check size={13} />
          {isReviewed ? 'Reviewed' : 'Mark reviewed'}
          <kbd className="kbd">R</kbd>
        </button>
        <button
          id="approve-btn"
          type="button"
          className="action-btn primary"
          title={
            allReviewed
              ? 'Copy /morphix approve and open the pull request'
              : `${reviewedCount} of ${totalTargetsCount} reviewed. You can still approve.`
          }
          onClick={onApprove}
        >
          <CircleCheck size={13} />
          Approve changes
        </button>
      </div>
    </footer>
  );
};
