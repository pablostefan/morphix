# Auditoria Visual, UX e Bugs do Morphix Studio

Plano de correções levantado a partir de auditoria no navegador + prints reais do usuário sobre o preview publicado do `morphix-ds-playground`.

- **Worktree de trabalho:** `/Users/pablostefan/GitHub/morphix-studio-audit` (`fix/studio-ux-visual-audit`)
- **URL auditada:** `https://pablostefan.github.io/morphix-ds-playground/?compare=1&base=main&head=codex-test-latest-morphix&vbase=e6e1738845ac&vhead=ef0c8d1514e3&changed=banner%2Ccard%2Cdanger_button%2Cds_avatar%2Cds_badge%2Cds_banner%2Cds_button%2Cds_card%2Cds_notice%2Cds_text_field%2Cicon_button%2Corder_history_page%2Csignup_flow&mode=curtain&pr=1&repo=pablostefan%2Fmorphix-ds-playground`
- **Cobertura observada:** modos `Revisar` (`Cortina`, `Lado a lado`, `Diferença visual`, `Empilhado`, `Sobreposição`, `Alternar A/B`), `Catálogo`, `Impacto` (`Alterações`, `Versões`, `Grafo`), abas do Inspetor direito, temas `Dark` e `Light`, idiomas `PT` e `EN`, e viewports `1440px`, `1280x800`, `1024x768` e `~874px`.

---

## Inventário dos achados (`S01`–`S24`)

| ID | Sev | Tipo | Onde | Sintoma observado | Arquivos prováveis |
| --- | --- | --- | --- | --- | --- |
| `S01` | P0 | Bug | `Order History Page`, `Signup Flow` (Base) | Preview Base (`main`) fica em branco/transparente; console lança `Converting object to an encodable object failed: Infinity` em `main.dart.js` | `packages/morphix/lib/src/ui/` / `studio/src/lib/iframeBridge.ts` |
| `S02` | P0 | Bug | Modo `Cortina` (`CompareStage`) | Pill superior esquerdo (`d inspe...`) corta fora da borda esquerda; preview deslocado/cortado deixando área branca vazia | `studio/src/components/CompareStage.tsx`, `studio/src/styles/studio.css` |
| `S03` | P0 | Bug | `Cortina` (`Posição da cortina`) | Texto exibe `58%` enquanto slider (`role="slider"`) informa `50`; botões `0%`/`50%`/`100%` ficam sob popover `Exibição` ou drawer | `studio/src/components/CompareStage.tsx`, `studio/src/styles/studio.css` |
| `S04` | P0 | Bug | `TopBar` → `Trocar Base e Head` | Trocar Base × Head dispara `404` em `main/morphix-diff/report.json` e `main/morphix-review.json`; carga inicial mostra brevemente `"Nenhum componente encontrado"` e `6` requisições abortadas | `studio/src/App.tsx`, `studio/src/lib/manifestLoader.ts` |
| `S05` | P0 | Bug | `TopBar` (`1280px`, `1024px`, `874px`) | Em `874px` o combobox `Branch Head` colide e cobre `Copiar link` e `Recarregar builds`; em `1280px`/`1024px` `"0 de 13 revisados"` some deixando barra órfã; em `1024px` somem Guia e Atalhos (`?`) | `studio/src/components/TopBar.tsx`, `studio/src/styles/studio.css` |
| `S06` | P1 | Bug | `Lado a lado` (`CompareStage`) | Em larguras médias/estreitas (`~874px`), `Lado a lado` empilha Base sobre Head e fica idêntico ao modo `Empilhado` | `studio/src/components/CompareStage.tsx`, `studio/src/styles/studio.css` |
| `S07` | P1 | Bug | `Inspector` (`1024px`, `874px`) | Resize `1280px → 1024px` fecha o Inspetor sozinho; em `~874px` vira drawer flutuante que cobre `Fit`, `Exibição`, `0% 50% 100%` e o rodapé (`ReviewBar`) | `studio/src/App.tsx`, `studio/src/components/Inspector.tsx`, `studio/src/styles/studio.css` |
| `S08` | P1 | UX | `CompareToolbar` + `Inspector` | Botão `Alternar inspetor` (`[ \| ]`) na toolbar duplica o botão `×` (`Fechar inspetor`) na barra de abas da coluna direita | `studio/src/components/Inspector.tsx`, `studio/src/components/CompareToolbar.tsx` |
| `S09` | P1 | UX | `ComponentSidebar` (filtros) | Segmented control `"Alterados 13 Para revisar... \| Todos 13"` trunca o texto e come o contador do segundo filtro | `studio/src/components/ComponentSidebar.tsx`, `studio/src/styles/studio.css` |
| `S10` | P1 | UX | `ComponentSidebar` (`NATIVE PREVIEWS`) | Chips `5.2%` e `via Ds Banner` na mesma linha esmagam o nome do componente (`Ban...`, `Da...`, `Icon ...`) | `studio/src/components/ComponentSidebar.tsx`, `studio/src/styles/studio.css` |
| `S11` | P1 | UX | UI inteira em `PT` | Mistura de PT/EN (`Modified`, `Added`, `All (4)`, `Native previews`, `2 of 2`, `light`, `No visual change; code: ...`, `New component`, `Impact Center`), typos (`e` em vez de `é`, `Nao foi possivel`), IDs snake_case no `A11yPanel` (`danger_factory`, `claro`), `"1 de 1 story alteradas"` e `Playground` × `Personalizar` | `studio/src/lib/pt.ts`, `studio/src/components/ComponentSidebar.tsx`, `studio/src/components/A11yPanel.tsx`, `studio/src/components/ImpactPanel.tsx`, `studio/src/components/ReviewBar.tsx`, `studio/src/components/impact/` |
| `S12` | P1 | Visual | Todos os `<select>` (tema claro e escuro) | Seta dupla (`▼ ⌄`): triângulo nativo do navegador junto com chevron customizado (`appearance: none` ausente/sobrescrito) | `studio/src/styles/studio.css` |
| `S13` | P1 | UX | 3 barras de abas (`Modo`, `Inspector`, `PixelDiff`) | Apenas a aba ativa exibe rótulo de texto; abas inativas ficam só com ícone, prejudicando leitura de `VoiceOver`, `Figma`, `Impacto`, `Empilhado`, etc. | `studio/src/components/CompareToolbar.tsx`, `studio/src/components/Inspector.tsx`, `studio/src/components/PixelDiffView.tsx`, `studio/src/styles/studio.css` |
| `S14` | P1 | UX | `Impacto > Alterações` | Dois botões `Exportar ⌄` idênticos aparecem na tela ao mesmo tempo (rodapé da lista à esquerda + cabeçalho ao lado de `Ver PR`) | `studio/src/components/impact/ImpactCenterView.tsx`, `studio/src/components/impact/ImpactPrList.tsx`, `studio/src/components/impact/ImpactPrDetail.tsx` |
| `S15` | P1 | Bug | Dados (`Banner`, `Ds Avatar`, `Danger Button`) | `Banner` mostra `5.2%` na sidebar/tema e `4.2%` em `Exemplos`/`Stories`; `Ds Avatar` e `Danger Button` exibem `Modified` laranja na sidebar mas `Sem mudança visual · 0.00%` em `Impacto > Alterações` | `studio/src/lib/manifestLoader.ts`, `studio/src/lib/impactLoader.ts`, `packages/morphix/lib/src/ci/` |
| `S16` | P1 | Bug | `Impacto > Grafo` | `SignupFlow` (em `FLOWS` na sidebar) aparece rotulado como `Tela · Indireto` e somado em `2 Telas / 0 Fluxos` | `studio/src/lib/graphLoader.ts`, `studio/src/components/GraphView.tsx`, `packages/morphix/lib/src/ci/ci_impact.dart` |
| `S17` | P1 | Bug | `Impacto > Versões` | Selecionar `v1.0.0-rc.3` (`v1.0.0-rc.2 → v1.0.0-rc.3`) fica travado em `Carregando relatório…` | `studio/src/components/impact/ImpactCutsView.tsx`, `studio/src/lib/impactLoader.ts` |
| `S18` | P2 | Visual | `FigmaSpecPanel` + `Inspector` | Estado vazio da aba `Figma` mostra 2 linhas no topo sobre uma coluna inteira vazia; ponto laranja na aba `VoiceOver` parece notificação sem tooltip/legenda | `studio/src/components/FigmaSpecPanel.tsx`, `studio/src/components/Inspector.tsx`, `studio/src/styles/studio.css` |
| `S19` | P2 | UX | `CompareToolbar` + `ReviewBar` + `KnobsPanel` | Botão `Exibição` mantém borda laranja com popover fechado; banner `"Exibindo sua prévia e propriedades"` continua visível com Inspetor fechado; `Habilitado (onPressed)` duplica `onPressed` em `Ds Button` | `studio/src/components/CompareToolbar.tsx`, `studio/src/components/ReviewBar.tsx`, `studio/src/components/KnobsPanel.tsx` |
| `S20` | P2 | Visual | `Alternar A/B`, `Catálogo`, `TopBar` em `Impacto` | `Alternar A/B` exibe `● Pronto 228ms · ● Pronto 228ms` sem `Base`/`Head`; modo `Catálogo` desperdiça uma faixa inteira de ~48px só para `"Comparar com outra branch"`; `Impacto` esconde Guia e Atalhos (`?`) | `studio/src/components/CompareStage.tsx`, `studio/src/components/CatalogStage.tsx`, `studio/src/components/TopBar.tsx` |
| `S21` | P2 | Visual | `GraphView` + `ReviewBar` | Barra de zoom do `Grafo` quebra para 2ª linha; texto do rodapé (`ReviewBar`) trunca cedo em `~874px` | `studio/src/components/GraphView.tsx`, `studio/src/styles/graph.css`, `studio/src/components/ReviewBar.tsx` |
| `S22` | P2 | Bug | `CompareStage` (`Order History Page`) | `Order History Page` em `Tela: Celular` + `100%` corta topo e base no palco | `studio/src/components/CompareStage.tsx`, `studio/src/components/PreviewFrame.tsx`, `studio/src/lib/fitZoom.ts` |
| `S23` | P1 | Visual | Segmented controls e abas (`Cortina`, `Claro`/`Escuro`, `Propriedades`/`Figma`, `PixelDiff`) | Linha laranja reta (`border-bottom`) dentro de pills arredondados e barras cria duas linguagens visuais conflitantes frente ao restante da UI (que usa superfície elevada + borda sutil) | `studio/src/styles/studio.css`, `studio/src/components/CompareToolbar.tsx`, `studio/src/components/Inspector.tsx`, `studio/src/components/PixelDiffView.tsx` |
| `S24` | P1 | Visual/UX | `ComponentSidebar` (árvore de stories) | Pai (`Ds Button`) e story filha (`Loading`) aparecem ambos com destaque de selecionado; filhos usam quadradinhos soltos (`▪`) sem linha-guia de árvore; badges misturam estilos com borda e sem borda (`17%` vs `0.81%`, `Modified`, `Added`) | `studio/src/components/ComponentSidebar.tsx`, `studio/src/styles/studio.css` |

---

## Onda 0 — Identidade visual padrão do Studio (`S23`, `S24`, `S12`)

**Objetivo:** unificar a linguagem visual do Studio antes das correções pontuais, eliminando estilos concorrentes e tornando a leitura da interface imediata.

### Regras de consistência visual
1. **Segmented controls e abas sem underline laranja (`S23`):** remover todas as linhas laranjas inferiores dentro de pills/tabs (`Cortina`, `Claro`/`Escuro`, `Propriedades`/`Figma`, sub-abas de `Diferença visual`) e padronizar o estado ativo com superfície elevada + borda sutil (`--surface-active`), igual aos demais controles do Studio.
2. **Acento laranja disciplinado:** reservar `--accent` exclusivamente para ação primária (CTA), linha divisória da cortina e indicação de alteração/revisão — evitando competir com múltiplos underlines ativos.
3. **Hierarquia clara na sidebar esquerda (`S24`):**
   - **Seleção única:** quando uma story filha estiver ativa (`Loading`), o componente pai (`Ds Button`) fica apenas em estado expandido/aberto (peso semibold ou indicador discreto), nunca com o mesmo card de seleção da story ativa.
   - **Árvore legível:** substituir os quadradinhos soltos (`▪`) por indentação com linha-guia vertical sutil conectando o grupo ao pai.
   - **Badges padronizados:** mesma altura, raio, padding e tratamento de borda/fundo para porcentagens (`17%`, `0.81%`), `Modificado` e `Adicionado`, evitando misturar pílulas com borda e sem borda na mesma coluna.
4. **Controles de formulário uniformes (`S12`):** todos os `<select>` com `appearance: none`, chevron único, mesma altura e raio nos temas Dark e Light.
5. **Zero duplicidade de controles (`S08`, `S14`):** um único gatilho para abrir/fechar o Inspetor e uma única ação `Exportar`.

**Checklist da Onda 0:**
- [x] Substituir `border-bottom` laranja dos segmented controls/abas por pill/tab com superfície elevada consistente em `studio/src/styles/studio.css` (`S23`).
- [x] Refatorar estado ativo + árvore + badges de `ComponentSidebar.tsx` para destacar apenas o item selecionado com linha-guia e badges uniformes (`S24`).
- [x] Padronizar `<select>` (`appearance: none`) e tokens de altura/raio/borda entre tema Dark e Light (`S12`).

---

## Onda 1 — Vitórias rápidas de UI/UX, sidebar, `<select>` e PT-BR (`S08`, `S09`, `S10`, `S11`, `S12`, `S18`)

**Objetivo:** eliminar ruído visual imediato (prints do usuário), corrigir truncamentos na sidebar, setas duplas, redundância `toggle` × `×` e textos em inglês/sem acento.

- [x] **Remover botão `×` redundante do Inspetor (`S08`):** manter o toggle único `[ | ]` (`Alternar inspetor`) na barra do palco e usar o espaço das abas só para navegação (ou dar ao `[ | ]` estado ativo claro com tooltip e atalho).
- [x] **Corrigir setas duplas nos `<select>` (`S12`):** aplicar `appearance: none; -webkit-appearance: none; -moz-appearance: none;` de forma consistente em todos os selects customizados do Studio (`Inspector`, `A11yPanel`, `KnobsPanel`, `TopBar`), tanto no tema Dark quanto no Light.
- [x] **Desbloquear filtro da sidebar esquerda (`S09`):** ajustar o segmented control de filtro (`Alterados (13)` / `Todos (13)` ou `Para revisar 13` / `Todos 13`) para caber inteiro sem reticências nem cortar o contador.
- [x] **Evitar esmagamento de nomes em `NATIVE PREVIEWS` (`S10`):** quebrar `via <Componente>` para uma sublinha discreta (ou badge secundário abaixo do título) para que `Banner`, `Danger Button` e `Icon Button` apareçam inteiros ao lado da porcentagem.
- [x] **Fechar lacunas de tradução PT-BR e consistência de termos (`S11`):**
  - Traduzir `Modified` → `Modificado`, `Added` → `Adicionado`, `All (N)` → `Todos (N)`, `Native previews` → `Prévias nativas`, `2 of 2` → `2 de 2`, `No visual change; code:` → `Sem mudança visual; código:`, `New component` → `Novo componente`, `Impact Center` → `Central de Impacto`, e exibir `Claro`/`Escuro` no lugar de `light` cru.
  - Formatar IDs do `<select>` em `A11yPanel` (`danger_factory` → `Danger (factory)`, `claro` → `Claro`).
  - Unificar `Playground` vs `Personalizar` entre sidebar e dropdown de variações do Inspetor.
  - Corrigir pluralização no `ReviewBar` (`1 de 1 story alterada` vs `N stories alteradas`).
  - Adicionar unidade `px` nas dimensões (`1406×256 px`).
- [x] **Melhorar empty state de `FigmaSpecPanel` e indicador de `VoiceOver` (`S18`):**
  - Centralizar e dar estrutura visual (ícone + título + instrução curta) ao empty state da aba `Figma`, eliminando a sensação de coluna vazia.
  - Explicar o ponto laranja na aba `VoiceOver` via tooltip/title claro (ex.: `"Mudanças na leitura semântica detectadas"`).

**Verificação da Onda 1:**
- `cd studio && npm test && npm run build`
- Conferir Dark + Light no navegador: nenhum `<select>` com seta dupla, `Banner`/`Danger Button`/`Icon Button` legíveis na sidebar, zero strings em inglês no modo PT.

---

## Onda 2 — Palco de comparação, Cortina e Toolbars (`S02`, `S03`, `S06`, `S13`, `S19`, `S20`)

**Objetivo:** corrigir os bugs visuais e de interação do palco central (especialmente `Cortina` e `Lado a lado`) e eliminar estados enganosos nas barras.

- [ ] **Corrigir posicionamento/clipping da `Cortina` (`S02`):** investigar por que o pill superior esquerdo (`d inspe...`) e o wrapper da camada `Antes`/`Depois` deslocam/cortam para fora do container, garantindo centralização simétrica dentro do viewport do palco sem área branca sobrando.
- [ ] **Sincronizar `Posição da cortina` (`S03`):** garantir fonte única de verdade entre o valor exibido (`50%`), a linha divisória laranja e o `<input type="range">` (`role="slider"`). Posicionar `0% / 50% / 100%` com folga e `z-index` adequado em relação ao popover `Exibição`.
- [ ] **Impedir `Lado a lado` de empilhar (`S06`):** manter `Lado a lado` sempre em 2 colunas lado a lado (reduzindo escala via `fitZoom` ou habilitando scroll horizontal controlado), reservando o empilhamento vertical exclusivamente para o modo `Empilhado`.
- [ ] **Melhorar legibilidade das 3 barras de abas (`S13`):** exibir labels curtos ou tooltips ricos + destaque mais evidente, avaliando espaço para mostrar texto em abas críticas quando houver largura suficiente.
- [ ] **Limpar estados presos e redundâncias de barra (`S19`, `S20`):**
  - Sincronizar destaque ativo do botão `Exibição` apenas enquanto o popover estiver aberto (ou diferenciar "filtro customizado ativo" de "popover aberto").
  - Ocultar/atualizar o banner `"Exibindo sua prévia e propriedades"` quando o painel de propriedades não estiver em edição ativa.
  - Revisar em `KnobsPanel` a exibição conjunta de `Habilitado (onPressed)` e campo `onPressed`.
  - Adicionar rótulos `Base` e `Head` nos chips de status em `Alternar A/B` (`Base ● Pronto 228ms · Head ● Pronto 228ms`).
  - Compactar a barra do modo `Catálogo` (integrar `"Comparar com outra branch"` na toolbar existente em vez de dedicar uma barra de 48px inteira só para 1 botão).

**Verificação da Onda 2:**
- `cd studio && npm test && npm run build`
- Testar `Cortina` arrastando slider, clicando `0% / 50% / 100%`, abrindo `Exibição` e alternando para `Lado a lado` e `Alternar A/B`.

---

## Onda 3 — Responsividade, Header e Impact Center (`S05`, `S07`, `S14`, `S20-header`, `S21`)

**Objetivo:** fazer `TopBar`, `Inspector`, `ReviewBar`, `GraphView` e `ImpactCenter` degradarem sem colisões nem perda silenciosa de estado entre `1440px`, `1280px`, `1024px` e `874px`.

- [ ] **Corrigir colisões e elementos órfãos no `TopBar` (`S05`, `S20`):**
  - Evitar que `Branch Head` sobreponha `Copiar link` e `Recarregar builds` em `~874px`.
  - Nunca esconder o texto `"0 de 13 revisados"` mantendo a barra fina órfã (ou mostrar versão compacta `0/13` ou tooltip + label acessível).
  - Manter `Guia` e `Atalhos (?)` acessíveis em `1024px` e no modo `Impacto` (via menu compacto se faltar largura).
- [ ] **Corrigir comportamento responsivo do `Inspector` (`S07`):**
  - Não fechar automaticamente o Inspetor aberto ao redimensionar `1280px → 1024px` (preservar preferência explícita do usuário ou converter em drawer sem sobrepor controles essenciais).
  - Quando em modo drawer (`~874px`), garantir backdrop/posicionamento que não tampe `ReviewBar` e controles primários sem saída clara (ou incluir botão de fechar apenas quando for overlay modal em tela estreita).
- [ ] **Remover `Exportar ⌄` duplicado em `Impacto > Alterações` (`S14`):** deixar uma única ação de exportação (preferencialmente no cabeçalho do relatório ao lado de `Ver PR`, ou só na barra global do `ImpactCenterView`).
- [ ] **Evitar quebra da barra de zoom no `GraphView` e truncamento prematuro no `ReviewBar` (`S21`).**

**Verificação da Onda 3:**
- `cd studio && npm test && npm run build`
- Testar no navegador em `1440x900`, `1280x800`, `1024x768` e `874x800` nos modos `Revisar`, `Catálogo` e `Impacto`.

---

## Onda 4 — Bugs de dados, `Infinity` na Base, Grafo e Versões (`S01`, `S04`, `S15`, `S16`, `S17`, `S22`)

**Objetivo:** investigar e resolver os bugs de dados/runtime entre CLI/catálogo Flutter e Studio React.

- [ ] **Investigar `Converting object to an encodable object failed: Infinity` na Base (`S01`):**
  - Reproduzir com `order_history_page` e `signup_flow` no catálogo Flutter (`packages/morphix/lib/src/ui/` e `studio/src/lib/iframeBridge.ts`): localizar onde `double.infinity` (provavelmente `BoxConstraints` / layout / scroll metrics no handshake do iframe) é passado para `jsonEncode`.
- [ ] **Tratar troca de `Base × Head` sem disparar `404` (`S04`):**
  - Ao inverter `Base` e `Head`, não buscar `report.json` e `morphix-review.json` na branch `main` se o build invertido não tiver relatório gerado (ou checar `branches.json` / fallback gracioso sem poluir console com 404, além de evitar o flash inicial de `"Nenhum componente encontrado"`).
- [ ] **Reconciliar porcentagens de diff e badges (`S15`):**
  - Alinhar por que `Banner` exibe `5.2%` na sidebar/tema vs `4.2%` no seletor de stories (`Stories`) e por que `Ds Avatar`/`Danger Button` aparecem como `Modified` na sidebar quando o diff é `0.00%`.
- [ ] **Corrigir tipo `Flow` no `Impacto > Grafo` (`S16`):**
  - Verificar `ci_impact.dart` / `graphLoader.ts` / `GraphView.tsx` para que nós `@MorphixFlow` (`SignupFlow`) sejam contabilizados em `Fluxos` e não como `Tela`.
- [ ] **Corrigir `Carregando relatório…` infinito em `Impacto > Versões` (`S17`):**
  - Auditar `ImpactCutsView.tsx` e `impactLoader.ts` no estado de seleção de corte (`v1.0.0-rc.2 → v1.0.0-rc.3`) quando o corte não tem JSON remoto ou a promise não finaliza em erro/empty state.
- [ ] **Corrigir recorte de páginas altas em `Tela: Celular` + `100%` (`S22`):**
  - Permitir scroll vertical interno ou ajustar container do `PreviewFrame` para `Order History Page` não cortar topo/rodapé quando o zoom for `100%`.

**Verificação da Onda 4:**
- `cd studio && npm test && npm run build`
- `cd packages/morphix && flutter analyze && flutter test`
- Validar `order_history_page`, `signup_flow`, troca Base × Head, `Impacto > Grafo` e `Impacto > Versões` sem erros no console.

---

## Comandos padrão de validação

```bash
cd /Users/pablostefan/GitHub/morphix-studio-audit/studio && npm ci && npm test && npm run build
cd /Users/pablostefan/GitHub/morphix-studio-audit/packages/morphix && flutter pub get && flutter analyze && flutter test
```
