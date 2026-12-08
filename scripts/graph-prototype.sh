#!/usr/bin/env bash
# Protótipo G0 do grafo de impacto (não faz parte do CLI do Morphix).
# Roda `dartograph impact --changed` para um token, um componente e o tema do
# morphix_design_system e imprime o JSON de cada um.
# Requer: dart pub global activate dartograph (0.17.0) e `flutter pub get` no DS.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PKG="${1:-$ROOT/morphix_design_system}"
TARGETS=(
  lib/src/tokens/ds_spacing.dart
  lib/src/widgets/actions/ds_button.dart
  lib/src/theme/ds_theme.dart
)

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

for target in "${TARGETS[@]}"; do
  printf '["%s"]\n' "$target" >"$TMP/changes.json"
  echo "=== dartograph impact --changed $target ===" >&2
  time dartograph impact --changed "$TMP/changes.json" --format json "$PKG"
done
