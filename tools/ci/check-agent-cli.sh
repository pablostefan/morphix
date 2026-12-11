#!/usr/bin/env bash
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Compile the isolated app, then compare the SDK bridge with its direct CLI.
(cd "$root/packages/morphix_mcp" && dart compile exe bin/morphix_mcp.dart -o "$work/morphix-mcp")
export MORPHIX_MCP_FIXTURES="$root/packages/morphix_mcp/test/fixtures"
export MORPHIX_MCP_TEST_BINARY="$work/morphix-mcp"
cat > "$work/fixture-mcp" <<'SH'
#!/bin/sh
exec "$MORPHIX_MCP_TEST_BINARY" --repo example/design --fixtures "$MORPHIX_MCP_FIXTURES" "$@"
SH
chmod +x "$work/fixture-mcp"
export MORPHIX_MCP_EXECUTABLE="$work/fixture-mcp"

# A temporary empty workspace ensures no real repository or credential is read.
set +e
"$work/fixture-mcp" --workspace "$work" report --pr 12 --json > "$work/direct.json"
direct_status=$?
(cd "$root/morphix_design_system" && dart run morphix report --dir "$work" --pr 12 --json) > "$work/bridge.json"
bridge_status=$?
set -e
[[ "$direct_status" -eq "$bridge_status" && ( "$direct_status" -eq 0 || "$direct_status" -eq 2 ) ]]
node - "$work" <<'JS'
const fs = require('node:fs');
const assert = require('node:assert/strict');
const dir = process.argv[2];
const direct = JSON.parse(fs.readFileSync(`${dir}/direct.json`, 'utf8'));
const bridge = JSON.parse(fs.readFileSync(`${dir}/bridge.json`, 'utf8'));
assert.deepEqual(bridge, direct);
assert.equal(fs.readFileSync(`${dir}/impact-report.md`, 'utf8'), direct.markdown);
assert.match(direct.markdown, /DsButton/);
JS

# An existing hardlink must not cause the report to overwrite its other name.
printf 'preserve me' > "$work/original.txt"
rm "$work/impact-report.md"
ln "$work/original.txt" "$work/impact-report.md"
set +e
(cd "$root/morphix_design_system" && dart run morphix report --dir "$work" --pr 12 --json) > "$work/hardlink.json"
hardlink_status=$?
set -e
[[ "$hardlink_status" -eq "$direct_status" && "$(cat "$work/original.txt")" == 'preserve me' ]]

# AG0 dogfood: the real design system should produce a usable component entry.
(
  cd "$root/morphix_design_system"
  dart run morphix catalog build --json > "$work/catalog.json"
  dart run morphix catalog search button --json > "$work/search.json"
  dart run morphix catalog show ds_button --json > "$work/show.json"
)
node - "$work" <<'JS'
const fs = require('node:fs');
const assert = require('node:assert/strict');
const dir = process.argv[2];
const build = JSON.parse(fs.readFileSync(`${dir}/catalog.json`, 'utf8'));
const search = JSON.parse(fs.readFileSync(`${dir}/search.json`, 'utf8'));
const show = JSON.parse(fs.readFileSync(`${dir}/show.json`, 'utf8'));
assert.ok(['ok', 'partial'].includes(build.status));
assert.equal(search.freshness, 'verified');
assert.ok(search.results.some(result => result.id === 'ds_button'));
const entry = show;
assert.equal(entry.id, 'ds_button');
assert.equal(entry.import, 'package:morphix_design_system/morphix_design_system.dart');
assert.ok(entry.constructors.length > 0);
JS

node "$root/tools/ci/check-catalog-mcp.mjs" "$work/morphix-mcp" "$root" "$work"
