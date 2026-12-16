# Dependências nas prévias

`provides` gera fakes para tipos declarados e fornece automaticamente os parâmetros do construtor. Para dependências lidas pela árvore de widgets, `inject` permite conectar esses fakes a adaptadores de escopo escolhidos pelo projeto. O recurso é opt-in e não adiciona dependências ao Morphix.

Exemplo usando Provider (dependência do próprio aplicativo):

```dart
import 'package:flutter/widgets.dart';
import 'package:morphix_annotations/morphix_annotations.dart';
import 'package:provider/provider.dart';

abstract class CartApi {
  Future<int> count();
}

Widget provideCart(CartApi fake, Widget child) =>
    Provider<CartApi>.value(value: fake, child: child);

@MorphixPage(
  provides: ['CartApi'],
  inject: {'CartApi': 'provideCart'},
)
class CartPage extends StatelessWidget {
  const CartPage({super.key});

  @override
  Widget build(BuildContext context) => FutureBuilder<int>(
        future: context.read<CartApi>().count(),
        builder: (context, snapshot) => Text('${snapshot.data ?? 0}'),
      );
}
```

O adaptador deve ser uma função pública top-level declarada na mesma biblioteca da página, receber `(Tipo fake, Widget child)` e retornar `Widget`. Cada chave deve aparecer em `provides`; o valor é o nome literal da função. Com vários adaptadores, a ordem declarada define os escopos externos primeiro. O harness é construído dentro deles e pode acessar os providers. Stories manuais e playground usam o cenário `ok`; as stories geradas usam `ok`, `empty`, `error` e `loading`.

Os fakes seguem as mesmas restrições de `provides` descritas em [pages.md](pages.md#mocks-gerados-provides). Um adaptador também pode criar um `ProviderScope` com overrides Riverpod, desde que o projeto possua as dependências necessárias. A assinatura e o tipo do adaptador são verificados na compilação do catálogo. O gerador valida os nomes e a associação com `provides`.

O Morphix cria o fake separadamente para cada uso: não dependa de identidade compartilhada entre um parâmetro de construtor e o adaptador. Singletons globais como GetIt exigem configuração e limpeza explícitas no projeto; o recurso não registra nem altera estado global. Dependências não declaradas e chamadas estáticas não são interceptadas automaticamente.
