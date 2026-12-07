import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { chromium } from 'playwright-core';
import {
  comparePngBuffers,
  extractBaseHref,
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

function parseCliArgs(argv) {
  const args = {};
  for (let i = 0; i < argv.length; i += 1) {
    const token = argv[i];
    if (!token.startsWith('--')) continue;
    const eqIndex = token.indexOf('=');
    if (eqIndex !== -1) {
      const key = token.slice(2, eqIndex);
      args[key] = token.slice(eqIndex + 1);
      continue;
    }
    const key = token.slice(2);
    const next = argv[i + 1];
    if (next !== undefined && !next.startsWith('--')) {
      args[key] = next;
      i += 1;
    } else {
      args[key] = 'true';
    }
  }
  return args;
}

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
    window.__morphixReadyEvents = [];
    window.addEventListener('message', (event) => {
      let data = event.data;
      if (typeof data === 'string') {
        try {
          data = JSON.parse(data);
        } catch {
          return;
        }
      }
      if (
        data &&
        typeof data === 'object' &&
        data.source === 'morphix-flutter' &&
        data.type === 'ready'
      ) {
        window.__morphixReadyEvents.push({
          componentId: data.componentId,
          storyId: data.storyId,
          found: Boolean(data.found),
          ts: Date.now(),
        });
      }
    });
  });
  return page;
}

async function waitForMatchingReady(
  page,
  { componentId, storyId, sinceIndex = 0, timeoutMs = 35000 },
) {
  await page.waitForFunction(
    ({ cid, sid, minIdx }) => {
      const list = window.__morphixReadyEvents || [];
      for (let i = minIdx; i < list.length; i += 1) {
        const item = list[i];
        if (item && item.componentId === cid && item.storyId === sid) {
          return true;
        }
      }
      return false;
    },
    { cid: componentId, sid: storyId, minIdx: sinceIndex },
    { timeout: timeoutMs },
  );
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

async function switchPageStory(page, { componentId, storyId, theme, settleMs }) {
  const startCount = await page.evaluate(
    () => (window.__morphixReadyEvents || []).length,
  );
  await page.evaluate(
    ({ cid, sid, stageTheme }) => {
      window.postMessage(
        JSON.stringify({
          source: 'morphix-studio',
          type: 'sync',
          componentId: cid,
          storyId: sid,
          theme: stageTheme,
          textScale: 1,
          bg: 'surface',
          zoom: 1,
        }),
        '*',
      );
    },
    { cid: componentId, sid: storyId, stageTheme: theme },
  );

  try {
    await waitForMatchingReady(page, {
      componentId,
      storyId,
      sinceIndex: startCount,
      timeoutMs: 12000,
    });
  } catch {
    await page.evaluate(() => {
      window.postMessage(
        JSON.stringify({ source: 'morphix-studio', type: 'ping' }),
        '*',
      );
    });
    await waitForMatchingReady(page, {
      componentId,
      storyId,
      sinceIndex: startCount,
      timeoutMs: 8000,
    }).catch(() => {});
  }

  await settleFlutterRender(page, settleMs);
}

function buildEmbedUrl({ origin, baseHref, componentId, storyId, theme }) {
  const url = new URL(baseHref || '/', origin);
  url.searchParams.set('embed', '1');
  if (componentId) url.searchParams.set('component', componentId);
  if (storyId) url.searchParams.set('story', storyId);
  url.searchParams.set('theme', theme);
  url.searchParams.set('textScale', '1');
  url.searchParams.set('bg', 'surface');
  url.searchParams.set('zoom', '1');
  return url.toString();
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

  const scope = ['auto', 'changed', 'all'].includes(args.scope)
    ? args.scope
    : 'auto';
  const maxStories = toNumber(args['max-stories'], 40);
  const width = toNumber(args.width, 600);
  const height = toNumber(args.height, 380);
  const theme = args.theme === 'dark' ? 'dark' : 'light';
  const threshold = toNumber(args.threshold, 0.12);
  const minDiffPercent = toNumber(args['min-diff-percent'], 0.01);
  const indirectMinDiffPercent = toNumber(
    args['indirect-min-diff-percent'],
    0.15,
  );
  const settleMs = toNumber(args['settle-ms'], 300);

  const gitChangedIds = (args.components || '')
    .split(',')
    .map((s) => s.trim())
    .filter(Boolean);
  const gitChangedSet = new Set(gitChangedIds);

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
      deviceScaleFactor: 1,
    });

    const firstBaseComp = baseManifest.components?.[0];
    const firstHeadComp = headManifest.components?.[0];

    const hasBaseEntries = targetIds.some((cid) => baseById.has(cid));
    const hasHeadEntries = targetIds.some((cid) => headById.has(cid));

    const basePage = hasBaseEntries
      ? await prepareMorphixPage(context, { width, height })
      : null;
    const headPage = hasHeadEntries
      ? await prepareMorphixPage(context, { width, height })
      : null;

    await Promise.all([
      basePage
        ? (async () => {
            const cid = firstBaseComp?.id ?? '';
            const sid = firstBaseComp?.stories?.[0]?.id ?? '';
            await basePage.goto(
              buildEmbedUrl({
                origin: baseServer.origin,
                baseHref: baseServer.baseHref,
                componentId: cid,
                storyId: sid,
                theme,
              }),
              { waitUntil: 'domcontentloaded' },
            );
            await waitForMatchingReady(basePage, {
              componentId: cid,
              storyId: sid,
              sinceIndex: 0,
              timeoutMs: 35000,
            });
            await settleFlutterRender(basePage, settleMs);
          })()
        : Promise.resolve(),
      headPage
        ? (async () => {
            const cid = firstHeadComp?.id ?? '';
            const sid = firstHeadComp?.stories?.[0]?.id ?? '';
            await headPage.goto(
              buildEmbedUrl({
                origin: headServer.origin,
                baseHref: headServer.baseHref,
                componentId: cid,
                storyId: sid,
                theme,
              }),
              { waitUntil: 'domcontentloaded' },
            );
            await waitForMatchingReady(headPage, {
              componentId: cid,
              storyId: sid,
              sinceIndex: 0,
              timeoutMs: 35000,
            });
            await settleFlutterRender(headPage, settleMs);
          })()
        : Promise.resolve(),
    ]);

    const componentReports = {};
    let changedComponentsCount = 0;
    let totalStoriesCount = 0;
    let changedStoriesCount = 0;
    let globalMaxDiff = 0;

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

      const storyReports = {};
      let compMaxDiff = 0;
      let compChangedStories = 0;
      const isGitChanged = gitChangedSet.has(cid);
      const effThreshold = isGitChanged
        ? minDiffPercent
        : indirectMinDiffPercent;

      for (const sid of orderedStoryIds) {
        totalStoriesCount += 1;
        const inBase = baseStories.has(sid);
        const inHead = headStories.has(sid);

        if (inBase && inHead && basePage && headPage) {
          await Promise.all([
            switchPageStory(basePage, {
              componentId: cid,
              storyId: sid,
              theme,
              settleMs,
            }),
            switchPageStory(headPage, {
              componentId: cid,
              storyId: sid,
              theme,
              settleMs,
            }),
          ]);

          const [baseBuffer, headBuffer] = await Promise.all([
            basePage.screenshot({ type: 'png' }),
            headPage.screenshot({ type: 'png' }),
          ]);

          const result = comparePngBuffers(baseBuffer, headBuffer, {
            threshold,
          });
          const isChanged = result.diffPercent >= effThreshold;
          const storyStatus = isChanged ? 'changed' : 'unchanged';

          if (isChanged) {
            compChangedStories += 1;
            changedStoriesCount += 1;
          }
          if (result.diffPercent > compMaxDiff) {
            compMaxDiff = result.diffPercent;
          }
          if (result.diffPercent > globalMaxDiff) {
            globalMaxDiff = result.diffPercent;
          }

          const storyEntry = {
            status: storyStatus,
            diffPixels: result.diffPixels,
            totalPixels: result.totalPixels,
            diffPercent: result.diffPercent,
            width: result.width,
            height: result.height,
          };

          if (isChanged || isGitChanged) {
            const storyDir = path.join(outDir, cid, sid);
            fs.mkdirSync(storyDir, { recursive: true });
            fs.writeFileSync(path.join(storyDir, 'base.png'), baseBuffer);
            fs.writeFileSync(path.join(storyDir, 'head.png'), headBuffer);
            fs.writeFileSync(
              path.join(storyDir, 'diff.png'),
              result.diffBuffer,
            );
            storyEntry.baseImage = `morphix-diff/${cid}/${sid}/base.png`;
            storyEntry.headImage = `morphix-diff/${cid}/${sid}/head.png`;
            storyEntry.diffImage = `morphix-diff/${cid}/${sid}/diff.png`;
          }

          storyReports[sid] = storyEntry;
        } else if (!inBase && inHead && headPage) {
          await switchPageStory(headPage, {
            componentId: cid,
            storyId: sid,
            theme,
            settleMs,
          });
          const headBuffer = await headPage.screenshot({ type: 'png' });
          const storyDir = path.join(outDir, cid, sid);
          fs.mkdirSync(storyDir, { recursive: true });
          fs.writeFileSync(path.join(storyDir, 'head.png'), headBuffer);

          compChangedStories += 1;
          changedStoriesCount += 1;
          compMaxDiff = Math.max(compMaxDiff, 100);
          globalMaxDiff = Math.max(globalMaxDiff, 100);

          storyReports[sid] = {
            status: 'added',
            diffPixels: width * height,
            totalPixels: width * height,
            diffPercent: 100,
            width,
            height,
            headImage: `morphix-diff/${cid}/${sid}/head.png`,
          };
        } else if (inBase && !inHead && basePage) {
          await switchPageStory(basePage, {
            componentId: cid,
            storyId: sid,
            theme,
            settleMs,
          });
          const baseBuffer = await basePage.screenshot({ type: 'png' });
          const storyDir = path.join(outDir, cid, sid);
          fs.mkdirSync(storyDir, { recursive: true });
          fs.writeFileSync(path.join(storyDir, 'base.png'), baseBuffer);

          compChangedStories += 1;
          changedStoriesCount += 1;
          compMaxDiff = Math.max(compMaxDiff, 100);
          globalMaxDiff = Math.max(globalMaxDiff, 100);

          storyReports[sid] = {
            status: 'removed',
            diffPixels: width * height,
            totalPixels: width * height,
            diffPercent: 100,
            width,
            height,
            baseImage: `morphix-diff/${cid}/${sid}/base.png`,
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
      viewport: { width, height },
      theme,
      summary: {
        totalComponents: targetIds.length,
        changedComponents: changedComponentsCount,
        totalStories: totalStoriesCount,
        changedStories: changedStoriesCount,
        maxDiffPercent: Number(globalMaxDiff.toFixed(3)),
      },
      components: componentReports,
    };

    const reportPath = path.join(outDir, 'report.json');
    fs.writeFileSync(reportPath, `${JSON.stringify(report, null, 2)}\n`);

    console.log(
      `Morphix Visual Diff: ${changedComponentsCount}/${targetIds.length} componente(s) e ${changedStoriesCount}/${totalStoriesCount} story(ies) com alteracao visual (max ${report.summary.maxDiffPercent}%).`,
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
