# Morphix Playbook (SDK + React Studio + Reusable Pipeline)

Este documento detalha a arquitetura do Morphix v1 e como adota-lo em qualquer repositorio Flutter.

## 1. Visao geral da arquitetura

O Morphix separa o runtime Flutter (enxuto no repo do cliente) da interface web de comparacao:

1. **SDK Flutter (`packages/morphix`)**:
   - Anotacao `@MorphixPreview` sem `build_runner`.
   - CLI puro em Dart (`dart run morphix generate`) que gera `lib/morphix_catalog.g.dart` e `web/morphix_manifest.json`.
   - `MorphixApp`: oferece catalogo local completo quando rodado direto (`flutter run`) e palco limpo (`?embed=1`) quando montado em iframes do Studio.
2. **Morphix Studio (`studio/`)**:
   - App React + TypeScript + Vite publicado na raiz do `gh-pages`.
   - Consome `morphix-branches.json` e `<branch>/morphix_manifest.json`.
   - Sincroniza estado com os iframes Base e Head sem recarregar o CanvasKit usando `postMessage`.
3. **Pipeline Reutilizavel (`.github/workflows/reusable-preview.yml`)**:
   - Lida com `morphix.yaml` do repositorio consumidor.
   - Em repositorios externos, baixa primeiro o bundle pre-compilado `morphix-studio-dist.tar.gz` publicado via `.github/workflows/release-studio.yml` (sem precisar rodar `npm ci` no repo cliente), com fallback automatico para build de `studio/`.
   - Roda checks (`dart run morphix generate --check`, `flutter analyze`, `flutter test`), builda Flutter Web, publica atomicamente no `gh-pages` e comenta na PR somente apos o publish concluir (com status `Novo`, `Alterado`, `Removido`).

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
      "sourcePaths": ["morphix_design_system/lib/src/widgets/ds_button.dart"],
      "previewFiles": ["lib/src/components/ds_button_preview.dart"],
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
  `JSON.stringify({ source: 'morphix-studio', type: 'sync', componentId, storyId, theme, textScale, bg, zoom, knobs })`
  (onde `storyId: '__all__'` renderiza todas as stories do componente em grade e `knobs` carrega overrides `{ [knobId]: value }`).
- **Studio → Flutter (`ping`)**:
  `JSON.stringify({ source: 'morphix-studio', type: 'ping' })`
- **Flutter → Studio (`ready`)**:
  `JSON.stringify({ source: 'morphix-flutter', type: 'ready', componentId, storyId, found, knobs, components })`

## 4. Layout do `gh-pages`

```text
gh-pages/
├── .nojekyll
├── index.html + assets/      <- Morphix Studio (React)
├── morphix-branches.json     <- Indice gerado de todas as branches publicadas
├── main/                     <- Flutter Web build + morphix_manifest.json
│   ├── ds_button/index.html  <- Redirect direto legado/compatibilidade
│   └── ...
└── feat-minha-branch/        <- Flutter Web build + morphix_manifest.json
```

## 5. Adocao em outro repositorio (4 passos)

1. Adicionar `morphix` no `pubspec.yaml` do catalogo.
2. Anotar widgets ou funcoes builder com `@MorphixPreview(...)`.
3. Rodar `dart run morphix generate` e usar `morphixGeneratedComponents` no `MorphixApp`.
4. Rodar `dart run morphix init` para criar `morphix.yaml` e `.github/workflows/morphix.yml`, e habilitar GitHub Pages na branch `gh-pages` (`/`).

## 6. Limpeza automatica de branches

O workflow `.github/workflows/cleanup-preview.yml` escuta eventos `delete` de branches e remove automaticamente a pasta `<branch-slug>/` do `gh-pages` (protegendo `main` e `master`), regenerando `morphix-branches.json`.
