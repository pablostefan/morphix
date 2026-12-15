# Plugin de IA do Morphix (Claude Code, GitHub Copilot e OpenCode)

**Estado:** primeira entrega implementada em 15/12/2026 (PR #51). Veja "Entregue" logo abaixo; o resto do plano segue como próximo passo.
**Depende de:** [agent-platform.md](agent-platform.md) (AG0 e AG1 entregues: catálogo, MCP de catálogo e skills), [ai-pr-context.md](ai-pr-context.md) (M1, A0 a A1) e [mcp-integration.md](mcp-integration.md) (instalação validada no Codex).
**Cumpre:** o item do [roadmap](roadmap.md) "permitir distribuição do MCP por plugins de terceiros e avaliar um plugin próprio do Morphix".
**Pedido do Pablo:** melhorar como a IA consome o Morphix e juntar essa parte num plugin para OpenCode, GitHub Copilot e Claude.

## Entregue (15/12/2026)

O Pablo escolheu três melhorias de consumo por IA para virem primeiro, dentro do plugin, e pediu uma estrutura que conheça tudo que o Morphix faz:

1. **A IA confere o próprio trabalho na hora.** `dart run morphix tokens list|check` e `dart run morphix verify` no CLI (`packages/morphix/lib/src/agent/agent_tokens.dart` e `agent_verify.dart`). `verify` junta tokens, acessibilidade nova e layout em texto, comparando o working tree com a base numa worktree temporária. Testado de ponta a ponta no DS de exemplo.
2. **Ferramentas que respondem perguntas.** `morphix_pr_todo`, `morphix_what_changed` e `morphix_change_risk` no MCP, também como `morphix_mcp todo|what-changed|risk`, e perfis de ferramentas (`--profile dev|review|release|support|all`).
3. **Mudança descrita em texto.** `package:morphix_catalog/layout_diff.dart` compara a árvore semântica de Base e Head e descreve em português (tamanho, posição, provável quebra de linha, deslocamento em grupo, estado, ordem de leitura). Usado pelo `what_changed` e pelo `verify`.

Estrutura: [`plugins/morphix/`](../../plugins/morphix/) com manifesto do Claude Code e do Agent Plugins (Copilot e VS Code), launcher do MCP (sh e PowerShell, Dart fixado com SHA-256), hook opcional de tokens, instalador para OpenCode, marketplace na raiz do repositório e as skills: `morphix` (mapa de tudo), `morphix-verify`, `morphix-fix-pr`, `morphix-release-notes`, `morphix-setup` e as quatro anteriores revisadas (movidas de `skills/`). Guia: [docs/agent-plugin.md](../agent-plugin.md).

Ainda abertos deste plano: o subcomando `dart run morphix agents install` (hoje é o `scripts/install.sh`), o plugin fino do DS que depende do `morphix` e o modo de escrita (A2/A4).

## Objetivo

Um time Flutter liga o Morphix no agente com **um comando**, sem ler `docs/mcp.md`. Depois disso o agente usa o Morphix **sozinho e na hora certa**:

- antes de criar um widget, procura no catálogo do DS;
- depois de editar, confere tokens, acessibilidade e o que pode ter sido afetado;
- numa PR, revisa com evidências e, se for o autor, lista o que Produto, Design e o Morphix pediram;
- numa RC, resume para Engenharia, Produto, Design e QA;
- no suporte, prepara o chamado e o teste de regressão.

Tudo isso com menos contexto gasto e menos chamadas erradas do que hoje, medido (fase P0).

Continua igual: o MCP é somente leitura, não usa IA nem chave do Morphix, o modelo é do cliente e nada escreve no GitHub sem pedido humano. Escrita (A2, A4) vem depois, num modo separado e desligado por padrão.

## Diagnóstico: como a IA consome o Morphix hoje

| Peça | Onde | O que atrapalha |
| --- | --- | --- |
| MCP `morphix_mcp`: 15 tools, 1 resource (`morphix://pr/<n>/impact-report`), 1 prompt (`review_pr`) | `packages/morphix_mcp` | **Instalar dá trabalho**: Dart avulso ≥ 3.11 por caminho absoluto (porque apps antigos usam Dart 3.5, ver [validação](mcp-integration.md)), `pub global activate` por git, `GITHUB_TOKEN` e uma receita para cada um dos seis clientes em `docs/mcp.md`. **Todas as tools aparecem sempre**, mesmo quando o time só quer o catálogo. A receita do Copilot coding agent já precisou de uma lista manual de 8 tools. |
| Catálogo para agentes | `dart run morphix catalog build/search/show --json` | Contrato bom, mas o agente precisa saber que existe. O build é manual; o MCP só mostra o catálogo com `--local-catalog`/`--catalog`. Não há `tokens list` (planejado no AG1). |
| Checagem local | `dart run morphix a11y`; checagem de tokens (`ci_tokens.dart`, A0.6) | A checagem de tokens só roda na CI dentro do `explain`. Um agente que acabou de escrever `padding: 17` não tem como conferir na hora. |
| Quatro skills | `skills/` (`use-design-system`, `review-pr`, `support`, `regression`) | Instalação por cópia, sem atualização e sem saber qual versão do Morphix o app usa. Cada skill traz o caminho com MCP **e** o caminho sem MCP no corpo principal, o que gasta contexto em toda ativação. `morphix init` não instala. |
| Revisão por Produto e Design | `morphix_review_requests`, `morphix_review_threads` | Existem no MCP, mas nenhuma skill ajuda o **autor** da PR a usar: hoje as skills olham só pelo lado do revisor. |
| Agentes de manutenção | `.claude/agents/`, `.agents/` | Servem para desenvolver o Morphix. **Não entram** no plugin. |
| Plugin do DS | citado em [agent-tools.md](../agent-tools.md#suporte-sem-morphix-no-aplicativo) e no roadmap (3.1) | A ideia existe (o plugin do DS distribui `morphix-support`), mas sem formato nem pacote. |
| Agentes na nuvem | receita do Copilot coding agent em `docs/mcp.md` | Nunca testada num Copilot real; nada para o Claude Code na web. |

## Precedente: Storybook

O Storybook resolveu o mesmo problema para React ([AI › connect](https://storybook.js.org/docs/ai/connect)). Três ideias para copiar:

1. **Skills versionadas no projeto, com lock:** `npx storybook automigrate skills` grava as skills em `.claude/skills/` e `.agents/skills/`, um `skills-lock.json` e uma seção no `AGENTS.md`. Plugins de Claude Code e Codex fazem o mesmo, mas por máquina.
2. **O passo a passo vem do CLI instalado:** a skill é curta e pede o roteiro ao `npx storybook skills <id>`. Assim a instrução sempre bate com a versão do Storybook do projeto.
3. **Skills e MCP são equivalentes:** quem não tem MCP usa skills e CLI; quem tem, ganha as mesmas capacidades pelo MCP.

## Formatos de plugin em dezembro de 2026

| Cliente | Formato | Componentes | Instalação |
| --- | --- | --- | --- |
| Claude Code | `.claude-plugin/plugin.json` + layout padrão | skills, agents, hooks, MCP (`.mcp.json` ou `mcpServers` apontando para outro arquivo), `userConfig` (segredos vão para o cofre), `dependencies` entre plugins | `/plugin marketplace add pablostefan/morphix` e `/plugin install morphix@morphix`. `claude plugin validate --strict` serve no CI. Variáveis `${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}` (cache que sobrevive a updates) e `${CLAUDE_PROJECT_DIR}`. |
| GitHub Copilot CLI | `plugin.json` na raiz (Agent Plugins 1.0); também aceita `.claude-plugin/plugin.json` | portátil: `skills/` e `mcp.json`; só Copilot, em `com.github.copilot/`: agents, commands, hooks, rules | `copilot plugin install pablostefan/morphix:plugins/morphix` ou por `marketplace.json` (em `.github/plugin/`; também lê `.claude-plugin/`). VS Code com Copilot: conferir a versão; o fallback é skills no projeto + `.vscode/mcp.json`. |
| OpenCode | Plugin é pacote npm (JS/TS) listado em `opencode.json` | Um plugin npm **não** entrega skills nem MCP sozinho (pedido aberto, sem posição dos mantenedores). Skills são lidas de `.claude/skills`, `.agents/skills` e `skills.paths`; MCP vem da chave `mcp` da config. | Precisa de instalador (fase P2). |
| Codex, Cursor, Kiro | Agent Plugins 1.0 | portátil | Brinde do mesmo pacote; validar depois, sem prometer. |

O núcleo portátil é **skills + configuração MCP**. Hooks, agents e commands são extras de cada cliente.

## Arquitetura

Uma fonte única. O mesmo `skills/` e o mesmo `mcp.json` servem todos os clientes; os manifestos só apontam para eles.

```text
plugins/morphix/
  plugin.json                 # Agent Plugins 1.0 (Copilot, Codex, Cursor)
  .claude-plugin/plugin.json  # Claude Code: userConfig, mcpServers "./mcp.json", hooks
  mcp.json                    # servidor "morphix" chamando o launcher
  bin/morphix-mcp             # launcher POSIX; morphix-mcp.ps1 no Windows
  skills/                     # ver "Skills"
  hooks/hooks.json            # Claude; com.github.copilot/hooks no Copilot (desligados por padrão)
  agents/morphix-pr-reviewer.md   # opcional, depois de medir
.claude-plugin/marketplace.json   # raiz do repositório; o Copilot CLI também lê
```

`skills/` na raiz deixa de ser a fonte e os links da documentação passam a apontar para `plugins/morphix/skills/`. Quem copia skills à mão continua copiando a pasta.

### Três jeitos de instalar, um conteúdo

| Jeito | Para quem | Como |
| --- | --- | --- |
| Plugin por máquina | Dev que quer o Morphix em todo projeto | Marketplace no próprio repositório (Claude Code, Copilot CLI, Codex) |
| No projeto, versionado | Time que quer todo mundo igual, e OpenCode | `dart run morphix agents install --client claude,copilot,opencode` grava skills em `.agents/skills/` e/ou `.claude/skills/`, a entrada MCP de cada cliente (`.mcp.json`, `.vscode/mcp.json`, `opencode.jsonc` com `{env:GITHUB_TOKEN}`), um `morphix-skills.lock` e uma seção curta no `AGENTS.md`. Nunca sobrescreve sem mostrar o diff. `morphix init` oferece esse passo. |
| Agentes na nuvem | Copilot coding agent, Claude Code na web | `agents install --cloud` gera o `copilot-setup-steps.yml` já documentado e um hook `SessionStart` que ativa o `morphix_mcp`. Token por secret do ambiente, nunca em arquivo. |

### Launcher do MCP

`bin/morphix-mcp` troca as seis receitas por uma linha de config:

1. **Dart certo, sem mexer no app.** Usa `MORPHIX_TOOL_DART` se existir; senão o `dart` do `PATH` **só se for ≥ 3.11**. Se não houver, baixa o Dart SDK oficial (dart-archive, com conferência do SHA-256) para o cache. Nunca troca o Flutter do app, que pode estar em Dart 3.5.
2. **Ativa uma vez.** Instala `morphix_mcp` no cache (`${CLAUDE_PLUGIN_DATA}` ou `~/.cache/morphix`), chaveado pelo commit do plugin, e reaproveita.
3. **Token sem arquivo.** `GITHUB_TOKEN`, `GH_TOKEN`, campo sensível do `userConfig` (Claude) ou `gh auth token`. Sem token, segue em modo público com aviso.
4. **Projeto e escopo.** Passa `--root` (pasta do projeto do cliente), `--scope` quando o `userConfig` ou o `morphix.workspace.yaml` indicar a equipe, e liga o catálogo local quando `.dart_tool/morphix/agent/` existir.
5. **Erro curto.** "Dart 3.9 encontrado, preciso de 3.11. Rode a skill morphix-setup."
6. `--check` imprime o diagnóstico em JSON (usado pela skill de setup e pelo CI).

Opcional, decisão do Pablo: executáveis compilados (`dart compile exe`) por plataforma num release. Tira o Dart do caminho, mas exige publicar release e o projeto ainda não versiona.

### MCP mais barato e mais fácil de acertar

- **Perfis de tools:** `dev` (catálogo, dependentes, tokens), `review` (PR, componente, explain, imagens, analytics, pedidos de Produto e Design), `release` (cortes, plano de testes), `support` (regressão) e `all`. O plugin escolhe pelo `userConfig`, padrão `dev,review`. A receita do Copilot coding agent vira `--profile review`.
- **Medir antes de fundir tools.** P0 mede tokens do `tools/list` e das respostas mais comuns. Só depois decidir se `morphix_component` e `morphix_explain` viram uma tool com `sections`, como `morphix_cut_report` já faz.
- **Respostas compactas** por padrão, `detail: "full"` sob pedido, paginação igual em todas as listas e um campo `next` com a próxima consulta útil já preenchida.
- **Anotações MCP** (`readOnlyHint`, `title`) em todas as tools, se o `dart_mcp` suportar, para os clientes não pedirem confirmação de leitura.
- **Prompts MCP como atalhos.** `review_pr` já existe e aparece como comando nos clientes que mostram prompts. Acrescentar `release_notes` e `pr_todo` como prompts finos sobre as mesmas tools.
- **Catálogo velho ou ausente** vira aviso com o comando exato. O MCP continua sem escrever no disco.
- **Roteiro das skills pelo MCP e pelo CLI** (ideia do Storybook): `dart run morphix agents skill <id>` e um resource `morphix://skills/<id>` devolvem o passo a passo da versão instalada.

### Checagem local logo depois de editar (nova capacidade)

A checagem de tokens do A0.6 lê o código como texto, sem `package:analyzer`, então cabe no SDK:

- `dart run morphix tokens list --json` (já previsto no AG1) e `dart run morphix tokens check <arquivos> --json` reutilizando `ci_tokens.dart`. Devolve as mesmas notas da CI ("`padding: 17` não está em `DsSpacing`; mais próximo: `DsSpacing.lg` (18)"). Só notas, nunca bloqueia.
- A skill `morphix-use-design-system` chama isso no passo de validação, junto com `dart run morphix a11y` quando criou um componente.
- **Hook opcional** (Claude e Copilot, desligado por padrão): depois de editar um `.dart` em `lib/`, rodar `tokens check` só no arquivo editado e devolver as notas ao agente. Sem rede, timeout curto, silencioso quando não há nota.
- Isso adianta o item 7 do roadmap (governança e adoção do DS) sem linter pesado.

### Skills

Regras de escrita para todas:

- Corpo curto com o fluxo principal. Caminho sem MCP, exemplos longos e tabelas vão para `references/` dentro da skill.
- `description` com o gatilho ("antes de criar ou alterar um widget num projeto com Morphix…"), para o agente ativar sozinho.
- Quando o Morphix estiver no projeto, o detalhe vem de `agents skill <id>`, então a skill não envelhece com o SDK. `morphix-support` continua funcionando sem Morphix no app.
- Sem nome de cliente no texto.

| Skill | Estado | O que faz |
| --- | --- | --- |
| `morphix-use-design-system` | revisar | Buscar antes de criar, confirmar API, usar tokens, validar com `tokens check`, `a11y` e testes. Usa o MCP do Dart/Flutter (analyze, hot reload) quando estiver presente, sem duplicar. |
| `morphix-review-pr` | revisar | Lado do revisor, como hoje, mais os pedidos de Produto e Design. |
| `morphix-support` | revisar | Igual, distribuível pelo plugin do DS. |
| `morphix-regression` | revisar | Igual. |
| `morphix-setup` | nova | Diagnóstico: Dart, `morphix` em `dev_dependencies`, snapshot do catálogo, token, URL dos previews, grafo, escopo. Usa `doctor --json` e `morphix-mcp --check`. Não instala nada sem pedir. |
| `morphix-fix-pr` | nova | Lado do **autor**: junta `morphix_pr_summary`, `morphix_explain` (triagem "revisar"), checagem de tokens, `morphix_review_threads` pendentes e `morphix_test_plan` numa lista do que fazer. Corrige localmente e valida com `tokens check` e testes. É o precursor do A4 (`morphix_pr_todo`, `morphix_fix_context`, `morphix_verify`) sem esperar por ele. |
| `morphix-release-notes` | nova | Resumos de um corte de RC por público (fase 1 do roadmap). Enviar para Teams ou Slack só pelos conectores do cliente, com confirmação. |
| `morphix-validate-ui`, `morphix-test-flow` | reservadas | Só quando o AG2 (`capture`, `verify`, `flow run`) existir. |

Candidata se a P0 mostrar demanda: `morphix-migrate-deprecated`, que usa `morphix_deprecated_usages` para migrar usos depreciados num app consumidor (a correção fica com o agente; o Morphix não migra sozinho, decisão do roadmap).

### Composição

- **Plugin do DS:** o plugin do Morphix é genérico. O plugin de um DS fica fino: depende do `morphix` (Claude: `dependencies: ["morphix@morphix"]`; Copilot: conferir se há dependências) e só acrescenta o que é do DS, como `previews.public_url`, repositório, convenções e o destino da skill de suporte. Regras, nomes e caminhos de cada organização ficam fora do produto, como o roadmap pede.
- **MCP do Dart e Flutter, Playwright, Maestro:** recomendados nas skills quando presentes, nunca empacotados (regra do agent-platform: não duplicar).
- **Studio:** a seção Configurações do Impact Center troca o "snippet de configuração do MCP" pelos comandos de instalação do plugin em cada cliente.

### Escrita no futuro (A2 e A4)

Quando `morphix_draft_request`, `morphix_request_changes` e `morphix_reply_review` existirem, eles entram num modo `--allow-write` do servidor, fora de todos os perfis padrão, com as travas já definidas no [ai-pr-context.md](ai-pr-context.md): `draft_id`, confirmação humana verificável e hash do texto. O plugin padrão continua só leitura. MCP Apps (mini-comparação Base/Head/Diff no chat) também chega pelo plugin depois do AG2.

## Fases

Divisão por modelo segue [execution.md](execution.md) (O = Opus decide e revisa, S = Sonnet implementa, H = Haiku procura e documenta).

| Fase | Entrega | Modelo | Aceite |
| --- | --- | --- | --- |
| **P0 · Medir** | Conjunto de avaliação versionado em `tools/agent-eval/`, a partir da lista do [agent-platform](agent-platform.md#avaliação-de-ia): criar tela com o DS, revisar PR, corrigir PR como autor, resumir RC, suporte, regressão, setup do zero e um texto de PR malicioso. Rodar em Claude Code, Copilot CLI e OpenCode com o playground. Medir tokens do `tools/list`, chamadas, APIs inventadas, reuso do DS, falso sucesso e tempo. | O desenha, H executa | Tabela de linha de base neste arquivo |
| **P1 · Pacote e launcher** | `plugins/morphix/` com os dois manifestos, `mcp.json`, launcher (sh e ps1, com download do Dart), skills movidas, marketplace na raiz | O (launcher, token, download), S | `claude plugin validate --strict` passa; instala e responde `morphix_pr_summary` em Claude Code e Copilot CLI no macOS, Linux e Windows; app com Dart 3.5 continua intacto |
| **P2 · Instalação no projeto** | `morphix agents install` (clientes, lock, `AGENTS.md`, `--cloud`) e oferta no `morphix init`; POC de plugin npm `opencode-morphix` | S, O revisa escrita de arquivos | OpenCode responde busca no catálogo e revisão de PR com a config gerada; Copilot coding agent testado de verdade |
| **P3 · MCP enxuto** | Perfis, respostas compactas, `next`, anotações, prompts `release_notes` e `pr_todo`, `agents skill` e resource de roteiro | O (contrato), S | `tools/list` do perfil `dev` pelo menos 50% menor que hoje; testes de `packages/morphix_mcp` passam; paridade CLI e MCP |
| **P4 · Checagem local** | `tokens list` e `tokens check` no CLI, hook opcional | O (contrato), S | Mesmas notas da CI para os cenários S-A do A0.6; hook silencioso sem nota e abaixo de 2 s no playground |
| **P5 · Skills** | Revisão das 4, `morphix-setup`, `morphix-fix-pr`, `morphix-release-notes` | S, H para docs | Repetir a P0: menos tokens e chamadas, zero API inventada, zero falso sucesso |
| **P6 · DS, Studio e docs** | Plugin fino de exemplo no playground; Impact Center com comandos de instalação; `docs/mcp.md` e `docs/agent-tools.md` passam a "instalar o plugin", com as receitas manuais num apêndice | S, H | Projeto novo configurado em menos de 5 minutos seguindo só o README |
| **P7 · CI** | Validar manifestos, rodar `morphix-mcp --check` e um smoke test MCP por stdio, conferir lock e marketplace gerados | S | Job verde em `ds-preview.yml` |

Ordem: P0 → P1 → (P2, P3 e P4 em paralelo, arquivos diferentes) → P5 → P6 → P7. A P1 sozinha já tira a maior dor, que é a instalação.

## Riscos

| Risco | Mitigação |
| --- | --- |
| Formatos ainda mudando (Agent Plugins 1.0 saiu em agosto; o Claude Code mantém formato próprio; o OpenCode ainda não suporta) | Núcleo portátil mínimo, extras isolados, validação no CI, fontes com data |
| Plugin e SDK do app em versões diferentes | Roteiro das skills vem do CLI instalado; lock no projeto; `morphix-setup` aponta a diferença |
| Launcher baixando binário | Só do dart-archive oficial, com SHA-256; nunca de URL vinda de PR ou artefato |
| Token vazando | Resolvido em tempo de execução; `userConfig` sensível; nunca em arquivo versionado |
| Hook virar ruído ou lentidão | Desligado por padrão, só no arquivo editado, timeout curto, silencioso sem nota |
| Skill envenenada ou instrução vinda da PR | Regras atuais mantidas: dado da PR é dado, MCP só leitura, sem abrir URL de artefato; plugin publicado só deste repositório |
| Escrita entrar sem querer | Modo `--allow-write` separado, fora dos perfis, travas do A2 |

## Decisões para o Pablo

1. **Qual é o plugin que "já temos"?** O plano supõe que é o plugin do DS citado em `agent-tools.md` e propõe o Morphix como base de que ele depende. Se for outro, ajustar "Composição".
2. **Onde mora:** `plugins/morphix/` neste repositório (recomendado, versiona junto com o MCP e o CLI) ou repositório próprio.
3. **Nome:** `morphix` (recomendado; as skills viram `morphix:review-pr` no Claude).
4. **MCP:** launcher com Dart baixado sob demanda (recomendado no MVP) ou executáveis compilados por release.
5. **Hooks:** desligados por padrão (recomendado).

## Fontes

Consultadas em 15/12/2026:

- Claude Code, manifesto de plugin: https://code.claude.com/docs/en/plugins-reference
- GitHub Copilot CLI, plugins: https://docs.github.com/en/copilot/reference/copilot-cli-reference/cli-plugin-reference
- Agent Plugins 1.0, resumo: https://blakecrosley.com/blog/agent-plugins-standard
- OpenCode, suporte a Agent Plugins e limites de skills e MCP em plugin npm: https://github.com/anomalyco/opencode/issues/40993
- Plugin npm com MCP no OpenCode (exemplo): https://docs.jfrog.com/ai-ml/docs/opencode
- Storybook, skills, plugins e MCP: https://storybook.js.org/docs/ai/connect
