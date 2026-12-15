# Validação dos clientes de agentes

## Claude Code e Codex CLI

Validação local do plugin Morphix com os executáveis reais, sem login, chamadas de modelo ou envio de mensagens. `HOME`, `CLAUDE_CONFIG_DIR`, `CODEX_HOME` e o projeto de teste ficam em diretórios temporários.

| Cliente | Versão | Resultado |
| --- | --- | --- |
| Claude Code | 2.1.310 | `claude plugin validate plugins/morphix --json` passou, sem erros ou avisos do manifesto. Marketplace local adicionado e `morphix@morphix` instalado e habilitado em escopo de projeto temporário. `claude plugin details` reconheceu 9 skills, 1 hook PostToolUse e 1 servidor MCP. O validador sinalizou apenas que falta um ícone, como aviso não bloqueante. |
| Codex CLI | 0.177.1 | Marketplace local adicionado, `morphix@morphix` instalado como versão 0.1.0 e listado como habilitado. O cache contém as 9 skills. Comando executado a partir do projeto temporário e estado do cliente isolado em `CODEX_HOME`. |

As opções do MCP do Claude foram reportadas como não configuradas. Esta checagem valida descoberta, manifesto e instalação do plugin; não inicia uma sessão de agente nem conecta o servidor MCP. No Codex, a listagem confirma instalação e habilitação; não foi feita inferência para testar ferramentas.

Para repetir, use um checkout local confiável e diretórios temporários separados para cada cliente. A sintaxe de marketplace está em [agent-plugin.md](../agent-plugin.md). Não reutilize um `HOME` real: os comandos de marketplace e instalação alteram o estado do cliente.

## Codex CLI com MCP local e PR real

Em 15/12/2026, duas sessões efêmeras do Codex CLI 0.177.1 usaram o launcher do plugin com configuração explícita de sessão, perfil `dev,review` e o MCP local. A configuração permanente do aplicativo ficou intacta. O chat do desktop conseguiu consultar o resumo, mas não tinha o bot confiável configurado nem a ferramenta de rascunhos disponível.

- Na PR #1 do playground, `morphix_review_threads` encontrou o pedido do banner aguardando validação em versão anterior. `morphix_draft_review_reply` gerou um `reply` para o mesmo pedido. O SHA-256 foi conferido independentemente. Nenhuma mensagem foi enviada.
- A busca avisou que o catálogo estava desatualizado. Após `dart run morphix catalog build` na cópia isolada, a busca retornou `ok` e `verified`. A ficha de `ds_banner` continuou parcial, sem relações completas.

Essa rodada valida chamadas reais do modelo ao MCP. A ativação automática pelo marketplace e o envio humano no Studio continuam fora desse teste.
