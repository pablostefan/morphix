# morphix

Lightweight Flutter design system catalog SDK and visual PR comparison runtime.

## Features

- `@MorphixPreview` annotation with zero-`build_runner` pure-Dart scanner (`dart run morphix generate`)
- Interactive `MorphixKnobs` (`text`, `boolean`, `number`, `options`) synchronized live between Morphix Studio and Flutter Web embeds
- All-stories overview gallery (`Todas`) and optional `figmaUrl` component links
- `MorphixApp` with automatic local developer catalog UI and clean `?embed=1` stage
- `postMessage` synchronization via `package:web` + `dart:js_interop`
- `dart run morphix init` to auto-detect `widgets_dirs`, scaffold `morphix.yaml`, `.github/workflows/morphix.yml` (with PR visual diff + auto-cleanup), and optional starter example (`--with-example`)

## Usage

```dart
import 'package:flutter/material.dart';
import 'package:morphix/morphix.dart';

@MorphixPreview(
  id: 'ds_button',
  title: 'DS Button',
  description: 'Primary design system action button.',
  category: 'Actions',
  story: 'Primary',
  figmaUrl: 'https://www.figma.com/design/example/Morphix-DS',
  sourcePaths: ['my_ds/lib/src/widgets/ds_button.dart'],
)
Widget dsButtonPrimary(BuildContext context) {
  return DsButton(label: 'Continue', onPressed: () {});
}

@MorphixPreview(
  id: 'ds_button',
  story: 'Playground',
)
Widget dsButtonPlayground(BuildContext context, MorphixKnobs knobs) {
  return DsButton(
    label: knobs.text('label', initial: 'Continue', label: 'Label'),
    onPressed: knobs.boolean('disabled', initial: false) ? null : () {},
  );
}
```

Then run:

```bash
dart run morphix generate
```

Or bootstrap CI and starter files in a repository root:

```bash
dart run morphix init --with-example
```

And wire the generated registry in `lib/main.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:morphix/morphix.dart';

import 'morphix_catalog.g.dart';

void main() {
  runApp(
    MorphixApp(
      title: 'My DS Catalog',
      components: morphixGeneratedComponents,
    ),
  );
}
```
