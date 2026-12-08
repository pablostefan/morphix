# Contratos do Morphix

Formatos que o CLI, o app de catálogo (Flutter) e o Morphix Studio (React) trocam entre si. O Studio só aceita `schemaVersion: 1` no manifesto e no relatório: mudanças nesses formatos são aditivas.

## 1. Manifesto (`<branch>/morphix_manifest.json`)

Gerado por `dart run morphix generate` (e pelo `ci`) junto com o catálogo em `.dart_tool/morphix/catalog/web/`. O bloco `build` é carimbado pelo `morphix ci` na hora do build.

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
      "title": "Ds Button",
      "description": "Botao de acao principal.",
      "category": "Actions",
      "tags": ["button", "cta"],
      "sourcePaths": ["morphix_design_system/lib/src/widgets/actions/ds_button.dart"],
      "previewFiles": ["morphix_design_system/lib/src/widgets/ds_button_stories.dart"],
      "figmaUrl": "https://www.figma.com/design/example/Morphix-DS",
      "stories": [
        { "id": "primary", "name": "Primary", "defaultDark": false },
        { "id": "playground", "name": "Playground", "defaultDark": false }
      ]
    }
  ]
}
```

`sourcePaths` (arquivo da classe com `@Morphix`) e `previewFiles` (arquivos com `@Story`) são relativos à raiz do repositório, como os caminhos do `git diff`: é assim que o `ci` marca os componentes alterados na PR.

## 2. `postMessage` entre o Studio e o catálogo (`?embed=1`)

As mensagens são strings JSON.

- **Studio → Flutter, `sync`**: `{ source: 'morphix-studio', type: 'sync', componentId, storyId, theme, brand, textScale, bg, zoom, knobs }`. `storyId: '__all__'` mostra todas as stories do componente em grade; `knobs` leva os valores alterados, `{ [knobId]: value }`.
- **Studio → Flutter, `ping`**: `{ source: 'morphix-studio', type: 'ping' }`. O catálogo responde com `ready`.
- **Flutter → Studio, `ready`**: `{ source: 'morphix-flutter', type: 'ready', componentId, storyId, found, theme, brand, brands, knobs, contentWidth, contentHeight }`. `contentWidth`/`contentHeight` (tamanho renderizado da story) alimentam o zoom **Fit**; não vêm na grade `__all__`.

## 3. Layout dos previews publicados

O mesmo em qualquer destino (`gh-pages`, bucket ou artifact):

```text
<raiz>/
├── .nojekyll
├── index.html + assets/      <- Morphix Studio
├── morphix-branches.json     <- índice das branches publicadas (gerado a cada publicação)
├── main/                     <- build Flutter Web + morphix_manifest.json
│   ├── ds_button/index.html  <- atalho: redireciona para ../?component=ds_button
│   └── ...
└── feat-minha-branch/        <- build da PR + morphix-diff/
    └── morphix-diff/
        ├── report.json       <- % por componente e story, em cada tema
        └── <componente>/<story>/
            ├── {base,head,diff}.png        <- primeiro tema de diff.themes
            └── <tema>/{base,head,diff}.png <- demais temas
```

O nome da pasta é o slug da branch: minúsculas, e tudo fora de `a-z 0-9 . _ -` vira `-`.
