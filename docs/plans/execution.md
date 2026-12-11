# Execução dos planos: qual modelo faz o quê

**Objetivo:** implementar os planos com qualidade, gastando Opus só onde ele faz diferença. Vale para Claude Code (subagentes em `.claude/agents/`) e para o Antigravity (regra em `.agents/rules/`, skills em `.agents/skills/`); serve de guia para qualquer outro agente.

## Modelos e custo (dezembro de 2026)

| Modelo | ID | Entrada / saída por 1M tokens | Papel aqui |
| --- | --- | --- | --- |
| Claude Opus 5.5 | `claude-opus-5-5` | US$ 4 / US$ 20 | Arquitetura, contratos, segurança, algoritmos difíceis, revisão final de cada fase |
| Claude Sonnet 5.5 | `claude-sonnet-5-5` | US$ 2 / US$ 10 | A maior parte da implementação, com briefing fechado |
| Claude Haiku 5.5 | `claude-haiku-5-5` | US$ 0,10 / US$ 0,50 | Busca no código, documentação, fixtures de teste, leitura de logs do CI |
| Claude Fable 5.2 | `claude-fable-5-2` | US$ 8 / US$ 40 | Não é necessário nestes planos. Só se o Opus travar num problema específico |

Fonte dos preços: tabela de modelos da skill `claude-api` (cache de 03/11/2026). Conferir em https://www.anthropic.com/pricing antes de decisões de orçamento.

Regra prática: **Opus decide e revisa, Sonnet escreve, Haiku procura e documenta.** Uma tarefa só vai para Opus quando um erro nela é caro de descobrir depois: contrato usado pelos três planos, segurança (secrets, escrita no GitHub), ou algoritmo cujo bug é silencioso (análise do AST, validação de citações).

## Execução no Codex: prioridade para qualidade

Use a skill global `orchestrate` quando disponível para coordenar tarefas independentes, preservar ownership de arquivos, selecionar modelos conforme o risco e integrar evidências. A qualidade é o critério primário, com meta experimental de reduzir cerca de 20% do consumo de tokens em relação à execução anterior, sem comprometer segurança, precisão ou critérios de aceite. A meta é uma direção de otimização, não uma garantia nem um limite rígido. Não marque uma fase como concluída sem verificar seus critérios de aceite.

Quando o trabalho for orquestrado pelo Codex com acesso a vários modelos, use os papéis abaixo como aliases de função. Se os nomes ou IDs disponíveis no ambiente forem diferentes, associe cada papel ao modelo adequado; a escolha deve priorizar qualidade e adequação da tarefa, não custo por token.

| Papel | Responsabilidade | Entrega esperada |
| --- | --- | --- |
| **Astra — arquitetura** | Entender o plano e os contratos relacionados, definir limites, critérios de aceite e divisão segura do trabalho. Resolver decisões de arquitetura e segurança. | Briefing fechado antes da implementação; revisão final quando houver contrato, segurança ou algoritmo de alto risco. |
| **Sol — implementação** | Executar as tarefas com escopo e arquivos definidos, mantendo compatibilidade com os contratos e cobrindo os critérios de aceite. | Alterações e resumo do diff; registrar verificações executadas e lacunas conhecidas. |
| **Terra — visual** | Revisar telas, fluxos, capturas e diffs visuais; conferir consistência com os critérios visuais e apontar regressões com evidências. | Resultado da inspeção visual, referências às telas/estados e problemas reproduzíveis. |
| **Luna — documentação simples** | Atualizar documentação direta, exemplos, notas de adoção e textos explicativos com base no comportamento já implementado. | Texto alinhado ao código e aos planos, sem definir contratos ou comportamento por conta própria. |

Fluxo padrão: Sol em reasoning `medium` orquestra e implementa; Astra entra quando contrato, segurança, algoritmo ou revisão crítica justificarem. Terra valida o eixo visual quando necessário; Luna pode cuidar de pesquisa e documentação simples. Pule etapas sem relação com a tarefa; para mudanças de documentação isoladas, Luna pode trabalhar diretamente a partir do briefing. Em tarefas visuais, Terra complementa a revisão técnica, não substitui a validação de código ou os testes previstos. A execução em paralelo só é apropriada depois que o orquestrador delimitar tarefas sem arquivos compartilhados.

### Política de reasoning e consumo (11/12/2026)

| Tipo de tarefa | Configuração padrão | Quando elevar |
| --- | --- | --- |
| Orquestração, implementação e testes | Sol 6.2 / medium | high se houver complexidade, regressão difícil ou contrato incerto |
| Arquitetura e revisão | Sol 6.2 / medium; Astra 6.2 / medium quando necessário | Astra / high em segurança, contratos amplos e problemas difíceis; xhigh excepcional |
| Inspeção visual | Terra 6.1 / medium | high apenas se a análise exigir |
| Documentação mecânica e investigação delimitada | Luna 6 / high, ou Sol / medium quando houver decisão técnica | manter Sol se a economia puder reduzir a qualidade |

- Usar a geração mais recente disponível de cada família (Sol 6.2, Astra 6.2, Terra 6.1 e Luna 6 na data deste registro); conferir a disponibilidade antes de delegar e evitar versões legadas quando houver sucessora.
- Começar com `medium` em vez de `high`, exceto Luna, que usa sempre `high` por preferência de custo-benefício; elevar os demais com justificativa concreta.
- Preferir um agente principal e delegar apenas resultados independentes com ganho claro; reaproveitar agentes em vez de repetir contexto. Não criar agente de revisão para toda mudança trivial.
- Usar testes direcionados durante implementação e uma suíte agregada no fechamento; não repetir buscas, logs e leitura integral desnecessariamente.
- Concentrar a economia em tarefas rotineiras, contexto repetido e delegações redundantes. Em arquitetura, segurança, contratos públicos, regressões difíceis e decisões de alto impacto, escolher o modelo e reasoning mais adequados à qualidade exigida, inclusive high ou superior quando necessário, sem impor a meta de 20% a essas tarefas.
- Medir redução por consumo real quando disponível. Não trocar modelo por um muito mais fraco só para atingir 20%; preservar critérios de aceite e revisão crítica.

## Como orquestrar (economia de tokens)

```mermaid
flowchart LR
  O[Orquestrador<br/>Opus 5.5, effort medium] -->|briefing fechado| S1[Implementador<br/>Sonnet 5.5]
  O -->|briefing fechado| S2[Implementador<br/>Sonnet 5.5]
  O -->|pergunta pontual| H[Batedor<br/>Haiku 5.5]
  S1 --> R[Revisor<br/>Opus 5.5, effort high]
  S2 --> R
  R -->|ajustes| S1
  R --> CI[CI: ds-preview.yml]
  CI -->|log resumido| H
```

1. **Uma sessão por fase.** O orquestrador lê só o plano da fase, [shared-foundation.md](shared-foundation.md) e [AGENTS.md](../../AGENTS.md). Não relê o repositório inteiro.
2. **O orquestrador quebra a fase em tarefas** usando a tabela abaixo e escreve um briefing por tarefa no formato do fim deste arquivo. Briefing bom é o que mais economiza: o subagente não precisa explorar.
3. **Implementadores trabalham em paralelo** quando as tarefas não tocam os mesmos arquivos (a tabela marca isso).
4. **Batedor (Haiku)** responde perguntas do tipo "onde está X", "quem chama Y", resume logs de CI e atualiza docs. Nunca decide arquitetura.
5. **Revisor (Opus, effort high)** lê o diff da fase contra o contrato e os critérios de aceite antes do push. Uma revisão por fase, não por arquivo.
6. **Testes:** rode só o que falhou enquanto corrige; a suíte completa roda no CI (`gh api -X POST repos/pablostefan/morphix/actions/workflows/ds-preview.yml/dispatches -f ref=<branch>`), e o Haiku resume o resultado.
7. **Effort:** Sonnet em `medium` para implementação; `high` só nas tarefas marcadas como difíceis. Opus em `medium` para orquestrar e `high` para revisar. Haiku em `low`.

## Atribuição por fase

Legenda: **O** Opus 5.5, **S** Sonnet 5.5, **H** Haiku 5.5. "‖" = pode rodar em paralelo com a linha anterior.

### F0. Base comum ([shared-foundation.md](shared-foundation.md))

| Tarefa | Modelo | Por quê |
| --- | --- | --- |
| `ci_review.dart` (agregado), `CommentState.axes`, `evaluateGate` por eixo, orçamento do comentário | **O** | Contrato que os três planos usam; erro aqui se espalha |
| `GraphConfig`/`AiConfig`/`FigmaConfig` só com `enabled` + validação no `doctor` | **S** ‖ | Mecânico, seguindo `DiffConfig` |
| Códigos `MX-6xx/7xx/8xx` | **S** ‖ | Mecânico |
| `stories[].args` no manifest | **S** ‖ | Gerador, escopo pequeno |
| Tipos e `fetchReview` no Studio | **S** ‖ | Mecânico |
| `docs/ci.md` (códigos novos) | **H** | Texto |
| Revisão da fase | **O** | |

### Grafo ([impact-graph.md](impact-graph.md))

| Fase / tarefa | Modelo | Por quê |
| --- | --- | --- |
| G0 protótipo com dartograph + ajuste do playground | **S** | Script e exploração |
| G1 extrator `morphix_graph` (visitor do AST, barrels, herança, tokens, tema, hash por declaração) | **O** (effort high) | Algoritmo onde bug é silencioso |
| G1 fixtures e testes do extrator | **S** ‖ | Depois que o Opus define os casos |
| G1 `ci_graph.dart` (ferramenta isolada em `.dart_tool`, cache) | **S** ‖ | Segue o padrão do catálogo escondido |
| G1 bloco "Impacto" no comentário | **S** | Dentro do orçamento definido na F0 |
| G1.5 página Graph no Studio (React Flow + elkjs) | **S** | UI bem especificada |
| G2 `scope: affected` e `--direct-components` no runner | **S** | Mudança localizada |
| G2 cruzamento estrutural × visual | **S** (effort high) | Regras simples, mas muitos casos |
| G2 Mermaid no comentário | **H** | Formatação |
| G3 detecção de quebra de API contra consumidores | **O** | Análise semântica |
| Revisão de cada fase | **O** | |

### IA nas PRs ([ai-pr-context.md](ai-pr-context.md))

| Fase / tarefa | Modelo | Por quê |
| --- | --- | --- |
| A0 extração de literais Base → Head do diff | **S** | Parsing com testes de fixture |
| A0 montagem de evidências (grafo ou imports) | **S** | |
| A1 prompt, esquema de saída e validação de citações | **O** | Qualidade e alucinação |
| A1 caminho do `/morphix explain` sem build (secrets) | **O** | Segurança |
| A1 cliente HTTP do provedor, cache, limites, `--dry-run` | **S** ‖ | Mecânico |
| A1 redação de segredos | **S**, revisado por **O** | |
| A1.5 MCP em leitura (`dart_mcp`) | **S** | Reaproveita o núcleo |
| A2 escrita no GitHub com `draft_id` + confirmação | **O** desenha, **S** implementa | Segurança |
| A4 MCP para o autor (`fix_context`, `verify`) | **O** desenha, **S** implementa | |
| Conjunto de avaliação (cenários do playground) | **H** monta os casos, **O** define os critérios | |

### Plataforma para agentes ([agent-platform.md](agent-platform.md))

| Fase / tarefa | Modelo | Por quê |
| --- | --- | --- |
| AG0: contrato do catálogo/evidências e saída CLI JSON | **O** | API para múltiplos clientes, proveniência e privacidade |
| AG0: índice, busca lexical, show/search e fixtures | **S** | Implementação delimitada pelo schema |
| M1: MCP de leitura de PR (especificado no plano de IA) | **O** desenha, **S** implementa | Contrato e transporte isolado |
| AG1: busca/detalhe MCP, skills de consumo, paridade com CLI | **S** ‖ | Não duplicar núcleo |
| AG2: verify local, browser/cenários, controle de execução | **O** desenha, **S** implementa | Segurança e evitar falso sucesso; depende de S1/S2 |
| AG3: POC catálogo publicado/remote MCP | **O** | ACL, autenticação e isolamento; só após demanda |
| Eval e documentação | **H** prepara casos, **O** define critérios | Medir reuso, sucesso verificável, tokens e tempo |

### Telas e fluxos ([screens-and-flows.md](screens-and-flows.md))

| Fase / tarefa | Modelo | Por quê |
| --- | --- | --- |
| S0: app de POC, Semantics, capturas repetidas e regressões plantadas | **S** | Medir antes de escolher automação |
| S1: contrato de registro/manifest, screen harness e navegação | **O** | Não alterar semântica de componente existente |
| S1: generator, perfis, captura full viewport, tela no Studio | **S** ‖ | Escopos independentes após contrato |
| S2: spec restrita, readiness/reset, comparação e taxonomia | **O** | Falso passe e execução de ações são riscos |
| S2: runner Playwright, relatório e timeline no Studio | **S** ‖ | Implementação e testes de fixture |
| S3: seleção G2, cobertura e CI/gate informativo | **O** desenha, **S** implementa | Segurança, orçamento e re-gate |
| S4: POC Maestro/Patrol e import/adapter | **S** | Escolher uma integração por evidência |
| Testes E2E e documentação de adoção | **S** testes, **H** docs | Fluxo crítico real, sem simular aprovação |

### Figma ([figma-comparison.md](figma-comparison.md)), só quando o Pablo retomar

| Fase / tarefa | Modelo | Por quê |
| --- | --- | --- |
| FG0 criar o DS de teste no Figma (MCP do Figma) e medir ruído | **S** | Uso de ferramenta guiado |
| FG1 anotações, manifest, cliente REST com cache por versão | **S** | |
| FG1 captura recortada com DPR (runner) | **S** (effort high) | Detalhe de pixel |
| FG2 extração de tokens e comparação | **O** | Regras de equivalência (cor, tipografia) |
| FG3 gate por categoria | **S** | Usa o contrato da F0 |

## Modelo usado pelo próprio Morphix (recurso de IA, não a implementação)

A explicação por componente é uma tarefa pequena e ancorada em fatos, então não precisa de modelo grande:

| Modo | Padrão recomendado | Custo estimado por PR (5 componentes, ~35 mil tokens de entrada, ~2,5 mil de saída) |
| --- | --- | --- |
| `auto` (toda PR) | `claude-haiku-5-5`, effort `low` | cerca de US$ 0,005 |
| `on_demand` (`/morphix explain`) | `claude-sonnet-5-5`, effort `medium` | cerca de US$ 0,10 |

O valor vem de `ai.model` no `morphix.yaml`; o padrão só é usado quando o campo está vazio. Confirmar com o conjunto de avaliação do A2 antes de fixar os padrões.

## Subagentes do Claude Code

Definidos em `.claude/agents/` neste repositório:

| Arquivo | Modelo | Uso |
| --- | --- | --- |
| [`morphix-architect.md`](../../.claude/agents/morphix-architect.md) | opus | Desenha contratos e tarefas difíceis; escreve briefings |
| [`morphix-implementer.md`](../../.claude/agents/morphix-implementer.md) | sonnet | Implementa um briefing fechado, com testes |
| [`morphix-scout.md`](../../.claude/agents/morphix-scout.md) | haiku | Busca no código, resumo de log de CI, documentação |
| [`morphix-reviewer.md`](../../.claude/agents/morphix-reviewer.md) | opus | Revisa o diff da fase contra o plano |

No Antigravity, use a mesma divisão escolhendo o modelo por tarefa: modelo de raciocínio forte para as linhas **O** e modelo rápido para as linhas **S** e **H**.

## Formato do briefing de tarefa

```markdown
## Tarefa <fase>.<n>: <título>
Plano: docs/plans/<plano>.md, seção <seção>
Contrato: docs/plans/shared-foundation.md, item <n> (não mude o contrato)
Arquivos que pode alterar: <lista exata>
Arquivos só para ler: <lista exata, com linhas quando útil>
O que fazer: <3 a 8 itens>
Fora de escopo: <o que não tocar>
Aceite: <critérios verificáveis>
Testes: <comando exato e casos novos>
Ao terminar: devolva o diff resumido e a saída dos testes. Não faça push.
```
