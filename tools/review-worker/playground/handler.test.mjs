import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createHandler } from './handler.mjs';

const origin = 'https://play.example';
const base = origin + '/index.html';
const env = { WEBSITE_AUTH_ENABLED: 'True', PLAYGROUND_ORIGIN: origin, PLAYGROUND_BASE_URL: base,
  TEAMS_WORKFLOW_WEBHOOK: 'https://workflow.example/secret' };
const identity = 'user-1';
const link = base + '#component=Button&story=Default&version=main&theme=light&scale=1&mark=1,2,3,4';
const payload = { problem: 'Problema', expected: 'Esperado', link };
const request = (body = payload, headers = {}) => new Request(origin + '/api/playground/requests', {
  method: 'POST', headers: { origin, 'content-type': 'application/json', 'x-ms-client-principal-id': identity, ...headers },
  body: JSON.stringify(body),
});

test('forwards a valid marked request and confirms only on workflow acceptance', async () => {
  let calls = 0;
  const handler = createHandler(env, async (url, options) => {
    calls++;
    assert.equal(url, env.TEAMS_WORKFLOW_WEBHOOK);
    assert.equal(options.redirect, 'error');
    assert(options.signal instanceof AbortSignal);
    const card = JSON.parse(options.body).attachments[0].content;
    assert.equal(card.actions[0].url, link);
    assert.equal(card.body[3].facts[0].value, 'Button');
    assert.equal(card.body[3].facts.at(-1).title, 'Área');
    return new Response(null, { status: 202 });
  });
  assert.deepEqual(await handler(request()), { status: 200, jsonBody: { accepted: true }, headers: { 'Cache-Control': 'no-store' } });
  assert.equal(calls, 1);
  assert.equal((await createHandler(env, async () => new Response(null, { status: 302 }))(request())).status, 502);
  assert.equal((await createHandler(env, async () => { throw Error('timeout'); })(request())).status, 502);
});

test('rejects missing authentication, origin, configuration and invalid input without forwarding', async () => {
  let calls = 0;
  const send = async () => { calls++; return new Response(); };
  const handler = createHandler(env, send);
  assert.equal((await createHandler({ ...env, WEBSITE_AUTH_ENABLED: 'false' }, send)(request())).status, 503);
  assert.equal((await createHandler({ ...env, TEAMS_WORKFLOW_WEBHOOK: 'http://bad' }, send)(request())).status, 503);
  assert.equal((await handler(request(payload, { 'x-ms-client-principal-id': '' }))).status, 401);
  assert.equal((await handler(request(payload, { origin: 'https://evil.example' }))).status, 403);
  for (const invalid of [
    { ...payload, link: link + '&props=[]' }, { ...payload, link: link.replace('light', 'unknown') },
    { ...payload, link: link.replace('scale=1', 'scale=NaN') },
    { ...payload, extra: 1 }, { ...payload, problem: ' ' }, { ...payload, expected: 'x'.repeat(1001) },
    { ...payload, link: link.replace('/index.html', '/other') }, { ...payload, link: base },
    { ...payload, link: link.replace('mark=1,2,3,4', 'mark=9999,2,3,4') },
    { ...payload, link: link + '&mark=1,2,3,4' },
  ]) assert.equal((await handler(request(invalid))).status, 400);
  assert.equal(calls, 0);
});

test('limits authenticated requests per process', async () => {
  const handler = createHandler(env, async () => new Response(null, { status: 202 }));
  for (let i = 0; i < 10; i++) assert.equal((await handler(request())).status, 200);
  assert.equal((await handler(request())).status, 429);
});

test('accepts pins with optional edits and sends a link to the marked story', async () => {
  const pin = link.replace('mark=1,2,3,4', 'mark=5000,2500,0,0') + '&props=%7B%22label%22%3A%22OK%22%7D';
  const handler = createHandler(env, async (_, options) => {
    const card = JSON.parse(options.body).attachments[0].content;
    assert.equal(card.actions[0].url, pin);
    assert.deepEqual(card.body[3].facts.at(-1), { title: 'Ponto', value: 'x 50%, y 25%' });
    return new Response(null, { status: 202 });
  });
  assert.equal((await handler(request({ ...payload, link: pin }))).status, 200);
});
