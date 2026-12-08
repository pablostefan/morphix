# morphix

Lightweight Flutter design system catalog SDK and visual PR comparison runtime.

## Features

- `@Morphix` annotation on the widget class: stories (one per enum value, one per `bool` flag, `Disabled` for nullable callbacks) and a `Playground` with knobs are generated from the constructor, with a zero-`build_runner` pure-Dart scanner (`dart run morphix generate`)
- `@Story(MyWidget)` for hand-written stories; both annotations live in the Flutter-free `morphix_annotations` package
- Interactive `MorphixKnobs` (`text`, `boolean`, `number`, `options`) synchronized live between Morphix Studio and Flutter Web embeds
- Multi-brand support via `MorphixThemePreset` (`themePresets` on `MorphixApp`)
- All-stories overview gallery (`Todas`) and optional `figmaUrl` component links (rendered in Studio's Figma spec panel)
- `MorphixApp` with automatic local developer catalog UI and clean `?embed=1` stage
- `postMessage` synchronization via `package:web` + `dart:js_interop`
- `dart run morphix init` to auto-detect `widgets_dirs`, scaffold `morphix.yaml`, `.github/workflows/morphix.yml` (with PR Light/Dark visual diff, Visual Review Check Run gate, `/morphix approve`, and auto-cleanup), and optional starter example (`--with-example`)
- `dart run morphix doctor` to diagnose the config, the package with the Morphix dependencies, the annotations and the CI pipeline

## Usage

Your design system depends on the annotations package and runs the CLI from `morphix` as a dev dependency:

```yaml
dependencies:
  morphix_annotations:
    git:
      url: https://github.com/pablostefan/morphix.git
      path: packages/morphix_annotations
      ref: main

dev_dependencies:
  morphix:
    git:
      url: https://github.com/pablostefan/morphix.git
      path: packages/morphix
      ref: main
```

Annotate the widget class. Morphix reads the constructor and generates the stories:

```dart
import 'package:morphix_annotations/morphix_annotations.dart';

/// Primary design system action button.
@Morphix(
  args: {'label': 'Continue'},
  figmaUrl: 'https://www.figma.com/design/example/Morphix-DS',
)
class DsButton extends StatelessWidget {
  const DsButton({
    required this.label,
    required this.onPressed,
    this.variant = DsButtonVariant.primary,
    this.isLoading = false,
    super.key,
  });
  // ...
}
```

This generates `Primary`, `Secondary`, `Danger` (from the enum), `Loading` (from the `bool`), `Disabled` (`onPressed: null`) and a `Playground` with four knobs. The id, title and description come from the class name and its doc comment, the category from the folder, and the source path used in PR diffs is the file itself.

Add a hand-written story anywhere the catalog scans:

```dart
@Story(DsButton, name: 'Long label')
Widget dsButtonLongLabel(BuildContext context) =>
    DsButton(label: 'Confirm and continue to payment', onPressed: () {});
```

| `@Morphix` option | Default | Purpose |
| :--- | :--- | :--- |
| `args` | `{}` | Values for constructor parameters (required for types Morphix can't fill: anything but `String`, `bool`, numbers, enums and callbacks). |
| `auto` | `true` | Generate stories from the constructor. |
| `playground` | `true` | Generate the `Playground` story with knobs. |
| `maxBoolStories` | `3` | Max `bool` parameters that get their own story. |
| `skipStories` | `[]` | Names of generated stories to drop (e.g. `['Disabled']`). |
| `id`, `title`, `description`, `category`, `tags`, `figmaUrl`, `defaultDark` | derived | Overrides. |

Morphix scans the `widgets_dirs` of `morphix.yaml` and builds the catalog app itself in `.dart_tool/morphix/catalog`. Nothing generated is committed: your repository keeps the annotations, `morphix.yaml` and the workflow.

```bash
dart run morphix init --with-example   # morphix.yaml + CI + a sample widget
dart run morphix serve                 # generates the hidden catalog and opens Chrome
dart run morphix doctor                # validates the setup
```

Themes come from annotations too:

```dart
@MorphixTheme()
ThemeData lightTheme() => buildLightTheme();

@MorphixTheme(dark: true)
ThemeData darkTheme() => buildDarkTheme();

@MorphixTheme(name: 'Alt Brand') // extra brand in the selector
ThemeData altTheme() => buildAltTheme();
```

Restart `serve` after adding annotations (hot reload does not rescan files).

