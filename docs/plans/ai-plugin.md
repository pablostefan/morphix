# Plugin de IA do Morphix (Claude Code, GitHub Copilot e OpenCode)

**Estado:** planejado (15/12/2026). Nada implementado.
**Depende de:** [agent-platform.md](agent-platform.md) (AG0/AG1 já entregues: catálogo, MCP e skills), [mcp-integration.md](mcp-integration.md) e [ai-pr-context.md](ai-pr-context.md) (M1).
**Pedido do Pablo:** melhorar como a IA consome o Morphix e juntar essa parte em um plugin para OpenCode, GitHub Copilot e Claude.

## Objetivo

Um time Flutter deve ligar o Morphix no agente com **um comando de instalação**, sem ler `docs/mcp.md`, e o agente deve usar o Morphix **sozinho e no momento certo**: buscar no catálogo antes de criar um widget, revisar uma PR com evidência, resumir um corte de RC e preparar suporte ou teste de regressão. Com menos contexto gasto e menos chamadas erradas do que hoje.

Não muda: o MCP continua somente leitura, sem IA e sem chave do Morphix; o modelo é do cliente; nada escreve no GitHub sem pedido humano.

## Diagnóstico: o que a IA usa hoje

| Peça | Onde | Problema para o consumo |
| --- | --- | --- |
| MCP `morphix_mcp` (15 tools, 1 resource, 1 prompt) | `packages/morphix_mcp` | Instalação pesada: Dart standalone ≥ 3.11 por caminho absoluto, `pub global activate` por git, `GITHUB_TOKEN` e um JSON diferente por cliente. `docs/mcp.md` tem seis receitas manuais. Todas as tools são anunciadas sempre, mesmo quando o time só quer o catálogo. |
| Catálogo para agentes | `dart run morphix catalog build/search/show --json` | Bom contrato, mas o agente precisa saber que existe. O build é manual e o MCP só expõe o catálogo com `--local-catalog` ou `--catalog`. |
| 4 skills portáteis | `skills/` (`use-design-system`, `review-pr`, `support`, `regression`) | Instalação por cópia manual, sem atualização. Os textos repetem o caminho com MCP e o caminho sem MCP no corpo principal, o que gasta contexto em toda ativação. `morphix init` não instala. |
| Agentes de manutenção | `.claude/agents/`, `.agents/` | Servem para desenvolver o Morphix. **Não entram** no plugin de consumo. |
| Plugin do DS | citado em [agent-tools.md](../agent-tools.md#suporte-sem-morphix-no-aplicativo) | A ideia já existe (o plugin do DS distribui `morphix-support`), mas não há formato nem pacote. |

Lacunas que o plugin resolve: instalação, atualização, descoberta (o agente lembrar de usar), configuração por time (repo, URL dos previews, token) e custo de contexto. Lacunas que **não** resolve sozinho: verificação local em loop (AG2: `capture`, `verify`, `flow run`) continua no plano Agent Platform; o plugin só reserva o lugar das futuras skills.

## Formatos de plugin em dezembro de 2026

| Cliente | Formato | Componentes | Instalação | Observação |
| --- | --- | --- | --- | --- |
| Claude Code | `.claude-plugin/plugin.json` + layout padrão | skills, agents, commands, hooks, `.mcp.json` (ou `mcpServers` apontando para outro arquivo), `userConfig` (com segredo no cofre), `dependencies`, `bin/` | `/plugin marketplace add pablostefan/morphix` e `/plugin install morphix@morphix` | `claude plugin validate --strict` serve para CI. `${CLAUDE_PLUGIN_ROOT}` e `${CLAUDE_PLUGIN_DATA}` para launcher e cache. |
| GitHub Copilot CLI | `plugin.json` na raiz (Agent Plugins 1.0); aceita também `.claude-plugin/plugin.json` | portátil: `skills/` e `mcp.json`; específico em `com.github.copilot/`: agents, commands, hooks, rules | `copilot plugin install pablostefan/morphix:plugins/morphix` ou via `marketplace.json` em `.github/plugin/` (também lê `.claude-plugin/`) | VS Code com Copilot: conferir suporte a plugins na versão em uso; fallback é skills no projeto + `.vscode/mcp.json`. |
| OpenCode | Plugin é pacote npm (JS/TS) em `opencode.json` → `plugin` | Plugin npm **não** entrega skills nem MCP automaticamente (issues abertas, sem posição dos mantenedores). Skills são lidas de `.claude/skills`, `.agents/skills` e `skills.paths`; MCP vem da config `mcp`. | npm ou arquivos no projeto | Precisa de caminho próprio (fase P2). |
| Codex, Cursor, Kiro | Agent Plugins 1.0 (aceitam `plugin.json` + `skills/` + `mcp.json`) | portátil | cada cliente | Vem de brinde com o mesmo pacote; validar depois, sem prometer. |

Conclusão: o núcleo portátil é **skills + configuração MCP**. Hooks, agents e commands são extras por cliente. Uma pasta só atende Claude Code e Copilot (e, de brinde, Codex e Cursor); OpenCode precisa de um instalador.

## Arquitetura proposta

Uma fonte única no repositório. O mesmo `skills/` e o mesmo `mcp.json` servem a todos os clientes; cada manifesto só aponta para eles.

```text
plugins/morphix/
  plugin.json                 # Agent Plugins 1.0 (Copilot, Codex, Cursor)
  .claude-plugin/plugin.json  # Claude Code: userConfig, mcpServers: "./mcp.json", hooks
  mcp.json                    # servidor "morphix" chamando o launcher
  bin/morphix-mcp             # launcher POSIX (e morphix-mcp.ps1 no Windows)
  skills/
    morphix-use-design-system/   (movida de skills/)
    morphix-review-pr/
    morphix-support/
    morphix-regression/
    morphix-setup/               (nova)
    morphix-release-notes/       (nova)
  agents/morphix-pr-reviewer.md          # Claude, opcional
  com.github.copilot/agents/...          # Copilot, opcional
  hooks/hooks.json                       # Claude, desligado por padrão
.claude-plugin/marketplace.json   # na raiz do repo; o Copilot CLI também lê
.github/plugin/marketplace.json   # cópia gerada, para o Copilot
```

`skills/` na raiz deixa de ser a fonte: vira link (ou some) e os links da documentação passam a apontar para `plugins/morphix/skills/`. Quem copia skills à mão continua podendo copiar a pasta.

### Launcher do MCP (a maior melhoria de instalação)

`bin/morphix-mcp` substitui as seis receitas manuais:

1. Encontra um Dart ≥ 3.11 nesta ordem: `MORPHIX_TOOL_DART`, Dart do Flutter no `PATH`, `dart` no `PATH`. Conferir na P0 se o Dart que vem com o Flutter estável já atende; se atender, o requisito de "SDK standalone" cai da documentação.
2. Ativa `morphix_mcp` uma vez num cache próprio (`${CLAUDE_PLUGIN_DATA}` no Claude, `~/.cache/morphix` nos outros), chaveado pelo ref do plugin, e reaproveita nas próximas sessões.
3. Resolve o token: `GITHUB_TOKEN`, `GH_TOKEN`, valor do `userConfig` (Claude, campo `sensitive`) ou `gh auth token` quando o `gh` estiver logado. Nunca grava o token em arquivo.
4. Usa a pasta do projeto do cliente (`${CLAUDE_PROJECT_DIR}` ou diretório atual) como `--root` e liga o catálogo local automaticamente quando `.dart_tool/morphix/agent/` existir.
5. Falha com mensagem curta e acionável ("Dart 3.9 encontrado, precisa 3.11: rode a skill morphix-setup").

Evolução opcional (decisão do Pablo, não no MVP): publicar executáveis AOT (`dart compile exe`) por plataforma num release e o launcher baixar com checagem de hash. Remove a dependência de Dart, mas exige release, e o projeto ainda não versiona.

### MCP mais barato e mais fácil de acertar

- **Perfis de ferramentas.** `--profile dev` (catálogo + dependentes), `review` (PR, imagens, explain, analytics), `release` (cortes, plano de testes), `support` (regressão), `all`. O plugin escolhe pelo `userConfig`; padrão `dev,review`. Corta o `tools/list` que o modelo lê em toda sessão.
- **Medir antes de fundir tools.** P0 mede tokens de `tools/list` e o tamanho das respostas mais comuns. Só então decidir se `morphix_component` e `morphix_explain` viram uma tool com `sections`, como já existe em `morphix_cut_report`.
- **Respostas compactas por padrão**, com `detail: "full"` sob pedido, paginação igual em todas as listas e um campo `next` sugerindo a próxima consulta útil (por exemplo, `morphix_get_images` com a story já preenchida).
- **Anotações MCP** (`readOnlyHint`, `title`) em todas as tools, se o `dart_mcp` suportar; ajuda os clientes a não pedir confirmação para leitura.
- **Catálogo velho ou ausente** vira aviso estruturado com o comando exato para rodar, nunca erro mudo. O MCP continua sem escrever no disco; quem roda `catalog build` é o agente, pela skill.

### Skills revisadas e novas

Revisão das quatro existentes, com o mesmo conteúdo de regras:

- Corpo curto com o fluxo principal (MCP). O caminho sem MCP, os exemplos longos e as tabelas vão para `references/` dentro da skill (carregados só quando necessários).
- `description` focada no gatilho ("antes de criar ou alterar um widget em projeto com Morphix…"), para o agente ativar sozinho.
- Sem nomes de cliente no texto; o que muda por cliente fica no launcher.

Novas:

| Skill | Faz | Usa |
| --- | --- | --- |
| `morphix-setup` | Diagnostica e explica o que falta: Dart, `morphix` no `dev_dependencies`, snapshot do catálogo, token, URL dos previews, `graph.enabled`. Não instala nada sem pedir. | `dart run morphix doctor --json`, launcher `--check` |
| `morphix-release-notes` | Resumos de um corte de RC para Engenharia, Produto, Design e QA a partir das mesmas evidências (fase 1 do [roadmap](roadmap.md)). | `morphix_list_cuts`, `morphix_cut_report`, `morphix_test_plan` |
| Reservadas para AG2 | `morphix-validate-ui`, `morphix-test-flow` | Só quando `capture/verify/flow run` existirem |

Candidata, se a P0 mostrar demanda: `morphix-migrate-deprecated` (usa `morphix_deprecated_usages` para listar e migrar usos depreciados num consumidor).

### Extras por cliente (opcionais)

- **Hooks (Claude e Copilot), desligados por padrão** via `userConfig`. Único hook do MVP: no início da sessão, se o projeto usa Morphix e o snapshot do catálogo estiver velho ou ausente, mostrar uma linha com o comando. Sem build automático, sem rede.
- **Subagente `morphix-pr-reviewer`** com só as tools de leitura do Morphix, para revisão de PR isolada do contexto principal. Entra depois que as skills estiverem medidas; não é requisito.

### OpenCode

Dois caminhos, nesta ordem:

1. **Instalador no projeto (garantido):** `dart run morphix agents install --client opencode|claude|copilot|all`. Copia as skills para `.agents/skills/` (lido por OpenCode, Codex e outros) ou `.claude/skills/`, e escreve a entrada MCP apontando para o launcher em `opencode.jsonc` (`mcp.morphix`, token por `{env:GITHUB_TOKEN}`), `.mcp.json` ou `.vscode/mcp.json`. Nunca sobrescreve arquivo existente sem mostrar o diff. Também resolve o caso "time quer tudo versionado no repo", que vale para qualquer cliente.
2. **POC de plugin npm `opencode-morphix`:** usar o hook de configuração do plugin para registrar `mcp.morphix` e `skills.paths`. Só adotar se funcionar sem `npm install` local; senão, fica o instalador.

### Composição com o plugin do Design System

O plugin do Morphix é genérico. O plugin de um DS (de uma empresa ou do playground) fica fino: declara dependência do `morphix` (Claude: `dependencies: ["morphix@morphix"]`; Copilot: conferir se há dependências, senão instruir instalação dos dois) e acrescenta só o que é do DS: `previews.public_url`, repositório, convenções e a skill `morphix-support` já configurada para o rastreador do time. Regras, nomes e caminhos de cada organização continuam fora do produto (decisão do roadmap).

## Fases

Divisão por modelo segue [execution.md](execution.md) (O = Opus decide/revisa, S = Sonnet implementa, H = Haiku procura/documenta).

| Fase | Entrega | Modelo | Aceite |
| --- | --- | --- | --- |
| **P0 · Medir** | Linha de base com 6 tarefas reais no playground (criar tela com o DS, revisar PR, resumir corte de RC, abrir suporte, teste de regressão, diagnóstico de setup) em Claude Code, Copilot CLI e OpenCode. Mede tokens de `tools/list`, chamadas por tarefa, se usou o componente certo e tempo até a primeira resposta útil. Confere a versão do Dart do Flutter estável. | O desenha, H executa | Tabela de resultados em `docs/plans/ai-plugin.md` |
| **P1 · Pacote único** | `plugins/morphix/` com os dois manifestos, `mcp.json`, launcher (sh + ps1), skills movidas, `marketplace.json` na raiz. | O (launcher, token), S (resto) | `claude plugin validate --strict` passa; instala e responde `morphix_pr_summary` em Claude Code e Copilot CLI no macOS e Windows |
| **P2 · OpenCode e instalador** | `morphix agents install` + POC `opencode-morphix` | S, O revisa escrita de arquivos | OpenCode responde uma busca no catálogo e uma revisão de PR com a config gerada |
| **P3 · MCP enxuto** | Perfis, respostas compactas, `next`, anotações, aviso de catálogo velho | O (contrato), S | `tools/list` do perfil `dev` pelo menos 50% menor que hoje; testes de `packages/morphix_mcp` passam |
| **P4 · Skills** | Revisão das 4 skills, `morphix-setup`, `morphix-release-notes`, hook opcional | S, H para docs | Repetir as 6 tarefas da P0: menos tokens e chamadas, mesma ou maior taxa de acerto |
| **P5 · DS e docs** | Exemplo de plugin fino no playground dependendo do `morphix`; `docs/mcp.md` e `docs/agent-tools.md` passam a "instalar o plugin", com as receitas manuais num apêndice | S, H | Instalação do zero em um projeto novo em menos de 5 minutos, seguindo só o README |
| **P6 · CI** | Job que valida manifestos, roda o launcher em modo `--check` e um smoke test MCP por stdio, e confere que `.github/plugin/marketplace.json` está igual ao gerado | S | Job verde em `ds-preview.yml` |

Ordem: P0 → P1 → (P2 e P3 em paralelo) → P4 → P5 → P6. P1 sozinha já tira a maior dor (instalação).

## Riscos

| Risco | Mitigação |
| --- | --- |
| Formatos ainda mudando (Agent Plugins 1.0 saiu em agosto; Claude Code mantém formato próprio; OpenCode sem suporte) | Núcleo portátil mínimo (skills + `mcp.json`); extras por cliente isolados; validação no CI; fontes datadas abaixo |
| Launcher quebra em Windows ou num Dart antigo | Versão PowerShell, teste no CI em Windows, mensagem de erro com a skill de setup |
| Token vazando em arquivo de config | Launcher resolve em tempo de execução; `userConfig` sensível no Claude; o validador do Claude avisa header com credencial literal |
| Skill envenenada ou instrução vinda de PR | Mantém as regras atuais: dados da PR são dado, MCP só leitura, nada de abrir URL de artefato. Plugin só sai deste repositório |
| Hook virar ruído | Desligado por padrão, uma linha, sem rede |

## Decisões para o Pablo

1. **Qual é o plugin que "já temos"?** Este plano assume que é a ideia do plugin do DS citada em `agent-tools.md`, e propõe o Morphix como base de que ele depende. Se for outro (por exemplo os agentes de manutenção em `.claude/agents/`), ajustar a seção de composição.
2. **Onde mora:** dentro deste repositório em `plugins/morphix/` (recomendado: versiona junto com o MCP) ou num repositório só para o plugin.
3. **Nome:** `morphix` (recomendado; vira `morphix:review-pr` no Claude).
4. **Distribuição do MCP:** launcher com Dart (recomendado no MVP) ou executáveis compilados por release.
5. **Hooks:** desligados por padrão (recomendado) ou ligados.

## Fontes

Consultadas em 15/12/2026:

- Claude Code, referência do manifesto de plugin: https://code.claude.com/docs/en/plugins-reference
- GitHub Copilot CLI, referência de plugins: https://docs.github.com/en/copilot/reference/copilot-cli-reference/cli-plugin-reference
- Agent Plugins 1.0 (resumo): https://blakecrosley.com/blog/agent-plugins-standard
- OpenCode, pedido de suporte a Agent Plugins e limitações de skills/MCP em plugin npm: https://github.com/anomalyco/opencode/issues/40993
- Exemplo de plugin npm para OpenCode com MCP: https://docs.jfrog.com/ai-ml/docs/opencode
