#!/bin/sh
# Optional PostToolUse hook: after the agent edits a .dart file, checks the
# changed lines against the design-system tokens (`dart run morphix tokens
# check <file>`). Off by default; turned on by the plugin option token_hook.
# Exit 2 hands the findings back to the agent; it never blocks the edit.
set -u

case "${CLAUDE_PLUGIN_OPTION_TOKEN_HOOK:-${MORPHIX_TOKEN_HOOK:-false}}" in
  true | 1 | yes) ;;
  *) exit 0 ;;
esac

input=$(cat)
file=$(printf '%s' "$input" | sed -n 's/.*"file_path"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)
case "$file" in
  *.dart) ;;
  *) exit 0 ;;
esac
case "$file" in
  *.g.dart | *.freezed.dart | *.mocks.dart) exit 0 ;;
esac
[ -f "$file" ] || exit 0

# The package that has morphix in its pubspec runs the check.
dir=$(dirname "$file")
pkg=""
while [ "$dir" != "/" ] && [ -n "$dir" ]; do
  if [ -f "$dir/pubspec.yaml" ] && grep -q '^[[:space:]]*morphix:' "$dir/pubspec.yaml"; then
    pkg="$dir"
    break
  fi
  dir=$(dirname "$dir")
done
[ -n "$pkg" ] || exit 0
command -v dart >/dev/null 2>&1 || exit 0

out=$(cd "$pkg" && dart run morphix tokens check "$file" --fail-on-findings 2>/dev/null)
status=$?
if [ "$status" -eq 1 ]; then
  printf '%s\n%s\n' "Morphix: valores fora do design system no que voce acabou de editar:" "$out" >&2
  exit 2
fi
exit 0
