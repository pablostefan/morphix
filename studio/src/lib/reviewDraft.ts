import type { ReviewInvite, ReviewThread } from './reviewInvite';

export const draftPrefix = 'morphix-review-v1:';

// The checksum detects copy errors. Only the authenticated developer can send.
export async function readReviewDraft(raw: string, invite: ReviewInvite, thread: ReviewThread):
  Promise<{ raw: string; text: string; kind: 'reply' | 'fix' }> {
  if (!raw.startsWith(draftPrefix) || raw.length > 16000 || invite.role !== 'developer' || !invite.allowComments) {
    throw new Error('Invalid draft');
  }
  const start = draftPrefix.length;
  const payload = raw.slice(start + 65);
  const bytes = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(payload));
  const digest = Array.from(new Uint8Array(bytes), b => b.toString(16).padStart(2, '0')).join('');
  if (raw.slice(start, start + 65) !== digest + ':') throw new Error('Invalid checksum');
  const { repo, pr, headSha, baseSha, target, lastId, kind, text, expiresAt } = JSON.parse(payload);
  if (repo !== invite.repo || pr !== invite.pr || headSha !== invite.headSha || baseSha !== invite.baseSha ||
      target !== thread.id || lastId !== (thread.messages.at(-1)?.id ?? thread.id) ||
      thread.status === 'resolved' || !(kind === 'reply' || (kind === 'fix' && thread.status === 'open')) ||
      !Number.isSafeInteger(expiresAt) || expiresAt <= Date.now() || expiresAt > Date.now() + 30 * 60_000 ||
      typeof text !== 'string' || !text.trim() || text !== text.trim() || text.length > 2000 || text.includes('\r')) {
    throw new Error('Outdated or invalid draft');
  }
  return { raw, text, kind };
}
