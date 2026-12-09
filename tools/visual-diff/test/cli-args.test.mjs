import assert from 'node:assert/strict';
import test from 'node:test';
import { parseCliArgs } from '../src/cli-args.mjs';

test('an empty value is kept as the value and does not swallow the next flag', () => {
  // '' does not start with `--`, so it is consumed as the value of --components.
  assert.deepEqual(
    parseCliArgs(['--components', '', '--direct-components', 'a,b']),
    { components: '', 'direct-components': 'a,b' },
  );
});

test('supports the --key=value form', () => {
  assert.deepEqual(parseCliArgs(['--scope=affected', '--max=3']), { scope: 'affected', max: '3' });
});

test('a flag without a value becomes "true"', () => {
  assert.deepEqual(parseCliArgs(['--scope', 'all', '--verbose']), { scope: 'all', verbose: 'true' });
  assert.deepEqual(parseCliArgs(['--a', '--b', 'x']), { a: 'true', b: 'x' });
});

test('positional tokens are ignored', () => {
  assert.deepEqual(parseCliArgs(['stray', '--a', '1']), { a: '1' });
});
