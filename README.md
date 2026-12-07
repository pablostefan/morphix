# Morphix

[![DS Preview](https://github.com/pablostefan/morphix/actions/workflows/ds-preview.yml/badge.svg)](https://github.com/pablostefan/morphix/actions/workflows/ds-preview.yml)

**Visual PR Compare & Design System Studio for Flutter.**

Morphix combines a lightweight Flutter SDK (`packages/morphix`) with `@MorphixPreview` annotations, a fast **React Compare Studio** (`studio/`), and a zero-maintenance **Reusable GitHub Actions pipeline** so teams can inspect Flutter UI changes side-by-side in every Pull Request.

- **Live Morphix Studio (`main`)**: https://pablostefan.github.io/morphix/

---

## Architecture

1. **Flutter SDK (`packages/morphix`)**
   - `@MorphixPreview` annotation & `dart run morphix generate` CLI (pure Dart — zero `build_runner` required).
   - Interactive `MorphixKnobs` (`text`, `boolean`, `number`, `options`), `figmaUrl` links, multi-brand `MorphixThemePreset`, and all-stories gallery (`Todas`).
   - `dart run morphix doctor` to diagnose config, Flutter Web, codegen sync, and GitHub Actions setup.
   - Generates `lib/morphix_catalog.g.dart` and `web/morphix_manifest.json` automatically.
   - `MorphixApp` renders an interactive local catalog (`flutter run`) or a chromeless `?embed=1` stage synchronized via `postMessage` (`package:web`).
2. **Morphix Studio (`studio/`)**
   - Lightweight React + TypeScript UI mounted at the root of GitHub Pages (`<owner>.github.io/<repo>/`).
   - **6 compare modes**: **Side-by-Side (`1`)**, **Stacked (`2`)**, **Split Curtain (`3`)**, **Onion Skin (`4`)**, **A/B Blink (`5` / `Space`)**, and **Diff (`6`)** (with Light + Dark CI Pixel Diff Triptych/Heatmap/Curtain snapshots, bounding-box `%`, and live CSS `mix-blend-mode: difference` overlay).
   - Live **Knobs** panel synchronizing text/boolean/number/options edits across Base and Head, **Multi-Brand** selector, inline **Figma** spec drawer, **Guia rápido** onboarding modal, visual diff `%` badges, and **Review Gate** popover (`/morphix approve` + PR deep link).
   - Synchronized **Viewport presets** (`Auto`, `Mobile`, `Tablet`, `Desktop` + drag-resize), **Light/Dark** component theme, **Text Scale** (`1x`–`2x`), **Stage Backdrop** (`Theme`, `Light`, `Dark`, `Grid`), **Zoom**, `Pendentes` review filter, and session-persisted checklist.
3. **Reusable CI/CD Pipelines (`.github/workflows/reusable-preview.yml`, `reusable-approve.yml`, `reusable-cleanup.yml`)**
   - Driven by a minimal `morphix.yaml` in any Flutter repository — generated automatically by `dart run morphix init`.
   - Downloads prebuilt `morphix-studio-dist.tar.gz` and `morphix-visual-diff.tar.gz` from GitHub Releases (no Studio build needed in client CI) with automatic source fallback.
   - Validates `dart run morphix generate --check`, runs `flutter analyze` and `flutter test`, builds Flutter Web, computes headless **Base vs Head Light + Dark bounding-box pixel diffs** (`tools/visual-diff`), publishes atomically to `gh-pages`, comments on the PR, and publishes the native **`Morphix Visual Review`** Check Run (approvable via `/morphix approve` comment or PR label).
   - Automatically removes closed-PR preview folders via `reusable-cleanup.yml`.

---

## Monorepo Structure

```text
morphix/
├── packages/morphix/        # Reusable Flutter SDK (@MorphixPreview, MorphixKnobs, MorphixThemePreset, CLI generate/init/doctor)
├── studio/                  # Morphix Compare Studio (React + TypeScript + Vite)
├── tools/visual-diff/       # Headless Playwright + pixelmatch Base-vs-Head multi-theme & bounding-box diff runner
├── morphix_design_system/   # Example Flutter DS package (DsButton, DsBadge)
├── morphix_ds_catalog/      # Example Flutter catalog wired with @MorphixPreview & Knobs
├── scripts/preview-local.sh # Local bundle builder (Studio + Flutter Web)
├── morphix.yaml             # Pipeline & visual diff matrix configuration file
├── .github/workflows/
│   ├── reusable-preview.yml # Central reusable CI/CD preview, Light+Dark pixel diff & Check Run gate pipeline
│   ├── reusable-approve.yml # Reusable /morphix approve & /morphix reset handler
│   ├── reusable-cleanup.yml # Reusable PR-closed gh-pages cleanup workflow
│   ├── release-studio.yml   # Publishes Studio & Visual Diff release bundles on v* tags
│   ├── ds-preview.yml       # Dogfooding trigger workflow
│   ├── morphix-approve.yml  # Dogfooding issue_comment trigger workflow
│   └── cleanup-preview.yml  # Fallback cleanup when branches are deleted outside PRs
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
      ref: v0.3.0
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

### 3. Generate registry & wire `main.dart` (with optional multi-brand `themePresets`)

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
      // Optional multi-brand themes:
      // themePresets: [
      //   MorphixThemePreset(id: 'core', name: 'Core', lightTheme: coreLight, darkTheme: coreDark),
      //   MorphixThemePreset(id: 'alt', name: 'Alt Brand', lightTheme: altLight),
      // ],
    ),
  );
}
```

### 4. Bootstrap CI & validate with `morphix init` and `morphix doctor`

```bash
dart run morphix init --with-example
cd morphix_ds_catalog && dart run morphix generate
cd .. && dart run morphix doctor
```

Auto-detects `widgets_dirs`, creates `morphix.yaml` (with `diff:` Light/Dark matrix & gate config) and `.github/workflows/morphix.yml`:

```yaml
# .github/workflows/morphix.yml
name: Morphix
on:
  push:
    branches:
      - main
  pull_request:
    types: [opened, synchronize, reopened, closed]
  issue_comment:
    types: [created]
permissions:
  contents: write
  pull-requests: write
  checks: write
  issues: write
jobs:
  morphix:
    if: github.event_name == 'push' || (github.event_name == 'pull_request' && github.event.action != 'closed')
    uses: pablostefan/morphix/.github/workflows/reusable-preview.yml@v0.3.0
    with:
      config_path: morphix.yaml
      studio_ref: v0.3.0
  morphix-cleanup:
    if: github.event_name == 'pull_request' && github.event.action == 'closed'
    uses: pablostefan/morphix/.github/workflows/reusable-cleanup.yml@v0.3.0
    with:
      config_path: morphix.yaml
  morphix-approve:
    if: github.event_name == 'issue_comment' && github.event.issue.pull_request != null
    uses: pablostefan/morphix/.github/workflows/reusable-approve.yml@v0.3.0
    with:
      config_path: morphix.yaml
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
