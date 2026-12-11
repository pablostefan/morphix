import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { createInterface } from 'node:readline';

// Independent stdio client: validate the *compiled* server against the actual
// Design System snapshot and CLI output, without a model, GitHub or a network.
const [binary, workspace, output] = process.argv.slice(2);
assert.ok(binary && workspace && output, 'Expected binary, workspace and output paths');
const child = spawn(binary, ['--workspace', workspace, '--local-catalog'], {
  stdio: ['pipe', 'pipe', 'pipe'],
});
const lines = createInterface({ input: child.stdout });
const pending = new Map();
let nextId = 0;
let stderr = '';
child.stderr.setEncoding('utf8');
child.stderr.on('data', chunk => { stderr = (stderr + chunk).slice(-4096); });
const failPending = error => {
  for (const value of pending.values()) { clearTimeout(value.timer); value.reject(error); }
  pending.clear();
};
child.on('error', failPending);
child.on('exit', (code, signal) => failPending(new Error(`MCP exited: ${code ?? signal}; ${stderr}`)));
lines.on('line', line => {
  try {
    const message = JSON.parse(line);
    if (!pending.has(message.id)) return;
    const request = pending.get(message.id);
    pending.delete(message.id);
    clearTimeout(request.timer);
    if (message.error) request.reject(new Error(JSON.stringify(message.error)));
    else request.resolve(message.result);
  } catch (error) { failPending(error); }
});
function send(method, params) {
  const id = ++nextId;
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => { pending.delete(id); reject(new Error(`MCP timeout: ${method}`)); }, 15000);
    pending.set(id, { resolve, reject, timer });
    child.stdin.write(`${JSON.stringify({ jsonrpc: '2.0', id, method, params })}\n`);
  });
}
try {
  const init = await send('initialize', {
    protocolVersion: '2025-11-25', capabilities: {},
    clientInfo: { name: 'morphix-ci-stdio', version: '1' },
  });
  assert.ok(init.capabilities.tools);
  child.stdin.write(`${JSON.stringify({ jsonrpc: '2.0', method: 'notifications/initialized' })}\n`);
  const listed = await send('tools/list', {});
  assert.deepEqual(listed.tools.map(tool => tool.name).sort(), ['morphix_catalog_get', 'morphix_catalog_search']);
  assert.ok(listed.tools.every(tool => tool.annotations?.readOnlyHint));
  for (const [name, args, file] of [
    ['morphix_catalog_search', { query: 'button' }, 'search.json'],
    ['morphix_catalog_get', { id: 'ds_button' }, 'show.json'],
  ]) {
    const expected = JSON.parse(readFileSync(`${output}/${file}`, 'utf8'));
    const result = await send('tools/call', { name, arguments: args });
    assert.notEqual(result.isError, true);
    assert.deepEqual(result.structuredContent, expected);
    assert.deepEqual(JSON.parse(result.content[0].text), expected);
  }
  const invalid = await send('tools/call', {
    name: 'morphix_catalog_get', arguments: { id: '../secret' },
  });
  assert.equal(invalid.isError, true);
  console.log('Catalog MCP: compiled stdio and CLI JSON parity passed.');
} finally {
  lines.close();
  child.stdin.end();
  child.kill();
}
