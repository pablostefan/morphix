// Local S0 experiment only. Not a production flow runner or CI gate.
import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import fs from 'node:fs/promises';
import http from 'node:http';
import { performance } from 'node:perf_hooks';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { chromium } from '../../../tools/visual-diff/node_modules/playwright-core/index.mjs';
import { comparePngBuffers } from '../../../tools/visual-diff/src/pixel-diff.mjs';

const appDir = fileURLToPath(new URL('..', import.meta.url));
const root = path.resolve(appDir, 'build/web');
const outputRoot = path.resolve(appDir, 'build/probe');
const timeout = 10000;
const repeats = 5;
const checkpoints = ['initial', 'modal', 'invalid', 'error', 'confirmation', 'back', 'reset'];
const profiles = [
  { id: 'phone-light', viewport: { width: 390, height: 844 }, query: {} },
  { id: 'phone-dark', viewport: { width: 390, height: 844 }, query: { theme: 'dark' } },
  { id: 'small', viewport: { width: 320, height: 568 }, query: { textScale: '2' } },
  { id: 'tablet-ember', viewport: { width: 800, height: 1024 }, query: { brand: 'ember' } },
];
const mime = {
  '.html': 'text/html', '.js': 'text/javascript', '.json': 'application/json',
  '.wasm': 'application/wasm', '.png': 'image/png', '.ttf': 'font/ttf',
  '.otf': 'font/otf',
};
const semanticNodes = '[flt-semantics-identifier]:not([aria-hidden="true"]):not([aria-hidden="true"] *)';
const semanticTarget = (page, id) => page.locator(semanticNodes)
  .and(page.locator(`[flt-semantics-identifier="${id}"]`));
const hash = (buffer) => crypto.createHash('sha256').update(buffer).digest('hex');
await fs.access(path.join(root, 'index.html'));
await fs.mkdir(outputRoot, { recursive: true });
const output = await fs.mkdtemp(path.join(outputRoot, 'run-'));

const server = http.createServer(async (request, response) => {
  try {
    const pathname = new URL(request.url, 'http://localhost').pathname;
    const file = path.resolve(root, '.' + decodeURIComponent(pathname === '/' ? '/index.html' : pathname));
    assert(file.startsWith(root + path.sep));
    const contents = await fs.readFile(file);
    response.writeHead(200, {
      'Content-Type': mime[path.extname(file)] ?? 'application/octet-stream',
      'Cache-Control': 'no-store',
    });
    response.end(contents);
  } catch {
    response.writeHead(404).end();
  }
});

// Strictly semantic selectors: no coordinates or fallback to translated text.
async function visible(page, id) {
  const locator = semanticTarget(page, id);
  await locator.waitFor({ state: 'visible', timeout });
  assert.equal(await locator.count(), 1, `Ambiguous identifier: ${id}`);
  return locator;
}

function roleTarget(page, id, name) {
  const target = semanticTarget(page, id);
  // The Web engine can put the role/input on the semantics element or one
  // of its descendants. Verify that there is exactly one accessible match.
  return target.and(page.getByRole(name)).or(target.getByRole(name));
}

async function role(page, id, name) {
  await visible(page, id);
  const locator = roleTarget(page, id, name);
  await locator.waitFor({ state: 'visible', timeout });
  assert.equal(await locator.count(), 1, `Ambiguous role ${name} for ${id}`);
  return locator;
}

async function click(page, id) {
  await (await role(page, id, 'button')).click({ timeout });
}

async function requireGone(page, id) {
  await semanticTarget(page, id).waitFor({ state: 'hidden', timeout });
}

async function nextFrames(page) {
  await page.waitForFunction(() => new Promise(resolve =>
    requestAnimationFrame(() => requestAnimationFrame(() => resolve(true)))), undefined, { timeout });
}

async function checkEmail(page, expected) {
  const input = await role(page, 'catalog.email', 'textbox');
  // Flutter Web materializes and updates an editable DOM input on focus.
  // Verify its value after focus, not a potentially stale inactive DOM node.
  await input.focus({ timeout });
  for (let attempt = 0; attempt < 20; attempt++) {
    await nextFrames(page);
    if (await input.inputValue({ timeout }) === expected) return;
  }
  assert.equal(await input.inputValue({ timeout }), expected);
}

async function capture(page, run, name) {
  // Explicit scenario condition is checked before calling this helper.
  // CSS fonts alone are insufficient: the app exposes its ready marker only
  // once its FontLoader completes. Two identical frames are a diagnostic
  // stability check with a bound, not an inferred application success.
  const start = performance.now();
  await page.waitForFunction(() => document.fonts.status === 'loaded', undefined, { timeout });
  let previous;
  let image;
  for (let attempt = 0; attempt < 20; attempt++) {
    await nextFrames(page);
    image = await page.screenshot({ animations: 'disabled', caret: 'hide', timeout });
    if (previous?.equals(image)) break;
    previous = image;
    image = undefined;
  }
  assert(image, `No stable screenshot for checkpoint ${name}`);
  const relative = path.join(run.id, name + '.png');
  await fs.mkdir(path.join(output, run.id), { recursive: true });
  await fs.writeFile(path.join(output, relative), image);
  run.checkpoints[name] = {
    file: relative, sha256: hash(image), bytes: image.length,
    elapsedMs: Math.round(performance.now() - start),
  };
}

async function runCase(browser, origin, profile, id, query, scenario) {
  const context = await browser.newContext({
    viewport: profile.viewport, deviceScaleFactor: 1, locale: 'en-US',
    serviceWorkers: 'block',
  });
  const run = {
    id, profile: profile.id, query: { ...profile.query, ...query },
    status: 'failed', checkpoints: {}, failedStep: null, steps: [],
    errors: [], pageErrors: [], consoleErrors: [], blockedRequests: [], requestFailures: [], httpFailures: [],
  };
  const page = await context.newPage();
  page.on('pageerror', error => {
    run.pageErrors.push(String(error));
    run.errors.push(String(error));
  });
  page.on('console', message => {
    if (message.type() === 'error') {
      run.consoleErrors.push({ text: message.text(), url: message.location().url });
      run.errors.push(message.text());
    }
  });
  page.on('response', response => {
    if (response.status() >= 400) run.httpFailures.push({ url: response.url(), status: response.status() });
  });
  page.on('requestfailed', request =>
    run.requestFailures.push({ url: request.url(), reason: request.failure()?.errorText }));
  await context.route('**/*', route => {
    if (new URL(route.request().url()).origin === origin) return route.continue();
    run.blockedRequests.push(route.request().url());
    return route.abort();
  });
  const start = performance.now();
  let currentStep = 'open';
  const step = async (name, action) => {
    currentStep = name;
    const started = performance.now();
    let status = 'failed';
    try {
      await action();
      status = 'passed';
    } finally {
      run.steps.push({ name, status, elapsedMs: Math.round(performance.now() - started) });
    }
  };
  try {
    await page.goto(origin + '/?' + new URLSearchParams(run.query), { timeout });
    await scenario(page, run, step);
    currentStep = 'console-and-network';
    assert.deepEqual(run.errors, []);
    assert.deepEqual(run.blockedRequests, []);
    assert.deepEqual(run.requestFailures, []);
    assert.deepEqual(run.httpFailures, []);
    run.status = 'passed';
  } catch (error) {
    run.failedStep = currentStep;
    run.reason = String(error);
    // Expected failure needs a semantic witness of the planted regression;
    // a timeout, crashed browser, or unavailable server alone is not proof.
    run.observedIds = await page.locator(semanticNodes)
      .evaluateAll(nodes => nodes.map(node => node.getAttribute('flt-semantics-identifier')))
      .catch(() => []);
  } finally {
    run.elapsedMs = Math.round(performance.now() - start);
    await context.close();
  }
  return run;
}

async function flow(page, run, step) {
  await step('ready', () => visible(page, 'catalog.title'));
  await step('email', async () => {
    const email = await role(page, 'catalog.email', 'textbox');
    run.emailSemantics = await email.ariaSnapshot({ timeout });
  });
  await step('submit-selector', async () => {
    const submit = await role(page, 'catalog.submit', 'button');
    run.submitSemantics = await submit.ariaSnapshot({ timeout });
  });
  await step('initial', () => capture(page, run, 'initial'));
  await step('open-dialog', () => click(page, 'catalog.details'));
  await step('dialog-title', () => visible(page, 'modal.title'));
  await step('modal', async () => {
    // Background controls must not remain accessible while the modal is open.
    await roleTarget(page, 'catalog.email', 'textbox').waitFor({ state: 'hidden', timeout });
    await role(page, 'modal.close', 'button');
    await capture(page, run, 'modal');
  });
  await step('close-dialog', async () => {
    await click(page, 'modal.close');
    await requireGone(page, 'modal.title');
    await role(page, 'catalog.email', 'textbox');
  });
  await step('invalid-form', async () => {
    await click(page, 'catalog.submit');
    await visible(page, 'catalog.invalid');
    await requireGone(page, 'confirmation.title');
    await capture(page, run, 'invalid');
  });
  await step('fill', async () => {
    const input = await role(page, 'catalog.email', 'textbox');
    await input.focus({ timeout });
    await nextFrames(page);
    await input.fill('demo@example.invalid', { timeout });
    assert.equal(await input.inputValue(), 'demo@example.invalid');
  });
  await step('reservation-error', async () => {
    await click(page, 'catalog.submit');
    await visible(page, 'catalog.reservation_error');
    await capture(page, run, 'error');
  });
  await step('confirm', async () => {
    await click(page, 'catalog.retry');
    await visible(page, 'confirmation.title');
    await capture(page, run, 'confirmation');
  });
  await step('back', async () => {
    await click(page, 'confirmation.back');
    await requireGone(page, 'confirmation.title');
    await role(page, 'catalog.email', 'textbox');
    await capture(page, run, 'back');
    await checkEmail(page, 'demo@example.invalid');
    await click(page, 'catalog.submit');
    await visible(page, 'confirmation.title');
  });
  await step('reset', async () => {
    await click(page, 'confirmation.reset');
    await requireGone(page, 'confirmation.title');
    await visible(page, 'catalog.title');
    await role(page, 'catalog.email', 'textbox');
    await capture(page, run, 'reset');
    await checkEmail(page, '');
  });
}

async function state(page, run, step) {
  await step('ready', () => visible(page, 'catalog.title'));
  await step('state', async () => {
    const expected = run.query.state;
    await visible(page, 'catalog.' + expected);
    await capture(page, run, expected);
    if (expected === 'error') {
      await click(page, 'catalog.retry');
      await role(page, 'catalog.email', 'textbox');
      await capture(page, run, 'recovered');
    } else {
      const button = await role(page, 'catalog.submit', 'button');
      assert(await button.isDisabled());
    }
  });
}

async function initial(page, run, step) {
  await step('ready', () => visible(page, 'catalog.title'));
  await step('initial', () => capture(page, run, 'initial'));
}

async function diff(reference, actual, checkpoint) {
  const a = await fs.readFile(path.join(output, reference.checkpoints[checkpoint].file));
  const b = await fs.readFile(path.join(output, actual.checkpoints[checkpoint].file));
  const result = comparePngBuffers(a, b, { threshold: 0, includeAA: true });
  return { checkpoint, diffPixels: result.diffPixels, totalPixels: result.totalPixels, diffPercent: result.diffPercent, equalPng: a.equals(b) };
}

function allowedRegressionErrors(run, regression) {
  if (regression !== 'missingFont') {
    return run.errors.length === 0 && run.requestFailures.length === 0 && run.httpFailures.length === 0;
  }
  // Font loading deliberately requests a missing local asset. Do not hide
  // unrelated exceptions or failed network requests just for this mutation.
  const missingFont = value => value.includes('/assets/assets/missing-font.ttf');
  return run.pageErrors.length === 0 &&
    run.requestFailures.every(error => missingFont(error.url)) &&
    run.httpFailures.every(error => error.status === 404 && missingFont(error.url)) &&
    run.consoleErrors.every(error => missingFont(error.url) || missingFont(error.text));
}

let browser;
const report = {
  renderer: 'CanvasKit (flutter build web JS)',
  platform: process.platform, architecture: process.arch,
  profiles, repetitions: repeats, deviceScaleFactor: 1, locale: 'en-US',
  diagnosticPixelmatch: { threshold: 0, includeAA: true },
  runs: [], stability: [], regressions: [],
  baselineReproducible: false, accepted: false,
};
try {
  report.fixtureFontSha256 = hash(await fs.readFile(path.join(root, 'assets/assets/Roboto-Regular.ttf')));
  const fontManifest = JSON.parse(await fs.readFile(path.join(root, 'assets/FontManifest.json'), 'utf8'));
  assert(fontManifest.some(family => family.family === 'Roboto'), 'Local Roboto fallback is missing');
  report.applicationSha256 = hash(await fs.readFile(path.join(root, 'main.dart.js')));
  const bootstrap = await fs.readFile(path.join(root, 'flutter_bootstrap.js'), 'utf8');
  report.engineRevision = bootstrap.match(/"engineRevision"\s*:\s*"([^"]+)"/)?.[1];
  await new Promise((resolve, reject) => server.once('error', reject).listen(0, '127.0.0.1', resolve));
  const origin = 'http://127.0.0.1:' + server.address().port;
  browser = await chromium.launch({
    headless: true,
    ...(process.env.MORPHIX_CHROMIUM_PATH ? { executablePath: process.env.MORPHIX_CHROMIUM_PATH } : {}),
  });
  report.browser = browser.version();
  const execute = async (...args) => {
    const run = await runCase(browser, origin, ...args);
    report.runs.push(run);
    console.log(run.id, run.status, run.failedStep ?? '', run.elapsedMs + 'ms');
    return run;
  };
  const references = new Map();
  for (const profile of profiles) {
    for (let iteration = 1; iteration <= repeats; iteration++) {
      const run = await execute(profile, `${profile.id}-${iteration}`, { failFirst: 'true' }, flow);
      if (run.status !== 'passed') continue;
      if (iteration === 1) references.set(profile.id, run);
      else if (references.has(profile.id)) {
        for (const checkpoint of Object.keys(run.checkpoints)) {
          report.stability.push({
            profile: profile.id, run: run.id,
            ...await diff(references.get(profile.id), run, checkpoint),
          });
        }
      }
    }
  }
  const phone = profiles[0];
  for (const name of ['loading', 'empty', 'error']) {
    await execute(phone, `state-${name}`, { state: name }, state);
  }
  const stable = profiles.every(profile => references.has(profile.id)) &&
    report.stability.length === profiles.length * (repeats - 1) * checkpoints.length &&
    report.stability.every(sample => sample.diffPixels === 0);
  // Test the exact same baseline scenario against the deliberate regressions.
  // Only the expected failed step counts as detected; unrelated failures do not.
  for (const [regression, expectedStep, witness] of [
    ['brokenRoute', 'confirm', 'catalog.submit'],
    ['missingSelector', 'submit-selector', 'catalog.changed_submit'],
    ['emptyData', 'email', 'catalog.empty'],
    ['eternalLoading', 'reservation-error', 'catalog.loading'],
    ['wrongModal', 'dialog-title', 'modal.wrong_title'],
    ['missingFont', 'ready', 'fixture.font_error'],
  ]) {
    const run = await execute(phone, regression, { regression, failFirst: 'true' }, flow);
    const reference = references.get(phone.id);
    const evidence = regression === 'brokenRoute' && reference && run.checkpoints.initial
      ? await diff(reference, run, 'initial') : undefined;
    report.regressions.push({
      regression, expectedStep, actualStep: run.failedStep, witness,
      detected: Boolean(reference && run.failedStep === expectedStep &&
        run.observedIds?.includes(witness) && run.blockedRequests.length === 0 &&
        allowedRegressionErrors(run, regression) &&
        (regression !== 'brokenRoute' || evidence?.diffPixels === 0)),
      ...(evidence ? { evidence } : {}),
    });
  }
  for (const [profile, regression] of [[phone, 'padding'], [profiles[2], 'clippedButton']]) {
    const run = await execute(profile, regression, { regression, failFirst: 'true' }, initial);
    const reference = references.get(profile.id);
    const evidence = reference && run.status === 'passed' ? await diff(reference, run, 'initial') : undefined;
    // Exact-pixel difference only. Do not choose a production threshold from
    // this experiment; even this result requires a reproducible baseline.
    report.regressions.push({
      regression, detected: stable && Boolean(evidence && evidence.diffPixels > 0),
      ...(evidence ? { evidence } : {}),
    });
  }
  // The clipping mutation should affect the narrow profile only.
  const wide = await execute(phone, 'clippedButton-wide', { regression: 'clippedButton', failFirst: 'true' }, initial);
  const clip = report.regressions.find(result => result.regression === 'clippedButton');
  if (references.has(phone.id) && wide.status === 'passed') {
    clip.wideEvidence = await diff(references.get(phone.id), wide, 'initial');
  }
  clip.detected = clip.detected && clip.wideEvidence?.diffPixels === 0;
  report.baselineReproducible = stable;
  report.accepted = stable && report.runs.filter(run => run.id.startsWith('state-'))
    .every(run => run.status === 'passed') && report.regressions.every(regression => regression.detected);
} catch (error) {
  report.infrastructureError = String(error);
} finally {
  await fs.writeFile(path.join(output, 'report.json'), JSON.stringify(report, null, 2) + '\n');
  console.log('Report:', path.join(output, 'report.json'));
  if (!report.accepted) process.exitCode = 1;
  await browser?.close();
  if (server.listening) await new Promise(resolve => server.close(resolve));
}
