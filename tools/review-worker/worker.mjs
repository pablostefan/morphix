import { timingSafeEqual } from 'node:crypto';
import { Buffer } from 'node:buffer';

const sha = /^[0-9a-f]{40}$/;
const encoder = new TextEncoder();
const assert = (condition, status = 400) => {
  if (!condition) throw new Response(null, { status });
};

async function readJson(request, limit = 16384) {
  assert(request.headers.get('content-type')?.split(';')[0] === 'application/json', 415);
  assert(request.body);
  const reader = request.body.getReader();
  const chunks = [];
  let size = 0;
  while (true) {
    const { done, value } = await reader.read();
    if (done) break;
    size += value.byteLength;
    assert(size <= limit, 413);
    chunks.push(value);
  }
  try {
    const data = JSON.parse(Buffer.concat(chunks).toString());
    assert(data && typeof data === 'object');
    return data;
  } catch {
    throw new Response(null, { status: 400 });
  }
}

async function hmac(secret) {
  assert(secret?.length >= 32, 503);
  return crypto.subtle.importKey('raw', encoder.encode(secret),
    { name: 'HMAC', hash: 'SHA-256' }, false, ['sign', 'verify']);
}

async function verifyInvite(token, key, env) {
  const parts = token.split('.');
  assert(parts.length === 2 && /^[\w-]+\.[\w-]+$/.test(token), 401);
  const [payload, signature] = parts;
  assert(await crypto.subtle.verify('HMAC', key,
    Buffer.from(signature, 'base64url'), encoder.encode(payload)), 401);
  const invite = JSON.parse(Buffer.from(payload, 'base64url').toString());
  assert(invite.repo === env.REPOSITORY && invite.root === env.PREVIEW_ROOT &&
    (invite.expiresAt === null || Date.parse(invite.expiresAt) > Date.now()) &&
    !env.REVOKED_INVITES?.split(/[\s,]+/).includes(invite.id), 401);
  return invite;
}

async function github(env, path, body, method) {
  const endpoint = path === '/graphql' ? path : '/repos/' + env.REPOSITORY + path;
  const result = await fetch('https://api.github.com' + endpoint, {
    method: method ?? (body ? 'POST' : 'GET'),
    redirect: 'error',
    headers: {
      Authorization: 'Bearer ' + env.GITHUB_TOKEN,
      'User-Agent': 'Morphix-Review',
      Accept: 'application/vnd.github+json',
      'Content-Type': 'application/json',
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  assert(result.ok, result.status === 429 ? 429 : 502);
  return result.json();
}

function slug(branch) {
  const value = branch.toLowerCase().replace(/[^a-z0-9._-]/g, '-');
  return /^[_.]/.test(value) || value === 'assets' ? 'b-' + value : value;
}

export async function pullState(env, pr) {
  // The last reopening identifies this open period even if nobody accessed
  // the link while the PR was closed. Read it and both commits together.
  const [owner, name] = env.REPOSITORY.split('/');
  const result = await github(env, '/graphql', {
    query: `query ReviewState($owner: String!, $name: String!, $pr: Int!) {
      repository(owner: $owner, name: $name) {
        pullRequest(number: $pr) {
          id state updatedAt headRefName baseRefName headRefOid baseRefOid
          baseRef { target { oid } }
          headRepository { nameWithOwner }
          baseRepository { nameWithOwner }
          timelineItems(last: 1, itemTypes: [REOPENED_EVENT]) {
            nodes { ... on ReopenedEvent { id createdAt } }
          }
        }
      }
    }`,
    variables: { owner, name, pr },
  });
  const pull = result.data?.repository?.pullRequest;
  assert(!result.errors?.length && pull?.id && pull.state, 502);
  assert(['OPEN', 'CLOSED', 'MERGED'].includes(pull.state), 502);
  const nodes = pull.timelineItems?.nodes;
  assert(Array.isArray(nodes) && (nodes.length === 0 || (nodes[0]?.id &&
    Number.isFinite(Date.parse(nodes[0].createdAt)))), 502);
  return { pull, cycle: nodes[0]?.id ?? pull.id, cycleAt: nodes[0]?.createdAt ?? null };
}

async function revisions(env, pr) {
  const { pull, cycle, cycleAt } = await pullState(env, pr);
  assert(pull.state === 'OPEN', 410);
  assert(pull.headRepository?.nameWithOwner === env.REPOSITORY &&
    pull.baseRepository?.nameWithOwner === env.REPOSITORY &&
    sha.test(pull.headRefOid) && sha.test(pull.baseRefOid), 409);
  // The base preview is built from the tip of the base branch. A PR whose base advanced
  // keeps the old `baseRefOid`, so prefer the live tip when GitHub provides it.
  const baseOid = pull.baseRef?.target?.oid ?? pull.baseRefOid;
  assert(sha.test(baseOid), 409);
  const baseSlug = slug(pull.baseRefName);
  const headSlug = slug(pull.headRefName);
  assert(baseSlug !== headSlug, 409);
  return {
    cycle, cycleAt,
    base: baseSlug, head: headSlug, baseSha: baseOid, headSha: pull.headRefOid,
    baseUrl: env.PREVIEW_ROOT + baseSlug + '/', headUrl: env.PREVIEW_ROOT + headSlug + '/',
  };
}

function reviewUrl(origin, invite) {
  const url = new URL(origin);
  const { repo, pr, base, head, baseUrl, headUrl, baseSha, headSha } = invite;
  url.search = new URLSearchParams({
    compare: '1', repo, pr, base, head, baseUrl, headUrl,
    ...(headSha && baseSha ? { vbase: baseSha, vhead: headSha } : {}),
  });
  return url;
}

function authorizeSecret(token, admin) {
  assert(admin?.length >= 32, 503);
  const supplied = encoder.encode(token);
  const expected = encoder.encode(admin);
  assert(supplied.length === expected.length && timingSafeEqual(supplied, expected), 401);
}

async function issue(request, env, token, key) {
  authorizeSecret(token, env.MORPHIX_INVITE_SECRET);
  const { repo, pr, expiresIn = null, allowComments, allowApproval, role = 'reviewer' } = await readJson(request);
  assert(repo === env.REPOSITORY && Number.isSafeInteger(pr) && pr > 0 &&
    (expiresIn === null || (Number.isInteger(expiresIn) && expiresIn > 0 && expiresIn <= 30 * 86400)) &&
    typeof allowComments === 'boolean' && typeof allowApproval === 'boolean' &&
    (allowComments || allowApproval) && roles.includes(role) &&
    (role === 'reviewer' || (allowComments && !allowApproval)));
  const { cycle, base, head, baseUrl, headUrl } = await revisions(env, pr);
  const id = crypto.randomUUID();
  const expiresAt = expiresIn === null ? null : new Date(Date.now() + expiresIn * 1000).toISOString();
  const invite = { repo, pr, cycle, base, head, baseUrl, headUrl, root: env.PREVIEW_ROOT, id, expiresAt, allowComments, allowApproval, ...(role === 'reviewer' ? {} : { role }) };
  const payload = Buffer.from(JSON.stringify(invite)).toString('base64url');
  const sig = await crypto.subtle.sign('HMAC', key, encoder.encode(payload));
  const url = reviewUrl(new URL(env.STUDIO_PATH ?? '/', request.url), invite);
  url.hash = 'review=' + payload + '.' + Buffer.from(sig).toString('base64url');
  return Response.json({ id, expiresAt, role, url: url.href }, { status: 201 });
}

const lifecycle = ['reply', 'fix', 'resolve', 'reopen'];
const roles = ['reviewer', 'developer'];
const roleLabel = { reviewer: 'Revisão', developer: 'Desenvolvimento' };
const controlChars = /[\x00-\x1f\x7f]/;

// Person-declared name. It is never verified and never used for authorization.
function cleanName(value) {
  assert(typeof value === 'string');
  const name = value.trim().replace(/\s+/g, ' ');
  assert(name.length > 0 && name.length <= 60 && !controlChars.test(name));
  return name;
}

// `stored` marks data read back from a comment: it keeps the worker-owned fields.
function eventData(data, invite, stored = false) {
  const { kind, text, component, story, side, region, headSha, baseSha } = data;
  assert(headSha === invite.headSha && baseSha === invite.baseSha, 409);
  assert(['request', 'approve', ...lifecycle].includes(kind) && ['base', 'head'].includes(side));
  const needsText = kind === 'request' || kind === 'reply' || kind === 'reopen';
  assert(typeof text === 'string' && text.length <= 2000 && (!needsText || text.trim()));
  assert([component, story].every(value => typeof value === 'string' &&
    value.trim() && value.length <= 200 && !/[\x00-\x1f]/.test(value)));
  const event = { repo: invite.repo, pr: invite.pr, headSha, baseSha, kind, text, component, story, side };
  if (kind === 'approve') event.cycle = invite.cycle;
  if (lifecycle.includes(kind)) {
    assert(typeof data.target === 'string' && /^\d{1,15}$/.test(data.target));
    event.target = data.target;
  }
  if (data.theme !== undefined) {
    assert(['light', 'dark'].includes(data.theme));
    event.theme = data.theme;
  }
  if (data.topic !== undefined) {
    assert(kind === 'request' && data.topic === 'a11y');
    event.topic = data.topic;
  }
  if (kind === 'request' && !stored) assert(data.name !== undefined);
  if (data.name !== undefined) event.name = cleanName(data.name);
  if (stored) {
    // Written only by the worker, from the verified invite.
    if (data.role !== undefined) {
      assert(roles.includes(data.role));
      event.role = data.role;
    }
    if (data.by !== undefined) {
      assert(/^[0-9a-f]{8}$/.test(data.by));
      event.by = data.by;
    }
    if (data.evidence !== undefined) {
      const { sha256, bytes } = data.evidence ?? {};
      assert(kind === 'request' && /^[0-9a-f]{64}$/.test(sha256) &&
        Number.isSafeInteger(bytes) && bytes > 0 && bytes <= evidenceLimit);
      event.evidence = { sha256, bytes };
    }
  }
  if (region !== undefined) {
    assert(kind === 'request' && region && component);
    const { x, y, width, height } = region;
    assert([x, y, width, height].every(n => Number.isFinite(n) && n >= 0 && n <= 1) &&
      ((width === 0 && height === 0) || (width > 0 && height > 0)) &&
      x + width <= 1 && y + height <= 1);
    event.region = { x, y, width, height };
  }
  return event;
}

const evidenceLimit = 3 * 1024 * 1024;

async function shortId(id) {
  const digest = await crypto.subtle.digest('SHA-256', encoder.encode('morphix-invite:' + id));
  return Buffer.from(digest).toString('hex').slice(0, 8);
}

const titles = {
  request: '### Morphix · Ajuste solicitado',
  approve: '### Morphix · Aprovação visual',
  reply: '### Morphix · Resposta',
  fix: '### Morphix · Correção disponível para validar',
  resolve: '### Morphix · Solicitação resolvida',
  reopen: '### Morphix · Solicitação reaberta',
};

function commentBody(origin, invite, event, pull = '') {
  const url = reviewUrl(origin, invite);
  url.searchParams.set('component', event.component);
  url.searchParams.set('story', event.story);
  if (event.theme) url.searchParams.set('theme', event.theme);
  if (event.region) url.searchParams.set('mode', 'diff');
  const lines = [
    titles[event.kind],
    'Revisão sem identidade verificada. Não altera a aprovação técnica.',
    'Antes `' + invite.baseSha + '` → Depois `' + invite.headSha + '`',
    '[Abrir comparação](' + url.href + ') · ' + (event.side === 'head' ? 'Depois' : 'Antes'),
  ];
  if (event.target) {
    lines.push('Sobre a solicitação [#' + event.target + '](' + pull + '#issuecomment-' + event.target + ')');
  }
  if (event.role) {
    lines.push('Autoria: ' + roleLabel[event.role] +
      (event.name ? ' · `' + event.name.replace(/`/g, "'") + '` (nome informado, não verificado)' : ''));
  }
  if (event.region) {
    const { x, y, width, height } = event.region;
    const percent = n => (100 * n).toFixed(1) + '%';
    if (width === 0 && height === 0) {
      lines.push('Ponto (x, y) ' + [x,y].map(percent).join(', '));
    } else {
      lines.push('Posição (x, y) ' + [x,y].map(percent).join(', ') +
        ' · Tamanho ' + [width,height].map(percent).join(' × '));
    }
  }
  const context = [event.component, event.story].filter(Boolean).join(' / ');
  // Indent every line, including CR-only line breaks, to keep Markdown inert.
  lines.push([context, event.text].filter(Boolean).join('\n').split(/\r\n?|\n/)
    .map(line => '    ' + line).join('\n'));
  lines.push('<!-- morphix-review-v1:' + Buffer.from(JSON.stringify(event)).toString('base64') + ' -->');
  return lines.join('\n\n');
}

const summaryMarker = '<!-- morphix-review-summary-v1 -->';

// Lifecycle: open -> awaiting (fix) -> resolved; reopen returns to open.
// A new commit never changes a status. Invalid transitions are ignored.
const transitions = {
  fix: { open: 'awaiting' },
  resolve: { open: 'resolved', awaiting: 'resolved' },
  reopen: { awaiting: 'open', resolved: 'open' },
};

const isA11y = event => event.topic === 'a11y' ||
  /^(Accessibility|Acessibilidade) · VoiceOver/.test(event.text);

function buildThreads(items, invite) {
  const byId = new Map();
  for (const item of items) {
    const { event } = item;
    const author = { role: event.role ?? 'reviewer', ...(event.name ? { name: event.name } : {}), ...(event.by ? { by: event.by } : {}) };
    if (event.kind === 'request') {
      byId.set(item.id, {
        id: item.id, status: 'open', component: event.component, story: event.story, side: event.side,
        ...(event.theme ? { theme: event.theme } : {}), ...(event.region ? { region: event.region } : {}),
        ...(event.evidence ? { evidence: event.evidence } : {}),
        ...(isA11y(event) ? { topic: 'a11y' } : {}),
        text: event.text, headSha: event.headSha, baseSha: event.baseSha,
        stale: event.headSha !== invite.headSha || event.baseSha !== invite.baseSha,
        author, createdAt: item.createdAt, updatedAt: item.createdAt, messages: [],
      });
    } else if (lifecycle.includes(event.kind)) {
      const thread = byId.get(event.target);
      if (!thread) continue;
      thread.messages.push({ id: item.id, kind: event.kind, text: event.text, author,
        headSha: event.headSha, baseSha: event.baseSha, createdAt: item.createdAt });
      thread.updatedAt = item.createdAt;
      const next = transitions[event.kind]?.[thread.status];
      if (next) thread.status = next;
    }
  }
  return [...byId.values()];
}

async function history(env, path, invite) {
  const events = [];
  const items = [];
  const previousRequestComponents = [];
  const seenPreviousComponents = new Set();
  let summaryId = null;
  for (let page = 1; page <= 20; page++) {
    const comments = await github(env, path + '?per_page=100&page=' + page);
    for (const comment of comments) {
      if (comment.user?.login !== env.MORPHIX_REVIEW_BOT) continue;
      if (comment.body?.endsWith(summaryMarker) && summaryId === null) summaryId = comment.id;
      const marker = comment.body?.match(/<!-- morphix-review-v1:([A-Za-z0-9+/=]+) -->$/);
      if (!marker) continue;
      try {
        const data = JSON.parse(Buffer.from(marker[1], 'base64').toString());
        if (data.repo !== invite.repo || data.pr !== invite.pr) continue;
        const createdAt = Date.parse(comment.created_at);
        if (!Number.isFinite(createdAt) ||
          (invite.cycleAt && createdAt <= Date.parse(invite.cycleAt))) continue;
        if (data.kind === 'approve' && data.cycle !== invite.cycle) continue;
        const sameVersion = data.headSha === invite.headSha && data.baseSha === invite.baseSha;
        if (data.kind === 'approve' && !sameVersion) continue;
        assert(sha.test(data.headSha) && sha.test(data.baseSha));
        const historical = sameVersion ? invite : { ...invite, headSha: data.headSha, baseSha: data.baseSha };
        const event = eventData(data, historical, true);
        const id = String(comment.id);
        if (event.kind === 'request' || lifecycle.includes(event.kind)) {
          items.push({ id, createdAt: comment.created_at, event });
        }
        if (event.kind === 'request' && !sameVersion) {
          if (!seenPreviousComponents.has(event.component)) {
            seenPreviousComponents.add(event.component);
            previousRequestComponents.push(event.component);
          }
          continue;
        }
        if (event.kind === 'request' || event.kind === 'approve') {
          events.push({ ...event, id, createdAt: comment.created_at });
        }
      } catch { /* Ignore unrelated, malformed or outdated comments. */ }
    }
    if (comments.length < 100) return { events, previousRequestComponents, items, summaryId };
  }
  throw new Response(null, { status: 502 });
}

function summaryBody(origin, invite, threads, pull) {
  const count = status => threads.filter(thread => thread.status === status).length;
  const a11y = threads.filter(thread => thread.topic === 'a11y');
  const lines = [
    '### Morphix · Resumo da revisão visual',
    'Revisão por convite, sem identidade verificada. Não altera a aprovação técnica. Atualizado a cada mudança.',
    '| Solicitações | Pendentes | Para validar | Resolvidas |\n| --- | --- | --- | --- |\n| ' +
      [threads.length, count('open'), count('awaiting'), count('resolved')].join(' | ') + ' |',
  ];
  if (a11y.length) {
    lines.push('Acessibilidade: ' + a11y.length + ' (' + a11y.filter(thread => thread.status !== 'resolved').length + ' em aberto)');
  }
  const unresolved = threads.filter(thread => thread.status !== 'resolved');
  const components = new Map();
  for (const thread of unresolved) components.set(thread.component, (components.get(thread.component) ?? 0) + 1);
  if (components.size) {
    const shown = [...components].slice(0, 15).map(([name, n]) => '`' + name.replace(/`/g, "'") + '` (' + n + ')');
    lines.push('Componentes com pendências: ' + shown.join(', ') +
      (components.size > 15 ? ' e mais ' + (components.size - 15) : ''));
  }
  const label = { open: 'pendente', awaiting: 'para validar' };
  const rows = unresolved.slice(0, 20).map(thread => {
    const url = reviewUrl(origin, invite);
    url.searchParams.set('component', thread.component);
    url.searchParams.set('story', thread.story);
    if (thread.theme) url.searchParams.set('theme', thread.theme);
    const text = thread.text.replace(/\s+/g, ' ').replace(/`/g, "'").slice(0, 80);
    return '- ' + label[thread.status] + ' · [' + thread.component.replace(/[\[\]`]/g, '') + '](' + pull + '#issuecomment-' + thread.id + ') · `' + text + '`' +
      ' · [Abrir comparação](' + url.href + ')';
  });
  if (rows.length) lines.push(rows.join('\n') + (unresolved.length > 20 ? '\n- e mais ' + (unresolved.length - 20) : ''));
  lines.push(summaryMarker);
  return lines.join('\n\n');
}

// Best effort: the decision comment is already published when this runs.
async function updateSummary(env, path, origin, invite, items, summaryId) {
  try {
    const pull = 'https://github.com/' + env.REPOSITORY + '/pull/' + invite.pr;
    const body = summaryBody(origin, invite, buildThreads(items, invite), pull);
    if (summaryId) await github(env, '/issues/comments/' + summaryId, { body }, 'PATCH');
    else await github(env, path, { body });
    return 'updated';
  } catch (error) {
    console.warn('review_summary_failed', error instanceof Response ? error.status : error?.statusCode ?? 'storage error');
    return 'failed';
  }
}

// Evidence storage is pluggable. An adapter is `{ put(key, bytes), get(key) -> ReadableStream | null }`.
// Both Azure Blob Storage and the optional R2 binding expose this interface.
function evidenceStore(env) {
  if (env.EVIDENCE) {
    return {
      put: (key, bytes) => env.EVIDENCE.put(key, bytes, { httpMetadata: { contentType: 'image/png' } }),
      get: async key => (await env.EVIDENCE.get(key))?.body ?? null,
    };
  }
  return null;
}

// Keep the capture the reviewer marked: the preview branch is overwritten by later commits.
async function storeEvidence(env, invite, side, capture, expectedSha) {
  const store = evidenceStore(env);
  if (!store || capture === undefined) return { status: 'skipped' };
  try {
    assert(typeof capture === 'string' && /^(?!.*\.\.)(?!\/)[\w./-]{1,300}\.png$/.test(capture));
    const base = side === 'head' ? invite.headUrl : invite.baseUrl;
    const response = await fetch(new URL(capture, base).href + '?v=' + expectedSha, {
      redirect: 'error', cache: 'no-store',
    });
    assert(response.ok && response.headers.get('content-type')?.startsWith('image/png'));
    const reader = response.body.getReader();
    const chunks = [];
    let size = 0;
    for (;;) {
      const { done, value } = await reader.read();
      if (done) break;
      size += value.byteLength;
      assert(size <= evidenceLimit, 413);
      chunks.push(value);
    }
    const bytes = Buffer.concat(chunks);
    assert(bytes.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])));
    const sha256 = Buffer.from(await crypto.subtle.digest('SHA-256', bytes)).toString('hex');
    await store.put(evidenceKey(env, invite, sha256), bytes);
    return { status: 'stored', evidence: { sha256, bytes: bytes.length } };
  } catch (error) {
    console.warn('review_evidence_failed', error instanceof Response ? error.status : error?.statusCode ?? 'storage error');
    return { status: 'failed' };
  }
}

export const evidencePrefix = (repo, pr) => 'evidence/' + repo + '/' + pr + '/';
export const cycleFolder = cycle => Buffer.from(cycle).toString('base64url') + '/';
// Preserve the existing R2 layout. Only the Azure cleanup adapter scopes keys by cycle.
const evidenceKey = (env, invite, sha256) =>
  evidencePrefix(invite.repo, invite.pr) + (env.EVIDENCE.cleanup ? cycleFolder(invite.cycle) : '') + sha256 + '.png';

// Branch URLs are mutable. Refuse to record a decision on replaced or missing builds.
async function checkPreview(base, expectedSha) {
  const response = await fetch(base + 'morphix_manifest.json?v=' + expectedSha, {
    redirect: 'error', cache: 'no-store',
  });
  assert(response.ok, 409);
  const manifest = await readJson(response, 8 * 1024 * 1024);
  assert(manifest.build?.sha === expectedSha, 409);
}

async function api(request, env, url) {
  assert(env.GITHUB_TOKEN && env.MORPHIX_REVIEW_BOT && env.MORPHIX_SIGNING_SECRET !== env.MORPHIX_INVITE_SECRET, 503);
  assert(!request.headers.has('Origin') || request.headers.get('Origin') === url.origin, 403);
  if (url.pathname === '/api/review/requests' && request.method === 'POST') {
    assert(env.MORPHIX_PUBLIC_REQUESTS === 'true', 404);
    // Browser submissions must come from the review app's own origin. The route
    // is intentionally public, but it cannot perform lifecycle or approval actions.
    assert(request.headers.get('Origin') === url.origin, 403);
    const submission = await readJson(request);
    assert(submission.kind === 'request', 403);
    assert(submission.repo === env.REPOSITORY && Number.isSafeInteger(submission.pr) && submission.pr > 0);
    cleanName(submission.name);
    assert((await env.REQUESTS.limit({ key: 'PUBLIC_REQUEST:' + submission.repo + ':' + submission.pr })).success, 429);
    const current = await revisions(env, submission.pr);
    const invite = {
      repo: submission.repo, pr: submission.pr, ...current,
      root: env.PREVIEW_ROOT, role: 'reviewer', allowComments: true,
      allowApproval: false, expiresAt: null,
    };
    const event = eventData(submission, invite);
    event.role = 'reviewer';
    const path = '/issues/' + invite.pr + '/comments';
    const history_ = await history(env, path, invite);
    await Promise.all([checkPreview(invite.baseUrl, invite.baseSha), checkPreview(invite.headUrl, invite.headSha)]);
    const stored = await storeEvidence(env, invite, event.side, submission.capture,
      event.side === 'head' ? invite.headSha : invite.baseSha);
    if (stored.evidence) event.evidence = stored.evidence;
    const pull = 'https://github.com/' + env.REPOSITORY + '/pull/' + invite.pr;
    const studioOrigin = url.origin + (env.STUDIO_PATH ?? '/');
    const comment = await github(env, path, { body: commentBody(studioOrigin, invite, event, pull) });
    const items = [...history_.items, { id: String(comment.id), createdAt: comment.created_at ?? new Date().toISOString(), event }];
    const summary = await updateSummary(env, path, studioOrigin, invite, items, history_.summaryId);
    return Response.json({ id: String(comment.id), evidence: stored.status, summary }, { status: 201 });
  }
  const token = request.headers.get('Authorization')?.match(/^Bearer (\S+)$/)?.[1];
  assert(token && token.length <= 8192, 401);
  if (url.pathname === '/api/evidence/cleanup' && request.method === 'POST') {
    assert(env.EVIDENCE?.cleanup, 404);
    const secret = env.MORPHIX_CLEANUP_SECRET;
    assert(secret !== env.MORPHIX_INVITE_SECRET && secret !== env.MORPHIX_SIGNING_SECRET, 503);
    authorizeSecret(token, secret);
    const { repo, pr } = await readJson(request);
    assert(repo === env.REPOSITORY && Number.isSafeInteger(pr) && pr > 0);
    return Response.json(await env.EVIDENCE.cleanup(pr));
  }
  const key = await hmac(env.MORPHIX_SIGNING_SECRET);
  if (url.pathname === '/api/invites' && request.method === 'POST') return issue(request, env, token, key);
  const evidencePath = url.pathname.match(/^\/api\/evidence\/([0-9a-f]{64})$/);
  assert((url.pathname === '/api/review' && ['GET', 'POST'].includes(request.method)) ||
    (evidencePath && request.method === 'GET'), 404);
  const grant = await verifyInvite(token, key, env);
  const { pr, repo, allowComments, allowApproval, expiresAt } = grant;
  const role = grant.role ?? 'reviewer';
  const path = '/issues/' + pr + '/comments';
  assert((await env.REQUESTS.limit({ key: (evidencePath ? 'EVIDENCE' : request.method) + ':' + grant.id })).success, 429);
  const submission = request.method === 'POST' ? await readJson(request) : null;
  const current = await revisions(env, pr);
  assert(current.cycle === grant.cycle, 410);
  assert(current.headUrl === grant.headUrl && current.baseUrl === grant.baseUrl, 409);
  const invite = { ...grant, ...current };
  const { headSha, baseSha, headUrl, baseUrl } = current;
  if (evidencePath) {
    const store = evidenceStore(env);
    assert(store, 404);
    const body = await store.get(evidenceKey(env, invite, evidencePath[1]));
    assert(body, 404);
    return new Response(body, { headers: {
      'Content-Type': 'image/png', 'Content-Disposition': 'inline',
      'Content-Security-Policy': "default-src 'none'; sandbox",
    } });
  }
  const evidence = Boolean(evidenceStore(env));
  const history_ = await history(env, path, invite);
  if (submission) {
    const kind = submission.kind;
    if (lifecycle.includes(kind)) {
      const target = history_.items.length
        ? buildThreads(history_.items, invite).find(thread => thread.id === submission.target) : undefined;
      assert(target, 404);
      if (submission.lastId !== undefined) {
        assert(submission.lastId === (target.messages.at(-1)?.id ?? target.id), 409);
      }
      // Context always comes from the original request, never from the client.
      Object.assign(submission, { component: target.component, story: target.story, side: target.side });
      const allowed = { reply: true, fix: role === 'developer', resolve: role === 'reviewer', reopen: role === 'reviewer' };
      assert(allowComments && allowed[kind], 403);
      assert(kind === 'reply' || transitions[kind][target.status], 422);
    } else {
      assert(role === 'reviewer', 403);
    }
    const event = eventData(submission, invite);
    assert(event.kind === 'approve' ? allowApproval : allowComments, 403);
    const pending = [];
    if (event.kind !== 'reply') pending.push(checkPreview(baseUrl, baseSha), checkPreview(headUrl, headSha));
    await Promise.all(pending);
    assert(expiresAt === null || Date.parse(expiresAt) > Date.now(), 401);
    event.role = role;
    event.by = await shortId(grant.id);
    let stored = { status: 'skipped' };
    if (event.kind === 'request') {
      stored = await storeEvidence(env, invite, event.side, submission.capture,
        event.side === 'head' ? headSha : baseSha);
      if (stored.evidence) event.evidence = stored.evidence;
    }
    const pull = 'https://github.com/' + env.REPOSITORY + '/pull/' + pr;
    const comment = await github(env, path, { body: commentBody(url.origin + (env.STUDIO_PATH ?? '/'), invite, event, pull) });
    let summary = 'skipped';
    if (event.kind !== 'approve') {
      const items = [...history_.items, { id: String(comment.id), createdAt: comment.created_at ?? new Date().toISOString(), event }];
      summary = await updateSummary(env, path, url.origin + (env.STUDIO_PATH ?? '/'), invite, items, history_.summaryId);
    }
    return Response.json({ id: String(comment.id), evidence: stored.status, summary }, { status: 201 });
  }
  const { items, summaryId: _summaryId, ...reviewHistory } = history_;
  return Response.json({ repo, pr, headSha, baseSha, headUrl, baseUrl, allowComments,
    allowApproval, expiresAt, role, evidence, threads: buildThreads(items, invite), ...reviewHistory });
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    let response;
    try {
      const root = new URL(env.PREVIEW_ROOT);
      assert(root.protocol === 'https:' && root.origin !== url.origin &&
        !root.username && !root.password && !root.search && !root.hash && root.pathname.endsWith('/'), 503);
      if (url.pathname.startsWith('/api/')) {
        response = await api(request, env, url);
      } else if (url.pathname === '/morphix-branches.json') {
        // Invitation URLs supply both branches explicitly. There is no local catalog.
        response = Response.json({ branches: [] });
      } else {
        const asset = await env.ASSETS.fetch(request);
        response = new Response(asset.body, asset);
        response.headers.set('Content-Security-Policy', "default-src 'self'; script-src 'self'; " +
          "base-uri 'none'; object-src 'none'; frame-ancestors 'none'; frame-src " + root.origin +
          "; connect-src 'self' " + root.origin + "; img-src 'self' data: blob: " + root.origin +
          "; style-src 'self' 'unsafe-inline' https://fonts.googleapis.com; font-src 'self' https://fonts.gstatic.com");
      }
    } catch (error) {
      response = error instanceof Response ? error : new Response(null, { status: 502 });
    }
    response.headers.set('Referrer-Policy', 'no-referrer');
    response.headers.set('X-Content-Type-Options', 'nosniff');
    response.headers.set('Cache-Control', 'no-store');
    return response;
  },
};
