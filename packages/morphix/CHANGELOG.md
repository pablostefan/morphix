## 0.2.0

* Enhanced `dart run morphix init` with automatic `widgets_dirs` detection, `--catalog-dir`, `--default-branch`, `--ref`, `--with-example` starter scaffolding, and automatic PR preview cleanup (`reusable-cleanup.yml`).
* Added automated CI visual pixel diff support (`morphix-diff/report.json` + Base/Heatmap/Head snapshots) integrated with Morphix Studio `Diff` mode (`6`).

## 0.1.0

* Initial release of the `morphix` Flutter catalog & PR comparison SDK.
* `@MorphixPreview` annotation with zero-`build_runner` pure-Dart scanner (`dart run morphix generate [--check]` and `dart run morphix init`).
* `MorphixKnobs` support (`text`, `boolean`, `number`, `options`) synchronized live between Morphix Studio and `?embed=1`.
* All-stories gallery view (`__all__`) and optional `figmaUrl` metadata per component.
* `MorphixApp` with interactive local developer catalog and `package:web` + `dart:js_interop` embed bridge.
