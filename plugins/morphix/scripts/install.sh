#!/bin/sh
# Installs the Morphix skills and MCP server for clients without a plugin
# format that carries them (OpenCode, and any client that reads
# .agents/skills). Claude Code, GitHub Copilot and VS Code use the plugin.
#
# Usage: install.sh --client opencode|agents [--project <dir>] [--force]
#
# - Copies the skills into the project (.opencode/skills or .agents/skills).
#   An existing skill folder is kept unless --force.
# - opencode: adds the "morphix" MCP server to opencode.json when the file
#   does not exist; otherwise prints the entry to paste.
set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
PLUGIN=$(dirname "$HERE")
CLIENT=""
PROJECT=$PWD
FORCE=0
while [ $# -gt 0 ]; do
  case "$1" in
    --client) CLIENT="${2:-}"; shift 2 ;;
    --project) PROJECT="${2:-}"; shift 2 ;;
    --force) FORCE=1; shift ;;
    *) echo "Argumento desconhecido: $1" >&2; exit 64 ;;
  esac
done
case "$CLIENT" in
  opencode) DEST="$PROJECT/.opencode/skills" ;;
  agents) DEST="$PROJECT/.agents/skills" ;;
  *) echo "Use --client opencode ou --client agents." >&2; exit 64 ;;
esac

mkdir -p "$DEST"
for skill in "$PLUGIN"/skills/*/; do
  name=$(basename "$skill")
  if [ -e "$DEST/$name" ] && [ "$FORCE" -eq 0 ]; then
    echo "Mantido (ja existe): $DEST/$name"
    continue
  fi
  rm -rf "$DEST/$name"
  cp -R "$skill" "$DEST/$name"
  echo "Skill: $DEST/$name"
done

if [ "$CLIENT" = "opencode" ]; then
  entry=$(cat <<JSON
    "morphix": {
      "type": "local",
      "command": ["sh", "$PLUGIN/scripts/morphix-mcp"],
      "environment": { "MORPHIX_ROOT": "$PROJECT" }
    }
JSON
)
  if [ -e "$PROJECT/opencode.json" ]; then
    echo ""
    echo "opencode.json ja existe; adicione em \"mcp\" > \"servers\":"
    echo "$entry"
  else
    cat >"$PROJECT/opencode.json" <<JSON
{
  "\$schema": "https://opencode.ai/config.json",
  "mcp": {
    "servers": {
$entry
    }
  }
}
JSON
    echo "Criado: $PROJECT/opencode.json"
  fi
fi
echo ""
echo "Pronto. Confira o MCP com: sh $PLUGIN/scripts/morphix-mcp --check"
