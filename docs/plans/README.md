# Planos do Morphix

Comece pelo [estado atual](current-state.md) para retomar o piloto. O [roadmap do Morphix](roadmap.md) reúne as prioridades, funcionalidades disponíveis e decisões de escopo.

Índice dos planos de evolução do Morphix, auditados contra o código em dezembro de 2026. Cada plano é autocontido: um agente (Antigravity, Claude Code, Cursor) pode executá-lo sem ler o histórico de conversa.

Quem implementa e com qual modelo está em [execution.md](execution.md) (Opus decide e revisa, Sonnet implementa, Haiku procura e documenta; subagentes em `.claude/agents/`).

Leia primeiro [shared-foundation.md](shared-foundation.md): os planos escrevem no mesmo `morphix.yaml`, no mesmo `report.json`, no mesmo comentário de PR e no mesmo Studio. Essa base comum define os contratos uma vez, para os planos não se atropelarem.

## Estado

| Plano | Arquivo | Estado | Próximo passo | Doc original |
| --- | --- | --- | --- | --- |
| Validação ampla de adoção | [pilot-validation.md](pilot-validation.md) | Planejada; jornadas parciais já exercitadas | Executar checklist com instalação limpa, primeiro CI/publicação e consumidores reais | (novo, continuidade do piloto) |
| Auditoria de integração do consumidor | [Guia da skill](../../plugins/morphix/skills/morphix-integration-audit/SKILL.md) | Disponível no plugin | Executar o piloto em projeto consumidor e avaliar o relatório anonimizado | [Estado atual](current-state.md) |
| MCP no Codex e DS externo | [mcp-integration.md](mcp-integration.md) | Validado localmente | Revisar a PR do MCP no Morphix | DS #1, #2 e #3 |
| Revisão por Produto e Design | [product-design-review.md](product-design-review.md) | Primeira melhoria visual e fase 5 (conversas, ciclo de vida, evidência, resumo na PR, MCP) implementadas; [handoff](phase-5-handoff.md) | Validar com Produto e Design; testar o Worker com Cloudflare real | (novo, pedido do Pablo) |
| Base comum (contratos) | [shared-foundation.md](shared-foundation.md) | Implementado (F0), pendente de validação em PR | Fase G0 / A0 | (novo, nasceu da auditoria) |
| Grafo de impacto | [impact-graph.md](impact-graph.md) | G1 e G1.5 implementados, pendentes de validação em PR; G2 implementado (runner `scope: affected`, cruzamento, Mermaid, aba Impact do Studio), pendente de validação em PR (aceite no playground com mais de 40 stories); para a IA, o próximo é A0; G0 concluído (no-go para dartograph como motor, ver "Resultado do G0") | Validar G1, G1.5 e G2 em PR; depois G3 | [Claude Doc](https://claude.ai/artifact/BUUoMqns7ChzVrNq6NAhmw) |
| Impact Center (PRs, cortes de RC, MCP e Teams) | [impact-center.md](impact-center.md) | IC0 (contratos, `ImpactStore` `static`/`api`, `ci_*` e `doctor`), IC1 + IC2 (Studio com Versões, Alterações, Grafo e exportação MD/JSON/CSV) e IC3 + IC4 (`morphix ci cut`, auto-registro por `ref_patterns`, `previousRC -> currentRC`, `StaticImpactStore`/`ApiImpactStore.writeCut` com pruning `maxCuts`, `ImpactCutsView` com fallback client-side e exportação de cortes) implementados (`feat/impact-center`, PR #34); IC5–IC6 planejadas | IC5 (MCP `packages/morphix_mcp`) e IC6 (Microsoft Teams Adaptive Card 1.4 para PR e RC) | (novo, pedido do Pablo) |
| Contexto de IA nas PRs | [ai-pr-context.md](ai-pr-context.md) | M1 (MCP somente leitura) e A0 (explicação determinística, `ai.enabled: true`) implementados, pendentes de validação em PR (aceite do A0: cinco PRs de teste no playground ainda por fazer); A0.5 (triagem intencional/revisar) e A0.6 (checagem de tokens) com núcleo implementado, faltando ligação na CI, config e docs; A1 (IA BYOK, `mode: auto`, `/morphix explain`, `ci explain --dry-run` e cache por hash) implementado (Opus, 09/12/2026), pendente de validação em PR; resto planejado | Validar M1, A0 e A1 em PR; aceite do A1 com chave real no playground; A0.5/A0.6 (briefings S-A, S-B); depois A2 | [Claude Doc](https://claude.ai/artifact/2zC99Y7L5yNB6WRE8fY8Qo) |
| Fuzz de knobs (overflow e layout) | [knob-fuzz.md](knob-fuzz.md) | K1 e K2 integrados, bloqueio remoto confirmado na PR #23 do playground | Confirmar desbloqueio e isolamento dos comentários de GitHub e Azure | (ideia 3 de IA/qualidade do Pablo, sem doc) |
| Páginas, fluxos, componentes novos e acessibilidade | [pages-flows-a11y.md](pages-flows-a11y.md) | Planejado (09/12/2026); VO-1 (comando `morphix a11y`), VO-2 (eixo `a11y` na PR: diff de leitura e gate por regressão) VO-3 (aba VoiceOver no Studio), P2 (`@MorphixPage`, viewport, `@MorphixHarness`) e P2b parte 1 (`provides:` gera fakes por cenário) implementados, pendentes de validação numa PR real; 8 decisões abertas do Pablo | `doctor --mocks`, injeção automática dos fakes (Provider/GetIt/Riverpod), P3 (fluxos) e P0 (componente novo sem Base) | (novo, pedido do Pablo) |
| Plugin de IA para agentes | [Plano](ai-plugin.md) e [auditoria](ai-plugin-audit.md) | PR #51 em revisão | Retestar correções e validar revisão com pedido aberto | [Guia](../agent-plugin.md) |
| Comparação com Figma | [figma-comparison.md](figma-comparison.md) | **Estacionado pelo Pablo** (lembrete para decidir) | Não iniciar sem ok do Pablo | [Claude Doc](https://claude.ai/artifact/4iJSnhjPG8zkevey611bYd) |

Para a PR #34, consulte também [Impacto e evolução de versões](impacto-releases.md). O plano registra a implementação local e os critérios de aceite para o comparador antes de avançar para MCP, Teams e migrações.

Os arquivos deste diretório são a fonte de verdade para execução. Os Claude Docs ficam como histórico da discussão.

## Ordem recomendada de execução

```mermaid
flowchart LR
  F0[F0 Base comum<br/>report + yaml + comentário] --> G0[G0 Protótipo do grafo]
  G0 --> G1[G1 graph.json<br/>+ bloco Dependentes]
  F0 --> A0[A0 Explicação<br/>determinística]
  G1 --> A0
  G1 --> G15[G1.5 Página Graph<br/>no Studio]
  G1 --> G2[G2 scope: affected<br/>+ cruzamento visual]
  A0 --> A1[A1 IA BYOK<br/>on_demand]
  G2 --> A1
  G1 --> M1[M1 MCP simples<br/>leitura]
  M1 --> A15[A1.5 MCP + explain]
  A1 --> A15
  A15 --> A2[A2 MCP pedido de mudança]
  F0 -.estacionado.-> FG0[FG0 Validação Figma]
  FG0 -.-> FG1[FG1 MVP Figma]
```

1. **F0, base comum** (2 a 3 dias). Sem ela, cada plano inventa seu próprio campo no relatório e seu próprio bloco no comentário.
2. **G0 e G1, grafo estrutural** (cerca de 1 semana). Vem antes da IA porque dá a ela a causa ("mudou porque o `DsSpacing.md` mudou") e o conjunto certo de arquivos para o diff de código. Também corrige um problema real de hoje (o corte alfabético acima de 40 stories, ver o plano do grafo).
3. **A0, explicação determinística** (2 a 3 dias). Já entrega valor sem chave de API e vira o esqueleto da IA.
4. **G1.5, página Graph no Studio** (3 a 5 dias) e **G2, scope `affected` e cruzamento visual** (cerca de 1 semana).
5. **M1, MCP simples de leitura** (3 a 4 dias, sem IA nem chave; pedido do Pablo em 08/12). Pode rodar em paralelo com o A0. Depois **A1, IA BYOK sob demanda** (cerca de 1 semana), depois **A1.5, MCP com explicações** (2 dias) e **A2, MCP com pedido de mudança** (cerca de 1 semana).
6. **Figma**: só quando o Pablo decidir retomar. Ele depende apenas da F0, então pode entrar em paralelo a qualquer momento.
7. Depois: G3 (apps consumidores), camada de tokens do Figma, Cloud.

## Principais achados da auditoria

Os detalhes e as correções estão em cada plano; aqui está o que muda a execução.

| # | Achado | Afeta | Correção proposta |
| --- | --- | --- | --- |
| 1 | Com `diff.scope: auto` e até 40 stories, o runner (`tools/visual-diff/src/pixel-diff.mjs`, `resolveTargetComponentIds`) **já compara todos os componentes**, com limiar indireto de 0,15%. Num DS pequeno, dependentes que mudam de pixel já aparecem. O que falta é a causa ("via DsButton") e, acima de 40 stories, o corte é alfabético e pode deixar de fora justamente os dependentes. | Grafo | `scope: affected` substitui o corte alfabético; o grafo vira atribuição de causa, não só detecção. |
| 2 | `package:analyzer` não pode entrar em `packages/morphix`, que é dev_dependency do app do time: conflita com o analyzer de `build_runner`, `freezed` etc. O `dartograph` fixa `analyzer >=14.3.0 <14.6.0`. | Grafo | Ferramenta isolada gerada em `.dart_tool/morphix/graph/` com pubspec próprio, no mesmo padrão do catálogo escondido. |
| 3 | O leitor de YAML (`ci_yaml.dart`) é um subconjunto: aceita mapas aninhados e listas de escalares, **mas não lista de mapas**. `consumers: [{repo, branch}]` e mapas de token por categoria precisam caber nisso. | Grafo, Figma, IA | Schemas desenhados para o subconjunto (mapas e listas de strings), ou estender o parser com testes. |
| 4 | O Studio rejeita `schemaVersion !== 1` no manifest e no `report.json` (`studio/src/lib/manifestLoader.ts`). Subir a versão quebra Studios já publicados. | Todos | Só campos opcionais aditivos; `schemaVersion` continua 1. |
| 5 | Os códigos `MX-3xx` já são de publicação (`MX-301..304`). O plano do Figma usava `MX-3xx` para erros do Figma. | Figma | Faixas novas: `MX-6xx` Figma, `MX-7xx` IA, `MX-8xx` grafo. |
| 6 | Em PR de fork, o Morphix já não roda o diff nem publica (`MX-304`). As estratégias de "cache para fork" dos planos de Figma e IA são desnecessárias. | Figma, IA | Remover; fork segue o comportamento atual. |
| 7 | A aprovação é um só label (`diff.approval_label`) e o `CommentState` guarda só o resumo do diff visual. Um gate do Figma em `block` aprovado pelo mesmo label aprova tudo junto, e o re-gate (label ou `/morphix approve`) não teria os dados do Figma. | Figma | `CommentState` ganha resumos por eixo (F0) e a aprovação continua única, documentada como "aprova a PR inteira". |
| 8 | Comentário do GitHub tem limite de 65.536 caracteres. Guardar explicações de IA no `<!-- morphix-state -->` estoura em PR grande. | IA | Explicação completa em `explain.json` publicado com o preview; no comentário vai só o resumo. |
| 9 | `/morphix explain` roda por `issue_comment`, que tem acesso a secrets mesmo quando a PR vem de fork. Se o job fizer checkout e build do código da PR, executa código não confiável com a chave. | IA | O job de explain **nunca** faz build: lê o `report.json` publicado e o diff via API. |
| 10 | Figma REST: GET image e GET file nodes são Tier 1, com 10 req/min num assento Full/Dev do plano Pro e **20 por mês** em assento View/Collab. Variáveis via REST só no Enterprise. Code Connect só em Organization/Enterprise e sem parser Flutter. | Figma | Token obrigatoriamente de assento Dev/Full, uma chamada por arquivo, cache por `lastModified`; Code Connect sai do roadmap. |
| 11 | A anotação real é `@Morphix(figmaUrl: ...)`, e o gerador é um scanner de texto que não avalia expressões. `@Story(Type, figma: FigmaProps(...))` não é lido. O manifest não tem os args/knobs das stories. | Figma | Parâmetros como literais de string (`figmaNode`, `figmaProps: {'Variant': 'Primary'}`) e args da story no manifest. |
| 12 | O runner captura com `deviceScaleFactor: 1` num viewport fixo de 600x380. Um PNG do Figma em `scale: 2` com o tamanho do componente não é comparável com isso. | Figma | Modo de captura novo: recorte pelos bounds do componente (o Flutter já informa `contentWidth/Height`) e DPR igual a `figma.scale`. |
| 13 | `sourcePaths` do manifest tem só o arquivo da classe. O diff de código da IA não veria tokens e temas importados. | IA | Usar o conjunto de arquivos do grafo (G1); sem grafo, cair para imports diretos. |

## Como um agente deve trabalhar nestes planos

- Leia [../../AGENTS.md](../../AGENTS.md) e [execution.md](execution.md) (divisão por modelo e formato do briefing) (comandos de teste e regras do repositório) e depois a base comum.
- Execute uma fase por vez, na ordem acima. Cada fase tem critério de aceite e testes; não marque como pronta sem eles.
- Mantenha os contratos da base comum. Se precisar mudar um contrato, mude primeiro [shared-foundation.md](shared-foundation.md) e depois o código.
- Ao terminar uma fase, atualize a coluna "Estado" da tabela acima e a seção "Estado" do plano.
- Decisões do Pablo registradas em cada plano não se rediscutem; perguntas em aberto não se decidem sozinho: deixe a opção recomendada como padrão configurável e registre.
- Versionamento e tags não importam por enquanto (ferramenta ainda não lançada); use `ref: main`.
