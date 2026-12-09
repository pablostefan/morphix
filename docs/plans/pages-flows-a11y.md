# Páginas, fluxos, componentes novos e acessibilidade

**Estado:** planejado; **VO-1, VO-2 e VO-3 implementados** (09/12/2026; VO-3 = aba VoiceOver no Studio): comando `dart run morphix a11y` e eixo `a11y` na PR (diff de leitura Base × Head, gate só por regressão; ver [ci.md](../ci.md#acessibilidade-leitura-de-voiceover-morphix-a11y)), pendentes de validação numa PR real. **P2 parte 1** (`@MorphixPage`, viewport, `@MorphixHarness`; ver [pages.md](../pages.md)) e **P2b parte 1** (`provides:` gera fakes com cenários ok/empty/error/loading) também implementados (09/12/2026). Faltam `doctor --mocks`, roteador falso, HTTP com fixtures e injeção automática por Provider/GetIt/Riverpod. O resto não. Pedido do Pablo em 09/12/2026. Escrito contra o código de `main` em 09/12/2026.
**Depende de:** [shared-foundation.md](shared-foundation.md) (F0, já em `main`). Aproveita o G1 ([impact-graph.md](impact-graph.md)) e o A0/M1 ([ai-pr-context.md](ai-pr-context.md)), mas as fases P0 a P2 funcionam sem eles.
**Esforço total:** cerca de 8 a 10 semanas até P4; P5 é opcional.

## Objetivo

Hoje o Morphix entende **componentes** que já existem na Base. O Pablo quer que ele cubra, com a mesma revisão visual de PR:

1. **Componentes novos**, que não têm Base para comparar.
2. **Páginas** (telas inteiras, em vários estados).
3. **Fluxos** (sequências de telas).
4. **Acessibilidade** nos três níveis (componente, página, fluxo).
5. **Anotações** (Dart) para declarar tudo isso, e uma forma de **mockar dados e dependências** para páginas e fluxos buildarem e renderizarem no preview.

A ideia central: **página e fluxo não viram um segundo produto**. Página é um componente com `kind: page`, e fluxo é uma lista ordenada de stories. Assim diff visual, grafo, relatório, comentário, Studio e MCP passam a funcionar para eles sem pipeline novo.

## Como o código funciona hoje (o que importa aqui)

| Peça | Fato |
| --- | --- |
| Anotações | `@Morphix` (classe), `@Story(Type)` (função), `@MorphixTheme`. O gerador (`morphix_generator.dart`) é um **scanner de texto**: só lê literais, não avalia expressões. Toda anotação nova precisa caber nisso (achado 11 do [README](README.md)). |
| Stories | Geradas do construtor (`auto`) ou escritas à mão com `Widget f(BuildContext, MorphixKnobs)`. Placeholders automáticos para `Color`, `IconData`, `Widget`, `Duration` etc. e `args:` para o resto. |
| Palco | `morphix_stage_canvas.dart` aplica tema, marca, `textScale` e fundo; o tamanho vem do conteúdo (`contentWidth/Height`). O runner de diff captura num viewport fixo de 600x380, DPR 1 (achado 12). **Página precisa de viewport de aparelho.** |
| Asserts | O `ci` já gera um teste de debug no catálogo escondido (`morphix_stories_check_test.dart`) que derruba stories quebradas (MX-206). É o ponto de encaixe natural para as checagens de acessibilidade. |
| Componente novo | Existe `change: added`, mas **não há tratamento de "sem Base"**: o diff visual não tem o que comparar e o comentário não diz o que revisar. |
| Acessibilidade | Nada. Só o knob `textScale` no Studio. |
| Dependências | A story constrói o widget direto. Qualquer coisa vinda de `Provider`, `Bloc`, `GetIt`, `Navigator`, HTTP ou plugin precisa existir na hora; **o catálogo é Flutter Web**, então plugin sem suporte web ou `dart:io` quebra o build inteiro. |

## Modelo

```mermaid
flowchart LR
  C[Componente<br/>kind: component] --> P[Página<br/>kind: page<br/>stories = estados]
  P --> F[Fluxo<br/>passos = story de uma página]
  C -.-> A[Eixo a11y]
  P -.-> A
  F -.-> A
  H[Harness<br/>providers, rota, tema] --> P
```

- **Página:** `@Morphix` com `kind: page` (ou atalho `@MorphixPage`). As stories são **estados**: carregando, vazio, erro, preenchido, longo demais. É o que mais quebra em produção e o que o pixel diff pega bem.
- **Fluxo:** `@MorphixFlow('Checkout', steps: ['cart_page/filled', 'address_page/empty', ...])`. Os passos são **strings** `<id da página>/<id da story>` (o scanner não avalia expressões). O `doctor` valida que cada passo existe.
- **Harness:** uma função `@MorphixHarness()` que envolve todas as stories com o que o app precisa (tema, localização, providers, roteador falso). Pode haver um por pacote e um por página (`@MorphixPage(harness: 'checkout')`).
- **Contratos (só aditivos, `schemaVersion` continua 1):** `components[].kind`, `components[].viewport`, `flows[]` no manifest; eixo `a11y` e bloco `flows` no `morphix-review.json`; `semantics.json` por story ao lado do `report.json`. O Studio trata ausência como "desligado".
- **Grafo:** novos tipos de nó `page` e `flow`, com `flow → page → widget`. "Mudou `DsButton`" passa a dizer "afeta 2 passos do fluxo Checkout".

## Fases

Cada fase tem aceite próprio e pode ser entregue sozinha. P1 e P2 são independentes (worktrees em paralelo). Modelo por tarefa segue [execution.md](execution.md): **O** decide contratos e revisa, **S** implementa, **H** procura e documenta.

### P0. Componentes novos, sem Base (2 a 3 dias)

- Novo status por componente: `change: added` com `visual.status: new` (hoje cai em "sem diff" ou some). O runner captura só o Head.
- Comentário: seção **"Novos componentes"** com miniatura do Head em Light/Dark, número de stories e o resultado das checagens automáticas (a11y de P1, overflow, assert de stories). Mensagem clara: "sem Base, precisa de olhar humano".
- Gate: **aviso**, não bloqueio. `diff.new_component_gate: off|warn|block` (padrão `warn`). Aprovar (`label` ou `/morphix approve`) vale como aceite; no merge, a `main` publicada vira a Base.
- Studio: aba Compare mostra o Head sozinho com selo "Novo", sem swipe/diff.
- Aceite: PR que adiciona um componente no playground gera a seção, não quebra o `ci` e não bloqueia por padrão. **O** contrato, **S** implementação, **H** docs.

### P1. Acessibilidade de componente (cerca de 1 semana)

Tudo **determinístico, sem IA e sem navegador**: roda no teste de debug que o `ci` já gera, por story × tema (Light/Dark) × `textScale` (1,0 e 2,0).

| Checagem | Como | Pega |
| --- | --- | --- |
| Área de toque | `androidTapTargetGuideline` / `iOSTapTargetGuideline` (`meetsGuideline`) | botão de 32dp |
| Rótulo | `labeledTapTargetGuideline` | `IconButton` sem tooltip/label |
| Contraste de texto | `textContrastGuideline` | cinza claro no fundo branco |
| Overflow em fonte grande | captura `RenderFlex overflowed` com `textScale: 2.0` | texto cortado |
| **Árvore semântica** | grava `semantics.json` por story (rótulo, papel, flags, ações, ordem) | regressão que pixel não vê |

- **Diff semântico Base × Head:** "o botão 'Pagar' perdeu o rótulo", "novo nó sem rótulo". É o diferencial: Chromatic e Widgetbook não têm.
- **Gate por regressão, não por total.** O padrão é `a11y.gate.level: warn`; `block` só barra **violações novas em relação à Base**, para um DS legado não afogar a primeira PR. Violação conhecida sai da conta com supressão justificada: `@Morphix(a11y: MorphixA11y(ignore: ['tap_target'], reason: 'link inline'))` (o `reason` é obrigatório e aparece no comentário).
- **Studio:** aba **A11y** no Inspector (lista de achados + árvore semântica) e depois overlay com caixas e ordem de foco sobre o preview; filtro de daltonismo (SVG/CSS sobre o iframe, barato).
- Config: bloco `a11y:` no `morphix.yaml` (`enabled`, `gate.level`, `text_scales`, `checks`), desligado por padrão como os outros eixos. Faixa de códigos nova **MX-9xx**.
- Aceite: no playground, um botão de 32dp e um ícone sem rótulo viram achados na PR; remover o rótulo de um botão aparece no diff semântico. **O** contrato do `semantics.json` e do eixo, **S** checagens e Studio, **H** `docs/ci.md`.

### P1-VO. Foco em VoiceOver (prioridade do Pablo, 09/12)

O Pablo quer começar pelo leitor de tela. O Morphix **não roda o VoiceOver**; ele **simula a leitura** a partir da árvore semântica do Flutter, que é a mesma fonte que o VoiceOver usa no iOS. Isso pega a maior parte dos erros de rótulo e de ordem sem aparelho.

**O que se gera por story** (no teste de debug do `ci`, via `SemanticsController` e `simulatedAccessibilityTraversal()` do `flutter_test`):

| Saída | Conteúdo |
| --- | --- |
| `semantics.json` | Lista na **ordem de travessia** do leitor: rótulo, valor, dica, flags (botão, campo, cabeçalho, selecionado, desabilitado), ações e retângulo na tela. |
| **Roteiro de leitura** | Texto no estilo do VoiceOver, um item por linha: "Pagar, botão", "E-mail, campo de texto, vazio", "Termos, cabeçalho". Mapa de flags para o falado em iOS, em PT-BR e EN. É uma **aproximação**, e o doc diz isso. |
| Achados | Veja a tabela abaixo. |

**Checagens de VoiceOver (determinísticas):**

| Código | Achado | Exemplo |
| --- | --- | --- |
| rótulo ausente | Elemento tocável ou campo sem rótulo | `IconButton` sem `tooltip`; VoiceOver lê só "botão" |
| imagem sem decisão | Imagem sem rótulo e sem `excludeSemantics` | Ícone decorativo sendo lido |
| rótulo redundante | Rótulo repete o papel ("Botão Pagar") | VoiceOver diria "Botão Pagar, botão" |
| rótulo duplicado | Vários elementos com o mesmo rótulo na tela | Lista de "Editar" sem contexto |
| ordem de leitura | Travessia foge da ordem visual (cima→baixo, esquerda→direita; direita→esquerda em RTL) | Rodapé lido antes do título |
| agrupamento | Item de lista lido em 4 paradas em vez de 1 | Card com título, preço e botão soltos |
| estrutura | Página sem cabeçalho, ou sem título de rota (`namesRoute`); cabeçalhos sem hierarquia | Tela que o usuário não consegue navegar por rotor |
| estado | Selecionado, desabilitado, marcado e valor não expostos | Toggle que não diz se está ligado |
| área de toque | Menor que 44x44 pt no iOS | Botão de fechar de 28 pt |
| fonte grande | Em `textScale` 2,0, texto cortado ou elemento fora da tela | "Larger Text" do iOS |

**Diff de leitura Base × Head:** o roteiro vai para o comentário da PR e para o Studio como diff de texto ("− Pagar, botão / + Botão, sem rótulo"). Para o revisor é a forma mais clara de ver regressão de VoiceOver, que o pixel diff não enxerga.

**Studio:** aba **VoiceOver** no Inspector com o roteiro numerado e, ao passar o mouse, a caixa do elemento destacada no preview, com o número da ordem de leitura sobre cada elemento.

**O que continua precisando de aparelho:** gestos e rotor, verbosidade das dicas, entonação, foco inicial ao abrir a tela, anúncios (`liveRegion`) e o comportamento real de widgets customizados. Entra um **checklist de teste manual** gerado por página no comentário ("abra no aparelho e confirme: foco inicial em 'Endereço'"), sem prometer certificação.

**Dá para implementar já, sem PR real:** tudo acima roda localmente e no CI do repositório com o DS de exemplo. Primeira fatia (**VO-1**, cerca de 3 a 4 dias): gerar `semantics.json` + roteiro + as checagens de rótulo, ordem, toque e fonte grande, via um comando `dart run morphix a11y` que imprime o relatório; ainda **sem** gate, comentário ou Studio. Segunda fatia (**VO-2**, 3 a 4 dias): eixo `a11y` no `morphix-review.json`, diff de leitura Base × Head no comentário e gate por regressão. Terceira (**VO-3**, 3 a 4 dias): aba VoiceOver no Studio. A validação com PR real vem depois, como nos outros planos.

### P2. Páginas e harness (1 a 1,5 semana)

- `@MorphixPage` (ou `kind: page`), `viewport:` com presets (`phone` 390x844, `tablet`, `desktop`) e `defaultDark`. O runner passa a capturar **viewport de aparelho, DPR 2, tela inteira** quando `kind: page` (usa o modo de captura por bounds do achado 12 como base).
- `@MorphixHarness()`: função `Widget harness(BuildContext, Widget child)`. Receitas prontas em `docs/pages.md`: `Bloc`/`Cubit` com estado fixo (`BlocProvider.value`), `ProviderScope(overrides)`, `Provider`, localização e tema.
- **Roteador falso** em `morphix` (genérico, sem depender de `go_router`): `Navigator` que, ao navegar, mostra "→ /rota (mock)" em vez de abrir a tela. Receita opcional para `GoRouter`.
- **Estados como knob:** quando a página recebe uma `sealed class` de estado, o gerador oferece as variantes como stories (`loading`, `empty`, `error`). Na primeira versão, o time escreve as stories à mão com `@Story`; a geração automática fica como melhoria.
- A11y de página: ordem de foco, títulos (`header`), semântica duplicada, tamanho de toque e rótulos na tela inteira, em 2 tamanhos de viewport.
- `morphix doctor --mocks`: usa a ferramenta do grafo (`package:analyzer`, já isolada em `.dart_tool/morphix/graph/`) para listar **dependências difíceis de mockar** no fecho da página: `getIt<X>()`, `Image.network`, `http`, `Platform`, `DateTime.now()`, plugins sem suporte web. Saída: "LoginPage lê `getIt<AuthRepo>()`: registre um fake no harness".
- Aceite: 3 páginas do playground (login, lista, checkout) com 3 estados cada, buildando no CI e com diff por estado. **O** contrato de `kind`/`viewport`/harness, **S** captura, receitas e doctor, **H** docs.

### P2b. Mocks gerados a partir da declaração (1,5 a 2 semanas)

Pedido do Pablo em 09/12: se o time declara que a página tem uma API ou uma dependência, o Morphix **gera os mocks** em vez de exigir que o time escreva cada fake. Vale para o que o time declara; o que ele não declara continua pedindo harness (P2).

**Declaração (strings, porque o scanner não avalia expressões):**

```dart
@MorphixPage(provides: ['AuthRepository', 'CartApi'])
class CheckoutPage extends StatelessWidget { ... }
```

Também vale um bloco `mocks:` no `morphix.yaml` para o que é global (`http: { base_url: https://api.exemplo.com, fixtures: morphix_mocks/ }`). O `doctor --mocks` (P2) **sugere** a declaração ("CheckoutPage usa `AuthRepository`: adicione em `provides`") e pode escrevê-la com `--fix`.

**O que é gerado**, na ferramenta isolada com `package:analyzer` (a do grafo), dentro do catálogo escondido, nunca no repositório do time:

| Dependência declarada | Mock gerado | Como as respostas são escolhidas |
| --- | --- | --- |
| Classe abstrata ou interface (`AuthRepository`) | `FakeAuthRepository implements AuthRepository` | Cada método devolve um valor pelo **tipo de retorno**, com o mesmo `placeholderForType` que o gerador já usa nos construtores: `String` vira texto de exemplo, `List<T>` vira 3 itens, modelo vira o construtor com placeholders, `Future<T>` completa com `T`, `Stream<T>` emite um evento, `void` não faz nada. Determinístico (semente fixa). |
| Cliente HTTP (`http`, `dio`) | `MockClient` (`package:http/testing`, funciona na web) ou adaptador do `dio` | Fixtures JSON em `morphix_mocks/` por `METHOD /caminho`; sem fixture, o JSON é inferido do `fromJson` do modelo que o código espera. Fase seguinte: ler OpenAPI (`mocks.openapi: openapi.yaml`). |
| Bloc/Cubit (`CheckoutBloc`) | Cubit falso com estado fixo | Um estado por story. |

**Estados de graça:** cada fake nasce com quatro **cenários**, `ok`, `empty`, `error` e `loading` (a chamada nunca completa, a captura congela). A página ganha as stories `loading`, `empty` e `error` sem o time escrever nada; é a melhor parte do plano, porque é exatamente o que mais quebra em produção.

**Como o fake chega na página** (o Morphix só gera a injeção para o jeito que o código usa, detectado pelo grafo):

1. Parâmetro de construtor: automático, sem harness.
2. `Provider`/`BlocProvider`: o harness gerado envolve a página com `Provider<AuthRepository>.value(...)`.
3. `GetIt`: o harness gerado registra o fake (`getIt.registerSingleton<AuthRepository>(...)`) e reseta entre stories.
4. Riverpod: precisa do símbolo do provider, então o time o nomeia (`provides: ['authRepositoryProvider']`) e o harness usa `overrideWithValue`.

**Limites, ditos de frente:**

- Mocks servem para **aparência**, não para comportamento: não testam a lógica de negócio e o dado de exemplo pode esconder um caso real. O time pode trocar qualquer fake gerado por um seu (`@MorphixMock` numa classe própria tem prioridade).
- Não dá para mockar **chamadas estáticas** (`Firebase.instance`, `Platform`), singletons sem interface nem plugin sem suporte web; esses caem no P4 (stubs por `dependency_overrides`) ou pedem uma costura no código. O `doctor --mocks` diz qual é qual.
- Interfaces com genéricos complexos, tipos privados e `sealed` podem falhar na geração: nesse caso o Morphix avisa com código `MX-8xx` e a página fica sem preview, **sem derrubar as outras**.
- Aceite: no playground, `CheckoutPage` com `provides: ['CartApi']` gera 4 stories (`ok`, `empty`, `error`, `loading`) sem nenhum fake escrito à mão, e um endpoint HTTP responde pela fixture.

### P3. Fluxos estáticos (cerca de 1 semana)

- `@MorphixFlow('Checkout', steps: [...])`, manifest `flows[]`, validação no `doctor`.
- Diff: cada passo é uma story, então o runner **reaproveita o diff existente**; o novo é o agregado do fluxo ("2 de 5 passos mudaram") no `morphix-review.json` e no comentário.
- Studio: visão `?view=flow` com **filmstrip** (todos os passos lado a lado, Base × Head), passos que mudaram destacados e atalhos de teclado para andar entre eles.
- Grafo: nós `flow`/`page` (ver Modelo); "afeta o fluxo Checkout, passos 2 e 4" no bloco de impacto.
- A11y de fluxo (ainda sem navegação real): **roteiro de leitura** por passo, gerado da árvore semântica ("Botão Voltar. Título: Endereço. Campo CEP...") e comparado Base × Head; checagem de que **todo passo tem título** e foco inicial definido; contraste/toque agregados por fluxo.
- MCP/IA: `morphix_get_flow` no `morphix_mcp`; o A0 passa a explicar páginas e fluxos com a mesma regra (só narra fatos calculados).
- Aceite: fluxo de 4 passos no playground; mudar `DsButton` mostra os passos afetados; remover o título de uma página aparece como achado de fluxo.

### P4. Mocks avançados (1 a 2 semanas, só sob demanda)

Para quando a receita "harness + costura no código" não basta:

- **`dependency_overrides` no catálogo escondido.** O catálogo é um pacote gerado com pubspec próprio, então dá para trocar um plugin por um stub **sem tocar no app do time** (`morphix.yaml`: `mocks: { firebase_core: morphix_stubs }`). Pacote `morphix_stubs` com os plugins mais comuns (`firebase_*`, `shared_preferences`, `path_provider`, `package_info_plus`).
- **Determinismo:** relógio fixo (`withClock` quando o time usa `package:clock`), imagens de rede trocadas por placeholder por um `ImageProvider` de harness, animações e `Ticker` congelados, sinal `settled` no `ready` do palco (o runner espera antes de capturar; spinner infinito passa a ter `freeze: true`).
- **Isolamento de estado global:** reset de singletons entre stories via hook do harness; cada story já roda em URL própria no CI, o que ajuda.
- Aceite: um app do playground com um plugin sem suporte web e um `getIt` buildando sem mudar o código do app.

### P5. Fluxo interativo (opcional, depois da validação)

- O runner (Playwright) **anda pelo app** com um roteiro (`tap: 'Continuar'`, `fill: ...`), usando a **árvore de acessibilidade** como seletor (Flutter Web expõe semântica quando habilitada). Cada passo vira captura.
- A11y real de fluxo: **caminho só com teclado** (Tab/Enter chega ao fim?), ordem de foco e anúncios (`liveRegion`).
- Risco alto de manutenção (roteiro quebra com a UI). Só entra com demanda real de time.

## Riscos

| # | Risco | Impacto | Mitigação |
| --- | --- | --- | --- |
| 1 | **Página puxa dependência que não compila para web** (plugin, `dart:io`, `Firebase.initializeApp`) e derruba o build de todo o catálogo | Alto | `doctor --mocks` (P2) avisa antes; stubs por `dependency_overrides` (P4); falha de uma página não pode derrubar as outras (isolar por import condicional no catálogo gerado). |
| 2 | **Não determinismo** (spinner, relógio, imagem de rede, random) gera falso positivo no diff | Alto | `settled` + congelar animações + placeholders (P4); limiar atual de 0,01% a 0,15% segue valendo. |
| 3 | **Ruído de acessibilidade:** as guidelines do Flutter erram em contraste sobre gradiente/imagem e em links inline pequenos | Médio | Gate por regressão contra a Base; supressão com `reason` obrigatório; `warn` por padrão. |
| 4 | **Limite do que prometemos:** o Morphix checa a árvore semântica do Flutter e as guidelines, **não** o leitor de tela real (TalkBack, VoiceOver) nem certifica WCAG | Médio (expectativa) | Dizer isso na doc e no comentário ("não substitui teste manual"); nunca usar a palavra "conforme". |
| 5 | **Explosão de capturas** (estados × Light/Dark × aparelhos × textScale) | Médio | Checagens de a11y rodam no teste Flutter (sem navegador, barato); pixel só em Light/Dark e 1 viewport por padrão; `diff.max_stories` e `scope: affected` continuam valendo. |
| 6 | **Scanner de texto não avalia expressões** | Médio | Passos de fluxo e harness por string/nome; nada de listas de `Type` ou construtores; `doctor` valida. |
| 7 | **Comentário e relatório crescem** (fluxos com muitos passos, achados de a11y) | Médio | Orçamento de 60 mil caracteres da F0; fluxo e a11y em `<details>` recolhidos, detalhe em arquivo publicado. |
| 8 | **Estado global vaza entre stories** (singletons, `GetIt`, estáticos) | Médio | Hook de reset no harness; no CI cada story roda isolada. |
| 9 | **Studio já publicado quebra** com campos novos | Baixo | Só campos opcionais aditivos; `schemaVersion` fica 1 (achado 4). |
| 10 | **Roteiro de fluxo interativo frágil** | Alto (só P5) | Fica fora do caminho crítico; só com demanda. |

## Decisões que dependem do Pablo

Enquanto não houver resposta, vale o padrão recomendado.

| # | Pergunta | Padrão recomendado |
| --- | --- | --- |
| 1 | Página é um **componente com `kind: page`** (reaproveita todo o pipeline) ou uma entidade separada no manifest? | `kind: page`. |
| 2 | Fluxo v1 é um **storyboard de estados** (sem navegação real), deixando o interativo para o P5? | Sim. |
| 3 | O gate de acessibilidade começa em `warn` e só `block` **em regressão vs Base**? | Sim. |
| 4 | Componente **novo** (sem Base) bloqueia a PR ou só avisa? | Só avisa; o label de aprovação continua valendo. |
| 5 | Mocks: **harness + costuras** (P2), depois **mocks gerados a partir de `provides`** (P2b); stubs de plugin (P4) só se um time pedir? | Sim. |
| 5b | O fake gerado devolve dados de exemplo pelo tipo, com cenários `ok/empty/error/loading` automáticos; aceitar que isso mostra aparência e não comportamento? | **Decidido pelo Pablo (09/12): sim.** |
| 6 | Qual gerenciador de estado/DI os apps de vocês usam (Bloc, Riverpod, Provider, GetIt)? Define quais receitas de harness escrever primeiro. | **Parcial (09/12): Bloc é o principal; o Pablo vai conferir as outras opções.** Bloc primeiro (Cubit/Bloc falso com estado fixo e `BlocProvider.value`), depois Provider, GetIt e Riverpod. |
| 7 | Por "annotations" você quis dizer **anotações Dart** (`@MorphixPage`, `@MorphixFlow`, `@MorphixHarness`, `a11y:` na `@Morphix`), como está aqui, ou também **anotações de revisão** dos revisores sobre o preview no Studio? | Anotações Dart; comentários de revisão ficam fora deste plano. |
| 8 | Aceitar a promessa limitada de acessibilidade (árvore semântica e guidelines, sem leitor de tela real)? | Sim. |

## Ordem sugerida

P0 → P1 em paralelo com P2 → P2b → P3 → P4 sob demanda → P5 só com demanda. A11y de componente (P1) entrega valor mesmo se páginas e fluxos demorarem, e o harness (P2) é pré-requisito de qualquer página real.
