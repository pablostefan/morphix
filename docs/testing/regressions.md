# Registro de regressões

Use uma entrada por regressão. Registre evidências sanitizadas, sem tokens, dados pessoais ou URLs privadas.

## Modelo de entrada

### [Identificador] Resumo

- **Estado:** aberta / corrigida / retestada
- **Área e versão afetadas:**
- **Causa:** condição técnica que permitiu a regressão
- **Prova antes:** passos, resultado observado e evidência sanitizada da falha
- **Correção:** mudança que removeu a causa
- **Prova depois:** mesmos passos e resultado esperado após a correção
- **Prevenção:** teste, validação ou controle adicionado para detectar recorrência
- **Reteste independente:** pessoa diferente da implementação, data, versão e resultado; registre pendências se não foi possível

Não marque como retestada sem a prova depois e o reteste independente. A matriz de validação está em [coverage.md](coverage.md).

## Comparação visual no Studio em `18c1013`

### QA-DIFF-01 — Dimensões da captura de páginas e fluxos

- **Antes** — Em `18c1013`, o Playwright esperava 390×844 para uma página com captura de 1560×3376 a 4× e encontrou 600×380. A barra de comparação e o inspetor liam o tamanho global do relatório. Para itens adicionados ou removidos, o gerador também calculava dimensões e totais com esse tamanho global.
- **Correção** — As duas superfícies dividem as dimensões físicas da variante ativa pela escala do relatório. Se faltarem dimensões válidas, usam a história, o tamanho declarado no manifesto ou o padrão do relatório, nessa ordem. Relatórios sem escala usam 1×. O gerador usa o tamanho efetivo da captura de itens adicionados ou removidos.
- **Prevenção e prova depois** — `studio/e2e/captureViewport.e2e.ts` verificou a barra e o inspetor no Chromium desktop e celular com dados simulados. Página no tema claro e etapa de fluxo no escuro mostraram 390×844. O botão manteve 600×380. `studio/src/lib/captureViewport.test.ts` cobre relatórios incompletos e `tools/visual-diff/test/viewport.test.mjs` cobre os totais físicos. Com CHROME_PATH definido, `capture.test.mjs` confirmou as dimensões de itens adicionados e removidos em ambos os temas.
- **Estado** — Corrigida localmente, aguardando reteste independente com artefatos reais. Relatórios antigos de itens adicionados ou removidos com dimensões incorretas precisam de uma nova execução para corrigir os metadados.

## Rodada 01 — Studio em `52f6c86`

Ambiente de reprodução e verificação das correções em 15/12/2026 — Chromium em 1440×900 e 390×844, demo local, `cd studio && npm run qa`. Testes em [studio.e2e.ts](../../studio/e2e/studio.e2e.ts). As duas exceções do axe foram removidas.

### QA-A11Y-01 — Contraste de Continue

- **Antes** — O texto branco de 14 px sobre o verde da prévia Depois atingia 3,77:1 no tema claro e 2,54:1 no escuro. O axe reportou `color-contrast` nas duas larguras no catálogo. A comparação escura também falhou no desktop.
- **Correção** — O renderizador da demo seleciona texto escuro para os fundos mais claros, preservando o branco sobre o azul escuro. O botão verde agora atinge 5,19:1 e 7,72:1, acima do mínimo AA de 4,5:1.
- **Prevenção e prova depois** — A varredura do catálogo e o teste de contraste da comparação escura passaram nas duas larguras.
- **Estado** — Corrigida, aguardando reteste independente.

### QA-A11Y-02 — Nome acessível do seletor de idioma

- **Antes** — O `aria-label` substituía a sigla visível por “Mudar idioma”. O axe reportou `label-content-name-mismatch` e a asserção de nome falhou nas duas larguras.
- **Correção** — A sigla do idioma de destino inicia o nome acessível, seguida da ação traduzida.
- **Prevenção e prova depois** — O Playwright alternou EN → PT → EN, conferiu as siglas nos nomes acessíveis e o axe deixou de reportar a divergência.
- **Estado** — Corrigida, aguardando reteste independente.

### QA-NAV-01 — Abas inacessíveis em telas compactas

- **Antes** — Em até 840 px, a regra `display: none` removia a navegação principal da tela e da árvore de acessibilidade. O teste de toque em 390 px falhou ao procurar Revisar. A ação de comparar ainda abria a revisão, sem caminho equivalente de volta.
- **Correção** — As três abas existentes ocupam uma segunda linha no cabeçalho compacto, com alvos de 40 px de altura. Acima de 840 px, permanecem na linha original.
- **Prevenção e prova depois** — O teste `touch navigation` percorreu Catálogo → Revisar → Impacto → Catálogo por toque em 390, 840, 841 e 1440 px. Verificou a visibilidade das abas, a largura dos rótulos e o retorno a `ds_button` sem editar a URL.
- **Estado** — Corrigida na demo local, aguardando reteste independente no playground.
