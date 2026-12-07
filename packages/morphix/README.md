# morphix

Lightweight Flutter design system catalog SDK and PR visual comparison runtime.

## Features

- `@MorphixPreview` annotation for zero-`build_runner` preview discovery
- `dart run morphix generate` CLI producing `lib/morphix_catalog.g.dart` and `web/morphix_manifest.json`
- `MorphixApp` with automatic local developer catalog UI and clean `?embed=1` stage for Morphix Studio
- `postMessage` synchronization (component, story, light/dark theme, text scale, background, zoom) via `package:web`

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
  sourcePaths: ['my_ds/lib/src/widgets/ds_button.dart'],
)
Widget dsButtonPrimary(BuildContext context) {
  return DsButton(label: 'Continue', onPressed: () {});
}
```

Then run:

```bash
dart run morphix generate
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
