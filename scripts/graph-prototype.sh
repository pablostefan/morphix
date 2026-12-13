#!/usr/bin/env bash
# Protótipo G0 do grafo de impacto (não faz parte do CLI do Morphix).
# Roda `dartograph impact --changed` para um token, um componente e um tema do
# DS de exemplo externo e imprime o JSON de cada um.
# Requer: dart pub global activate dartograph (0.17.0) e `flutter pub get` no DS.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ $# -gt 1 ]]; then
  echo "usage: $0 [path-to-ds-playground]" >&2
  exit 2
fi
PKG="${1:-${MORPHIX_DS_PATH:-$ROOT/playground}}"
if [[ "$PKG" != /* ]]; then
  PKG="$ROOT/$PKG"
fi
if [[ ! -d "$PKG" ]]; then
  echo "DS playground not found: $PKG" >&2
  echo "Pass its path as an argument or set MORPHIX_DS_PATH." >&2
  exit 2
fi
TARGETS=(
  lib/src/tokens/ds_spacing.dart
  lib/src/widgets/actions/ds_button.dart
  lib/src/morphix/themes.dart
)

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

for target in "${TARGETS[@]}"; do
  printf '["%s"]\n' "$target" >"$TMP/changes.json"
  echo "=== dartograph impact --changed $target ===" >&2
  time dartograph impact --changed "$TMP/changes.json" --format json "$PKG"
done
