# Roadmap do Morphix

Decisões de produto de 13/12/2026. Este documento registra o escopo e a ordem sugerida de execução. Os planos técnicos vinculados detalham cada área e podem conter propostas anteriores que ficaram fora deste escopo.

O Morphix reúne evidências para responder o que mudou, quem pode ter sido afetado e o que precisa ser validado. O Studio apresenta essas informações às equipes. O MCP oferece acesso estruturado e somente leitura aos agentes de IA. A interpretação por uma LLM é opcional.

## Direção comercial

Oferecer o Morphix a equipes que mantêm bibliotecas e aplicações Flutter. A primeira hipótese comercial é que equipes pagariam para descobrir o impacto de uma alteração e coordenar sua validação entre Engenharia, Produto e Design.

- Manter regras, nomes de times, caminhos, credenciais e integrações de cada organização fora do produto distribuído. Usar somente exemplos fictícios na documentação, nas demonstrações e nos testes.
- Permitir distribuição do MCP por plugins de terceiros. Avaliar um plugin próprio do Morphix para simplificar a instalação independente.
- Validar desde a primeira fase com equipes externas, usando projetos de demonstração. Medir tempo até a primeira revisão, capacidade de identificar consumidores e disposição para pagar por colaboração e histórico.
- Antes de um piloto pago, revisar licenças e direitos de distribuição, definir acesso e retenção dos relatórios e validar que dados privados ficam restritos às pessoas autorizadas. Separar resultados por pasta não garante controle de acesso.
- Decidir preço, unidade de cobrança e hospedagem após os pilotos. Uma hipótese é licenciar por equipe, incluindo revisores ocasionais sem custo por assento.

## Base disponível

- Catálogo de componentes, páginas e fluxos, com suporte ao `@Preview` do Flutter e edição interativa de propriedades e variantes.
- Revisão visual de Antes e Depois, capturas e diferenças de pixels. Para componentes novos, a primeira prévia serve de referência.
- Verificações de acessibilidade, comparação semântica e simulação de leitura em voz alta.
- Grafo de dependências com Dart Analyzer e Impact Center com análise de PRs individuais, histórico de versões, comparação de RCs e exportação em Markdown, JSON e CSV.
- CI com publicação do Studio, comentários e validações de PRs. MCP com consultas ao catálogo, impacto e acessibilidade.

## Próximas fases

As fases abaixo são propostas de trabalho. Ao concluir uma entrega, registre aqui o que foi validado e vincule a PR ou evidência correspondente.

### 1. Relatórios de releases e MCP · prioridade máxima

Aproveitar os cortes automáticos do CI. Ao abrir a RC 3, apresentar por padrão as mudanças desde a RC 2. Permitir outras bases e preservar a consulta de qualquer PR, mesmo sem vínculo com uma RC.

- Disponibilizar o relatório de cada corte pelo MCP com PRs, componentes, tokens, alcance potencial e achados de acessibilidade quando disponíveis.
- Permitir que qualquer LLM produza resumos para Engenharia, Produto, Design e QA a partir das mesmas evidências.
- Diferenciar histórico indisponível de uma lista comprovadamente vazia. Validar com três RCs e uma PR integrada no DS de teste.
- Enviar um resumo com link direto para o corte a grupos e canais configuráveis no Teams, Slack ou via webhook JSON. Começar em simulação e manter as URLs nos segredos do CI.

**Em validação local** — [Publicação de relatórios e avisos](../ci.md#relatórios-e-avisos-de-rc) e [consultas MCP](../mcp.md). O MCP consulta intervalos publicados. A acessibilidade cobre a versão alvo. Ainda falta validar o ciclo no DS externo e a entrega real nos canais.

Planos relacionados — [Impact Center](impact-center.md), [versões](impacto-releases.md) e [MCP](mcp-integration.md).

### 2. Configuração por time, grafo do monorepo e usos depreciados · prioridade máxima

#### Adoção independente por time

A [seleção por escopo](../ci.md#equipes-em-um-monorepo) usa `morphix.workspace.yaml` e `ci scopes`. Cada equipe mantém seu catálogo e sua configuração. Pacotes na raiz declaram caminhos explícitos. Em subdiretórios, a própria pasta já entra na seleção. Caminhos compartilhados podem acionar várias equipes. Para escolher uma delas manualmente, use `--scope`. Projetos com uma configuração única continuam funcionando.

O identificador da equipe acompanha comentários, status, artefatos, manifestos e índices de impacto. Studio e MCP leem o escopo publicado. A CI valida prefixos e rejeita a gravação de histórico estático de outra equipe. O teste de colisão de RCs é local. A separação dos relatórios não substitui controles de acesso.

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

Abrir suporte deve funcionar sem Morphix instalado ou configurado no projeto consumidor. O plugin do Design System pode distribuir o MCP independentemente da adoção do SDK, Studio ou CI pela equipe.

**Fluxo em discussão.** Uma skill poderia coletar contexto disponível, perguntar pelos campos obrigatórios definidos pela equipe e apresentar um rascunho para revisão. Com confirmação e permissão, uma integração opcional registraria uma issue ou item de backlog no sistema adotado pela organização. Sem integração, oferecer o texto pronto para encaminhar. O MCP de consulta permanece somente leitura.

Integrar ao rastreador de issues já utilizado pela equipe. Contabilizar como defeitos do DS apenas as issues confirmadas na triagem. Vincular cada issue ao componente, cenário, PR de correção e RC em que foi entregue. Mostrar recorrências por componente e correções por release.

### 4. Regressões e planos de teste · prioridade alta

- **Regressões por issue.** Reproduzir o cenário com dados anonimizados, propor um teste para revisão humana e verificar que ele falha antes da correção e passa depois. Evidenciar correções sem cobertura.
- **Planos de teste.** Usar o grafo e o histórico de problemas para sugerir telas, jornadas e cenários prioritários por PR ou RC. Mostrar pelo MCP as razões de cada sugestão e distinguir risco potencial de falha reproduzida.

### 5. Revisão por Produto e Design

Permitir que as equipes visualizem, testem, aprovem funcionalmente ou solicitem ajustes sem conta no GitHub. Registrar a decisão e a versão revisada. Manter a comparação em destaque e separar a aprovação funcional da permissão de integrar código. Ver [plano de revisão](product-design-review.md).

### 6. Analytics e feature flags · prioridade média

Validar eventos e parâmetros em etapas de fluxos, detectando ausências, duplicações e propriedades incorretas ou proibidas. Exercitar combinações relevantes de flags. Começar com um fluxo crítico e um coletor de teste, usando adaptadores opcionais.

### 7. Governança e adoção do DS · prioridade média

Identificar possíveis componentes equivalentes fora do DS e usos de cores, espaçamentos e estilos fora dos tokens. Acompanhar adoção por módulo e evolução entre RCs. Sinalizar candidatos para revisão quando a equivalência for incerta.

## Decisões de escopo

- **Engavetados** — validação de performance, comparação de animações e paridade com Figma.
- **Fora do escopo** — gestão do ciclo de vida das depreciações, migração automática de versões ou componentes pelo Morphix, gerenciador próprio de issues e dependência obrigatória de uma LLM específica.
