import React, { useEffect, useState } from 'react';
import { CircleCheck, MessageSquarePlus, MessagesSquare, Send, X } from 'lucide-react';
import { CaptureMark } from './ReviewCaptureMark';
import { ReviewThreadsPanel } from './ReviewThreadsPanel';
import type { ReadingRequest } from './A11yPanel';
import { formatScale } from '../lib/a11yView';
import { useT } from '../lib/i18n';
import {
  postReviewInvite,
  ReviewInviteHttpError,
  reviewInviteErrorMessage,
  type ReviewInvite,
  type reviewProgress,
  type ReviewInvitePayload,
  type ReviewThread,
} from '../lib/reviewInvite';
import type { ManifestComponent, UrlState } from '../types/morphix';

export type ReviewDialog = ReadingRequest | 'visual' | 'requests' | 'componentRequests' | 'linkedRequest' | null;

interface ReviewInviteControlProps {
  dialog: ReviewDialog;
  setDialog: (dialog: ReviewDialog) => void;
  token: string | null;
  invite: ReviewInvite | null;
  setInvite: React.Dispatch<React.SetStateAction<ReviewInvite | null>>;
  loadError: string;
  contextError: string | null;
  progress: ReturnType<typeof reviewProgress>;
  urlState: UrlState;
  component: ManifestComponent | null;
  storyId: string;
  captureUrl: (story: string, theme: UrlState['stageTheme'], side: 'head' | 'base') => string | undefined;
  capturePath: (story: string, theme: UrlState['stageTheme'], side: 'head' | 'base') => string | undefined;
  threadCapture: (thread: ReviewThread, side: 'head' | 'base') => string | undefined;
  titles: Record<string, string>;
  linkedRequest: string | null;
  captureMatchesReport: boolean;
  onNotify: (message: string) => void;
}

type Region = NonNullable<ReviewInvitePayload['region']>;

const initialSide = 'head' as const;

export const ReviewInviteControl: React.FC<ReviewInviteControlProps> = ({
  token, dialog, setDialog,
  invite, setInvite, loadError, contextError, progress,
  urlState,
  component,
  storyId,
  captureUrl,
  capturePath,
  threadCapture,
  titles,
  linkedRequest,
  captureMatchesReport,
  onNotify,
}) => {
  const t = useT();
  const dialogRef = React.useRef<HTMLDialogElement>(null);
  const reading = typeof dialog === 'object' ? dialog : null;
  const history = dialog === 'requests' || dialog === 'componentRequests' || dialog === 'linkedRequest';
  const context = reading ? [
    t('Accessibility'), 'VoiceOver', reading.story, formatScale(reading.scale), reading.detail,
  ].filter(Boolean).join(' · ') : '';
  const prefix = context ? (context.length > 800 ? context.slice(0, 799) + '…' : context) + '\n' : '';
  const [text, setText] = useState('');
  const [side, setSide] = useState<'head' | 'base'>(initialSide);
  const [region, setRegion] = useState<ReviewInvitePayload['region']>();
  const drag = React.useRef<{ x: number; y: number; previous?: Region } | null>(null);
  const [sendError, setSendError] = useState('');
  const [submitting, setSubmitting] = useState(false);
  const [imageUnavailable, setImageUnavailable] = useState(false);

  const selectSide = (next: 'head' | 'base') => {
    if (next === side) return;
    setSide(next);
    setRegion(undefined);
    setImageUnavailable(false);
  };

  const captureKey = JSON.stringify([component?.id, storyId, urlState.stageTheme]);
  const [previousCapture, setPreviousCapture] = useState(captureKey);
  if (previousCapture !== captureKey) {
    setPreviousCapture(captureKey);
    setRegion(undefined);
    setImageUnavailable(false);
  }

  useEffect(() => {
    const element = dialogRef.current;
    if (dialog && element) {
      element.showModal();
      return () => element.close();
    }
  }, [dialog]);

  const selectedCapture = captureUrl(storyId, urlState.stageTheme, side);
  const canMarkCapture = Boolean(
    selectedCapture && captureMatchesReport && !imageUnavailable && !contextError,
  );
  const events = invite?.events ?? [];
  const visuallyApproved = invite && events.some(event =>
    event.kind === 'approve' && event.headSha === invite.headSha && event.baseSha === invite.baseSha,
  );

  const handleCapturePointer = (event: React.PointerEvent<HTMLDivElement>) => {
    if (!canMarkCapture || !event.isPrimary || event.button > 0) return;
    const target = event.currentTarget;
    const rect = target.getBoundingClientRect();
    if (!rect.width || !rect.height) return;
    const x = Math.max(0, Math.min(1, (event.clientX - rect.left) / rect.width));
    const y = Math.max(0, Math.min(1, (event.clientY - rect.top) / rect.height));
    if (event.type === 'pointerdown') {
      target.setPointerCapture(event.pointerId);
      drag.current = { x, y, previous: region };
    }
    const start = drag.current;
    if (!start || !target.hasPointerCapture(event.pointerId)) return;
    const width = Math.abs(x - start.x);
    const height = Math.abs(y - start.y);
    setRegion(width * rect.width < 4 || height * rect.height < 4
      ? { x: start.x, y: start.y, width: 0, height: 0 }
      : { x: Math.min(start.x, x), y: Math.min(start.y, y), width, height });
    if (event.type === 'pointerup') drag.current = null;
  };

  const send = async (kind: 'request' | 'approve') => {
    if (!token || !invite || !component || contextError || submitting) return;
    if (invite.role === 'developer') return;
    if (kind === 'approve') {
      const confirmation = visuallyApproved
        ? t('This version already has visual approval. Record another visual approval for the entire pull request? This does not grant technical approval or merge the pull request.')
        : t('Confirm visual approval of the entire pull request? This records a visual review only; it is not a technical approval and does not merge the pull request.');
      if (!window.confirm(confirmation)) return;
    }
    const payload: ReviewInvitePayload = {
      kind,
      text: kind === 'approve' ? t('Visually approved the pull request.') : prefix + text,
      component: component.id,
      story: reading?.story || storyId || 'default',
      side: reading || kind === 'approve' ? 'head' : side,
      ...(kind === 'request' && !reading && region ? { region } : {}),
      ...(kind === 'request' && reading ? { topic: 'a11y' as const } : {}),
      ...(kind === 'request' && !reading && selectedCapture && captureMatchesReport && !imageUnavailable
        ? { capture: capturePath(storyId, urlState.stageTheme, side) } : {}),
      headSha: invite.headSha,
      baseSha: invite.baseSha,
      theme: urlState.stageTheme,
    };
    setSendError('');
    setSubmitting(true);
    try {
      const result = await postReviewInvite(token, payload);
      const now = new Date().toISOString();
      const { capture: _capture, ...event } = payload;
      setInvite((current) => current ? {
        ...current,
        events: [...current.events, { ...event, id: result.id, createdAt: now } as ReviewInvite['events'][number]],
        threads: kind === 'request' ? [...(current.threads ?? []), {
          id: result.id, status: 'open', component: payload.component, story: payload.story,
          side: payload.side, theme: payload.theme, region: payload.region, topic: payload.topic,
          text: payload.text, headSha: payload.headSha, baseSha: payload.baseSha, stale: false,
          author: { role: current.role ?? 'reviewer' }, createdAt: now, updatedAt: now, messages: [],
        }] : current.threads,
      } : current);
      if (kind === 'request') setDialog(null);
      setText('');
      setRegion(undefined);
      onNotify(kind === 'approve' ? 'Approval recorded for the pull request.' : 'Review request sent.');
    } catch (error) {
      const message = error instanceof ReviewInviteHttpError
        ? reviewInviteErrorMessage(error.status)
        : error instanceof Error ? error.message : t('Could not connect to the review service.');
      if (kind === 'request') setSendError(t(message));
      else onNotify(message);
    } finally {
      setSubmitting(false);
    }
  };

  if (!token) return null;
  const { reviewedCount, total, requestedCount, manualCount, pendingCount, unreviewedCount } = progress;
  const action = invite?.allowComments === false ? t('Review invite') : t('Request changes');
  const openCount = invite?.threads?.filter(thread => thread.status !== 'resolved').length ?? 0;

  return <>
    {invite?.role !== 'developer' && <button
      id="review-invite-btn"
      type="button"
      className="action-btn"
      aria-haspopup="dialog"
      onClick={() => { selectSide(initialSide); setSendError(''); setDialog('visual'); }}
    >
      <MessageSquarePlus size={14} />
      {action}
    </button>}
    {invite?.threads && (
      <button type="button" className="action-btn" aria-haspopup="dialog" onClick={() => setDialog('requests')}>
        <MessagesSquare size={14} />
        {t('Requests')}{openCount > 0 && <> · {openCount}</>}
      </button>
    )}
    {visuallyApproved && !contextError && (
      <span role="status" className="review-approval-status">{t('Version visually approved')}</span>
    )}
    {invite?.allowApproval && invite.role !== 'developer' && !contextError && (
      <button type="button" className="action-btn review-approve" disabled={submitting || !component} onClick={() => void send('approve')}>
        <CircleCheck size={14} />{visuallyApproved ? t('Approve again') : t('Approve visually')}
      </button>
    )}
    {dialog && <dialog ref={dialogRef} className={`review-invite-dialog ${history ? 'review-threads-dialog' : ''}`} aria-labelledby="review-invite-title"
      onCancel={() => setDialog(null)}
      onClick={event => {
        if (event.target !== event.currentTarget) return;
        const rect = event.currentTarget.getBoundingClientRect();
        if (event.clientX < rect.left || event.clientX > rect.right || event.clientY < rect.top || event.clientY > rect.bottom) setDialog(null);
      }}>
        <header className="review-invite-header">
          <div>
            <h2 id="review-invite-title">{history ? t('Requests') : `${action} · ${component?.title ?? ''}`}</h2>
            {invite && <p>{invite.repo} · #{invite.pr}</p>}
          </div>
          <button type="button" className="icon-btn ghost" aria-label={t('Close')} onClick={() => setDialog(null)}><X size={15} /></button>
        </header>

        {(loadError || contextError) && <p className="review-invite-error" role="alert">{loadError ? t(loadError) : t(contextError || '')}</p>}
        {!invite && !loadError && <p className="review-invite-status">{t('Loading review invitation…')}</p>}
        {invite && !contextError && history && token && <ReviewThreadsPanel
          token={token}
          invite={invite}
          setInvite={setInvite}
          linkedId={dialog === 'linkedRequest' ? linkedRequest : null}
          initialComponent={dialog === 'componentRequests' ? component?.id : undefined}
          titles={titles}
          currentCapture={thread => threadCapture(thread, 'head')}
          sameVersionCapture={thread => threadCapture(thread, thread.side)}
          onNotify={onNotify}
        />}
        {invite && !contextError && !history && <>
          {reading ? <p className="review-reading-context">{prefix}</p> : <div className="review-invite-progress">
            <strong role="status">{t('{done} of {total} reviewed', { done: reviewedCount, total })} ({total ? Math.round(reviewedCount / total * 100) : 0}%)</strong>
            <small>{[
              manualCount && t('{count} without changes', { count: manualCount }),
              requestedCount && t('{count} with changes requested', { count: requestedCount }),
              pendingCount && t('{count} awaiting re-review', { count: pendingCount }),
              unreviewedCount && t('{count} awaiting review', { count: unreviewedCount }),
            ].filter(Boolean).join(' · ')}</small>
            <ul aria-label={t('Review activity')}>
              {events.slice(-5).reverse().map((event) => <li key={event.id}>
                <span className={`review-event-kind ${event.kind}`}>{event.kind === 'approve' ? t('Approved') : t('Change requested')}</span>
                <span>{event.kind === 'request' && <b>{event.component} · </b>}{event.text}</span>
              </li>)}
            </ul>
          </div>}
          {invite.allowComments && <>
            <label className="review-invite-label" htmlFor="review-invite-message">{t('Your feedback')}</label>
            <textarea
              id="review-invite-message"
              value={text}
              maxLength={2000 - prefix.length}
              rows={4}
              placeholder={t('Describe a question or requested change…')}
              onChange={(event) => { setText(event.target.value); setSendError(''); }}
            />
            {!reading && <>
            <div className="review-invite-side" role="group" aria-label={t('Capture side')}>
              {(['head', 'base'] as const).map((captureSide) => <button
                key={captureSide}
                type="button"
                className={`seg-btn ${side === captureSide ? 'active' : ''}`}
                aria-pressed={side === captureSide}
                onClick={() => selectSide(captureSide)}
              >{captureSide === 'head' ? t('After') : t('Before')}</button>)}
            </div>
            {canMarkCapture && <div className="review-capture-help">
              <span>{t('Click to drop a pin or drag to mark an area.')}</span>
              <button type="button" className="action-btn" disabled={!region} onClick={() => setRegion(undefined)}>
                {t('Clear mark')}
              </button>
            </div>}
            {selectedCapture && captureMatchesReport && !imageUnavailable && <div
              className={`review-capture ${canMarkCapture ? 'markable' : ''}`}
              onPointerDown={handleCapturePointer}
              onPointerMove={handleCapturePointer}
              onPointerUp={handleCapturePointer}
              onPointerCancel={() => {
                if (drag.current) setRegion(drag.current.previous);
                drag.current = null;
              }}
            >
              <img src={selectedCapture} alt={t('{side} preview capture', { side: side === 'head' ? t('After') : t('Before') })} onError={() => setImageUnavailable(true)} />
              {region && <CaptureMark region={region} />}
            </div>}
            {!captureMatchesReport && <p className="review-invite-note">{t('Capture marking is unavailable because the report revisions do not match this invitation.')}</p>}
            {captureMatchesReport && !selectedCapture && <p className="review-invite-note">{t('No saved capture is available for this story. You can still send a general request.')}</p>}
            </>}
          </>}
          {sendError && <p className="review-invite-error" role="alert">{sendError}</p>}
          <div className="review-invite-actions">
            {invite.allowComments && <button type="button" className="action-btn primary" disabled={submitting || !text.trim()} onClick={() => void send('request')}><Send size={14} />{t('Send request')}</button>}
          </div>
          <p className="review-invite-expiry">{invite.expiresAt
            ? t('Valid until {date} or until the pull request closes, whichever comes first.', { date: new Date(invite.expiresAt).toLocaleString() })
            : t('Valid while the pull request remains open.')}</p>
        </>}
    </dialog>}
  </>;
};
