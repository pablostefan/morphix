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

async function github(env, path, body) {
  const endpoint = path === '/graphql' ? path : '/repos/' + env.REPOSITORY + path;
  const result = await fetch('https://api.github.com' + endpoint, {
    method: body ? 'POST' : 'GET',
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

async function revisions(env, pr) {
  // The last reopening identifies this open period even if nobody accessed
  // the link while the PR was closed. Read it and both commits together.
  const [owner, name] = env.REPOSITORY.split('/');
  const result = await github(env, '/graphql', {
    query: `query ReviewState($owner: String!, $name: String!, $pr: Int!) {
      repository(owner: $owner, name: $name) {
        pullRequest(number: $pr) {
          id state headRefName baseRefName headRefOid baseRefOid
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
  assert(pull.state === 'OPEN', 410);
  const nodes = pull.timelineItems?.nodes;
  assert(Array.isArray(nodes) && (nodes.length === 0 || (nodes[0]?.id &&
    Number.isFinite(Date.parse(nodes[0].createdAt)))), 502);
  assert(pull.headRepository?.nameWithOwner === env.REPOSITORY &&
    pull.baseRepository?.nameWithOwner === env.REPOSITORY &&
    sha.test(pull.headRefOid) && sha.test(pull.baseRefOid), 409);
  const baseSlug = slug(pull.baseRefName);
  const headSlug = slug(pull.headRefName);
  assert(baseSlug !== headSlug, 409);
  return {
    cycle: nodes[0]?.id ?? pull.id, cycleAt: nodes[0]?.createdAt ?? null,
    base: baseSlug, head: headSlug, baseSha: pull.baseRefOid, headSha: pull.headRefOid,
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

async function issue(request, env, token, key) {
  const admin = env.MORPHIX_INVITE_SECRET;
  assert(admin?.length >= 32, 503);
  const supplied = encoder.encode(token);
  const expected = encoder.encode(admin);
  assert(supplied.length === expected.length && timingSafeEqual(supplied, expected), 401);
  const { repo, pr, expiresIn = null, allowComments, allowApproval } = await readJson(request);
  assert(repo === env.REPOSITORY && Number.isSafeInteger(pr) && pr > 0 &&
    (expiresIn === null || (Number.isInteger(expiresIn) && expiresIn > 0 && expiresIn <= 30 * 86400)) &&
    typeof allowComments === 'boolean' && typeof allowApproval === 'boolean' &&
    (allowComments || allowApproval));
  const { cycle, base, head, baseUrl, headUrl } = await revisions(env, pr);
  const id = crypto.randomUUID();
  const expiresAt = expiresIn === null ? null : new Date(Date.now() + expiresIn * 1000).toISOString();
  const invite = { repo, pr, cycle, base, head, baseUrl, headUrl, root: env.PREVIEW_ROOT, id, expiresAt, allowComments, allowApproval };
  const payload = Buffer.from(JSON.stringify(invite)).toString('base64url');
  const sig = await crypto.subtle.sign('HMAC', key, encoder.encode(payload));
  const url = reviewUrl(new URL(request.url).origin, invite);
  url.hash = 'review=' + payload + '.' + Buffer.from(sig).toString('base64url');
  return Response.json({ id, expiresAt, url: url.href }, { status: 201 });
}

function eventData(data, invite) {
  const { kind, text, component, story, side, region, headSha, baseSha } = data;
  assert(headSha === invite.headSha && baseSha === invite.baseSha, 409);
  assert(['request', 'approve'].includes(kind) && ['base', 'head'].includes(side));
  assert(typeof text === 'string' && text.length <= 2000 && (kind === 'approve' || text.trim()));
  assert([component, story].every(value => typeof value === 'string' &&
    value.trim() && value.length <= 200 && !/[\x00-\x1f]/.test(value)));
  const event = { repo: invite.repo, pr: invite.pr, headSha, baseSha, kind, text, component, story, side };
  if (kind === 'approve') event.cycle = invite.cycle;
  if (data.theme !== undefined) {
    assert(['light', 'dark'].includes(data.theme));
    event.theme = data.theme;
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

function commentBody(origin, invite, event) {
  const url = reviewUrl(origin, invite);
  url.searchParams.set('component', event.component);
  url.searchParams.set('story', event.story);
  if (event.theme) url.searchParams.set('theme', event.theme);
  if (event.region) url.searchParams.set('mode', 'diff');
  const lines = [
    event.kind === 'approve' ? '### Morphix · Aprovação visual' : '### Morphix · Ajuste solicitado',
    'Revisão por convite, sem identidade verificada. Não altera a aprovação técnica.',
    'Antes `' + invite.baseSha + '` → Depois `' + invite.headSha + '`',
    '[Abrir comparação](' + url.href + ') · ' + (event.side === 'head' ? 'Depois' : 'Antes'),
  ];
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

async function history(env, path, invite) {
  const events = [];
  const previousRequestComponents = [];
  const seenPreviousComponents = new Set();
  for (let page = 1; page <= 20; page++) {
    const comments = await github(env, path + '?per_page=100&page=' + page);
    for (const comment of comments) {
      if (comment.user?.login !== env.MORPHIX_REVIEW_BOT) continue;
      const marker = comment.body?.match(/<!-- morphix-review-v1:([A-Za-z0-9+/=]+) -->$/);
      if (!marker) continue;
      try {
        const data = JSON.parse(Buffer.from(marker[1], 'base64').toString());
        if (data.repo !== invite.repo || data.pr !== invite.pr) continue;
        const createdAt = Date.parse(comment.created_at);
        if (!Number.isFinite(createdAt) ||
          (invite.cycleAt && createdAt <= Date.parse(invite.cycleAt))) continue;
        if (data.kind === 'approve' && data.cycle !== invite.cycle) continue;
        if (data.kind === 'request' &&
          (data.headSha !== invite.headSha || data.baseSha !== invite.baseSha)) {
          assert(sha.test(data.headSha) && sha.test(data.baseSha));
          const historicalInvite = { ...invite, headSha: data.headSha, baseSha: data.baseSha };
          const historicalEvent = eventData(data, historicalInvite);
          if (!seenPreviousComponents.has(historicalEvent.component)) {
            seenPreviousComponents.add(historicalEvent.component);
            previousRequestComponents.push(historicalEvent.component);
          }
          continue;
        }
        events.push({ ...eventData(data, invite), id: String(comment.id), createdAt: comment.created_at });
      } catch { /* Ignore unrelated, malformed or outdated comments. */ }
    }
    if (comments.length < 100) return { events, previousRequestComponents };
  }
  throw new Response(null, { status: 502 });
}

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
  const token = request.headers.get('Authorization')?.match(/^Bearer (\S+)$/)?.[1];
  assert(token && token.length <= 8192, 401);
  const key = await hmac(env.MORPHIX_SIGNING_SECRET);
  if (url.pathname === '/api/invites' && request.method === 'POST') return issue(request, env, token, key);
  assert(url.pathname === '/api/review' && ['GET', 'POST'].includes(request.method), 404);
  const grant = await verifyInvite(token, key, env);
  const { pr, repo, allowComments, allowApproval, expiresAt } = grant;
  const path = '/issues/' + pr + '/comments';
  assert((await env.REQUESTS.limit({ key: request.method + ':' + grant.id })).success, 429);
  const submission = request.method === 'POST' ? await readJson(request) : null;
  const current = await revisions(env, pr);
  assert(current.cycle === grant.cycle, 410);
  assert(current.headUrl === grant.headUrl && current.baseUrl === grant.baseUrl, 409);
  const invite = { ...grant, ...current };
  const { headSha, baseSha, headUrl, baseUrl } = current;
  if (submission) {
    const event = eventData(submission, invite);
    assert(event.kind === 'approve' ? allowApproval : allowComments, 403);
    await Promise.all([checkPreview(baseUrl, baseSha), checkPreview(headUrl, headSha)]);
    assert(expiresAt === null || Date.parse(expiresAt) > Date.now(), 401);
    const comment = await github(env, path, { body: commentBody(url.origin + '/', invite, event) });
    return Response.json({ id: String(comment.id) }, { status: 201 });
  }
  const reviewHistory = await history(env, path, invite);
  return Response.json({ repo, pr, headSha, baseSha, headUrl, baseUrl, allowComments,
    allowApproval, expiresAt, ...reviewHistory });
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
