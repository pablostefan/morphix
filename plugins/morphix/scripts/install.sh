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
if [ "$CLIENT" != agents ]; then
  command -v python3 >/dev/null 2>&1 || { echo "Python 3 necessario." >&2; exit 69; }
fi

if [ -n "$DEST" ]; then
  if [ -L "$(dirname "$DEST")" ] || [ -L "$DEST" ]; then
    echo "Destino de skills aponta para um link simbolico. Confira a pasta antes de instalar." >&2
    exit 65
  fi
  mkdir -p "$DEST"
  for skill in "$PLUGIN"/skills/*/; do
    name=$(basename "$skill")
    if { [ -e "$DEST/$name" ] || [ -L "$DEST/$name" ]; } && [ "$FORCE" -eq 0 ]; then
      echo "Mantido (ja existe): $DEST/$name"
      continue
    fi
    rm -rf "$DEST/$name"
    cp -R "$skill" "$DEST/$name"
    echo "Skill: $DEST/$name"
  done
fi

[ "$CLIENT" != agents ] || exit 0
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
