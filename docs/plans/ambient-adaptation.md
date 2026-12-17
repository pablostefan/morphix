# Adaptação do Morphix a ambientes corporativos restritos

**Estado:** em implementação incremental. F0 já valida o perfil restrito. F1 tem uma primeira fatia executável
para agentes Azure restritos, e F2 protege a consulta do índice do bucket
contra falhas silenciosas.

**Objetivo:** fazer o Morphix produzir evidências confiáveis dentro do ambiente Azure restrito, publicar apenas o necessário em uma origem que os consumidores autorizados consigam ler, e manter revisão, notificações e releases rastreáveis sem expor segredos. GitHub Pages fica restrito ao uso experimental e não é o destino-alvo.

## 1. Contexto e evidências

As capturas e o diagnóstico compartilhados para um ambiente corporativo restrito mostram um agente Linux sem saída para a internet e sem GPU, uma rede privada, publicação de aproximadamente 16 mil arquivos/195 MB por execução, imagens que não carregam em comentários do GitHub quando ficam em origem privada, timeout de webhook do Teams e um fluxo experimental separado para Graph. Também foram observados checkout sem credencial persistida, segredo ausente chegando literalmente como `$(VAR)`, dependências resolvidas apenas no monorepo e ruído de `dart format` fora do escopo. Esses são achados do ambiente analisado, não comportamento presumido de toda instalação.

O repositório já possui contratos que devem ser preservados:

- `schemaVersion: 1` e campos aditivos em `docs/contracts.md`.
- Separação de `gh-pages`, `bucket` e `artifact` em `docs/ci.md`.
- Retenção privada de evidências e limpeza por ciclo de vida em `docs/azure-review.md`.
- Revisão por convite, ciclo de solicitações e nome declarativo em `docs/review.md`.
- `ImpactStore`, cortes de RC e notificações planejadas em `docs/plans/impact-center.md`.
- Proibição de build de código de fork com segredos e leitura sem checkout em `docs/plans/ai-pr-context.md`.

## 2. Decisões de arquitetura

1. **Perfil de ambiente, sem bifurcar o produto.** Adicionar uma configuração explícita para CI restrita, com defaults atuais preservados localmente. O perfil controla recursos offline, captura sem GPU, publicação e notificações.
2. **Pipeline em etapas independentes.** Gerar e comparar evidências, publicar artefatos, atualizar comentário/status e notificar Teams são etapas distintas. Falha de publicação ou notificação não transforma um diff válido em “sem alteração” e não bloqueia o gate técnico, mas fica registrada como aviso com código.
3. **Origem controlada dentro do Azure para o ambiente-alvo.** O preview operacional deve usar Storage/hosting acessível ao Azure DevOps, ao Studio e aos consumidores autorizados. GitHub raw/Pages pode continuar como caminho experimental, mas não é requisito da implantação principal. Dados de revisão e imagens originais continuam privados na Function App/Blob Storage, conforme `docs/review.md`.
4. **URLs e dados versionados por SHA.** O caminho de cada preview e imagem inclui branch/PR e SHA. A publicação reutiliza Base e runtime CanvasKit por SHA e envia somente arquivos usados ou alterados.
5. **Teams desacoplado e idempotente.** O envio usa Graph com `hostedContents` quando houver imagem e fallback textual quando não houver. A fila/outbox guarda somente referência à variável secreta, payload sanitizado e chave de deduplicação. Webhook legado não é usado em paralelo.
6. **Link de revisão aberto, com identificação declarativa.** O link pode solicitar alteração sem convite individual. Nome é obrigatório para atribuição no comentário, sem ser tratado como autenticação. O risco de um patch token compartilhado deve ficar explícito e ser mitigado por escopo PR, validade, revogação e rate limit.

## 2.1 Ciclo de vida e custo de armazenamento

Builds, previews e imagens precisam ter ciclos diferentes. O repositório deve guardar somente contratos leves e históricos que precisem ser versionados. O Blob Storage deve guardar os artefatos grandes e temporários, sempre sob prefixos por projeto, PR, ciclo e SHA.

| Recurso | Enquanto ativo | Ao fechar ou fazer merge | Limpeza de segurança |
| --- | --- | --- | --- |
| Preview de PR | Disponível para revisão | Remoção acionada pelo evento da PR | Varredura diária de prefixos sem PR aberta |
| Imagem de solicitação | Preservada enquanto houver solicitação pendente | Removida junto com o ciclo da PR, após confirmar o estado no GitHub | Regra nativa de ciclo de vida e segunda tentativa diária |
| Relatório leve e comentário | Mantidos para histórico | Preservados pelo período definido de auditoria | Retenção explícita, sem apagar comentários do GitHub |
| Corte de release candidate | Mantido pelo prazo acordado | Não depende do ciclo da PR | Expiração por data ou remoção manual autorizada |

O cleanup deve ser idempotente, verificar a PR antes de apagar e registrar contagem de objetos e bytes removidos. Falha de consulta não pode apagar por suposição. Imagens idênticas podem ser deduplicadas por SHA-256 dentro do ciclo, sem compartilhar dados entre projetos ou PRs sem uma regra de autorização explícita.

O plano propõe começar com os valores já documentados para evidências privadas, 30 dias sem atividade e limpeza de PRs encerradas. A retenção de relatórios leves e cortes de release candidate continua sendo uma decisão de F0, porque depende de auditoria e custo.

## 3. Fases de execução

### F0 — Contrato e decisão de implantação

**Implementado parcialmente.** O [perfil restrito](../azure-pipelines-github.md#morphixyaml)
valida destino, conta, contêiner e URL dos previews, ativa recursos web locais
na compilação de Base e Head e trata segredos ausentes ou não expandidos no
`doctor`. Faltam a verificação de conectividade no agente, os limites de
publicação e as decisões finais de retenção e provedor Teams.

**Entrega:** registrar no `morphix.yaml` e no `doctor` o perfil `restricted_environment`, os destinos permitidos, política de retenção, provedor Teams e limites de publicação.

**Tarefas**

- Inventariar agente final, proxy, DNS, acesso a GitHub, Storage, Graph e origem de previews.
- Definir se o agente será hospedado ou self-hosted, se haverá proxy de saída e qual identidade publica no Storage.
- Definir a origem que GitHub e Teams conseguem alcançar e a origem privada das evidências de revisão.
- Escolher a estratégia de distribuição do SDK (`feed` ou repositório separado) e as versões RC reproduzíveis.

**Aceite**

- Um documento de decisão contém fluxos de rede, proprietários, permissões, retenção e rollback.
- `doctor` falha claramente para destino inacessível, variável secreta ausente ou valor literal `$(...)`, sem imprimir valores.

### F1 — Build offline e captura determinística

**Implementado nesta fatia:** o template Azure aceita `noWebResourcesCdn`,
usa `--no-web-resources-cdn` no build quando ativado e executa a captura com
flags sem GPU. Os tempos de prontidão inicial e de captura podem ser definidos
por `captureStartupTimeoutMs` e `captureReadyTimeoutMs` (o padrão do template é
120 s). O runner mantém os defaults locais, registra `renderError`, `notReady`
e `empty` em `captureIssues` e agora grava `captureFailures` e
`captureWarnings` no resumo, impedindo que falhas de captura passem como uma
execução limpa.

**Entrega:** o job de CI restrita gera o mesmo relatório em agente sem internet e sem GPU.

**Tarefas**

- Usar `flutter build web --no-web-resources-cdn` no perfil restrito e cachear o runtime CanvasKit por revisão do engine, aproveitando a estratégia de `docs/ci.md`.
- Executar Chromium com `--disable-gpu`, trazer Base/Head para primeiro plano antes da captura, aguardar prontidão real e usar timeout de até 120 s configurável pelo perfil.
- Registrar console, renderer, duração, viewport, DPR e motivo de qualquer captura vazia.
- Manter a regra já existente de não classificar canvas vazio como “unchanged”; retornar erro de captura ou resultado inconclusivo.
- Cobrir páginas, fluxos e componentes com fixture sem internet e sem GPU.

**Aceite**

- Fixture offline/GPU-less passa duas vezes com hashes equivalentes para Base e Head.
- Captura vazia, timeout e falha de renderer produzem erro diagnosticável e não passam silenciosamente no gate.
- Execução local continua usando os defaults atuais.

### F2 — Publicação seletiva e resiliente

**Implementado nesta fatia:** consultas de listagem dos provedores S3/R2,
GCS e Azure agora falham explicitamente com `MX-303` quando a CLI não existe
ou rejeita a consulta. Isso impede que uma resposta ausente seja tratada como
lista vazia e que o índice publicado esconda previews existentes. A cobertura
unitária valida sucesso e falha da captura de processo. A leitura de tokens da
GitHub, GitLab e execução local também ignora placeholders literais `$(VAR)`.
As remoções locais registram previews, arquivos e bytes; os destinos remotos
registram o número de previews e deixam explícito quando os bytes não são
medidos pelo provedor.

**Azure Blob — envio incremental e limpeza.** O catálogo compara tamanho
e Content-MD5 por caminho na branch e registra bytes enviados e reaproveitados.
A limpeza confere marcadores e identidade do manifesto. O fechamento verifica
também o SHA. [Operação e limites](../azure-pipelines-github.md#publicação-incremental-e-limpeza-no-azure-blob).
O Azure compartilha o CanvasKit por hash de conteúdo e valida a Base baixada.
A simulação inventaria runtimes sem referência observada, sem removê-los.
A publicação pode limpar duplicatas verificadas de CanvasKit das PRs ativas.
A validação usa uma CLI simulada. Faltam medições reais, coleta de runtimes
sem referências, remoção de outros arquivos obsoletos em prévias
ativas e automação de limpeza no ambiente de destino.

**Entrega:** publicar previews pequenos, reproduzíveis e acessíveis ao consumidor correto dentro do Azure. GitHub Pages permanece apenas como destino legado de teste.

**Tarefas**

- Separar `generate`, `publish`, `comment/status` e `prune` na CLI e nos templates Azure.
- Publicar apenas manifest, relatório, imagens referenciadas e assets usados. Reutilizar Base por SHA e CanvasKit por revisão.
- Fazer upload autenticado com identidade/RBAC, sem chave ou SAS em logs. Usar `persistCredentials: true` somente no checkout que precisa escrever.
- Tratar segredo ausente ou literal `$(VAR)` como configuração inválida antes do upload.
- Manter relatório e diagnóstico mesmo quando o destino de imagens falhar.
- Podar previews de PR fechadas e limpar resíduos do experimento, sem tocar contêineres internos do Functions.
- Aplicar política de ciclo de vida aos prefixos de previews e evidências, separada dos contêineres internos do runtime.

**Aceite**

- A execução de referência fica abaixo do limite definido para o site e reduz substancialmente os ~195 MB observados.
- Repetição do mesmo SHA é idempotente e não duplica assets.
- Merge, fechamento e expiração removem builds e imagens do ciclo correto, preservando somente os metadados leves definidos para auditoria.
- Uma execução de limpeza repetida não falha nem apaga dados de outro projeto, PR ou ciclo.
- Preview é aberto no Azure, no Teams e pelos consumidores autorizados, com teste de imagem, `report.json` e link do Studio. GitHub Pages não participa do critério de aceite operacional.

### F3 — Revisão e solicitação de alteração

**Entrega:** o mesmo link da PR permite comentar e solicitar alteração, com fluxo completo de marcação.

**Tarefas**

- Expor sempre a ação de solicitar alteração no Studio de revisão, sem exigir convite individual.
- Preservar seleção por ponto/área, componente, cenário, tema, lado, commit e imagem original.
- Tornar nome obrigatório no primeiro envio e armazená-lo como atribuição declarativa no comentário.
- Limitar o token à PR e ao ciclo de revisão, com expiração, revogação, rate limit e rejeição após fechamento/merge.
- Manter o resumo único na PR e os estados Pendente, Para validar e Resolvida.
- Reusar a retenção privada de evidências, sem colocar imagens privadas no site público.

**Aceite**

- Usuário anônimo abre o link, seleciona componente/área, informa nome e envia solicitação.
- Solicitação aparece no resumo da PR com contexto suficiente para reproduzir e validar.
- Link deixa de escrever quando a PR fecha, faz merge ou o token é revogado.
- Testes cobrem token compartilhado, concorrência, replay, rate limit e ausência de imagem original.

### F4 — Notificações Teams

**Entrega:** card pequeno, idempotente e verificável no canal configurado.

**Tarefas**

- Cadastrar e testar o fluxo Graph novo com `graphMessage` e `hostedContents`.
- Enviar no máximo as imagens e itens definidos pelo limite do card. Para payload grande, enviar resumo e link.
- Implementar outbox com retry, deduplicação por PR/SHA/evento e fallback textual.
- Redigir URL, token e payload sensível em logs. Remover o webhook do fluxo legado após confirmar o novo canal.
- Manter notificações fora do gate da PR e emitir aviso rastreável em timeout.

**Aceite**

- Card com imagem chega ao canal real, com link funcional dentro e fora da rede privada.
- Card acima do limite é reduzido automaticamente e ainda contém resumo e link.
- Retry não duplica mensagem e timeout não perde o relatório da PR.

### F5 — Impact Center, RCs e operação

**Entrega:** histórico de PR/RC separado do preview pesado e operação observável.

**Tarefas**

- Usar `_morphix/impact/` para JSONs leves de inventário, PRs e cortes, mantendo `schemaVersion: 1`.
- Implementar `scope: affected`, com fallback `all` para mudanças globais, arquivos sem grafo e casos sem confiança.
- Definir retenção de PRs, cortes de RC e limpeza de artefatos de teste.
- Publicar métricas sem segredos: duração por etapa, bytes/arquivos, falhas de captura/publicação/Teams e idade dos previews.
- Criar alertas para crescimento do site, falhas repetidas e expiração do ambiente Azure.

**Aceite**

- Uma RC é reproduzível a partir de refs e SHA, com relatório consultável pelo Studio e MCP.
- PR fechada remove o preview pesado, mas preserva o relatório leve pelo período acordado.
- O plano de rollback restaura uma publicação anterior sem apagar histórico válido.

## 4. Matriz mínima de testes

| Eixo | Casos obrigatórios | Evidência |
| --- | --- | --- |
| Rede | Sem internet, proxy, Private Link, DNS indisponível | diagnóstico sem segredo |
| Renderização | GPU ausente, canvas vazio, timeout, página/fluxo | relatório não “unchanged” por engano |
| Publicação | mesmo SHA, SHA novo, falha parcial, PR fechada | contagem de bytes/arquivos e prune |
| Azure | Storage/hosting privado, identidade, URL inacessível | imagem e link verificados |
| GitHub | caminho experimental, comentário, fork | comportamento legado documentado |
| Review | nome, seleção, replay, expiração, fechamento da PR | estados e comentários |
| Teams | card pequeno, card grande, imagem, timeout, retry | mensagem única ou fallback |
| Segurança | segredo literal, log, RBAC, token compartilhado | auditoria negativa |
| Compatibilidade | GitHub Actions, Azure hosted/self-hosted, local | suites existentes verdes |

## 5. Ordem, dependências e rollback

F0 bloqueia F1–F5. F1 deve passar antes de otimizar publicação. F2 deve estar estável antes de validar Azure/Teams. F3 pode avançar em paralelo a F2 usando a origem Azure definida. F4 depende do payload final da F2 e da decisão do canal. F5 consolida retenção e operação depois dos números reais.

Cada fase deve ter uma PR pequena, fixture reproduzível e revisão independente. O rollback de uma fase desliga apenas o perfil/feature flag correspondente e mantém o caminho atual. Nunca remover previews ou evidências antes de confirmar a nova origem, a retenção e a possibilidade de reconstrução por SHA.

## 6. Decisões ainda abertas

- Agente final: hospedado, self-hosted ou pool híbrido.
- Origem pública definitiva para PNGs e política de acesso ao repositório.
- Graph puro, Workflow Webhook ou ambos durante migração.
- Limite de itens/imagens por card e retenção de 30/37 dias.
- Retenção final de previews, imagens, relatórios leves e cortes de release candidate.
- Definição de quais metadados precisam permanecer no repositório e quais ficam apenas no Blob Storage.
- Feed/repositório separado e versão RC do SDK.
- Data de expiração do Azure Free Trial, registrada no relatório como risco operacional.

As decisões abertas devem ser resolvidas em F0. Não implementar uma opção paralela para cada alternativa.

## Referências

### Internas

- [`docs/ci.md`](../ci.md)
- [`docs/azure-pipelines-github.md`](../azure-pipelines-github.md)
- [`docs/azure-review.md`](../azure-review.md)
- [`docs/review.md`](../review.md)
- [`docs/contracts.md`](../contracts.md)
- [`docs/plans/shared-foundation.md`](shared-foundation.md)
- [`docs/plans/impact-center.md`](impact-center.md)
- [`docs/plans/azure-review-validation.md`](azure-review-validation.md)
- [`.github/workflows/ds-preview.yml`](../../.github/workflows/ds-preview.yml)
- [`.github/workflows/screen-flow-probe.yml`](../../.github/workflows/screen-flow-probe.yml)

### Oficiais a conferir durante F0

- Flutter Web build e inicialização: <https://docs.flutter.dev/platform-integration/web/initialization>
- Azure Pipelines checkout: <https://learn.microsoft.com/azure/devops/pipelines/repos/pipeline-options-for-git>
- Azure Artifacts: <https://learn.microsoft.com/azure/devops/artifacts/start-using-azure-artifacts>
- GitHub conteúdo e URLs raw: <https://docs.github.com/rest/repos/contents> e <https://docs.github.com/repositories/working-with-files/using-files/getting-permanent-links-to-files>
- Microsoft Graph Teams mensagens e conteúdo hospedado: <https://learn.microsoft.com/graph/api/chatmessage-post> e <https://learn.microsoft.com/graph/api/chatmessagehostedcontent-get>
- Adaptive Cards: <https://learn.microsoft.com/microsoftteams/platform/task-modules-and-cards/cards/cards-format>
- Chromium headless mode and flags: <https://developer.chrome.com/docs/chromium/headless>

Os limites efetivos de payload, autenticação e acesso de cada tenant devem ser medidos no ambiente corporativo escolhido. A documentação oficial não substitui o teste no canal, no crawler do GitHub e no agente real.
