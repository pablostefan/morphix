# Impacto e evolução de versões

Proposta de 13/12/2026 para a [PR #34](https://github.com/pablostefan/morphix/pull/34), revisada em [a3101d3](https://github.com/pablostefan/morphix/tree/a3101d3). Complementa o [plano técnico IC0–IC7 da PR](https://github.com/pablostefan/morphix/blob/a3101d3/docs/plans/impact-center.md). Os quatro checks passaram. A revisão foi estática e o piloto abaixo está pendente.

## Implementação local em `feat/impact-center`

- [x] Centralizar Versões, Alterações e Grafo. A lista de versões abre o relatório com a base indicada pelo CI. Uma PR pode ser consultada independentemente de uma versão.
- [x] Buscar PR por título, número ou componente. A busca por componente usa o novo campo opcional `componentNames` do índice. Índices antigos precisam ser regenerados para essa busca.
- [x] Abrir Revisar e o grafo a partir do relatório, mostrar dependências incertas e diferenciar uma comparação local sem histórico Git de um intervalo com zero PRs. Preservar exportações Markdown, JSON e CSV.
- [ ] Validar no DS externo com RCs e PRs reais, incluindo expiração e remoções. O grafo usa a branch indicada na tela. A prévia de Revisar depende da publicação dessa branch. Nenhum dos dois garante o conteúdo histórico do SHA.
- [ ] Concluir os critérios de confiabilidade do relatório, validar com Produto e Design e avançar para consulta das versões pelo MCP.

## Decisão

Manter o Impact Center dentro de Impacto, com inventário, grafo, histórico, comparação e exportação. Antes de integrar IC0–IC4, demonstrar que o relatório representa as versões escolhidas e explicita o que não foi medido. Começar pelo armazenamento estático. Preservar a revisão visual existente e os links para o grafo.

O primeiro objetivo é orientar uma decisão de release. Ao abrir uma versão candidata (RC), a equipe deve conseguir responder **o que mudou, onde conferir e o que ainda falta validar**. A evolução seguinte é ajudar quem consome o DS a atualizar seu aplicativo.

## Navegação centralizada em Impacto

Manter **Catálogo · Revisar · Impacto** no topo. O Catálogo apresenta o que existe. Impacto ajuda a decidir onde olhar. Revisar abre a comparação visual do item escolhido e permite retornar ao relatório. Reutilizar a comparação existente.

| Destino | Pergunta principal |
| --- | --- |
| Versões | O que entrou nesta RC e onde precisamos testar? |
| Alterações | O que uma PR específica afeta, mesmo antes de entrar em uma versão? |
| Grafo | Quem usa este componente ou token e por qual caminho? |

**Entrada.** Abrir a última versão publicada na linha selecionada. Sem versões, abrir Alterações. Se houver somente o grafo, abrir a busca do grafo. Um link direto sempre tem precedência. Se a referência expirar, explicar a ausência sem substituir a análise. Sem dados, orientar sobre a primeira publicação em um estado vazio.

**Organização.** Em Versões e Alterações, usar uma lista pesquisável à esquerda e o relatório à direita. Em telas pequenas, abrir o detalhe em uma segunda tela e preservar a posição da lista ao voltar. Exibir o título legível da alteração antes do número da PR. Em Versões, indicar claramente a base automática e oferecer “Trocar base”. Em Alterações, buscar por título, número ou componente, com filtro de abertas e encerradas.

**Relatório comum.** Começar com a origem, o que mudou e a ação prioritária. Agrupar por item alterado, com a evidência e os usos relacionados na mesma linha. Mostrar uma tela uma só vez, mesmo quando afetada por mais de um componente. Expandir para ver as causas. Separar diferenças observadas, possíveis efeitos e verificações pendentes. Deixar histórico, detalhes técnicos e exportações sob demanda. Uma PR usa a própria base. Uma versão agrega o intervalo e permite abrir as PRs que contribuíram.

**Escolhas de escopo.** Remover a página independente de visão geral e a fileira de indicadores repetidos. Manter os totais nas listas em que ajudam a filtrar. Remover Configurações da área e orientar instalação pela CLI e documentação. Quando faltar uma evidência, explicar a causa no local afetado. Manter o grafo acessível mesmo para quem ainda não publicou uma PR.

**Validação com pessoas.** Entregar um link para Produto ou Design e pedir que identifiquem uma mudança confirmada, um efeito apenas possível e abram a comparação. Pedir à engenharia que localize uma PR aberta pelo número e descubra quem usa um token sem partir de uma RC. Observar se os nomes das três entradas guiam as tarefas sem ajuda.

Usar um único grafo com contexto visível. A entrada direta abre o DS na versão selecionada. A partir de uma PR ou RC, “Ver no grafo” preserva a origem, destaca o item e seus dependentes e indica a versão analisada. Permitir expandir para o grafo completo da mesma versão e voltar ao relatório com os filtros preservados. Para remoções, mostrar os usos na base e identificá-la. Se faltar o grafo histórico, informar a lacuna e oferecer o grafo atual como escolha explícita.

A PR #34 já integra o grafo e oferece atalhos. [ImpactCenterView](https://github.com/pablostefan/morphix/blob/a3101d3/studio/src/components/impact/ImpactCenterView.tsx#L152) recebe a versão do Studio. Ao abrir o grafo pelo relatório, garantir que o artefato corresponde ao SHA indicado, além de focar o símbolo.

**Aceite** — usar um componente com dependentes diferentes na branch padrão, em uma PR e na RC 3. Conferir os três caminhos, compartilhar o link, recarregar e voltar ao relatório. A origem, a versão e o foco devem permanecer corretos. Preservar links antigos com `?view=graph`.

## Consulta independente por PR

Qualquer PR analisada pelo Morphix pode ser o ponto de entrada, mesmo aberta e sem RC. Em **Impacto → Alterações**, localizar pelo número e abrir o relatório da última análise publicada. Mostrar a base comparada, o commit analisado, alterações diretas, dependentes e caminhos, páginas, risco e motivos, validações e links disponíveis. Distinguir o que pode ser afetado do que mudou visualmente.

O [MCP atual](../mcp.md) já oferece `morphix_pr_summary`, `morphix_impact_report` e `morphix_component` para prévias publicadas. A PR #34 acrescenta lista, detalhe e retenção no Impact Center. Em IC5, reutilizar a consulta por número e complementar com o histórico retido quando a prévia expirar. Informar quando a análise estiver ausente ou expirada.

**Aceite** — com zero RCs cadastradas, abrir uma PR, publicar a análise e consultar o mesmo número no Studio e no MCP. Enviar outro commit e conferir a atualização do SHA e dos resultados. Após encerrar a PR e remover a prévia, verificar que o relatório permanece consultável durante a retenção, sem oferecer links expirados.

## Fluxo principal do Design System · abrir a RC 3 e entender a entrega

**Requisito** — criar a RC 3 dispara a geração do relatório RC 2 → RC 3, mesmo que ninguém abra o Studio ou consulte uma IA. Ao clicar na RC 3 no histórico, o usuário vê esse relatório imediatamente. Comparar com outra base continua disponível como ação secundária e não altera o relatório original.

Na PR #34, o clique já usa `previousCutId` e a CI salva o comparativo JSON quando encontra a base. Faltam consolidar o histórico completo, garantir a base correta, publicar uma versão legível automaticamente e conectar o MCP. Priorizar essa parte de IC5 antes das outras consultas do Impact Center.

### O que deve aparecer no relatório

| Pergunta | Evidência necessária |
| --- | --- |
| O que entrou desde a RC 2? | Histórico de commits alcançáveis pela RC 3 e ausentes da RC 2, agrupados por PR quando possível. Incluir commits diretos, reversões, documentação, testes e infraestrutura. Preservar os SHAs sem PR identificada. |
| O que mudou de fato no Design System? | Saldo entre os dois SHAs por componente, API, token, tema, página e fluxo. Distinguir adição, modificação e remoção. Mostrar valor anterior e atual quando medidos. |
| Onde pode haver impacto? | Caminhos de dependência, telas e fluxos relacionados, risco com motivos e cobertura do grafo. Identificar apps externos somente quando houver dados desses consumidores. |
| O que já foi validado? | Comparações visuais, acessibilidade e testes vinculados ao par exato. Sinalizar separadamente evidências de PRs e verificações ausentes. |
| O que devo testar? | Lista priorizada de cenários com motivo, link para prévia ou evidência e lacunas. Marcar recomendações como sugestões. |

Exemplo de aceite — uma PR altera a cor de um token e outra desfaz a alteração antes da RC 3. As duas aparecem no histórico. A cor não aparece no saldo final. Um ajuste de documentação feito diretamente na branch também aparece, mesmo sem PR ou componente associado.

### Publicação automática e consulta por IA

1. **CI** — ao publicar a tag ou branch configurada, resolver os dois SHAs e registrar a base escolhida. Gerar o JSON do par em `_morphix/impact/cuts/diffs/` e derivar dele um Markdown com o mesmo nome base. Incluir identidade do projeto, versões, SHAs, data, cobertura por seção e links. Publicar os arquivos antes de atualizar o índice. Preservar o par consultável enquanto a RC alvo estiver retida, mesmo após a remoção da prévia ou do snapshot anterior.
2. **Studio** — abrir o resumo do par salvo com atalhos para histórico, mudanças finais, impactados e validações. Oferecer “Copiar relatório”, Markdown e JSON. O link permanente identifica o par de versões. Se o relatório estiver parcial, exibir a causa e quais seções ainda são confiáveis.
3. **MCP somente leitura** — usar as ferramentas propostas em IC5. `morphix_list_cuts` resolve a versão e `morphix_cut_report(to: "v1.4.0-rc.3")` lê o par registrado. Um `from` explícito consulta outro par. Começar pelo resumo com links e permitir buscar detalhes por seção, sem enviar todo o histórico em cada pergunta. Se o rótulo for ambíguo, devolver as opções com SHA. Sem relatório exato, declarar a limitação e não reconstruir o histórico por inferência.
4. **Outras ferramentas** — disponibilizar o mesmo Markdown para anexar a uma conversa e o JSON para automações. Prever `morphix_mcp report --cut v1.4.0-rc.3 --out rc3.md`. A geração independe de credencial de IA. Para uso interno, respeitar as permissões do repositório e tratar texto de commits e PRs como dados não confiáveis.

**Aceite de ponta a ponta** — antes de abrir o Studio, baixar os dois arquivos gerados pelo pipeline. Clicar na RC 3 e consultar o MCP apenas pelo alvo. Conferir que Base, Alvo, SHAs, contagens, reversões, commits sem PR e lacunas coincidem nos três canais. Publicar uma RC 4 e repetir a consulta da RC 3. Ela deve continuar mostrando RC 2 → RC 3.

## Como a revisão deve funcionar

Exemplo fictício para validar a experiência no DS externo.

> **RC 2 em comparação com RC 1** · Revisar pagamento\
> O botão Continuar mudou de tamanho. A tela de pagamento usa esse botão.\
> **Ver antes e depois** · **Abrir fluxo de pagamento**\
> Acessibilidade sem resultado para esta versão. Histórico de PRs indisponível.

Só afirmar mudança de tamanho quando houver evidência correspondente. Se houver apenas uma referência de código, usar “Pode afetar pagamento”. O grafo indica onde procurar. Uma diferença visual exige capturas comparáveis e uma regressão exige uma regra ou avaliação humana.

- **Produto e Design** veem primeiro as mudanças com prévia, itens novos e pendências. Um componente novo abre a prévia atual. Uma remoção mostra a última versão disponível. Sem captura, explicar a lacuna. A revisão pode ser feita sem abrir o GitHub.
- **QA** abre páginas, estados e passos de fluxo relacionados. Separar “verificado sem alteração”, “diferença encontrada” e “não executado”. Não atribuir ao corte inteiro o resultado de uma PR isolada.
- **Engenharia e DS** expandem origem, SHAs, PRs, tokens, cadeia de dependências e motivos do risco. Manter configurações fora da leitura principal. Aprovação compartilhada segue o [plano de Produto e Design](product-design-review.md).

## Antes do merge da PR #34

As referências abaixo apontam para o código da PR em `a3101d3`. Os itens são propostas de correção, ainda não executadas.

### 1. Garantir a identidade de cada versão · CLI e CI

- [ci_command.dart, linhas 799–850](https://github.com/pablostefan/morphix/blob/a3101d3/packages/morphix/lib/src/ci/ci_command.dart#L799) resolve o SHA de `--to`, mas chama `_buildHead` sobre o projeto atual. Rejeitar ref inválida e impedir publicação com código divergente. Para a primeira entrega, exigir checkout limpo no SHA alvo e explicar como corrigir. Suporte a outra ref pode usar checkout isolado depois.
- [Seleção da base](https://github.com/pablostefan/morphix/blob/a3101d3/packages/morphix/lib/src/ci/ci_command.dart#L1996) usa a primeira entrada distinta e depois tenta uma tag por data. Usar a versão ancestral compatível da mesma linha de release. Em caso ambíguo, pedir `--from`. Fixar o intervalo pelos SHAs gravados. Identificar cada publicação por ref e SHA, pois dois pushes em `release/1.4` hoje reutilizam o mesmo identificador. Repetir o mesmo corte deve ser idempotente.
- [Sem snapshot anterior](https://github.com/pablostefan/morphix/blob/a3101d3/packages/morphix/lib/src/ci/ci_cuts.dart#L869), todos os componentes entram como adicionados. Isso também afeta `--no-publish`, que não recebe armazenamento para ler a base. Separar leitura de escrita. Primeiro corte gera inventário. Base solicitada e ausente gera comparação indisponível ou parcial, preservando o histórico Git válido. Nunca inferir novidades a partir de uma base ausente.

**Aceite** — executar o comando real com checkout diferente de `--to`, ref inexistente, primeiro corte, dois pushes na mesma branch, tag mais recente de outra linha e execução local sem publicação. Conferir SHA, objetos gravados e ausência de escrita no modo local.

### 2. Preservar o significado dos dados · CI e Studio

- [Histórico Git](https://github.com/pablostefan/morphix/blob/a3101d3/packages/morphix/lib/src/ci/ci_cuts.dart#L581) reconhece PRs pelo assunto dos commits. Informar “PRs identificadas” e registrar quando faltam histórico, vínculo ou detalhe. Uma PR sem detalhe recebe hoje risco baixo. Usar “não avaliado”. Falha de Git e zero resultados são casos distintos.
- [Comparador local](https://github.com/pablostefan/morphix/blob/a3101d3/studio/src/lib/cutDiffClient.ts#L310) preenche PRs, autores e commits com zero. O Studio já avisa sobre o cálculo local, mas os números e o Markdown ainda sugerem ausência confirmada. Expor a disponibilidade por seção no contrato aditivo v1 e preservar a distinção na tela, Markdown, JSON e CSV. Para pares arbitrários, apresentar a comparação estrutural e oferecer o comando para gerar o histórico exato na CI.
- [Carregamento](https://github.com/pablostefan/morphix/blob/a3101d3/studio/src/lib/impactLoader.ts#L848) aceita um relatório com ID alvo preenchido e permite base solicitada nula. Conferir os dois IDs e os SHAs disponíveis. Link expirado ou base podada deve explicar a indisponibilidade e permitir nova seleção.
- [Critérios do CI](https://github.com/pablostefan/morphix/blob/a3101d3/packages/morphix/lib/src/ci/ci_cuts.dart#L846) incluem arquivo tocado e vínculo com PR. O navegador compara hashes e contagem de histórias. Separar atividade no intervalo do saldo entre versões. Uma mudança revertida continua no histórico. Só entra no saldo se persistir nos dados comparáveis. Publicar os motivos do risco e calcular apenas o que as evidências permitem.
- [Dependências](https://github.com/pablostefan/morphix/blob/a3101d3/packages/morphix/lib/src/ci/ci_cuts.dart#L897) usam o grafo alvo e ignoram componentes removidos como origem. Para remoções, consultar também o grafo base e rotular antigos usos. Validar widgets sem anotação, tema global e tokens homônimos com IDs estáveis. Informar limites de profundidade e cobertura. Sem grafo, impacto desconhecido.

**Aceite** — usar os mesmos exemplos de entrada em Dart e TypeScript. Verificar concordância nas medidas comuns e indicação explícita de lacunas nas demais. Relatórios antigos permanecem legíveis. Falha do Impact Center não interrompe a comparação visual principal.

### 3. Provar o fluxo no DS externo · integração e experiência

Usar o [playground](https://github.com/pablostefan/morphix-ds-playground) com dados fictícios. Habilitar o armazenamento estático, o grafo, os eventos de corte e o histórico Git completo. Preparar uma lista independente dos commits, componentes e usos esperados antes de abrir o Studio.

| Cenário | Resultado que comprova o comportamento |
| --- | --- |
| RC 1 com botão, página e fluxo | Inventário inicial, sem alegar que tudo é novo |
| RC 2 altera um token usado pelo botão e adiciona um componente | Caminho do token até a página, prévia do novo item e PR identificada |
| RC 3 reverte o token e remove o componente | RC 2 → 3 mostra remoção e antigos usos. RC 1 → 3 preserva atividade quando disponível e exclui do saldo as mudanças revertidas |
| Par não adjacente sem relatório da CI | Histórico indisponível na tela e exportações. Gerar depois o par exato e conferir a lista de PRs |
| Base expirada, clone raso, grafo ausente e prévia removida | Ações e textos específicos para cada lacuna, sem números fabricados ou troca silenciosa de versão |

Corrigir e verificar dois casos de compartilhamento antes do piloto.

- Selecionar “sem versão anterior”, copiar a URL e recarregar. [urlState.ts](https://github.com/pablostefan/morphix/blob/a3101d3/studio/src/lib/urlState.ts#L143) perde a escolha vazia. Distinguir a escolha explícita da seleção automática para que outra pessoa veja a mesma versão.
- Negar acesso à área de transferência e copiar as notas. [ImpactCutsView.tsx](https://github.com/pablostefan/morphix/blob/a3101d3/studio/src/components/impact/ImpactCutsView.tsx#L147) anuncia download sem iniciá-lo. Reutilizar a opção de baixar o arquivo ou informar a falha.

Registrar URLs, SHAs e resultados no checklist da PR. Validar link direto, voltar do detalhe, teclado, telas estreitas e exportações. Pedir a uma pessoa de Produto ou Design que identifique a tela a revisar e abra a evidência sem orientação técnica. Sem essa validação, registrar a experiência como pendente.

## Depois do piloto

1. **IC5, MCP somente leitura.** Reutilizar os artefatos publicados. Começar por “o que mudou entre estas versões?” e “onde preciso testar?”. Exigir os mesmos números, lacunas e links do Studio. Evitar um terceiro algoritmo de comparação.
2. **G3 e piloto de migração.** Com [uso em apps consumidores](impact-graph.md), simular a renomeação de um parâmetro público em um app separado. Comparar catálogos, classificar a quebra, localizar chamadas e testar uma correção declarativa com `fix_data.yaml` e `dart fix`. Aceitar quando o app voltar a compilar e a prévia confirmar o efeito esperado. Sem inventário do app, restringir conclusões ao DS analisado.
3. **IC6, Teams.** Validar primeiro uma notificação de RC em simulação com link para o par exato. Depois habilitar PRs conforme preferência do time, deduplicando por evento e SHA. IC7 fica condicionado à necessidade de histórico centralizado, permissões ou aprovação compartilhada. O cliente HTTP da PR envia `maxCuts`, mas a retenção no servidor ainda precisa ser demonstrada.

## Outras ideias e como decidir se avançam

| Frente | Experimento pequeno | Critério para avançar |
| --- | --- | --- |
| Incidentes virando regressões, em paralelo ao piloto | Mapear manualmente dez relatos sanitizados para cenário, passos e resultado esperado | Pelo menos cinco casos reproduzíveis. Só então testar sugestões de IA com revisão humana |
| Analytics e feature flags | Um fluxo, duas configurações e coletor falso com 5–10 eventos | Detectar evento ausente, duplicado ou propriedade proibida sem enviar dados reais |
| Movimento | Cinco capturas em instantes fixos e versão com movimento reduzido | Revelar uma diferença que a captura final oculta |
| Desempenho | Repetir medições em dez cenários pesados, em modo profile e aparelho controlado | Distinguir uma regressão repetível da variação normal antes de considerar bloqueio de PR |

Cada experimento alimenta as evidências existentes. Manter dados de suporte e exemplos internos fora do playground público. A IA pode propor cenários ou resumir resultados, sempre vinculados à fonte.
