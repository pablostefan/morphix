import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';

test('runner isolates capture issues by side, story and theme', {
  skip: !process.env.CHROME_PATH && !fs.existsSync('/usr/bin/google-chrome'),
}, (t) => {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'morphix-capture-'));
  t.after(() => fs.rmSync(root, { recursive: true, force: true }));
  for (const side of ['base', 'head']) {
    const dir = path.join(root, side);
    fs.mkdirSync(dir);
    const stories = ['broken', 'blank', 'valid', side].map(id => ({ id }));
    fs.writeFileSync(path.join(dir, 'morphix_manifest.json'),
      JSON.stringify({ components: [{ id: 'screen', stories, viewport: { width: 390, height: 844 } }] }));
    fs.writeFileSync(path.join(dir, 'index.html'), `<body><script>
      function render({componentId, storyId, theme}) {
        const event = {source: 'morphix-flutter', componentId, storyId, theme};
        document.body.textContent = ['broken', 'valid'].includes(storyId) ? 'Title' : '';
        if (storyId === 'head') {
          postMessage({...event, type: 'ready', found: false}, '*');
          return;
        }
        postMessage({...event, type: 'ready', found: true}, '*');
      }
      onmessage = e => {
        if (typeof e.data !== 'string') return;
        const data = JSON.parse(e.data);
        if (data.type === 'sync') render(data);
      };
      if (location.search.includes('morphixCapture=1') && '${side}' === 'head') {
        postMessage({source: 'morphix-flutter', componentId: 'screen',
          storyId: 'broken', theme: 'light', type: 'renderError'}, '*');
      }
      render({componentId: 'screen', storyId: 'broken', theme: 'light'});
    </script>`);
  }
  execFileSync(process.execPath, [
    fileURLToPath(new URL('../src/run-diff.mjs', import.meta.url)),
    '--base-dir', path.join(root, 'base'), '--head-dir', path.join(root, 'head'),
    '--out-dir', root, '--scale', '1', '--themes', 'light,dark', '--scope', 'all',
    '--settle-ms', '5',
  ], { stdio: 'pipe', timeout: 60000 });
  const report = JSON.parse(fs.readFileSync(path.join(root, 'report.json')));
  for (const id of ['base', 'head']) {
    const story = report.components.screen.stories[id];
    for (const capture of [story, story.variants.light, story.variants.dark]) {
      assert.equal(capture.width, 390);
      assert.equal(capture.height, 844);
      assert.equal(capture.totalPixels, 390 * 844);
    }
  }
  assert.equal(report.summary.captureFailures, 1);
  assert.equal(report.summary.captureWarnings, 4);
  const issues = report.captureIssues.map(i => [i.storyId, i.side, i.theme, i.reason].join('/'));
  assert.deepEqual(issues.sort(), [
    'broken/head/light/renderError',
    ...['light', 'dark'].flatMap(theme => [
      'blank/base/' + theme + '/empty', 'blank/head/' + theme + '/empty',
      'base/base/' + theme + '/empty', 'head/head/' + theme + '/notReady',
    ]),
  ].sort());
  assert.ok(fs.existsSync(path.join(root, 'screen/blank/head.png')));
});
