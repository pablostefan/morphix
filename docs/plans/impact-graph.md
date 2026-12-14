# Grafo de impacto

> Nota: referências ao antigo DS interno neste plano descrevem o contexto da época. O exemplo atual fica no [playground externo](https://github.com/pablostefan/morphix-ds-playground).

**Estado:** G0 feito (dartograph no-go). G1 e G1.5 implementados, pendentes de validação em PR. G2 implementado em 09/12/2026 (runner, cruzamento, Mermaid, Studio, `doctor`, docs), pendente de validação em PR (aceite no playground com mais de 40 stories). Para a IA, o próximo é A0. Auditado contra o código em 08/12/2026.
**Depende de:** [shared-foundation.md](shared-foundation.md) (F0).
**Alimenta:** [ai-pr-context.md](ai-pr-context.md) (causa da mudança e arquivos do diff).
**Doc de discussão original:** [Claude Doc](https://claude.ai/artifact/BUUoMqns7ChzVrNq6NAhmw).

## Objetivo

Quando uma PR muda um widget, um token ou o tema, dizer **quais outros componentes dependem disso**, **qual deles mudou de pixel de fato** e **por qual caminho** ("DsCard mudou 3,2% via DsButton"). E usar o mesmo grafo para rodar o diff visual só onde faz sentido em DS grandes.

## Decisões já tomadas

O Pablo ainda não decidiu nada específico deste plano (as perguntas estão abaixo). Valem as decisões gerais do projeto:

- Ferramenta ainda não lançada: sem preocupação com versionamento; `ref: main`.
- Tudo que roda no repositório do time é open source; recursos de histórico, alertas e multi-repo podem usar um backend próprio do Morphix quando necessário.
- Grafo e IA **nunca** bloqueiam a PR; o gate continua sendo o diff visual.

## Perguntas em aberto (para o Pablo)

| # | Pergunta | Padrão recomendado enquanto não houver resposta |
| --- | --- | --- |
| 1 | Usar o `dartograph` como motor no protótipo (G0) e decidir depois se migra para `package:analyzer` direto? | Sim no G0; G1 usa `package:analyzer` direto (ver "Motor"). |
| 2 | Mermaid no comentário já no MVP ou só a lista recolhida? | Só a lista no G1; Mermaid no G2. |
| 3 | Os apps consumidores ficam no mesmo monorepo do DS ou em repos separados? | Fase G3 começa por monorepo (workspace). |
| 4 | Mudança em tema/token global deve bloquear ou só avisar? | Só avisar (uma linha "mudança global em N componentes"). |
| 5 | Ajustar o `morphix-ds-playground` para o `DsCard` usar `DsButton` (caso de teste)? | Sim, é barato e dá o caso de aceite do G1. |

## Como o código funciona hoje (auditoria)

| O que | Onde | Fato |
| --- | --- | --- |
| Componente "alterado" | `packages/morphix/lib/src/ci/ci_diff.dart`, `detectChangedComponents` | Só quando muda um arquivo listado em `previewFiles`/`sourcePaths` do próprio componente, `widgets_dirs/<id>.dart`, ou o título/descrição/stories no manifest. `sourcePaths` tem um arquivo só: o da classe. |
| Quem entra no diff visual | `tools/visual-diff/src/pixel-diff.mjs`, `resolveTargetComponentIds` | `scope: all` compara tudo. `scope: auto` com **até 40 stories** (`--max-stories`) também compara tudo. Acima disso, compara os alterados pelo git; se não houver nenhum, corta **em ordem alfabética** até 40 stories. `scope: changed` compara só os alterados. |
| Limiar para quem não mudou no git | `tools/visual-diff/src/run-diff.mjs` | Componente fora da lista do git só conta como alterado acima de `indirect-min-diff-percent` (0,15%), contra 0,01% para os alterados. |
| Componentes "mudaram de pixel" | `ci_command.dart`, `_review` | Todo componente com `status: changed` no relatório entra na tabela da PR, mesmo sem arquivo alterado. |
| Gerador | `packages/morphix/lib/src/generator/morphix_generator.dart` | Scanner de texto, sem analyzer (2.830 linhas). |
| Dependências do SDK | `packages/morphix/pubspec.yaml` | `flutter`, `web`, `morphix_annotations`. O pacote é dev_dependency do app do time. |
| Exemplo deste repo | `morphix_design_system/lib/src/widgets/` | Só `DsButton` e `DsBadge`. O playground (`pablostefan/morphix-ds-playground`) tem 10 componentes e duas marcas; lá `DsCard` usa o `Card` do Material e `DsBanner` usa `TextButton`. |

### Correções ao plano original

1. **"Hoje mexer no `DsSpacing` não coloca ninguém" é verdade só para a lista do git.** Num DS com até 40 stories, o runner já compara todos os componentes e quem mudou de pixel acima de 0,15% aparece na tabela. O que falta de verdade é: (a) a **causa** ("via DsButton"), (b) componentes que dependem da mudança mas ficaram **abaixo de 0,15%** (o limiar indireto esconde mudança pequena e real), e (c) em DS com **mais de 40 stories**, o corte alfabético pode deixar de fora justamente os dependentes. O grafo resolve os três: vira atribuição de causa, permite usar o limiar direto (0,01%) para dependentes estruturais e substitui o corte alfabético por `scope: affected`.
2. **O analyzer não pode entrar em `packages/morphix`.** Esse pacote é dev_dependency do app do time; o analyzer conflita com o de `build_runner`, `freezed`, `json_serializable`, e o `dartograph` fixa `analyzer >=14.3.0 <14.6.0`. A solução segue o padrão do catálogo escondido: o CLI gera um pacote de ferramenta em `.dart_tool/morphix/graph/` com pubspec próprio e roda `dart run` nele.
3. **`consumers:` como lista de objetos não cabe no YAML do Morphix** (`ci_yaml.dart` não lê lista de mapas). Use um mapa com chave (ver schema).
4. **Mermaid não renderiza em todo lugar.** GitHub e GitLab sim; Azure DevOps em comentário de PR não é garantido. O comentário manda Mermaid só em GitHub/GitLab e lista em texto no resto.
5. **Profundidade e peso são detalhes de exibição.** O que decide o que aparece aberto é a confirmação visual, não o peso. Os pesos do plano original (1.0, 0.7, 0.49...) ficam só para ordenar.

## Arquitetura

```mermaid
flowchart LR
  subgraph CLI["morphix ci run (packages/morphix)"]
    A[arquivos alterados<br/>gitChangedFiles] --> B[ci_graph.dart<br/>roda a ferramenta]
    B --> C[símbolos alterados<br/>e dependentes]
    C --> D[scope: affected<br/>lista de componentes]
    D --> E[runner visual<br/>Node]
    E --> F[cruzamento<br/>estrutural × visual]
    F --> G[morphix-review.json<br/>+ bloco Impacto no comentário]
  end
  subgraph TOOL[".dart_tool/morphix/graph (pubspec próprio)"]
    T[morphix_graph<br/>package:analyzer] --> J[graph.json]
  end
  B -- dart run --> T
  J --> C
```

### Motor

- **G0 (protótipo):** `dartograph` como está (`dart pub global activate dartograph`, comandos `impact --changed` e `affected <git-ref>`, saída JSON). Serve para validar a ideia em 1 a 2 dias, não para produção.
- **G1 em diante:** pacote próprio `packages/morphix_graph` (Dart puro, `package:analyzer`), copiado/gerado em `.dart_tool/morphix/graph/` e executado com `dart run morphix_graph`. Motivos: precisamos de nós que o `dartograph` não conhece (widget, token, tema, story), de hash do corpo de cada declaração para o diff Base × Head, e de controle da versão do analyzer.
- O `dartograph` continua útil como referência de algoritmo e para o comando `dead` (componentes sem uso).

### Modelo do grafo

Uma aresta `A → B` quer dizer "A depende de B". O impacto de mudar B sobe pelas arestas ao contrário.

| Nó (`kind`) | Exemplo no playground | Como reconhecer |
| --- | --- | --- |
| `widget` | `DsButton`, `DsCard` | classe com `@Morphix`, ou que estende `StatelessWidget`/`StatefulWidget` dentro de `widgets_dirs` |
| `token` | `DsSpacing`, `DsRadius`, `DsBrand.aurora` | classe só com membros `static const`, ou top-level `const` |
| `theme` | `buildDsTheme`, funções com `@MorphixTheme` | função/classe anotada com `@MorphixTheme`, ou que retorna `ThemeData` |
| `story` | `dsButtonIcon`, `@Story(DsButton)`, `@Preview` | o que o gerador já lista no manifest |
| `file` | `ds_card.dart` | liga a lista de arquivos da PR aos símbolos |
| `consumer` | `LoginPage` (G3) | referência a símbolo exportado pelo DS em outro pacote |

| Aresta (`kind`) | Significado | Como detectar no AST resolvido |
| --- | --- | --- |
| `uses` | A instancia ou referencia B | `InstanceCreationExpression`, `MethodInvocation`, identificadores com elemento resolvido |
| `extends` | herança, mixin, `implements` | `ClassDeclaration` |
| `token` | A lê um membro estático de B | `PrefixedIdentifier`/`PropertyAccess` resolvendo para campo `static const` |
| `theme` | A chama `Theme.of(context)` ou extensões de tema | invocação com elemento em `ThemeData`/`Theme` |
| `story` | a story exercita A | metadados do manifest |

Casos difíceis e decisão:

- **Barrels (`export`)**: o nó é o símbolo que declara, nunca o barrel. Sem isso, o barrel liga tudo a tudo.
- **Tema e marcas**: nó `global`. Mudou, o relatório escreve uma linha "mudança global em N componentes" e **não** lista cada dependente.
- **Widget escolhido em runtime** (`Type`, `Widget Function()` de fora): aresta `uncertain: true`, mostrada recolhida.
- **Mudança que não altera a declaração** (comentário, outra classe no mesmo arquivo): o símbolo só conta como alterado se o **hash do corpo** mudou entre Base e Head.

### Página "Graph" no Studio (pedido do Pablo em 08/12/2026)

Uma página própria no Studio para ver a estrutura do design system, não só o impacto de uma PR.

- **Endereço:** `?view=graph` no Studio (o Studio guarda o estado na query string, em `studio/src/lib/urlState.ts`; um caminho `/graph` exigiria fallback de SPA no gh-pages). Entrada no `TopBar` ao lado de Compare e Catalog. `StudioView` passa a ser `'compare' | 'catalog' | 'graph'`.
- **Dados:** o `morphix-graph/graph.json` publicado com o preview da branch escolhida (por padrão a `main`). Não precisa de PR.
- **Layout em camadas, da esquerda para a direita:** tokens → tema → widgets base → widgets compostos → (G3) apps consumidores. A direção importa mais que a forma, então nada de layout de força.
- **Interação:**
  - busca por componente ou token;
  - clicar num nó destaca quem ele usa e quem usa ele (o "raio de explosão"), esmaece o resto e oferece "abrir story";
  - filtro por tipo de nó e por profundidade.
- **Sobreposição de PR:** abrindo a página a partir de uma comparação (`?view=graph&compare=1&head=<slug>`), os nós alterados ficam em destaque e os dependentes ganham cor por status visual (mudou, igual, sem story). É a mesma informação do bloco do comentário, em forma de grafo.
- **Painel de saúde:** componentes sem story (cobertura), componentes sem uso, ciclos, e os tokens mais usados. Tudo sai do mesmo `graph.json`.
- **Implementação:** SVG próprio com layout em camadas em `studio/src/lib/graphLayout.ts` (bandas por tipo de nó, profundidade por caminho mais longo dentro da banda com ciclos colapsados, ordenação por baricentro, colunas altas quebradas em subcolunas), sem dependência nova; `GraphView` carregado sob demanda (`React.lazy`), para não pesar o Studio de quem não abre a página. O grafo já tem direção natural por tipo, então um layout em camadas simples basta; React Flow + elkjs somariam centenas de kB (o elkjs é o maior) para o mesmo resultado, e 200+ nós são desenhados em SVG sem problema. Arquivos: `studio/src/components/GraphView.tsx`, `studio/src/lib/graphLayout.ts`, `studio/src/lib/manifestLoader.ts` (`fetchGraph`), `studio/src/types/morphix.ts`.
- **Fase:** G1.5, logo depois do G1 (só precisa do `graph.json`). **Aceite:** no playground, a página mostra os 10 componentes e os tokens em camadas, clicar em `DsSpacing` destaca quem consome o token, e um DS de 200 nós abre em menos de 2 s.

## Mudanças de schema

### `morphix.yaml`

```yaml
graph:
  enabled: true
  max_depth: 3            # dependentes transitivos até esta profundidade
  globals:                # símbolos tratados como "mudança global"
    - buildDsTheme
    - DsBrand
  comment_mermaid: auto   # auto (GitHub/GitLab) | always | never
  consumers:              # G3. Mapa com chave, não lista de objetos (limite do ci_yaml.dart)
    app_checkout:
      path: apps/checkout     # monorepo: caminho relativo
diff:
  scope: affected         # NOVO valor: auto | changed | all | affected
  affected_on_global: all # G2: all (padrão) | readers
```

- `scope: affected` só é aceito com `graph.enabled: true`; sem grafo (desligado ou falho), `doctor` avisa e o CI cai para `auto` com nota `MX-803` (o plano dizia `MX-801`; `MX-801` continua sendo a nota da falha da análise, quando é o caso).
- Recomendação: `affected` nas PRs e `all` no job agendado da branch padrão (o mesmo job que hoje roda o `prune`), como rede de segurança.

### `morphix-graph/graph.json` (publicado com o preview)

```json
{
  "schemaVersion": 1,
  "sha": "abc1234",
  "analyzer": "<versão do package:analyzer>",
  "package": "morphix_design_system",
  "errors": 0,
  "nodes": [
    { "id": "package:ds/src/widgets/ds_card.dart#DsCard", "kind": "widget", "name": "DsCard", "file": "lib/src/widgets/ds_card.dart", "component": "ds_card", "hash": "9f2c..." },
    { "id": "morphix:theme", "kind": "theme", "name": "Theme.of(context)", "hash": "...", "global": true }
  ],
  "edges": [
    { "from": "...#DsCard", "to": "...#DsButton", "kind": "uses", "uncertain": false },
    { "from": "...#DsCard", "to": "morphix:theme", "kind": "theme", "uncertain": false },
    { "from": "morphix:theme", "to": "...#DsTheme", "kind": "theme", "uncertain": false }
  ]
}
```

Detalhes fixados na implementação do G1 (`packages/morphix_graph/lib/src/model.dart`; tudo aditivo ao contrato acima):

- `id`: `package:<pacote>/<caminho>#<Nome>` para declarações, a URI da biblioteca para nós `file`, `morphix:theme` para o tema ambiente. `file` é relativo à raiz do pacote analisado, com `/`.
- `kind` aceita também `story` (função com `@Story`/`@Preview`, herda o `component` do widget de `@Story(Widget)`) e `symbol` (qualquer outra declaração de topo: enum, `State`, extensão, helper). A classe `State<W>` herda o `component` de `W`.
- `name`, `package` (nome do pacote analisado), `errors` (arquivos com erro de resolução: o grafo ainda serve, mas pode faltar aresta) e `global` (omitido quando `false`).
- **Tema ambiente:** o nó sintético `morphix:theme` (`global: true`) recebe uma aresta `theme` de cada declaração que chama `Theme.of`/`Theme.maybeOf`/`CupertinoTheme.of` e aponta para cada declaração `theme` do pacote. É ele que liga `DsButton` a `DsTheme`, onde o dartograph não via aresta.
- **Hash:** SHA-256 (16 hex) dos tokens da declaração, de suas anotações em diante; comentários (inclusive `///`) e espaços não contam. Nós `file` têm o hash do arquivo inteiro, mas o diff só olha declarações.
- **Barrels:** diretivas `export` não geram aresta. A referência resolve para a biblioteca que declara o símbolo, então quem importa o barrel aponta direto para a declaração e o barrel é só um nó `file` sem declarações.
- Arestas: `extends` vem de `extends`/`with`/`implements`/`on`; `token` e `theme` quando o alvo é um nó desse tipo; `uses` no resto, incluindo referências dentro de closures. Um `Type` usado como valor (`DsButton` sem construtor, `@Story(DsButton)`) dá `uncertain: true`; uma referência certa ao mesmo alvo vence. Referências em comentários de documentação (`[DsButton]`) não contam.

### Interface do `morphix_graph` (usada por `ci_graph.dart`)

```text
morphix_graph build  --root <pacote> [--include lib]... [--global Nome]...
                     [--sha <sha>] [--sdk <dart-sdk>] [--out graph.json]
morphix_graph impact --head <graph.json> [--base <graph.json>]
                     [--changed <caminho>]... [--changed-from <arquivo>]
                     [--max-depth 3] [--global Nome]... [--out impact.json]
```

- `build` precisa de `pubspec.yaml` e `.dart_tool/package_config.json` em `--root` (`flutter pub get` antes). `--include` é relativo a `--root` (padrão `lib`).
- `impact`: caminhos de `--changed`/`--changed-from` (um por linha) são **relativos à raiz do pacote analisado**, não do repositório. Com `--base`, um símbolo mudou quando foi adicionado, removido ou mudou de hash, só nos arquivos alterados (a Base publicada pode estar à frente do merge base). Sem `--base` (MX-802), toda declaração dos arquivos alterados conta como alterada (`change: "file"`).
- Dependentes sobem pelas arestas ao contrário até `--max-depth`, nunca através de um nó `global` (vira uma entrada em `globals`) nem de outro símbolo alterado (assim `via` lista só as causas mais próximas). Caminhos com aresta `uncertain` só são usados quando não há caminho certo.
- Sem `--out`, o JSON vai para o stdout; logs vão para o stderr.
- Códigos de saída: `0` sucesso, `64` argumentos errados, `65` entrada inválida (sem pubspec ou `package_config.json`, `graph.json` inválido ou com outro `schemaVersion`), `70` a análise quebrou. Qualquer código diferente de 0 vira `MX-801` no CLI.

Saída de `impact` (`impact.json`; o resumo vai para `morphix-review.json`). Desde o M1 (`ai-pr-context.md`) o `ci_command.dart` grava o arquivo em `<preview do Head>/morphix-graph/impact.json` (constante `impactFileName` em `ci_graph.dart`), publicado ao lado do `graph.json` e sem o filtro do manifest, para o `morphix_mcp` mostrar símbolos alterados e `feeders` dos globais. Arquivo ausente (preview antigo, grafo desligado ou falho) não é erro: o MCP cai para `components.<id>.impact` do `morphix-review.json`.

```json
{
  "schemaVersion": 1,
  "baseAvailable": true,
  "maxDepth": 3,
  "changed": [{ "id": "...#DsButton", "name": "DsButton", "kind": "widget", "change": "modified", "file": "lib/...", "component": "ds_button" }],
  "dependents": [{ "id": "...#DsCard", "name": "DsCard", "kind": "widget", "component": "ds_card", "depth": 1, "path": ["DsCard", "DsButton"], "via": ["...#DsButton"], "uncertain": false }],
  "globals": [{ "id": "...#DsTheme", "name": "DsTheme", "reason": "changed", "path": ["DsTheme"], "components": ["ds_badge", "ds_button", "ds_card"], "feeders": ["DsRadius", "DsSpacing"] }],
  "components": {
    "ds_button": { "role": "changed", "via": [], "path": ["DsButton"], "depth": 0 },
    "ds_card": { "role": "dependent", "via": ["ds_button"], "path": ["DsCard", "DsButton"], "depth": 1 }
  }
}
```

`change`: `added`, `modified`, `removed`, `file`. `globals[].reason`: `changed` (o próprio nó global mudou) ou `dependent` (um símbolo alterado chega nele, ex.: token lido pelo tema). `globals[].feeders` (omitido quando vazio) lista, ordenados, os nomes dos símbolos alterados não globais que chegam ao global até `max_depth`, inclusive quando o global também mudou (ex.: `DsTheme` e `DsRadius` na mesma PR); o comentário os mostra como "fed by". `components` já tem a forma de `components.<id>.impact` do `morphix-review.json` (sem `visual`, que é do G2); `uncertain: true` aparece só quando verdadeiro. Os ids de `components` saem do nome da classe (mesma regra do gerador) e podem incluir widgets que não são componentes do manifest: `ci_graph.dart` filtra pelos ids do manifest do Head.

### `morphix-review.json` (sub-objeto `impact`, contrato da F0)

```json
"impact": {
  "role": "dependent",
  "via": ["ds_button"],
  "path": ["DsCard", "DsButton"],
  "depth": 1,
  "visual": "changed"
}
```

`role`: `changed` (o próprio símbolo mudou), `dependent`, `global`. `visual`: `changed`, `same`, `unverified` (sem story), `unexpected` (mudou de pixel sem aresta: falso negativo do grafo).

## Arquivos a criar e alterar

| Arquivo | Mudança |
| --- | --- |
| `packages/morphix_graph/` (novo pacote Dart puro) | `bin/morphix_graph.dart` (CLI: `build --root <dir> --out graph.json`, `impact --base graph.json --head graph.json --changed <arquivos>`), `lib/src/extract.dart` (visitor do AST), `lib/src/model.dart`, `lib/src/impact.dart`, testes |
| `packages/morphix/lib/src/ci/ci_graph.dart` (novo) | Gera `.dart_tool/morphix/graph/pubspec.yaml` apontando para `morphix_graph` (mesmo ref do CLI), roda `dart pub get` e `dart run`, lê o resultado. Cache por hash de `pubspec.lock` + arquivos `.dart`. |
| `packages/morphix/lib/src/ci/ci_config.dart` | `GraphConfig` (`max_depth`, `globals`, `comment_mermaid`, `consumers`); valor `affected` em `diff.scope` |
| `packages/morphix/lib/src/ci/ci_command.dart` | Em `_review()`: depois de `gitChangedFiles`, chamar o grafo; somar dependentes aos `ids` passados ao runner quando `scope: affected`; passar `--direct-components` (alterados + dependentes estruturais) ao runner |
| `packages/morphix/lib/src/ci/ci_cross.dart` (novo no G2; o plano previa `ci_diff.dart`) | `crossImpact(impact, report)` que produz `visual: changed/same/unverified/unexpected`, `impactRoleOf`, `planAffectedScope` |
| `packages/morphix/lib/src/ci/ci_impact.dart` (novo) | Modelo `GraphImpact` que lê o `impact.json` da ferramenta (sem importar `morphix_graph`), bloco `<details>` "Impacto" do comentário e o diagrama Mermaid (G2) |
| `tools/visual-diff/src/pixel-diff.mjs` | `resolveTargetComponentIds` aceita `scope: 'affected'` (usa só a lista recebida, sem corte alfabético) |
| `tools/visual-diff/src/run-diff.mjs` | Novo argumento `--direct-components`: dependentes estruturais usam `min-diff-percent` em vez do limiar indireto |
| `studio/src/components/Inspector.tsx` + novo `ImpactPanel.tsx` | Aba Impact: dependentes, caminho, status visual, link para a story |
| `studio/src/components/ComponentSidebar.tsx` | Selo "via DsButton" |
| `docs/ci.md` | Seção "Grafo de impacto" e `scope: affected` |
| `.github/workflows/ds-preview.yml` | Job de checks roda também `cd packages/morphix_graph && dart test` |

## Fases

### G0. Protótipo (1 a 2 dias)

- Script `scripts/graph-prototype.sh` (não entra no CLI) que roda `dartograph impact --changed <arquivo> --format json` no playground para `ds_spacing.dart`, `ds_button.dart` e `ds_theme.dart`.
- Ajustar o playground para o `DsCard` ter uma ação com `DsButton` (pergunta 5).
- **Aceite:** a lista de dependentes bate com a leitura manual do código; anotar no plano onde o dartograph errou (barrels, tema, tokens).

#### Resultado do G0

Alvo: o repositório privado `pablostefan/morphix-ds-playground` não está acessível nesta sessão, então o protótipo rodou contra `morphix_design_system/` (DS de exemplo deste repositório). Como ele não tinha token, tema nem card, foram adicionados o mínimo necessário: `lib/src/tokens/ds_spacing.dart` (`DsSpacing`), `lib/src/theme/ds_theme.dart` (`DsTheme`) e `lib/src/widgets/surfaces/ds_card.dart` (`DsCard`, com um `DsButton` dentro e `@Morphix`, que já gera a story pelo padrão do DS). `DsButton` passou a usar `DsSpacing` no padding. Rodar o protótipo: `scripts/graph-prototype.sh [pacote]`.

**Comandos reais (dartograph 0.17.0).** As flags do plano estavam parcialmente erradas:

- `dartograph impact --changed <changes.json> --format json <package-root>`: `--changed` recebe um **arquivo JSON** com um array de caminhos relativos ao pacote (`["lib/src/tokens/ds_spacing.dart"]`), não o caminho do `.dart`. A raiz do pacote é argumento posicional obrigatório. Outras entradas: `--since <git-ref>`, `--symbol <id>`, `--before <worktree-base>`.
- `dartograph affected [--format json] <git-ref> <package-root>`: o ref vem **antes** da raiz; só nível de biblioteca (arquivo).
- Exige `flutter pub get` no pacote. Saída JSON em `impacted[]` (`id`, `kind` file/declaration, `depth`, `path` com a menor cadeia de uso), `callSites`, `tests`, `risk`, `limitations`. `--incremental <dir>` guarda cache de fatos.

**Tempo** (máquina da sessão, 3 execuções): 21,4 s a frio (resolve o SDK do Flutter) e 2,8 s e 2,8 s com o cache quente, para 10 arquivos do pacote.

**Comparação com a leitura manual (grep de imports e usos):**

| Arquivo alterado | Dependentes reais (manual) | Dartograph | Veredito |
| --- | --- | --- | --- |
| `ds_spacing.dart` (token) | `ds_button`, `ds_card`, `ds_theme`, barrel, stories do botão (via `ds_button`), teste | Os mesmos, com símbolo (`DsButton.build`, `DsCard.build`, `DsTheme.light/dark`) e profundidade 1 ou 2 | Certo |
| `ds_button.dart` (componente) | `ds_card`, `ds_button_stories`, barrel, teste | Os mesmos (`DsCard.build`, `dsButtonLongLabel`, `main` do teste) | Certo |
| `ds_theme.dart` (tema) | Todo widget que lê `Theme.of(context)`: `DsButton`, `DsBadge`, `DsCard` (e apps) | Só o barrel e o teste | **Errado (falso negativo)** |

Onde acertou e onde errou:

- **Tokens:** certo. Constantes `static const` de uma classe viram aresta de uso por símbolo; mudar `DsSpacing` aponta `DsButton.build` e `DsCard.build`, não só o arquivo.
- **Barrels:** a aresta `export` aparece como dependente de profundidade 1 (o barrel) e arrasta o teste para profundidade 2. Não é erro, mas é ruído: o barrel é "dependente de tudo" e esconde o que importa. O G1 precisa tratar barrel como passagem (resolver export para o consumidor real) e não como nó de impacto.
- **Tema:** o tema não é importado pelos widgets; ele chega por `Theme.of(context)` em tempo de execução, então não há aresta estática. É o caso que o plano já previa como nó `global`, e o dartograph não o modela. Os widgets do DS que leem `Theme.of` também não são ligados a `DsTheme`.
- **Extends:** certo. Com uma `DsIconButton extends DsButton` temporária (cópia em `/tmp`, não commitada), mudar `ds_button.dart` listou a subclasse como dependente de profundidade 1.
- **Stories geradas:** a story "Texto longo" (`@Story`) aparece; as stories geradas a partir de `@Morphix` (Primary, Secondary, ...) vivem em `.dart_tool` e não entram no grafo. O vínculo componente para story precisa vir do Morphix (catálogo), não do dartograph.
- **Granularidade:** `file-wide-seeds`: todo símbolo do arquivo é semente, não dá para isolar a declaração que mudou. O G1 precisa do hash por declaração.
- `analysis.status` veio `incomplete` em todas as execuções (limitação estática de despacho dinâmico e callbacks); o `risk.level` é heurístico e não serve ao Morphix.

**Decisão: no-go para o dartograph como motor do G1; seguir com `package:analyzer` direto** (como já previa "Motor"). A leitura estática de imports, usos, `extends` e tokens está correta e rápida, então a abordagem é válida e o algoritmo do dartograph serve de referência. Mas faltam justamente os três nós que o Morphix precisa (tema/`global`, story gerada, hash por declaração), o barrel gera ruído, a saída é de uso geral (risco, call sites) e a versão fixa de `analyzer >=14.3.0 <14.6.0` está fora do nosso controle. Usar o dartograph como oráculo de teste do G1: o grafo do `morphix_graph` precisa reproduzir esta tabela (tokens, componente, `extends`) e acrescentar o tema.

### G1. Grafo estrutural no CI (cerca de 1 semana)

- Pacote `morphix_graph` com nós `widget`, `token`, `theme`, `file` e arestas `uses`, `extends`, `token`, `theme`; hash por declaração.
- `ci_graph.dart` com ferramenta isolada em `.dart_tool/morphix/graph/` e cache.
- Diff Base × Head do grafo: símbolos com hash diferente; dependentes até `max_depth`; nós `global`.
- Bloco "Impacto" recolhido no comentário (só lista); `impact` no `morphix-review.json`; `graph.json` publicado.
- **Aceite:** no playground ajustado, uma PR que muda o padding do `DsButton` lista `DsCard` como dependente "via DsButton"; uma PR que muda `buildDsTheme` gera só a linha "mudança global". Tempo extra do CI abaixo de 60 s no playground.
- **Testes:** `packages/morphix_graph/test/` com um pacote de fixture (barrel, herança, token, tema, closure); `morphix_ci_test.dart` para o bloco do comentário e o merge no review; o app do time **não** ganha `analyzer` no `pubspec.lock` (teste que roda `init` e confere).

### G1.5. Página Graph no Studio (3 a 5 dias)

Ver "Página Graph no Studio" acima. **Testes:** vitest para `graphLayout.ts` (camadas e destaque do raio de explosão) e para `fetchGraph` devolvendo `null` em preview sem grafo.

Detalhes fixados na implementação do G1.5:

- A aresta é desenhada do lado da dependência (esquerda) para o dependente (direita).
- O raio de explosão não atravessa nós `global` por padrão (mesma regra do `morphix_graph impact`); o botão "Através do tema" liga a travessia.
- Caminho incerto só aparece quando não há caminho certo.
- No overlay da PR, `global` vence `changed`, que vence `dependent`, que vence `uncertain`.
- O dado por símbolo do `impact.json` vence o resumo por componente do `morphix-review.json`.
- O `impact.json` é normalizado ao carregar (listas ausentes viram vazias, itens sem `id` são descartados), então um arquivo malformado nunca derruba a página.
- O painel de saúde também lista componentes sem stories e componentes que só stories usam.
- O "Ajustar" nunca reduz abaixo de 0,7 de zoom (grafo largo fica alinhado à esquerda); focar um nó leva o zoom a pelo menos 1.

### G2. Cruzamento visual e `scope: affected` (cerca de 1 semana)

- `scope: affected` no runner; dependentes estruturais com limiar direto.
- Classificação `changed/same/unverified/unexpected` e a linha "mudança sem aresta" quando um componente fora do impacto mudou de pixel.
- Mermaid no comentário (GitHub/GitLab) com no máximo 15 nós: alterado em destaque, vermelho = mudou de pixel, cinza = verificado sem mudança.
- Aba Impact e selo no Studio.
- **Aceite:** no playground com mais de 40 stories (duplicar stories de teste se preciso), uma mudança em `DsSpacing` compara exatamente os componentes que usam o token, em menos tempo que `scope: all`, e o comentário separa "afetado visualmente" de "sem mudança".
- **Testes:** `tools/visual-diff/test/pixel-diff.test.mjs` para `affected`; snapshot do Mermaid; vitest para `ImpactPanel`.

Detalhes fixados na implementação do G2 (09/12/2026):

- **Runner** (`tools/visual-diff/src/pixel-diff.mjs`, `run-diff.mjs`): `--scope affected` e `--direct-components a,b,c`. Com `affected`, compara exatamente `--components` (alterados no git) + `--direct-components` + componentes adicionados ou removidos, sem teto de stories e sem corte alfabético; lista vazia é válida (nada a comparar). `--direct-components` usa `min-diff-percent` (0,01%) em vez do limiar indireto (0,15%) em qualquer escopo; em `auto` acima de 40 stories ele também entra na lista alvo, então o corte alfabético só sobra sem grafo. `changed` ignora a lista (só o git). O `report.json` ganha `scope` (aditivo). Testes: `tools/visual-diff/test/affected-scope.test.mjs`.
- **CLI** (`ci_cross.dart`, `ci_command.dart`, `_diffTargets`): a lista direta é o conjunto de impacto (`changed`, `dependent`, `global` de `impact.components`, mais os leitores de `globals[]`) somado aos alterados no git; vai ao runner sempre que o grafo rodou. Sem grafo, a linha de comando do runner é a de antes do G2.
- **Mudança global com `scope: affected`:** compara **todos** os componentes (`all`), porque o tema chega pelo `MaterialApp` a widgets que nunca chamam `Theme.of` (estilo de texto padrão, cores do Material). Configurável: `diff.affected_on_global: readers` compara só os leitores que o grafo liga ao global. Mesma linha do TurboSnap e do Nx para arquivos globais.
- **Arquivo que o grafo não vê:** com `affected`, se a PR muda `pubspec.yaml`/`pubspec.lock` ou um arquivo não Dart do pacote (imagem, fonte, JSON lido em runtime, `morphix.yaml`), compara `all`. Não contam documentação (`*.md`, `*.txt`, `LICENSE`), dotfiles, `analysis_options.yaml` e as pastas `test/`, `integration_test/`, `test_driver/`, `doc/`, `docs/`, `.github/`, `build/`, `.dart_tool/` (`isGraphBlindFile`). Arquivos fora do pacote analisado (outro pacote do monorepo via `path:`) não são vistos: o job agendado com `scope: all` é a rede de segurança.
- **Cruzamento** (`crossImpact`, `ci_cross.dart`), só quando o diff visual rodou:

| Situação | `visual` |
| --- | --- |
| No conjunto de impacto e status `changed`, `added` ou `removed` no `report.json` | `changed` |
| No conjunto de impacto, status `unchanged` com pelo menos uma story | `same` |
| No conjunto de impacto, fora do relatório (escopo, corte) ou sem story | `unverified` |
| Fora do conjunto de impacto e status `changed` | `unexpected` ("mudança sem aresta") |
| Fora do conjunto de impacto e `added`/`removed` | sem `impact` (a adição/remoção explica os pixels) |

- **Uma regra de pertinência só:** `impactRoleOf` decide se um componente está no conjunto de impacto e é usada pelo cruzamento e pela triagem do A0.5 (`ci_explain.dart`). Assim `unexpected_pixels` da triagem implica `visual: unexpected`; o contrário não vale quando a triagem acha código real nos arquivos do próprio componente (ex.: só diretivas mudaram e nenhuma declaração mudou de hash): o cruzamento diz "sem aresta", a triagem cita o literal. Os dois sinais se completam, não se contradizem.
- **`morphix-review.json`:** `components.<id>.impact.visual`; componentes `unexpected` ganham `{"role": "none", "via": [], "path": [], "depth": 0, "visual": "unexpected"}`; leitores de global sem entrada ganham `role: global`. `axes.impact` ganha `visuallyConfirmed`, `visuallySame`, `unverified`, `unexpected` (contados sobre o conjunto de impacto inteiro). Tudo aditivo, `schemaVersion` 1.
- **Bloco "Impacto" do comentário:** sem cruzamento e sem Mermaid é byte a byte o do G1. Com cruzamento: resumo `Impact (N dependents, K with pixel changes, U without a graph edge)`; primeira linha "**Pixels changed without a graph edge:**" (o sinal mais forte de regressão); depois globais (com "K with pixel changes"), "Changed:", e os dependentes em "**Visually affected (n):**", "**No visual change (n):**", "**Not compared (n):**"; dependente incerto cujo pixel mudou sobe para "Visually affected" (o pixel confirma a aresta), o resto dos incertos continua recolhido.
- **Mermaid** (`buildImpactMermaid`, `ci_impact.dart`): `graph.comment_mermaid` `auto` (GitHub e GitLab), `always`, `never`. No máximo 15 nós contando o nó "+K more"; prioridade: alterados e causas (borda grossa), mudanças sem aresta (vermelho tracejado), dependentes com pixel alterado (vermelho), globais, outros dependentes (cinza = sem mudança, tracejado = não comparado). Arestas da causa para o dependente, pontilhadas quando incertas. Ids gerados (`n0`...); rótulos com no máximo 40 caracteres e todo caractere fora de `[A-Za-z0-9 _.,:/()+-]` vira entidade numérica (`#60;`), então título nenhum fecha o rótulo, injeta comando ou fecha o bloco de código. O diagrama fica no topo do bloco e é a primeira coisa a sair quando o orçamento da F0 aperta.
- **Studio:** `studio/src/lib/impactView.ts` (`impactPanelModel` para a aba Impact do Inspector, `impactBadge` para o selo da sidebar, `visualTone`), `ImpactPanel.tsx` (aba Impact), selo na `ComponentSidebar`, textos em `pt.ts`; `ImpactRole` aceita `none`; o overlay da página Graph leva `visual: unexpected` aos nós sem mudar o status de PR deles.
- **Feito também:** casos de borda do runner (`affected-scope.test.mjs`, `cli-args.test.mjs`), `doctor` (`diff_scope` avisa `scope: affected` sem grafo; `affected_on_global` inválido é MX-102 do parser), UI do Studio e `docs/ci.md`. Aceite do plano (playground com mais de 40 stories) continua pendente de validação em PR.

### G3. Apps consumidores (depende da pergunta 3)

- Monorepo primeiro: `consumers.<nome>.path` analisado no mesmo processo.
- Depois `usage.json` exportado pelo CI de cada app (`dart run morphix graph --export-usage`) e lido pelo DS.
- Relatório de quebra de API: parâmetro de construtor removido ou renomeado entre Base e Head contra as chamadas nos consumidores.
- **Aceite:** remover um parâmetro do `DsButton` lista as chamadas que quebram nos apps configurados.

### G4. Encaixe com IA e MCP

Feito dentro de [ai-pr-context.md](ai-pr-context.md): o pacote de evidências recebe `impact`, e o MCP ganha `morphix_get_dependents(symbol)`.

## Riscos

| Risco | Efeito | Mitigação |
| --- | --- | --- |
| Conflito de versão do analyzer no app do time | `pub get` falha no CI do time | Ferramenta isolada em `.dart_tool/morphix/graph/` |
| Falso negativo (dynamic, reflexão, código gerado, `Type` em runtime) | impacto subestimado | `scope: all` agendado + linha "mudança sem aresta" |
| Tema/token global liga tudo a tudo | relatório inútil | nó `global`, uma linha |
| Análise lenta em DS grande | PR lenta | cache do grafo da branch padrão publicado com o preview; Head reanalisa só arquivos alterados e quem os importa |
| Base sem `graph.json` publicado (primeira execução) | sem diff de grafo | analisar o Base no worktree que já existe para `base_build: local`; se falhar, `MX-802` e só o Head |
| Mermaid quebra o comentário em Azure | ruído | `comment_mermaid: auto` |

## Referências e exemplos reais

- [Chromatic TurboSnap](https://www.chromatic.com/docs/turbosnap): recaptura só as stories cujo grafo de dependências (Webpack/Vite) toca os arquivos alterados; mudanças em arquivos globais (`preview.js`, `package.json` sem lockfile) recapturam tudo. Limitação que eles documentam: decide por código, não por pixel. O Morphix faz o contrário no G2 (grafo escolhe, pixel confirma).
- [Nx affected](https://nx.dev/docs/features/ci-features/affected): base/head do git + grafo de projetos; mudança no lockfile afeta tudo por padrão. Modelo para `globals` e para a regra do `pubspec.lock`.
- [dartograph](https://pub.dev/packages/dartograph) (0.17.0, MIT, `analyzer >=14.3.0 <14.6.0`): `impact`, `affected <git-ref>`, `compare`, `query`, `dead`, saída JSON/SARIF e um servidor MCP próprio. Motor do G0 e referência de algoritmo.
- [lakos](https://pub.dev/packages/lakos) (2.0.7): grafo de imports/exports Dart em DOT/JSON, ciclos e métricas. Útil para a visão de "saúde do DS", não para símbolos.
- [package:analyzer](https://pub.dev/documentation/analyzer/latest/): AST resolvido usado no G1.
- [dependency-cruiser + Mermaid em PR](https://dev.to/mh4gf/visualize-typescript-dependencies-of-changed-files-in-a-pull-request-using-127j): exemplo real de grafo Mermaid de arquivos alterados comentado na PR.
