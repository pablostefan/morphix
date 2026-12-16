# Plugin do Morphix

Dez skills para agentes de código. A consulta ao projeto usa o MCP de leitura. A verificação local exige o SDK Morphix no projeto.

Instalação, opções e o que cada parte faz: [docs/agent-plugin.md](../../docs/agent-plugin.md).

## Configurar um design system

Comece pelo [roteiro de adoção](skills/morphix-setup/references/adocao.md). A skill `morphix-setup` orienta a escolha do pacote, o catálogo local, a primeira revisão e os recursos opcionais. Os guias acompanham as skills instaladas e podem ser consultados sem MCP.

> Use morphix-setup para diagnosticar este design system sem alterar arquivos. Identifique o pacote, a CI e as configurações existentes. Liste o que falta para comparar a primeira PR e como validar cada etapa.

Para notificações, siga o [guia do Teams](skills/morphix-teams/references/teams.md). A visualização local dispensa conta corporativa.

> Use morphix-teams para simular avisos de PRs de alto risco e de RCs. Preserve os destinos ativos, mostre como conferir os cartões e não envie mensagens.

## Arquivos do plugin

| Arquivo | Para quem |
| --- | --- |
| `.claude-plugin/plugin.json`, `.mcp.json`, `hooks/claude.json` | Claude Code |
| `plugin.json`, `mcp.json` | Copilot CLI recebe as dez skills e o MCP na mesma instalação. Abra `copilot` no pacote e confira `/mcp`. |
| `plugin.json` | Manifesto portátil das skills para outros clientes compatíveis. |
| `skills/` | Todos (formato Agent Skills) |
| `scripts/morphix-mcp`, `scripts/morphix-mcp.ps1` | Launcher do MCP |
| `scripts/install.sh` | Configuração por projeto para OpenCode, Copilot CLI e Codex ou apenas skills em `.agents/skills` |
| `scripts/token-hook.sh` | Hook opcional de tokens (Claude Code) |
