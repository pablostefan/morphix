# Padrões Visuais e de UX do Morphix Studio

Guia prático de consistência visual e usabilidade para qualquer alteração na UI do Morphix Studio (`studio/`). Deve ser seguido antes de abrir PRs que adicionem telas, controles, estilos ou textos.

---

## 1. Tokens e Temas (Dark / Light)

- Use **sempre** as variáveis definidas em `studio/src/styles/tokens.css` — nunca fixe cores hexadecimais em componentes ou CSS de módulo (exceto cores semânticas já previstas).
- Tokens principais de superfície e borda:
  - `--bg-app`: fundo raiz do shell e inputs base.
  - `--bg-surface`: barras principais (`TopBar`, `Sidebar`, `Inspector`, cards do `ImpactCenter`).
  - `--bg-elevated`: superfícies elevadas (`PlaygroundChoice`, `.ref-pill`, botões secundários, segmented containers).
  - `--bg-hover`: estado ativo de abas/pills e hover de itens interativos.
  - `--border-subtle` / `--border-strong`: divisores e bordas de campos/botões.
  - `--text-primary` / `--text-secondary` / `--text-muted`: hierarquia tipográfica.
- Toda UI nova precisa ser verificada nos temas **Dark** e **Light** (`[data-studio-theme='dark']` e `[data-studio-theme='light']`), incluindo `PlaygroundChoice` e popovers.

---

## 2. Disciplina da Cor de Acento (`--accent-primary`)

**Fechar.** Use `icon-btn ghost` com o ícone `X` de 15 ou 16 px e nome acessível traduzido. Mantenha fundo e borda transparentes em repouso, fundo neutro ao passar o mouse e foco visível por teclado.

**Foco e seleção.** Use `--focus-ring` (cinza de alto contraste em ambos os temas) para foco de teclado, buscas e campos. Nunca use laranja na borda, sombra ou contorno de foco. Preserve o anel inteiro mesmo em grupos recortados. A seleção usa fundo neutro `--bg-hover` e texto primário.

Use `PlaygroundChoice` como seletor compartilhado em todo o Studio. Abra a lista abaixo do controle, com 6 px de distância, superfície `--bg-elevated` e borda neutra; mostre um check à direita da opção selecionada e mantenha o valor atual visível. Uma única opção vira texto fixo. Não mostre foco grosso após clique; preserve o foco visível por teclado. Ofereça navegação por setas, confirmação por Enter e fechamento por Escape. A escala de texto tem um único controle no topo, separado do zoom da tela.

A cor de acento (`--accent-primary`, laranja) deve chamar atenção apenas para o que é primário ou indica alteração:

- **Permitido:**
  - CTA primário (`.action-btn.primary`, ex.: `Aprovar mudanças`).
  - Linha divisória da `Cortina` e preset ativo da cortina (`0%`, `50%`, `100%`).
  - Marcação de alteração/revisão (ponto de mudança semântica no `VoiceOver`, nó alterado no grafo).
- **Proibido:**
  - Usar sublinhado laranja (`border-bottom` ou `box-shadow: inset 0 -2px var(--accent-primary)`) dentro de segmented controls, pills arredondados ou abas (`TopBar`, `CompareToolbar`, `Inspector`, `PixelDiffView`). Isso cria duas linguagens visuais concorrentes.
  - Deixar estado `active` visualmente preso em botão de popover (`Exibição`) depois que o menu fecha por clique fora (`Popover` deve limpar o foco residual via `blur()`).

---

## 3. Segmented Controls e Abas

- O estado ativo de abas e segmented controls usa **superfície elevada (`--bg-hover`)**, texto `--text-primary` e `border-radius: 6px` (ou `var(--radius-md)`), alinhado ao padrão de `.view-tab.active`.
- Na revisão, a lateral exibe apenas alterações, com busca, grupos recolhíveis e marcação por item. Marcar como revisado mantém o item na lista.
- Antes e Depois usam o mesmo fundo pontilhado e a mesma moldura do Playground. O celular padrão mede 390 × 844 px. No modo Ajustar, preserve 24 px de respiro vertical de cada lado.
- Em **Impacto**, use a mesma superfície neutra nas abas, filtros ativos e itens selecionados de Alterações e Versões. Em Suporte, mantenha o estado escrito por extenso. Use as cores semânticas de `ic-pill` como reforço para triagem, defeito confirmado e itens fora do escopo.
- **Legibilidade responsiva:** em viewports largos (`> 1180px`), os botões exibem ícone + rótulo; em larguras estreitas, recolhem os rótulos para ícone mantendo `title` e `aria-label` completos.

---

## 4. Seletores e Controles de Formulário

- Use `PlaygroundChoice` para escolhas em todo o Studio, com lista abaixo do controle, seleção marcada por check à direita, foco visível por teclado e sem foco grosso após clique. Não implemente variantes com `<select>` nativo, chevron próprio ou `::picker-icon`.
- Campos numéricos/texto no `KnobsPanel` só exibem `knob-id-tag` quando o `id` não está já contido no rótulo (evite redundâncias como `Habilitado (onPressed)` + `onPressed`).

---

## 5. Sidebar Esquerda e Árvore de Stories

- **Seleção única:** quando um componente pai possui stories e está selecionado, a linha do pai usa estado `.expanded` (título em semibold, sem card/fundo selecionado competindo com a story filha). Apenas o `.story-item.active` recebe fundo `--bg-hover`.
- **Árvore legível:** stories aninhadas ficam em `.story-sublist` com linha-guia vertical sutil (`border-left: 1px solid var(--border-subtle)`).
- **Indicadores pontuais:** use `.story-diff-dot` apenas em stories com mudança visual real (não use bullets `•` soltos em itens sem alteração).
- **Prevenção de truncamento:** badges secundários como `via <Componente>` (`.component-impact-sub`) devem quebrar para uma sublinha abaixo de `.component-name`, preservando o nome completo do componente ao lado da porcentagem.
- **Navegação do catálogo** — Agrupe os itens em Componentes, Páginas e Fluxos, nessa ordem. Cada botão exibe a contagem após a filtragem e abre seus itens logo abaixo, com as categorias internas quando úteis. Oculte grupos vazios. O manifesto identifica fluxos pela combinação de `kind: page` e tag `morphix:flow`. Itens sem `kind` são componentes.
- **Seleção e busca** — Um link direto abre o grupo do item selecionado. A busca revela resultados mesmo nos grupos recolhidos. Ao limpar, preserve os grupos que estavam abertos e o da seleção atual.
- **Filtros:** pills de filtro no topo da sidebar (`Alterados`, `Pendentes`, `Todos`) devem caber em uma única linha sem reticências nos textos e contadores.

---

## 6. Badges e Pílulas de Status / Diff

- Padrão único em toda a sidebar e painéis: `height: 20px`, `line-height: 20px`, `padding: 0 6px`, `border-radius: 5px`, `font-size: 11px`, `font-weight: 500`, `border: none`.
- Evite misturar pills com borda e sem borda na mesma lista.
- **Consistência entre Sidebar, Inspetor e Impacto:**
  - Porcentagens por story acompanham o tema ativo (`stageTheme`: `Claro` ou `Escuro`).
  - Componentes marcados como modificados no código, mas com `0.00%` de diferença visual no relatório, exibem o pill neutro `0%` com tooltip explicativo em vez de badge `Modificado` laranja competindo com porcentagens.

---

## 7. Zero Duplicidade, Camadas (`z-index`) e Empty States

- **Controle único por ação:**
  - No painel de propriedades, agrupe variações equivalentes em um seletor. Preserve exemplos e estados que não tenham uma propriedade correspondente.
  - No desktop, um único toggle `[ | ]` na `CompareToolbar` para abrir/fechar o `Inspector` (sem botão `×` duplicado dentro das abas).
  - Quando o painel se sobrepõe à prévia, ofereça fechamento visível e por Escape. Use o mesmo limite de largura no CSS e no estado inicial.
  - Um único botão `Exportar` em `Impacto > Alterações` deve preservar os dois escopos, lista filtrada e PR selecionada. A lista deve continuar disponível sem seleção.
  - Diferencie relatório indisponível de comparação concluída sem diferenças. Mostre zero apenas quando houver medição.
- **Camadas (`z-index`):**
  - Controles flutuantes do palco (`.overlay-controls-bar`): `z-index: 10`.
  - Popovers (`.popover-menu`): `z-index: 70` (sempre acima de qualquer controle de palco/cortina).
- **Empty states:** colunas/painéis sem conteúdo usam card estruturado e centralizado (`.inspector-empty-card` com ícone + título + descrição curta) em vez de texto solto no topo de uma coluna vazia.
- **Indicadores pontuais:** pontos de alerta (como mudanças semânticas na aba `VoiceOver`) precisam de tooltip claro informando o significado e a contagem.

---

## 8. Responsividade e Palco de Comparação

- **TopBar:** `.topbar-center` usa `flex: 1 1 0; min-width: 0; overflow: hidden;` e `.topbar-right` usa `flex: 0 0 auto;` para que seletores de branch encolham com elipse sem colidir com `Compartilhar`, `Recarregar`, `Guia` ou `?` (inclusive em `1024px` e `874px`). Abaixo de `1024px`, `#copy-share-link-btn` recolhe o texto mantendo o ícone; o bloco `.review-progress` é ocultado por completo (nunca deixe a barra órfã sem texto).
- **Modos de comparação:** `Lado a lado` mantém 2 colunas em desktop e tablet (`max-width: 640px` para empilhar), preservando distinção em relação ao modo `Empilhado`. `Alternar A/B` identifica explicitamente os chips `Base` e `Head`.
- **Palco sem recorte:** `.pane-stage-body` e `.overlay-stage-well` usam `align-items: safe center; justify-content: safe center;` com `margin: auto` em `.viewport-frame-wrapper:not(.auto-fill)` para que páginas altas em `100%` possam rolar até o topo e o rodapé sem corte.
- **Inspector responsivo:** só fecha automaticamente quando o viewport cruza de `>= 840px` para `< 840px`, nunca ao passar de `1280px` para `1024px`.
- **Banners contextuais:** mensagens que mencionam propriedades só exibem esse trecho quando o Inspetor está aberto (`inspectorOpen`).

---

## 9. Textos e Internacionalização (`PT-BR` / `EN`)

- Texto-fonte no JSX fica sempre em inglês e é traduzido via `useT()` com entrada obrigatória em `studio/src/lib/pt.ts`.
- Não deixe strings cruas de dados na UI (ex.: `light`/`dark`, `snake_case` de IDs de stories no `A11yPanel`), use unidades (`px` em dimensões) e respeite concordância singular/plural (`1 story alterada` vs `N stories alteradas`).

---

## 10. Checklist Rápido de PR (Studio UI)

- [ ] Cores e bordas usam apenas tokens de `tokens.css` (validado em Dark e Light).
- [ ] Zero sublinhados laranjas em abas ou segmented controls.
- [ ] Todos os seletores de escolha usam `PlaygroundChoice`; o foco por teclado permanece visível e o clique não deixa foco grosso.
- [ ] Novas strings em inglês têm tradução em `studio/src/lib/pt.ts`.
- [ ] Layout testado em `1440px`, `1024px` e `874px` sem colisão na `TopBar` nem sobreposição de controles.
- [ ] `cd studio && npm test && npm run build` passando.
