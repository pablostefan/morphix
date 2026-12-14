# Impact Center (Inventário, PRs e Cortes de RC)

**Estado:** IC0, IC1, IC2, IC3 e IC4 implementadas (`feat/impact-center`, PR #34):
- **IC0** — implementado: fundação de contratos, `ImpactStore` (`static`/`api`), `ci_config`, `ci_errors`, `ci_targets`, `ci_command` e `morphix doctor`.
- **IC1 + IC2** — implementado: Morphix Studio com Versões, Alterações, Grafo e exportação MD/JSON/CSV. A [revisão de navegação](impacto-releases.md) substitui as propostas de Visão geral e Configurações deste plano.
- **IC3 + IC4** — implementado: cortes/RCs no CI (`morphix ci cut`, auto-registro em push/tag por `ref_patterns`, `previousRC -> currentRC` por padrão, `StaticImpactStore`/`ApiImpactStore.writeCut` com pruning `maxCuts`) e comparador de RCs no Studio (`ImpactCutsView` com PRs incluídas, componentes, tokens/globais, impactados, fallback client-side para pares arbitrários e exportação MD/JSON/CSV de cortes).
- **Próximos passos planejados:** IC5 (MCP `packages/morphix_mcp`) e IC6 (Microsoft Teams Adaptive Card 1.4 para PR e RC).
**Depende de:** [shared-foundation.md](shared-foundation.md) (F0) e [impact-graph.md](impact-graph.md) (G1, G1.5 e G2).
**Alimenta / conecta com:** [impact-graph.md](impact-graph.md) (página `Graph` e futuro G3 de apps consumidores), `studio/` (Compare e Catalog) e `packages/morphix_mcp/`.

## Objetivo

Dar ao time de Design System, Engenharia, Produto e QA uma visão consolidada de **tudo o que está mudando no DS**, dentro do próprio **Morphix Studio**, funcionando tanto com armazenamento estático quanto com um backend/API dedicado do Morphix:

1. **Visão geral (Inventário):** retrato atualizado da branch padrão com contadores (componentes, tokens, páginas/telas e consumidores futuros), cobertura de documentação e preview, e atalho direto para explorar o impacto no grafo (`?view=graph`).
2. **Pull requests (abertas e histórico recente):** lista filtrável das PRs publicadas pelo pipeline com nível de risco determinístico, contagem de alterados e impactados, status visual/a11y/fuzz e detalhe completo por PR (componentes alterados, cadeia de dependentes por profundidade, arquivos sem componente e links para o Compare/GitHub). PRs mergeadas/fechadas permanecem consultáveis por 90 dias (ou retenção configurada) mesmo após a poda da prévia pesada do Flutter web.
3. **Cortes / RCs (Release Candidates):** registro de snapshots de qualquer ref Git de corte (tags como `v1.4.0-rc.1` ou branches como `release/*`, `rc/*`) e comparação entre duas RCs (`RC Base × RC Alvo`), consolidando PRs incluídas no intervalo, componentes adicionados/alterados/removidos, tokens/globais alterados e raio de explosão total do corte.
4. **Exportação de relatórios na UI:** geração e download/cópia direta pelo Studio em **Markdown** (pronto para Slack, Teams, PR de release ou Release Notes), **JSON** e **CSV** — tanto para uma PR individual, quanto para uma seleção/lista de PRs, quanto para o comparativo entre duas RCs.
5. **Acesso via MCP (`packages/morphix_mcp`):** expor inventário, PRs abertas/recentes, detalhe completo de cada PR e relatórios entre RCs como tools e resources somente leitura para agentes de IA (Codex, Claude, Antigravity) e via CLI (`morphix_mcp report --pr ...` / `--cut ...`).
6. **Automação no Microsoft Teams (PRs e RCs):** disparar automaticamente Adaptive Cards resumidos no canal do Teams tanto **para cada PR** (aberta/atualizada, com risco, componentes alterados, dependentes, diff visual e links) quanto **sempre que uma nova RC/corte for criada** (com PRs incluídas, componentes/tokens alterados, blast radius e link direto para o corte no Impact Center).
7. **Configurações (`section=settings`):** painel centralizado mostrando o que está ativo na CI (em modo leitura + **gerador visual de `morphix.yaml`** + snippet pronto de configuração do MCP + preview do card do Teams no modo `static`; editável ao vivo com segredos no servidor quando `storage: api` estiver ligado).

## Decisões já tomadas (Pablo, 13/12/2026)

- **Onde vive e como entra na navegação:** integrado ao **Morphix Studio**, evoluindo a própria aba **Impact** já existente no `TopBar` (`Catalog | Review | Impact`) para abrigar as 5 subseções do Impact Center (`Visão geral`, `Grafo`, `Pull requests`, `RCs e Cortes`, `Configurações`) — evitando duplicar "Impact" e "Impact Center" no topo e preservando 100% de compatibilidade com URLs `?view=graph` já publicadas.
- **Identidade visual fiel ao Studio:** segue rigorosamente os tokens de `studio/src/styles/tokens.css`, `studio.css` e `graph.css` (`Hanken Grotesk` + `IBM Plex Mono`, superfícies obsidian `#0A0C10`/`#0E1117`/`#141821` no dark e `#F4F2EC`/`#FFFFFF` no light, acento **Morphix Orange** `#FF5A1F`/`#C93A08`, `lucide-react` 1.5px, suporte total a dark/light e PT-BR/EN via `useT()`).
- **Ordem de armazenamento (`static` primeiro, backend pronto):** começamos em **`storage: static`** (`_morphix/impact/`) atrás da interface `ImpactStore` (`schemaVersion: 1`), sem bloquear a evolução futura para **`storage: api`** (backend isolado fora de `packages/morphix`, quando entrarem aprovação compartilhada de Produto/Design, configurações editáveis ao vivo ou multi-repo G3).
- **Como as RCs funcionam:** qualquer ref Git (tags ou branches de RC, ex.: `v1.2.0-rc.1`, `release/*`) + snapshots salvos pelo CI. **Na hora da criação de uma nova RC, o padrão é comparar automaticamente da RC anterior até a atual (`previousRC → currentRC`)**, mantendo no Studio a opção livre de comparar quaisquer duas RCs salvas.
- **Relatórios:** exportação direta na UI do Impact Center em **Markdown**, **JSON** e **CSV**.
- **MCP:** `packages/morphix_mcp` puxa inventário, lista de PRs, **informações completas de cada PR** e comparativos entre RCs (tanto via artefatos estáticos quanto via backend/API).
- **Teams:** enviar mensagens automáticas no Microsoft Teams **para cada PR** e **sempre que uma nova RC for criada** (via webhook de Workflow/Adaptive Card, com URL sempre em variável de ambiente/secret).
- **Contratos aditivos:** `schemaVersion` continua `1`; nada quebra Studios já publicados nem altera o gate da PR.

## Perguntas em aberto (para validar antes da IC0)

| # | Pergunta | Padrão recomendado enquanto não houver resposta |
| --- | --- | --- |
| 1 | Como classificar **Documentação: Identificada** no inventário da Visão geral? | `component.description` não vazio ou arquivo `*.md` associado; configurável depois. |
| 2 | Além do risco por contagem de dependentes e mudança global, o diff visual alto ou achado de `a11y`/`fuzz` deve elevar o risco da PR para `Alto`? | Sim: risco determinístico combina impacto estrutural + mudança global + remoção de componente + sinal visual/a11y/fuzz, sempre exibindo os motivos (`reasons`). |
| 3 | No Microsoft Teams para PRs, você quer enviar mensagem para **toda PR aberta/atualizada** ou filtrar por evento/risco (ex.: só quando muda componente ou só na abertura + risco alto)? | Padrão configurável `on_pr: always` (ou `changed_only` / `high_risk` / `never`), com deduplicação por SHA para não spammar se o mesmo commit rodar duas vezes. |

## O que o Morphix já tem vs. o que falta

| Capacidade | Já existe hoje | O que o Impact Center adiciona |
| --- | --- | --- |
| Grafo estrutural (widgets, tokens, tema, dependentes, cadeia) | `packages/morphix_graph` → `morphix-graph/graph.json` e `impact.json` | Reaproveita integralmente para o inventário, detalhe de PR e diff entre RCs. |
| Cruzamento estrutural × visual + a11y + fuzz + explain | `morphix-review.json` por PR | Resume no card/linha da PR, nas mensagens do Teams e nos relatórios exportados. |
| Explorador visual de grafo | `studio/src/components/GraphView.tsx` (`?view=graph`) | Botão `Explorar impacto →` na Visão geral e no detalhe da PR abre o `GraphView` já focado no componente. |
| Índice de branches publicadas | `morphix-branches.json` (`ci_targets.dart`), mas PRs fechadas somem no `prune` | Persistência desacoplada (`_morphix/impact/` estático ou API backend) mantendo histórico de PRs por 90 dias (ou mais no backend) mesmo após o `prune` do preview. |
| Metadados de PR (autor, título, estado merged) | `CiContext` tem `prNumber`, `prUrl`, `branch`, `baseBranch`, `sha` | Campos opcionais `prTitle`, `prAuthor`, `prMerged`, `refType` em `CiContext`. |
| Cortes / RCs | Não existe | Snapshots de corte + comando `morphix ci cut --from <ref> --to <ref>` e comparativo entre RCs. |
| Exportação de relatórios na UI | Só `morphix_mcp report --pr <n>` no CLI | Motor cliente `studio/src/lib/impactExport.ts` gerando Markdown, JSON e CSV direto no navegador. |
| Notificações no Teams (PRs e RCs) | Não existe | Adaptive Cards 1.4 para cada PR e para cada nova RC (`ci_notify_teams.dart` ou disparado pelo backend). |

## Arquitetura desacoplada (estático ou backend/API)

O Impact Center define um contrato único de dados (`schemaVersion: 1`) atrás de uma camada fina de armazenamento (`ImpactStore`), suportando dois modos sem alterar a UI do Studio nem as tools do MCP:

1. **Modo `static` (padrão inicial):** grava os JSONs leves sob `_morphix/impact/` no mesmo destino dos previews (`gh-pages`, `bucket` ou `artifact`). Cada retrato ocupa **5 KB a 40 KB** por PR e **20 KB a 150 KB** por corte de RC, enquanto `prune` continua removendo as pastas pesadas de Flutter web das PRs fechadas.
2. **Modo `api` (backend dedicado do Morphix):** serviço HTTP isolado fora de `packages/morphix` (ex.: `services/impact-api/` com banco relacional/SQLite/Postgres), recebendo ingestão autenticada da CI (`POST /v1/inventory`, `POST /v1/prs/:number`, `POST /v1/cuts`) e expondo exatamente os mesmos payloads `schemaVersion: 1` via `GET` para o Studio e o MCP. Resolve concorrência de escrita, elimina o teto de 1 GB do `gh-pages`, permite histórico ilimitado, consultas filtradas no servidor, webhooks/mensagens centralizadas no Teams e abre base direta para multi-repo (G3) e aprovação visual compartilhada ([product-design-review.md](product-design-review.md)).

Layout dos arquivos no modo `static` (espelhado pelas rotas `GET /v1/impact/...` no modo `api`):

```text
<raiz publicada (gh-pages / bucket / artifact)>/
├── index.html, assets/                       # Morphix Studio (agora com ?view=impact)
├── morphix-branches.json                     # existe (branches com preview ativo)
├── _morphix/
│   ├── canvaskit/<rev>/                      # existe (runtime compartilhado)
│   └── impact/                               # NOVO: dados leves do Impact Center (modo static)
│       ├── index.json                        # índice único (inventário + lista de PRs + lista de cortes)
│       ├── inventory.json                    # tabela completa da Visão geral (componentes, tokens, páginas)
│       ├── prs/
│       │   └── <prNumber>.json               # detalhe completo da PR (mantido por retention_days)
│       └── cuts/
│           ├── <cutSlug>.json                # snapshot leve de uma RC (manifest + resumo do grafo)
│           └── diffs/
│               └── <fromSlug>__<toSlug>.json # diff pré-calculado entre duas RCs (com PRs do git log)
├── main/                                     # preview da branch padrão
└── feat-x/                                   # preview de PR aberta (removido no prune ao fechar)
```

```mermaid
flowchart LR
  subgraph CI["morphix ci (packages/morphix)"]
    P1[Push na main] --> INV[Publica inventário]
    P2[PR aberta/atualizada] --> PRW[Publica impacto da PR]
    P3[PR fechada/mergeada<br/>ou prune] --> PRM[Remove preview Flutter<br/>Atualiza estado da PR]
    P4[Push de tag/branch RC<br/>ou morphix ci cut] --> CUT[Publica corte RC<br/>e diff A × B]
    PRW -.Adaptive Card PR.-> TEAMS[Microsoft Teams<br/>Workflow Webhook]
    CUT -.Adaptive Card RC.-> TEAMS
  end
  subgraph STORE["ImpactStore (static _morphix/impact/ OU backend API)"]
    IDX[index / inventory]
    PRF[prs/:number]
    CUTF[cuts/:id + diffs]
  end
  INV --> STORE
  PRW --> STORE
  PRM --> STORE
  CUT --> STORE
  subgraph STUDIO["Morphix Studio (?view=impact)"]
    V1[Visão geral]
    V2[Pull requests + Detalhe]
    V3[RCs e Cortes]
    EXP[Exportação<br/>MD · JSON · CSV]
  end
  STORE --> STUDIO
  STORE --> MCP[morphix_mcp<br/>Tools + Resources + CLI]
  V1 -.Explorar impacto.-> GRAPH[GraphView ?view=graph]
  V2 -.Abrir comparação.-> CMP[CompareStage ?view=compare]
  V2 --> EXP
  V3 --> EXP
```

## Contratos (todos aditivos, `schemaVersion: 1`)

### 1. `morphix.yaml`

Segue o subconjunto suportado por `ci_yaml.dart` (mapas aninhados e listas de escalares, **sem lista de mapas**). Segredos, tokens e URLs de webhook **nunca** entram no arquivo — apenas o nome da variável de ambiente:

```yaml
impact_center:
  enabled: false              # padrão false; desligado = comportamento idêntico ao atual
  storage: static             # static (_morphix/impact/) | api (backend HTTP do Impact Center)
  api_url: ''                 # usado quando storage: api (ex.: https://impact.empresa.com)
  api_token_env: MORPHIX_IMPACT_TOKEN   # nome da env var com token de ingestão/leitura da API
  retention_days: 90          # dias para manter PRs mergeadas/fechadas no modo static
  risk:
    medium_impacted: 5        # >= 5 dependentes internos → Médio
    high_impacted: 25         # >= 25 dependentes internos → Alto
  cuts:
    enabled: true             # registra cortes/RCs
    ref_patterns:             # padrões glob de tags ou branches tratados como RC/corte
      - 'v*-rc.*'
      - 'rc/*'
      - 'release/*'
    max_cuts: 30              # limite de snapshots de corte mantidos no modo static
  notifications:
    teams:
      enabled: false                      # padrão false
      webhook_env: MORPHIX_TEAMS_WEBHOOK  # nome da env var com URL do Workflow do Teams
      on_pr: always                       # always | changed_only | high_risk | never
      on_cut: true                        # dispara Adaptive Card ao criar/publicar nova RC
      max_items: 8                        # limite de PRs/componentes exibidos no card
```

Regras:
- Ausente ou `enabled: false`: nada é publicado no Impact Center e nenhum teste existente muda.
- Valores inválidos (ex.: `storage` fora de `static|api`, `storage: api` sem `api_url`, `on_pr` fora de `always|changed_only|high_risk|never`, `retention_days < 0`, `high_impacted < medium_impacted`, `max_cuts < 1`, `max_items < 1`) lançam `MorphixCiError.of(MorphixCiCode.configInvalid, ...)`.
- `dart run morphix doctor` valida o bloco e avisa se `impact_center.enabled: true` com `graph.enabled: false` (modo degradado sem dependentes/tokens), se `storage: api` sem `api_token_env` no ambiente, ou se `notifications.teams.enabled: true` sem `webhook_env` no ambiente.

### 2. Códigos de erro (`ci_errors.dart` e `docs/ci.md`)

Usa a subfaixa `MX-85x` (dentro da família de impacto/grafo `MX-8xx`, livre hoje):

| Código | Significado | Efeito no gate |
| --- | --- | --- |
| `MX-851` | Falha ao gerar ou publicar os dados do Impact Center (`_morphix/impact/`). | Nunca bloqueia; vira nota no comentário/resumo. |
| `MX-852` | Snapshot ou ref Git de corte/RC indisponível para comparação. | Nunca bloqueia em PR; em `morphix ci cut` explícito encerra com erro legível. |
| `MX-853` | Webhook do Teams ausente/inválido ou falha ao enviar notificação. | Nunca bloqueia a RC nem a PR; vira nota no resumo do job (URL do webhook é sempre redigida nos logs). |

### 3. Regra determinística de Risco (`low` | `medium` | `high`)

Calculada em função pura compartilhada (`evaluateImpactRisk` em `ci_impact_center.dart`, e replicada no Studio para diffs client-side entre RCs) para ser 100% explicável e testável:

- **`high` (Alto):** mudança em nó `global` (tema/marca), **ou** componente removido, **ou** `internalImpacted >= risk.high_impacted` (padrão 25), **ou** componente com `visual: unexpected` (pixel mudou sem aresta), **ou** achado bloqueante de `a11y`/`fuzz`.
- **`medium` (Médio):** `internalImpacted >= risk.medium_impacted` (padrão 5), **ou** `changedComponents >= 1`, **ou** `tokensChanged >= 1`, **ou** `visuallyChanged >= 1`.
- **`low` (Baixo):** apenas mudanças sem componente/token/impacto visual (ex.: docs, testes, refatoração interna sem mudança de hash/pixel).

Cada cálculo retorna `{ level: 'low' | 'medium' | 'high', reasons: string[] }` (ex.: `['global_change', 'impacted_threshold']`) para que a UI e os relatórios expliquem **por que** o risco foi classificado assim.

### 4. `_morphix/impact/index.json`

Carregado uma única vez ao abrir `?view=impact`:

```json
{
  "schemaVersion": 1,
  "generatedAt": "2026-12-13T19:35:00Z",
  "title": "Design System",
  "defaultBranch": "main",
  "retentionDays": 90,
  "inventory": {
    "sha": "e85cb84",
    "builtAt": "2026-12-13T18:00:00Z",
    "components": 296,
    "tokens": 288,
    "pages": 12,
    "consumers": 0
  },
  "prs": [
    {
      "number": "35978",
      "title": "feat: cme lab search",
      "branch": "squad-mobile-rv/beta/cme-lab",
      "branchSlug": "squad-mobile-rv-beta-cme-lab",
      "baseBranch": "main",
      "author": "igor-figueiredo",
      "state": "open",
      "sha": "30e204c",
      "prUrl": "https://github.com/org/repo/pull/35978",
      "updatedAt": "2026-12-12T19:35:00Z",
      "closedAt": null,
      "previewAvailable": true,
      "risk": "medium",
      "changedCount": 1,
      "impactedCount": 17,
      "pagesImpacted": 0,
      "visuallyChanged": 1,
      "globalChange": false
    }
  ],
  "cuts": [
    {
      "id": "v1-4-0-rc-2",
      "label": "v1.4.0-rc.2",
      "ref": "v1.4.0-rc.2",
      "refKind": "tag",
      "sha": "a1b2c3d",
      "createdAt": "2026-12-13T12:00:00Z",
      "previousCutId": "v1-4-0-rc-1",
      "diffFile": "diffs/v1-4-0-rc-1__v1-4-0-rc-2.json",
      "summary": {
        "prsCount": 14,
        "risk": "high",
        "componentsAdded": 2,
        "componentsModified": 9,
        "componentsRemoved": 0,
        "tokensChanged": 3,
        "impactedCount": 42
      }
    }
  ]
}
```

### 5. `_morphix/impact/inventory.json`

Alimenta a aba **Visão geral**:

```json
{
  "schemaVersion": 1,
  "generatedAt": "2026-12-13T18:00:00Z",
  "branch": "main",
  "sha": "e85cb84",
  "counts": {
    "components": 296,
    "tokens": 288,
    "pages": 12,
    "consumers": 0
  },
  "items": [
    {
      "id": "action_button",
      "title": "ActionButton",
      "package": "example_ds",
      "kind": "component",
      "category": "Actions",
      "documented": true,
      "hasPreview": true,
      "storyCount": 6,
      "dependentsCount": 14,
      "graphNodeId": "package:example_ds/src/widgets/action_button.dart#ActionButton"
    }
  ],
  "tokens": [
    {
      "id": "package:example_ds/src/tokens/spacing.dart#DsSpacing",
      "name": "DsSpacing",
      "package": "example_ds",
      "file": "lib/src/tokens/spacing.dart",
      "dependentsCount": 38
    }
  ]
}
```

### 6. `_morphix/impact/prs/<prNumber>.json`

Alimenta o **Detalhe do PR** e a **exportação de relatório de PR**:

```json
{
  "schemaVersion": 1,
  "number": "35978",
  "title": "feat: cme lab search",
  "branch": "squad-mobile-rv/beta/cme-lab",
  "branchSlug": "squad-mobile-rv-beta-cme-lab",
  "baseBranch": "main",
  "author": "igor-figueiredo",
  "state": "open",
  "sha": "30e204c",
  "baseSha": "e85cb84",
  "prUrl": "https://github.com/org/repo/pull/35978",
  "updatedAt": "2026-12-12T19:35:00Z",
  "closedAt": null,
  "previewAvailable": true,
  "risk": {
    "level": "medium",
    "reasons": ["changed_components", "impacted_threshold"]
  },
  "summary": {
    "changedComponents": 1,
    "internalImpacted": 17,
    "pagesImpacted": 2,
    "tokensChanged": 0,
    "nonComponentFiles": 9,
    "visuallyChanged": 1,
    "a11yFindings": 0,
    "fuzzFindings": 0,
    "globalChange": false
  },
  "changedComponents": [
    {
      "id": "search_template",
      "title": "SearchTemplate",
      "kind": "page",
      "category": "Templates",
      "change": "modified",
      "impactedCount": 17,
      "visualStatus": "changed",
      "maxVisualDiffPercent": 2.4,
      "explainHeadline": "Padding 12 → 16 em search_template.dart:88",
      "graphNodeId": "package:example_ds/src/templates/search_template.dart#SearchTemplate"
    }
  ],
  "impacted": [
    {
      "id": "home_search_card",
      "title": "HomeSearchCard",
      "kind": "widget",
      "depth": 1,
      "via": ["search_template"],
      "chain": ["HomeSearchCard", "SearchTemplate"],
      "visualStatus": "same",
      "uncertain": false
    }
  ],
  "globals": [],
  "nonComponentFiles": [
    "lib/src/utils/formatters.dart"
  ],
  "externalImpact": null
}
```

> Nota: `externalImpact` fica `null` até o G3 (apps consumidores) estar ativo; na UI, isso mostra uma nota discreta *"Impacto externo (apps/telas) não calculado neste PR"* — pronto para receber `{ apps, screens, squads, items[] }` sem mudar `schemaVersion`.

### 7. `_morphix/impact/cuts/<cutSlug>.json` e `diffs/<fromSlug>__<toSlug>.json`

Snapshot leve de uma RC (permite diff sob demanda no Studio entre quaisquer duas RCs):

```json
{
  "schemaVersion": 1,
  "id": "v1-4-0-rc-2",
  "label": "v1.4.0-rc.2",
  "ref": "v1.4.0-rc.2",
  "refKind": "tag",
  "sha": "a1b2c3d",
  "createdAt": "2026-12-13T12:00:00Z",
  "package": "example_ds",
  "components": [
    {
      "id": "ds_button",
      "title": "DsButton",
      "kind": "component",
      "category": "Actions",
      "documented": true,
      "storyCount": 6,
      "sourcePaths": ["lib/src/widgets/ds_button.dart"],
      "symbolHashes": { "DsButton": "9f2c8a11..." }
    }
  ],
  "tokens": [
    {
      "id": "package:example_ds/src/tokens/ds_spacing.dart#DsSpacing",
      "name": "DsSpacing",
      "file": "lib/src/tokens/ds_spacing.dart",
      "hash": "41ab002e..."
    }
  ],
  "edges": [
    { "from": "ds_card", "to": "ds_button", "kind": "uses" }
  ]
}
```

Diff pré-calculado entre duas RCs (`diffs/<fromSlug>__<toSlug>.json`):

```json
{
  "schemaVersion": 1,
  "generatedAt": "2026-12-13T12:05:00Z",
  "from": { "id": "v1-4-0-rc-1", "label": "v1.4.0-rc.1", "ref": "v1.4.0-rc.1", "sha": "998877a" },
  "to": { "id": "v1-4-0-rc-2", "label": "v1.4.0-rc.2", "ref": "v1.4.0-rc.2", "sha": "a1b2c3d" },
  "risk": { "level": "high", "reasons": ["impacted_threshold", "tokens_changed"] },
  "summary": {
    "commitsCount": 27,
    "prsCount": 14,
    "authorsCount": 6,
    "componentsAdded": 2,
    "componentsModified": 9,
    "componentsRemoved": 0,
    "tokensChanged": 3,
    "internalImpacted": 42,
    "pagesImpacted": 5,
    "globalChange": false
  },
  "prs": [
    {
      "number": "35978",
      "title": "feat: cme lab search",
      "author": "igor-figueiredo",
      "risk": "medium",
      "changedCount": 1,
      "impactedCount": 17,
      "prUrl": "https://github.com/org/repo/pull/35978"
    }
  ],
  "components": [
    {
      "id": "ds_button",
      "title": "DsButton",
      "kind": "component",
      "change": "modified",
      "impactedCount": 14,
      "prs": ["35922", "35997"]
    }
  ],
  "tokens": [
    {
      "name": "DsSpacing",
      "change": "modified",
      "impactedCount": 38
    }
  ],
  "impacted": [
    {
      "id": "ds_card",
      "title": "DsCard",
      "kind": "widget",
      "depth": 1,
      "via": ["ds_button"],
      "chain": ["DsCard", "DsButton"]
    }
  ],
  "globals": [],
  "nonComponentFilesCount": 19
}
```

### 8. Interface da CLI para cortes / RCs

```text
dart run morphix ci cut [--config morphix.yaml]
                        [--to <ref>]       # padrão: ref atual (HEAD / tag / branch)
                        [--from <ref>]     # padrão: último corte salvo no índice
                        [--label <nome>]   # padrão: nome da tag ou branch de --to
                        [--publish]        # publica em _morphix/impact/cuts/ (padrão true na CI)
                        [--out <arquivo>]  # grava o JSON do diff localmente (útil fora da CI)
```

Como o `ci cut` monta o histórico entre duas refs:
1. Analisa `manifest` + `morphix_graph` de `--to` (atual) e de `--from` (lendo snapshot salvo no `ImpactStore` — estático ou backend API — ou reconstruindo em worktree temporária do Git, mesmo mecanismo de `base_build: local` em `ci_build.dart`).
2. Roda `git log --merges` / `git log --format=... <fromSha>..<toSha>` para coletar commits, autores e números de PR (`#123` / `Merge pull request #123` / `Merged PR 123:` no Azure / `See merge request ...!123` no GitLab).
3. Enriquece cada PR encontrada com os dados já persistidos no `ImpactStore` (`prs/<n>`) quando disponíveis (risco, diff visual, título, URL).
4. Consolida componentes adicionados/alterados/removidos, tokens alterados e raio de explosão unificado.

### 9. Especificação Visual e de UX no Morphix Studio (fiel ao site atual)

Analisando o Morphix Studio publicado (`pablostefan.github.io/morphix-ds-playground`) e os tokens reais em `studio/src/styles/tokens.css`, `studio.css` e `graph.css`, o Impact Center **não** inventa um tema novo: ele herda 100% da linguagem visual **obsidian + Morphix Orange (`#FF5A1F`)** no dark e **warm stone (`#F4F2EC`) + `#C93A08`** no light.

#### 9.1. Navegação unificada no `TopBar` (sem poluir o cabeçalho)

Hoje o `TopBar` (`52px`) já possui exatamente 3 abas: **`Catalog` | `Review` | `Impact`** (onde `Impact` abre `?view=graph`).
Para não duplicar "Impact" e "Impact Center" no topo:
- A própria aba **`Impact`** do `TopBar` passa a ser a entrada do **Impact Center** (`?view=impact`), mantendo `?view=graph` como alias 100% compatível para `?view=impact&section=graph` (nenhum link antigo quebra).
- Dentro de `Impact`, a barra lateral esquerda (mesmo slot de `--sidebar-width` recolhível pelo botão `<PanelLeft />` do `TopBar`, com `212px` de largura) troca a lista de componentes por uma **navegação vertical de 5 subseções** com contadores em `IBM Plex Mono` e rodapé de contexto (`branch · shortSha · Somente leitura / API`):

```text
┌──────────────────────────────────────────────────────────────────────────────┐
│ [◧] [M Morphix] │ Catalog   Review  [ Impact ]  │ • main   [Share][↻][📖][?][☀][PT] │
├──────────────────┬───────────────────────────────────────────────────────────┤
│ IMPACT CENTER    │  Visão geral              [Abrir grafo →] [Exportar ▾]    │
│                  │  Inventário do retrato publicado · main · e85cb84         │
│ ▸ ⊞ Visão geral  │  ┌───────────┐ ┌───────────┐ ┌───────────┐ ┌───────────┐  │
│   ⑂ Grafo        │  │COMPONENTES│ │TOKENS     │ │PÁGINAS    │ │CONSUMIDOR.│  │
│   ⎇ Pull reqs 12 │  │ 296       │ │ 288       │ │ 12        │ │ 0         │  │
│   ⇄ RCs/Cortes 4 │  │ 74% doc   │ │ 38 usados │ │ 10 c/ prev│ │ via G3    │  │
│   ⚙ Config       │  └───────────┘ └───────────┘ └───────────┘ └───────────┘  │
│                  │                                                           │
│                  │  [🔍 Buscar... /]  [Todos][Comp.][Pág.][Sem doc][Sem prev]│
│                  │  COMPONENTE      TIPO     DOC        PREVIEW    DEP. AÇÃO │
│                  │  DsButton        Widget   ● Identif. ● Dispo.    14  →    │
│ ──────────────── │  DsBanner        Widget   ○ Não id.  ● Dispo.     5  →    │
│ main · e85cb84   │  OrderHistory    Página   ● Identif. ○ Sem prev   0  →    │
│ Somente leitura  │                                                           │
└──────────────────┴───────────────────────────────────────────────────────────┘
```

> Na subseção **Grafo** (`section=graph`), o `GraphView` atual continua ocupando 100% da área à direita (full-bleed com dot-grid `--bg-stage-well` e seu painel direito `.graph-side` de `300px`), preservando exatamente o visual atual do site.

#### 9.2. Tokens de cor, superfícies e tipografia (100% `tokens.css`)

Nenhum valor hexadecimal solto entra em `studio/src/styles/impact.css`; tudo referencia as CSS custom properties existentes para funcionar automaticamente nos temas **dark** e **light**:

| Papel visual | Token CSS | Dark | Light | Uso no Impact Center |
| --- | --- | --- | --- | --- |
| Fundo do palco/conteúdo | `--bg-app` / `--bg-stage-well` | `#0A0C10` / `#07090C` | `#F4F2EC` / `#EAE7DF` | Fundo principal das telas de tabela e fundo do grafo |
| Painéis e navegação lateral | `--bg-surface` | `#0E1117` | `#FFFFFF` | Sidebar de subseções, cabeçalhos fixos de tabela, cards secundários |
| Cards de KPI, inputs, linhas ativas | `--bg-elevated` | `#141821` | `#ECE9E1` | KPI cards, `.search-input`, selects, `.action-btn`, menu de exportação |
| Hover de linhas e botões | `--bg-hover` | `#1B2029` | `#E3DFD5` | Hover nas linhas de tabela de inventário, PRs e cortes |
| Bordas | `--border-subtle` / `--border-strong` | `rgba(236,235,230,0.08)` / `#2A2F38` | `rgba(9,9,11,0.08)` / `rgba(9,9,11,0.14)` | Hairlines `1px` em tabelas, cards e botões |
| Textos | `--text-primary` / `--text-secondary` / `--text-muted` | `#ECEBE6` / `#B4BAC4` / `#8A93A1` | `#0A0C10` / `#52525B` / `#6B6B74` | Hierarquia de títulos, valores e rótulos |
| Acento ativo (Morphix Orange) | `--accent-primary` + `--accent-primary-soft` | `#FF5A1F` (`14%` tint) | `#C93A08` (`10%` tint) | Subseção ativa na sidebar, chips ativos (`aria-pressed`), botão primário, borda esquerda `2px` da linha selecionada no detalhe da PR |
| Risco Baixo / Doc ok / Preview ok / Mergeado | `--accent-success` + `--accent-success-soft` | `#4ADE80` | `#15803D` | Pills verdes com ponto indicador (`6px`) |
| Risco Médio / Dependente / Diff visual | `--accent-warning` ou `--accent-diff` + `-soft` | `#F59E0B` / `#F5B83D` | `#A35A00` / `#9A5B00` | Pills âmbar de risco médio, diff `%`, badges `via ...` |
| Risco Alto / Removido / Sem aresta | `--accent-danger` + `--accent-danger-soft` | `#EF4444` | `#B91C1C` | Pills vermelhas de risco alto, remoção e `unexpected` |
| Aberto / Base / Token / Global | `--accent-base` + `--accent-base-soft` | `#8FB4D9` | `#3F6F9F` | Pills azuis de PR aberta, seletor `RC Base`, swatch de token e mudança global |
| Ausente / Sem doc / Sem preview / Fechado | `--text-muted` + `1px dashed var(--border-strong)` | `#8A93A1` | `#6B6B74` | Mesmo padrão `.tone-muted` de `ImpactPanel.tsx` |

**Tipografia e densidade (igual ao restante do Studio):**
- UI e títulos: `Hanken Grotesk` (`--font-sans`), corpo `13px`, cabeçalho de página `18px` (`font-weight: 600`), subtítulos `12.5px` `--text-muted`.
- Cabeçalhos de tabela e labels de KPI: `11px`, uppercase, `letter-spacing: 0.05em`, `--text-muted` (mesmo padrão de `.category-label`).
- Números, `#PR`, SHAs, percentuais, profundidades e preview YAML: `IBM Plex Mono` (`--font-mono`, `font-variant-numeric: tabular-nums`).
- Valores de KPI: `24px` `--font-mono` `font-weight: 600` (mesma escala de `.changes-stat-value`).
- Controles compactos (`30px` de altura, `--radius-md: 7px`), badges em `--radius-pill` (`999px`), cards em `10px`, ícones `lucide-react` (`14–16px`, stroke `1.5px`), `:focus-visible { outline: 2px solid var(--accent-primary); outline-offset: 1px; }`.

#### 9.3. Anatomia das 5 subseções

| Subseção (`section=`) | Estrutura visual e componentes reutilizados | Ações-chave |
| --- | --- | --- |
| `overview` (padrão) | Header com título + metadado `main · sha` + botões `.action-btn` (`Abrir grafo →`, `Exportar ▾`). Grid responsivo de 4 KPI cards (`Componentes`, `Tokens`, `Páginas / Telas`, `Consumidores`) com micro-subtítulo (ex.: `% documentados`, `sem preview`). Barra de busca `.search-box` (atalho `/`) + chips `.graph-chip` (`Todos`, `Componentes`, `Páginas`, `Sem doc`, `Sem preview`) + `<select>` de categoria/pacote + contador mono `X de Y`. Tabela densa (`40px` por linha) com pills semânticos de `Documentação`, `Preview` e contagem mono de `Dependentes`. | `Explorar impacto →` abre `section=graph&focus=<nodeId>`; exportar inventário (CSV/JSON). |
| `graph` | Renderiza o `GraphView.tsx` atual sem alterações visuais (full-bleed dot-grid + toolbar de 2 linhas + `.graph-side` de `300px`), aceitando `&focus=<nodeId>` vindo de qualquer tabela do Impact Center. | Focar nó, raio de explosão, overlay de PR, abrir no Review/Catalog. |
| `prs` | Header (`Pull requests` + subtítulo `N PRs · mergeadas ficam 90 dias` + `Exportar lista ▾`). Barra de filtros com busca + chips de estado (`Abertas`, `Mergeadas`, `Fechadas`, `Todas`) + chips de risco (`Alto`, `Médio`, `Baixo`) + `.text-btn` `Limpar filtros`. Tabela clicável: `PR` (mono), `Branch & Título`, `Autor`, `Risco` (pill colorido), `Alterados` (mono), `Impactados` (mono), `Visual` (pill `%` âmbar igual `.diff-pct-pill`), `Atualizado`. | Clicar na linha abre `section=prs&pr=<n>`; exportar relatório das PRs filtradas (MD/JSON/CSV). |
| `prs&pr=<n>` | Breadcrumb `← Pull requests / PR #N` + barra de ações no topo direito (`Comparar no Studio` `.action-btn.primary` quando `previewAvailable`, `Abrir no GitHub`, `Exportar ▾`). Linha de contexto em mono (`branch → base · sha · autor · há X`) + pill de risco + chips dos motivos (`reasons`). Grid de 4 KPI cards (`Alterados`, `Impactados internos`, `Páginas atingidas`, `Diff visual`). Tabela `Componentes alterados` onde clicar seleciona a linha (borda esquerda `2px solid var(--accent-primary)` + `--accent-primary-soft`, mantendo alto contraste em dark e light — sem preenchimento amarelo sólido) e filtra os dependentes abaixo; acordeão discreto `Arquivos sem componente (N)`. Tabela `Impactados por <Componente>` com busca, chips de tipo e profundidade (`1 \| 2 \| 3 \| Todos`), coluna `Cadeia` em mono (`Card → Button → Spacing`) e pill visual (`Mudou pixel` / `Sem mudança` / `Não comparado`). Nota discreta no rodapé para impacto externo (G3). | `Explorar →` no grafo, `Comparar no Studio`, `Abrir no GitHub`, exportar relatório da PR (MD/JSON/CSV). |
| `cuts` (e `&from=A&to=B`) | Header com seletor pareado usando exatamente o visual `.ref-pill.base` (ponto azul `--accent-base`) `→` `.ref-pill.head` (ponto laranja `--accent-primary`) para escolher `RC Base × RC Alvo` + botão `.action-btn.primary` `Copiar Markdown` + `Exportar ▾`. Strip de risco + 5 KPI cards (`PRs`, `Componentes +/~/-`, `Tokens`, `Impactados`, `Autores`). Sub-abas com indicador inferior `2px` `--accent-primary` (mesmo padrão da `CompareToolbar` / `Inspector`): `PRs incluídas`, `Componentes`, `Tokens & Globais`, `Impactados`, mais painel lateral/lista de RCs recentes clicáveis. | Comparar qualquer par de RCs salvas, copiar Markdown pronto para Release Notes/Teams, baixar `.md`/`.json`/`.csv`. |
| `settings` | Header (`Configurações` + badge `Somente leitura · modo estático` ou `API conectada` + botão `.action-btn.primary` `Copiar morphix.yaml`). Grid em 2 colunas de cards `--bg-surface`: (1) **Impact Center & Risco** (retenção, limiares Médio/Alto); (2) **Cortes / RCs** (padrões `ref_patterns` como chips, `max_cuts`); (3) **Microsoft Teams** (`enabled`, `on_pr`, `on_cut`, `max_items`, `webhook_env` com aviso de segurança *"nunca cole a URL aqui"* + prévia visual compacta do Adaptive Card); (4) **Eixos ativos & MCP** (status de `graph`, `diff`, `a11y`, `fuzz`, `ai` + bloco copiável do comando `morphix_mcp`). Abaixo, bloco recolhível **Preview de `morphix.yaml`** em `--font-mono` atualizado em tempo real conforme os ajustes. | Ajustar visualmente e copiar `morphix.yaml`, copiar snippet de registro do MCP, alternar idioma/tema. *(No modo `storage: api` futuro, os botões de salvar e "Testar webhook" ficam habilitados.)* |

#### 9.4. Responsividade, estados vazios e acessibilidade

- **Desktop largo (`>1180px`):** sidebar `212px` fixa + conteúdo central até `1360px` (`padding: 20px 24px`); `Grafo` ocupa 100%.
- **Médio (`841px–1180px`):** grid de 4 KPIs vira 2×2; `Configurações` vai para 1 coluna; tabelas ganham scroll horizontal suave com primeira coluna fixa.
- **Estreito (`<=840px`):** sidebar do Impact Center vira gaveta sobreposta (`z-index: 40` + backdrop `z-index: 39`, idêntico à `.sidebar` atual do Studio), acionada pelo botão `<PanelLeft />` do `TopBar`.
- **Estados vazios e carregamento:** skeleton shimmer usando `--skeleton-from` / `--skeleton-mid`; quando `_morphix/impact/index.json` retornar 404 (preview antigo ou `impact_center.enabled: false`), exibe card `.graph-empty` limpo com link direto para `section=settings` (para copiar o trecho `impact_center:` do `morphix.yaml`) — mantendo a subseção `Grafo` 100% funcional mesmo sem Impact Center!
- **Menu de exportação (`ExportReportMenu.tsx`):** reutiliza `.popover-menu` (`10px` radius, `--shadow-lg`, `z-index: 60`) com feedback no `.toast` existente do `App.tsx` (*"Relatório Markdown copiado"*).

### 10. Formatos de exportação (`studio/src/lib/impactExport.ts`)

- **Markdown (`.md` + copiar para área de transferência):** cabeçalho com título, período/refs, selo de risco e motivos, tabela resumo de métricas, tabela de PRs (com links), tabela de componentes alterados/novos/removidos, tokens alterados e lista/tabela de dependentes com cadeia de impacto. Pensado para colar direto em Slack, Teams, GitHub Release ou Confluence.
- **JSON (`.json`):** exportação limpa e estruturada do objeto `schemaVersion: 1` exibido na tela (útil para automações, scripts ou auditoria).
- **CSV (`.csv`):** UTF-8 com BOM (`\uFEFF`), escape RFC 4180, colunas planas (PRs, componentes alterados ou dependentes) para abrir direto no Excel / Google Sheets.

### 11. Integração com o MCP (`packages/morphix_mcp`)

O `packages/morphix_mcp` lê os dados do Impact Center tanto do **backend/API** (`impact_center.api_url`, quando `storage: api`) quanto dos arquivos publicados em `previews.public_url` (`_morphix/impact/`, quando `storage: static`). Fica 100% isolado de `packages/morphix`:

| Tool MCP | Parâmetros | O que lê e devolve |
| --- | --- | --- |
| `morphix_impact_overview` | *(opcional)* `category`, `documented`, `hasPreview` | Lê `index` + `inventory`. Retorna totais (componentes, tokens, páginas, consumidores) e lista filtrável com cobertura de docs/preview e `dependentsCount`. |
| `morphix_list_prs` | *(opcional)* `state` (`open`\|`merged`\|`closed`\|`all`), `risk` (`low`\|`medium`\|`high`), `author`, `component`, `limit` | Lê `prs[]` do Impact Center. Permite perguntar *"quais PRs de risco alto estão abertas agora?"* ou *"quais PRs mexeram no DsButton?"*. |
| `morphix_pr_impact` | `pr` (número) | Puxa o pacote completo da PR (`prs/<pr>`): metadados, risco e motivos, componentes alterados, dependentes com profundidade/cadeia, arquivos sem componente, diff visual, a11y/fuzz e explicação. Funciona tanto para PRs abertas quanto para PRs já mergeadas no histórico. |
| `morphix_list_cuts` | *(opcional)* `limit` | Lê `cuts[]`. Lista todas as RCs/cortes publicados com ref, SHA, data, risco e resumo. |
| `morphix_cut_report` | *(opcional)* `to` (padrão: última RC), `from` (padrão: RC anterior à `to`) | Lê o diff `from..to` (ou calcula em memória a partir dos dois snapshots de corte). Retorna dados estruturados + relatório Markdown pronto. |

**Resource Templates MCP:**
- `morphix://impact/overview` — resumo do inventário do DS
- `morphix://impact/prs` — lista das PRs abertas e recentes
- `morphix://impact/prs/{number}` — relatório completo de uma PR específica
- `morphix://impact/cuts/{from}..{to}` — relatório Markdown do comparativo entre duas RCs

**CLI do `morphix_mcp`:**
- Mantém `morphix_mcp report --pr <n>` (enriquecido com os dados do Impact Center quando disponíveis) e adiciona `morphix_mcp report --cut <to> [--from <from>] [--json] [--out <arquivo>]`.

**Segurança no MCP:** títulos de PR, branches, autores e rótulos de corte passam por `sanitize.dart` e carregam o aviso de conteúdo não confiável já usado em `packages/morphix_mcp`, evitando prompt injection.

### 12. Automação no Microsoft Teams (para cada PR e para cada nova RC)

Usa o padrão atual do Microsoft Teams (**Power Automate Workflows webhook** com **Adaptive Card 1.4** — não o legado Office 365 Connector, já descontinuado pela Microsoft). Pode ser disparado direto pela CI (`ci_notify_teams.dart`) ou centralizado no backend do Impact Center quando `storage: api`.

#### A. Mensagem automática para cada PR (`on_pr: always | changed_only | high_risk | never`)
- Dispara no `_review` quando uma PR é aberta ou atualizada (com deduplicação pelo par `prNumber + sha` para não duplicar aviso se o mesmo commit rodar de novo).
- **Cabeçalho:** `PR #<n> · <título>` · `<autor>` · `<branch> → <base>` + selo de risco (`Alto` vermelho / `Médio` amarelo / `Baixo` verde).
- **FactSet:** `Alterados`, `Impactados internos`, `Páginas/Telas atingidas`, `Diff visual` (stories alteradas + % máx), `Arquivos sem componente`, `A11y / Fuzz` (quando ligados).
- **Motivos do risco:** 1 linha explicando por que a PR recebeu aquele nível.
- **Destaques (até `max_items`, padrão 8):** componentes alterados e principais dependentes impactados (+ `"+K outros"`).
- **Ações (`Action.OpenUrl`):**
  - `Ver no Impact Center` → `<studioUrl>/?view=impact&section=prs&pr=<n>`
  - `Comparar no Studio` → `<compareUrl>` (quando houver preview ativo)
  - `Abrir PR` → `<prUrl>`

#### B. Mensagem automática ao criar nova RC (`on_cut: true`)
- Dispara automaticamente quando `dart run morphix ci run` roda em uma tag/branch que bate com `impact_center.cuts.ref_patterns` (ex.: `v*-rc.*`, `rc/*`, `release/*`) ou em `dart run morphix ci cut`.
- **Cabeçalho:** `Nova RC: <to.label> (vs <from.label>)` + selo de risco (`Alto` / `Médio` / `Baixo`).
- **FactSet:** `PRs incluídas`, `Componentes` (`+novos · ~alterados · -removidos`), `Tokens alterados`, `Impactados internos`, `Páginas/Telas atingidas`.
- **Motivos do risco + Destaques (até `max_items`):** principais componentes alterados e PRs do corte (+ `"+K outros"`).
- **Ações (`Action.OpenUrl`):**
  - `Abrir corte no Impact Center` → `<studioUrl>/?view=impact&section=cuts&from=<from>&to=<to>`
  - `Ver diff no repositório` → `<repoUrl>/compare/<fromSha>...<toSha>`

**Segurança e resiliência das notificações:**
- URL do webhook **nunca** fica em `morphix.yaml` e **nunca** é impressa em stdout/stderr ou notas de erro (sempre redigida).
- Aceita somente `https://` (bloqueia `http://` e hosts locais/privados) com timeout de 15 s e 1 retry curto em `429`/`5xx`.
- Aceita `--notify-dry-run` (em `ci cut` e `ci run`) para inspecionar o JSON do Adaptive Card sem disparar HTTP.
- Falha no envio gera nota `MX-853` e **nunca** derruba a PR, a publicação da RC nem o gate.

### 13. Contrato HTTP do Backend do Impact Center (`storage: api`)

Quando o time optar por rodar um backend dedicado (ex.: `services/impact-api/`, isolado de `packages/morphix`), ele expõe uma API REST enxuta usando exatamente os mesmos payloads `schemaVersion: 1`:

| Endpoint | Uso |
| --- | --- |
| `PUT /v1/impact/inventory` | CI publica o inventário atualizado da branch padrão (autenticado via `Bearer <api_token_env>`). |
| `PUT /v1/impact/prs/:number` | CI publica/atualiza o retrato completo da PR (aberta, mergeada ou fechada) e, opcionalmente, dispara o card do Teams. |
| `PUT /v1/impact/cuts/:cutId` | CI publica snapshot de RC + diff pré-calculado e, opcionalmente, dispara o card do Teams. |
| `GET /v1/impact/index` | Studio e MCP leem o índice (com suporte a filtros por query string: `state`, `risk`, `author`, `component`, `limit`). |
| `GET /v1/impact/inventory` | Studio e MCP leem a tabela completa de inventário. |
| `GET /v1/impact/prs/:number` | Studio e MCP leem o detalhe completo da PR (com histórico persistido em banco). |
| `GET /v1/impact/cuts/:cutId` e `GET /v1/impact/cuts/diff?from=A&to=B` | Studio e MCP leem snapshots e comparativos entre quaisquer duas RCs. |

## Fases de implementação e divisão por modelo

Seguindo [execution.md](execution.md) (e a preferência do Pablo por delegar tarefas simples a modelos mais econômicos):

| Fase | Escopo | Entregáveis principais | Modelo sugerido |
| --- | --- | --- | --- |
| **IC0** — Contratos, `ImpactStore` e persistência de PRs no CI | Config `impact_center:` em `ci_config.dart`, `MX-851/852/853` em `ci_errors.dart`, `prTitle`/`prAuthor`/`prMerged`/`refType` em `ci_context.dart`, novo `ci_impact_center.dart` (risco, `inventory`, `prs/<n>`, `index`, abstração `ImpactStore` com adaptador `static` + cliente HTTP `api`), ligação isolada em `ci_command.dart` e `ci_targets.dart`, `doctor`. | JSONs gerados e testados no CLI (`packages/morphix/test/morphix_impact_center_test.dart`), sem afetar quem tem `impact_center.enabled: false`. | Núcleo/contratos: padrão (`inherit`) · Config/`MX-85x`/`doctor`/docs: subagente econômico (`flash`) |
| **IC1** — Studio: Shell Impact Center + Visão geral + PRs + Configurações | Evolução da aba `Impact` do `TopBar` (`?view=impact`, mantendo `?view=graph` como alias para `section=graph`), `studio/src/styles/impact.css` (100% tokens de `tokens.css`), `urlState.ts` (`section`, `pr`, `from`, `to`, `focus`), `impactLoader.ts`, `ImpactCenterView.tsx` (lazy-loaded) com `ImpactOverview.tsx`, `ImpactPrList.tsx`, `ImpactPrDetail.tsx`, `ImpactSettingsView.tsx` (leitura + gerador visual de `morphix.yaml` + snippet MCP) e integração com `GraphView` e `CompareStage`, `pt.ts`, modo demo standalone. | Navegação completa fiel ao padrão visual do Studio (dark e light, PT-BR e EN) + testes Vitest. | Arquitetura/loader/CSS/estado: padrão (`inherit`) · Subtabelas/i18n/fixtures: subagente padrão/econômico conforme escopo |
| **IC2** — Exportação de relatórios de PR na UI | `studio/src/lib/impactExport.ts` (Markdown, JSON, CSV + download/clipboard), componente reutilizável `ExportReportMenu.tsx` (`.popover-menu` + `.toast`) plugado na Visão geral, na lista de PRs e no detalhe da PR. | Botão "Exportar" gerando `.md`, `.json` e `.csv` válidos + testes de snapshot Vitest. | Implementação + testes Vitest: padrão (`inherit`) · Textos `pt.ts`: econômico (`flash`) |
| **IC3** — Cortes / RCs no CI (`morphix ci cut`) | Comando `dart run morphix ci cut`, detecção automática em push de tag/branch que bate com `impact_center.cuts.ref_patterns`, extração de PRs do `git log` (GitHub/Azure/GitLab), geração de `cuts/<slug>.json` e `cuts/diffs/<from>__<to>.json`, limite `max_cuts`, atualização de `action.yml` e `docs/ci.md`. | `morphix ci cut --from <refA> --to <refB>` funcionando local e na CI, com testes em repositório Git temporário. | Algoritmo de diff de corte e extração Git: padrão (`inherit`) · Docs `docs/ci.md`: econômico (`flash`) |
| **IC4** — Studio: RCs / Cortes + Comparador + Exportação | `ImpactCutsView.tsx` (seletores `.ref-pill.base`/`.ref-pill.head` + sub-abas com indicador `#FF5A1F`) + `lib/cutDiffClient.ts` (diff entre quaisquer dois snapshots de RC quando não há diff pré-calculado) + exportação Markdown/JSON/CSV de corte em `impactExport.ts`. | Comparação `RC Base × RC Alvo` interativa no Studio + exportação pronta para Release Notes/Teams + testes Vitest. | Diff client-side + view + exportação: padrão (`inherit`) · `pt.ts`: econômico (`flash`) |
| **IC5** — MCP para Impact Center (`packages/morphix_mcp`) | Novo `impact_service.dart` (suporta `api_url` e `previews.public_url`) + registro das 5 tools (`morphix_impact_overview`, `morphix_list_prs`, `morphix_pr_impact`, `morphix_list_cuts`, `morphix_cut_report`), 4 resource templates, `morphix_mcp report --cut` e `--pr` enriquecido, sanitização anti-prompt-injection e testes em `packages/morphix_mcp/test/`. | Agentes (Codex/Claude/Antigravity) consultando inventário, infos completas de cada PR e cortes de RC via MCP + CLI. | Serviço/diff/sanitização: padrão (`inherit`) · Fixtures/docs: econômico (`flash`) |
| **IC6** — Automação no Microsoft Teams (`ci_notify_teams.dart`) | Construtor de Adaptive Card 1.4 para **cada PR** (`on_pr`) e para **cada nova RC** (`on_cut`), deduplicação por SHA, cliente HTTP seguro (`https://`, redação de URL, timeout/retry), flag `--notify-dry-run`, ligação no `_review` e `ci cut`, exemplo de workflow em `docs/ci.md` e templates Azure/GitLab. | PRs e novas tags/branches de RC enviam Adaptive Card automaticamente no Teams; testes com servidor HTTP mock local + snapshots dos payloads. | Cliente HTTP/segurança/cards: padrão (`inherit`) · Docs/templates: econômico (`flash`) |
| **IC7** — Backend do Impact Center (`services/impact-api/`, quando ativado) | Serviço HTTP isolado implementando os endpoints `/v1/impact/*` com persistência em banco, configurações editáveis ao vivo, histórico sem teto de 1 GB, consultas filtradas, webhooks/disparo centralizado e preparação para aprovações externas ([product-design-review.md](product-design-review.md)) e multi-repo (G3). | `storage: api` funcionando ponta a ponta com CI, Studio e MCP. | Arquitetura/API/segurança: padrão (`inherit`) · CRUD/testes/docs: subagente padrão/econômico |
| **IC8** *(futuro, após G3)* | Preenchimento de `externalImpact` (apps consumidores, telas e squads) a partir de `consumers` / `usage.json` do G3. | Cards, Studio, MCP e Teams passam a incluir apps/telas/squads automaticamente sem mudar `schemaVersion`. | Conforme G3 |

## Arquivos a criar e alterar

### CLI / CI (`packages/morphix/`)
- `lib/src/ci/ci_config.dart` — `ImpactCenterConfig`, `ImpactRiskConfig`, `ImpactCutsConfig`, `TeamsNotificationConfig`
- `lib/src/ci/ci_errors.dart` — `MX-851`, `MX-852`, `MX-853`
- `lib/src/ci/ci_context.dart` — campos opcionais `prTitle`, `prAuthor`, `prMerged`, `refType`
- `lib/src/ci/ci_impact_center.dart` *(novo)* — modelos, `evaluateImpactRisk`, `ImpactStore` (`static` + cliente HTTP `api`), escrita/merge de `index`, `inventory`, `prs/<n>`, retenção por `retention_days`
- `lib/src/ci/ci_cuts.dart` *(novo, IC3)* — `morphix ci cut`, snapshot de corte, extração de PRs do `git log`, diff entre duas refs
- `lib/src/ci/ci_notify_teams.dart` *(novo, IC6)* — montagem dos Adaptive Cards 1.4 (para cada PR e para cada corte RC), deduplicação por SHA, validação HTTPS, redação de segredo e envio HTTP
- `lib/src/ci/ci_targets.dart` — publicar e preservar `_morphix/impact/` no `gh-pages`, `bucket` e `artifact` durante `publish` e `prune`
- `lib/src/ci/ci_command.dart` — ligar chamadas isoladas em `_push`, `_review`, `_closed`, `prune`, subcomando `cut` e disparo Teams
- `lib/src/doctor/morphix_doctor.dart` — validar `impact_center:`, `api_token_env` e `webhook_env`
- `test/morphix_impact_center_test.dart`, `test/morphix_cuts_test.dart`, `test/morphix_teams_notify_test.dart` *(novos)*

### MCP (`packages/morphix_mcp/`)
- `lib/src/impact_service.dart` *(novo, IC5)* — leitura de `api_url` ou `_morphix/impact/*.json`, filtros de PR, detalhe completo por PR, diff em memória entre dois snapshots de corte, renderização Markdown
- `lib/src/server.dart` — registro das 5 novas tools e 4 resource templates do Impact Center
- `lib/src/cli.dart` — suporte a `morphix_mcp report --cut <to> [--from <from>]` e enriquecimento do `--pr <n>`
- `test/impact_service_test.dart` *(novo, IC5)* — testes das tools, filtros, fallback client-side de corte e sanitização

### Studio (`studio/`)
- `src/types/morphix.ts` — `StudioView` com `'impact'` (mantendo `'graph'` como alias compatível), tipos do Impact Center (`ImpactIndex`, `ImpactInventory`, `ImpactPrDetail`, `ImpactCutSnapshot`, `ImpactCutDiff`)
- `src/styles/impact.css` *(novo)* — estilos do Impact Center usando exclusivamente os tokens de `tokens.css` (dark e light)
- `src/lib/urlState.ts` — parâmetros `section`, `pr`, `from`, `to`, `focus`
- `src/lib/impactLoader.ts` *(novo)* — leitura segura via `api_url` ou `_morphix/impact/*.json` + fallback demo
- `src/lib/impactExport.ts` *(novo)* — geradores Markdown, JSON e CSV + cópia/download
- `src/lib/cutDiffClient.ts` *(novo, IC4)* — diff estrutural no navegador entre dois snapshots de RC
- `src/components/TopBar.tsx` e `src/App.tsx` — evoluir aba **Impact** para o shell `ImpactCenterView` (lazy-loaded) preservando `?view=graph`
- `src/components/GraphView.tsx` — aceitar foco inicial via `?view=graph&focus=<nodeId>`
- `src/components/impact/` *(nova pasta)* — `ImpactCenterView.tsx`, `ImpactOverview.tsx`, `ImpactPrList.tsx`, `ImpactPrDetail.tsx`, `ImpactCutsView.tsx`, `ImpactSettingsView.tsx`, `ExportReportMenu.tsx`
- `src/lib/pt.ts` — todas as traduções PT-BR
- `src/lib/__tests__/impactExport.test.ts`, `impactLoader.test.ts`, `cutDiffClient.test.ts` *(novos)*

### Backend opcional (`services/impact-api/`, IC7)
- Serviço HTTP isolado (stack a confirmar com o Pablo antes da IC7) implementando `/v1/impact/*`, autenticação por token, persistência em banco e testes de contrato contra o `schemaVersion: 1`.

### Documentação e workflows
- `docs/plans/README.md` — linha do Impact Center na tabela de estado
- `docs/plans/shared-foundation.md` — ao iniciar a IC0, registrar o bloco `impact_center:` e a faixa `MX-85x`
- `docs/ci.md` — seção "Impact Center, Cortes de RC e Notificações no Teams" (incluindo exemplo de trigger de tags RC e secrets `MORPHIX_TEAMS_WEBHOOK` / `MORPHIX_IMPACT_TOKEN`)
- `action.yml` e `templates/` — repassar `MORPHIX_TEAMS_WEBHOOK` e `MORPHIX_IMPACT_TOKEN` (quando definidos) e documentar trigger de tags/branches RC

## Critérios de aceite por fase

- **IC0:** `flutter analyze && flutter test` em `packages/morphix`; testes cobrindo `fromYaml` (válido/inválido, `static` e `api`), risco (`low`/`medium`/`high` + motivos), escrita e merge de `index.json`, fechamento de PR preservando o JSON por `retention_days` enquanto remove a pasta do preview, e expiração após `retention_days`. Com `impact_center.enabled: false`, comportamento byte-a-byte idêntico ao atual.
- **IC1:** `npm test && npm run build` em `studio/`; abrir `?view=impact` em modo demo e contra `_morphix/impact/` (ou mock API) mostra Visão geral, Lista de PRs (com busca e filtros) e Detalhe da PR; `Explorar impacto →` abre `?view=graph` focado no componente; `Abrir comparação` abre `?view=compare` quando `previewAvailable: true`; sem erro em previews antigos (404 exibe estado vazio orientando ligar `impact_center.enabled: true`).
- **IC2:** exportar Markdown, JSON e CSV tanto da lista filtrada quanto de uma PR específica; testes de snapshot garantindo escape CSV, links válidos e ausência de `undefined`/HTML cru no Markdown.
- **IC3:** em um repo Git de teste com 2 tags (`v1.0.0-rc.1` e `v1.0.0-rc.2`) e 2 commits/PRs no meio, `morphix ci cut --from v1.0.0-rc.1 --to v1.0.0-rc.2` gera o diff listando exatamente as PRs, componentes alterados, tokens alterados e dependentes; `max_cuts` poda cortes excedentes sem quebrar o índice.
- **IC4:** no Studio, selecionar qualquer par `RC Base × RC Alvo` exibe o comparativo consolidado (usando o diff pré-calculado quando existir, ou calculando no cliente entre os dois snapshots) e exporta o relatório de corte em Markdown, JSON e CSV.
- **IC5:** `dart analyze && dart test` em `packages/morphix_mcp`; todas as 5 novas tools, 4 resources e `morphix_mcp report --pr` / `--cut` respondem com fixtures (estático e mock API) e com 404 gracioso; conteúdo de PR/branch sai sanitizado.
- **IC6:** `flutter test` para `morphix_teams_notify_test.dart`: payloads Adaptive Card 1.4 para **PR** e para **RC** validados por snapshot, modos `on_pr` (`always` / `changed_only` / `high_risk` / `never`), deduplicação por SHA, `--notify-dry-run` sem chamada de rede, rejeição de URL não-HTTPS, redação da URL do webhook em logs de erro, e erro de rede virando `MX-853` sem falhar o job.
- **IC7:** testes de integração do serviço `services/impact-api/` validando autenticação, upsert de inventário/PR/corte, filtros e compatibilidade total com `Studio` e `morphix_mcp`.

## Riscos e mitigações

| Risco | Efeito | Mitigação |
| --- | --- | --- |
| Concorrência de push no `gh-pages` quando várias PRs rodam ao mesmo tempo (modo `static`) | Uma PR sobrescreve a entrada de outra no `index.json` | No modo `static`, o `GhPagesTarget` lê o índice remoto atual e faz upsert só da PR da execução; em times com alto volume de PRs simultâneas, `storage: api` (backend) elimina o problema por completo. |
| Crescimento do `gh-pages` com histórico (modo `static`) | Aproximar do limite de 1 GB | Apenas JSONs leves ficam em `_morphix/impact/`; previews pesados continuam podados no `prune`; `retention_days` (90) e `max_cuts` (30) limitam o histórico no modo `static`; no modo `api` não há teto de 1 GB. |
| Spam no canal do Teams quando uma PR recebe muitos pushes seguidos | Fadiga de notificação no time | `on_pr` configurável (`always` \| `changed_only` \| `high_risk` \| `never`) e deduplicação por `prNumber + sha`. |
| Push de RC sem `graph.enabled: true` | Diff de corte sem dependentes | Funciona em modo degradado usando `morphix_manifest.json` + arquivos alterados pelo Git, com aviso claro na UI, no MCP e no card do Teams. |
| Vazamento da URL do webhook do Teams ou token da API em logs/YAML | Exposição de credenciais | Apenas os nomes das variáveis (`webhook_env`, `api_token_env`) vão no YAML; o cliente redige URLs/tokens em qualquer log/exceção e `doctor` avisa se alguém colar segredo direto no arquivo. |
| Mudança de formato de webhook do Teams (O365 Connectors aposentados) | Mensagem rejeitada pelo Teams | Usa exclusivamente o envelope **Adaptive Card 1.4** dos **Teams Workflows** (Power Automate). |
| Prompt injection via título de PR / nome de branch no MCP | Agente de IA manipulado por texto da PR | `impact_service.dart` aplica `sanitize.dart` e aviso de conteúdo não confiável antes de devolver texto ao cliente MCP. |
| Títulos/branches de PR com caracteres especiais no Markdown/CSV | Quebra de tabela ou injeção de fórmula em planilha | Escape dedicado para Markdown (`|`, quebras de linha, tags) e neutralização de células iniciadas com `=`, `+`, `-`, `@` no CSV. |
| Preview antigo sem `_morphix/impact/` | Studio ou MCP quebrar | `impactLoader.ts` e `impact_service.dart` tratam 404 de forma graciosa, exibindo orientação clara para ligar `impact_center.enabled: true`. |
