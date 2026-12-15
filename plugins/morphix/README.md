# Plugin do Morphix

Skills por intenção, servidor MCP só leitura e verificação local para agentes de código (Claude Code, GitHub Copilot, VS Code e, por instalador, OpenCode).

Instalação, opções e o que cada parte faz: [docs/agent-plugin.md](../../docs/agent-plugin.md).

| Arquivo | Para quem |
| --- | --- |
| `.claude-plugin/plugin.json`, `.mcp.json`, `hooks/hooks.json` | Claude Code |
| `plugin.json`, `mcp.json` | GitHub Copilot e VS Code (Agent Plugins 1.0) |
| `skills/` | Todos (formato Agent Skills) |
| `scripts/morphix-mcp`, `scripts/morphix-mcp.ps1` | Launcher do MCP |
| `scripts/install.sh` | OpenCode e clientes que leem `.agents/skills` |
| `scripts/token-hook.sh` | Hook opcional de tokens (Claude Code) |
