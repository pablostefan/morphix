# morphix_annotations

Anotações puras em Dart usadas pelo gerador do [Morphix](https://github.com/pablostefan/morphix).

O pacote não depende do Flutter, então o seu design system pode depender dele sem puxar o SDK do Morphix.

```dart
import 'package:morphix_annotations/morphix_annotations.dart';

/// Botão de ação principal.
@Morphix(args: {'label': 'Continuar'})
class DsButton extends StatelessWidget { ... }

@Story(DsButton, name: 'Texto longo')
Widget dsButtonLongLabel(BuildContext context) =>
    DsButton(label: 'Confirmar e continuar para o pagamento', onPressed: () {});
```
