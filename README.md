# Morphix

[![DS Preview](https://github.com/pablostefan/morphix/actions/workflows/ds-preview.yml/badge.svg)](https://github.com/pablostefan/morphix/actions/workflows/ds-preview.yml)

**Visual PR Compare & Design System Studio for Flutter.**

Morphix combines a lightweight Flutter SDK (`packages/morphix`) with `@MorphixPreview` annotations, a fast **React Compare Studio** (`studio/`), and a zero-maintenance **Reusable GitHub Actions pipeline** so teams can inspect Flutter UI changes side-by-side in every Pull Request.

- **Live Morphix Studio (`main`)**: https://pablostefan.github.io/morphix/

---

## Architecture

1. **Flutter SDK (`packages/morphix`)**
   - `@MorphixPreview` annotation & `dart run morphix generate` CLI (pure Dart — zero `build_runner` required).
   - Interactive `MorphixKnobs` (`text`, `boolean`, `number`, `options`), `figmaUrl` links, and all-stories gallery (`Todas`).
   - Generates `lib/morphix_catalog.g.dart` and `web/morphix_manifest.json` automatically.
   - `MorphixApp` renders an interactive local catalog (`flutter run`) or a chromeless `?embed=1` stage synchronized via `postMessage` (`package:web`).
2. **Morphix Studio (`studio/`)**
   - Lightweight React + TypeScript UI mounted at the root of GitHub Pages (`<owner>.github.io/<repo>/`).
   - 5 compare modes: **Side-by-Side**, **Stacked**, **Split Curtain** (draggable slider), **Onion Skin** (opacity), and **A/B Blink** (`Space`).
   - Live **Knobs** panel synchronizing text/boolean/number/options edits across Base and Head, plus **Todas** story overview grid and optional **Figma** links.
   - Synchronized **Viewport presets** (`Auto`, `Mobile`, `Tablet`, `Desktop` + drag-resize), **Light/Dark** component theme, **Text Scale** (`1x`–`2x`), **Stage Backdrop** (`Theme`, `Light`, `Dark`, `Grid`), **Zoom**, multi-component PR navigation, and session-persisted review checklist.
3. **Reusable CI/CD Pipeline (`.github/workflows/reusable-preview.yml`)**
   - Driven by a minimal `morphix.yaml` in any Flutter repository — caller repos only need a ~12-line trigger workflow.
   - Downloads prebuilt `morphix-studio-dist.tar.gz` from GitHub Releases (fast-path, no Node build needed in client CI) with automatic source fallback.
   - Validates `dart run morphix generate --check`, runs `flutter analyze` and `flutter test`, builds Flutter Web, publishes atomically to `gh-pages` (updating `morphix-branches.json`), and posts the PR compare comment **after** deployment succeeds (including `Novo` / `Alterado` / `Removido` status).

---

## Monorepo Structure

```text
morphix/
├── packages/morphix/        # Reusable Flutter SDK (@MorphixPreview, MorphixKnobs, CLI, MorphixApp)
├── studio/                  # Morphix Compare Studio (React + TypeScript + Vite)
├── morphix_design_system/   # Example Flutter DS package (DsButton, DsBadge)
├── morphix_ds_catalog/      # Example Flutter catalog wired with @MorphixPreview & Knobs
├── scripts/preview-local.sh # Local bundle builder (Studio + Flutter Web)
├── morphix.yaml             # Pipeline configuration file
├── .github/workflows/
│   ├── reusable-preview.yml # Central reusable CI/CD pipeline
│   ├── release-studio.yml   # Publishes prebuilt Studio bundle on v* releases
│   ├── ds-preview.yml       # Dogfooding trigger workflow
│   └── cleanup-preview.yml  # Removes deleted branch previews from gh-pages
└── docs/
    ├── pr-compare.md
    └── morphix-playbook.md
```

---

## Quick Adoption in Any Flutter Repository

### 1. Add `morphix` dependency

```yaml
dependencies:
  morphix:
    git:
      url: https://github.com/pablostefan/morphix.git
      path: packages/morphix
      ref: v0.1.0
```

### 2. Annotate component previews (with optional `MorphixKnobs` & `figmaUrl`)

```dart
import 'package:flutter/material.dart';
import 'package:morphix/morphix.dart';
import 'package:my_ds/my_ds.dart';

@MorphixPreview(
  id: 'ds_button',
  title: 'DS Button',
  description: 'Primary design system button.',
  category: 'Actions',
  story: 'Primary',
  figmaUrl: 'https://www.figma.com/design/example/My-DS',
  sourcePaths: ['packages/my_ds/lib/src/widgets/ds_button.dart'],
)
Widget dsButtonPrimary(BuildContext context) {
  return DsButton(label: 'Continue', onPressed: () {});
}

@MorphixPreview(id: 'ds_button', story: 'Playground')
Widget dsButtonPlayground(BuildContext context, MorphixKnobs knobs) {
  return DsButton(
    label: knobs.text('label', initial: 'Continue', label: 'Label'),
    onPressed: knobs.boolean('disabled', initial: false) ? null : () {},
  );
}
```

### 3. Generate registry & wire `main.dart`

```bash
dart run morphix generate
```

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

### 4. Add `morphix.yaml` and a 12-line workflow

You can scaffold both with `dart run morphix init`:

```yaml
# morphix.yaml
catalog_dir: morphix_ds_catalog
default_branch: main
flutter_channel: stable
widgets_dirs:
  - morphix_design_system/lib/src/widgets
```

```yaml
# .github/workflows/morphix.yml
name: Morphix
on:
  push:
  pull_request:
    types: [opened, synchronize, reopened]
permissions:
  contents: write
  pull-requests: write
jobs:
  morphix:
    uses: pablostefan/morphix/.github/workflows/reusable-preview.yml@main
```

---

## Run Locally

Requires **Flutter (`stable`)**, **Dart `^3.11.4`**, and **Node.js 22**.

### Flutter Developer Catalog

```bash
cd morphix_ds_catalog
flutter pub get
dart run morphix generate
flutter test
flutter run -d chrome
```

### Full Morphix Studio + Flutter Web Compare Locally

```bash
./scripts/preview-local.sh 4173
```

Or run `studio/` standalone in interactive demo mode:

```bash
cd studio
npm install
npm run dev
```

---

## Documentation

- [docs/pr-compare.md](docs/pr-compare.md): PR visual validation checklist, compare modes, keyboard shortcuts, and troubleshooting.
- [docs/morphix-playbook.md](docs/morphix-playbook.md): Full product architecture, manifest/bridge contracts, and GitHub Pages setup guide.
