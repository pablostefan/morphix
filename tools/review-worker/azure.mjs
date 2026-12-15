import { readFile } from 'node:fs/promises';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import review from './worker.mjs';

// Per warm process. A restart or a second Azure instance has a separate budget.
function requestLimits() {
  const windows = new Map();
  return {
    limit({ key }) {
      const now = Date.now();
      for (const [id, entry] of windows) {
        if (entry.until > now) break;
        windows.delete(id);
      }
      if (!windows.has(key)) windows.set(key, { until: now + 60_000, count: 0 });
      return { success: ++windows.get(key).count <= 10 };
    },
  };
}

function studioFiles(dist) {
  return {
    async fetch(request) {
      const { pathname } = new URL(request.url);
      const index = pathname === '/' || pathname === '/index.html';
      const asset = /^\/assets\/[\w.-]+\.(js|css)$/.exec(pathname);
      if (request.method !== 'GET' || (!index && !asset)) return new Response(null, { status: 404 });
      const type = index ? 'text/html' : asset[1] === 'js' ? 'text/javascript' : 'text/css';
      try {
        const data = await readFile(join(dist, index ? 'index.html' : pathname.slice(1)));
        return new Response(data, { headers: { 'Content-Type': type + '; charset=utf-8' } });
      } catch (error) {
        if (error.code === 'ENOENT') return new Response(null, { status: 404 });
        throw error;
      }
    },
  };
}

export function createHandler(settings, dist = fileURLToPath(new URL('./dist/', import.meta.url)), evidence) {
  const origin = new URL(settings.REVIEW_ORIGIN);
  if (origin.origin !== settings.REVIEW_ORIGIN ||
      (origin.protocol !== 'https:' && !(origin.protocol === 'http:' && ['localhost', '127.0.0.1'].includes(origin.hostname)))) {
    throw new Error('REVIEW_ORIGIN must be an HTTPS origin without a trailing slash.');
  }
  const env = {
    ...settings, REQUESTS: requestLimits(), ASSETS: studioFiles(dist), EVIDENCE: evidence,
    // The Functions host can reserve "/" for its own landing page.
    STUDIO_PATH: '/index.html',
  };
  return async request => {
    const url = new URL(request.url);
    if (url.host !== origin.host) return { status: 403 };
    url.protocol = origin.protocol;
    const headers = new Headers(request.headers);
    if (Number(headers.get('content-length')) > 16384) return { status: 413 };
    const body = request.method === 'POST' ? await request.arrayBuffer() : undefined;
    if (body?.byteLength > 16384) return { status: 413 };
    const response = await review.fetch(new Request(url, { method: request.method, headers, body }), env);
    return {
      status: response.status,
      headers: Object.fromEntries(response.headers),
      body: new Uint8Array(await response.arrayBuffer()),
    };
  };
}
