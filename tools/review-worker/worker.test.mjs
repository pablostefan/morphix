import { test } from 'node:test';
import assert from 'node:assert/strict';
import worker from './worker.mjs';
import { createEvidence } from './azure-evidence.mjs';

const repo = 'owner/repo';
const origin = 'https://review.example';
const headSha = 'a'.repeat(40);
const baseSha = 'b'.repeat(40);
const event = {
  kind: 'request', name: 'Ana Silva', text: 'Rever espaçamento\r\n@team', component: 'card', story: 'open',
  side: 'head', theme: 'dark', region: { x: 0.1, y: 0.2, width: 0.2, height: 0.3 }, headSha, baseSha,
};

const png = Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), Buffer.from('fake image')]);

function setup(t) {
  const env = {
    REPOSITORY: repo, PREVIEW_ROOT: 'https://pages.example/repo/',
    GITHUB_TOKEN: 'github-only', MORPHIX_REVIEW_BOT: 'review-bot',
    MORPHIX_INVITE_SECRET: 'x'.repeat(40), MORPHIX_SIGNING_SECRET: 'y'.repeat(40),
    MORPHIX_PUBLIC_REQUESTS: 'true',
    REQUESTS: { limit: async () => ({ success: true }) },
  };
  const pr = {
    state: 'OPEN', reopens: [],
    head: { ref: 'Feature/UI', sha: headSha, repo: { full_name: repo } },
    base: { ref: 'main', sha: baseSha, repo: { full_name: repo } },
  };
  const comments = [];
  const summaries = [];
  const builds = { main: baseSha, 'feature-ui': headSha };
  t.mock.method(globalThis, 'fetch', async (href, options) => {
    const url = new URL(href);
    assert.equal(options.redirect, 'error');
    if (url.origin === 'https://pages.example') {
      assert.equal(options.headers, undefined);
      if (url.pathname.endsWith('.png')) {
        return new Response(png, { headers: { 'content-type': 'image/png' } });
      }
      return Response.json({ build: { sha: builds[url.pathname.split('/')[2]] } });
    }
    assert.equal(url.origin, 'https://api.github.com');
    assert.equal(options.headers.Authorization, 'Bearer github-only');
    if (url.pathname === '/graphql') {
      const { variables, query } = JSON.parse(options.body);
      assert.deepEqual(variables, { owner: 'owner', name: 'repo', pr: 42 });
      assert.match(query, /last: 1, itemTypes: \[REOPENED_EVENT\]/);
      return Response.json({ data: { repository: { pullRequest: {
        state: pr.state, id: 'PR_42', updatedAt: pr.updatedAt ?? new Date().toISOString(),
        headRefName: pr.head.ref, baseRefName: pr.base.ref,
        headRefOid: pr.head.sha, baseRefOid: pr.base.staleSha ?? pr.base.sha,
        baseRef: { target: { oid: pr.base.sha } },
        headRepository: { nameWithOwner: pr.head.repo.full_name },
        baseRepository: { nameWithOwner: pr.base.repo.full_name },
        timelineItems: { nodes: pr.reopens },
      } } } });
    }
    const patch = url.pathname.match(/^\/repos\/owner\/repo\/issues\/comments\/(\d+)$/);
    if (patch) {
      assert.equal(options.method, 'PATCH');
      const found = summaries.find(item => item.id === Number(patch[1]));
      assert(found);
      found.body = JSON.parse(options.body).body;
      return Response.json(found);
    }
    assert.equal(url.pathname, '/repos/owner/repo/issues/42/comments');
    if (!options.body) {
      const start = (Number(url.searchParams.get('page')) - 1) * 100;
      return Response.json([...comments, ...summaries].slice(start, start + 100));
    }
    const body = JSON.parse(options.body);
    const list = body.body.endsWith('<!-- morphix-review-summary-v1 -->') ? summaries : comments;
    const comment = { ...body, id: list === summaries ? 1000 + summaries.length : comments.length + 1,
      user: { login: env.MORPHIX_REVIEW_BOT }, created_at: new Date().toISOString() };
    list.push(comment);
    return Response.json(comment, { status: 201 });
  });
  function call(path, token, body, from = origin) {
    return worker.fetch(new Request(origin + path, {
      method: body ? 'POST' : 'GET',
      headers: { Authorization: 'Bearer ' + token, 'Content-Type': 'application/json', Origin: from },
      body: JSON.stringify(body),
    }), env);
  }
  function publicRequest(body, from = origin) {
    return worker.fetch(new Request(origin + '/api/review/requests', {
      method: 'POST', headers: { 'Content-Type': 'application/json', Origin: from },
      body: JSON.stringify(body),
    }), env);
  }
  const issue = (overrides = {}, secret = env.MORPHIX_INVITE_SECRET) =>
    call('/api/invites', secret, { repo, pr: 42, expiresIn: 60,
      allowComments: true, allowApproval: false, ...overrides });
  async function invite(overrides) {
    const response = await issue(overrides);
    assert.equal(response.status, 201);
    const { url, id } = await response.json();
    const link = new URL(url);
    const token = new URLSearchParams(link.hash.slice(1)).get('review');
    return { link, token, id, call: (path) => call(path, token), review: body => call('/api/review', token, body) };
  }
  return { env, pr, comments, summaries, builds, call, publicRequest, issue, invite };
}

test('public review link submits only named change requests to an open PR', async t => {
  const { publicRequest, env, pr, comments, builds } = setup(t);
  const payload = { ...event, repo, pr: 42 };
  const response = await publicRequest(payload);
  assert.equal(response.status, 201);
  const marker = comments[0].body.match(/<!-- morphix-review-v1:(\S+) -->$/);
  assert(marker);
  const stored = JSON.parse(Buffer.from(marker[1], 'base64').toString());
  assert.equal(stored.name, 'Ana Silva');
  assert.equal(stored.role, 'reviewer');
  assert.match(comments[0].body, /Ana Silva/);
  assert.equal((await publicRequest({ ...payload, name: '  ' })).status, 400);
  assert.equal((await publicRequest({ ...payload, name: undefined })).status, 400);
  assert.equal((await publicRequest({ ...payload, kind: 'approve' })).status, 403);
  assert.equal((await publicRequest(payload, 'https://attacker.example')).status, 403);
  pr.state = 'CLOSED';
  assert.equal((await publicRequest(payload)).status, 410);
  pr.state = 'OPEN';
  builds.main = headSha;
  assert.equal((await publicRequest(payload)).status, 409);
  env.MORPHIX_PUBLIC_REQUESTS = 'false';
  assert.equal((await publicRequest(payload)).status, 404);
  env.MORPHIX_PUBLIC_REQUESTS = 'true';
  env.REQUESTS.limit = async ({ key }) => ({ success: !key.startsWith('PUBLIC_REQUEST:') });
  assert.equal((await publicRequest(payload)).status, 429);
});

test('issued link → GitHub comment → trusted history with pagination', async t => {
  const { invite, comments } = setup(t);
  const { link, token, review } = await invite();
  assert.equal(link.searchParams.get('headUrl'), 'https://pages.example/repo/feature-ui/');
  assert(!link.search.includes(token));
  assert.equal((await review(event)).status, 201);
  const { body } = comments[0];
  assert(body.includes('theme=dark'));
  assert(body.includes('Posição (x, y) 10.0%, 20.0% · Tamanho 20.0% × 30.0%'));
  assert(!body.includes(token) && !body.includes('#review='));
  assert(body.includes('\n    @team'));
  const marker = body.match(/<!-- morphix-review-v1:(\S+) -->$/);
  const { role, by, ...stored } = JSON.parse(Buffer.from(marker[1], 'base64'));
  assert.deepEqual(stored, { repo, pr: 42, ...event });
  assert.equal(role, 'reviewer');
  assert.match(by, /^[0-9a-f]{8}$/);
  comments.unshift(...Array(100).fill({ body, user: { login: 'other' } }));
  const result = await (await review()).json();
  assert.equal(result.events.length, 1);
  assert.equal(result.events[0].text, event.text);
  assert.deepEqual(result.events[0].region, event.region);
});

test('point regions accept inclusive normalized coordinates and reject one zero dimension', async t => {
  const { invite, comments } = setup(t);
  const { review } = await invite();
  assert.equal((await review({ ...event, region: { x: 0.5, y: 0.5, width: 0, height: 0.2 } })).status, 400);
  assert.equal((await review({ ...event, region: { x: 0.5, y: 0.5, width: 0.2, height: 0 } })).status, 400);
  assert.equal((await review({ ...event, region: { x: 1, y: 1, width: 0, height: 0 } })).status, 201);
  assert(comments[0].body.includes('Ponto (x, y) 100.0%, 100.0%'));
  assert(!comments[0].body.includes('Tamanho'));
});

test('admin, repository, origin, signature, expiry and revocation', async t => {
  const { issue, call, invite, env } = setup(t);
  assert.equal((await issue({}, 'z'.repeat(40))).status, 401);
  assert.equal((await issue({ repo: 'other/repo' })).status, 400);
  assert.equal((await issue({ expiresIn: 31 * 86400 })).status, 400);
  const { token, id, review } = await invite();
  assert.equal((await call('/api/review', 'z' + token)).status, 401);
  assert.equal((await call('/api/review', token, event, 'https://pages.example')).status, 403);
  env.REVOKED_INVITES = 'other,' + id;
  assert.equal((await review(event)).status, 401);
  env.REVOKED_INVITES = '';
  const later = Date.now() + 61000;
  t.mock.method(Date, 'now', () => later);
  assert.equal((await review()).status, 401);
});

test('separate grants, malformed regions, bounds and throttling', async t => {
  const { invite, comments, env } = setup(t);
  const { review } = await invite();
  const approval = { ...event, kind: 'approve', region: undefined, text: '' };
  assert.equal((await review(approval)).status, 403);
  assert.equal((await review({ ...event, text: ' ' })).status, 400);
  assert.equal((await review({ ...event, text: 'x'.repeat(18000) })).status, 413);
  assert.equal((await review({ ...event, region: { ...event.region, width: 1 } })).status, 400);
  const second = await invite({ allowComments: false, allowApproval: true });
  assert.equal((await second.review(event)).status, 403);
  assert.equal((await second.review(approval)).status, 201);
  assert.match(comments[0].body, /Aprovação visual/);
  env.REQUESTS.limit = async () => ({ success: false });
  assert.equal((await review(event)).status, 429);
  assert.equal(comments.length, 1);
});

test('fork, closure, stale revisions and replaced preview never publish', async t => {
  const { invite, issue, pr, builds, comments } = setup(t);
  const { review } = await invite();
  assert.equal((await review({ ...event, headSha: baseSha })).status, 409);
  builds.main = headSha;
  assert.equal((await review(event)).status, 409);
  pr.base.sha = headSha;
  assert.equal((await (await review()).json()).baseSha, headSha);
  pr.base.sha = baseSha;
  pr.head.sha = baseSha;
  assert.equal((await review(event)).status, 409);
  pr.state = 'CLOSED';
  assert.equal((await issue()).status, 410);
  pr.state = 'OPEN';
  pr.head.repo.full_name = 'fork/repo';
  assert.equal((await issue()).status, 409);
  assert.equal(comments.length, 0);
});

test('trusted Studio isolates previews and refuses a shared origin', async t => {
  const { env } = setup(t);
  env.ASSETS = { fetch: async () => new Response('studio') };
  const request = new Request(origin);
  const page = await worker.fetch(request, env);
  assert.equal(page.status, 200);
  assert.match(page.headers.get('Content-Security-Policy'), /frame-ancestors 'none'; frame-src https:\/\/pages.example;/);
  assert.equal(page.headers.get('Referrer-Policy'), 'no-referrer');
  assert.equal(page.headers.get('Cache-Control'), 'no-store');
  env.PREVIEW_ROOT = origin + '/';
  assert.equal((await worker.fetch(request, env)).status, 503);
});

test('CLI delivers the Worker fragment only to the configured private webhook', async t => {
  const { createInvite } = await import('../review-invite/create-invite.mjs');
  const { env, call } = setup(t);
  let delivery;
  const webhook = 'https://private.example/hook';
  const metadata = await createInvite({
    config: { endpoint: origin, allowComments: true, allowApproval: true, expiresIn: 86400 },
    repo, pr: 42, secret: env.MORPHIX_INVITE_SECRET, deliveryWebhook: webhook,
    fetchImpl: async (url, options) => {
      if (url === webhook) {
        delivery = JSON.parse(options.body);
        assert(!options.headers.authorization);
        return new Response(null, { status: 204 });
      }
      assert.equal(url, origin + '/api/invites');
      return worker.fetch(new Request(url, options), env);
    },
  });
  assert.deepEqual(metadata, { id: delivery.id, expiresAt: delivery.expiresAt });
  const token = new URLSearchParams(new URL(delivery.url).hash.slice(1)).get('review');
  const review = await call('/api/review', token);
  assert.equal(review.status, 200);
  assert.equal((await review.json()).allowApproval, true);
});

test('same invitation follows commits, but old submissions and approvals never follow', async t => {
  const { invite, pr, builds, comments } = setup(t);
  const { link, review } = await invite({ expiresIn: undefined, allowApproval: true });
  assert(!link.searchParams.has('vhead') && !link.searchParams.has('vbase'));
  const approval = { ...event, kind: 'approve', region: undefined };
  assert.equal((await review(approval)).status, 201);
  assert.equal((await (await review()).json()).events.length, 1);
  const future = Date.now() + 90 * 86400000;
  t.mock.method(Date, 'now', () => future);
  pr.head.sha = 'c'.repeat(40);
  const latest = await (await review()).json();
  assert.equal(latest.expiresAt, null);
  assert.equal(latest.headSha, pr.head.sha);
  assert.deepEqual(latest.events, []);
  assert.equal((await review(approval)).status, 409);
  const updated = { ...approval, headSha: pr.head.sha };
  assert.equal((await review(updated)).status, 409);
  builds['feature-ui'] = pr.head.sha;
  assert.equal((await review(updated)).status, 201);
  assert.equal(comments.length, 2);
  assert(comments[1].body.includes('vhead=' + pr.head.sha));
});

test('GET returns deduplicated valid request components from earlier revisions in this cycle', async t => {
  const { invite, pr, builds, comments } = setup(t);
  const oldCycle = await invite({ expiresIn: null, allowApproval: true });
  assert.equal((await oldCycle.review({ ...event, component: 'legacy' })).status, 201);
  comments[0].created_at = new Date(Date.now() - 3000).toISOString();

  pr.reopens = [{ id: 'RE_1', createdAt: new Date(Date.now() - 2000).toISOString() }];
  const currentCycle = await invite({ expiresIn: null, allowApproval: true });
  assert.equal((await currentCycle.review({ ...event, component: 'card' })).status, 201);
  assert.equal((await currentCycle.review({ ...event, component: 'card', story: 'closed' })).status, 201);
  assert.equal((await currentCycle.review({ ...event, component: 'button' })).status, 201);
  assert.equal((await currentCycle.review({ ...event, kind: 'approve', region: undefined, text: '' })).status, 201);

  const malformed = { ...event, component: 'invalid', headSha: 'not-a-sha' };
  comments.push({
    body: '<!-- morphix-review-v1:' + Buffer.from(JSON.stringify({ repo, pr: 42, ...malformed })).toString('base64') + ' -->',
    id: 99, user: { login: 'review-bot' }, created_at: new Date().toISOString(),
  });
  const stranger = { ...comments[1], id: 100, created_at: '2026-12-14T10:00:03.000Z',
    user: { login: 'someone-else' } };
  comments.push(stranger);

  pr.head.sha = 'c'.repeat(40);
  builds['feature-ui'] = pr.head.sha;
  const result = await (await currentCycle.review()).json();
  assert.deepEqual(result.previousRequestComponents, ['card', 'button']);
  assert.deepEqual(result.events, []);
});

test('merge or closure stops all access, reopening never restores an old link', async t => {
  const { invite, pr, comments, issue } = setup(t);
  const grant = { expiresIn: null, allowApproval: true };
  const first = await invite(grant);
  const second = await invite(grant);
  assert.equal((await first.review({ ...event, kind: 'approve', region: undefined })).status, 201);
  pr.state = 'CLOSED';
  assert.equal((await first.review()).status, 410);
  assert.equal((await first.review(event)).status, 410);
  pr.state = 'OPEN';
  pr.reopens = [{ id: 'RE_1', createdAt: new Date().toISOString() }];
  assert.equal((await first.review()).status, 410);
  assert.equal((await second.review(event)).status, 410);
  const fresh = await invite(grant);
  assert.deepEqual((await (await fresh.review()).json()).events, []);
  assert.equal((await fresh.review(event)).status, 201);
  pr.reopens = [{ id: 'RE_2', createdAt: new Date().toISOString() }];
  assert.equal((await fresh.review()).status, 410);
  const last = await invite(grant);
  pr.state = 'MERGED';
  assert.equal((await last.review()).status, 410);
  assert.equal((await last.review(event)).status, 410);
  assert.equal((await issue()).status, 410);
  assert.equal(comments.length, 2);
});

test('missing reopening history fails closed', async t => {
  const { invite, pr, comments } = setup(t);
  const { review } = await invite();
  pr.reopens = null;
  assert.equal((await review(event)).status, 502);
  assert.equal(comments.length, 0);
});

const post = (who, body) => who.review({ headSha, baseSha, ...body });

test('conversation: reply, fix, resolve and reopen follow the lifecycle with roles', async t => {
  const { invite, summaries } = setup(t);
  const reviewer = await invite();
  const developer = await invite({ role: 'developer' });
  const created = await (await reviewer.review(event)).json();
  const id = created.id;
  assert.ok(summaries[0].body.includes('#issuecomment-' + id + ')'));
  assert.match(summaries[0].body, /\[Abrir comparação\]\(https:/);
  assert.doesNotMatch(summaries[0].body, /[?&]request=|#review=/);
  const status = async () => (await (await reviewer.review()).json()).threads[0].status;
  assert.equal(await status(), 'open');
  // Roles: developers cannot resolve, reviewers cannot mark the fix.
  assert.equal((await post(developer, { kind: 'resolve', target: id, text: '' })).status, 403);
  assert.equal((await post(reviewer, { kind: 'fix', target: id, text: '' })).status, 403);
  assert.equal((await post(reviewer, { kind: 'resolve', target: '999', text: '' })).status, 404);
  assert.equal((await post(developer, { kind: 'reply', target: id, text: 'Vou ajustar', name: ' Ana  Dev ' })).status, 201);
  assert.equal(await status(), 'open');
  assert.equal((await post(developer, { kind: 'reply', target: id, lastId: id, text: 'Duplicate' })).status, 409);
  const lastId = (await (await developer.review()).json()).threads[0].messages.at(-1).id;
  assert.equal((await post(developer, { kind: 'fix', target: id, lastId, text: 'Pronto' })).status, 201);
  assert.equal(await status(), 'awaiting');
  assert.equal((await post(developer, { kind: 'fix', target: id, text: '' })).status, 422);
  assert.equal((await post(reviewer, { kind: 'reopen', target: id, text: 'Ainda cortado' })).status, 201);
  assert.equal(await status(), 'open');
  assert.equal((await post(developer, { kind: 'fix', target: id, text: '' })).status, 201);
  assert.equal((await post(reviewer, { kind: 'resolve', target: id, text: '' })).status, 201);
  const [thread] = (await (await reviewer.review()).json()).threads;
  assert.equal(thread.status, 'resolved');
  assert.deepEqual(thread.messages.map(m => m.kind), ['reply', 'fix', 'reopen', 'fix', 'resolve']);
  assert.deepEqual(thread.messages[0].author.role, 'developer');
  assert.equal(thread.messages[0].author.name, 'Ana Dev');
  assert.equal(thread.author.role, 'reviewer');
  assert.deepEqual(thread.region, event.region);
  // One consolidated summary comment is updated in place, with no credentials.
  assert.equal(summaries.length, 1);
  assert.match(summaries[0].body, /\| 1 \| 0 \| 0 \| 1 \|/);
  assert(!summaries[0].body.includes('#review=') && !summaries[0].body.includes(reviewer.token));
  const result = await (await reviewer.review()).json();
  assert.equal(result.events.every(e => ['request', 'approve'].includes(e.kind)), true);
});

test('a new commit never resolves a thread and the original context survives', async t => {
  const { invite, pr, builds } = setup(t);
  const reviewer = await invite();
  await reviewer.review({ ...event, topic: 'a11y' });
  pr.head.sha = 'c'.repeat(40);
  builds['feature-ui'] = pr.head.sha;
  const [thread] = (await (await reviewer.review()).json()).threads;
  assert.equal(thread.status, 'open');
  assert.equal(thread.stale, true);
  assert.equal(thread.headSha, headSha);
  assert.equal(thread.topic, 'a11y');
  // Replies need the current version of the invitation.
  assert.equal((await reviewer.review({ kind: 'reply', target: thread.id, text: 'x', headSha, baseSha })).status, 409);
});

test('developer invites cannot approve, and invalid roles are refused', async t => {
  const { issue } = setup(t);
  assert.equal((await issue({ role: 'developer', allowApproval: true })).status, 400);
  assert.equal((await issue({ role: 'admin' })).status, 400);
  assert.equal((await issue({ role: 'developer' })).status, 201);
});

test('evidence keeps the marked capture and is served only to this pull request', async t => {
  const { invite, env } = setup(t);
  const store = new Map();
  env.EVIDENCE = {
    put: async (key, bytes) => { store.set(key, bytes); },
    get: async key => store.has(key) ? { body: store.get(key) } : null,
  };
  const reviewer = await invite();
  const response = await reviewer.review({ ...event, capture: 'morphix-diff/card/open-dark.png' });
  assert.equal(response.status, 201);
  assert.equal((await response.json()).evidence, 'stored');
  const [thread] = (await (await reviewer.review()).json()).threads;
  assert.match(thread.evidence.sha256, /^[0-9a-f]{64}$/);
  const image = await reviewer.call('/api/evidence/' + thread.evidence.sha256);
  assert.equal(image.status, 200);
  assert.equal(image.headers.get('content-type'), 'image/png');
  assert.equal((await reviewer.call('/api/evidence/' + 'f'.repeat(64))).status, 404);
  // Unsafe paths never block the request; evidence is reported as failed.
  const bad = await reviewer.review({ ...event, capture: '../secret.png' });
  assert.equal((await bad.json()).evidence, 'failed');
});

test('a base branch that advanced past the PR still matches its published preview', async t => {
  const { invite, pr } = setup(t);
  pr.base.staleSha = 'c'.repeat(40);
  const reviewer = await invite();
  const result = await (await reviewer.review()).json();
  assert.equal(result.baseSha, baseSha);
  assert.equal((await reviewer.review(event)).status, 201);
});

function azureStorage(t) {
  const { env, pr, call, invite } = setup(t);
  const blobs = new Map();
  const container = {
    getProperties: async () => ({}),
    async *listBlobsFlat({ prefix }) {
      for (const [name, properties] of blobs) if (name.startsWith(prefix)) yield { name, properties };
    },
    async *listBlobsByHierarchy(_, { prefix }) {
      yield { kind: 'prefix', name: prefix + '42/' };
    },
    getBlockBlobClient(name) {
      return {
        async uploadData(bytes, { conditions }) {
          assert.equal(conditions.ifNoneMatch, '*');
          if (blobs.has(name)) throw { statusCode: 412 };
          blobs.set(name, { bytes, createdOn: new Date(), lastModified: new Date(), etag: 'v1' });
        },
        async downloadToBuffer() { return blobs.get(name).bytes; },
        async deleteIfExists({ conditions }) {
          assert.equal(conditions.ifMatch, 'v1');
          return { succeeded: blobs.delete(name) };
        },
        async setMetadata() { blobs.get(name).lastModified = new Date(); },
      };
    },
  };
  const secret = env.MORPHIX_CLEANUP_SECRET = 'z'.repeat(40);
  env.EVIDENCE = createEvidence(env, container);
  async function save() {
    const reviewer = await invite();
    const result = await reviewer.review({ ...event, capture: 'morphix-diff/card/open-dark.png' });
    assert.equal((await result.json()).evidence, 'stored');
  }
  return { blobs, env, pr, container, save, cleanup: (token = secret, repository = repo) =>
    call('/api/evidence/cleanup', token, { repo: repository, pr: 42 }) };
}

test('Azure cleanup requires its own credential and checks GitHub before deleting', async t => {
  const { env, pr, blobs, save, cleanup } = azureStorage(t);
  await save();
  assert.equal((await cleanup(env.MORPHIX_INVITE_SECRET)).status, 401);
  assert.equal((await cleanup(undefined, 'other/repo')).status, 400);
  assert.deepEqual(await (await cleanup()).json(), { deleted: 0 });
  pr.state = 'CLOSED';
  assert.deepEqual(await (await cleanup()).json(), { deleted: 1 });
  assert.deepEqual(await (await cleanup()).json(), { deleted: 0 });
  assert.equal(blobs.size, 0);
});

test('Azure cleanup isolates reopenings even for identical captures', async t => {
  const { env, pr, blobs, save, cleanup } = azureStorage(t);
  await save();
  const original = [...blobs.keys()][0];
  pr.reopens = [{ id: 'new', createdAt: new Date().toISOString() }];
  await save();
  assert.equal(blobs.size, 2);
  assert.deepEqual(await (await cleanup()).json(), { deleted: 1 });
  assert.equal(blobs.has(original), false);
  pr.state = 'MERGED';
  await env.EVIDENCE.sweep();
  assert.equal(blobs.size, 0);
});

test('Azure sweep requires both inactivity and an old capture, retaining data on GitHub errors', async t => {
  const { env, pr, blobs, container, save } = azureStorage(t);
  await save();
  const [name, blob] = [...blobs][0];
  await env.EVIDENCE.put(name, png);
  assert.equal(blobs.get(name), blob);
  const ago = days => new Date(Date.now() - days * 86400000);
  blob.lastModified = blob.createdOn = ago(31);
  await env.EVIDENCE.sweep();
  assert.ok(blob.lastModified > ago(1));
  pr.updatedAt = 'invalid';
  await assert.rejects(env.EVIDENCE.sweep());
  pr.updatedAt = ago(31).toISOString();
  blob.createdOn = ago(2);
  await env.EVIDENCE.sweep();
  assert.equal(blobs.size, 1);
  await createEvidence({ ...env, MORPHIX_EVIDENCE_IDLE_DAYS: '1' }, container).sweep();
  assert.equal(blobs.size, 0);
  container.getProperties = async () => ({ blobPublicAccess: 'blob' });
  await assert.rejects(env.EVIDENCE.put(name, png), /private/);
  assert.throws(() => createEvidence({ ...env, MORPHIX_EVIDENCE_IDLE_DAYS: '0' }, container));
});
