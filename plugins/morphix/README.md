# Plugin do Morphix

Nove skills para agentes de código. A consulta ao projeto usa o MCP de leitura. A verificação local exige o SDK Morphix no projeto.

Instalação, opções e o que cada parte faz: [docs/agent-plugin.md](../../docs/agent-plugin.md).

| Arquivo | Para quem |
| --- | --- |
| `.claude-plugin/plugin.json`, `.mcp.json`, `hooks/claude.json` | Claude Code |
| `plugin.json` | Skills para Copilot, VS Code, Codex e ChatGPT desktop. Registre o MCP à parte nos clientes compatíveis. |
| `skills/` | Todos (formato Agent Skills) |
| `scripts/morphix-mcp`, `scripts/morphix-mcp.ps1` | Launcher do MCP |
| `scripts/install.sh` | Configuração por projeto para OpenCode, Copilot CLI e Codex ou apenas skills em `.agents/skills` |
| `scripts/token-hook.sh` | Hook opcional de tokens (Claude Code) |
