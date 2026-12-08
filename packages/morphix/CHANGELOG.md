## Unreleased

* **Breaking:** the committed catalog app (`catalog_dir`, `init --catalog-dir`) was removed. The catalog is always generated in `.dart_tool/morphix/catalog`; `generate` no longer takes `--check` and errors `MX-103`/`MX-104` are gone.
* Removed the deprecated reusable workflows (`reusable-preview.yml`, `reusable-approve.yml`, `reusable-cleanup.yml`), `cleanup-preview.yml` and `scripts/preview-local.sh`.
* Removed the unused `flutter_channel` and `previews.retention_days` keys of `morphix.yaml` (the Flutter channel is an input of the Action and of the templates).
* `ci` no longer falls back to the latest GitHub release for the Studio and the diff runner (it could serve an older Studio): it uses the release of this CLI version, else builds `main` (or `--studio-ref`).
* `diff.scope: auto` now runs the pixel diff even when git ties no component to the change (a shared token or theme), so small catalogs are always compared.
* `doctor` finds `morphix.yaml` from any folder of the repository and reads it with the same parser as `ci`.
* The embed `ready` message no longer carries the full component list (the Studio never read it).

* Reads Flutter's native `@Preview` (top-level functions, static methods and constructors): each becomes a catalog component with one story per annotation (`name`, `group`, `brightness`, literal `size` and same-file `wrapper` are honored).
* Hidden catalog: the catalog app is generated in `.dart_tool/morphix/catalog` and never committed (new `package_dir` and `title` in `morphix.yaml`; `init --package-dir` sets the package).
* New `@MorphixTheme` annotation (in `morphix_annotations`) for the light/dark themes and extra brands of the catalog.
* `doctor`, the GitHub Action and the Azure/GitLab templates follow `package_dir`. New error `MX-105` when the catalog cannot be generated.

## 0.5.0

* New `dart run morphix ci`: the whole preview pipeline (build, Base, pixel diff, publish, PR feedback, review gate) now lives in the CLI and runs on any CI. Errors carry `MX-xxx` codes with the fix.
* Single GitHub Action at the repository root (`uses: pablostefan/morphix@main`), plus templates for Azure Pipelines (`templates/azure-pipelines/morphix.yml`) and GitLab CI (`templates/gitlab/morphix.gitlab-ci.yml`).
* PR feedback on GitHub (comment + Check Run), Azure DevOps (PR thread + PR status) and GitLab (MR note + commit status). Approval is the `approval_label` on the PR; GitHub also accepts `/morphix approve` and `/morphix reset`, and labels re-evaluate the status without rebuilding.
* New `previews:` block in `morphix.yaml`: `target: gh-pages | bucket | artifact`, with S3, R2, Azure Blob and GCS buckets through the provider CLI and OIDC.
* The Base can be built in the job when no published build exists (`diff.base_build: auto | published | local`).
* Pull requests from forks are built but never published and get no secrets.
* `morphix init --ci github|azure|gitlab|none` (detected from the repository by default) and the default ref is now `main`. `morphix doctor` checks the previews destination and the pipeline of each CI.
* Studio accepts `prUrl` so the PR link works for Azure DevOps and GitLab.
* The reusable workflows (`reusable-preview.yml`, `reusable-approve.yml`, `reusable-cleanup.yml`) are kept for existing users but are deprecated.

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
