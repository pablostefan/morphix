# Planos do Morphix

Índice dos planos de evolução do Morphix, auditados contra o código em dezembro de 2026. Cada plano é autocontido: um agente (Codex, Antigravity, Claude Code, OpenCode, GitHub Copilot, Cursor) pode executá-lo sem ler o histórico de conversa. F0 e G1 já estão implementados no código; as demais fases e propostas têm o estado descrito abaixo.

Quem implementa e com qual modelo está em [execution.md](execution.md) (Opus decide e revisa, Sonnet implementa, Haiku procura e documenta; subagentes em `.claude/agents/`).

Leia primeiro [shared-foundation.md](shared-foundation.md): os planos compartilham o `morphix.yaml`, o `report.json`, o comentário de PR e o Studio. Essa base comum define os contratos uma vez, para os planos não se atropelarem.

## Estado

| Plano | Arquivo | Estado | Próximo passo | Doc original |
| --- | --- | --- | --- | --- |
| Base comum (contratos) | [shared-foundation.md](shared-foundation.md) | Implementado (F0), comentário/estado conferidos nas PRs #12 e #15 | Verificar artefatos e re-gate ponta a ponta | (novo, nasceu da auditoria) |
| Grafo de impacto | [impact-graph.md](impact-graph.md) | G1 implementado, bloco de impacto conferido na PR #12 (próximo: G1.5/G2; M1/AG0 e A0 podem avançar sem G2); G0 concluído (no-go para dartograph como motor, ver "Resultado do G0") | G1.5/G2; verificar artefatos em PR nova | [Claude Doc](https://claude.ai/artifact/BUUoMqns7ChzVrNq6NAhmw) |
| Contexto de IA nas PRs | [ai-pr-context.md](ai-pr-context.md) | M1 implementado localmente (validação em clientes reais pendente); A0 implementado localmente com fallback de imports diretos; A1 planejado | Validar M1 em clientes e A0 nas cinco PRs de teste | [Claude Doc](https://claude.ai/artifact/2zC99Y7L5yNB6WRE8fY8Qo) |
| Plataforma para agentes de IA | [agent-platform.md](agent-platform.md) | AG0/M1 locais; Claude Code conectado e registro Codex conferido; AG1 implementado (MCP local + duas skills), chamadas de tools em clientes pendentes | Testar clientes reais e medir uso; AG2 depende de S1/S2 | Nova direção |
| Telas, estados e fluxos | [screens-and-flows.md](screens-and-flows.md) | S0: app, fixtures e probe implementados; testes locais, build web e fluxo interativo no navegador integrado; medição automatizada no Chromium pendente | Executar workflow S0; decidir adapter S1 pela evidência | Nova direção |
| Comparação com Figma | [figma-comparison.md](figma-comparison.md) | **Estacionado pelo Pablo** (lembrete para decidir) | Não iniciar sem ok do Pablo | [Claude Doc](https://claude.ai/artifact/4iJSnhjPG8zkevey611bYd) |

Os arquivos deste diretório são a fonte de verdade para execução. Os Claude Docs ficam como histórico da discussão.

## Ordem recomendada de execução

Prioridade proposta em 10/12: duas frentes complementares, **agentes consumindo Morphix** e **validação reproduzível de telas e fluxos**. F0/G1 precisam ser validados em PR. M1, AG0 e S0 podem começar sem provedor de IA; o caminho BYOK continua independente e opt-in. Escopo de Figma não muda.

```mermaid
flowchart TD
  F0[F0 + G0 + G1<br/>implementados, validar PR] --> M1[M1 MCP simples de PR]
  F0 --> AG0[AG0 Catálogo e CLI JSON]
  F0 --> S0[S0 POC tela + Semantics]
  F0 --> A0[A0 Explicação determinística]
  F0 --> G15[G1.5 Graph no Studio]
  F0 --> G2[G2 scope affected]
  M1 --> AG1[AG1 Skills + MCP do catálogo]
  AG0 --> AG1
  S0 --> S1[S1 Telas e estados]
  S1 --> S2[S2 Fluxos e checkpoints]
  S2 --> S3[S3 CI e cobertura]
  G2 --> S3
  AG1 --> AG2[AG2 Verificação local para agentes]
  S2 --> AG2
  S3 --> S4[S4 POC device nativo]
  AG2 --> AG3[AG3 Catálogo compartilhado / remoto]
  A0 --> A1[A1 IA BYOK sob demanda]
  G2 --> A1
  M1 --> A15[A1.5 MCP + explain]
  A1 --> A15
  A15 --> A2[A2 Pedido de mudança confirmado]
  A2 --> A4[A4 Contexto de correção em PR]
  AG2 --> A4
  F0 -.estacionado.-> FG0[FG0 Validação Figma]
  FG0 -.-> FG1[FG1 MVP Figma]
```

1. **Validação F0/G1:** conferida a execução histórica nas PRs #12/#15 e CI da main; ainda verificar artefatos e re-gate em PR nova.
2. **AG0 + M1 (AI-first):** contexto real de componentes/tokens/uso via JSON e CLI e o MCP de leitura de PR. O agente usa seu próprio modelo; não depende de chave BYOK.
3. **S0 → S1 → S2 (telas/fluxos):** prova de capacidade com app consumidor, render de tela inteira e estados, depois execução de jornadas com assertions e checkpoints Base × Head.
4. **AG1 → AG2 (loop de desenvolvimento):** skills, busca MCP, captura, inspeção e verificação local, reutilizando o runner de cenários. Captura estática pode entrar após S1; fluxo após S2.
5. **G1.5/G2 → S3:** graph no Studio, diff dos afetados e seleção conservadora de telas/fluxos críticos. PR e nightly com cobertura explícita.
6. **A0/A1/A1.5/A2/A4:** explicação determinística, IA BYOK e ações de PR confirmadas. A0 pode começar cedo; A4 reaproveita a verificação local AG2. Não autorizar escrita automaticamente.
7. **S4 e AG3:** POC de nativo (Maestro/Patrol) e distribuição de catálogo compartilhado/remote MCP; avançar conforme demanda e medidas de POC.
8. **Figma** permanece estacionado até Pablo retomar; G3 (apps consumidores), camada de tokens do Figma e Cloud são evoluções posteriores.

Leia os planos novos antes de implementar as fases AG/S. As estimativas e interfaces são propostas, não funcionalidades já disponíveis. O diagrama representa dependências principais; fases que não alteram o mesmo contrato podem ser executadas independentemente.

## Evidências de validação (10/12/2026)

- [CI da main #147](https://github.com/pablostefan/morphix/actions/runs/48142093542), commit `8a7585c`: jobs `checks` e `morphix` concluídos com sucesso.
- [PR #12](https://github.com/pablostefan/morphix/pull/12): comentário do bot registra 2 componentes alterados, 8/15 stories, impacto global alimentado por tokens e dependência de DsCard. O estado HTML inclui os eixos visual/impacto. Evidência histórica, não valida mudança local ainda não publicada.
- [PR #15](https://github.com/pablostefan/morphix/pull/15): 0/15 stories alteradas, grafo habilitado e Base disponível. Confirma caminho de ausência de regressão.
- A publicação de artefatos e re-gate de uma PR nova continuam pendentes; não foi aberto PR nem disparado workflow nesta sessão.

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
| 11 | A anotação real é `@Morphix(figmaUrl: ...)`, e o gerador é um scanner de texto que não avalia expressões. `@Story(Type, figma: FigmaProps(...))` não é lido. O manifest ganhou args literais na F0, mas não contém o schema completo de knobs. | Figma | Parâmetros como literais de string (`figmaNode`, `figmaProps: {'Variant': 'Primary'}`) e args da story no manifest. |
| 12 | O runner usa viewport padrão de 600x380; o DPR padrão evoluiu para 4 (captura configurável por `diff.scale`). Um PNG do Figma em `scale: 2` com o tamanho do componente não é comparável com isso. | Figma | Modo de captura novo: recorte pelos bounds do componente (o Flutter já informa `contentWidth/Height`) e DPR igual a `figma.scale`. |
| 13 | `sourcePaths` do manifest tem só o arquivo da classe. O diff de código da IA não veria tokens e temas importados. | IA | Usar o conjunto de arquivos do grafo (G1); sem grafo, cair para imports diretos. |

## Como um agente deve trabalhar nestes planos

- Leia [../../AGENTS.md](../../AGENTS.md) e [execution.md](execution.md) (divisão por modelo e formato do briefing) (comandos de teste e regras do repositório) e depois a base comum.
- Execute uma fase por vez, na ordem acima. Cada fase tem critério de aceite e testes; não marque como pronta sem eles.
- Mantenha os contratos da base comum. Se precisar mudar um contrato, mude primeiro [shared-foundation.md](shared-foundation.md) e depois o código.
- Ao terminar uma fase, atualize a coluna "Estado" da tabela acima e a seção "Estado" do plano.
- Decisões do Pablo registradas em cada plano não se rediscutem; perguntas em aberto não se decidem sozinho: deixe a opção recomendada como padrão configurável e registre.
- Versionamento e tags não importam por enquanto (ferramenta ainda não lançada); use `ref: main`.
