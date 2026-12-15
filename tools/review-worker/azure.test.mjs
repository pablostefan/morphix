import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, mkdir, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createHandler } from './azure.mjs';

const origin = 'https://review.example.test';
const repo = 'owner/repo';
const headSha = 'a'.repeat(40);
const baseSha = 'b'.repeat(40);
const png = Buffer.concat([
  Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
  Buffer.from('fake image'),
]);

function json(response) {
  return JSON.parse(Buffer.from(response.body).toString('utf8'));
}

function request(path, { method = 'GET', headers = {}, body } = {}) {
  const bytes = body === undefined ? undefined : Buffer.from(JSON.stringify(body));
  return {
    url: origin + path,
    method,
    headers: new Headers(headers),
    arrayBuffer: async () => bytes?.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength),
  };
}

async function withDist(t) {
  const distPath = await mkdtemp(join(tmpdir(), 'morphix-review-azure-'));
  t.after(() => rm(distPath, { recursive: true, force: true }));
  await mkdir(join(distPath, 'assets'));
  await writeFile(join(distPath, 'index.html'), '<main>Studio</main>');
  await writeFile(join(distPath, 'assets', 'app.js'), 'globalThis.studio = true;');
  await writeFile(join(distPath, '.dev.vars'), 'GITHUB_TOKEN=must-not-be-served');
  await writeFile(join(distPath, 'local.settings.json'), '{"Values":{"GITHUB_TOKEN":"must-not-be-served"}}');
  return distPath;
}

function setup(t, extraEnv = {}, distPath = 'dist-placeholder') {
  const env = {
    REVIEW_ORIGIN: origin,
    REPOSITORY: repo,
    PREVIEW_ROOT: 'https://pages.example/repo/',
    GITHUB_TOKEN: 'github-only',
    MORPHIX_REVIEW_BOT: 'review-bot',
    MORPHIX_INVITE_SECRET: 'x'.repeat(40),
    MORPHIX_SIGNING_SECRET: 'y'.repeat(40),
    ...extraEnv,
  };
  const handler = createHandler(env, distPath);
  const pr = {
    state: 'OPEN',
    head: { ref: 'feature/ui', sha: headSha, repo: { full_name: repo } },
    base: { ref: 'main', sha: baseSha, repo: { full_name: repo } },
  };
  let githubCalls = 0;
  t.mock.method(globalThis, 'fetch', async (href, options = {}) => {
    const url = new URL(href);
    assert.equal(options.redirect, 'error');
    if (url.origin === 'https://pages.example') {
      assert.equal(options.headers, undefined);
      if (url.pathname.endsWith('.png')) return new Response(png, { headers: { 'content-type': 'image/png' } });
      return Response.json({ build: { sha: url.pathname.includes('feature-ui') ? headSha : baseSha } });
    }

    assert.equal(url.origin, 'https://api.github.com');
    assert.equal(options.headers.Authorization, 'Bearer github-only');
    githubCalls++;
    if (url.pathname === '/graphql') {
      const { variables } = JSON.parse(options.body);
      assert.deepEqual(variables, { owner: 'owner', name: 'repo', pr: 42 });
      return Response.json({ data: { repository: { pullRequest: {
        state: pr.state,
        id: 'PR_42',
        headRefName: pr.head.ref,
        baseRefName: pr.base.ref,
        headRefOid: pr.head.sha,
        baseRefOid: pr.base.sha,
        baseRef: { target: { oid: pr.base.sha } },
        headRepository: { nameWithOwner: pr.head.repo.full_name },
        baseRepository: { nameWithOwner: pr.base.repo.full_name },
        timelineItems: { nodes: [] },
      } } } });
    }
    assert.equal(url.pathname, '/repos/owner/repo/issues/42/comments');
    if (!options.body) return Response.json([]);
    return Response.json({
      id: 1,
      body: JSON.parse(options.body).body,
      user: { login: env.MORPHIX_REVIEW_BOT },
      created_at: new Date().toISOString(),
    }, { status: 201 });
  });

  async function call(path, token, body, from = origin) {
    const method = body === undefined ? 'GET' : path === '/api/invites' ? 'POST' : 'POST';
    return handler(request(path, {
      method,
      headers: {
        ...(token ? { Authorization: `Bearer ${token}` } : {}),
        ...(from ? { Origin: from } : {}),
        ...(body === undefined ? {} : { 'Content-Type': 'application/json' }),
      },
      body,
    }));
  }
  async function issue() {
    return call('/api/invites', env.MORPHIX_INVITE_SECRET, { repo, pr: 42, expiresIn: 3600, allowComments: true, allowApproval: true });
  }
  async function invite() {
    const response = await issue();
    assert.equal(response.status, 201);
    const link = new URL(json(response).url);
    const token = new URLSearchParams(link.hash.slice(1)).get('review');
    assert(token);
    return { link, token, review: (body) => call('/api/review', token, body) };
  }
  return { env, handler, call, issue, invite, get githubCalls() { return githubCalls; } };
}

test('serves the dist root and assets, while refusing secret files and paths outside dist', async t => {
  const distPath = await withDist(t);
  const { env } = setup(t);
  const handler = createHandler(env, distPath);

  const root = await handler(request('/'));
  assert.equal(root.status, 200);
  assert.match(Buffer.from(root.body).toString(), /<main>Studio<\/main>/);
  assert.equal(root.headers['Content-Type'] ?? root.headers['content-type'], 'text/html; charset=utf-8');

  const asset = await handler(request('/assets/app.js'));
  assert.equal(asset.status, 200);
  assert.match(Buffer.from(asset.body).toString(), /globalThis\.studio/);

  for (const path of ['/.dev.vars', '/local.settings.json', '/%2e%2e/worker.mjs']) {
    const response = await handler(request(path));
    assert([400, 403, 404].includes(response.status), `${path} should be denied, got ${response.status}`);
    assert(!Buffer.from(response.body).toString().includes('must-not-be-served'));
  }
});

test('requires the configured review origin and never reflects configured secrets', async t => {
  const distPath = await withDist(t);
  const { env, call } = setup(t);
  const handler = createHandler(env, distPath);
  const body = { repo, pr: 42, expiresIn: 3600, allowComments: true, allowApproval: true };

  const rejected = await handler(request('/api/invites', {
    method: 'POST',
    headers: { Origin: 'https://attacker.example', Authorization: `Bearer ${env.MORPHIX_INVITE_SECRET}` },
    body,
  }));
  assert.equal(rejected.status, 403);
  assert.equal((await call('/api/invites', env.MORPHIX_INVITE_SECRET, body, origin)).status, 201);

  for (const response of [rejected, await handler(request('/'))]) {
    const responseText = Buffer.from(response.body).toString();
    for (const secret of [env.GITHUB_TOKEN, env.MORPHIX_INVITE_SECRET, env.MORPHIX_SIGNING_SECRET]) {
      assert(!responseText.includes(secret));
    }
  }
});

test('issues and reads an invitation through the mocked GitHub API', async t => {
  const distPath = await withDist(t);
  const setupResult = setup(t);
  const handler = setupResult.handler;
  const issued = await setupResult.issue();
  assert.equal(issued.status, 201);
  const link = new URL(json(issued).url);
  assert.equal(link.origin, origin);
  assert.equal(link.pathname, '/index.html');
  const token = new URLSearchParams(link.hash.slice(1)).get('review');
  assert(token);
  assert(!link.search.includes(token));

  const read = await handler(request('/api/review', {
    headers: { Origin: origin, Authorization: `Bearer ${token}` },
  }));
  assert.equal(read.status, 200);
  assert.deepEqual(json(read), {
    repo,
    pr: 42,
    headSha,
    baseSha,
    headUrl: 'https://pages.example/repo/feature-ui/',
    baseUrl: 'https://pages.example/repo/main/',
    allowComments: true,
    allowApproval: true,
    expiresAt: json(issued).expiresAt,
    role: 'reviewer',
    evidence: false,
    threads: [],
    events: [],
    previousRequestComponents: [],
  });
  assert(setupResult.githubCalls > 0);
});

test('rate limits each invite and method to ten requests per minute', async t => {
  const distPath = await withDist(t);
  const { handler: azure, invite } = setup(t, {}, distPath);
  const { token } = await invite();
  const getRequest = () => azure(request('/api/review', {
    headers: { Origin: origin, Authorization: `Bearer ${token}` },
  }));
  const event = {
    kind: 'approve', text: '', component: 'card', story: 'open', side: 'head', theme: 'light',
    headSha, baseSha,
  };
  const postRequest = () => azure(request('/api/review', {
    method: 'POST',
    headers: { Origin: origin, Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
    body: event,
  }));

  const gets = [];
  for (let i = 0; i < 11; i++) gets.push(await getRequest());
  assert.deepEqual(gets.slice(0, 10).map(response => response.status), Array(10).fill(200));
  assert.equal(gets[10].status, 429);

  const posts = [];
  for (let i = 0; i < 11; i++) posts.push(await postRequest());
  assert.deepEqual(posts.slice(0, 10).map(response => response.status), Array(10).fill(201));
  assert.equal(posts[10].status, 429);
});
