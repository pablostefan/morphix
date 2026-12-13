#!/usr/bin/env bash
set -euo pipefail
root=$(git rev-parse --show-toplevel)
if [[ $# -gt 1 ]]; then
  echo "usage: $0 [path-to-ds-playground]" >&2
  exit 2
fi
ds_path="${1:-${MORPHIX_DS_PATH:-$root/playground}}"
if [[ "$ds_path" != /* ]]; then
  ds_path="$root/$ds_path"
fi
if [[ ! -d "$ds_path" ]]; then
  echo "DS playground not found: $ds_path" >&2
  echo "Pass its path as an argument or set MORPHIX_DS_PATH." >&2
  exit 2
fi
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
(cd "$root/packages/morphix_mcp" && dart compile exe bin/morphix_mcp.dart -o "$work/morphix_mcp")
cd "$ds_path"
dart run morphix catalog build --json > "$work/catalog.json"
dart run morphix catalog search button --json > "$work/search.json"
dart run morphix catalog show ds_button --json > "$work/show.json"
node "$root/tools/ci/check-catalog-mcp.mjs" "$work/morphix_mcp" "$ds_path" "$work"
