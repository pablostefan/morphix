# PR Compare no Morphix Studio

Este guia descreve como validar visualmente componentes alterados em Pull Requests usando o **Morphix Compare Studio**.

## Fluxo automatico na PR

Quando uma PR e aberta ou atualizada, o `dart run morphix ci` (pela Action, pelo template do Azure ou do GitLab):

1. Confere se `lib/morphix_catalog.g.dart` e `web/morphix_manifest.json` estao em dia (`MX-104` se nao estiverem).
2. Compila o catalogo Flutter Web da branch Head com `--pwa-strategy=none` e cache-busting em `flutter_bootstrap.js` e `main.dart.js`.
3. Pega a Base publicada pela branch principal. Se ainda nao existir, compila a Base no proprio job (`diff.base_build`).
4. Captura Base e Head em navegador headless (`tools/visual-diff`) em Light e Dark, gerando `morphix-diff/report.json` com o `%` do componente (`contentDiffPercent`), o `%` da tela e as imagens `base.png`, `head.png` e `diff.png`.
5. Publica no destino de `previews.target` (gh-pages, bucket ou artifact): Studio na raiz, `<branch-slug>/` e `morphix-branches.json`.
6. So depois do publish, cria ou atualiza o comentario `<!-- morphix-pr-compare -->` com o veredito, a tabela de componentes e miniaturas Base/Diff/Head.
7. Marca o status **`Morphix Visual Review`** (Check Run no GitHub, PR status no Azure, commit status no GitLab). Com `fail_on_changes: true`, ele falha ate a label `morphix-approved` ser aplicada (no GitHub tambem vale `/morphix approve`).
8. Quando a PR e fechada, o preview `<branch-slug>/` e removido.

Detalhes de cada CI, permissoes e codigos de erro: [ci.md](ci.md).

## Modos de comparacao no Studio

A barra do Studio mostra os três modos principais; os outros ficam no menu **⋯**.

1. **Side by side (`1`)**: Base e Head lado a lado (empilhados no celular), com o mesmo zoom e viewport.
2. **Swipe (`2`)**: Base e Head sobrepostos com divisor arrastável para comparar pixel a pixel.
3. **Diff (`3`)**: exibe o **CI snapshot** em Light ou Dark (Triptych `Base` / `Heatmap` / `Head`, Heatmap em tela cheia ou Swipe entre imagens) destacando o `%` do componente e da tela, além do modo **Live** via `mix-blend-mode: difference` (`1x`/`2x`/`4x`).
4. **Stacked (`4`)**: um abaixo do outro, ideal para componentes largos (headers, barras, tabelas).
5. **Onion skin (`5`)**: controle de opacidade de `0%` a `100%` para revelar desvios de 1-2px.
6. **Blink A/B (`6` / `Space`)**: alternância instantânea no mesmo ponto (manual ou automática).

**Zoom automático**: por padrão o zoom fica em **Fit**, que escolhe um nível único para Base e Head a partir do tamanho real do componente (o build Flutter informa o tamanho no `ready`). Dá para fixar `50%` a `300%` no menu de zoom.

## Controles sincronizados (zero reload via `postMessage`)

- **Stories & Visao Geral (`Todas`)**: alterne variantes (`Primary`, `Secondary`, `Danger`, `Disabled`, `Loading`, `Playground`) ou abra **Todas (N)** para comparar todas as stories em grade de uma vez. Badges `%` indicam em quais stories houve diferenca visual.
- **Props interativas**: em stories com `MorphixKnobs` (ex.: `Playground`), edite texto, flags booleanas, numeros e opcoes ao vivo — ambos os builds Base e Head refletem imediatamente.
- **Inspector (`I`)**: painel à direita com as abas **Props** (knobs), **Changes** (`%` por story e tema) e **Figma** (embed quando `figmaUrl` é informado na anotação `@Morphix`).
- **Multi-Marca (Brand)**: quando o catalogo registra multiplos `MorphixThemePreset`, o seletor de marca sincroniza Base e Head instantaneamente.
- **Viewports** (menu **View**): `Fill`, `Mobile (375x667)`, `Tablet (768x1024)`, `Desktop (1280x800)` + rotacao retrato/paisagem.
- **Tema (`T`)**: `Light` e `Dark` sincronizados em Base, Head e nos snapshots CI do modo Diff.
- **Escala de fonte**: `1.0x`, `1.25x`, `1.5x`, `2.0x`.
- **Fundo do palco**: `Tema`, `Claro`, `Escuro` ou `Grid` quadriculado.
- **Revisão & Review Gate**: filtre por `To review`, marque cada componente com **Mark reviewed** (`R`) e use **Approve changes** no rodapé para copiar `/morphix approve` e abrir a PR (GitHub, Azure DevOps ou GitLab).

## Atalhos de teclado

| Tecla | Acao |
| --- | --- |
| `1` `2` `3` | Side by side, Swipe, Diff |
| `4` `5` `6` | Stacked, Onion skin, Blink |
| `Space` | Alternar Base / Head no Blink |
| `T` | Alternar Light / Dark do componente |
| `J` / `K` | Proximo / anterior componente |
| `R` | Marcar componente como revisado |
| `/` | Buscar componente |
| `[` / `I` | Mostrar ou esconder sidebar / inspector |
| `Shift` + `R` | Recarregar builds Base e Head |
| `C` | Copiar link preservando estado |
| `?` | Abrir modal de atalhos |

## Troubleshooting rapido

- **Build mudou na PR mas o Studio mostra estado antigo**: verifique se o step `Patch cache-busting, manifest metadata, and component redirects` executou no workflow da branch e use `Shift` + `R` para recarregar os iframes com novo timestamp.
- **Componente novo mostra "nao existe neste build" na Base**: comportamento esperado quando um componente acabou de ser criado na branch Head e ainda nao existe na `main`.
- **PR de fork**: por seguranca do GitHub Actions, PRs vindas de forks executam validacao e testes (`generate --check`, `analyze`, `test`), mas nao publicam em `gh-pages`.
