#!/bin/sh
# Project-local configuration. Copilot and Codex get skills via marketplace.
# Usage: install.sh --client opencode|copilot|codex|agents [--project <dir>] [--profile <list>] [--review-bot <login>] [--force]
set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
PLUGIN=$(dirname "$HERE")
CLIENT=""
PROJECT=$PWD
PROFILE=""
BOT=""
FORCE=0
SKILLS_ONLY=0
while [ $# -gt 0 ]; do
  case "$1" in
    --client|--project|--profile|--review-bot)
      if [ $# -lt 2 ] || [ -z "$2" ]; then
        echo "Argumento ausente para $1" >&2; exit 64
      fi
      case "$1" in
        --client) CLIENT=$2 ;;
        --project) PROJECT=$2 ;;
        --profile) PROFILE=$2 ;;
        --review-bot) BOT=$2 ;;
      esac
      shift 2 ;;
    --force) FORCE=1; shift ;;
    --skills-only) SKILLS_ONLY=1; shift ;;
    *) echo "Argumento desconhecido: $1" >&2; exit 64 ;;
  esac
done
if [ ! -d "$PROJECT" ]; then
  echo "Diretorio de projeto inexistente: $PROJECT" >&2; exit 66
fi
PROJECT=$(cd "$PROJECT" && pwd -P)
case "$CLIENT" in
  opencode) DEST="$PROJECT/.opencode/skills" ;;
  agents) DEST="$PROJECT/.agents/skills" ;;
  copilot|codex) DEST="" ;;
  *) echo "Use --client opencode, copilot, codex ou agents." >&2; exit 64 ;;
esac
if [ "$CLIENT" = agents ] && [ -n "$PROFILE$BOT" ]; then
  echo "O cliente agents instala somente skills, sem perfil ou bot MCP." >&2
  exit 64
fi
case "$PROFILE" in *[!a-z,]*) echo "Perfil invalido." >&2; exit 64 ;; esac
profiles='dev|review|release|support'
if [ -n "$PROFILE" ] && ! printf '%s' "$PROFILE" | grep -Eq "^(all|($profiles)(,($profiles))*)$"; then
  echo "Perfil invalido: $PROFILE" >&2
  exit 64
fi
if [ -n "$BOT" ]; then
  case "${BOT%\[bot\]}" in
    ''|-*|*-|*[!a-zA-Z0-9-]*) echo "Login do bot invalido." >&2; exit 64 ;;
  esac
fi
if [ "$CLIENT" != agents ] && [ "$SKILLS_ONLY" -eq 0 ]; then
  command -v python3 >/dev/null 2>&1 || { echo "Python 3 necessario." >&2; exit 69; }
fi

if [ -n "$DEST" ]; then
  if [ -L "$(dirname "$DEST")" ] || [ -L "$DEST" ]; then
    echo "Destino de skills aponta para um link simbolico. Confira a pasta antes de instalar." >&2
    exit 65
  fi
  mkdir -p "$DEST"
  BASELINE="$(dirname "$DEST")/.morphix-baseline"
  if [ -L "$BASELINE" ] || { [ -e "$BASELINE" ] && [ ! -d "$BASELINE" ]; }; then
    echo "Referencia de skills invalida: $BASELINE" >&2; exit 65
  fi
  mkdir -p "$BASELINE"
  for skill in "$PLUGIN"/skills/*/; do
    name=$(basename "$skill")
    target="$DEST/$name"
    reference="$BASELINE/$name"
    # Never traverse a link, even when --force was requested.
    if [ -L "$target" ] || [ -L "$reference" ] ||
       { [ -d "$target" ] && [ -n "$(find "$target" -type l -print -quit)" ]; } ||
       { [ -d "$reference" ] && [ -n "$(find "$reference" -type l -print -quit)" ]; }; then
      echo "Mantido (link simbolico): $target" >&2
      continue
    fi
    if [ -e "$target" ] && [ "$FORCE" -eq 0 ]; then
      if [ -d "$reference" ] && diff -qr "$target" "$reference" >/dev/null 2>&1; then
        : # An unmodified managed skill can be updated.
      elif [ ! -e "$reference" ] && diff -qr "$target" "$skill" >/dev/null 2>&1; then
        : # Adopt an identical installation from an older installer.
      else
        echo "Mantido (editado ou nao reconhecido): $target"
        continue
      fi
    fi
    rm -rf "$target" "$reference"
    cp -R "$skill" "$target"
    cp -R "$skill" "$reference"
    echo "Skill: $target"
  done
fi

[ "$CLIENT" != agents ] && [ "$SKILLS_ONLY" -eq 0 ] || exit 0
python3 - "$CLIENT" "$PROJECT" "$PLUGIN/scripts/morphix-mcp" "$PROFILE" "$BOT" <<'PYTHON'
import json
import os
from pathlib import Path
import sys

client, root, launcher, profile, bot = sys.argv[1:]
project = Path(root)
args = [launcher, "--project", root]
env = {}
if profile:
    env["MORPHIX_PROFILE"] = profile
if bot:
    env["MORPHIX_REVIEW_BOT"] = bot
if os.environ.get("MORPHIX_MCP_SOURCE"):
    env["MORPHIX_MCP_SOURCE"] = os.path.realpath(os.environ["MORPHIX_MCP_SOURCE"])

if client == "codex":
    path = project / ".codex/config.toml"
    section = "[mcp_servers.morphix]"
    content = section + '\ncommand = "sh"\nargs = ' + json.dumps(args, ensure_ascii=False)
    if env:
        content += '\nenv = { ' + ", ".join(f"{key} = {json.dumps(value, ensure_ascii=False)}" for key, value in env.items()) + " }"
elif client == "copilot":
    path = project / ".copilot/morphix-mcp.json"
    section = "mcpServers"
    entry = dict(type="local", command="sh", args=args, tools=["*"], env=env)
    content = json.dumps({section: {"morphix": entry}}, indent=2)
else:
    path = project / "opencode.json"
    section = "mcp.servers"
    entry = dict(type="local", command=["sh", *args], environment=env)
    content = json.dumps({"$schema": "https://opencode.ai/config.json",
                          "mcp": {"servers": {"morphix": entry}}}, indent=2)

if path.parent.is_symlink():
    sys.exit("Pasta de configuracao aponta para link simbolico.")
path.parent.mkdir(exist_ok=True)
if os.path.lexists(path) or (client == "opencode" and os.path.lexists(project / "opencode.jsonc")):
    print(f"Configuracao existente preservada. Mescle a entrada em {section}:")
    print(content if client == "codex" else json.dumps({"morphix": entry}, indent=2))
else:
    with path.open("x", encoding="utf-8") as output:
        output.write(content + "\n")
    print("Criado: " + str(path))
PYTHON
