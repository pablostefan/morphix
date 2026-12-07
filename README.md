# Morphix

[![DS Preview](https://github.com/pablostefan/morphix/actions/workflows/ds-preview.yml/badge.svg)](https://github.com/pablostefan/morphix/actions/workflows/ds-preview.yml)
[![Release v0.3.0](https://img.shields.io/github/v/release/pablostefan/morphix?display_name=tag&color=14b8a6)](https://github.com/pablostefan/morphix/releases/tag/v0.3.0)
[![Flutter](https://img.shields.io/badge/Flutter-Web%20%26%20Mobile-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

**Visual PR Compare, Pixel Diff Automático e Design System Studio para Flutter.**

O **Morphix** une um SDK Flutter leve (`packages/morphix`) com a anotação `@Morphix` (você anota o widget e as stories saem do construtor), um **Compare Studio em React** (`studio/`) e uma pipeline reutilizável no GitHub Actions para que times de engenharia e design inspecionem mudanças visuais em componentes Flutter pixel a pixel antes do merge — sem `build_runner` e sem infraestrutura paga.

- **Morphix Studio ao vivo (`main`)**: https://pablostefan.github.io/morphix/
- **Demo interativa de PR (Base `main` vs Head PR #5)**: https://pablostefan.github.io/morphix/?compare=1&component=ds_button&story=primary&base=main&head=feat-demo-ds-button-refresh&pr=5&repo=pablostefan/morphix
- **Navegação rápida**: [Por que Morphix](#por-que-morphix) · [Galeria Visual](#como-funciona-na-prática) · [Fluxo de Produto](#fluxograma-de-produto) · [Arquitetura Técnica](#fluxogramas-técnicos) · [Adoção Rápida](#adoção-rápida-em-qualquer-repositório-flutter-v030) · [Configuração](#configuração-morphixyaml)

<p align="center">
  <img src="docs/assets/studio-hero-side-by-side.png" alt="Morphix Studio comparando Base main vs Head feat/demo-ds-button-refresh lado a lado com Knobs sincronizados" width="100%" />
  <br />
  <sub><b>Morphix Studio (v0.3.0)</b> comparando a branch Base (<code>main</code>) vs Head (PR #5) no modo <b>Lado a lado</b>, com árvore de diffs na lateral e painel <b>Knobs</b> sincronizado em tempo real.</sub>
</p>

---

## Por que Morphix?

Revisar mudanças de UI em Flutter costuma exigir rodar duas branches localmente, lidar com golden files frágeis ou depender de serviços externos caros. O Morphix resolve isso direto no seu repositório e no GitHub Pages:

- **Foco real no componente**: calcula o percentual de alteração usando a **bounding-box do widget** (`contentDiffPercent`), evitando que uma mudança visual crítica pareça "0,5%" só porque o resto da tela é fundo vazio.
- **Zero `build_runner`**: o CLI puro em Dart (`dart run morphix generate`) gera catálogo e manifesto em segundos, mantendo a DX leve no dia a dia.
- **Zero manutenção na CI do cliente**: workflows reutilizáveis baixam bundles pré-compilados da release oficial, capturam snapshots Claro + Escuro, publicam no GitHub Pages, comentam na PR e geram Check Run nativo de revisão visual.

| Pilar | Onde vive | Responsabilidade principal |
| :--- | :--- | :--- |
| **SDK Flutter (`morphix`)** | `packages/morphix/` | Anotações `@Morphix` e `@Story` (pacote `morphix_annotations`), `MorphixKnobs`, `MorphixThemePreset` (multi-brand), `MorphixApp` (local + `?embed=1`) e CLI (`generate`, `init`, `doctor`). |
| **Morphix Studio** | `studio/` | Interface React + TypeScript hospedada na raiz do `gh-pages` com 6 modos de comparação, Diff CI Light/Dark, filtro `Pendentes`, painel Figma, Guia rápido e Review Gate. |
| **Pipeline GitHub Actions** | `.github/workflows/` | Validação (`generate --check`, `analyze`, `test`), build Flutter Web, Pixel Diff headless (`tools/visual-diff`), deploy atômico no `gh-pages`, comentário na PR, Check Run `Morphix Visual Review` e `/morphix approve`. |

---

## Como funciona na prática

### 1. Pixel Diff automático por componente (Light + Dark)

O motor de diff captura snapshots headless das branches **Base** e **Head**, detecta a bounding-box exata do componente renderizado e publica um tríptico (`Base` · `Heatmap Diff` · `Head`) para cada tema configurado em `morphix.yaml`.

| Tema Claro (`light` — 76.4% no componente / 1.18% da tela) | Tema Escuro (`dark` — 76.5% no componente / 1.18% da tela) |
| :---: | :---: |
| ![Pixel Diff CI Claro no Morphix Studio](docs/assets/studio-pixel-diff-light.png) | ![Pixel Diff CI Escuro no Morphix Studio](docs/assets/studio-pixel-diff-dark.png) |

---

### 2. Inspeção interativa em Cortina, Review Gate na PR e Guia integrado

Além do snapshot gerado no CI, o revisor interage com os dois builds Flutter Web ao vivo no navegador (redimensionando viewport, trocando texto/estado via **Knobs**, comparando via **Cortina** ou **Live Diff**) e aprova a PR diretamente pelo fluxo de review.

| Modo Cortina 50/50 (Split Curtain) | Review Gate na PR + Tema Claro do Studio |
| :---: | :---: |
| ![Modo Cortina comparando DsButton pixel a pixel](docs/assets/studio-curtain-compare.png) | ![Popover do Review Gate e Tema Claro do Studio](docs/assets/studio-review-gate-light.png) |

<details>
<summary><b>Ver modal de onboarding integrado (Guia rápido v0.3.0)</b></summary>
<br />
<p align="center">
  <img src="docs/assets/studio-product-guide.png" alt="Modal Guia rápido de adoção no Morphix Studio" width="90%" />
</p>
</details>

### Modos de comparação e atalhos

| Atalho | Modo / Ação | Melhor uso |
| :---: | :--- | :--- |
| **`1`** | **Lado a lado** | Comparar Base e Head simultaneamente com viewport e Knobs sincronizados. |
| **`2`** | **Empilhado** | Inspecionar componentes largos como headers, barras e tabelas. |
| **`3`** | **Cortina** | Arrastar o divisor horizontal e verificar alinhamento, raio de borda e tipografia pixel a pixel. |
| **`4`** | **Sobreposição** | Controlar opacidade (Onion Skin) de `0%` a `100%` para revelar desvios de `1–2 px`. |
| **`5` / `Espaço`** | **Alternar A/B** | Alternar Base e Head no mesmo ponto manualmente ou em ciclo automático. |
| **`6`** | **Diff** | Alternar entre **Snapshot CI** (Tríptico, Heatmap, Cortina em Light/Dark) e **Live Diff** (`mix-blend-mode: difference` com ganhos `1x`/`2x`/`4x`). |
| **`T` · `B` · `R` · `K` · `?`** | **Controles rápidos** | Tema (`light`/`dark`), fundo do palco, rotacionar mobile, abrir/fechar Knobs e modal de atalhos. |

---

## Fluxograma de Produto

Da alteração no código até a aprovação visual e limpeza automática do preview após o merge:

```mermaid
flowchart TD
    Dev["1. Desenvolvedor altera widget ou token do Design System"] --> Local["2. Testa no catalogo local via flutter run e valida com dart run morphix doctor"]
    Local --> PR["3. Abre Pull Request no GitHub"]
    PR --> CI["4. Pipeline CI gera Flutter Web, Pixel Diff Light+Dark, comentario na PR e Check Run"]
    CI --> OpenStudio["5. Revisor de Design ou Engenharia abre o link do Morphix Studio na PR"]
    OpenStudio --> Filter["6. Filtra por Pendentes, compara modos 1-6, testa Knobs, Light/Dark e spec do Figma"]
    Filter --> Decision{"Alteracoes visuais aprovadas?"}
    Decision -->|"Nao - precisa ajuste"| Changes["Solicita alteracoes na PR e dev envia novo commit"]
    Changes --> CI
    Decision -->|"Sim - aprovar gate"| Approve["Comenta /morphix approve na PR ou adiciona label morphix-approved"]
    Approve --> CheckGreen["Check Run Morphix Visual Review fica concluido (success)"]
    CheckGreen --> Merge["Merge da PR na branch principal"]
    Merge --> Cleanup["reusable-cleanup.yml remove preview da branch no gh-pages e atualiza comentario"]
```

---

## Fluxogramas Técnicos

### A. Arquitetura & Pipeline CI/CD Reutilizável

```mermaid
flowchart TD
    subgraph ClientRepo["Repositorio Flutter do Time"]
        Ann["Widgets com @Morphix"] --> Gen["dart run morphix generate"]
        Gen --> Generated["lib/morphix_catalog.g.dart e web/morphix_manifest.json"]
        Config["morphix.yaml e .github/workflows/morphix.yml"]
    end

    subgraph ReleaseAssets["Release v0.3.0 (pablostefan/morphix)"]
        StudioBundle["morphix-studio-dist.tar.gz"]
        DiffBundle["morphix-visual-diff.tar.gz"]
    end

    subgraph PreviewWorkflow["reusable-preview.yml (push / pull_request)"]
        Checks["1. Valida generate --check, flutter analyze e flutter test"]
        WebBuild["2. Compila Flutter Web Head (--pwa-strategy=none) e baixa Base do gh-pages"]
        VisualDiff["3. Executa Playwright + pixelmatch em Light e Dark"]
        PublishPages["4. Publica atomicamente em gh-pages (raiz Studio + branch/ + morphix-branches.json)"]
        PRFeedback["5. Publica ou atualiza comentario na PR e Check Run Morphix Visual Review"]

        Checks --> WebBuild --> VisualDiff --> PublishPages --> PRFeedback
    end

    subgraph GateAndCleanup["reusable-approve.yml & reusable-cleanup.yml"]
        CommentCmd["issue_comment /morphix approve ou reset"] --> PermCheck["Valida permissao write, maintain ou admin"]
        PermCheck --> UpdateGate["Atualiza label morphix-approved e Check Run da PR"]
        PRClosed["pull_request closed"] --> CleanPages["Remove diretorio da branch em gh-pages e atualiza branches.json"]
    end

    Generated --> Checks
    Config --> Checks
    StudioBundle --> PublishPages
    DiffBundle --> VisualDiff
    PRFeedback -.-> CommentCmd
    PRFeedback -.-> PRClosed
```

---

### B. Protocolo Runtime: Studio ↔ Iframes Flutter (`postMessage`)

Depois que Base e Head inicializam CanvasKit uma única vez no navegador, todas as trocas de componente, story, viewport, tema, marca e Knobs trafegam em memória por `postMessage` sem recarregar o app Flutter:

```mermaid
sequenceDiagram
    participant User as Revisor no Browser
    participant Studio as Morphix Studio (React)
    participant Artifacts as gh-pages (JSON e Snapshots)
    participant Base as Iframe Base (?embed=1)
    participant Head as Iframe Head (?embed=1)

    User->>Studio: Abre URL com ?base=main&head=branch&component=...&pr=5
    Studio->>Artifacts: Busca morphix-branches.json e morphix_manifest.json (Base/Head)
    Studio->>Artifacts: Busca morphix-diff/report.json (percentuais Light/Dark e PNGs)
    Studio->>Base: Monta iframe Flutter Web (?embed=1&component=...&story=...)
    Studio->>Head: Monta iframe Flutter Web (?embed=1&component=...&story=...)
    Base-->>Studio: postMessage ready (component, story, theme, brand, brands, knobs)
    Head-->>Studio: postMessage ready (component, story, theme, brand, brands, knobs)
    User->>Studio: Altera knob, tema (Light/Dark), marca ou story
    Studio->>Base: postMessage sync (component, story, theme, textScale, bg, zoom, brand, knobs)
    Studio->>Head: postMessage sync (component, story, theme, textScale, bg, zoom, brand, knobs)
    Base-->>User: Re-renderiza widget sem reload de CanvasKit
    Head-->>User: Re-renderiza widget sem reload de CanvasKit
```

---

### C. Motor de Visual Diff v2 por Bounding-Box (`tools/visual-diff`)

```mermaid
flowchart LR
    Capture["1. Captura Base PNG e Head PNG em Playwright (ex. 600x380 por tema)"] --> BgDetect["2. Detecta cor de fundo nos 4 cantos de cada screenshot"]
    BgDetect --> BBox["3. Calcula bounding-box uniao dos pixels de conteudo (widget)"]
    BBox --> Pixelmatch["4. Executa pixelmatch pixel a pixel com threshold configuravel"]
    Pixelmatch --> DualMetric["5. Calcula contentDiffPercent (area do widget) e diffPercent (tela inteira)"]
    DualMetric --> Output["6. Grava morphix-diff/report.json + base.png, diff.png e head.png por tema"]
```

---

## Adoção rápida em qualquer repositório Flutter (`v0.4`)

### 1. Adicionar as dependências

No `pubspec.yaml` do **design system**, só as anotações (Dart puro, sem Flutter):

```yaml
dependencies:
  morphix_annotations:
    git:
      url: https://github.com/pablostefan/morphix.git
      path: packages/morphix_annotations
      ref: main
```

No `pubspec.yaml` do **app de catálogo**, o SDK e o seu design system:

```yaml
dependencies:
  my_ds:
    path: ../my_ds
  morphix:
    git:
      url: https://github.com/pablostefan/morphix.git
      path: packages/morphix
      ref: main
```

### 2. Anotar o widget com `@Morphix`

A anotação vai na própria classe do componente. O Morphix lê o construtor e gera as stories e o Playground:

```dart
import 'package:morphix_annotations/morphix_annotations.dart';

/// Botão de ação principal do design system.
@Morphix(
  args: {'label': 'Continuar'},
  figmaUrl: 'https://www.figma.com/design/example/My-DS',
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

Isso gera as stories **Primary**, **Secondary** e **Danger** (uma por valor do enum), **Loading** (do `bool`), **Disabled** (`onPressed: null`) e um **Playground** com 4 knobs. O id e o título vêm do nome da classe, a descrição do comentário `///`, a categoria da pasta (`widgets/actions/` vira `Actions`) e o caminho usado para marcar o componente na PR é o próprio arquivo.

| Opção de `@Morphix` | Padrão | Para que serve |
| :--- | :--- | :--- |
| `args` | `{}` | Valores para parâmetros do construtor. Só é obrigatório para tipos que o Morphix não sabe preencher (tudo que não é `String`, `bool`, número, enum ou callback). |
| `auto` | `true` | Gera stories a partir do construtor. |
| `playground` | `true` | Gera a story `Playground` com knobs. |
| `maxBoolStories` | `3` | Quantos parâmetros `bool` ganham story própria. |
| `id`, `title`, `description`, `category`, `tags`, `figmaUrl`, `defaultDark` | derivados | Sobrescrevem o que o Morphix deduz. |

Para uma story que não dá para gerar, escreva uma função com `@Story` em qualquer arquivo que o catálogo escaneia:

```dart
@Story(DsButton, name: 'Texto longo')
Widget dsButtonLongLabel(BuildContext context) =>
    DsButton(label: 'Confirmar e continuar para o pagamento', onPressed: () {});
```

O catálogo escaneia o próprio `lib/` e os `widgets_dirs` do `morphix.yaml`.

### 3. Gerar o catálogo e configurar `main.dart` (com suporte opcional Multi-Brand)

```bash
dart run morphix generate   # ou: dart run morphix serve (gera e abre no Chrome)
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
      // Opcional: seletor de marca/tema sincronizado no catálogo local e no Studio
      // themePresets: [
      //   MorphixThemePreset(id: 'core', name: 'Core', lightTheme: coreLight, darkTheme: coreDark),
      //   MorphixThemePreset(id: 'alt', name: 'Alt Brand', lightTheme: altLight),
      // ],
    ),
  );
}
```

### 4. Gerar CI, configuração e validar o ambiente com `morphix doctor`

```bash
dart run morphix init --with-example
cd morphix_ds_catalog && dart run morphix generate
cd .. && dart run morphix doctor
```

O comando `morphix init` detecta automaticamente `widgets_dirs`, cria o `morphix.yaml` e gera `.github/workflows/morphix.yml` pronto para preview, pixel diff, cleanup e `/morphix approve`:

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

## Configuração (`morphix.yaml`)

```yaml
catalog_dir: morphix_ds_catalog
base_branch: main
widgets_dirs:
  - morphix_design_system
  - morphix_ds_catalog/lib
test_dirs:
  - packages/morphix
  - morphix_ds_catalog
diff:
  themes:
    - light
    - dark
  viewport: 600x380
  text_scale: 1.0
  threshold: 0.12
  max_allowed_percent: 0
  fail_on_changes: false
  approval_label: morphix-approved
```

| Chave em `diff` | Padrão | Descrição |
| :--- | :--- | :--- |
| `themes` | `[light, dark]` | Lista de temas capturados pelo CI (`light`, `dark`). |
| `viewport` | `600x380` | Resolução fixa da captura Base vs Head. |
| `text_scale` | `1.0` | Escala tipográfica aplicada na captura (`1.0`, `1.2`, etc.). |
| `threshold` | `0.12` | Tolerância por canal RGB do `pixelmatch` (`0` a `1`). |
| `max_allowed_percent` | `0` | Percentual máximo tolerado antes de sinalizar alteração visual. |
| `fail_on_changes` | `false` | Se `true`, bloqueia o Check Run `Morphix Visual Review` até receber `/morphix approve` ou `approval_label`. |
| `approval_label` | `morphix-approved` | Nome da label de aprovação visual na PR. |

---

## Estrutura do Monorepo

```text
morphix/
├── packages/morphix_annotations/ # Anotações @Morphix e @Story (Dart puro, sem Flutter)
├── packages/morphix/        # SDK Flutter reutilizável (MorphixKnobs, MorphixThemePreset, CLI generate/serve/init/doctor)
├── studio/                  # Morphix Compare Studio (React + TypeScript + Vite)
├── tools/visual-diff/       # Runner headless Playwright + pixelmatch (multi-tema + bounding-box contentDiffPercent)
├── morphix_design_system/   # Pacote de exemplo do Design System em Flutter (DsButton, DsBadge)
├── morphix_ds_catalog/      # Catálogo Flutter de exemplo (app gerado + stories extras com @Story)
├── scripts/preview-local.sh # Script local para build completo (Studio + Flutter Web)
├── morphix.yaml             # Configuração de diretórios e matriz do Visual Diff / Review Gate
├── .github/workflows/
│   ├── reusable-preview.yml # Pipeline reutilizável de CI/CD, Pixel Diff Light+Dark e Check Run Gate
│   ├── reusable-approve.yml # Handler reutilizável de /morphix approve e /morphix reset
│   ├── reusable-cleanup.yml # Limpeza automática de previews de PRs fechadas no gh-pages
│   ├── release-studio.yml   # Publica morphix-studio-dist.tar.gz e morphix-visual-diff.tar.gz em tags v*
│   ├── ds-preview.yml       # Workflow principal de dogfooding deste repositório
│   ├── morphix-approve.yml  # Trigger issue_comment para aprovação visual neste repositório
│   └── cleanup-preview.yml  # Limpeza fallback quando uma branch é deletada fora de uma PR
└── docs/
    ├── assets/              # Capturas reais do Morphix Studio exibidas no README
    ├── pr-compare.md        # Guia de validação visual em PRs e modos de comparação
    └── morphix-playbook.md  # Playbook técnico de arquitetura, manifesto e contratos
```

---

## Execução Local

Requer **Flutter (`stable`)**, **Dart `^3.11.4`** e **Node.js `22`**.

### Catálogo Flutter para desenvolvimento diário

```bash
cd morphix_ds_catalog
flutter pub get
dart run morphix generate
flutter test
flutter run -d chrome
```

### Morphix Studio + Flutter Web completos em ambiente local

```bash
./scripts/preview-local.sh 4173
```

Ou rode somente a interface do `studio/` em modo demo interativo:

```bash
cd studio
npm install
npm run dev
```

---

## Documentação Adicional

- [docs/pr-compare.md](docs/pr-compare.md) — Checklist de validação visual em Pull Requests, modos de comparação, atalhos e troubleshooting.
- [docs/morphix-playbook.md](docs/morphix-playbook.md) — Playbook técnico detalhado: contratos de `morphix_manifest.json`, `postMessage` e publicação no GitHub Pages.
- [packages/morphix/README.md](packages/morphix/README.md) — Referência do pacote Flutter `morphix` e seus comandos CLI.
