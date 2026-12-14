import { test } from 'node:test';
import assert from 'node:assert/strict';
import worker from './worker.mjs';

const repo = 'owner/repo';
const origin = 'https://review.example';
const headSha = 'a'.repeat(40);
const baseSha = 'b'.repeat(40);
const event = {
  kind: 'request', text: 'Rever espaçamento\r\n@team', component: 'card', story: 'open',
  side: 'head', theme: 'dark', region: { x: 0.1, y: 0.2, width: 0.2, height: 0.3 }, headSha, baseSha,
};

function setup(t) {
  const env = {
    REPOSITORY: repo, PREVIEW_ROOT: 'https://pages.example/repo/',
    GITHUB_TOKEN: 'github-only', MORPHIX_REVIEW_BOT: 'review-bot',
    MORPHIX_INVITE_SECRET: 'x'.repeat(40), MORPHIX_SIGNING_SECRET: 'y'.repeat(40),
    REQUESTS: { limit: async () => ({ success: true }) },
  };
  const pr = {
    state: 'OPEN', reopens: [],
    head: { ref: 'Feature/UI', sha: headSha, repo: { full_name: repo } },
    base: { ref: 'main', sha: baseSha, repo: { full_name: repo } },
  };
  const comments = [];
  const builds = { main: baseSha, 'feature-ui': headSha };
  t.mock.method(globalThis, 'fetch', async (href, options) => {
    const url = new URL(href);
    assert.equal(options.redirect, 'error');
    if (url.origin === 'https://pages.example') {
      assert.equal(options.headers, undefined);
      return Response.json({ build: { sha: builds[url.pathname.split('/')[2]] } });
    }
    assert.equal(url.origin, 'https://api.github.com');
    assert.equal(options.headers.Authorization, 'Bearer github-only');
    if (url.pathname === '/graphql') {
      const { variables, query } = JSON.parse(options.body);
      assert.deepEqual(variables, { owner: 'owner', name: 'repo', pr: 42 });
      assert.match(query, /last: 1, itemTypes: \[REOPENED_EVENT\]/);
      return Response.json({ data: { repository: { pullRequest: {
        state: pr.state, id: 'PR_42',
        headRefName: pr.head.ref, baseRefName: pr.base.ref,
        headRefOid: pr.head.sha, baseRefOid: pr.base.sha,
        headRepository: { nameWithOwner: pr.head.repo.full_name },
        baseRepository: { nameWithOwner: pr.base.repo.full_name },
        timelineItems: { nodes: pr.reopens },
      } } } });
    }
    assert.equal(url.pathname, '/repos/owner/repo/issues/42/comments');
    if (!options.body) {
      const start = (Number(url.searchParams.get('page')) - 1) * 100;
      return Response.json(comments.slice(start, start + 100));
    }
    const comment = { ...JSON.parse(options.body), id: comments.length + 1,
      user: { login: env.MORPHIX_REVIEW_BOT }, created_at: new Date().toISOString() };
    comments.push(comment);
    return Response.json(comment, { status: 201 });
  });
  function call(path, token, body, from = origin) {
    return worker.fetch(new Request(origin + path, {
      method: body ? 'POST' : 'GET',
      headers: { Authorization: 'Bearer ' + token, 'Content-Type': 'application/json', Origin: from },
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
    return { link, token, id, review: body => call('/api/review', token, body) };
  }
  return { env, pr, comments, builds, call, issue, invite };
}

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
  assert.deepEqual(JSON.parse(Buffer.from(marker[1], 'base64')), { repo, pr: 42, ...event });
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
