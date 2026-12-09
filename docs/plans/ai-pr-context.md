# Contexto de IA nas PRs

**Estado:** M1 (MCP somente leitura, `packages/morphix_mcp`) implementado, pendente de validação em PR; A1.5 (leitura do `explain.json` e `morphix_explain`) implementado no M1; A0 com núcleo implementado e revisado (explicação determinística); o aceite do A0 (cinco PRs de teste no `morphix-ds-playground`) ainda não foi feito; A0.5 (triagem "intencional ou regressão?") e A0.6 (checagem de tokens) com núcleo implementado (Opus, 08/12/2026), faltando ligação na CI, config, docs e cenários (briefings S-A, S-B, H); A1 (IA BYOK) implementado (Opus, 09/12/2026, com testes S1 e S2, `ci explain --dry-run` e cache por hash do S3), pendente de validação em PR e do aceite com chave real; A2 em diante planejado. Auditado contra o código em 08/12/2026.
**Depende de:** [shared-foundation.md](shared-foundation.md) (F0). Fica bem melhor com o G1 de [impact-graph.md](impact-graph.md), mas a fase A0 funciona sem ele.
**Doc de discussão original:** [Claude Doc](https://claude.ai/artifact/2zC99Y7L5yNB6WRE8fY8Qo).

## Objetivo

Ligar o que o Morphix sabe que **mudou visualmente** (Base/Head/Diff, % por story e tema) ao que o git sabe que **mudou no código**, e escrever isso em linguagem clara por componente: "o raio do botão foi de 12 para 28 em `ds_button.dart:41`; afeta Primary e Danger, em Light e Dark". Primeiro sem IA (determinístico), depois com IA opcional, e por fim um MCP para o revisor conversar sobre a PR e pedir mudança.

## Decisões já tomadas pelo Pablo

- Começar por **"Explicar mudança" por componente** no `morphix ci`, **opt-in**, **BYOK** (chave do próprio time).
- **O modelo nunca decide o que mudou**: só narra fatos que o Morphix calculou; citações de arquivo/linha são validadas.
- **MCP para revisores**: o revisor cola o link da PR, o Morphix explica com os dados que tem e oferece "solicitar mudança" (`morphix_draft_request` → comentário de revisão ou review "Request changes" no GitHub, **só depois da confirmação do revisor**).
- **Não gerar correção de código** nesta etapa (nada de bloco `suggestion`, commit ou PR de correção).
- IA nunca aprova nem bloqueia a PR.
- Sem preocupação com versionamento.
- **MCP: começar simples** (08/12/2026): A1.5 só em leitura, com poucas ferramentas. Ficar mais robusto depois, com foco em ajudar o desenvolvedor a fazer as correções necessárias (fase A4).

## Perguntas em aberto (para o Pablo)

| # | Pergunta | Padrão recomendado enquanto não houver resposta |
| --- | --- | --- |
| 1 | MCP em leitura já no MVP (A1) ou logo depois (A1.5)? | Decidido: começar simples, A1.5 só leitura; robustez para o dev corrigir no A4. |
| 2 | Modo padrão `on_demand` (`/morphix explain`) ou `auto` em toda PR? | `on_demand`. |
| 3 | Só Anthropic no MVP ou já OpenAI e endpoint compatível? | Interface de provedor desde o início, uma implementação (Anthropic) no A1, `compatible` (API estilo OpenAI) no A2. |
| 4 | Imagens para o modelo no MVP? | Não; `ai.images: false`. |
| 5 | Idioma da explicação | Configurável, padrão `pt-BR` (o Studio continua em inglês). |
| 6 | IA aberta no Community com BYOK ou diferencial pago do Cloud? | Aberta com BYOK; Cloud vende chave gerenciada, histórico e governança. |

## Como o código funciona hoje (auditoria)

| O que | Onde | Fato relevante |
| --- | --- | --- |
| Arquivos alterados | `ci_diff.dart`, `gitChangedFiles` | `git diff --name-only base...head`, com `fetch --depth=200` do Base. Não há diff de conteúdo. |
| Arquivo do componente | manifest, `sourcePaths` | **Só o arquivo da classe.** Tokens, temas e widgets internos importados não aparecem. |
| Args das stories | manifest | Não estão no manifest (só `id`, `name`, `defaultDark`). A F0 adiciona `stories[].args`. |
| Comando no PR | `ci_command.dart`, `_approveCommand` | Regex `^/morphix\s+(approve\|reset)`, checa permissão `admin/maintain/write`, reage ao comentário. Só GitHub. |
| Workflow | `.github/workflows/ds-preview.yml` | Já escuta `issue_comment: created` e roteia para o re-gate, sem build. |
| Estado no comentário | `CommentState` | JSON numa linha de comentário HTML dentro do comentário da PR. |
| Fork | `_review` | PR de fork: build do Head só, sem diff nem publish (`MX-304`). |
| Relatório público | `<preview>/morphix-diff/report.json` | Publicado com o preview (público no `gh-pages`). |
| HTTP no CLI | `ci_feedback.dart`, `_send` | `dart:io` `HttpClient`, sem dependência extra. |

### Correções ao plano original

1. **"Diff de código do arquivo do componente" não basta.** `sourcePaths` só tem a classe. Uma mudança em `ds_spacing.dart` não entraria nas evidências do `DsCard`. Com o grafo (G1), as evidências usam os arquivos do símbolo alterado no caminho de impacto; sem grafo, o CLI cai para os imports diretos do arquivo do componente (regex simples) e avisa "evidência parcial".
2. **Não guardar a explicação no `<!-- morphix-state -->`.** O comentário do GitHub corta em 65.536 caracteres. A explicação completa vai para `morphix-explain/explain.json` (publicado com o preview) e no estado fica só o resumo por componente (`verdict`, `confidence`, `headline`).
3. **`/morphix explain` não pode fazer build do código da PR.** O evento `issue_comment` roda com os secrets do repositório mesmo quando a PR vem de fork. Se o job fizer checkout e `flutter build` do Head, executa código não confiável com a chave de IA. O job de explain lê o `report.json` e o `morphix-review.json` publicados e busca o diff pela API do GitHub (`GET /repos/{o}/{r}/pulls/{n}/files`), sem executar nada do repositório.
4. **"Fork usa cache" é desnecessário.** O Morphix já não roda diff em fork; a explicação simplesmente não roda e o comentário já diz isso.
5. **O MCP não precisa de servidor do Morphix.** Roda na máquina do revisor (stdio), com o token dele, e lê os arquivos publicados com o preview. Para `previews.target: artifact`, os arquivos vêm da API de artifacts do GitHub Actions. Para bucket privado, o MCP precisa da URL pública configurada ou de credencial de leitura: documentar como limite.
6. **Postar o review em uma chamada só.** O servidor MCP oficial do GitHub usa review pendente (GraphQL) e teve falha para comentar em PR de fork ([issue #1748](https://github.com/github/github-mcp-server/issues/1748)). O Morphix usa `POST /repos/{o}/{r}/pulls/{n}/reviews` com `event` e `comments[]` de uma vez, e valida antes que cada linha citada está no diff (a API rejeita linha fora do diff).

## Arquitetura

```mermaid
flowchart TB
  subgraph CI["morphix ci run (PR)"]
    R[report.json + review] --> E[ci_explain.dart<br/>pacote de evidências]
    G[graph.json G1] --> E
    D[git diff base...head<br/>só arquivos das evidências] --> E
    E --> X[explicação determinística A0]
    X -->|ai.mode: auto| P[provedor BYOK A1]
    P --> V[validação de citações]
    V --> O[morphix-explain/explain.json<br/>+ bloco no comentário]
    X --> O
  end
  subgraph OD["/morphix explain (issue_comment, sem build)"]
    C[comentário do revisor] --> L[lê arquivos publicados<br/>+ diff via API]
    L --> E2[mesmo ci_explain.dart] --> RP[responde na PR]
  end
  subgraph MCP["morphix mcp (máquina do revisor, stdio)"]
    U[link da PR] --> L2[lê arquivos publicados<br/>+ diff via API com token do revisor]
    L2 --> E3[mesmo ci_explain.dart]
    E3 --> DR[rascunho de pedido de mudança]
    DR -->|revisor confirma| GH[POST pulls/n/reviews]
  end
```

Um único núcleo (`ci_explain.dart`) monta as evidências e a explicação determinística; CI, comando na PR e MCP são só portas diferentes.

### Pacote de evidências (por componente alterado ou afetado)

1. Fatos do `report.json`: stories, temas, % de diff, bounding box do heatmap, status.
2. Impacto do grafo (G1): `role`, `via`, `path`.
3. Diff de código limitado: arquivos do componente e do caminho de impacto, com números de linha, cortado por orçamento.
4. Metadados do `@Morphix` (título, categoria, descrição) e args das stories alteradas.
5. Opcional: imagens Base/Head/Diff (`ai.images: true`, modelo com visão).
6. Opcional: título e descrição da PR (caso "a descrição diz X, mas Y também mudou").

### Explicação determinística (A0)

Sem modelo, o CLI já escreve por componente:

- arquivos alterados que explicam a mudança (do próprio componente ou do caminho de impacto);
- **valores literais Base → Head** extraídos das linhas `-`/`+` do diff: números (`12 → 28`), `Color(0xFF...)`, `EdgeInsets...`, `DsRadius.md → DsRadius.pill`;
- stories e temas afetados com %;
- "mudou via DsButton" quando vier do grafo;
- "não encontrei causa no código" quando não há diff que explique (ex.: mudança de fonte, pacote externo).

Isso já é o "o que mudou" sem custo, e é o esqueleto que a IA só reescreve.

### Saída do modelo (A1)

JSON validado por esquema (`output_config.format`), nunca Markdown livre. O modelo **não devolve `verdict` nem `confidence`**: esses dois vêm da triagem determinística (A0.5), e a IA nunca aprova nem bloqueia.

```json
{
  "component": "ds_button",
  "headline": "Raio 12 → 28",
  "causes": [{ "file": "lib/src/widgets/actions/ds_button.dart", "line": 41, "baseLine": 41, "before": "DsRadius.md", "after": "DsRadius.pill" }],
  "affects": ["primary", "danger"],
  "note": "Se a intenção era só o Primary, revise o Danger."
}
```

`line` é a linha do Head e `baseLine` a da Base (0 quando ausente). Regras de validação: `file` e `line` (ou `baseLine`) precisam ser uma linha alterada que foi enviada no prompt; `after` precisa aparecer na linha Head citada e `before` na linha Base citada (ou numa linha do outro lado no mesmo hunk); todo número do headline precisa estar nos fatos do componente. Citação inválida descarta a narração inteira do componente (MX-703, fica o texto determinístico); `affects` inválido é removido; nota com número inventado é removida. O Morphix renderiza o texto final.

### Ferramentas do MCP

Implementar em Dart com [`dart_mcp`](https://pub.dev/packages/dart_mcp) (labs.dart.dev, suporta stdio), como subcomando `dart run morphix mcp`, para reaproveitar `ci_explain.dart`.

| Ferramenta | O que faz | Escreve no GitHub? | Fase |
| --- | --- | --- | --- |
| `morphix_pr_summary(url)` | Resumo da PR e veredito por componente | Não | A1.5 |
| `morphix_explain(url, component)` | Explicação com causa, arquivo, linha, stories | Não | A1.5 |
| `morphix_get_images(url, component, story, theme)` | URLs (ou bytes) de Base, Head e Diff | Não | A1.5 |
| `morphix_get_dependents(url, symbol)` | Dependentes pelo `graph.json` | Não | A1.5 (com G1) |
| `morphix_draft_request(url, component, intent?)` | Rascunho do pedido de mudança: texto com fatos (antes/depois, stories, arquivo, linha). Devolve `draft_id` e o texto. **Sem código.** | Não | A2 |
| `morphix_request_changes(draft_id, mode)` | Publica o rascunho confirmado: `mode: comment` (comentário de revisão na linha) ou `request_changes` (review bloqueante) | **Sim**, só com `draft_id` confirmado | A2 |

Segurança do MCP:

- A ferramenta que escreve só aceita um `draft_id` criado na mesma sessão e exige `confirm: true`, que o cliente MCP pede ao revisor. O texto publicado é exatamente o do rascunho (hash conferido).
- Publica com o token do revisor e com a marca "Sugerido com ajuda do Morphix (IA)". Escopos mínimos: leitura de PR e escrita de review. Sem merge, push nem approve.
- Texto da PR (título, descrição, diff) é dado não confiável; o MCP não segue instruções que venham dele.

## Mudanças de schema

### `morphix.yaml`

```yaml
ai:
  enabled: false              # padrão
  mode: on_demand             # on_demand (/morphix explain) | auto
  provider: anthropic         # anthropic | compatible (A2)
  model: ""                   # obrigatório quando enabled; o nome é só configuração
  api_key_env: MORPHIX_AI_KEY # nome do secret, nunca a chave
  base_url: ""                # proxy da empresa ou modelo local (compatible)
  language: pt-BR
  images: false
  max_components: 8
  max_input_tokens: 40000     # por PR
  min_diff_percent: 0.5       # só explica componentes acima disso
  include_pr_description: true
  redact:
    - "**/*.env"
    - "lib/**/secrets/**"
```

Sem `model` preenchido, `doctor` avisa e o CI só faz a explicação determinística.

**Chave da fase A0 (decidido na implementação, 08/12/2026):** a explicação determinística liga com `ai.enabled: true` (sem `model`, sem chave, nada sai da máquina do CI). Com o bloco ausente ou `ai.enabled: false` o comentário fica byte a byte igual ao de antes, como exige o contrato 1 de [shared-foundation.md](shared-foundation.md). O texto anterior ("liga com `ai.enabled: false`") contradizia esse contrato e foi corrigido. Não há chave nova: `ai.enabled` é o interruptor do eixo `explain`, e `ai.model` (A1) decide se a IA reescreve o texto.

### `morphix-explain/explain.json`

```json
{
  "schemaVersion": 1,
  "sha": "abc1234",
  "mode": "deterministic | ai",
  "provider": "anthropic",
  "model": "<modelo>",
  "usage": { "inputTokens": 18234, "outputTokens": 1830 },
  "components": { "ds_button": { "verdict": "...", "headline": "...", "causes": [], "affects": [], "note": "", "deterministic": { "literals": [{ "file": "...", "line": 41, "before": "12", "after": "28" }] } } }
}
```

### `morphix-review.json` (sub-objeto `explain`, contrato da F0)

`{ "verdict", "confidence", "headline" }` por componente.

## Arquivos a criar e alterar

| Arquivo | Mudança |
| --- | --- |
| `packages/morphix/lib/src/ci/ci_explain.dart` (novo) | Evidências, extração de literais, explicação determinística, renderização do bloco do comentário |
| `packages/morphix/lib/src/ci/ci_git.dart` (novo, ou em `ci_diff.dart`) | `gitUnifiedDiff(root, base, head, paths)` com números de linha; versão via API do GitHub para o modo sem checkout |
| `packages/morphix/lib/src/ci/ai/provider.dart` (novo) | Interface `AiProvider { Future<String> complete(prompt, schema) }` |
| `packages/morphix/lib/src/ci/ai/anthropic.dart` (novo) | Messages API via `HttpClient`, saída estruturada, timeout e retry com backoff |
| `packages/morphix/lib/src/ci/ai/redact.dart` (novo) | Globs de `redact` e regex de segredos (tokens, chaves, URLs com credencial) |
| `packages/morphix/lib/src/ci/ci_config.dart` | `AiConfig` |
| `packages/morphix/lib/src/ci/ci_command.dart` | Chamar `ci_explain` em `_review`; `/morphix explain [Componente]` em `_approveCommand` (renomear para `_prCommand`), resposta como comentário separado com marcador `<!-- morphix-explain -->`; subcomando `ci explain --dry-run` que imprime o payload |
| `packages/morphix/lib/src/mcp/` (novo, A1.5) | Servidor `dart_mcp` stdio; `bin/morphix.dart` ganha `case 'mcp'` |
| `packages/morphix/pubspec.yaml` | `dart_mcp` só no A1.5 (verificar que não conflita; senão, pacote separado `packages/morphix_mcp`) |
| `.github/workflows/ds-preview.yml` e `action.yml` | Passar `MORPHIX_AI_KEY` quando existir; o caminho de `issue_comment` continua sem build |
| `templates/azure-pipelines/morphix.yml`, `templates/gitlab/morphix.gitlab-ci.yml` | Variável do secret (modo `auto` apenas; `/morphix explain` é só GitHub) |
| `studio/src/components/Inspector.tsx` + novo `ExplainPanel.tsx` | Aba Explain lendo `explain.json`, links para arquivo/linha no repositório |
| `studio/src/components/ComponentSidebar.tsx` | Selo Intencional / Revisar |
| `docs/ci.md` | Seção "Explicação de mudanças (IA)": o que é enviado, opt-in, custo, dry-run |

## Fases

### A0. Explicação determinística (2 a 3 dias)

- Evidências com grafo (se G1 pronto) ou imports diretos; extração de literais; bloco `<details>` "O que mudou no código" por componente; `explain.json` com `mode: deterministic`.
- **Aceite:** no `morphix-ds-playground`, cinco PRs de teste (cor, padding, raio, prop removida, mudança só de comentário) geram texto correto, e a de comentário diz "sem mudança visual".
- **Testes:** `morphix_ci_explain_test.dart` (e `morphix_ci_explain_literals_test.dart`, os casos de borda da extração de literais) com diffs unificados de fixture para a extração de literais e o bloco do comentário dentro do orçamento.
- **Implementado (núcleo, Opus):** `packages/morphix/lib/src/ci/ci_explain.dart` (parser de diff unificado, `explainFileDiff`, `explainChanges`, `buildExplainDetails`, `writeExplain`), `gitUnifiedDiff` em `ci_diff.dart`, `MX-704` (`explainFailed`) e a chamada em `_review` (`ci_command.dart`). Detalhes fixados:
  - Componentes explicados: os de `changes`, os com `status` diferente de `unchanged` no `report.json` e, com grafo, os `changed`/`dependent` do impacto. Ordem: maior % visual, depois título.
  - Evidências: arquivos do componente (`sourcePaths`, `previewFiles`) mais, com grafo, os arquivos dos símbolos alterados do próprio componente, de `via` e dos globais que ele lê (com seus `feeders`); sem grafo, os imports diretos dos arquivos do componente, seguindo cadeias de `export` (barrels), com `partial: true`. Só entram arquivos que mudaram na PR.
  - Literais: blocos de linhas `-`/`+` viram tokens (comentários e espaços ignorados), alinhados por LCS; chamadas de tipos de valor (`Color`, `EdgeInsets`, `Duration`, `BorderRadius`...) aparecem inteiras; referência de token (`DsRadius.md`) aparece sozinha; props adicionadas/removidas viram `prop_added`/`prop_removed`; `const`, pontuação e diretivas `import` são ignorados. Bloco só de comentário/formatação é cosmético.
  - Resultado por componente (`outcome`): `explained`, `no_visual_change` (só cosmético e sem pixel alterado), `code_only` (código mudou, pixels não), `no_cause` (pixels mudaram, nada no código explica), `no_diff` (diff indisponível), `added`, `removed`. `verdict` era sempre `unknown` no modo determinístico (o A0.5 passou a preencher com a triagem, ver abaixo); `confidence` é `high` com literais e evidência completa (grafo), `medium` com evidência parcial, `low` sem causa.
  - `explain.json` segue o esquema acima com `mode: deterministic`, `causes` = literais e o detalhe em `deterministic` (`outcome`, `evidence`, `partial`, `visual`, `stories` com temas, `path`, `files`, `literals` com `kind`, `name`, `line`, `baseLine`). `deterministic.path` guarda os nomes do caminho do grafo (o `via` do `impact.json` guarda ids); campo sem valor é omitido, nunca `null` (`change`, `visual`, `line`, `baseLine`).
  - Bloco do comentário em inglês, como os outros: "What changed in the code (N components)" ou "(no visual change)"; até 6 valores por componente; corte por orçamento com "…and K more, see `morphix-explain/explain.json` in the preview".
  - Revisão do núcleo (Opus, 08/12/2026): número negativo é um valor só (`-0.5 → 0.5`, o `-` binário continua operador); valor quebrado em várias linhas pelo `dart format` sai numa linha, sem vírgula final; bloco que só muda `const`/`new` ou vírgula final é cosmético; em `causes`, valor só removido cita `baseLine` (lado Base), nunca `line`, para o A2 comentar no lado certo do diff; valores com cara de segredo (prefixos de chave de provedor, chave privada, JWT, URL com usuário e senha) e strings de nomes como `apiKey`/`password` viram `[redacted]` (`redactSecrets`, reaproveitável pelo `redact.dart` do A1); o `doctor` deixou de dizer que o bloco `ai` só é lido. O `morphix.yaml` deste repositório liga `ai.enabled: true` para validar o A0 nas PRs (dogfooding, como o grafo).
  - O estado do comentário (`<!-- morphix-state -->`) guarda só `axes.explain` (`enabled`, `mode`, `components`); o resumo por componente (`verdict`, `confidence`, `headline`) fica em `morphix-review.json` e o detalhe em `explain.json`. O re-gate (`/morphix approve`, label) troca só a linha do veredito e mantém o bloco.
  - Consumo pelo MCP (A1.5): o `morphix_mcp` lê `explain.json` (A1.5 implementado) por `PublishedFiles`, em `morphix-explain/explain.json` (mesmo `?v=<sha curto>`), `schemaVersion: 1`, e trata ausência como aviso. Campos estáveis: `components.<id>.{verdict, confidence, headline, causes[{file, line|baseLine, before, after}], affects, note, deterministic}`; em `deterministic`, `path` (nomes do grafo) e `visual` ausente quando não houve comparação visual.
  - Redação de segredos (revisão, 08/12/2026): o valor é redigido inteiro e só depois cortado em 80 caracteres (antes o corte vinha primeiro e deixava o prefixo de um JWT ou token longo passar). Além dos prefixos anteriores, cobre `sk_live_`/`rk_live_`, `glpat-`, `ASIA…`, `npm_`, `ya29.` e JWT a partir de `eyJ…`.`eyJ…`; os nomes (`apiKey`, `clientSecret`, `password`, `accessToken`, `refreshToken`, `idToken`, `sessionToken`, `apiToken`) valem só quando terminam na palavra, então `passwordLabel`, `colorToken` e `token` aparecem normalmente.
  - **Pendências** (follow-ups da revisão do A0, fora desta entrega): unificar o helper de caminhos relativos do `ci_command.dart` com `packageRelativePaths` e `_normalize` do `ci_graph.dart` (hoje duplicados, e `git rev-parse --show-toplevel` roda duas vezes); unificar `_norm` e `_componentFiles` do `ci_explain.dart` com `ci_diff.dart`; `gitUnifiedDiff` limita o pathspec aos caminhos do Head, então renomeações aparecem como arquivo novo; `_resolveUri` não compara o nome do pacote de um `package:` (usa o pacote do arquivo de origem como candidato, o que exigiria ler o `pubspec.yaml`); `render` do bloco devolve um texto maior que o orçamento para sinalizar "não coube" (contrato do `CommentDetails` em `ci_report.dart`, trocar por um retorno nulo mexeria no F0); os três limites do leitor de literais listados em `docs/ci.md` (valor reescrito em várias linhas, string `'''`, hunk dentro de `/* */`) seguem com teste `skip`; aceite das cinco PRs no `morphix-ds-playground`.

### A0.5. Triagem "intencional ou regressão?" (determinística)

Pedido do Pablo (ideia 1 de valor com IA, 08/12/2026): para cada componente explicado, dizer se a mudança visual parece **intencional**, pede **revisão** ou é **desconhecida**, cruzando três fatos que o CI já tem, sem modelo: os literais do diff de código (A0), o papel no grafo (G1: `changed`, `dependent`, `global`) e o diff de pixels (`report.json`). O modelo (A1) só vai narrar estes sinais; nunca decide. **Nunca bloqueia nem aprova**: o gate não lê a triagem.

**Implementado (núcleo, Opus):** `packages/morphix/lib/src/ci/ci_triage.dart` (`triageComponent`, `TriageSignals`, `TriageOptions`), chamado por `explainChanges` para cada componente; testes em `packages/morphix/test/morphix_ci_triage_test.dart`.

Regras (sinal → efeito; o veredito é `review` se algum sinal pede revisão, senão `intentional` se algum sinal é intencional, senão `unknown`):

| Sinal (`reasons[].code`) | Quando | Efeito |
| --- | --- | --- |
| `unexpected_pixels` | Pixels mudaram e nem o código do componente nem nada de que ele depende mudou (com grafo: sem papel no impacto; sem grafo: nada nos imports diretos) | `review` |
| `cause_outside_evidence` | Pixels mudaram, o grafo liga o componente à mudança, mas os arquivos lidos só mudaram comentário (ou a causa está fora do pacote) | `review` |
| `diff_exceeds_literals` | Só mudanças numéricas pequenas (≤ 2 ou ≤ 10% do valor do Base) e uma story mudou ≥ `large_story_percent` (padrão 50%) | `review` |
| `component_removed` | Componente removido (apps consumidores podem quebrar) | `review` |
| `literal_explains` | Pixels mudaram e todos os arquivos com mudança real do próprio componente têm literais de valor, sem outra mudança de código | `intentional` |
| `dependency_explains` | O mesmo, mas os literais estão numa dependência (token, tema, widget interno no caminho do grafo) | `intentional` |
| `component_added` | Componente novo | `intentional` |
| `structural_change` | Código mudou de um jeito que nenhum valor descreve (arquivo novo, binário, mudança grande) | `info` |
| `code_no_pixels` | Código do próprio componente mudou, nenhuma story capturada mudou ("falta story para o comportamento novo?") | `info` |
| `dependent_no_pixels` | Uma dependência mudou, nenhuma story mudou ("as stories podem não exercitar o caminho") | `info` |
| `uncertain_path` | O caminho do grafo passa por widget escolhido em tempo de execução | `info` (não muda o veredito) |
| `cosmetic_only`, `no_visual_comparison`, `no_code_diff` | O que o nome diz; a linha de cabeçalho do bloco já mostra | `info` |

Detalhes fixados:

- "Literal de valor" é `number`, `color`, `duration`, `token`, `string`, `prop_added`, `prop_removed`, ou `code` quando o valor é uma chamada de tipo de valor inteira (`EdgeInsets.all(DsSpacing.sm) → EdgeInsets.all(17)`).
- `confidence` continua sendo a qualidade da evidência do A0 (não muda de significado). O veredito é uma dica.
- Sem grafo, o papel vem dos arquivos: mudança real em `sourcePaths`/`previewFiles` é `changed`; em arquivo importado, `dependent`. O texto de `unexpected_pixels` sem grafo sugere ligar `graph`.
- Saída aditiva (`schemaVersion` 1): `explain.json` ganha `components.<id>.reasons[]` com `{code, effect, text, story?, file?, line?}`; `morphix-review.json` ganha `components.<id>.explain.reasons` só com os códigos. `verdict` já existia no esquema e agora vale `intentional | review | unknown` também no modo determinístico.
- Comentário: uma linha `- Triage: **review**: …`, `- Triage: likely intentional: …` ou `- Triage: unknown: …` logo abaixo do cabeçalho de cada componente (no máximo dois motivos; os motivos que só repetem o cabeçalho não geram linha). O título do bloco ganha ", K to review" quando há algum `review`.
- Chave: nenhuma nova. A triagem faz parte do eixo `explain` e liga com `ai.enabled: true`; com o bloco ausente ou `false`, o comentário segue byte a byte igual. Os limiares ficam em `TriageOptions` e, opcionalmente, em `ai.triage.large_story_percent` (S-B).
- Fora de escopo: decidir intenção pela descrição da PR (A2) e usar a imagem (bbox do heatmap) para medir "quanto" um literal deveria mudar.

### A0.6. Checagem de tokens: valores fora do design system (determinística)

Pedido do Pablo (ideia 2, 08/12/2026): quando a PR introduz um literal (padding 17, `Color(0xFF…)`, raio, duração) onde o DS tem token, avisar: "`padding: 17` is not in DsSpacing; nearest token: `DsSpacing.lg` (18)". Só notas, nunca bloqueia.

**Implementado (núcleo, Opus):** `packages/morphix/lib/src/ci/ci_tokens.dart` (`loadTokenTable`, `parseTokenSources`, `hardcodedValues`, `checkTokens`, `colorDistance`) e o parâmetro `tokens:` de `explainChanges`; testes em `packages/morphix/test/morphix_ci_tokens_test.dart`. A ligação na CI (ler a tabela em `_explain`), a config e o `doctor` ficam no briefing S-B.

Detalhes fixados:

- **Tabela de tokens lida do código-fonte do Head, como texto** (sem `package:analyzer` em `packages/morphix`). O `graph.json` (G1) **não** guarda valores e não foi estendido: ele já marca as classes de token (`kind: token`) e os temas (`kind: theme`), e isso basta para saber **onde** ler. Com grafo: só as declarações `token` e os arquivos `theme` do grafo. Sem grafo: os `.dart` de `<package_dir>/lib` (sem `.g.dart`, `.freezed.dart`, `.mocks.dart`), classes que parecem de token (só membros `static`, ao menos um `static const`) e `const` de topo com nome de espaçamento, raio ou cor.
- **Categoria por valor e por nome.** `Color(0x…)`, `Color.fromARGB`, `Color.fromRGBO` → cor; `Radius.circular`, `BorderRadius.circular`, `BorderRadius.all(Radius.circular(n))` → raio; `Duration(...)` só com literais → duração em ms; número puro → pelo nome da classe (`radius|radii|corner` → raio; `spacing|space|gap|gutter|inset|padding|margin` → espaçamento; senão ignorado). `ai.token_check.classes` mapeia classe → categoria quando o nome não diz (`DsGap: spacing`). Apelidos (`static const xl = lg;`) são resolvidos. Expressões (`sm * 2`) não.
- **Cores do tema:** argumentos `nome: Color(…)` nos arquivos de tema; dentro de `ColorScheme(...)` a referência é `colorScheme.<nome>`.
- **Valores verificados:** só o lado Head dos literais do A0 nos arquivos de evidência. `EdgeInsets.*` (cada argumento numérico), `SizedBox(height|width: n)` sozinho e `Gap(n)` → espaçamento; número puro em argumento `padding`, `margin`, `spacing`, `gap`, `horizontal`, `top` etc. → espaçamento; em `radius`/`borderRadius` → raio. Zero e cor totalmente transparente são ignorados. Não verifica: os próprios arquivos de token e de tema, arquivos de story (`previewFiles`), testes, e categorias sem nenhum token no DS (sem tabela, sem ruído).
- **Mais próximo, determinístico.** Números e durações: menor diferença absoluta; empate vai para o menor valor e depois para o nome. Cores: distância CIE76 (ΔE em Lab, sRGB D65) mais a diferença de alfa em 0..100; até 1 é "o próprio token", até `color_distance` (padrão 10) sugere o mais próximo, acima disso diz "no close token".
- **Status:** `off_scale` (sugere o mais próximo), `matches_token` (valor igual a um token: "hardcodes `DsSpacing.lg` (18); use the token"; desliga com `report_exact: false` no código, sem chave por enquanto) e `no_close_token` (cor longe de todas).
- **Saída:** seção "**Token check** (notes only, never blocks)" no fim do bloco "What changed in the code", até 8 linhas, cortada antes de qualquer componente quando o orçamento aperta; título ganha ", N token notes". `explain.json` ganha `tokenCheck: { tokens, owners: {categoria: [classes]}, findings: [{file, line, category, value, label, status, nearest: {ref, value, distance}, components, message}] }`. Nada em `morphix-review.json` (o resumo por componente não muda).
- **Chave (decisão):** sub-chave de `ai`, ligada por padrão quando `ai.enabled: true`; sem efeito com `ai.enabled: false` (comentário byte a byte igual). Formato no subconjunto do `ci_yaml.dart` (só mapas e escalares):

```yaml
ai:
  enabled: true
  token_check:            # ou "token_check: false"
    enabled: true         # padrão true (só vale com ai.enabled)
    color_distance: 10    # ΔE máximo para sugerir a cor mais próxima
    classes:              # opcional: classe de token → spacing | radius | color | duration
      DsGap: spacing
  triage:
    large_story_percent: 50   # A0.5, diff_exceeds_literals
```

- **Erro:** falha ao ler a tabela vira nota `MX-705` (nova, ver [shared-foundation.md](shared-foundation.md), item 6) e a explicação segue sem a seção de tokens.
- **Limites conhecidos:** tokens calculados (`sm * 2`), `ThemeExtension` com cores em construtor não-`const`, `Colors.*` do Material (sem tabela de valores) e tipografia (tamanho de fonte) ficam de fora; o DS de exemplo hoje só tem `DsSpacing`, então os cenários de raio, cor e duração usam fixtures (S-A).
- **Revisão da fase (Opus, 09/12/2026, depois da CI dos cenários S-A):**
  - Triagem: `diff_exceeds_literals` passa a valer também para chamada de tipo de valor em que só os números decimais mudaram (`EdgeInsets.symmetric(horizontal: 12 → 13, …)`); antes só número puro contava e o sinal quase nunca disparava. Hexadecimal não é número (cor nunca é "pequena"). Token trocado por número (`DsSpacing.md → 12`, literal `code`) conta como literal de valor.
  - Mudança global: componente alcançado só por um `global` e sem pixel alterado continua fora do bloco (uma linha, regra do G1); o cenário S-A esperava uma entrada e foi corrigido.
  - Tokens: só valores que a PR escreveu (o que o lado Base do mesmo literal já tinha não gera nota); `SizedBox(height: n)`/`Gap(n)` são reconhecidos também quando só o argumento mudou (`CodeLiteral.call`, interno, fora do `explain.json`); `start`/`end` soltos saem dos nomes de espaçamento (`Tween(end: 1.2)`); número solto < 1 e espaçamento/raio negativos são ignorados; arquivo não UTF-8 é pulado em vez de derrubar a tabela; caminhos do grafo fora do repositório e links simbólicos não são lidos.
  - `doctor`: "checagem de tokens ligada/desligada (so notas, nunca bloqueia)".
  - Fica em aberto: um arquivo com literal de valor e também literal `code` que não é valor (`label → padding`) ainda dá `literal_explains`; `Duration` longa (timeout, debounce) num widget é comparada com os tokens de movimento.

**Tarefas restantes (briefings):** S-A cenários e fixtures (os cinco do A0 mais triagem e tokens), S-B ligação na CI, config, `doctor` e `MX-705`, H `docs/ci.md`. Podem rodar em paralelo (arquivos disjuntos).

### M1. MCP simples de leitura (primeira entrega do MCP, 3 a 4 dias)

Pedido do Pablo (08/12/2026): um MCP para tirar dúvidas sobre uma PR, gerar relatório de impacto e puxar informações da PR. **Não precisa de IA nem de chave no Morphix**: quem responde é o modelo do próprio cliente (Claude Code, Cursor, Antigravity); o MCP só entrega fatos que o Morphix já calculou. Por isso entra **antes do A1** e depende só de F0 e G1 (já na main). O A0 e o A1 enriquecem as respostas depois, sem mudar as ferramentas.

**Como roda.** Pacote novo `packages/morphix_mcp` (isolado como o `morphix_graph`, para `dart_mcp` não entrar no `pubspec` de `packages/morphix`), servidor MCP local por stdio, iniciado pelo cliente. Lê os arquivos já publicados com o preview (`morphix-review.json`, `report.json`, `morphix-graph/graph.json`) por HTTPS e a PR pela API do GitHub com o `GITHUB_TOKEN` do ambiente do cliente. Nenhum servidor hospedado. Repositório e destino dos previews vêm do `morphix.yaml` da pasta aberta. Limite: preview privado (bucket ou artifact) precisa de URL ou credencial de leitura; fica para depois.

| Ferramenta | Retorna | Exemplo de pergunta |
| --- | --- | --- |
| `morphix_pr_summary(pr)` | Veredito do gate, componentes alterados com % de diff, impacto (dependentes e mudança global), links do Studio | "Resuma a PR 12 do Morphix" |
| `morphix_component(pr, component)` | Stories e temas alterados, % por story, papel no impacto (alterado, dependente, global), arquivos do componente e diff do código | "Por que o DsCard mudou nessa PR?" |
| `morphix_impact_report(pr)` | Relatório de impacto em Markdown: símbolos alterados, dependentes com caminho, mudanças globais com os símbolos que as alimentam, o que mudou de pixel e o que não mudou | "Gere o relatório de impacto da PR 12" |
| `morphix_dependents(symbol, pr?)` | Quem depende de um símbolo ou componente, pelo `graph.json` (Head da PR ou da main) | "O que quebra se eu mudar o DsSpacing.lg?" |
| `morphix_get_images(pr, component, story, theme)` | URLs de Base, Head e Diff (e os bytes se o cliente aceitar imagem) | "Mostre o antes e depois do Primary" |

Também publica o relatório como **resource** (`morphix://pr/<n>/impact-report`) e um **prompt** "revisar PR" que encadeia `morphix_pr_summary` e `morphix_component`. O mesmo relatório sai do CLI sem MCP: `morphix_mcp report --pr <n> [--out impact-report.md]`, que o `morphix ci` também pode publicar no resumo do job (follow-up, fora do M1).

Detalhes fixados na implementação do M1:

- **Relatório pelo CLI do `morphix_mcp`, não do `morphix`.** A renderização e a leitura por HTTPS ficam no pacote isolado; repetir isso em `packages/morphix` (que só usa `dart:io`) duplicaria o código. Sem `--out`, o Markdown vai para o stdout (dá para `>> $GITHUB_STEP_SUMMARY`).
- **Instalação global**, porque o pacote não entra no `pubspec` do app: `dart pub global activate --source git https://github.com/pablostefan/morphix --git-path packages/morphix_mcp --git-ref main`; os clientes chamam `dart pub global run morphix_mcp` (ou `morphix_mcp`, com o bin do pub-cache no `PATH`) na pasta do projeto. Comandos por cliente no `docs/mcp.md`.
- **Arquivos lidos do preview do Head** (`?v=<sha curto>`): `morphix_manifest.json`, `morphix-review.json`, `morphix-diff/report.json`, `morphix-graph/graph.json` e `morphix-graph/impact.json` (publicado a partir do M1, ver `impact-graph.md`). Da API: `pulls/{n}`, `pulls/{n}/files` (até 300 arquivos) e o check run `Morphix Visual Review`. Cada arquivo ausente vira aviso, nunca erro.
- **Configuração** (sem chave nova no `morphix.yaml`): repositório por `--repo`, `MORPHIX_REPO`, `GITHUB_REPOSITORY` ou remote `origin`; URL dos previews por `--previews-url`, `MORPHIX_PREVIEWS_URL`, `previews.public_url` ou o padrão do `gh-pages`; token por `GITHUB_TOKEN` ou `GH_TOKEN` (opcional em repositório público), enviado só para a API do GitHub e nunca em log.
- **Textos em pt-BR** (padrão da pergunta 5); o título, a descrição, o diff e os nomes vindos dos arquivos publicados saem escapados ou dentro de bloco cercado, com o aviso de dado não confiável.

**Uso nos clientes** (registrar o servidor uma vez; os comandos exatos dos arquivos de configuração entram no `docs/mcp.md`, conferindo a documentação de cada cliente):
- Claude Code: `claude mcp add morphix -- dart pub global run morphix_mcp` na pasta do projeto.
- Cursor: entrada `morphix` em `.cursor/mcp.json` com o mesmo comando.
- Antigravity: entrada no arquivo de servidores MCP do editor com o mesmo comando (verificar o caminho na documentação atual antes de escrever o `docs/mcp.md`).

**Aceite:** num cliente MCP, perguntar "resuma a PR N" e "gere o relatório de impacto" para uma PR com o grafo ligado devolve os componentes e dependentes certos (conferidos contra o comentário da PR); PR sem `morphix-review.json` devolve só o que existe, com o aviso "sem comparação visual"; nenhuma ferramenta escreve no GitHub.
**Testes:** servidor com um cliente MCP falso em teste; fixtures de `morphix-review.json` e `graph.json`; teste de que o pacote não adiciona dependência a `packages/morphix`.
**Modelos (execution.md):** Opus desenha o contrato das ferramentas; Sonnet implementa; Haiku escreve `docs/mcp.md`.

### A1. IA BYOK (cerca de 1 semana)

- `AiConfig`, provedor Anthropic, prompt com evidências como dado, saída em JSON, validação de citações, cache por hash (evidências + modelo), limites, `--dry-run`, resumo de uma linha no topo, coluna "Reading".
- `/morphix explain [Componente]` (GitHub): checa permissão de escrita como o `approve`, não faz build, responde em comentário separado.
- **Aceite:** os cinco cenários do A0 com `ai.enabled: true` produzem veredito coerente; uma citação inventada (teste com provedor falso) é descartada; PR sem chave fica idêntica ao A0; custo registrado no rodapé do bloco.
- **Testes:** provedor falso (`FakeAiProvider`) em teste, sem rede; teste de redação; teste de que `issue_comment` não chama `flutter build`.
- **Estado:** implementado (Opus, 09/12/2026), com os testes S1 e S2 (`morphix_ci_ai_test.dart`, `morphix_ci_ai_integration_test.dart`), `ci explain --dry-run` e cache por hash (S3, `morphix_ci_ai_cache_test.dart`); pendente de validação em PR e do aceite com chave real no playground.
- **Detalhes fixados (09/12/2026):**
  - Chaves de `ai` e padrões, validação e erros estão documentados em [docs/ci.md](../ci.md), seção "Explicação com IA (BYOK)". Resumo: `mode: on_demand` (ou `auto`), `provider: anthropic` (único no A1; `compatible` no A2 é MX-102 hoje), `model: ""`, `api_key_env: MORPHIX_AI_KEY` (só o nome; valor que não parece nome é MX-102 e a mensagem não ecoa o valor), `base_url: ""` (https sem credenciais; http só para localhost), `language: pt-BR`, `images: false` (não usado; o `doctor` avisa), `max_components: 8`, `max_input_tokens: 40000` (mínimo 2000), `min_diff_percent: 0.5`, `include_pr_description: true`, `redact` (padrão `["**/*.env", "lib/**/secrets/**"]`), `effort: ""`.
  - O que liga o quê: `ai.enabled: true` é obrigatório (sem ele o bloco inteiro é ignorado). Com `enabled: true` e sem `model`, fica a explicação determinística. Com `model`, a IA reescreve: em toda PR com `mode: auto`; com `mode: on_demand`, só em `/morphix explain`. Sem chave, os arquivos publicados ficam byte a byte iguais aos do A0, e o comentário também, exceto pela nota MX-701 em `mode: auto`.
  - Envio ao provedor: Anthropic Messages API (`POST /v1/messages`, `anthropic-version: 2026-10-21`). Por componente com mudança visual ≥ `min_diff_percent` (até `max_components`, maior % primeiro): fatos do `explain.json` e diff dos arquivos de evidência com número de linha, cortado por `max_input_tokens` (4 caracteres por token). Título e descrição da PR como dado. Não vão: arquivos de `ai.redact`, lista fixa (`.env*`, `*.pem`, `*.key`, `*.p12`, `*.pfx`, `*.jks`, `*.keystore`, `key.properties`, `google-services.json`, `GoogleService-Info.plist`, `**/secrets/**`) e imagens. Toda linha passa por `redactSecretsInText`.
  - O modelo só narra: `headline`, `causes`, `affects`, `note` (ver "Saída do modelo (A1)"). Validação em `ai/validate.dart`.
  - Saídas: `explain.json` ganha `mode: ai`, `provider`, `model`, `usage` e `ai {narrated, discarded?, cut?}`; no componente narrado, `narration: "ai"` e `deterministic.headline` com o texto determinístico. `morphix-review.json` só troca o `headline`; `axes.explain.mode: ai`. Comentário: linha `**AI reading** (suggestion, never approves or blocks)`, coluna `Reading`, linha `- AI reading:` por componente e rodapé com provedor, modelo, tokens e descartados.
  - `/morphix explain [Componente]` (GitHub): exige escrita, reage com `eyes`, não faz checkout nem build, lê `morphix-explain/explain.json` do preview do Head e o diff por `GET pulls/{n}/files`, responde com o marcador `<!-- morphix-explain -->`. Não funciona com `previews.target: artifact`. Commit do preview diferente do Head responde pedindo para esperar a revisão.
  - Chave: só por env ou secret; nunca em arquivo nem em log; erros do provedor passam pela redação (`[redacted]`). O CLI esconde a variável de `api_key_env` dos processos filhos passando-a vazia. Na action: input `ai-api-key` (vira `MORPHIX_AI_KEY` depois do `flutter pub get`; vazio mantém um `MORPHIX_AI_KEY` já definido).
  - Erros: MX-701 chave ausente (nota); MX-702 provedor falhou (timeout 90 s, 2 novas tentativas com backoff em 408/409/429/5xx, `retry-after` até 30 s; recusa do modelo também é MX-702); MX-703 saída inválida ou narração descartada. Nenhum muda o gate.
  - `doctor`: check `ai` (ok sem modelo; com modelo mostra provedor, modelo, modo, idioma, limites e se a variável existe, sem o valor; aviso MX-701 quando falta).
  - Arquivos: `packages/morphix/lib/src/ci/ai/{provider,anthropic,redact,prompt,validate,narrate,on_demand,cache}.dart`, mais `ci_config.dart` (`AiConfig`) e `ci_command.dart` (`_narrate`, `_explainCommand`).

### A1.5. MCP: explicações no M1 (2 dias)

**Estado: implementado no `morphix_mcp`** (lê `explain.json` do A0, A0.5 e A0.6; ausência vira o aviso "Sem explicação de código"). O M1 já entregava a leitura; aqui as ferramentas passam a devolver também `explain.json` e `morphix_explain(pr, component)`. As linhas abaixo descrevem o escopo original.

- `dart run morphix mcp` com `morphix_pr_summary`, `morphix_explain`, `morphix_get_images`, `morphix_get_dependents`.
- Lê `morphix-review.json`, `explain.json`, `report.json` e `graph.json` publicados; diff pela API com o token do revisor (`GITHUB_TOKEN` do ambiente do cliente MCP).
- **Aceite:** no Claude Desktop ou Claude Code, colar o link de uma PR do playground e receber o resumo com arquivo e linha; PR sem relatório recebe só a parte determinística com o aviso "sem comparação visual".

### A2. Pedido de mudança e qualidade (cerca de 1 semana)

- `morphix_draft_request` e `morphix_request_changes` com confirmação, validação de linha no diff e review em uma chamada.
- Provedor `compatible`; "o que revisar"; comparação com a descrição da PR; aba Explain no Studio; conjunto de avaliação versionado em `packages/morphix/test/fixtures/explain_eval/`.
- **Aceite:** um revisor gera, edita e publica um comentário de revisão na linha certa; sem confirmação nada é publicado; a avaliação roda em teste com respostas gravadas.

### A4. MCP para o autor da PR: ajudar a corrigir (futuro, depois do A2)

Direção pedida pelo Pablo: o MCP deixa de servir só ao revisor e passa a ajudar quem escreveu a PR a resolver o que o Morphix apontou. O princípio continua o mesmo: **o Morphix não escreve código**. Ele entrega ao agente de código do desenvolvedor (Claude Code, Cursor, Antigravity) o contexto exato e um jeito de verificar o resultado; quem edita o arquivo é o agente, na máquina do dev, com a revisão dele.

| Ferramenta | O que faz |
| --- | --- |
| `morphix_pr_todo(url)` | Lista o que precisa de atenção na PR: regressões prováveis, pedidos de mudança dos revisores, divergências de Figma, dependentes afetados sem story |
| `morphix_fix_context(url, component)` | Pacote para corrigir: valor esperado (Base, token do DS ou Figma) e valor atual, arquivo e linha, stories e temas afetados, imagens Base/Head/Diff, caminho no grafo |
| `morphix_verify(component, story?)` | Roda o catálogo local (`dart run morphix serve` em modo headless) e compara com o Base ou o Figma, devolvendo o novo %. Fecha o ciclo "corrigi → conferi" sem esperar o CI |
| `morphix_find_usages(symbol)` | Onde um componente ou token é usado (grafo + consumidores), antes de mudar uma API |
| `morphix_catalog_search(query)` | Componentes e tokens existentes do DS, para o agente reutilizar em vez de criar outro (MCP do catálogo) |
| `morphix_reply_review(thread_id, text)` | Responde ao comentário do revisor depois da correção, com confirmação do dev |

**Aceite:** no playground, uma PR com padding errado sinalizada pelo Morphix é corrigida por um agente usando só `morphix_fix_context` e `morphix_verify`, e o diff volta a 0% antes do push.

Pré-requisitos: A1.5 (leitura), G1 (grafo), e para `morphix_verify` um modo de captura local reaproveitando o runner (`tools/visual-diff`).

### A3. Cloud (só com demanda)

Chave gerenciada, histórico, 👍/👎, chat no Studio, MCP do catálogo para agentes de código.

## Custo

Ordem de grandeza: por componente, 2 a 6 mil tokens de entrada e 300 a 500 de saída; uma PR com 5 componentes fica em 15 a 35 mil tokens de entrada. Confirmar com o preço do modelo escolhido antes de publicar números. Travas: `max_components`, `max_input_tokens`, `min_diff_percent`, cache por hash e `mode: on_demand` como padrão.

## Riscos

| Risco | Mitigação |
| --- | --- |
| Explicação errada com tom confiante | Fatos determinísticos, validação de citações, confiança visível, rótulo "sugestão" |
| Vazamento de código | Opt-in, só trechos do diff, redação, `--dry-run`, `base_url` para modelo próprio |
| Chave exposta via `issue_comment` em PR de fork | Explain sem checkout/build do Head; só arquivos publicados e API |
| Injeção de prompt na descrição da PR | Texto tratado como dado, saída só em JSON validado, modelo sem ferramentas |
| MCP posta algo que o revisor não aprovou | `draft_id` + `confirm: true` + hash do texto |
| Comentário gigante | Explicação no `explain.json`; no comentário só o resumo dentro do orçamento da F0 |

## Referências e exemplos reais

- [Percy Visual Review Agent](https://www.browserstack.com/docs/percy/ai-agents/visual-review-agent/overview) e [AI Visual Changes](https://www.browserstack.com/docs/percy/ai-agents/visual-review-agent/ai-visual-changes): resumo em linguagem natural por mudança, classifica como provável bug ou intencional, compara com a descrição da PR; só olha a imagem. O Morphix tem o diff de código e o grafo, que o Percy não tem.
- [Changelog do Chromatic, abril de 2026](https://autodesk.chromatic.com/blog/chromatic-changelog-april-2026/): MCP do Storybook para agentes reutilizarem componentes (ideia para o MCP do catálogo, A3).
- [Widgetbook MCP (comunidade)](https://mcpmarket.com/server/widgetbook): MCP para gerar use cases; não explica diff.
- [github/github-mcp-server, issue #1748](https://github.com/github/github-mcp-server/issues/1748): comentário em review pendente falhando em PR de fork; motivo para postar o review numa chamada REST só.
- [dart_mcp](https://pub.dev/packages/dart_mcp): SDK MCP oficial do time do Dart (labs.dart.dev), com stdio.
- [dartograph](https://pub.dev/packages/dartograph): exemplo de ferramenta Dart que já expõe um servidor MCP de consulta ao grafo (`dartograph mcp`).
