# Comparação com o Figma

> Nota: referências ao antigo DS interno neste plano descrevem o contexto da época. O exemplo atual fica no [playground externo](https://github.com/pablostefan/morphix-ds-playground).

**Estado:** **estacionado pelo Pablo** em 08/12/2026 (há um lembrete para decidir se implementa). Não iniciar nenhuma fase sem o ok dele. Auditado contra o código em 08/12/2026.
**Depende de:** [shared-foundation.md](shared-foundation.md) (F0). Independente do grafo e da IA.
**Doc de discussão original:** [Claude Doc](https://claude.ai/artifact/4iJSnhjPG8zkevey611bYd).

## Objetivo

Acrescentar um terceiro eixo de comparação, **Design (Figma) vs Head**, ao Base vs Head que já existe, em três camadas entregues nesta ordem:

1. Imagem do Figma lado a lado, swipe, onion e diff no Studio, e uma coluna na PR.
2. Checagem de tokens (cor, espaçamento, raio, tipografia) com lista "esperado X, renderizado Y".
3. Status por componente e gate configurável.

Fora de escopo: gerar Dart a partir do Figma, escrever no Figma, sincronizar de volta.

## Decisões já tomadas pelo Pablo

1. **MVP só informativo**, mas os **níveis de gate são configuráveis desde o início**: `figma.gate.level: off | warn | block`, com nível por categoria de token. Padrão `off`.
2. **Mapeamento por link para o component set** (ou instância) do Figma; a **story escolhe a variante/props**. Uma URL por componente, não uma por variante.
3. **O time que adota tem Dev Mode** (premissa).
4. **Subir imagens do Figma ao preview é trade-off aceito por time**; `figma.publish_images: false` desliga (mostra só o %).
5. **Ainda não há arquivo no Figma.** O passo inicial é um DS de teste no Figma espelhando o `morphix_design_system`, em três versões: alinhada, cor errada, padding errado.
6. Plano estacionado: lembrar o Pablo de decidir.

## Perguntas em aberto (para o Pablo)

| # | Pergunta | Padrão recomendado |
| --- | --- | --- |
| 1 | Posso criar o arquivo de teste no Figma (conta Pro, time Pablo Stefan) espelhando o `morphix_design_system`? | Sim, pelo MCP do Figma, no passo FG0. |
| 2 | Você gera um Personal Access Token **de um assento Dev ou Full** (escopo `file_content:read`) e cadastra como secret `FIGMA_TOKEN`? | Necessário no FG0, passo 2. Assento View/Collab não serve (ver rate limits). |
| 3 | Imagens do DS de teste podem ir ao preview público (gh-pages)? | Sim enquanto for só o DS de teste (já coberto pela decisão 4). |

## Como o código funciona hoje (auditoria)

| O que | Onde | Fato |
| --- | --- | --- |
| Link do Figma | `packages/morphix_annotations/lib/morphix_annotations.dart` | `@Morphix(figmaUrl: '...')`. Não existe parâmetro `figma:` nem nada na `@Story`. |
| Leitura da anotação | `morphix_generator.dart` (`_parseSingleStringExpression`) | Scanner de texto: só lê literais. **Não avalia** construtores como `FigmaProps(...)`. |
| Manifest | `_renderManifestJson` | `figmaUrl` por componente; stories sem args. |
| Studio | `studio/src/components/FigmaSpecPanel.tsx`, `studio/src/lib/figma.ts` | Aba Figma com iframe de embed (`figma.com/embed`), só hosts `figma.com`/`www.figma.com`. Arquivo privado pede login no navegador. |
| Captura do runner | `tools/visual-diff/src/run-diff.mjs` | Viewport fixo (`diff.viewport`, padrão 600x380), `deviceScaleFactor: 1`. |
| Tamanho do conteúdo | `packages/morphix/lib/src/ui/morphix_embed_stage.dart` | O Flutter já manda `contentWidth`/`contentHeight` na mensagem `ready` (usado no Fit do Studio). |
| Aprovação | `ci_report.dart` | Um label (`diff.approval_label`) ou `/morphix approve`. `CommentState` guarda só o resumo visual. |
| Fork | `ci_command.dart` | PR de fork não roda diff nem publica (`MX-304`). |
| Códigos | `ci_errors.dart` | `MX-3xx` já é publicação. |

### Correções ao plano original

1. **Nome e forma da anotação.** O plano usava `@Morphix(figma: ...)` e `@Story(Type, figma: FigmaProps(...))`. O gerador não avalia expressões, então: manter `figmaUrl` no `@Morphix` (já existe) e acrescentar parâmetros com **literais**: `@Story(DsButton, figmaProps: {'Variant': 'Primary', 'State': 'Disabled'})` e, opcional, `figmaNode: '12:345'` para apontar outro node. O gerador lê mapas literais de string; qualquer outra coisa vira aviso do `doctor`.
2. **"Os valores vêm dos knobs da story" precisa dos args no manifest.** A F0 adiciona `stories[].args`; o casamento é por nome de propriedade do Figma (sem diferenciar caixa) contra o nome do arg.
3. **Rate limit do Figma é bem mais duro do que o plano supunha.** GET image e GET file nodes são Tier 1: **10 req/min** num assento Full/Dev do Pro (15 no Organization, 20 no Enterprise) e **20 por mês** em assento View/Collab. O limite é do usuário dono do token. Então: token de assento Dev/Full é requisito, uma chamada por arquivo com todos os `ids`, cache por `lastModified` do arquivo, e `Retry-After` respeitado. O plano original citava só "rate limit varia".
4. **Variáveis via REST são só Enterprise** (confirmado: `GET /v1/files/:key/variables/local` é para membros Full de organizações Enterprise). A camada 2 lê `fills`, `strokes`, `cornerRadius`, `paddingX/Y`, `itemSpacing` e `style` dos nodes (disponível em qualquer plano) e usa `boundVariables` só para mostrar o nome do token quando houver.
5. **Code Connect sai do roadmap.** Exige Organization/Enterprise e não tem parser Flutter (os parsers por framework nem recebem mais atualização; só os template files). Não é base para o Morphix ler mapeamentos.
6. **Captura comparável com o Figma.** O runner hoje tira foto de um viewport fixo com DPR 1. Para o Figma, é preciso um modo de captura novo: recortar pelos bounds do componente (`contentWidth/Height`) e usar DPR igual a `figma.scale`. Sem isso o % não significa nada.
7. **Erros do Figma são `MX-6xx`**, não `MX-3xx` (colisão com publicação).
8. **Fork**: nada a fazer; o Morphix já não roda diff em fork. A seção de "cache para fork" sai.
9. **Aprovação única.** Com `gate.level: block`, o mesmo label aprova visual e Figma. O comentário diz isso explicitamente. Aprovação separada por eixo fica fora até alguém pedir.
10. **Overrides livres não são renderizáveis pela REST.** A API exporta o node como desenhado. Regra do MVP mantida: só variantes que existem como node no component set; texto diferente entra só na camada de tokens.

## Arquitetura

```mermaid
flowchart LR
  M[manifest: figmaUrl +<br/>stories.args + figmaProps] --> R[ci_figma.dart<br/>resolve node por story]
  R -->|GET /v1/files/:key/nodes<br/>1 chamada por arquivo| N[component set e variantes]
  N --> R
  R -->|GET /v1/images/:key?ids=...&scale=2<br/>1 chamada por arquivo| I[PNG do Figma<br/>cache por lastModified]
  H[Head: captura recortada<br/>DPR = figma.scale] --> P[pixelmatch<br/>tolerância própria]
  I --> P
  N --> T[camada 2: tokens<br/>fills, raio, padding, texto]
  P --> O[morphix-figma/report.json<br/>+ coluna Figma + gate]
  T --> O
```

### Resolução do node por story

1. `figmaNode` da story, se houver.
2. Senão, `figmaUrl` do componente (node-id da URL). Se o node é um `COMPONENT_SET`, escolher a variante cujas `variantProperties` casam com `figmaProps` da story, ou com os `args` da story pelo nome.
3. Sem casamento: status `no_variant`, sem imagem, com a lista de variantes disponíveis no Studio.

### Cache das imagens do Figma (desenho padrão, decidido em 08/12/2026)

Nenhuma PR baixa imagem do Figma se o design não mudou.

1. A cada build, **um** pedido barato: `GET /v1/files/:key/meta` (Tier 3: 50 req/min num assento Dev/Full do Pro e 10 req/min até num assento View) para ler a versão e o `lastModified` do arquivo.
2. O cache fica no **mesmo destino dos previews** (gh-pages ou bucket), em `figma-cache/<fileKey>/<version>/<nodeId>@<scale>.png` mais um `index.json` com a versão. É persistente, compartilhado por todas as PRs e igual em GitHub, Azure e GitLab. O cache do GitHub Actions não serve como padrão, porque é apagado após 7 dias sem uso e não existe nas outras CIs.
3. Versão igual: usa o cache, zero chamadas de imagem. Versão diferente: um `GET /v1/images` por arquivo, só com os nodes mapeados, e grava a nova pasta. Quem grava é o job da branch padrão; PR que encontra versão nova baixa, usa e também grava (a escrita é idempotente por versão).
4. `figma.cache: previews` (padrão) ou `figma.cache: repo` (opcional): no modo `repo`, `dart run morphix figma sync` salva os PNGs em `design/figma/` e abre uma PR "Design atualizado no Figma", para quem quer histórico do design no git; aí as PRs normais não chamam o Figma.
5. O status `outdated` sai do mesmo dado: versão do cache aprovada diferente da versão atual do arquivo.

### Captura do Head para o Figma

Nova opção do runner (`--capture-mode component --dpr <scale>`): espera o `ready` do Flutter, lê `contentWidth/Height`, recorta a área do componente e usa `deviceScaleFactor = figma.scale`. A comparação usa a imagem do Figma recortada pelos bounds do node (sem padding do frame). Tamanhos diferentes viram status `size_mismatch` com os dois tamanhos, sem %.

## Mudanças de schema

### `morphix.yaml`

```yaml
figma:
  enabled: false
  token_env: FIGMA_TOKEN       # PAT de assento Dev/Full, escopo file_content:read
  scale: 2
  tolerance: 0.25              # threshold do pixelmatch, bem acima do diff Base/Head (0.12)
  publish_images: true         # false: só % e tokens no preview
  cache: previews              # previews (padrão) | repo (morphix figma sync abre PR)
  only_changed: true           # só componentes alterados na PR (ou com status pior que aligned)
  gate:
    level: off                 # off | warn | block
    max_diff_percent: 8        # vale em warn/block
    tokens:                    # nível por categoria (mapa, cabe no ci_yaml.dart)
      color: block
      spacing: warn
      radius: warn
      typography: warn
```

- `level: off`: só a coluna na PR. `warn`: status neutro com a lista de divergências. `block`: falha com `MX-604` até aprovar com o label ou `/morphix approve` (aprova a PR inteira).
- Limite por componente: `@Morphix(figmaMaxDiff: 12)` (literal numérico) para um componente legado não travar a PR.

### Anotações (`morphix_annotations.dart`)

```dart
@Morphix(figmaUrl: 'https://www.figma.com/design/KEY/DS?node-id=12-345', figmaMaxDiff: 12)
class DsButton extends StatelessWidget { ... }

@Story(DsButton, figmaProps: {'Variant': 'Primary', 'State': 'Disabled'})
Widget dsButtonDisabled() => ...;
```

### Manifest

`components[].figma = { "url": "...", "fileKey": "KEY", "nodeId": "12:345", "maxDiff": 12 }` e `stories[].figmaProps`, `stories[].figmaNode` quando existirem. `figmaUrl` continua sendo emitido para o Studio atual.

### `morphix-figma/report.json`

```json
{
  "schemaVersion": 1,
  "files": { "KEY": { "lastModified": "2026-12-01T10:00:00Z", "cached": true } },
  "components": {
    "ds_button": {
      "status": "aligned | diverged | no_design | no_variant | size_mismatch | outdated | error",
      "stories": {
        "primary": {
          "nodeId": "12:346", "diffPercent": 3.2, "image": "ds_button/primary/figma.png",
          "tokens": [{ "category": "color", "property": "background", "figma": "#4F46E5", "flutter": "#4338CA", "delta": "ΔE 4.1", "level": "block" }]
        }
      }
    }
  }
}
```

`morphix-review.json` recebe `figma: { status, maxDiffPercent, tokenFindings }` por componente e `axes.figma` (contrato da F0); o `CommentState.axes.figma` permite re-gate sem rebuild.

## Arquivos a criar e alterar

| Arquivo | Mudança |
| --- | --- |
| `packages/morphix_annotations/lib/morphix_annotations.dart` | `figmaMaxDiff` no `@Morphix`; `figmaProps` e `figmaNode` na `@Story` |
| `packages/morphix/lib/src/generator/morphix_generator.dart` | Ler os parâmetros novos (mapa literal de strings, número); emitir no manifest; aviso quando não for literal |
| `packages/morphix/lib/src/generator/morphix_doctor.dart` | Validar URL do Figma, `figmaProps` e presença de `FIGMA_TOKEN` quando `figma.enabled` |
| `packages/morphix/lib/src/ci/ci_figma.dart` (novo) | Cliente REST (`HttpClient`), resolução de variante, cache em `.dart_tool/morphix/figma-cache/` e no preview da branch padrão, extração de tokens, bloco do comentário, avaliação do gate |
| `packages/morphix/lib/src/ci/ci_config.dart` | `FigmaConfig` e `FigmaGateConfig` |
| `packages/morphix/lib/src/ci/ci_errors.dart` | `MX-601..604` |
| `packages/morphix/lib/src/ci/ci_report.dart` | Coluna Figma; `evaluateGate` com eixo Figma (via F0) |
| `packages/morphix/lib/src/ci/ci_command.dart` | Etapa Figma em `_review` depois do diff visual, isolada em `try` |
| `tools/visual-diff/src/run-diff.mjs` | Modo `--capture-mode component --dpr`, e um modo `--figma-dir` que compara Head com as imagens do Figma |
| `tools/visual-diff/src/pixel-diff.mjs` | Recorte por bounds e alinhamento de tamanho |
| `studio/src/components/FigmaSpecPanel.tsx` | Estados Compare (padrão quando há imagem) e Embed (iframe atual); tabela de tokens com swatch |
| `studio/src/components/CompareToolbar.tsx` | Seletor de referência `Base \| Figma` reaproveitando os modos existentes |
| `studio/src/components/ComponentSidebar.tsx` | Ponto verde/âmbar/cinza e filtro "Divergentes do Figma" |
| `studio/src/types/morphix.ts`, `studio/src/lib/manifestLoader.ts` | Tipos e leitura de `morphix-figma/report.json` |
| `docs/ci.md` | Seção "Comparação com o Figma": token, seats, rate limit, privacidade |

## Fases

### FG0. Validação antes de implementar (2 a 3 dias, precisa das respostas 1 e 2)

| Passo | O que | Resultado esperado |
| --- | --- | --- |
| 1 | Criar no Figma o DS de teste espelhando o `morphix_design_system` (variáveis de cor/espaçamento/raio, `DsButton` com component set Primary/Secondary/Disabled, um Card), nas versões alinhada, cor errada e padding errado | URLs de component set por componente |
| 2 | Baixar os PNGs pela REST (`/v1/images`, `scale=2`) e comparar com o render do Flutter recortado | Medir o ruído de fonte/antialias e fixar `tolerance` e `max_diff_percent` padrão |
| 3 | Ler `/v1/files/:key/nodes` de uma variante | Confirmar quais propriedades de token dá para ler sem Enterprise |
| 4 | Contar as requisições de um build do playground | Confirmar que cabe em 10 req/min (Pro) com cache |

**Aceite:** um documento curto em `docs/plans/figma-validation.md` com os números medidos. Se o ruído da camada 1 for alto demais, a camada 2 (tokens) vira o MVP.

### FG1. MVP camada 1 (cerca de 1 semana)

- Anotações, manifest, `ci_figma.dart` com cache, captura recortada, % Figma vs Head, coluna na PR, modo Compare no Studio, `gate.level` lido mas só `off` exercitado.
- **Aceite:** no playground, 5 componentes mostram imagem e % no Studio; a versão "cor errada" aparece como `diverged`; uma falha de token ou rate limit vira nota `MX-601/602` e o diff Base/Head segue normal.
- **Testes:** `morphix_generator_test.dart` (parâmetros novos), `morphix_ci_test.dart` com servidor HTTP falso do Figma (429 com `Retry-After`, node ausente, cache), `pixel-diff.test.mjs` (recorte), vitest do painel.

### FG2. Camada 2, tokens (1 a 2 semanas)

- Extração de cor, raio, padding/gap e tipografia dos nodes; valores do Flutter vindos do próprio render (amostragem de pixel para cor de fundo) e, quando o grafo existir, dos tokens resolvidos.
- **Aceite:** as versões "cor errada" e "padding errado" geram a linha de token certa.

### FG3. Status, gate e filtros (1 a 2 semanas)

- `warn` e `block` por categoria; `figmaMaxDiff` por componente; status `outdated` quando o `lastModified` do arquivo mudou depois da última aprovação; filtro na sidebar.
- **Aceite:** num repo piloto, `color: block` falha a PR com `MX-604` e o label aprova.

### FG4. Cloud (só com demanda paga)

Histórico de aderência, webhooks do Figma ("frame mudou"), token gerenciado/OAuth.

## Riscos

| Risco | Mitigação |
| --- | --- |
| Rate limit (10 req/min Pro; 20/mês View) | Cache no destino dos previews checado por `GET /meta` (Tier 3): imagens só são baixadas quando a versão do arquivo muda; token Dev/Full para os downloads; `Retry-After`; falha isolada |
| Ruído de render (fonte, antialias, sombra) | Tolerância própria, medição no FG0, peso maior na camada de tokens |
| Escala e tamanho diferentes | Captura recortada com DPR igual, `size_mismatch` em vez de % enganoso |
| Frame desatualizado | Status `outdated` por `lastModified` |
| Token e design vazando | Token só como secret, Studio nunca chama a API, `publish_images: false` |
| Escopo virar "Figma to code" | Fora de escopo explícito |

## Referências e exemplos reais

- [Figma REST API, rate limits](https://developers.figma.com/docs/rest-api/rate-limits): tiers por endpoint e por tipo de assento; 429 com `Retry-After`.
- [Figma REST API, variables endpoints](https://developers.figma.com/docs/rest-api/variables-endpoints): só para membros Full de organizações Enterprise, escopo `file_variables:read`.
- [Figma Code Connect](https://github.com/figma/code-connect): React, HTML, SwiftUI, Compose, Storybook; Organization/Enterprise; sem Flutter.
- [Percy + Figma](https://www.browserstack.com/docs/percy/visual-testing-workflows/figma/overview): sobe o design, mapeia para snapshots e compara lado a lado; a largura do snapshot precisa bater com o design.
- [Sauce Labs Visual + Figma](https://docs.saucelabs.com/visual-testing/integrations/figma/): plugin exporta frames como baseline com nome de snapshot/teste; precisa de admin habilitar o plugin.
- [Applitools Figma plugin](https://applitools.com/docs/eyes/integrations/design-validation/figma-plugin): validação de design contra o app.
- [Chromatic Figma plugin](https://www.chromatic.com/features/figma-plugin): embute a story no Figma; comparação feita por pessoas.
- Leitura de mercado: os concorrentes fazem "ver junto" e baseline a partir do design; nenhum faz checagem de tokens com lista legível, e nenhum para Flutter.
