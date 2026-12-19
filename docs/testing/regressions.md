# Registro de regressões

### Capture — Falha de fonte no setup de marca

- **Causa e prova antes** — durante a implementação da seleção de marca, passar diretamente ao `FontLoader` a leitura de um recurso ausente deixou escapar uma exceção de `rootBundle.load`. O teste de fonte ausente falhou e apenas 22 dos 23 testes do Pix passaram.
- **Depois** — a fixture aguarda os bytes, verifica se o recurso está vazio e só então registra a fonte. Os 23 testes passaram. O caso `a missing icon font rejects the resource setup` em `examples/capture_pix/test/pix_brand_test.dart` exige a rejeição da preparação.

### Capture — Movimento e sobreposições sem bloqueio de toque

- **Antes** — em `76e0131d`, seis casos de `packages/morphix_capture/test/motion_test.dart` falharam. Duas amostras a cada 50 ms aceitavam uma mudança agendada para 250 ms e uma alternância a cada 25 ms. A janela de 500 ms interrompia uma transição de 900 ms. Um botão aos 150 ms falhava na primeira verificação. Duas camadas opacas com `IgnorePointer` preservavam o teste de toque.
- **Depois** — o motor aguarda marcadores e frames, compara quatro imagens em intervalos distintos e verifica variação de pixels nos marcadores. Os seis casos passaram. O teste também separa animação contínua de uma amostra intencional e rejeita estado encerrado antes do instante pedido.
- **Limite** — a fixture ainda precisa indicar recursos e consultas pendentes. Uma camada com textura exige verificação específica.

### Capture — Marcador transparente no piloto Pix

- **Estado** — coberto no desenvolvimento local, aguardando QA independente.
- **Causa e prova antes** — na primeira implementação, um botão sob `Opacity(opacity: 0)` continuava recebendo toques. O teste `rejects invisible and cleans up` recebeu bytes de PNG quando esperava falha de visibilidade.
- **Correção e prevenção** — verificar também `paintsChild` e os limites de pintura nos ancestrais. Em `packages/morphix_capture/test/capture_test.dart`, o marcador invisível, o botão cortado e a sobreposição agora impedem a captura. As seis telas válidas continuam passando.

### CI — Resumo de operação e novas tentativas de webhook

- **Estado:** corrigido localmente, aguardando reteste independente.
- **Causa:** em `bdb3d5bf`, uma exceção inesperada não finalizava o resumo. A criação do diretório de trabalho ficava antes do tratamento de erros. A saída não zero do gate também podia ser marcada como sucesso. O envio de RC não incluía a chave de deduplicação e o reenvio não distinguia falhas permanentes.
- **Prova antes:** com um arquivo no lugar de `--work-dir`, a CLI saiu com 255 e exibiu o caminho da exceção. O teste de RC encontrou chave nula e o de erro permanente registrou dez chamadas em vez de uma.
- **Correção:** registrar o resultado no encerramento, limpar somente após criar o diretório e separar o arquivo de operação no Azure. Gerar chave estável também para RC e limitar o envio a três tentativas para falhas transitórias.
- **Prevenção e prova depois:** em `packages/morphix/test/ci_operations_test.dart`, a CLI sai com 1 e grava `unexpected_error` sem o caminho, preservando o arquivo e o resumo anterior. `ci_release_notifications_test.dart` cobre o limite, a chave e respostas HTTP 400 e 429 por HTTPS local. Os 70 testes focados de CI, governança, operações, notificações e release passaram. Sem envio real.

### QA — Cabeçalho da prévia do catálogo em telas estreitas

- **Estado:** correção aprovada em reteste independente no Studio local.
- **Causa:** o cabeçalho tinha altura fixa e mantinha identificação, estado e ações na mesma linha, sem espaço suficiente no celular.
- **Prova antes:** no Chromium da demo, o teste de regressão a 320 px detectou ação ultrapassando o limite da tela; QA observou sobreposição a 390 px no playground.
- **Correção:** no catálogo até 600 px, identificação e ações podem ocupar linhas adicionais, sem alterar os cabeçalhos da comparação.
- **Prevenção e prova depois:** Playwright passou na demo local. Com os artefatos publicados do playground (`41beb2f`, main `aad65d2`), o Tester confirmou a separação dos grupos em 320, 390, 600 e 841 px e abriu a revisão pelo botão Comparar em Ds Button e Parcel Tracking Page.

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

### QA-PROPS-01 — Propriedades editáveis sobre capturas fixas

- **Antes** — Em `18c1013`, Catálogo → Revisar → Diferença visual manteve o campo Label e a promessa de atualização ao vivo. Ao recarregar, o inspetor dizia que não havia propriedades. O teste falhou ao procurar a orientação para voltar a Lado a lado.
- **Causa** — O inspetor decidia pelo esquema recebido do Flutter. Ele ficava em memória ao navegar, mas as imagens do CI não carregam o iframe que envia o esquema.
- **Correção** — O inspetor verifica se a comparação mostra capturas da variação e do tema ativos. Nesse caso, mantém a seleção e substitui os campos e a contagem pela orientação. Os valores editados permanecem na sessão ao alternar modos.
- **Prevenção e prova depois** — Em `studio/e2e/studio.e2e.ts`, o teste `static captures` usa manifesto, relatório e resposta Flutter simulados. Em Chromium 1440×900 e 390×844, verificou a entrada por navegação e recarga, a restauração de Label ao voltar e a edição em outra variação sem captura.
- **Estado** — Corrigida localmente, aguardando reteste independente com os artefatos do playground.

## Rodada 09 — Studio em `d02c0ff`

### QA-RC-A11Y-01 — Landmarks no relatório de versões

- **Estado** — Corrigida localmente, aguardando reteste independente com dados publicados.
- **Antes e causa** — Em Chromium 1440×850 e 390×850, o teste da demo encontrou as quatro violações `landmark-no-duplicate-banner`, `landmark-unique`, `landmark-one-main` e `region`. Impacto não tinha um `main`, fazendo o cabeçalho do relatório ser exposto como segundo banner e conteúdo ficar fora de landmarks.
- **Correção** — O contêiner compartilhado de Impacto é um `main`, preservando classes e layout. O cabeçalho do relatório passa a ser contextual, sem criar outro banner global.
- **Prova e prevenção** — `cd studio && npm run qa -- --grep 'Impact views expose'` passou no desktop e celular. O teste varre a página completa nas quatro regras, com relatório RC da demo carregado, e confere também Alterações, Suporte, Grafo e Analytics. O reteste independente deve repetir a jornada com os artefatos publicados.

## Plugin de IA · PR #51 em `ef93619`

Regressões corrigidas localmente em 15/12/2026. Reteste independente pendente para todas as entradas. [Ambiente e evidências](../plans/ai-plugin-audit.md).

### IA-1 — Comparação sem cobertura

- **Antes e causa** — A iteração só pelo Head omitia remoções e podia retornar `ok` sem base. A deduplicação ocultava uma segunda ocorrência idêntica de acessibilidade.
- **Correção e prova** — A união dos inventários sinaliza remoções. Base indisponível resulta em `incomplete`. A contagem por achado preserva duplicatas.
- **Prevenção** — `morphix_agent_verify_test.dart` cobre falha da base, remoções, duplicatas e execução local.

### IA-2 — Arquivos alterados ignorados

- **Antes e causa** — Os mesmos testes passavam 11/14 em diretório temporário padrão e 14/14 com caminho físico. A raiz Git e o caminho do arquivo usavam representações distintas.
- **Correção e prova** — Caminhos físicos comparáveis recuperam alterações por alias. Erros de coleta aparecem como `incomplete`.
- **Prevenção** — `morphix_agent_tokens_test.dart` cobre links, caminhos especiais, arquivo externo e falha do Git.

### IA-2b — Anotação ocultava a escala de espaçamento

- **Antes e causa** — Um membro com `@Deprecated` fazia o scanner descartar a classe. Espaçamentos 21 e 17 passavam como `ok`.
- **Correção e prova** — Com metadados separados dos campos, a escala é encontrada e os dois achados aparecem no botão do playground.
- **Prevenção** — `morphix_ci_tokens_test.dart` cobre descoberta automática, classe explícita, linhas e alias.

### IA-3 — Conclusão sem consulta às fontes

- **Antes e causa** — Pedidos indisponíveis pareciam uma lista vazia e risco baixo podia ocultar fontes ausentes.
- **Correção e prova** — A PR #1 sem bot retorna pedidos não verificados. O risco informa confiança, fontes e referências.
- **Prevenção** — `answers_test.dart` e `server_test.dart` distinguem ausência de dados, falha e resultado vazio no CLI e MCP.

### IA-4 — Servidor ligado ao projeto anterior

- **Antes e causa** — Ao abrir B com raiz global de A, o launcher selecionava A.
- **Correção e prova** — A configuração gerada compara o projeto esperado com a pasta ativa. A configuração de A copiada para B termina com código 65.
- **Prevenção** — `tools/check-agent-plugin.py` exercita duas pastas, instalação repetida, cache, hook e preservação das configurações.

### QA-GRAPH-01 — Estado visual sem tradução no grafo

- **Estado** — Reteste independente aprovado no Chromium em 390 e 1440 px com os dados da PR #1 do playground, PT → EN → PT.
- **Antes e causa** — Em `b1c0505`, o painel da seleção traduzia a frase e inseria o código do relatório diretamente. O teste falhou nos quatro estados conhecidos, incluindo “Visual: changed”.
- **Correção** — O grafo usa o mesmo dicionário `VISUAL_LABEL` do painel de impacto. Códigos desconhecidos continuam visíveis e a linha permanece oculta quando não há estado.
- **Prova e prevenção** — Em `studio/`, rode `npm test -- --run GraphView.test.tsx`. Os 16 testes passaram, incluindo os quatro estados e um código futuro em PT-BR e inglês. Para retestar com a PR #1 do playground, selecione Ds Button em Impacto → Grafo e alterne o idioma. Confira “Visual: Pixels alterados” e “Visual: Pixels changed”.

### QA-APPROVAL-01 — Aprovação visual repetida em convite compartilhado

- **Estado** — Corrigida localmente, aguardando reteste independente.
- **Antes e causa** — Em `ca6b0f3`, o Studio recebia o histórico, mas a barra ignorava aprovações e sempre mostrava a confirmação inicial. O teste falhou em desktop e celular após o primeiro envio.
- **Correção** — A barra mostra “Versão aprovada visualmente” para o par de SHAs da Base e do Head. “Aprovar novamente” avisa que será registrada outra aprovação da PR. O convite continua compartilhável e a aprovação não marca itens como revisados.
- **Prova e prevenção** — Em `studio/`, rode `npm run qa -- approval.e2e.ts`. Com API simulada, o teste cobre retorno pelo convite, cancelamento sem envio, segunda aprovação intencional, novo Head com evento antigo e PT/EN. Verifica também se a indicação e o botão cabem em 390, 601, 841, 1024, 1280 e 1440 px. Ambos os projetos passaram. No reteste, repetir com o worker local e conferir os comentários gerados.

### QA-VOICE-01 — Trocar o idioma da interface mudava a voz do roteiro

- **Estado** — Corrigida localmente, aguardando reteste independente.
- **Antes e causa** — Em `b1c0505`, o SDK gerava termos em português ou inglês sem registrar o idioma do roteiro. Com a interface em inglês, o Studio enviava “Continuar, botão” com `en-US`. A reprodução falhou nos dois tamanhos e o teste Dart confirmou o campo ausente.
- **Correção** — O SDK informa `readingLocale` no relatório v1. O Studio usa o idioma do Head para a síntese, sem traduzir rótulos ou inferir o idioma pelo texto. Dados antigos ou desconhecidos mantêm o idioma da interface.
- **Prova e prevenção** — `packages/morphix/test/morphix_a11y_test.dart` verifica a serialização PT/EN. `studio/e2e/voice.e2e.ts` intercepta a chamada à síntese em Chromium e verifica o texto e o idioma ao alternar a interface e carregar dados antigos. Para o reteste com áudio real, publicar um relatório novo e ouvir o mesmo roteiro em PT e EN.

### QA-RC-01 — Tokens no mesmo arquivo apareciam como modificados juntos

- **Estado** — Corrigida localmente, aguardando reteste independente.
- **Antes e causa** — Em `d02c0ff`, `buildCutDiff` marcava todos os tokens de um arquivo alterado. Nos snapshots do playground de RC 1 e RC 2, só o hash de `DsRadius` mudou. O relatório também incluía `DsSpacing`, cujo hash permaneceu `60e0acc75557b763`.
- **Correção** — Hashes iguais no formato do extrator (16 dígitos hexadecimais) prevalecem sobre a mudança de arquivo. Hashes diferentes continuam indicando alteração. Quando ambos são iguais e vazios ou inválidos, o CI consulta os arquivos do Git.
- **Prova e prevenção** — Em `packages/morphix`, execute `flutter test test/morphix_cuts_test.dart`. O teste com dois tokens no mesmo arquivo falhou antes e passou depois, incluindo a contagem e os dependentes. Há cobertura para arquivos tocados e intocados com hashes ausentes ou inválidos. Ao recalcular localmente com os snapshots publicados, RC 1 → 2 e RC 1 → 3 retornaram apenas `DsRadius` com o arquivo de tokens entre os alterados.
- **Reteste** — Gere um novo diff local. O MCP lê o JSON estático, o Studio o prioriza e as exportações usam o resultado selecionado. Os artefatos já publicados conservam o resultado antigo até nova geração.

### QA-SUPPORT-A11Y-01 — Contraste dos estados de suporte

- **Estado** — Corrigida localmente sobre `aac3e54`, aguardando reteste independente.
- **Antes** — Com quatro chamados, axe mediu 4,34:1 em Defeito confirmado no escuro e 4,42:1 em Em triagem e 4,27:1 em Regressão coberta no claro. A cor de destaque sobre o fundo tonal não atingia 4,5:1.
- **Correção** — As três variantes compartilhadas de `ic-pill` aproximam o texto da cor primária de leitura do tema, mantendo o fundo e os tokens globais. Também ajustamos os indicadores de demo e modo apontados pelo axe na demo clara.
- **Depois e prevenção** — `studio/e2e/studio.e2e.ts`, teste `Support has`, verifica contraste na página toda nos dois temas. Com os JSONs do playground e Chromium em 390×850 e 1440×850, axe completo sem violações nas quatro combinações. Em Versões, os nove indicadores semânticos da RC 2 também passaram na verificação de contraste nas quatro combinações.

### QA-SUPPORT-A11Y-02 — Título principal ausente no celular

- **Estado** — Corrigida localmente sobre `aac3e54`, aguardando reteste independente.
- **Antes** — A barra ocultava a marca no celular, o único h1. O título de Suporte era h2. Axe acusava `page-has-heading-one`.
- **Depois e prevenção** — Em Suporte a marca passa a texto simples, o título da tela é h1 e o da lista é h2. `Support has` em `studio/e2e/studio.e2e.ts` verifica um único título principal em português e inglês nas duas larguras e a regra axe em ambos os temas.

### QA-SUPPORT-UX-01 — Filtros perdidos ao voltar do grafo

- **Estado** — Corrigida localmente sobre `aac3e54`, aguardando reteste independente.
- **Antes** — Abrir o grafo desmontava a tabela e descartava seus filtros. Na demo, buscar #106 e selecionar Defeito confirmado voltava de um para quatro resultados.
- **Depois** — A Central de Impacto mantém busca, status, componente e versão em memória para o índice ativo. Outro índice não herda o estado. Abrir ou fechar arquivo local limpa os filtros. Com os dados do playground, DEMO-103 → ds_badge → Voltar ao suporte preservou o único resultado e o status sem expor a busca na URL, em desktop e celular.
- **Prevenção** — `Support keeps` em `studio/e2e/studio.e2e.ts` cobre ida e volta, URL, abertura e fechamento de arquivo. Execute as três regressões com `cd studio && npm run qa -- --grep 'Support '`.

### QA-GOV-01 · Componente sugerido dentro da própria implementação

- **Estado** — Retestada pelo QA sobre `d9a17bc` com as mudanças locais. Studio em 390 e 1440 px e MCP confirmaram zero equivalentes nas duas RCs.
- **Antes** — Nas RCs 2 e 3 do playground, a análise por nome sugeria substituir `Card` por `DsCard` no próprio `DsCard.build`. Aplicar essa sugestão poderia gerar recursão.
- **Depois** — O analisador descarta a sugestão quando o destino tem o nome da classe envolvente ou é o componente de um `State<T>` diretamente estendido por ela. Cada RC passou de dez para nove achados. Regenere históricos antigos para refletir a correção. A regra não infere vínculos entre classes auxiliares e o componente.
- **Prevenção** — `packages/morphix_graph/test/governance_test.dart` cobre a classe e o seu `State`, preservando sugestões em outros consumidores no mesmo arquivo.

### QA-IMPACT-A11Y-01 — Título principal da Central de Impacto

- **Estado** — Reteste independente aprovado na PR #67 após sincronização com a main em `06853fb`, em celular e desktop.
- **Antes** — Na PR #1 do playground, abrir Analytics e Grafo com Ds Button em Chromium a 390×850 deixava a página sem h1 acessível. A marca era ocultada no celular e era o único título principal a 1440×850.
- **Depois** — Cada seção tem um h1 localizado, sem repetir visualmente o texto da navegação. Suporte mantém o próprio título e o relatório de versão passa a h2. Nas duas larguras, o axe deixou de apontar `page-has-heading-one` e os títulos foram Analytics e Grafo.
- **Prevenção** — Em `studio/e2e/studio.e2e.ts`, `Impact views` exige um h1 por seção e `Impact analytics` confere nomes PT/EN e axe no desktop e celular.

### QA-GRAPH-A11Y-02 — Nome acessível dos nós do grafo

- **Estado** — Reteste independente aprovado na PR #67 após sincronização com a main em `06853fb`, em celular e desktop.
- **Antes** — Na mesma PR e larguras, o axe apontou 7 e 14 ocorrências de `label-content-name-mismatch`. A análise incluía o tooltip SVG e concatenava as linhas. A ação Comparar também omitia o tipo visível do nó.
- **Depois** — O tooltip fica no grupo externo. O botão usa as duas linhas visíveis, inclusive o tipo e o indicador indireto quando presente. Nomes truncados têm descrição completa. Zero ocorrências nas duas larguras, sem exceções e sem caminho de arquivo no nome.
- **Prevenção** — `GraphView.test.tsx` cobre seleção com nome truncado e ação Comparar. Em `studio`, execute `npm run qa -- --grep 'Impact '` para testar ambas as regressões no Chromium.

### Enum em arquivo `part` gera import inválido

- **Estado** — Reteste independente aprovado sobre `9698d5c`.
- **Antes e causa** — O gerador importava diretamente o arquivo que declara o enum, mesmo sendo `part`; o Dart rejeita esse import com `import_of_non_library`. Testes com `part of` por URI e por nome falharam antes da correção.
- **Depois e prevenção** — O gerador resolve o enum pela biblioteca proprietária e mantém as variantes e o seletor. `cd packages/morphix && flutter test test/morphix_generator_test.dart` cobre as duas formas e a falha explícita quando uma biblioteca nomeada não é localizada.
- **Limite** — Para `part of` por nome, a biblioteca proprietária deve estar entre os diretórios analisados; caso contrário a geração informa o problema. Em cópia do playground `aad65d2` com a variante de DsNotice em `.dart`, a geração dos 14 componentes e o build web passaram. O seletor foi conferido no código gerado. A análise apontou apenas um import desnecessário no teste de acessibilidade gerado.

### Navegação de página sai da prévia e ignora o tema

- **Estado** — Aprovada pelo Tester em cópia do playground com SDK local sobre `ac4f348`.
- **Antes e causa** — Ao abrir Journey, o `Navigator` do aplicativo recebia a rota fora da área e do tema da prévia. O cabeçalho ocupava 1000 px em vez de 390 px no teste e a página navegada permanecia clara após trocar para escuro. O recorte do iframe escondia parte do cabeçalho.
- **Depois** — Páginas com viewport têm navegação dentro da própria área e do tema. A troca de tema preserva a rota; trocar a variação reinicia a navegação. Componentes sem viewport mantêm o comportamento anterior.
- **Prevenção** — `cd packages/morphix && flutter test test/morphix_stage_navigation_test.dart test/morphix_app_test.dart` cobre enquadramento, tema, retorno e troca de variação. No Chromium em 1440×900 e 390×900 emulado, o Tester confirmou título e seta completos, troca de tema mantendo a rota e retorno. No desktop, trocar a variação reiniciou a navegação e Ds Button continuou renderizando.

### Rodapé de revisão e fechamento do inspetor em telas menores

- **Estado** — Retestada por QA visual e Tester sobre `b66984b` com alterações locais, aguardando publicação pelo fluxo de QA.
- **Antes e causa** — Em 320 px, os botões do rodapé mantinham largura mínima e texto sem quebra, levando a aprovação para fora da tela. O teste na demo mediu a borda em 351 px. O inspetor sobreposto cobria o controle externo; a ação de fechamento recebida pelo painel não era usada e Escape não fechava o inspetor.
- **Depois** — Em até 600 px, os botões podem reduzir e quebrar o texto, com altura adaptável. Em até 1180 px, o painel mostra um botão de fechar localizado e também fecha com Escape; no desktop o controle existente permanece único. Não foi acionada aprovação.
- **Prevenção** — `studio/e2e/studio.e2e.ts` verifica os limites do rodapé em 320 px nos dois temas, fechamento por toque e Escape em 320, 768 e 1024 px e ausência de controle duplicado no desktop. Antes da correção os dois testes falharam; depois passaram. A demo não substitui o reteste visual do fluxo real e dos convites.
- **Reteste independente** — Com dados do playground, QA visual conferiu o fluxo em 320 px nos dois temas, o inspetor em 320, 768 e 1024 px e o controle integrado em desktop. O Tester confirmou os controles e executou oito testes focados, incluindo convite simulado. Convite real e aparência completa da prévia Head não foram validados nesse reteste; nenhuma aprovação real foi enviada.

### Contorno de foco recortado no seletor de branch

- **Estado** — Correção local aguardando reteste independente.
- **Antes e causa** — O foco por teclado aplicava o contorno global ao `select`, mas o `overflow: hidden` do controle recortava suas bordas. O teste focado falhou em desktop e celular, nos temas claro e escuro.
- **Depois** — O indicador de foco é desenhado dentro da borda do controle, mantendo o foco visível por teclado sem ser recortado. Os seletores de catálogo, Base e Head usam a mesma regra.
- **Prevenção** — `cd studio && npm run qa -- --grep 'branch selectors'` verifica o foco e o indicador nos três seletores, nos dois temas e nas duas larguras da suíte. Antes da correção, os quatro cenários falharam; depois, passaram. A aparência com dados reais ainda requer reteste visual independente.

### Contagem de problemas de captura no teste do diff visual

- **Estado** — Teste de regressão automatizado com Chrome.
- **Antes e causa** — O cenário de nove ocorrências esperava uma falha e quatro alertas, embora os dois casos `notReady` do Head também sejam falhas e as seis capturas vazias contem como alertas. Com Chrome, o teste falhava com `3 !== 1`.
- **Depois** — As expectativas são três falhas e seis alertas, consistentes com o resumo gerado e com `DiffSummary.fromReport` em `ci_diff.dart`. A lista exata de nove ocorrências por story, lado, tema e motivo continua verificada.
- **Prevenção** — `cd tools/visual-diff && CHROME_PATH='/Applications/Google Chrome.app/Contents/MacOS/Google Chrome' npm test` executa também `test/capture.test.mjs` no macOS com Chrome instalado nesse caminho; ajuste o caminho em outros ambientes. Sem Chrome disponível, o teste de captura é pulado.

### Azure Blob — proteção das pastas na limpeza

- **Causa** — A listagem por delimitador tratava pastas comuns do contêiner como branches. A exclusão por prefixo podia atingir uma pasta alheia ou uma versão posterior da mesma branch.
- **Antes** — Na base `06174c46`, os quatro primeiros cenários de integração falharam com a CLI simulada. A remoção recebia também nomes sem manifesto correspondente.
- **Depois** — A limpeza exige os dois arquivos da prévia e confere a identidade no manifesto. Um evento atrasado com SHA divergente preserva a versão mais recente. O resumo distingue candidatos de remoções.
- **Prevenção** — Em `packages/morphix`, execute `flutter test test/azure_bucket_test.dart` em Linux ou macOS com Python 3. A CLI simulada verifica os argumentos e arquivos de cada lote sem chamar o Azure. O teste não mede concorrência entre jobs nem permissões reais.

### Limpeza — resposta incompleta da API de PRs

- **Causa** — Uma resposta HTTP 200 com objeto de erro virava lista vazia. Itens sem branch eram descartados, permitindo excluir prévias ativas com base em uma lista parcial.
- **Antes** — Na base `d3cce9cd`, os três provedores retornaram conjunto vazio para um objeto de erro. A limpeza de artefatos terminou com código 0 em vez de interromper a execução. Quatro testes novos falharam.
- **Depois** — Cada página precisa corresponder ao formato de GitHub, Azure Repos ou GitLab. Uma entrada inválida cancela a poda. Listas vazias válidas continuam aceitas. Os 17 testes de poda passaram, incluindo a preservação das três pastas locais.
- **Prevenção** — Em `packages/morphix`, rode `flutter test test/morphix_prune_test.dart`. Os servidores HTTP locais simulam respostas válidas, páginas incompletas, contagem divergente no Azure e falhas de consulta.

### Faixa DEBUG nas capturas Flutter

- **Estado** — Correção local aguardando reteste independente.
- **Antes e causa** — A captura montava o `MaterialApp` do consumidor em modo debug com o banner padrão dentro da área capturada. O teste encontrou `CheckedModeBanner` enquanto a árvore estava montada.
- **Depois** — A captura desativa temporariamente `WidgetsApp.debugAllowBannerOverride` e restaura seu valor anterior ao terminar, inclusive quando a captura falha. O modo debug e as demais verificações são preservados.
- **Prevenção** — `cd packages/morphix_capture && flutter test` verifica a ausência do banner durante a captura e a restauração dos valores anterior verdadeiro e falso, inclusive após falha. O teste falhou antes da correção e passou depois.

### Argumentos base em páginas com propriedades e cenários

- **Estado** — Correção local aguardando reteste independente.
- **Antes e causa** — Um `null` explícito em `args` era omitido ao gerar o construtor com knobs, fazendo o padrão do construtor reaparecer. Em páginas com enum e `provides`, os cenários copiavam a primeira variante do enum em vez da base configurada. Os dois testes de regressão falharam antes da correção.
- **Depois** — O gerador passa o `null` explícito e mantém argumentos ausentes com seu padrão. Os cenários usam os argumentos base configurados, preservando as variantes do enum sem acrescentar uma story default.
- **Prevenção** — `cd packages/morphix && flutter test test/morphix_generator_base_args_test.dart test/morphix_generator_test.dart` verifica as duas regressões e os casos vizinhos. O teste de integração em `test/morphix_page_test.dart` monta o catálogo gerado e compara os widgets com o manifesto nos quatro cenários, com e sem alteração de valor.

### Argumentos inválidos em `@Morphix` e `@MorphixPage`

- **Estado** — Correção local aguardando reteste independente.
- **Antes e causa** — Em `8c7fe67e`, o gerador percorria os parâmetros sem conferir as chaves de `args`. O erro de digitação `cent` no lugar de `cents` gerava o inteiro padrão zero. Uma string para o inteiro chegava à expressão numérica do controle. O leitor também aceitava chaves repetidas ou ignorava entradas que não entendia.
- **Depois** — O gerador valida o mapa, confere as chaves com o construtor e rejeita literais escalares incompatíveis conhecidos antes de criar as stories. Os diagnósticos de tipo identificam a classe, o arquivo e o argumento sem repetir o valor.
- **Prevenção** — Em `packages/morphix`, `flutter test test/morphix_param_types_test.dart` cobre as duas anotações, entradas inválidas e casos válidos com zero, falso, string vazia, nulo e referências a constantes. Os testes de chave desconhecida e duplicada falharam antes da correção e passaram depois.
