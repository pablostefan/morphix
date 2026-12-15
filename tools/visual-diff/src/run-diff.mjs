import { viewportFor } from './viewport.mjs';
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { chromium } from 'playwright-core';
import { parseCliArgs } from './cli-args.mjs';
import {
  comparePngBuffers,
  isUniformPng,
  diffThresholdFor,
  extractBaseHref,
  normalizeScope,
  parseIdList,
  parseThemesList,
  resolveTargetComponentIds,
} from './pixel-diff.mjs';

const MIME_TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.mjs': 'application/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.wasm': 'application/wasm',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.webp': 'image/webp',
  '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon',
  '.ttf': 'font/ttf',
  '.otf': 'font/otf',
  '.woff': 'font/woff',
  '.woff2': 'font/woff2',
  '.map': 'application/json; charset=utf-8',
};

function toNumber(raw, fallback) {
  if (raw === undefined) return fallback;
  const parsed = Number(raw);
  return Number.isFinite(parsed) ? parsed : fallback;
}

function readJsonFile(filePath) {
  return JSON.parse(fs.readFileSync(filePath, 'utf8'));
}

function detectChromeExecutable() {
  const candidates = [
    process.env.CHROME_PATH,
    '/usr/bin/google-chrome',
    '/usr/bin/google-chrome-stable',
    '/usr/bin/chromium',
    '/usr/bin/chromium-browser',
  ].filter(Boolean);

  for (const candidate of candidates) {
    if (fs.existsSync(candidate)) {
      return candidate;
    }
  }
  return undefined;
}

async function startStaticServer(rootDir) {
  const resolvedRoot = path.resolve(rootDir);
  const indexHtmlPath = path.join(resolvedRoot, 'index.html');
  const indexHtml = fs.existsSync(indexHtmlPath)
    ? fs.readFileSync(indexHtmlPath, 'utf8')
    : '';
  const baseHref = extractBaseHref(indexHtml);

  const server = http.createServer((req, res) => {
    try {
      const rawUrl = req.url || '/';
      const parsed = new URL(rawUrl, 'http://127.0.0.1');
      let relPath = decodeURIComponent(parsed.pathname);

      if (baseHref !== '/' && relPath.startsWith(baseHref)) {
        relPath = relPath.slice(baseHref.length);
      } else if (
        baseHref !== '/' &&
        relPath === baseHref.slice(0, baseHref.length - 1)
      ) {
        relPath = '';
      } else if (relPath.startsWith('/')) {
        relPath = relPath.slice(1);
      }

      if (!relPath || relPath.endsWith('/')) {
        relPath = path.join(relPath, 'index.html');
      }

      let candidate = path.resolve(resolvedRoot, relPath);
      if (
        candidate !== resolvedRoot &&
        !candidate.startsWith(`${resolvedRoot}${path.sep}`)
      ) {
        res.statusCode = 403;
        res.end('Forbidden');
        return;
      }

      if (fs.existsSync(candidate) && fs.statSync(candidate).isDirectory()) {
        candidate = path.join(candidate, 'index.html');
      }

      if (!fs.existsSync(candidate)) {
        res.statusCode = 404;
        res.end('Not found');
        return;
      }

      const ext = path.extname(candidate).toLowerCase();
      res.setHeader(
        'Content-Type',
        MIME_TYPES[ext] || 'application/octet-stream',
      );
      res.setHeader('Cache-Control', 'no-store');
      fs.createReadStream(candidate).pipe(res);
    } catch (error) {
      res.statusCode = 500;
      res.end(String(error));
    }
  });

  await new Promise((resolve, reject) => {
    server.once('error', reject);
    server.listen(0, '127.0.0.1', resolve);
  });

  const address = server.address();
  const origin = `http://127.0.0.1:${address.port}`;

  return {
    server,
    origin,
    baseHref,
    close: () =>
      new Promise((resolve) => {
        server.close(() => resolve());
      }),
  };
}

async function prepareMorphixPage(context, { width, height }) {
  const page = await context.newPage();
  await page.setViewportSize({ width, height });
  await page.addInitScript(() => {
    const query = new URLSearchParams(location.search);
    window.__morphixCapture = {
      componentId: query.get('component'),
      storyId: query.get('story'),
      theme: query.get('theme'),
    };
    window.addEventListener('message', (event) => {
      if (event.source !== window) return;
      let data = event.data;
      if (typeof data === 'string') {
        try {
          data = JSON.parse(data);
        } catch {
          return;
        }
      }
      const target = window.__morphixCapture;
      if (
        data?.source !== 'morphix-flutter' ||
        data.componentId !== target.componentId ||
        data.storyId !== target.storyId ||
        (data.theme && data.theme !== target.theme)
      ) return;
      if (data.type === 'ready') window.__morphixStartupTimeout = false;
      if (data.type === 'renderError' || (data.type === 'ready' && data.invalid)) {
        target.renderError = true;
      } else if (data.type === 'ready') {
        target.found = data.found !== false;
      }
    });
  });
  return page;
}

async function waitForReady(page, timeout) {
  try {
    await page.waitForFunction(() => {
      const target = window.__morphixCapture;
      return target.renderError || target.found !== undefined;
    }, null, { timeout });
    return true;
  } catch (error) {
    if (error.name !== 'TimeoutError') throw error;
    return false;
  }
}

async function settleFlutterRender(page, settleMs) {
  await page.evaluate(async () => {
    if (document.fonts && document.fonts.ready) {
      try {
        await document.fonts.ready;
      } catch {
        // ignore font loading failures
      }
    }
    await new Promise((resolve) => {
      requestAnimationFrame(() => requestAnimationFrame(resolve));
    });
  });
  if (settleMs > 0) {
    await page.waitForTimeout(settleMs);
  }
}

async function captureStory(
  page,
  { componentId, storyId, theme, textScale = 1, settleMs },
) {
  const startupTimeout = await page.evaluate(
    ({ cid, sid, stageTheme, scale }) => {
      // The first frame may have failed before the first Studio sync.
      const previous = window.__morphixCapture;
      window.__morphixCapture = {
        componentId: cid, storyId: sid, theme: stageTheme,
        renderError: previous.componentId === cid && previous.storyId === sid &&
          previous.theme === stageTheme && previous.renderError,
      };
      window.postMessage(
        JSON.stringify({
          source: 'morphix-studio',
          type: 'sync',
          componentId: cid,
          storyId: sid,
          theme: stageTheme,
          textScale: scale,
          bg: 'surface',
          zoom: 1,
        }),
        '*',
      );
      return window.__morphixStartupTimeout;
    },
    { cid: componentId, sid: storyId, stageTheme: theme, scale: textScale },
  );

  if (!startupTimeout && !(await waitForReady(page, 12000))) {
    await page.evaluate(() => {
      window.postMessage(
        JSON.stringify({ source: 'morphix-studio', type: 'ping' }),
        '*',
      );
    });
    await waitForReady(page, 8000);
  }

  await settleFlutterRender(page, settleMs);
  const buffer = await page.screenshot({ type: 'png' });
  const reason = await page.evaluate(() => {
    const target = window.__morphixCapture;
    if (target.renderError) return 'renderError';
    return target.found ? null : 'notReady';
  });
  return { buffer, reason };
}

function buildEmbedUrl({
  origin,
  baseHref,
  componentId,
  storyId,
  theme,
  textScale = 1,
}) {
  const url = new URL(baseHref || '/', origin);
  url.searchParams.set('embed', '1');
  url.searchParams.set('morphixCapture', '1');
  if (componentId) url.searchParams.set('component', componentId);
  if (storyId) url.searchParams.set('story', storyId);
  url.searchParams.set('theme', theme);
  url.searchParams.set('textScale', String(textScale));
  url.searchParams.set('bg', 'surface');
  url.searchParams.set('zoom', '1');
  return url.toString();
}

function pickWorstVariant(variants) {
  const entries = Object.values(variants);
  if (entries.length === 0) return null;
  let worst = entries[0];
  for (let i = 1; i < entries.length; i += 1) {
    const candidate = entries[i];
    const wContent = worst.contentDiffPercent ?? worst.diffPercent ?? 0;
    const cContent = candidate.contentDiffPercent ?? candidate.diffPercent ?? 0;
    if (
      cContent > wContent ||
      (cContent === wContent && candidate.diffPercent > worst.diffPercent)
    ) {
      worst = candidate;
    }
  }
  return worst;
}

async function main() {
  const args = parseCliArgs(process.argv.slice(2));

  const baseDir = args['base-dir'];
  const headDir = args['head-dir'];
  const outDir = args['out-dir'];

  if (!baseDir || !headDir || !outDir) {
    console.error(
      'Uso: node run-diff.mjs --base-dir <dir> --head-dir <dir> --out-dir <dir> [opcoes]',
    );
    process.exit(64);
  }

  const scope = normalizeScope(args.scope);
  const maxStories = toNumber(args['max-stories'], 40);
  const width = toNumber(args.width, 600);
  const height = toNumber(args.height, 380);
  const themes = parseThemesList(args.themes, args.theme || 'light');
  const primaryTheme = themes[0];
  const textScale = toNumber(args['text-scale'], 1);
  // Device pixel ratio of the captures (1 to 4). 4 keeps text and edges razor-sharp
  // even when cropped components are magnified 2x on retina displays.
  const scale = Math.min(4, Math.max(1, Math.round(toNumber(args.scale, 4))));
  const threshold = toNumber(args.threshold, 0.12);
  const minDiffPercent = toNumber(args['min-diff-percent'], 0.01);
  const indirectMinDiffPercent = toNumber(
    args['indirect-min-diff-percent'],
    0.15,
  );
  const settleMs = toNumber(args['settle-ms'], 300);

  const gitChangedIds = parseIdList(args.components);
  const gitChangedSet = new Set(gitChangedIds);
  // Structural dependents from the impact graph: same threshold as the
  // git-changed components, and the target list of `--scope affected`.
  const directIds = parseIdList(args['direct-components']);

  const baseManifestPath = path.join(baseDir, 'morphix_manifest.json');
  const headManifestPath = path.join(headDir, 'morphix_manifest.json');
  if (!fs.existsSync(baseManifestPath) || !fs.existsSync(headManifestPath)) {
    throw new Error(
      `morphix_manifest.json ausente em base-dir (${baseDir}) ou head-dir (${headDir}).`,
    );
  }

  const baseManifest = readJsonFile(baseManifestPath);
  const headManifest = readJsonFile(headManifestPath);

  const baseById = new Map(
    (baseManifest.components ?? []).map((c) => [c.id, c]),
  );
  const headById = new Map(
    (headManifest.components ?? []).map((c) => [c.id, c]),
  );

  const targetIds = resolveTargetComponentIds({
    baseManifest,
    headManifest,
    gitChangedIds,
    directIds,
    scope,
    maxStories,
  });

  fs.mkdirSync(outDir, { recursive: true });

  const baseServer = await startStaticServer(baseDir);
  const headServer = await startStaticServer(headDir);

  let browser;
  try {
    const executablePath = detectChromeExecutable();
    browser = await chromium.launch({
      ...(executablePath ? { executablePath } : {}),
      headless: true,
      args: ['--no-sandbox', '--disable-dev-shm-usage'],
    });

    const context = await browser.newContext({
      viewport: { width, height },
      deviceScaleFactor: scale,
    });

    async function openPreview(server, components) {
      const id = targetIds.find(cid => components.get(cid)?.stories?.length);
      if (!id) return null;
      const component = components.get(id);
      const viewport = viewportFor(headById.get(id) ?? component, { width, height });
      const page = await prepareMorphixPage(context, viewport);
      await page.goto(buildEmbedUrl({
        origin: server.origin,
        baseHref: server.baseHref,
        componentId: id,
        storyId: component.stories[0].id,
        theme: primaryTheme,
        textScale,
      }), { waitUntil: 'domcontentloaded' });
      // Keep reporting the other side even when this app never starts.
      if (!(await waitForReady(page, 35000))) {
        await page.evaluate(() => { window.__morphixStartupTimeout = true; });
      }
      return page;
    }

    const [basePage, headPage] = await Promise.all([
      openPreview(baseServer, baseById),
      openPreview(headServer, headById),
    ]);

    const captureIssues = [];
    const componentReports = {};
    let changedComponentsCount = 0;
    let totalStoriesCount = 0;
    let changedStoriesCount = 0;
    let globalMaxDiff = 0;
    let globalMaxContentDiff = 0;

    for (const cid of targetIds) {
      const baseComp = baseById.get(cid);
      const headComp = headById.get(cid);
      const baseStories = new Map(
        (baseComp?.stories ?? []).map((s) => [s.id, s]),
      );
      const headStories = new Map(
        (headComp?.stories ?? []).map((s) => [s.id, s]),
      );
      const orderedStoryIds = Array.from(
        new Set([...headStories.keys(), ...baseStories.keys()]),
      );

      // Pages declare a device viewport; everything else uses the run default.
      const compViewport = viewportFor(headComp ?? baseComp, { width, height });
      await Promise.all([
        basePage?.setViewportSize(compViewport),
        headPage?.setViewportSize(compViewport),
      ]);

      const storyReports = {};
      let compMaxDiff = 0;
      let compMaxContentDiff = 0;
      let compChangedStories = 0;
      const isGitChanged = gitChangedSet.has(cid);
      const effThreshold = diffThresholdFor(cid, {
        gitChangedIds: gitChangedSet,
        directIds,
        minDiffPercent,
        indirectMinDiffPercent,
      });

      for (const sid of orderedStoryIds) {
        totalStoriesCount += 1;
        const inBase = baseStories.has(sid);
        const inHead = headStories.has(sid);

        function recordCapture(side, theme, capture, empty) {
          const reason = capture.reason ?? (empty ? 'empty' : null);
          if (!reason) return;
          const issue = { componentId: cid, storyId: sid, theme, side, reason };
          captureIssues.push(issue);
          const message = {
            renderError: 'Falha de renderização do Flutter',
            notReady: 'Flutter não confirmou a prévia',
            empty: 'Captura possivelmente vazia',
          }[reason];
          console.warn(message, JSON.stringify(issue));
        }

        if (inBase && inHead && basePage && headPage) {
          const variants = {};

          for (const activeTheme of themes) {
            const [base, head] = await Promise.all([
              captureStory(basePage, {
                componentId: cid,
                storyId: sid,
                theme: activeTheme,
                textScale,
                settleMs,
              }),
              captureStory(headPage, {
                componentId: cid,
                storyId: sid,
                theme: activeTheme,
                textScale,
                settleMs,
              }),
            ]);

            const baseBuffer = base.buffer;
            const headBuffer = head.buffer;
            const result = comparePngBuffers(baseBuffer, headBuffer, {
              threshold,
              scale,
            });
            const previousIssues = captureIssues.length;
            recordCapture('base', activeTheme, base, result.baseEmpty);
            recordCapture('head', activeTheme, head, result.headEmpty);
            const isVariantChanged = result.diffPercent >= effThreshold;
            const variantEntry = {
              status: isVariantChanged ? 'changed' : 'unchanged',
              diffPixels: result.diffPixels,
              totalPixels: result.totalPixels,
              diffPercent: result.diffPercent,
              contentDiffPercent: result.contentDiffPercent,
              contentAreaPixels: result.contentAreaPixels,
              bbox: result.bbox,
              regions: result.regions,
              width: result.width,
              height: result.height,
            };

            if (isVariantChanged || isGitChanged || captureIssues.length > previousIssues) {
              const isPrimary = activeTheme === primaryTheme;
              const relPrefix = isPrimary
                ? `morphix-diff/${cid}/${sid}`
                : `morphix-diff/${cid}/${sid}/${activeTheme}`;
              const variantDir = isPrimary
                ? path.join(outDir, cid, sid)
                : path.join(outDir, cid, sid, activeTheme);
              fs.mkdirSync(variantDir, { recursive: true });
              fs.writeFileSync(path.join(variantDir, 'base.png'), baseBuffer);
              fs.writeFileSync(path.join(variantDir, 'head.png'), headBuffer);
              fs.writeFileSync(
                path.join(variantDir, 'diff.png'),
                result.diffBuffer,
              );
              variantEntry.baseImage = `${relPrefix}/base.png`;
              variantEntry.headImage = `${relPrefix}/head.png`;
              variantEntry.diffImage = `${relPrefix}/diff.png`;
            }

            variants[activeTheme] = variantEntry;
          }

          const anyChanged = Object.values(variants).some(
            (v) => v.status === 'changed',
          );
          const storyStatus = anyChanged ? 'changed' : 'unchanged';
          const worst = pickWorstVariant(variants);
          const primaryVariant = variants[primaryTheme];

          if (anyChanged) {
            compChangedStories += 1;
            changedStoriesCount += 1;
          }
          compMaxDiff = Math.max(compMaxDiff, worst.diffPercent);
          compMaxContentDiff = Math.max(
            compMaxContentDiff,
            worst.contentDiffPercent,
          );
          globalMaxDiff = Math.max(globalMaxDiff, worst.diffPercent);
          globalMaxContentDiff = Math.max(
            globalMaxContentDiff,
            worst.contentDiffPercent,
          );

          const baseImage = primaryVariant?.baseImage ?? worst.baseImage;
          const headImage = primaryVariant?.headImage ?? worst.headImage;
          const diffImage = primaryVariant?.diffImage ?? worst.diffImage;

          storyReports[sid] = {
            status: storyStatus,
            diffPixels: worst.diffPixels,
            totalPixels: worst.totalPixels,
            diffPercent: worst.diffPercent,
            contentDiffPercent: worst.contentDiffPercent,
            contentAreaPixels: worst.contentAreaPixels,
            bbox: worst.bbox,
            width: worst.width,
            height: worst.height,
            ...(baseImage ? { baseImage } : {}),
            ...(headImage ? { headImage } : {}),
            ...(diffImage ? { diffImage } : {}),
            variants,
          };
        } else if (!inBase && inHead && headPage) {
          const variants = {};
          for (const activeTheme of themes) {
            const capture = await captureStory(headPage, {
              componentId: cid,
              storyId: sid,
              theme: activeTheme,
              textScale,
              settleMs,
            });
            const headBuffer = capture.buffer;
            recordCapture('head', activeTheme, capture, isUniformPng(headBuffer));
            const isPrimary = activeTheme === primaryTheme;
            const relPrefix = isPrimary
              ? `morphix-diff/${cid}/${sid}`
              : `morphix-diff/${cid}/${sid}/${activeTheme}`;
            const variantDir = isPrimary
              ? path.join(outDir, cid, sid)
              : path.join(outDir, cid, sid, activeTheme);
            fs.mkdirSync(variantDir, { recursive: true });
            fs.writeFileSync(path.join(variantDir, 'head.png'), headBuffer);

            variants[activeTheme] = {
              status: 'added',
              diffPixels: width * height * scale * scale,
              totalPixels: width * height * scale * scale,
              diffPercent: 100,
              contentDiffPercent: 100,
              contentAreaPixels: width * height * scale * scale,
              bbox: null,
              width: width * scale,
              height: height * scale,
              headImage: `${relPrefix}/head.png`,
            };
          }

          compChangedStories += 1;
          changedStoriesCount += 1;
          compMaxDiff = Math.max(compMaxDiff, 100);
          compMaxContentDiff = Math.max(compMaxContentDiff, 100);
          globalMaxDiff = Math.max(globalMaxDiff, 100);
          globalMaxContentDiff = Math.max(globalMaxContentDiff, 100);

          storyReports[sid] = {
            status: 'added',
            diffPixels: width * height * scale * scale,
            totalPixels: width * height * scale * scale,
            diffPercent: 100,
            contentDiffPercent: 100,
            contentAreaPixels: width * height * scale * scale,
            bbox: null,
            width: width * scale,
            height: height * scale,
            headImage: variants[primaryTheme].headImage,
            variants,
          };
        } else if (inBase && !inHead && basePage) {
          const variants = {};
          for (const activeTheme of themes) {
            const capture = await captureStory(basePage, {
              componentId: cid,
              storyId: sid,
              theme: activeTheme,
              textScale,
              settleMs,
            });
            const baseBuffer = capture.buffer;
            recordCapture('base', activeTheme, capture, isUniformPng(baseBuffer));
            const isPrimary = activeTheme === primaryTheme;
            const relPrefix = isPrimary
              ? `morphix-diff/${cid}/${sid}`
              : `morphix-diff/${cid}/${sid}/${activeTheme}`;
            const variantDir = isPrimary
              ? path.join(outDir, cid, sid)
              : path.join(outDir, cid, sid, activeTheme);
            fs.mkdirSync(variantDir, { recursive: true });
            fs.writeFileSync(path.join(variantDir, 'base.png'), baseBuffer);

            variants[activeTheme] = {
              status: 'removed',
              diffPixels: width * height * scale * scale,
              totalPixels: width * height * scale * scale,
              diffPercent: 100,
              contentDiffPercent: 100,
              contentAreaPixels: width * height * scale * scale,
              bbox: null,
              width: width * scale,
              height: height * scale,
              baseImage: `${relPrefix}/base.png`,
            };
          }

          compChangedStories += 1;
          changedStoriesCount += 1;
          compMaxDiff = Math.max(compMaxDiff, 100);
          compMaxContentDiff = Math.max(compMaxContentDiff, 100);
          globalMaxDiff = Math.max(globalMaxDiff, 100);
          globalMaxContentDiff = Math.max(globalMaxContentDiff, 100);

          storyReports[sid] = {
            status: 'removed',
            diffPixels: width * height * scale * scale,
            totalPixels: width * height * scale * scale,
            diffPercent: 100,
            contentDiffPercent: 100,
            contentAreaPixels: width * height * scale * scale,
            bbox: null,
            width: width * scale,
            height: height * scale,
            baseImage: variants[primaryTheme].baseImage,
            variants,
          };
        }
      }

      let compStatus = 'unchanged';
      if (!baseComp && headComp) {
        compStatus = 'added';
      } else if (baseComp && !headComp) {
        compStatus = 'removed';
      } else if (compChangedStories > 0) {
        compStatus = 'changed';
      }

      if (compStatus !== 'unchanged') {
        changedComponentsCount += 1;
      }

      componentReports[cid] = {
        status: compStatus,
        maxDiffPercent: Number(compMaxDiff.toFixed(3)),
        maxContentDiffPercent: Number(compMaxContentDiff.toFixed(2)),
        changedStories: compChangedStories,
        totalStories: orderedStoryIds.length,
        stories: storyReports,
      };
    }

    const report = {
      schemaVersion: 1,
      generatedAt: new Date().toISOString(),
      baseBranch:
        args['base-branch'] || baseManifest.build?.branch || 'main',
      baseSlug: args['base-slug'] || baseManifest.build?.branchSlug || 'main',
      baseSha: args['base-sha'] || baseManifest.build?.shortSha || '',
      headBranch:
        args['head-branch'] || headManifest.build?.branch || 'head',
      headSlug: args['head-slug'] || headManifest.build?.branchSlug || 'head',
      headSha: args['head-sha'] || headManifest.build?.shortSha || '',
      scope,
      viewport: { width, height },
      scale,
      theme: primaryTheme,
      themes,
      textScale,
      summary: {
        totalComponents: targetIds.length,
        changedComponents: changedComponentsCount,
        totalStories: totalStoriesCount,
        changedStories: changedStoriesCount,
        maxDiffPercent: Number(globalMaxDiff.toFixed(3)),
        maxContentDiffPercent: Number(globalMaxContentDiff.toFixed(2)),
      },
      ...(captureIssues.length ? { captureIssues } : {}),
      components: componentReports,
    };

    const reportPath = path.join(outDir, 'report.json');
    fs.writeFileSync(reportPath, `${JSON.stringify(report, null, 2)}\n`);

    console.log(
      `Morphix Visual Diff: ${changedComponentsCount}/${targetIds.length} componente(s) e ${changedStoriesCount}/${totalStoriesCount} story(ies) com alteracao visual (max componente ${report.summary.maxContentDiffPercent}% · tela ${report.summary.maxDiffPercent}% · temas: ${themes.join(',')}). Capturas a verificar: ${captureIssues.length}.`,
    );
  } finally {
    if (browser) {
      await browser.close().catch(() => {});
    }
    await Promise.all([baseServer.close(), headServer.close()]);
  }
}

main().catch((error) => {
  console.error('Erro ao executar Morphix Visual Diff:', error);
  process.exit(1);
});
