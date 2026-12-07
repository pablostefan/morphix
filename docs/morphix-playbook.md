# Morphix Playbook (SDK + React Studio + Reusable Pipeline)

Este documento detalha a arquitetura do Morphix v1 e como adota-lo em qualquer repositorio Flutter.

## 1. Visao geral da arquitetura

O Morphix separa o runtime Flutter (enxuto no repo do cliente) da interface web de comparacao:

1. **SDK Flutter (`packages/morphix`)**:
   - Anotacao `@Morphix` na classe do widget (stories e Playground gerados a partir do construtor) e `@Story` para stories extras, sem `build_runner`.
   - CLI puro em Dart (`dart run morphix generate`, `init` e `doctor`) que gera `lib/morphix_catalog.g.dart` e `web/morphix_manifest.json`.
   - `MorphixApp`: oferece catalogo local completo quando rodado direto (`flutter run`), suporte multi-brand (`MorphixThemePreset`) e palco limpo (`?embed=1`) quando montado em iframes do Studio.
2. **Morphix Studio (`studio/`)**:
   - App React + TypeScript + Vite publicado na raiz do `gh-pages`.
   - Consome `morphix-branches.json`, `<branch>/morphix_manifest.json` e `morphix-diff/report.json`.
   - Sincroniza estado com os iframes Base e Head sem recarregar o CanvasKit usando `postMessage`, com filtro de pendentes, popover de aprovacoes, painel Figma lateral e guia rapido de adocao.
3. **Pipeline Reutilizavel (`.github/workflows/reusable-preview.yml` e `reusable-approve.yml`)**:
   - Lida com `morphix.yaml` (incluindo o bloco `diff:` com temas `light` + `dark`, viewport, threshold, `max_allowed_percent`, `fail_on_changes` e `approval_label`).
   - Em repositorios externos, baixa os bundles pre-compilados `morphix-studio-dist.tar.gz` e `morphix-visual-diff.tar.gz` publicados via `.github/workflows/release-studio.yml`, com fallback automatico para fonte.
   - Roda checks (`dart run morphix generate --check`, `flutter analyze`, `flutter test`), builda Flutter Web, executa Pixel Diff headless Light + Dark com calculo por bounding-box do widget (`contentDiffPercent`), publica atomicamente no `gh-pages`, comenta na PR e cria o Check Run nativo `Morphix Visual Review` (liberado com `/morphix approve`).

## 2. Contrato de Manifesto (`web/morphix_manifest.json`)

```json
{
  "schemaVersion": 1,
  "build": {
    "branch": "main",
    "branchSlug": "main",
    "sha": "25d8ced...",
    "shortSha": "25d8cedb874f",
    "builtAt": "2026-12-07T03:00:00Z"
  },
  "components": [
    {
      "id": "ds_button",
      "title": "DS Button",
      "description": "Botao de acao principal.",
      "category": "Actions",
      "tags": ["button", "cta"],
      "sourcePaths": ["morphix_design_system/lib/src/widgets/actions/ds_button.dart"],
      "previewFiles": ["morphix_ds_catalog/lib/src/stories/ds_button_stories.dart"],
      "figmaUrl": "https://www.figma.com/design/example/Morphix-DS",
      "stories": [
        { "id": "primary", "name": "Primary", "defaultDark": false },
        { "id": "playground", "name": "Playground", "defaultDark": false }
      ]
    }
  ]
}
```

## 3. Contrato `postMessage` (Studio ↔ Flutter Embed)

- **Studio → Flutter (`sync`)**:
  `JSON.stringify({ source: 'morphix-studio', type: 'sync', componentId, storyId, theme, brand, textScale, bg, zoom, knobs })`
  (onde `storyId: '__all__'` renderiza todas as stories do componente em grade e `knobs` carrega overrides `{ [knobId]: value }`).
- **Studio → Flutter (`ping`)**:
  `JSON.stringify({ source: 'morphix-studio', type: 'ping' })`
- **Flutter → Studio (`ready`)**:
  `JSON.stringify({ source: 'morphix-flutter', type: 'ready', componentId, storyId, found, theme, brand, brands, knobs, components })`

## 4. Layout do `gh-pages`

```text
gh-pages/
├── .nojekyll
├── index.html + assets/      <- Morphix Studio (React)
├── morphix-branches.json     <- Indice gerado de todas as branches publicadas
├── main/                     <- Flutter Web build + morphix_manifest.json
│   ├── ds_button/index.html  <- Redirect direto legado/compatibilidade
│   └── ...
└── feat-minha-branch/        <- Flutter Web build + morphix_manifest.json + morphix-diff/
    └── morphix-diff/
        ├── report.json       <- Diff por bounding-box + viewport em Light e Dark
        └── <component>/<story>/
            ├── {base,head,diff}.png        <- Tema primario (Light)
            └── dark/{base,head,diff}.png   <- Variantes secundarias (Dark)
```

## 5. Adocao em outro repositorio (4 passos)

1. Adicionar `morphix` (`ref: v0.3.0`) no `pubspec.yaml` do catalogo.
2. Anotar a classe do widget com `@Morphix(...)` e, se precisar, funcoes extras com `@Story(MeuWidget)`.
3. Rodar `dart run morphix generate` e usar `morphixGeneratedComponents` (e `themePresets` opcional) no `MorphixApp`.
4. Rodar `dart run morphix init` para criar `morphix.yaml` e `.github/workflows/morphix.yml` (`reusable-preview.yml@v0.3.0`, `reusable-cleanup.yml@v0.3.0` e `reusable-approve.yml@v0.3.0`), rodar `dart run morphix doctor` para validar e habilitar GitHub Pages na branch `gh-pages` (`/`).

## 6. Limpeza automatica e Gate de Revisao Visual

- **`reusable-preview.yml`**: publica o Check Run **`Morphix Visual Review`** na PR conforme `diff.max_allowed_percent`, `diff.fail_on_changes` e a presenca da label `morphix-approved` (configuravel via `diff.approval_label`).
- **`reusable-approve.yml`**: responde aos comentarios `/morphix approve` e `/morphix reset` feitos por colaboradores com acesso de escrita na PR, aplicando/removendo a label e atualizando o Check Run.
- **`reusable-cleanup.yml`**: acionado automaticamente em `pull_request: [closed]` para remover `<branch-slug>/` do `gh-pages`, atualizar `morphix-branches.json` e sinalizar no comentario da PR.
- **`cleanup-preview.yml`**: fallback para eventos `delete` de branch feitos diretamente fora de Pull Requests (protegendo `main` e `master`).
