#!/usr/bin/env bash
set -euo pipefail
root=$(git rev-parse --show-toplevel)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
(cd "$root/packages/morphix_mcp" && dart compile exe bin/morphix_mcp.dart -o "$work/morphix_mcp")
cd "$root/morphix_design_system"
dart run morphix catalog build --json > "$work/catalog.json"
dart run morphix catalog search button --json > "$work/search.json"
dart run morphix catalog show ds_button --json > "$work/show.json"
node "$root/tools/ci/check-catalog-mcp.mjs" "$work/morphix_mcp" "$root" "$work"
