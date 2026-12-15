import React, { useEffect, useMemo, useState } from 'react';
import { Check, ChevronLeft, RotateCcw, Send, Wrench } from 'lucide-react';
import { useT } from '../lib/i18n';
import {
  fetchEvidenceImage,
  postReviewInvite,
  reviewInviteErrorMessage,
  ReviewInviteHttpError,
  type ReviewInvite,
  type ReviewThread,
  type ThreadMessageKind,
} from '../lib/reviewInvite';
import {
  authorLabel,
  defaultFilter,
  filterThreads,
  nextStatus,
  threadActions,
  threadComponents,
  threadCounts,
  type ThreadAction,
  type ThreadFilter,
} from '../lib/reviewThreads';
import { readReviewDraft, draftPrefix } from '../lib/reviewDraft';
import { CaptureMark } from './ReviewCaptureMark';

interface Props {
  token: string;
  invite: ReviewInvite;
  setInvite: React.Dispatch<React.SetStateAction<ReviewInvite | null>>;
  /** Request opened from a comment or summary link. */
  linkedId: string | null;
  /** Component to show first when opening the request list. */
  initialComponent?: string;
  /** Component names shown in the menu, by id. */
  titles: Record<string, string>;
  /** Current capture of the After side, when it matches the invitation. */
  currentCapture: (thread: ReviewThread) => string | undefined;
  /** Capture of the thread's own version, usable only while it is still the current one. */
  sameVersionCapture: (thread: ReviewThread) => string | undefined;
  onNotify: (message: string) => void;
}

const NAME_KEY = 'morphix_review_name';
const shortSha = (sha: string) => sha.slice(0, 7);
/** `large_text` -> `large text`: no raw identifiers in the interface. */
const storyLabel = (story: string) => story.replace(/[_-]+/g, ' ').trim();
const when = (iso: string) => new Date(iso).toLocaleString(undefined, { dateStyle: 'medium', timeStyle: 'short' });

function useEvidence(token: string, thread: ReviewThread | undefined, enabled: boolean) {
  const [url, setUrl] = useState<{ id: string; src: string | null } | null>(null);
  const sha256 = thread?.evidence?.sha256;
  useEffect(() => {
    if (!enabled || !sha256 || !thread) return;
    let active = true;
    let created: string | null = null;
    void fetchEvidenceImage(token, sha256).then(src => {
      created = src;
      if (active) setUrl({ id: thread.id, src });
      else if (src) URL.revokeObjectURL(src);
    });
    return () => { active = false; if (created) URL.revokeObjectURL(created); };
  }, [token, sha256, thread, enabled]);
  return thread && url?.id === thread.id ? url.src : undefined;
}

export const ReviewThreadsPanel: React.FC<Props> = ({
  token, invite, setInvite, linkedId, initialComponent, titles, currentCapture, sameVersionCapture, onNotify,
}) => {
  const t = useT();
  const threads = useMemo(() => invite.threads ?? [], [invite.threads]);
  const role = invite.role ?? 'reviewer';
  const linked = threads.find(thread => thread.id === linkedId);
  const [status, setStatus] = useState<ThreadFilter>(linked?.status ?? defaultFilter(threads, initialComponent));
  const [component, setComponent] = useState(initialComponent ?? '');
  const [a11yOnly, setA11yOnly] = useState(false);
  const [selectedId, setSelectedId] = useState<string | null>(linked?.id ?? null);
  const [draft, setDraft] = useState<Awaited<ReturnType<typeof readReviewDraft>>>();
  const [text, setText] = useState('');
  const [name, setName] = useState(() => window.sessionStorage.getItem(NAME_KEY) ?? '');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');

  const counts = threadCounts(threads, component || undefined, a11yOnly);
  const visible = filterThreads(threads, { status, component: component || undefined, a11yOnly });
  const selected = threads.find(thread => thread.id === selectedId);
  const original = useEvidence(token, selected, Boolean(selected?.stale));

  const submit = async (kind: ThreadMessageKind) => {
    if (!selected || busy) return;
    const body = text.trim();
    if (body.startsWith(draftPrefix) || (draft && draft.kind !== kind)) {
      setError(t('Invalid or outdated draft. Ask for a new one.'));
      return;
    }
    if ((kind === 'reply' || kind === 'reopen') && !body) return;
    setBusy(true);
    setError('');
    const author = name.trim();
    try {
      if (draft) {
        const valid = await readReviewDraft(draft.raw, invite, selected).catch(() => null);
        if (!valid || valid.text !== body) {
          setError(t('Invalid or outdated draft. Ask for a new one.'));
          return;
        }
      }
      const result = await postReviewInvite(token, {
        kind, target: selected.id, lastId: selected.messages.at(-1)?.id ?? selected.id, text: body, component: selected.component, story: selected.story,
        side: selected.side, headSha: invite.headSha, baseSha: invite.baseSha,
        ...(author ? { name: author } : {}),
      });
      if (author) window.sessionStorage.setItem(NAME_KEY, author);
      const now = new Date().toISOString();
      setInvite(current => current ? {
        ...current,
        threads: (current.threads ?? []).map(thread => thread.id !== selected.id ? thread : {
          ...thread,
          status: nextStatus(thread.status, kind),
          updatedAt: now,
          messages: [...thread.messages, {
            id: result.id, kind, text: body, createdAt: now,
            author: { role, ...(author ? { name: author } : {}) },
            headSha: invite.headSha, baseSha: invite.baseSha,
          }],
        }),
      } : current);
      setDraft(undefined);
      setText('');
      if (kind !== 'reply') setStatus(nextStatus(selected.status, kind));
      onNotify(kind === 'reply' ? 'Reply sent.' : 'Request updated.');
    } catch (cause) {
      setError(t(cause instanceof ReviewInviteHttpError
        ? reviewInviteErrorMessage(cause.status)
        : 'Could not connect to the review service.'));
    } finally {
      setBusy(false);
    }
  };

  const filters: { id: ThreadFilter; label: string }[] = [
    { id: 'open', label: t('Pending') },
    { id: 'awaiting', label: t('To validate') },
    { id: 'resolved', label: t('Resolved') },
  ];
  const components = threadComponents(threads);

  if (selected) {
    const actions = threadActions(selected, role);
    const stage = currentCapture(selected);
    const sameVersion = !selected.stale ? sameVersionCapture(selected) : undefined;
    const originalSrc = selected.stale ? original : sameVersion;
    const actionLabel: Record<ThreadAction, string> = {
      fix: t('Fix available'), resolve: t('Resolve'), reopen: t('Reopen'),
    };
    const actionIcon: Record<ThreadAction, React.ReactNode> = {
      fix: <Wrench size={14} />, resolve: <Check size={14} />, reopen: <RotateCcw size={14} />,
    };
    return <section className="rt-detail" aria-label={t('Request')}>
      <button type="button" className="rt-back" disabled={busy} onClick={() => { setDraft(undefined); setSelectedId(null); setError(''); setText(''); }}>
        <ChevronLeft size={14} />{t('All requests')}
      </button>
      <h3>{titles[selected.component] ?? selected.component} · {storyLabel(selected.story)}</h3>
      <p className="rt-status"><span className={`rt-dot ${selected.status}`} aria-hidden="true" />
        {selected.status === 'open' ? t('Pending') : selected.status === 'awaiting' ? t('Fix available to validate') : t('Resolved')}
        {selected.topic === 'a11y' && <> · {t('Accessibility')}</>}
      </p>
      {(originalSrc || (selected.stale && stage)) && <div className={`rt-compare ${selected.stale && stage ? 'two' : ''}`}>
        {originalSrc && <figure>
          <div className="review-capture">
            <img src={originalSrc} alt={t('Original capture')} />
            {selected.region && <CaptureMark region={selected.region} />}
          </div>
          <figcaption>{selected.stale ? t('Original capture') : t('Current version')}</figcaption>
        </figure>}
        {selected.stale && stage && <figure>
          <div className="review-capture"><img src={stage} alt={t('Current capture')} /></div>
          <figcaption>{t('Current capture')}</figcaption>
        </figure>}
      </div>}
      {selected.stale && !originalSrc && <p className="rt-note">{t('The original image is not available. The request keeps the marked position and the version.')}</p>}
      {selected.stale && originalSrc && <p className="rt-note">{t('The mark stays saved even after new commits.')}</p>}
      <ol className="rt-messages" aria-label={t('Conversation')}>
        {[{ id: selected.id, kind: 'request' as const, text: selected.text, author: selected.author,
          headSha: selected.headSha, baseSha: selected.baseSha, createdAt: selected.createdAt },
        ...selected.messages].map(message => <li key={message.id} className={`rt-msg ${message.kind}`}>
          <header>
            <strong>{authorLabel(message.author) === 'name' ? message.author.name
              : message.author.role === 'developer' ? t('Development') : t('Reviewer')}</strong>
            <span title={t('version {sha}', { sha: shortSha(message.headSha) })}>{when(message.createdAt)}</span>
          </header>
          {message.kind === 'fix' && <p className="rt-event">{t('Marked the fix as available to validate.')}</p>}
          {message.kind === 'resolve' && <p className="rt-event">{t('Marked as resolved.')}</p>}
          {message.kind === 'reopen' && <p className="rt-event">{t('Reopened the request.')}</p>}
          {message.text && <p>{message.text}</p>}
        </li>)}
      </ol>
      {invite.allowComments && <>
        <label className="review-invite-label" htmlFor="rt-reply">{t('Reply')}</label>
        <textarea id="rt-reply" rows={3} maxLength={2000} value={text}
          disabled={busy} placeholder={role === 'developer' ? t('Write a reply or paste a Morphix draft…') : t('Write a reply…')}
          onPaste={event => {
            const raw = event.clipboardData.getData('text/plain').trim();
            if (!raw.startsWith(draftPrefix)) return;
            event.preventDefault();
            setBusy(true);
            void readReviewDraft(raw, invite, selected).then(parsed => {
              setDraft(parsed);
              setText(parsed.text);
              setError('');
            }).catch(() => setError(t('Invalid or outdated draft. Ask for a new one.')))
              .finally(() => setBusy(false));
          }}
          onChange={event => { setDraft(undefined); setText(event.target.value); setError(''); }} />
        {draft && <p role="status">{t('Review the draft before sending. Editing turns it into a manual reply.')}</p>}
        <input className="rt-name" type="text" maxLength={60} value={name} aria-label={t('Your name (optional)')}
          placeholder={t('Your name (optional)')} onChange={event => setName(event.target.value)} />
        {error && <p className="review-invite-error" role="alert">{error}</p>}
        <div className="rt-actions">
          <button type="button" className="action-btn" disabled={busy || draft?.kind === 'fix' || !text.trim()} onClick={() => void submit('reply')}>
            <Send size={14} />{t('Send reply')}
          </button>
          {actions.map(action => <button key={action} type="button"
            className={`action-btn ${action === 'resolve' ? 'rt-resolve' : ''}`}
            disabled={busy || draft?.kind === 'reply' || (action === 'reopen' && !text.trim())}
            title={action === 'reopen' ? t('Write why before reopening.') : undefined}
            onClick={() => void submit(action)}>
            {actionIcon[action]}{actionLabel[action]}
          </button>)}
        </div>
      </>}
    </section>;
  }

  return <section className="rt-list-view" aria-label={t('Requests')}>
    <div className="rt-seg" role="group" aria-label={t('Status')}>
      {filters.map(filter => <button key={filter.id} type="button" aria-pressed={status === filter.id}
        className={status === filter.id ? 'on' : ''} onClick={() => setStatus(filter.id)}>
        {filter.label}<em>{counts[filter.id]}</em>
      </button>)}
    </div>
    <div className="rt-filters">
      <select className="rt-select" aria-label={t('Component, page or flow')} value={component}
        onChange={event => {
          const nextComponent = event.target.value;
          setComponent(nextComponent);
          setStatus(defaultFilter(threads, nextComponent || undefined));
          setA11yOnly(false);
        }}>
        <option value="">{t('All components')}</option>
        {components.map(id => <option key={id} value={id}>{titles[id] ?? id}</option>)}
      </select>
      {counts.a11y > 0 && <button type="button" className={`rt-chip ${a11yOnly ? 'on' : ''}`} aria-pressed={a11yOnly}
        onClick={() => setA11yOnly(value => !value)}>{t('Accessibility')} · {counts.a11y}</button>}
    </div>
    {visible.length === 0
      ? <p className="rt-empty">{status === 'open' ? t('No pending requests.') : status === 'awaiting' ? t('Nothing to validate.') : t('No resolved requests yet.')}</p>
      : <ul className="rt-list">
        {visible.map(thread => <li key={thread.id}>
          <button type="button" className="rt-row" onClick={() => setSelectedId(thread.id)}>
            <span className={`rt-dot ${thread.status}`} aria-hidden="true" />
            <span className="rt-row-main">
              <b>{titles[thread.component] ?? thread.component} · {storyLabel(thread.story)}</b>
              <span>{thread.text}</span>
            </span>
            <small>{new Date(thread.updatedAt).toLocaleDateString(undefined, { day: 'numeric', month: 'short' })}</small>
          </button>
        </li>)}
      </ul>}
  </section>;
};
