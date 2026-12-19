# Páginas e harness

Uma **página** é um componente do tipo `page`: tela inteira, desenhada num aparelho de tamanho fixo, com as stories sendo os **estados** da tela (carregando, vazio, erro, preenchido). Plano: [pages-flows-a11y.md](plans/pages-flows-a11y.md), fase P2.

Para usar serviços simulados no construtor ou na árvore de widgets, consulte [Dependências nas prévias](preview-dependencies.md).

## `@MorphixPage`

```dart
/// Tela de checkout.
@MorphixPage(viewport: 'phone', harness: 'checkout')
class CheckoutPage extends StatelessWidget {
  const CheckoutPage({required this.state, super.key});
  final CheckoutState state;
  ...
}

@Story(CheckoutPage, name: 'Vazio')
Widget checkoutEmpty(BuildContext context) =>
    const CheckoutPage(state: CheckoutState.empty());
```

Aceita os mesmos argumentos de `@Morphix` (`args`, `skipStories`, `tags`...) e mais dois:

| Argumento | Valores | Padrão |
| --- | --- | --- |
| `viewport` | `'phone'` (390x844), `'tablet'` (820x1180), `'desktop'` (1280x800) ou `'LARGURAxALTURA'` (`'320x640'`) | `'phone'` |
| `harness` | nome de um `@MorphixHarness` | o harness sem nome, se existir |

`@Morphix(viewport: ..., kind: 'page')` faz o mesmo; `@MorphixPage` é o atalho. Um `@Morphix` comum continua sendo componente: o tamanho vem do conteúdo.

O que muda para uma página:

- O palco desenha a story numa superfície do tamanho do aparelho, com `MediaQuery.size` igual ao viewport, para `Scaffold`, `LayoutBuilder` e `MediaQuery.of(context).size` se comportarem como no aparelho.
- O diff visual (`tools/visual-diff`) abre o navegador no viewport da página, então a captura é a tela inteira. Componentes seguem no viewport padrão (600x380).
- O manifesto ganha `kind: "page"` e `viewport: {width, height}` (só nas páginas; o Studio ignora o que não conhece).

Limite desta fatia: a captura continua com DPR 1 (a de página em DPR 2 vem depois).

## Valores do construtor com `args`

Em `@Morphix` e `@MorphixPage`, informe apenas os argumentos que deseja definir. Para uma página com os parâmetros `int cents`, `String? note` e `CartMode mode`, por exemplo, use dados fictícios como estes.

```dart
@MorphixPage(
  args: {'cents': 12500, 'note': null, 'mode': CartMode.full},
  provides: ['CartApi'],
)
```

- Omitir `note` preserva o padrão do construtor. Informar `null` explicitamente passa o valor nulo, inclusive nas stories com controles.
- As respostas de `CartApi` variam entre `ok`, `empty`, `error` e `loading` com a mesma base de argumentos. As variantes automáticas de enum continuam disponíveis separadamente. Alterar um controle durante a exploração só muda aquela prévia.
- Use um mapa literal com chaves de texto únicas. A geração rejeita entradas que não consegue ler, parâmetros desconhecidos e tipos incompatíveis para literais escalares simples reconhecidos. O compilador Dart verifica expressões como referências a constantes. Evite dados privados nos exemplos, pois valores podem aparecer no manifesto e no código gerado.
- Se o valor vier de um Cubit ou repositório, configure a resposta na [montagem de teste](capture.md). `args` configura o construtor do widget. Uma função `@Story` manual controla os valores que passa ao seu próprio widget.

## Comparar telas de um fluxo

Marque a página com `morphix:flow` e desative a story automática. A primeira
story abre o fluxo em **Navegar**. As demais aparecem no seletor **Por etapa**,
na ordem em que foram declaradas.

```dart
@MorphixPage(tags: ['morphix:flow'], auto: false)
class CheckoutFlow extends StatefulWidget {
  // Construtores com um estado inicial definido para cada tela.
}

@Story(CheckoutFlow, name: 'Navegar')
Widget navigate(BuildContext context) =>
    const CheckoutFlow(key: ValueKey('navigate'));

@Story(CheckoutFlow, name: 'Carrinho')
Widget cart(BuildContext context) =>
    const CheckoutFlow.cart(key: ValueKey('cart'));

@Story(CheckoutFlow, name: 'Entrega')
Widget delivery(BuildContext context) =>
    const CheckoutFlow.delivery(key: ValueKey('delivery'));
```

Use dados previsíveis e chaves distintas para que a troca de etapa recrie
o estado da tela. O Studio abre a etapa escolhida em **Antes** e **Depois**
e guarda a seleção no parâmetro `story` do link. Mantenha os nomes estáveis
entre versões, pois o Studio associa as telas pelo ID gerado a partir do nome.
Se uma etapa foi adicionada ou removida, o Studio mostra apenas a versão
disponível. Um fluxo inteiramente novo também fica sem comparação até existir
uma versão anterior.

## `@MorphixHarness`

Uma função `Widget f(BuildContext context, Widget child)` que envolve cada story com o que o app oferece em volta da tela: providers, localização, tema, roteador falso.

```dart
// Sem nome: envolve toda @MorphixPage.
@MorphixHarness()
Widget appHarness(BuildContext context, Widget child) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  home: child,
);

// Com nome: só quem pede com harness: 'checkout'.
@MorphixHarness(name: 'checkout')
Widget checkoutHarness(BuildContext context, Widget child) =>
    BlocProvider<CheckoutCubit>.value(value: FakeCheckoutCubit(), child: child);
```

Regras:

- No máximo **um** harness sem nome e um por nome; repetir é erro na geração.
- Um harness sem nome vale só para páginas. Um componente comum só recebe harness se pedir pelo nome (`@Morphix(harness: 'x')`).
- Pedir um nome que não existe, ou um `viewport` inválido, para a geração com a mensagem dizendo qual classe.
- O harness envolve a story onde ela é criada, então vale para o palco, a galeria, o teste de stories, o fuzz de knobs e a leitura de VoiceOver.

## Receitas

- **Bloc/Cubit com estado fixo:** `BlocProvider.value(value: FakeCubit(state), child: child)`, com o fake criado no harness e o estado escolhido por story.
- **Provider:** `Provider<AuthRepository>.value(value: FakeAuthRepository(), child: child)`.
- **GetIt:** registre o fake dentro do harness antes de devolver `child` (e reset entre stories).
- **Roteador:** envolva com um `MaterialApp(home: child)`; navegação real abre a tela real, então para "→ /rota (mock)" use um `onGenerateRoute` que devolve um `Placeholder`.

## O que ainda não existe

`doctor --mocks` (listar dependências difíceis de mockar), o roteador falso pronto no pacote e a geração automática de stories a partir de uma `sealed class` de estado. Estão no plano.

## Mocks gerados: `provides`

Declare as dependências da página (strings, porque o scanner não avalia expressões) e o Morphix escreve um fake de cada uma, no catálogo escondido, nunca no seu repositório:

```dart
@MorphixPage(provides: ['CartApi'])
class CartPage extends StatelessWidget {
  const CartPage({required this.api, super.key});
  final CartApi api;
}
```

- A página ganha as stories **Ok**, **Vazio**, **Erro** e **Carregando** (`ok`, `empty`, `error`, `loading`), sem escrever fake nenhum.
- O fake implementa a interface e responde pelo **tipo de retorno**: `String` vira texto de exemplo, `List<T>` vira 3 itens (vazia no cenário Vazio), `Future<T>` completa com `T` (falha no Erro, nunca completa no Carregando), `Stream<T>` emite um valor, modelos são montados pelo construtor com valores de exemplo, `T?` vira `null` no Vazio.
- **Construtor:** um parâmetro cujo tipo está em `provides` recebe o fake sozinho, sem harness.
- **Provider, Bloc, GetIt, Riverpod:** no `@MorphixHarness`, leia o fake com `morphixMock<CartApi>(context)` e injete do jeito do app:

```dart
@MorphixHarness()
Widget appHarness(BuildContext context, Widget child) =>
    RepositoryProvider<CartApi>.value(value: morphixMock<CartApi>(context), child: child);
```

Quem escreve o fake é a ferramenta `morphix_graph mocks` (analyzer), isolada em `.dart_tool/morphix/graph/`, a mesma do grafo de impacto. Ela roda quando o catálogo é gerado.

Limites:

- A classe de `provides` precisa estar **no pacote da página** (é lá que a ferramenta procura) e o pacote precisa de `pub get` feito.
- Setters, operadores e métodos genéricos não são gerados: chamar um deles lança `UnimplementedError`, e a ferramenta avisa quais.
- Os fakes servem para **aparência**, não para comportamento.
- Ainda não existem: cliente HTTP com fixtures, injeção automática por Provider/GetIt/Riverpod e `doctor --mocks` (continuam no plano, P2b).
