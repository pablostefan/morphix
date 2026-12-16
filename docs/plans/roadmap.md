# Roadmap do Morphix

Decisões de produto de 13/12/2026. Este documento registra o escopo e a ordem sugerida de execução. Os planos técnicos vinculados detalham cada área e podem conter propostas anteriores que ficaram fora deste escopo.

O Morphix reúne evidências para responder o que mudou, quem pode ter sido afetado e o que precisa ser validado. O Studio apresenta essas informações às equipes. O MCP oferece acesso estruturado e somente leitura aos agentes de IA. A interpretação por uma LLM é opcional.

## Entrega prioritária · piloto sem cobrança

A primeira entrega termina quando uma equipe consegue publicar uma mudança, revisá-la e consultar o impacto da versão sem acompanhamento de quem desenvolve o Morphix. O piloto usa dados fictícios. A demonstração pública não deve receber conteúdo privado.

| Jornada | Evidência para encerrar | Situação |
| --- | --- | --- |
| Entender o fluxo | Abrir o livro no Studio, explorar o Catálogo, ir a Revisar e consultar Impacto. Instalação disponível em separado. | Guia implementado. Teste automático em desktop e celular em `studio/e2e/productGuide.e2e.ts`. |
| Publicar a primeira prévia | Uma equipe segue o [guia de instalação](../../README.md) em um projeto limpo e compartilha a prévia. Registrar tempo e impedimentos. | Playground disponível. Falta o teste autônomo com outra equipe. |
| Tomar uma decisão visual | Produto ou Design abre o convite, pede um ajuste, confere a nova versão e aprova. Engenharia encontra o pedido na PR e pelo MCP. | Fluxo técnico exercitado. Falta o piloto com participantes reais. |
| Consultar a entrega | Identificar a PR e a mudança entre duas RCs no Studio e conferir o relatório. | Histórico publicado no playground, com as PRs #25 e #26. |

**Regra de saída.** Registrar o resultado de cada jornada, versão testada e bloqueios. Corrigir antes da entrega falhas que impeçam completar a jornada, exponham dados ou produzam uma decisão incorreta. Encaminhar melhorias opcionais para depois do piloto.

**Depois do piloto.** Retomar cobrança, planos e licenças somente após decisão explícita. A integração opcional com Figma aguarda acesso. Nenhum desses itens condiciona esta entrega.

## Integrações prioritárias do piloto

| Frente | Disponível | Validação que falta no piloto |
| --- | --- | --- |
| [Notificações](../notifications.md) | Teams e Slack para PRs e RCs, com simulação e filtros por destino. | Confirmar recebimento em canais de teste autorizados. |
| [Suporte](../support-connectors.md) | Sincronização de GitHub Issues e Azure Boards, abertura com confirmação interativa e credencial separada. | Criar e sincronizar um chamado autorizado em cada provedor. |
| [Contexto de IA](../mcp.md) | O MCP explica caminhos de impacto, incertezas e pontos para validar. | Conferir as recomendações em uma PR do piloto. |
| [Dependências das prévias](../preview-dependencies.md) | Fakes de construtor e injeção na árvore com adaptadores do projeto. | Exercitar o adaptador da aplicação consumidora. |
| [Grafo](../mcp.md) | Dependências diretas e indiretas, consumidores fora do catálogo e avisos de cobertura. | Conferir os caminhos contra os usos de um pacote consumidor. |

Na [PR de teste #1](https://github.com/pablostefan/morphix-ds-playground/pull/1) (`8a940ec`), o MCP via stdio identificou o caminho indireto `DsNotice → DsTokens → DsSpacing` e o uso direto de `DsCard` por `_JourneyPage` em `lib/src/pages/parcel_tracking_page.dart`, mesmo sem entrada própria no catálogo.

## Direção comercial

Oferecer o Morphix a equipes que mantêm bibliotecas e aplicações Flutter. A primeira hipótese comercial é que equipes pagariam para descobrir o impacto de uma alteração e coordenar sua validação entre Engenharia, Produto e Design.

- Manter regras, nomes de times, caminhos, credenciais e integrações de cada organização fora do produto distribuído. Usar somente exemplos fictícios na documentação, nas demonstrações e nos testes.
- Permitir distribuição do MCP por plugins de terceiros e manter um plugin próprio com skills portáteis.
- Validar desde a primeira fase com equipes externas, usando projetos de demonstração. Medir tempo até a primeira revisão, capacidade de identificar consumidores e disposição para pagar por colaboração e histórico.
- Antes de um piloto pago, revisar licenças e direitos de distribuição, definir acesso e retenção dos relatórios e validar que dados privados ficam restritos às pessoas autorizadas. Separar resultados por pasta não garante controle de acesso.
- Decidir preço, unidade de cobrança e hospedagem após os pilotos. Uma hipótese é licenciar por equipe, incluindo revisores ocasionais sem custo por assento.

## Frente transversal · Plugin para agentes

PRs [#51](https://github.com/pablostefan/morphix/pull/51) e [#57](https://github.com/pablostefan/morphix/pull/57) integradas. [Plano](ai-plugin.md) · [Auditoria](ai-plugin-audit.md) · [Instalação e respostas assistidas](../agent-plugin.md). Cada consumidor mantém seu plugin de DS.

- [x] Preparar nove skills, perfis de leitura, comandos locais e instruções por cliente na proposta.
- [x] IA-1 a IA-3 · CLI e MCP sinalizam evidências incompletas. Reteste em cópia isolada de `9698d5c` com dependências resolvidas. Passaram 53 testes do SDK (`morphix_agent_verify`, `morphix_agent_tokens` e `morphix_ci_tokens`) e 66 do MCP (`answers` e `server`). A validação dos clientes permanece em IA-5.
- [ ] IA-4 · Instalação e atualização via SDK e isolamento de projetos, catálogos e credenciais fictícias validados em POSIX. Pendentes Windows e CI remoto desta rodada.
- [ ] IA-5 · OpenCode e Copilot CLI exercitados com pedido aberto simulado. [Claude Code e Codex CLI](../testing/agent-clients.md) instalados em isolamento. Codex CLI consultou a PR real e gerou um rascunho. Faltam sessão MCP no Claude Code, descoberta no ChatGPT desktop e envio humano em pedido real.

## Base disponível

[Validação do playground publicado, limites visuais e RCs](../testing/playground-publicado.md).

- Catálogo de componentes, páginas e fluxos, com suporte ao `@Preview` do Flutter e edição interativa de propriedades e variantes.
- Revisão visual de Antes e Depois, capturas e diferenças de pixels. Para componentes novos, a primeira prévia serve de referência.
- Verificações de acessibilidade, comparação semântica e simulação de leitura em voz alta.
- Grafo de dependências com Dart Analyzer e Impact Center com análise de PRs individuais, histórico de versões, comparação de RCs e exportação em Markdown, JSON e CSV.
- CI com publicação do Studio, comentários e validações de PRs. MCP com consultas ao catálogo, impacto e acessibilidade.

## Próximas fases

As fases abaixo são propostas de trabalho. Ao concluir uma entrega, registre aqui o que foi validado e vincule a PR ou evidência correspondente.

### Fuzz de limites visuais

K1 e K2 integrados ([#74](https://github.com/pablostefan/morphix/pull/74)). Teste local com Flutter no playground validou 314 casos e 7 achados novos no cenário de regressão. Na [PR #23 do playground](https://github.com/pablostefan/morphix-ds-playground/pull/23), o teste restrito a mensagens longas detectou 5 novos erros em 51 casos do Banner e bloqueou a revisão. [Evidências e limites do teste](knob-fuzz.md#aceite). K2 publica `fuzz.json` no push quando habilitado e compara PRs apenas com uma Base válida, completa, de cobertura total e com SHA e configurações compatíveis. Com `gate: block`, só achados novos em uma comparação completa bloqueiam; resultados parciais (por truncamento, execução incompleta ou casos ignorados) e comparações indisponíveis são sinalizados e não bloqueiam. O Studio mostra um selo lateral para componentes com achados e a aba **Limites visuais** na revisão por componente, com estados **novo**, **preexistente** ou **sem comparação**. Consulte o [plano](knob-fuzz.md).

**Integrado na [PR #77](https://github.com/pablostefan/morphix/pull/77) e validado pelo Tester.** O MCP usa o relatório publicado para resumir limites visuais, sugerir tarefas e reproduzir os achados no detalhe por componente, sem executar Flutter. Comparação sem Base disponível permanece indisponível, sem tratar ausência como zero. O comentário de PR foi atualizado na [PR #76](https://github.com/pablostefan/morphix/pull/76).

**Comparação entre RCs integrada na [PR #78](https://github.com/pablostefan/morphix/pull/78).** A Central de Impacto compara os limites visuais entre RCs completas e compatíveis, mostra achados novos, existentes e resolvidos, e oferece exportações Markdown, JSON e CSV no Studio. Um snapshot compacto opcional (schema 1) permite calcular o delta sem incluir mensagens ou exemplos dos achados. Primeira RC, relatório legado ou configuração incompatível deixam a comparação indisponível; truncamento ou casos ignorados indicam resultado parcial. Ausência de variação não comprova resolução. A etapa não altera o gate nem o risco da revisão. O MCP lê o diff publicado.

### 1. Relatórios de releases e MCP · prioridade máxima

Aproveitar os cortes automáticos do CI. Ao abrir a RC 3, apresentar por padrão as mudanças desde a RC 2. Permitir outras bases e preservar a consulta de qualquer PR, mesmo sem vínculo com uma RC.

- Disponibilizar o relatório de cada corte pelo MCP com PRs, componentes, tokens, alcance potencial e achados de acessibilidade quando disponíveis.
- Permitir que qualquer LLM produza resumos para Engenharia, Produto, Design e QA a partir das mesmas evidências.
- Diferenciar histórico indisponível de uma lista comprovadamente vazia. Validar com três RCs e uma PR integrada no DS de teste.
- Enviar um resumo com link direto para o corte a grupos e canais configuráveis no Teams, Slack ou via webhook JSON. Começar em simulação e manter as URLs nos segredos do CI.

**Validação parcial em 15/12/2026.** [Relatórios e avisos](../ci.md#relatórios-e-avisos-de-rc) · [Consultas MCP por público](../mcp.md). O índice público do playground contém RC1, RC2 e RC3. O MCP local via stdio selecionou RC2 (`f897bb736a29`) ao consultar RC3 (`3c2360b97c12`) nos quatro públicos, com alterações em `order_history_page` e `signup_flow`. Os relatórios antigos não confirmam o histórico Git. Separadamente, a [PR integrada #19](https://github.com/pablostefan/morphix-ds-playground/pull/19) retornou os dois itens arquivados mesmo após a remoção da prévia. A simulação local de Teams, Slack e webhook preservou o link RC2 → RC3. No ciclo posterior `v1.1.0-rc.1` a `v1.1.0-rc.3`, o índice confirmou o histórico e uma PR por intervalo, [#25](https://github.com/pablostefan/morphix-ds-playground/pull/25) e [#26](https://github.com/pablostefan/morphix-ds-playground/pull/26). A publicação de acessibilidade nesse ciclo e a entrega real nos canais ainda precisam de confirmação.

Planos relacionados — [Impact Center](impact-center.md), [versões](impacto-releases.md) e [MCP](mcp-integration.md).

### 2. Configuração por time, grafo do monorepo e usos depreciados · prioridade máxima

#### Adoção independente por time

A [seleção por escopo](../ci.md#equipes-em-um-monorepo) usa `morphix.workspace.yaml` e `ci scopes`. Cada equipe mantém seu catálogo e sua configuração. Pacotes na raiz declaram caminhos explícitos. Em subdiretórios, a própria pasta já entra na seleção. Caminhos compartilhados podem acionar várias equipes. Para escolher uma delas manualmente, use `--scope`. Projetos com uma configuração única continuam funcionando.

O identificador da equipe acompanha comentários, status, artefatos, manifestos e índices de impacto. O Studio oferece um diretório opcional por `studio_url`. O MCP aceita `--scope` ou `MORPHIX_SCOPE` na raiz do workspace e confere a equipe publicada quando disponível. O diretório não consolida relatórios de equipes diferentes. A CI valida prefixos e rejeita a gravação de histórico estático de outra equipe. O teste de colisão de RCs é local. A separação dos relatórios não substitui controles de acesso.

#### Grafo e localização de usos depreciados

O Dart Analyzer percorre os [consumidores configurados](../ci.md#consumidores-e-usos-depreciados), inclusive sem catálogo, anotações ou CI próprios. O grafo registra declaração, símbolo, módulo, arquivo, linha e coluna, além de erros e pacotes ignorados. O Studio oferece filtros e agrupamento. O MCP consulta o grafo publicado ou um arquivo local com paginação.

Com cobertura completa e equivalente, a PR informa a soma dos aumentos por declaração e símbolo. Quando as linhas adicionadas permitem identificar as ocorrências, Studio e MCP exibem **Novo na PR**. Em casos ambíguos, apenas o total é informado. A correção do código fica a cargo das ferramentas de cada equipe.

#### Validação no playground

O [monorepo de demonstração](https://github.com/pablostefan/morphix-ds-playground/blob/codex/monorepo/MONOREPO.md) usa artefatos de CI com retenção de 14 dias. A branch de testes preserva o site principal.

| Cenário | Equipes selecionadas | Evidência a conferir |
| --- | --- | --- |
| [Cartão e checkout #5](https://github.com/pablostefan/morphix-ds-playground/pull/5) | `ds` | Checkout sem catálogo, três usos depreciados, um novo |
| [Perfil #6](https://github.com/pablostefan/morphix-ds-playground/pull/6) | `profile` | Catálogo próprio com o cartão de perfil |
| [Token compartilhado #7](https://github.com/pablostefan/morphix-ds-playground/pull/7) | `ds` e `profile` | Dois relatórios, manifestos e artefatos independentes |

### 3. Suporte e rastreabilidade de issues · prioridade alta

**3.1 · Coleta disponível.** A [skill portátil de suporte](../agent-tools.md#suporte-sem-morphix-no-aplicativo) pode ser distribuída pelo plugin do Design System sem exigir Morphix ou MCP no app. Coleta componente ou tela, problema, resultado esperado e passos quando reproduzível. Inclui versões disponíveis e aceita Figma, evidências e código opcionais.

**3.2 · Registro guiado.** A skill orienta o agente a consultar duplicatas e solicitar confirmação do rascunho e destino antes de criar uma issue no GitHub ou um item no Azure Boards pelos conectores do cliente. Sem integração, entrega texto para copiar. O MCP Morphix permanece somente leitura. A validação com escrita real em cada provedor está pendente.

**3.3 · Suporte no Impact Center.** A [aba Suporte](../support.md) lê uma lista revisada local ou publicada com o índice da equipe. Liga chamados ao grafo, cenário, PR de correção e versão declarada. Mostra recorrência por componente e correções por versão apenas para defeitos confirmados.

**3.4 · Sincronização opcional.** [Jobs agendados](../support.md#sincronização-agendada) leem chamados marcados no GitHub Issues ou Azure Boards por equipe. A triagem e a entrega exigem marcação explícita. Os conectores foram testados com respostas simuladas. Falta validar a publicação com credenciais reais nos dois provedores.

### 4. Regressões e planos de teste · prioridade alta

- **4.1.1 · Rastreabilidade.** A [aba Suporte](../support.md#testes-de-regressão) liga cada defeito confirmado à PR, à versão entregue e à prova de regressão. Identifica entregas sem teste comprovado.
- **4.1.2 · Geração assistida.** A [skill de regressão](../../plugins/morphix/skills/morphix-regression/SKILL.md) usa o contexto de um chamado confirmado via `morphix_regression_context` para propor um teste com dados fictícios e revisão humana.
- **4.1.3 · Verificação automática.** O [verificador](../../tools/regression/verify.dart) e o [modelo de CI](../../templates/github/regressions.yml) registram a falha de expectativa na base e o sucesso no commit corrigido. A [integração local](../../tools/regression/integration_test.dart) também cobre a rejeição de erro de compilação. A publicação automática pelo workflow foi validada no playground (PR descartável #9, evidência DEMO-102): veja [phase-4-handoff.md](phase-4-handoff.md).
- **4.2 · Planos de teste.** O detalhe da PR e a comparação de versões no Studio, junto com [`morphix_test_plan`](../mcp.md#planos-de-teste), priorizam verificações pelo grafo, mudanças e chamados confirmados. Os dois usam a mesma [amostra de validação](../../studio/test/fixtures/impact-test-plan.json). Uma recomendação descreve risco potencial e não comprova execução.

### 5. Revisão por Produto e Design

Permitir que as equipes visualizem, testem, aprovem funcionalmente ou solicitem ajustes sem conta no GitHub. Registrar a decisão e a versão revisada. Manter a comparação em destaque e separar a aprovação funcional da permissão de integrar código. Ver [plano de revisão](product-design-review.md).

**Validado no ambiente real (15/12/2026, pendente de piloto):** convites, aprovação visual, solicitações com conversa e ciclo de vida, filtros, resumo único na PR, imagem original na Azure com limpeza no fechamento, reabertura e timer, e consulta pelo MCP. A limpeza automática usa o evento `pull_request` e está ativa na `main` do playground, com o Morphix fixado em `e6d74e8`. As páginas e fluxos em branco do playground foram corrigidos (PR #19 do playground). Pendente: piloto com Produto e Design. Ver [validação final](phase-5-final-validation.md) e [handoff da fase 5](phase-5-handoff.md).

### 6. Analytics e feature flags · prioridade média

**6.1 · Piloto local.** [Coletor de teste e checkout com duas configurações](../analytics-testing.md).

**6.2 e 6.3 · Checkout externo e CI validados.** O [run do playground](../analytics-testing.md#validação-real-da-fase-6) publicou o artefato com seis eventos conferidos em cada cenário, com e sem entrega expressa.

**6.4 · Relatório publicado.** JSON conferido no GitHub Pages e testes locais do Studio aprovados. Falta conferir a aba Impacto → Analytics no navegador.

**6.5 · MCP validado.** [`morphix_analytics`](../mcp.md#analytics-da-pr) retornou os dois cenários da PR de teste e filtrou o checkout expresso pela conexão stdio real.

Validar eventos e parâmetros em etapas de fluxos, detectando ausências, duplicações e propriedades incorretas ou proibidas. Exercitar combinações relevantes de flags. Começar com um fluxo crítico e um coletor de teste, usando adaptadores opcionais.

### 7. Governança e adoção do DS · prioridade média

Identificar possíveis componentes equivalentes fora do DS e usos de cores, espaçamentos e estilos fora dos tokens. Acompanhar adoção por módulo e evolução entre RCs. Sinalizar candidatos para revisão quando a equivalência for incerta.

**7.1 · CLI e histórico de RCs.** [`ci governance`](../ci.md#governança-e-adoção-do-ds) conta chamadas por módulo e sinaliza equivalentes e literais. O primeiro teste do playground comparou `v1.0.0-rc.2` e `v1.0.0-rc.3` com a mesma política. As duas tags antecedem o app consumidor, por isso a comparação cobre páginas e widgets. Na execução local os deltas foram zero. A análise separada do checkout atual encontrou dois usos e nenhum candidato.

**7.2 · Studio e MCP.** A Central de Impacto e [`morphix_governance`](../mcp.md#governança-da-pr) consultam o mesmo histórico opcional com filtros por RC, módulo e regra. Na [PR de teste #1](https://github.com/pablostefan/morphix-ds-playground/pull/1), o artefato do [CI](https://github.com/pablostefan/morphix-ds-playground/actions/runs/49620813252) coincidiu com o histórico validado localmente. A prévia publicada abriu na RC.3 e permitiu selecionar a RC.2. Studio e MCP mostraram os mesmos 17 usos e nenhum candidato a substituição nas duas RCs.

**7.3 · Checkout consumidor.** No playground, a RC.4 usa `Card`, `ElevatedButton` e quatro literais em `apps/checkout/lib`. Na RC.5, a mesma tela usa `DsCard`, `DsButton` e os espaçamentos do DS. Na análise local do checkout, os usos do DS passaram de zero para dois, os possíveis equivalentes de dois para zero e os literais de quatro para zero. Páginas e widgets do DS servem de controle.

**7.4 · Evolução por módulo.** Em **Impacto → Governança**, a RC selecionada é comparada à anterior. Cada módulo mostra cinco indicadores com contagens e variações. A primeira RC só mostra as contagens. O filtro de regra afeta apenas a lista de achados. Para validar, rode `npm run qa -- governance.e2e.ts` em `studio/`.

**7.5 · Usos depreciados.** Com `governance.deprecated: true`, o Analyzer localiza referências depreciadas do DS por arquivo, linha e coluna. Studio e MCP comparam a contagem por módulo entre RCs. Relatórios anteriores continuam legíveis sem assumir zero. No checkout do playground, a análise local identificou `DsSpacing.medium` e `DsButton.legacy`.

**7.6 · Consolidação por time.** [Configure o mapa de caminhos para times](../ci.md#governança-e-adoção-do-ds) em `governance.teams`. Studio e MCP consolidam os totais e permitem filtrar os módulos de cada time. A validação local do playground registrou dois usos e dois depreciados no checkout e 18 usos sem depreciados nos dois módulos do DS.

**7.7 · Alertas de governança.** [Configure as regras e os destinos por time](../ci.md#alertas-de-governança-por-pr-e-rc). A PR destaca novos achados e a publicação automática de uma RC compara o corte anterior. O MCP filtra as ocorrências introduzidas. O envio para Teams e Slack começa em simulação. O bloqueio de PRs fica fora desta etapa.

**7.8 · Governança por PR no Studio.** Com um `pr.json` válido na prévia, Impacto → Governança prioriza a comparação da PR, mantendo a seleção de RC disponível quando houver histórico. A lista começa em novos achados e permite alternar entre novos, resolvidos e todos, além de filtrar por time, módulo e regra. Achados resolvidos apontam para os locais na Base.

## Decisões de escopo

- **Engavetados** — validação de performance, comparação de animações e paridade com Figma.
- **Fora do escopo** — gestão do ciclo de vida das depreciações, migração automática de versões ou componentes pelo Morphix, gerenciador próprio de issues e dependência obrigatória de uma LLM específica.
