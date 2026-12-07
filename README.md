# Morphix

[![DS Preview](https://github.com/pablostefan/morphix/actions/workflows/ds-preview.yml/badge.svg)](https://github.com/pablostefan/morphix/actions/workflows/ds-preview.yml)

Flutter design system monorepo with an automated web catalog that publishes per-branch previews and side-by-side PR component comparisons on GitHub Pages.

- **Live catalog (`main`)**: https://pablostefan.github.io/morphix/main/

## Why Morphix

Reviewing Flutter UI changes in a Pull Request usually means pulling the branch locally, running an emulator, or paying for SaaS visual regression tools. Morphix replaces that loop with a static Flutter Web build hosted on GitHub Pages:

- **Per-branch isolation**: every push builds `morphix_ds_catalog` under `/morphix/<branch-slug>/` with commit-SHA cache busting (`main.dart.js?v=<sha>`).
- **Side-by-side PR compare**: on every PR, `.github/workflows/ds-preview.yml` detects changed widgets/previews from the git diff and posts a comment with direct **Base vs. Head** compare links.
- **Registry validation in CI**: `tool/validate_registry.dart` fails the build if a `CatalogPreview` ID and `tool/component_ids.txt` drift out of sync.

## Status

Active architecture reference for Flutter Design Systems using GitHub Pages + GitHub Actions. Currently ships with two sample components (`ds_button` and `ds_badge`) demonstrating the preview and PR compare pipeline. No root `LICENSE` file is currently defined.

## Monorepo Structure

```text
morphix/
├── morphix_design_system/   # Flutter component package (ds_button, ds_badge)
├── morphix_ds_catalog/      # Flutter Web catalog, preview engine & PR compare view
├── .github/workflows/       # ds-preview.yml (validate, test, build web, gh-pages, PR comment)
└── docs/
    ├── pr-compare.md        # PR visual validation checklist & troubleshooting
    └── morphix-playbook.md  # Full architecture & replication guide
```

## Run Locally

Requires **Flutter (`stable`)** and **Dart SDK `^3.11.4`**.

```bash
git clone https://github.com/pablostefan/morphix.git
cd morphix/morphix_ds_catalog
flutter pub get
dart run tool/validate_registry.dart
flutter test
flutter run -d chrome
```

## Branch Previews & PR Compare

On push, the `DS Preview` workflow publishes:

- **Branch catalog**: `https://pablostefan.github.io/morphix/<branch-slug>/?v=<short-sha>`
- **Single component**: `https://pablostefan.github.io/morphix/<branch-slug>/<component-id>?v=<short-sha>`
- **Side-by-side compare**: `https://pablostefan.github.io/morphix/<head-branch-slug>/?compare=1&component=<component-id>&base=<base-branch-slug>&head=<head-branch-slug>&vbase=<base-sha>&vhead=<head-sha>`

## Add a New Component

1. Create a preview builder in `morphix_ds_catalog/lib/src/components/` (for example, `ds_button_preview.dart`):

```dart
import 'package:morphix_design_system/morphix_design_system.dart';
import '../engine/preview_engine.dart';

CatalogPreview buildDsButtonPreview() {
  return CatalogPreview(
    id: 'ds_button',
    title: 'DS Button',
    description: 'Botao base do design system.',
    builder: (context) => DsButton(label: 'Continuar', onPressed: () {}),
  );
}
```

2. Register it in `morphix_ds_catalog/lib/src/component_registry.dart`:

```dart
final catalogComponents = <CatalogPreview>[
  buildDsButtonPreview(),
];
```

3. Add the component ID to `morphix_ds_catalog/tool/component_ids.txt`. CI verifies that registered previews and `component_ids.txt` match.

## Documentation

- [docs/pr-compare.md](docs/pr-compare.md): how PR compare links work and quick troubleshooting.
- [docs/morphix-playbook.md](docs/morphix-playbook.md): detailed architecture, CI/CD pipeline, and guide to replicate this setup in another monorepo.
