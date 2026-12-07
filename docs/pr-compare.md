# PR Compare no Morphix Studio

Este guia descreve como validar visualmente componentes alterados em Pull Requests usando o **Morphix Compare Studio**.

## Fluxo automatico na PR

Quando uma PR e aberta ou atualizada, o workflow reutilizavel `reusable-preview.yml`:

1. Valida `dart run morphix generate --check`, `flutter analyze` e `flutter test`.
2. Compila o catalogo Flutter Web da branch Head com `--pwa-strategy=none` e cache-busting em `flutter_bootstrap.js` e `main.dart.js`.
3. Captura snapshots Base vs Head em navegador headless (`tools/visual-diff`) em Light + Dark (conforme `morphix.yaml`), gerando `morphix-diff/report.json` com `%` por bounding-box do componente (`contentDiffPercent`) + `%` da tela e imagens `base.png`, `head.png` e `diff.png`.
4. Atualiza atomicamente o `gh-pages` (Morphix Studio na raiz + `<branch-slug>/` + `morphix-branches.json`).
5. **Somente apos o publish concluir**, publica o comentario `<!-- morphix-pr-compare -->` com status (`Novo`, `Alterado`, `Removido`), `%` de Pixel Diff e miniaturas Base/Heatmap/Head.
6. Publica o Check Run nativo **`Morphix Visual Review`**. Quando `fail_on_changes: true` estiver ativo no `morphix.yaml`, a revisao visual pode ser aprovada comentando `/morphix approve` na PR ou aplicando a label configurada (`morphix-approved`).
7. Quando a PR e fechada (`closed`) ou a branch e deletada, `reusable-cleanup.yml` remove `<branch-slug>/` do `gh-pages` e atualiza o comentario.

## Modos de comparacao no Studio

1. **Lado a lado (`1`)**: Base e Head simultaneos com redimensionamento sincronizado de viewport.
2. **Empilhado (`2`)**: ideal para componentes largos (headers, barras, tabelas).
3. **Cortina (`3`)**: Base e Head sobrepostos com divisor arrastavel em 60fps para comparar pixel a pixel.
4. **Sobreposicao (`4`)**: controle de opacidade (Onion Skin) de `0%` a `100%` para revelar desvios de 1-2px.
5. **Alternar A/B (`5` / `Espaco`)**: alternancia instantanea no mesmo ponto (manual ou auto-alternar).
6. **Diff (`6`)**: exibe o **Snapshot CI** em Light ou Dark (Tríptico `Base` / `Heatmap Diff` / `Head`, Heatmap em tela cheia ou cortina entre imagens) destacando o `%` do componente e da tela, alem do **Live Diff** via `mix-blend-mode: difference` (`1x`/`2x`/`4x`).

## Controles sincronizados (zero reload via `postMessage`)

- **Stories & Visao Geral (`Todas`)**: alterne variantes (`Primary`, `Secondary`, `Danger`, `Disabled`, `Loading`, `Playground`) ou abra **Todas (N)** para comparar todas as stories em grade de uma vez. Badges `%` indicam em quais stories houve diferenca visual.
- **Knobs interativos**: em stories com `MorphixKnobs` (ex.: `Playground`), edite texto, flags booleanas, numeros e opcoes ao vivo — ambos os builds Base e Head refletem imediatamente.
- **Especificacao Figma**: quando `figmaUrl` e informado na anotacao `@MorphixPreview`, o botao **Figma** abre um painel lateral integrado com o embed do Figma e atalho direto.
- **Multi-Marca (Brand)**: quando o catalogo registra multiplos `MorphixThemePreset`, o seletor de marca sincroniza Base e Head instantaneamente.
- **Viewports**: `Auto`, `Mobile (375x667)`, `Tablet (768x1024)`, `Desktop (1280x800)` + rotacao retrato/paisagem.
- **Tema (`T`)**: `Light` e `Dark` sincronizados em Base, Head e nos snapshots CI do modo Diff.
- **Escala de fonte**: `1.0x`, `1.25x`, `1.5x`, `2.0x`.
- **Fundo do palco**: `Tema`, `Claro`, `Escuro` ou `Grid` quadriculado.
- **Checklist, Pendentes & Review Gate**: filtre componentes `Pendentes`, marque itens revisados na sidebar e clique na pill de revisao no topo para copiar `/morphix approve` ou abrir a PR direto no GitHub.

## Atalhos de teclado

| Tecla | Acao |
| --- | --- |
| `1` .. `6` | Trocar modo de comparacao (inclui `Diff` no `6`) |
| `Espaco` | Alternar Base / Head no modo A/B |
| `T` | Alternar Light / Dark do componente |
| `J` / `K` | Proximo / anterior componente |
| `[` | Recolher / expandir sidebar |
| `R` | Recarregar builds Base e Head |
| `C` | Copiar link preservando estado |
| `?` | Abrir modal de atalhos |

## Troubleshooting rapido

- **Build mudou na PR mas o Studio mostra estado antigo**: verifique se o step `Patch cache-busting, manifest metadata, and component redirects` executou no workflow da branch e use `R` para recarregar os iframes com novo timestamp.
- **Componente novo mostra "nao existe neste build" na Base**: comportamento esperado quando um componente acabou de ser criado na branch Head e ainda nao existe na `main`.
- **PR de fork**: por seguranca do GitHub Actions, PRs vindas de forks executam validacao e testes (`generate --check`, `analyze`, `test`), mas nao publicam em `gh-pages`.
