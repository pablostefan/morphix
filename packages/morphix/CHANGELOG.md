## 0.4.0

* **Breaking:** `@MorphixPreview` was removed. Annotate the widget class with `@Morphix()` instead; hand-written stories use `@Story(MyWidget)`.
* New `morphix_annotations` package (pure Dart, no Flutter) with `@Morphix` and `@Story`, re-exported by `package:morphix/morphix.dart`.
* Stories are generated from the constructor: one per value of the first enum parameter, one per `bool` parameter that defaults to `false` (up to `maxBoolStories`), `Disabled` for nullable `on*` callbacks, and a `Playground` with one knob per `String`, `bool`, number, enum and callback parameter.
* id, title, description, category and source path are derived from the class name, doc comment, folder and file. No more `id` repeated per story or `sourcePaths` written by hand.
* The generator scans the `widgets_dirs` of `morphix.yaml` too and imports widgets from other packages with `package:` URIs.
* New `dart run morphix serve` command (generate + `flutter run -d chrome`).
* `morphix init --with-example` now scaffolds a `SampleButton` widget with `@Morphix`.
* The embed stage reports the rendered story size in its `ready` message (`contentWidth` / `contentHeight`) so Studio can fit the zoom to the component. `zoom` now accepts `0.25` to `4`.
* Studio redesign: new dark theme, English UI, three primary compare modes (Side by side, Swipe, Diff) with the rest under a menu, automatic Fit zoom, a right-hand inspector (Props, Changes, Figma), a review bar with Mark reviewed and Approve, and a mobile layout.

## 0.3.0

* Added `MorphixThemePreset` (`themePresets` on `MorphixApp`) for multi-brand design system switching across local catalog and Studio `postMessage` bridge (`brand` / `brands`).
* Added `dart run morphix doctor [--dir] [--config] [--json]` CLI diagnostics for config, Web target, registry sync, and GitHub Actions workflows.
* Updated `dart run morphix init` to default to `v0.3.0`, generate `diff:` matrix settings in `morphix.yaml`, and configure `checks: write` + `/morphix approve` workflow job.
* Visual Diff v2 engine (`bounding-box contentDiffPercent` + Light/Dark matrix) and native `Morphix Visual Review` Check Run gate.

## 0.2.0

* Enhanced `dart run morphix init` with automatic `widgets_dirs` detection, `--catalog-dir`, `--default-branch`, `--ref`, `--with-example` starter scaffolding, and automatic PR preview cleanup (`reusable-cleanup.yml`).
* Added automated CI visual pixel diff support (`morphix-diff/report.json` + Base/Heatmap/Head snapshots) integrated with Morphix Studio `Diff` mode (`6`).

## 0.1.0

* Initial release of the `morphix` Flutter catalog & PR comparison SDK.
* `@MorphixPreview` annotation with zero-`build_runner` pure-Dart scanner (`dart run morphix generate [--check]` and `dart run morphix init`).
* `MorphixKnobs` support (`text`, `boolean`, `number`, `options`) synchronized live between Morphix Studio and `?embed=1`.
* All-stories gallery view (`__all__`) and optional `figmaUrl` metadata per component.
* `MorphixApp` with interactive local developer catalog and `package:web` + `dart:js_interop` embed bridge.
