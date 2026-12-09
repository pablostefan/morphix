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
| G1.5 página Graph no Studio (SVG próprio, layout em `graphLayout.ts`) | **O** (núcleo: tipos, `fetchGraph`, layout) + **S** (UI) | UI bem especificada; o layout é a parte que pode dar bug silencioso |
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
| A0.5 regras de triagem (sinais → veredito) | **O** | Regra errada vira falso "intencional" silencioso |
| A0.6 tabela de tokens e casamento com o mais próximo | **O** | Mesmo motivo; distância de cor |
| A0.5/A0.6 cenários e fixtures | **S** ‖ | Depois que o Opus fixou as regras |
| A0.5/A0.6 ligação na CI, config, `doctor`, `MX-705` | **S** ‖ | Mecânico |
| A0.5/A0.6 `docs/ci.md` | **H** ‖ | Texto |
| A1 prompt, esquema de saída e validação de citações | **O** | Qualidade e alucinação |
| A1 caminho do `/morphix explain` sem build (secrets) | **O** | Segurança |
| A1 cliente HTTP do provedor, cache, limites, `--dry-run` | **S** ‖ | Mecânico |
| A1 redação de segredos | **S**, revisado por **O** | |
| A1.5 MCP em leitura (`dart_mcp`) | **S** | Reaproveita o núcleo |
| A2 escrita no GitHub com `draft_id` + confirmação | **O** desenha, **S** implementa | Segurança |
| A4 MCP para o autor (`fix_context`, `verify`) | **O** desenha, **S** implementa | |
| Conjunto de avaliação (cenários do playground) | **H** monta os casos, **O** define os critérios | |

### Fuzz de knobs ([knob-fuzz.md](knob-fuzz.md))

| Fase / tarefa | Modelo | Por quê |
| --- | --- | --- |
| K1 contratos, teste gerado, parser, eixo, gate, `doctor` | **O** | Contrato novo no relatório e no gate; teste gerado que não roda localmente |
| K1 testes de unidade | **S** | Depois que o Opus fixou o formato |
| K1 `docs/ci.md` | **H** ‖ | Texto |
| K1 tipos do Studio | **S** ‖ | Mecânico |
| K2 achados novos contra a Base, selo e aba no Studio | **S**, revisado por **O** | |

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
