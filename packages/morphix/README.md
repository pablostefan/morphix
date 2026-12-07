# morphix

Lightweight Flutter design system catalog SDK and visual PR comparison runtime.

## Features

- `@MorphixPreview` annotation with zero-`build_runner` pure-Dart scanner (`dart run morphix generate`)
- Interactive `MorphixKnobs` (`text`, `boolean`, `number`, `options`) synchronized live between Morphix Studio and Flutter Web embeds
- Multi-brand support via `MorphixThemePreset` (`themePresets` on `MorphixApp`)
- All-stories overview gallery (`Todas`) and optional `figmaUrl` component links (rendered in Studio's Figma spec panel)
- `MorphixApp` with automatic local developer catalog UI and clean `?embed=1` stage
- `postMessage` synchronization via `package:web` + `dart:js_interop`
- `dart run morphix init` to auto-detect `widgets_dirs`, scaffold `morphix.yaml`, `.github/workflows/morphix.yml` (with PR Light/Dark visual diff, Visual Review Check Run gate, `/morphix approve`, and auto-cleanup), and optional starter example (`--with-example`)
- `dart run morphix doctor` to diagnose config, Flutter Web target, codegen sync, and GitHub Actions setup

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

Or bootstrap CI and validate the repository setup:

```bash
dart run morphix init --with-example
dart run morphix doctor
```

And wire the generated registry in `lib/main.dart` (optionally passing `themePresets` for multi-brand apps):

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
