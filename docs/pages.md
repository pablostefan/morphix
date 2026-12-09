# Páginas e harness

Uma **página** é um componente do tipo `page`: tela inteira, desenhada num aparelho de tamanho fixo, com as stories sendo os **estados** da tela (carregando, vazio, erro, preenchido). Plano: [pages-flows-a11y.md](plans/pages-flows-a11y.md), fase P2.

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

`doctor --mocks` (listar dependências difíceis de mockar) e a geração de fakes a partir de `provides:` (P2b), o roteador falso pronto no pacote e a geração automática de stories a partir de uma `sealed class` de estado. Estão no plano.
