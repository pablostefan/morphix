import assert from 'node:assert/strict';
import { mkdtemp, readFile, rm, stat } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { createInvite, parseReviewConfig } from './create-invite.mjs';

const validYaml = `review:
  enabled: true
  provider: github
  endpoint: https://invites.example.test
  token_expiration: 7d
  allow_comments: true
  allow_approval: false
`;

test('parses the review block and converts duration to seconds', () => {
  assert.deepEqual(parseReviewConfig(validYaml), {
    endpoint: 'https://invites.example.test',
    expiresIn: 7 * 24 * 60 * 60,
    allowComments: true,
    allowApproval: false,
  });
});

test('defaults token expiration to the PR lifetime when omitted', () => {
  assert.deepEqual(parseReviewConfig(validYaml.replace('  token_expiration: 7d\n', '')), {
    endpoint: 'https://invites.example.test',
    expiresIn: null,
    allowComments: true,
    allowApproval: false,
  });
});

test('rejects non-HTTPS endpoint and durations over 30 days', () => {
  assert.throws(() => parseReviewConfig(validYaml.replace('https:', 'http:')), /HTTPS/);
  assert.throws(() => parseReviewConfig(validYaml.replace('https://invites.example.test', 'https://invites.example.test/path')), /without a path/);
  assert.throws(() => parseReviewConfig(validYaml.replace('7d', '31d')), /between 1d and 30d/);
  assert.throws(() => parseReviewConfig(validYaml.replace('allow_comments: true', 'allow_comments: false')),
    /allow comments, approval, or both/);
  assert.throws(() => parseReviewConfig(`${validYaml}  enabled: false\n`), /Duplicate review key/);
});

test('posts required JSON and never returns the invite URL in metadata', async () => {
  const calls = [];
  const metadata = await createInvite({
    config: parseReviewConfig(validYaml),
    pr: 52,
    repo: 'acme/widgets',
    secret: 'test-secret',
    deliveryWebhook: 'https://private.example.test/hook/secret',
    fetchImpl: async (url, options) => {
      calls.push({ url, options });
      if (url.endsWith('/api/invites')) {
        return Response.json({
          url: 'https://invites.example.test/#review=secret-value.sig',
          id: 'abcdeabc-1234-4567-8901-abcdef123456',
          expiresAt: '2026-12-21T00:00:00Z',
        }, { status: 201 });
      }
      return new Response(null, { status: 204 });
    },
  });
  assert.equal(calls.length, 2);
  assert.equal(calls[0].url, 'https://invites.example.test/api/invites');
  assert.equal(calls[0].options.method, 'POST');
  assert.equal(calls[0].options.headers.authorization, 'Bearer test-secret');
  assert.deepEqual(JSON.parse(calls[0].options.body), {
    pr: 52,
    repo: 'acme/widgets',
    expiresIn: 7 * 24 * 60 * 60,
    allowComments: true,
    allowApproval: false,
  });
  assert.equal(calls[1].url, 'https://private.example.test/hook/secret');
  assert.deepEqual(JSON.parse(calls[1].options.body), {
    pr: 52,
    repo: 'acme/widgets',
    url: 'https://invites.example.test/#review=secret-value.sig',
    id: 'abcdeabc-1234-4567-8901-abcdef123456',
    expiresAt: '2026-12-21T00:00:00Z',
  });
  assert.deepEqual(metadata, { id: 'abcdeabc-1234-4567-8901-abcdef123456', expiresAt: '2026-12-21T00:00:00Z' });
  assert.equal(JSON.stringify(metadata).includes('secret-value'), false);
});

test('sends a null expiration and accepts a null expiry when token_expiration is omitted', async () => {
  let requestBody;
  const metadata = await createInvite({
    config: parseReviewConfig(validYaml.replace('  token_expiration: 7d\n', '')),
    pr: 52,
    repo: 'acme/widgets',
    secret: 'test-secret',
    deliveryWebhook: 'https://private.example.test/hook',
    fetchImpl: async (url, options) => {
      if (url.endsWith('/api/invites')) {
        requestBody = JSON.parse(options.body);
        return Response.json({
          url: 'https://invites.example.test/#review=secret-value.sig',
          id: 'abcdeabc-1234-4567-8901-abcdef123456',
          expiresAt: null,
        }, { status: 201 });
      }
      return new Response(null, { status: 204 });
    },
  });
  assert.deepEqual(requestBody, {
    pr: 52,
    repo: 'acme/widgets',
    expiresIn: null,
    allowComments: true,
    allowApproval: false,
  });
  assert.deepEqual(metadata, { id: 'abcdeabc-1234-4567-8901-abcdef123456', expiresAt: null });
});

test('rejects a null expiry when token_expiration is explicitly configured', async () => {
  await assert.rejects(createInvite({
    config: parseReviewConfig(validYaml),
    pr: 52,
    repo: 'acme/widgets',
    secret: 'test-secret',
    deliveryWebhook: 'https://private.example.test/hook',
    fetchImpl: async () => Response.json({
      url: 'https://invites.example.test/#review=secret-value.sig',
      id: 'abcdeabc-1234-4567-8901-abcdef123456',
      expiresAt: null,
    }, { status: 201 }),
  }), /invalid metadata/);
});

test('writes a local URL file with mode 0600 and refuses overwrites', async (t) => {
  const dir = await mkdtemp(join(tmpdir(), 'morphix-invite-'));
  t.after(() => rm(dir, { recursive: true, force: true }));
  const output = join(dir, 'invite.txt');
  const options = {
    config: parseReviewConfig(validYaml),
    pr: 52,
    repo: 'acme/widgets',
    secret: 'test-secret',
    output,
    fetchImpl: async () => Response.json({
      url: 'https://invites.example.test/#review=secret-value.sig',
      id: 'abcdeabc-1234-4567-8901-abcdef123456',
      expiresAt: '2026-12-21T00:00:00Z',
    }, { status: 201 }),
  };
  await createInvite(options);
  assert.equal(await readFile(output, 'utf8'), 'https://invites.example.test/#review=secret-value.sig\n');
  assert.equal((await stat(output)).mode & 0o777, 0o600);
  await assert.rejects(createInvite(options), /already exists/);
});

test('does not expose malformed service response content in errors', async () => {
  await assert.rejects(createInvite({
    config: parseReviewConfig(validYaml),
    pr: 52,
    repo: 'acme/widgets',
    secret: 'test-secret',
    deliveryWebhook: 'https://private.example.test/hook',
    fetchImpl: async () => Response.json({ url: 'https://secret.invalid/private' }, { status: 201 }),
  }), (error) => {
    assert.match(error.message, /incomplete response/);
    assert.equal(error.message.includes('secret.invalid'), false);
    return true;
  });
});

test('requires HTTPS private delivery and rejects webhook redirects', async () => {
  const base = {
    config: parseReviewConfig(validYaml),
    pr: 52,
    repo: 'acme/widgets',
    secret: 'test-secret',
  };
  await assert.rejects(createInvite({ ...base, deliveryWebhook: 'http://private.example.test/hook' }), /must use HTTPS/);
  await assert.rejects(createInvite({
    ...base,
    deliveryWebhook: 'https://private.example.test/hook',
    fetchImpl: async (url) => url.endsWith('/api/invites')
      ? Response.json({ url: 'https://invites.example.test/#review=token.sig', id: 'abcdeabc-1234-4567-8901-abcdef123456', expiresAt: '2026-12-21T00:00:00Z' }, { status: 201 })
      : new Response(null, { status: 302 }),
  }), /Private invite delivery failed/);
});

test('developer role is forwarded and never carries approval', async () => {
  let sent;
  const config = { endpoint: 'https://review.example', expiresIn: null, allowComments: false, allowApproval: true };
  await createInvite({
    config, pr: 7, repo: 'owner/repo', secret: 's'.repeat(40), role: 'developer',
    output: '/tmp/morphix-dev-invite-' + process.pid + '.txt',
    fetchImpl: async (_url, options) => {
      sent = JSON.parse(options.body);
      return Response.json({ id: crypto.randomUUID(), expiresAt: null,
        url: 'https://review.example/?x=1#review=aaa.bbb' }, { status: 201 });
    },
  });
  assert.equal(sent.role, 'developer');
  assert.equal(sent.allowComments, true);
  assert.equal(sent.allowApproval, false);
});
