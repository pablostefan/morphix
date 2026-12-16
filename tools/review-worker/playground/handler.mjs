const json = (status, body) => ({ status, jsonBody: body, headers: { 'Cache-Control': 'no-store' } });
const fail = status => json(status, { accepted: false });
const escape = text => text.replace(/[\\`*_{}\[\]()<>#+.!|~-]/g, '\\$&');

function config(env) {
  try {
    const origin = new URL(env.PLAYGROUND_ORIGIN);
    const base = new URL(env.PLAYGROUND_BASE_URL);
    const webhook = new URL(env.TEAMS_WORKFLOW_WEBHOOK);
    if (env.WEBSITE_AUTH_ENABLED !== 'True' && env.WEBSITE_AUTH_ENABLED !== 'true') return;
    if (origin.protocol !== 'https:' || origin.origin !== env.PLAYGROUND_ORIGIN ||
        base.origin !== origin.origin || base.username || base.password || base.search || base.hash ||
        base.href !== env.PLAYGROUND_BASE_URL || webhook.protocol !== 'https:' || webhook.username || webhook.password || webhook.hash) return;
    return { origin: origin.origin, base: base.href, webhook: webhook.href };
  } catch { return; }
}

function validate(body, base) {
  if (!body || typeof body !== 'object' || Array.isArray(body) ||
      Object.keys(body).sort().join(',') !== 'expected,link,problem') return;
  for (const key of ['problem', 'expected']) {
    if (typeof body[key] !== 'string' || !body[key].trim() || body[key].length > 1000) return;
  }
  if (typeof body.link !== 'string' || body.link.length > 2000) return;
  let link;
  try { link = new URL(body.link); } catch { return; }
  if (link.href.split('#')[0] !== base || !link.hash) return;
  const params = new URLSearchParams(link.hash.slice(1));
  for (const key of ['component', 'story', 'version', 'theme', 'scale', 'mark']) {
    if (params.getAll(key).length !== 1 || !params.get(key)) return;
  }
  if ([...params.keys()].some(key => !['component', 'story', 'version', 'theme', 'scale', 'mark', 'brand', 'props'].includes(key)) ||
      params.getAll('brand').length > 1 || params.getAll('props').length > 1) return;
  const scale = Number(params.get('scale'));
  if (!['light', 'dark'].includes(params.get('theme')) || !(scale >= 0.5 && scale <= 5)) return;
  for (const key of ['component', 'story', 'version', 'brand']) {
    const value = params.get(key);
    if (value !== null && (!value.trim() || value.length > 256 || /[\x00-\x1f]/.test(value))) return;
  }
  if (params.has('props')) {
    try {
      const props = JSON.parse(params.get('props'));
      if (!props || Array.isArray(props) || typeof props !== 'object' ||
          Object.values(props).some(value => !['boolean', 'string', 'number'].includes(typeof value))) return;
    } catch { return; }
  }
  const mark = params.get('mark');
  if (!/^\d{1,5}(,\d{1,5}){3}$/.test(mark)) return;
  const [x, y, width, height] = mark.split(',').map(Number);
  if ((!width !== !height) || x + width > 10000 || y + height > 10000) return;
  return { link: link.href, params };
}

export function createHandler(env, send = fetch) {
  const windows = new Map();
  return async request => {
    const settings = config(env);
    if (!settings) return fail(503);
    const user = request.headers.get('x-ms-client-principal-id')?.trim();
    if (!user || user.length > 256) return fail(401);
    if (request.headers.get('origin') !== settings.origin || new URL(request.url).origin !== settings.origin) return fail(403);
    if (!/^application\/json(?:\s*;|$)/i.test(request.headers.get('content-type') || '')) return fail(415);
    if (Number(request.headers.get('content-length')) > 16384) return fail(413);
    const now = Date.now();
    for (const [key, value] of windows) if (value.until <= now) windows.delete(key);
    if (!windows.has(user)) {
      if (windows.size >= 10000) return fail(429);
      windows.set(user, { until: now + 60_000, count: 0 });
    }
    if (++windows.get(user).count > 10) return fail(429);
    let body;
    try {
      const bytes = await request.arrayBuffer();
      if (bytes.byteLength > 16384) return fail(413);
      body = JSON.parse(new TextDecoder('utf-8', { fatal: true }).decode(bytes));
    } catch { return fail(400); }
    const valid = validate(body, settings.base);
    if (!valid) return fail(400);
    const { params, link } = valid;
    const [x, y, width, height] = params.get('mark').split(',').map(n => Number(n) / 100);
    const facts = [
      ['Componente', params.get('component')], ['Story', params.get('story')],
      ['Tema', params.get('theme') === 'dark' ? 'Escuro' : 'Claro'],
      ['Escala', params.get('scale') + '×'], ['Marca', params.get('brand')],
      ['Versão', params.get('version')],
      [width ? 'Área' : 'Ponto', `x ${x}%, y ${y}%` + (width ? ` · ${width}% × ${height}%` : '')],
    ].filter(([, value]) => value).map(([title, value]) => ({ title, value: escape(value) }));
    const card = { type: 'message', attachments: [{ contentType: 'application/vnd.microsoft.card.adaptive', contentUrl: null, content: {
      type: 'AdaptiveCard', version: '1.2', body: [
        { type: 'TextBlock', text: 'Solicitação de evolução', weight: 'Bolder', wrap: true },
        { type: 'TextBlock', text: `Problema: ${escape(body.problem)}`, wrap: true },
        { type: 'TextBlock', text: `Resultado esperado: ${escape(body.expected)}`, wrap: true },
        { type: 'FactSet', facts },
      ], actions: [{ type: 'Action.OpenUrl', title: 'Abrir marcação', url: link }],
    } }] };
    try {
      const response = await send(settings.webhook, { method: 'POST', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(card), redirect: 'error', signal: AbortSignal.timeout(5000) });
      return response.ok ? json(200, { accepted: true }) : fail(502);
    } catch { return fail(502); }
  };
}
