# Base comum dos planos (fase F0)

**Estado:** implementado (F0); comentário e estado conferidos nas PRs #12/#15, artefatos e re-gate em PR nova pendentes (ver [evidências](README.md#evidências-de-validação-10122026)). Pré-requisito de [impact-graph.md](impact-graph.md), [ai-pr-context.md](ai-pr-context.md) e [figma-comparison.md](figma-comparison.md).
**Esforço:** 2 a 3 dias.

## Objetivo

Os três planos acrescentam um eixo novo à revisão de uma PR: **impacto** (grafo), **explicação** (IA) e **design** (Figma), ao lado do eixo que já existe, **visual** (Base vs Head). Todos escrevem no mesmo `morphix.yaml`, no mesmo relatório, no mesmo comentário e no mesmo Studio. Esta fase cria esses contratos uma vez, vazios e desligados, para que cada plano só preencha o seu pedaço.

Sem esta fase, o risco concreto é: três formatos de relatório, três blocos soltos no comentário, três jeitos de aprovar e um Studio que quebra ao ler o relatório novo.

## Como o código funciona hoje (o que esta fase toca)

| Peça | Onde | Comportamento atual |
| --- | --- | --- |
| Configuração | `packages/morphix/lib/src/ci/ci_config.dart`, `ci_yaml.dart` | `MorphixCiConfig.fromYaml` lê `diff:` e `previews:`. O YAML é um subconjunto próprio: mapas aninhados por indentação, listas de escalares (`- x` e `[a, b]`), comentários. **Não aceita lista de mapas.** |
| Pipeline da PR | `packages/morphix/lib/src/ci/ci_command.dart`, `_review()` | build do Head → Base publicada ou local → `gitChangedFiles` → `detectChangedComponents` → `runVisualDiff` (Node) → publish → comentário e status. |
| Relatório visual | `tools/visual-diff/src/run-diff.mjs` grava `<head>/morphix-diff/report.json` (`schemaVersion: 1`) | Publicado com o preview; o Studio lê em `studio/src/lib/manifestLoader.ts` (`fetchVisualDiffReport`). |
| Saída do job | `_writeOutputs` grava `.morphix/report.json` (`verdict`, `previewUrl`, `diff`) e `.morphix/comment.md` | O `action.yml` lê `verdict` e `previewUrl` daí. |
| Gate | `ci_report.dart`, `evaluateGate` | Um estado (`passed`, `approved`, `blocked`, `pending`, `skipped`, `failed`) a partir do resumo visual e de um label. |
| Estado no comentário | `ci_report.dart`, `CommentState` | `<!-- morphix-state {sha, studioUrl, summary} -->`. Permite re-gate por label ou `/morphix approve` sem rebuild (`_regate`). |
| Comentário | `ci_report.dart`, `buildPrComment` | Veredito, Base → Head, link do Studio, tabela `Component \| Change \| Stories \| Visual diff \| Links`, miniaturas, notas. |
| Códigos de erro | `ci_errors.dart` | `MX-1xx` config, `MX-2xx` build/diff, `MX-3xx` publicação, `MX-4xx` feedback, `MX-501` gate. |
| Manifest | `morphix_generator.dart`, `_renderManifestJson` | `schemaVersion: 1`; por componente `id, title, description, category, tags, sourcePaths, previewFiles, figmaUrl?, stories[{id, name, defaultDark}]`. |
| Studio | `studio/src/types/morphix.ts`, `components/Inspector.tsx` | Rejeita `schemaVersion !== 1`. Inspector com abas Props, Changes e Figma (iframe de embed). |

## Contratos

### 1. `morphix.yaml`: um bloco por eixo, desligado por padrão

```yaml
graph:        # impact-graph.md
  enabled: false
explain:      # A0, publicação determinística (independente de IA)
  enabled: false
ai:           # ai-pr-context.md
  enabled: false
figma:        # figma-comparison.md
  enabled: false
```

Regras para todos os blocos:

- Ausente ou `enabled: false` = comportamento idêntico ao de hoje. Nenhum teste existente pode mudar de resultado.
- Só mapas e listas de strings (o subconjunto do `ci_yaml.dart`). Onde um plano precisar de lista de objetos, use um mapa com chave (ex.: `consumers: { app_checkout: { repo: ..., path: ... } }`).
- Segredos nunca no arquivo: só o **nome** da variável de ambiente (`token_env`, `api_key_env`).
- Cada bloco vira uma classe em `ci_config.dart` (`GraphConfig`, `ExplainConfig`, `AiConfig`, `FigmaConfig`) com valores padrão no construtor, como `DiffConfig`. Valor inválido lança `MorphixCiError.of(MorphixCiCode.configInvalid, detail: '<chave> ...')`.
- `morphix doctor` (`morphix_doctor.dart`) valida os blocos e avisa quando o segredo nomeado não está no ambiente.

### 2. Relatório agregado: `morphix-review.json`

O runner continua gravando `morphix-diff/report.json` como hoje (o Studio já publicado depende dele). Depois de todos os eixos, o CLI grava um arquivo novo **ao lado**, publicado com o preview:

```
<preview do Head>/
  morphix_manifest.json          # existe
  morphix-diff/report.json       # existe (eixo visual)
  morphix-review.json            # NOVO: agregado por componente
  morphix-graph/graph.json       # impact-graph.md
  morphix-explain/explain.json   # ai-pr-context.md (A0 opt-in ou A1)
  morphix-figma/report.json      # figma-comparison.md
  morphix-figma/<componente>/<story>/{figma,head,diff}.png
```

```json
{
  "schemaVersion": 1,
  "sha": "abc1234",
  "baseSha": "def5678",
  "axes": {
    "visual": { "enabled": true, "changedComponents": 2, "maxPercent": 6.8 },
    "impact": { "enabled": true, "dependents": 4, "visuallyConfirmed": 2, "global": false },
    "figma":  { "enabled": false },
    "explain": { "enabled": true, "mode": "deterministic", "components": 2 }
  },
  "components": {
    "ds_button": {
      "change": "modified",
      "visual": { "status": "changed", "maxContentDiffPercent": 6.8 },
      "impact": { "role": "changed", "dependents": ["ds_card"] },
      "explain": { "verdict": "intentional", "confidence": "medium", "headline": "Raio 12 → 28 em ds_button.dart:41" },
      "figma": null
    }
  }
}
```

Regras:

- `schemaVersion` fica em **1** e todo campo novo é opcional. O Studio trata ausência como "eixo desligado".
- Cada eixo é dono só do seu sub-objeto (`impact`, `explain`, `figma`). Detalhes grandes vão no arquivo do eixo; o agregado guarda só o resumo usado no comentário, na sidebar do Studio e no re-gate.
- `.morphix/report.json` (saída do job) passa a incluir `review` com o mesmo conteúdo, para o `action.yml` e para outras CIs.
- Escrito por uma função nova `writeReview(...)` em `packages/morphix/lib/src/ci/ci_review.dart`, chamada em `_review()` antes do publish.
- Detalhes fixados na implementação da F0: `buildReview(...)` monta o eixo visual (`axes.visual` com `enabled`, `changedComponents`, `changedStories`, `totalStories`, `maxPercent`; só `enabled` quando o diff não rodou). Os quatro eixos são sempre escritos em `axes`; eixo que não rodou é `{"enabled": false}`. `components` tem os componentes de `changes` e depois os que o diff visual relatou; `change` é omitido quando o componente só aparece no diff (`scope: all`); `visual`, `impact`, `explain` e `figma` são `null` quando o eixo não tem dado para o componente. Cada plano preenche o seu eixo com `MorphixReview.withAxis('<eixo>', ReviewAxis(...), components: {...})`.

### 3. Ordem do pipeline em `_review()`

```
build Head → Base → arquivos alterados
  → [G] grafo: símbolos alterados e dependentes          (impact-graph.md)
  → componentes alterados (hoje) + dependentes (G)
  → diff visual (scope: affected usa o grafo)
  → [F] Figma: baixar referência e comparar              (figma-comparison.md)
  → [A] explicação determinística, IA se mode: auto      (ai-pr-context.md)
  → writeReview → publish → comentário + status
```

Cada etapa nova é um `try` isolado: falha vira nota no comentário com o código MX, **nunca** derruba o diff visual nem o publish (mesmo padrão de `MorphixCiCode.diffFailed` hoje).

### 4. Gate e aprovação

- `evaluateGate` passa a receber os resumos por eixo e devolve o **pior** estado entre o visual (regra atual) e o Figma (`figma.gate`). Grafo e IA **nunca** bloqueiam.
- A aprovação continua única: o label `diff.approval_label` ou `/morphix approve` aprova a PR inteira (visual e Figma). Isso fica escrito no comentário quando o Figma está em `block`: "Aprovar aceita também as divergências do Figma".
- `CommentState` ganha `axes` (o mesmo objeto de `morphix-review.json`, só os números), mantendo `summary` para comentários antigos. `_regate` recalcula com `axes` quando existir.
- Detalhes fixados na implementação da F0: `axes` só é gravado no estado quando um eixo além do visual está ligado (sem eixo novo, o comentário é idêntico ao de antes). O eixo Figma entra no gate só pelos contadores `axes.figma.blocking` (componentes com divergência em nível `block`) e `axes.figma.warnings` (nível `warn`), definidos em `FigmaAxisKeys`; o plano do Figma decide como seus níveis viram esses contadores. `blocking > 0` dá `blocked` com `MX-604`, `warnings > 0` dá `pending`, aprovação dá `approved`. O resultado é o pior entre visual e Figma (`skipped < passed < approved < pending < blocked < failed`), e o resumo cita o outro eixo quando ele também pede atenção.

### 5. Comentário da PR: ordem fixa e orçamento

```
<!-- morphix-pr-compare -->
<!-- morphix-state {...} -->
## Morphix Visual Review
<veredito>
Base → Head
[Open in Morphix Studio]
<resumo da IA, uma linha, só se ai.enabled>
| Component | Change | Stories | Visual diff | Figma* | Reading* | Links |
<miniaturas, como hoje>
<details> Impacto (N dependentes) </details>          # grafo
<details> Explicações por componente </details>     # IA/determinística
<details> Figma: tokens divergentes </details>       # Figma camada 2
<notas>
```

- Colunas com `*` só aparecem quando o eixo está ligado.
- Cada `<details>` é montado por uma função do seu plano em um arquivo próprio (`ci_impact.dart`, `ci_explain.dart`, `ci_figma.dart`) e recebe um orçamento de caracteres. O comentário inteiro fica abaixo de **60.000** caracteres (o GitHub corta em 65.536); passou disso, o bloco vira "N itens, veja no Studio".
- Detalhes fixados na implementação da F0 (`buildPrComment`): os slots são `aiSummary`, `figmaColumn`, `readingColumn` (mapa id → célula; `null` esconde a coluna) e `details` (`CommentDetails` com `block`, `summary`, `items` e `render(budget)`). Prioridade do orçamento: o que sempre aparece (estado, veredito, 5 linhas visíveis, miniaturas, notas), depois as linhas recolhidas da tabela, depois os blocos na ordem fixa `impact`, `explain`, `figma`. O stub de cada bloco fica reservado; um bloco cujo `render` passa do espaço que sobrou vira o stub, e o próximo bloco ainda pode caber. Limite conhecido: os links do Studio levam `changed=<todos os ids>`, então com algumas centenas de componentes alterados a parte fixa sozinha passa de 60.000 (ver nota de follow-up da F0).
- `<details>` e tabelas Markdown funcionam em GitHub, GitLab e Azure DevOps. Mermaid renderiza em GitHub e GitLab; no Azure, mande o texto equivalente (ver o plano do grafo).

### 6. Códigos de erro

| Faixa | Eixo | Exemplos |
| --- | --- | --- |
| `MX-6xx` | Figma | `MX-601` token ausente ou sem permissão, `MX-602` rate limit, `MX-603` node não encontrado, `MX-604` divergência bloqueante |
| `MX-7xx` | IA | `MX-701` chave ausente, `MX-702` provedor falhou ou estourou limite, `MX-703` saída inválida descartada |
| `MX-8xx` | Grafo | `MX-801` análise falhou, `MX-802` grafo do Base indisponível (cai para estrutural do Head) |

Adicione em `MorphixCiCode` (`ci_errors.dart`) e em "Códigos de erro" de `docs/ci.md`. Só `MX-604` muda o gate; os demais viram nota.

### 7. Manifest: campos opcionais que os planos precisam

| Campo | Para quem | Origem |
| --- | --- | --- |
| `components[].sourcePaths` | Grafo, IA | Já existe (só o arquivo da classe). O grafo complementa com o conjunto real de arquivos. |
| `components[].stories[].args` | Figma (variante por story), IA (props da story) | Novo: args literais que o gerador já lê da `@Story`/`@Morphix(args:)`, só valores escalares. |
| `components[].figma` | Figma | Novo, ver o plano do Figma. `figmaUrl` continua aceito. |

`schemaVersion` do manifest também fica em 1.

### 8. Studio

- `studio/src/types/morphix.ts`: tipos `MorphixReview`, `ReviewAxes`, `ComponentReview` (todos opcionais).
- `studio/src/lib/manifestLoader.ts`: `fetchReview(...)` igual a `fetchVisualDiffReport`, retornando `null` quando o arquivo não existe (preview antigo).
- `Inspector.tsx`: as abas novas (`Impact`, `Explain`) só aparecem quando o eixo tem dados para o componente; a aba `Figma` existente passa a ter os modos Compare/Embed (plano do Figma).
- `ComponentSidebar.tsx`: um selo por eixo, no máximo dois visíveis por linha.

## Tarefas da fase F0

| # | Tarefa | Arquivos |
| --- | --- | --- |
| 1 | Classes `GraphConfig`, `AiConfig`, `FigmaConfig` com só `enabled` e parsing | `ci_config.dart` |
| 2 | Códigos `MX-6xx`, `MX-7xx`, `MX-8xx` (mensagem e correção) | `ci_errors.dart`, `docs/ci.md` |
| 3 | `ci_review.dart`: modelo do agregado, `writeReview`, inclusão em `.morphix/report.json` | novo `ci_review.dart`, `ci_command.dart` (`_review`, `_writeOutputs`) |
| 4 | `CommentState.axes` com compatibilidade de leitura | `ci_report.dart` |
| 5 | `evaluateGate` aceitando eixos (sem eixo novo, resultado idêntico) | `ci_report.dart` |
| 6 | Comentário com slots de coluna e de `<details>` e orçamento de 60.000 caracteres | `ci_report.dart` (`buildPrComment`) |
| 7 | `stories[].args` no manifest | `morphix_generator.dart` (`_renderManifestJson`) |
| 8 | Tipos e `fetchReview` no Studio | `studio/src/types/morphix.ts`, `studio/src/lib/manifestLoader.ts` |
| 9 | `doctor` valida os blocos novos | `morphix_doctor.dart` |

## Critérios de aceite e testes

- `cd packages/morphix && flutter test`: todos os testes existentes passam sem alteração.
- Novos testes em `packages/morphix/test/morphix_ci_test.dart`:
  - `fromYaml` com e sem os blocos novos; valor inválido gera `MX-102`.
  - `CommentState.parse` lê um comentário antigo (sem `axes`) e um novo.
  - `buildPrComment` sem eixos novos gera exatamente o comentário de hoje (teste de snapshot da string).
  - Comentário com muitos componentes fica abaixo de 60.000 caracteres.
- `cd studio && npm test`: `fetchReview` devolve `null` para 404 e o Studio abre um preview antigo sem erro.
- Rodar o workflow `ds-preview.yml` numa PR deste repo: comentário e status iguais aos de antes; `morphix-review.json` publicado.

## Riscos

| Risco | Mitigação |
| --- | --- |
| Quebrar Studios já publicados | `schemaVersion` fica 1, arquivo novo em vez de mudar o antigo |
| Comentário cresce demais | Orçamento por bloco e total; detalhe no Studio |
| Um eixo derruba a PR | `try` isolado por etapa; só `MX-604` (Figma em `block`) bloqueia |
| Comentário passa de 60.000 caracteres com centenas de componentes alterados (nota de follow-up da F0) | A parte fixa do comentário inclui os links do Studio, que levam `changed=<ids>`. Follow-up: o Studio lê a lista de alterados de `morphix-review.json` e o comentário limita ou omite `changed=` |
| Parser de YAML limitado | Schemas pensados para o subconjunto; se for estender, testes de regressão para todos os exemplos de `docs/ci.md` |

## Addendum proposto: agentes, telas e fluxos (10/12/2026)

Esta seção é **planejada**, não descreve a F0 já implementada. As fases AG e S seguem [agent-platform.md](agent-platform.md) e [screens-and-flows.md](screens-and-flows.md). Não alterar contratos efetivos até iniciar a respectiva fase.

- O manifest mantém `schemaVersion: 1` e `components` existentes. `screens` será uma coleção opcional de entradas com stories, paths e IDs estáveis; IDs únicos entre as duas coleções. O Studio/runner antigos ignoram screens, sem tratá-las como componentes.
- O bloco `scenarios:` (opt-in, mapas e listas escalares) configura perfis, diretório de specs JSON, seleção, timeout e orçamento. Sem bloco, componentes e CI funcionam como antes.
- Detalhes em `morphix-scenarios/report.json`, com SHA Base/Head, digest da spec, perfil, status por lado, assertions, checkpoints, cobertura e links. O manifest/agregado/report atuais não mudam de versão.
- Proposta de agregado: `axes.scenarios` opcional com contadores separados de screens, flows, regressões funcionais/visuais, unavailable e coverage; `screens` e `flows` opcionais no nível superior para resumo por ID. Não colocar jornadas no mapa `components` nem somar seus percentuais aos de componentes. O código atual aceita quatro eixos; adaptar apenas na fase S correspondente, com testes de leitura de previews antigos e novos.
- Rodar cenários em etapa isolada após o diff de componentes e antes de explicações/publicação. Compartilhar build e comparação PNG quando seguro, não o estado do browser entre cenários.
- MVP informativo: detalhes e nota compacta no comentário seguindo o orçamento F0; não mudar regras de gate por default. Reservar faixa `MX-9xx` para cenários (validação de specs, readiness, execução, regressão funcional e cobertura, a detalhar na implementação).
- Gate funcional futuro requer nova decisão: não permitir que a aprovação visual ou o modelo mascare assertion funcional. Antes, vincular aprovação ao SHA. Preservar `CommentState` e re-gate compatíveis; nunca build do Head em issue_comment.
- Catálogo enriquecido opt-in em `morphix-agent/catalog.json` e detalhes por ID; formato estruturado e evidência reutilizados por CLI/MCP. Mantém o manifest mínimo e não publica segredos, snippets ou dados sensíveis automaticamente.
- Validar cada artefato por schema/commit/perfil; ausência é parcial/unavailable, não pass. Readiness e automação são extensões aditivas do bridge, com origem e identidade de execução verificadas.

## Referências

- Limite de tamanho de comentário do GitHub (65.536 caracteres): [documentação de issue comments da API REST](https://docs.github.com/en/rest/issues/comments)
- Renderização de Mermaid no GitHub: [Creating diagrams](https://docs.github.com/en/get-started/writing-on-github/working-with-advanced-formatting/creating-diagrams)
