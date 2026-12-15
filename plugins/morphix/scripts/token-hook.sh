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

unset CLAUDE_PLUGIN_OPTION_GITHUB_TOKEN MORPHIX_GITHUB_TOKEN GITHUB_TOKEN GH_TOKEN
command -v python3 >/dev/null 2>&1 && command -v dart >/dev/null 2>&1 || {
  echo "Morphix: verificacao indisponivel sem Python 3 e Dart." >&2
  exit 2
}
exec python3 -c '
import json, os, pathlib, subprocess, sys
event = json.load(sys.stdin)
path = event.get("tool_input", {}).get("file_path", "")
if not path.endswith(".dart") or path.endswith((".g.dart", ".freezed.dart", ".mocks.dart")):
    sys.exit(0)
root = pathlib.Path(os.environ.get("CLAUDE_PROJECT_DIR") or os.getcwd()).resolve()
file = (root / path).resolve()
if root not in file.parents or not file.is_file():
    sys.exit(0)
for folder in file.parents:
    spec = folder / "pubspec.yaml"
    if spec.is_file() and any(line.lstrip().startswith("morphix:") for line in spec.read_text().splitlines()):
        break
    if folder == root:
        sys.exit(0)
check = subprocess.run(["dart", "run", "morphix", "tokens", "check", str(file), "--json"],
                       cwd=folder, capture_output=True, text=True)
try:
    report = json.loads(check.stdout) if check.returncode == 0 else {}
except ValueError:
    report = {}
if report.get("status") == "findings":
    print("Morphix: valores fora do design system", file=sys.stderr)
    for item in report["findings"]:
        print(item.get("line"), item.get("message"), file=sys.stderr)
    sys.exit(2)
if report.get("status") not in ("ok", "no_changes"):
    print("Morphix: verificacao inconclusiva. Confira dart run morphix tokens check --json.", file=sys.stderr)
    sys.exit(2)
'
