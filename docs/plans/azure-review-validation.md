# Validação da revisão na Azure — retenção temporária de evidências

Registro da entrega de 15/12/2026 (horário de Brasília, UTC−3), preparado para a auditoria independente do Codex. Nenhum valor secreto aparece neste documento. Convites, tokens e chaves usados na validação ficaram só em memória ou em arquivos `0600` temporários fora do repositório.

Legenda de estado: **Impl.** implementada · **Local** testada localmente · **Pub.** publicada · **Real** validada no ambiente real · **Pend.** pendente.

## 1. Resumo executivo

- As alterações locais do Codex em `codex/azure-review` foram preservadas (backup em `~/.codex/worktrees/azure-review/backup-20261214222917/`), auditadas, complementadas e publicadas na PR [#46](https://github.com/pablostefan/morphix/pull/46).
- A Function App `morphix-review-pablostefan` passou a guardar, em contêiner privado, só as capturas de pedidos de ajuste. A limpeza acontece no fechamento ou merge, após 30 dias de inatividade e diariamente pelo timer. Os ciclos de reabertura ficam isolados.
- O Storage passou a exigir TLS 1.2. Uma regra de ciclo de vida restrita ao prefixo das evidências serve de proteção extra.
- O playground recebeu o secret `MORPHIX_CLEANUP_SECRET`, a variável `MORPHIX_REVIEW_ORIGIN` e o workflow de limpeza na PR [#12](https://github.com/pablostefan/morphix-ds-playground/pull/12). **O merge da #12 na `main` aguarda autorização.** Até lá, o disparo automático no fechamento não está ativo.
- Todo o ciclo foi validado de ponta a ponta na PR descartável [#13](https://github.com/pablostefan/morphix-ds-playground/pull/13): pedido com imagem, ponto e região, deduplicação, papéis, MCP, novo commit, fechamento, limpeza, reabertura, limpeza atrasada e timer.
- A assinatura é Free Trial com limite de gastos ativo e US$ 200 de crédito até 06/01/2027. O orçamento `morphix-free-credits` alerta em 50%, 80% e 90% do crédito.

## Correções após a auditoria (15/12/2026)

- **MCP recuperava pedidos de ciclos anteriores.** Corrigido no commit `aa663fb`. A regra agora é a mesma do serviço: só valem os comentários criados depois da última reabertura. Validado na PR #13.
- **A PR #1 usava o Studio da `main`.** Agora usa a branch da #46 e o SDK no head dela. Os builds publicados no Pages e na Azure são iguais.

## 2. Estado anterior e posterior

| Item | Antes | Depois |
| --- | --- | --- |
| Código de evidências na Azure | Local, sem commit | Commits `eb93cc1` e `9b29afb` na PR #46 e publicado na Function App |
| Falha de configuração da retenção | Derrubava a inicialização de todas as funções | Desativa só a retenção e registra `review_evidence_disabled` |
| Funções publicadas | `review` | `review`, `cleanupReviewEvidence` (timer 03h15 UTC) |
| Contêiner de evidências | Inexistente | `morphix-review-evidence`, acesso privado |
| Variáveis da Function App | 9 | 12 (`MORPHIX_EVIDENCE_CONTAINER`, `MORPHIX_EVIDENCE_IDLE_DAYS`, `MORPHIX_CLEANUP_SECRET`) |
| Política de ciclo de vida | Nenhuma | Só `expire-review-evidence` |
| TLS mínimo do Storage | `TLS1_0` | `TLS1_2` |
| Secrets e variables no playground | `MORPHIX_DEPLOY_KEY` | + `MORPHIX_CLEANUP_SECRET`, `MORPHIX_REVIEW_ORIGIN` |
| Workflow de limpeza no playground | Inexistente | PR #12 verde, aguardando merge |
| PR de teste #1 | Atrás da `main`, Morphix `31716f6`, Studio da `main` | Atualizada com a `main`, SDK em `aa663fb` e `--studio-ref claude/project-thread-8jeqkp` (branch da #46) |
| MCP após reabertura | Devolvia pedidos de ciclos anteriores | Ignora comentários anteriores à última reabertura, como o serviço |
| Orçamento | Nenhum | `morphix-free-credits`, R$ 1.174 (crédito de US$ 200), alertas 50/80/90% |

## 3. Arquivos modificados

Morphix (PR #46):

| Arquivo | Mudança |
| --- | --- |
| `tools/review-worker/azure-evidence.mjs` | Novo. Adaptador Blob: `put` condicional, `get`, `cleanup(pr)` e `sweep()` |
| `tools/review-worker/functions.mjs` | Registra o timer e injeta o adaptador. Configuração inválida desativa só a retenção |
| `tools/review-worker/azure.mjs` | `createHandler` recebe o adaptador |
| `tools/review-worker/worker.mjs` | `pullState` exportado, `updatedAt`, chave por ciclo, endpoint `POST /api/evidence/cleanup`, logs sem mensagens de erro |
| `tools/review-worker/worker.test.mjs` | Três testes de limpeza, ciclo e varredura |
| `packages/morphix_mcp/lib/src/sources.dart` | `reviewEvents` lê o último evento `reopened` e descarta comentários anteriores. Histórico acima de 30 páginas falha fechado |
| `packages/morphix_mcp/test/sources_test.dart` | Testes de reabertura e de histórico longo |
| `tools/review-worker/package.json`, `package-lock.json` | `@azure/storage-blob` |
| `templates/github-review-cleanup.yml` | Novo workflow de limpeza, com `timeout-minutes: 5` |
| `docs/azure-review.md` | Inventário, variáveis, retenção e estado publicado |
| `docs/review.md`, `docs/plans/phase-5-handoff.md`, `tools/review-invite/README.md`, `tools/review-worker/README.md` | Referências à retenção na Azure |
| `docs/plans/azure-review-validation.md` | Este documento |

Playground: `.github/workflows/morphix-review-cleanup.yml` (PR #12); `pubspec.yaml`, `morphix.yaml` e `.github/workflows/morphix.yml` (PR #1, commits `b53be0d` e `7b06446`). A PR #13 é descartável e está fechada sem merge.

## 4. Decisões técnicas

| Decisão | Justificativa |
| --- | --- |
| Pasta por ciclo, `evidence/<owner>/<repo>/<pr>/<base64url(ciclo)>/<sha256>.png` | O ciclo é o ID do último evento de reabertura no GitHub. Isola reaberturas e permite que a limpeza preserve só o ciclo ativo |
| Lista os blobs antes de consultar o GitHub | Um blob criado depois da consulta não entra no lote. Uma limpeza atrasada nunca apaga um ciclo novo |
| `deleteIfExists` com `If-Match` (ETag) e upload com `If-None-Match: *` | Exclusão e escrita concorrentes não se sobrescrevem. 404 e 412 são ignorados |
| Segredo próprio para a limpeza, recusado se igual aos de convite ou assinatura | Separa privilégios. Vazamento de um não habilita o outro |
| O endpoint consulta o estado da PR no GitHub | O workflow só pede a limpeza. A decisão de apagar não depende do evento |
| Exclusão por inatividade exige PR e blob com ≥ 30 dias | Evita apagar a captura de uma PR que voltou a ter atividade |
| Renovação de metadados de capturas antigas de PRs ativas | Mantém a regra nativa de 37 dias atrás do timer |
| Regra nativa de ciclo de vida com 7 dias de margem | Proteção caso o timer pare. Risco descrito na seção 14 |
| Falha de configuração desativa só a retenção | O armazenamento é opcional. Comentários e Studio continuam |
| Logs sem `error.message` | O parser da connection string poderia repetir a entrada |
| Implantação por `az functionapp deployment source config-zip` com dependências de produção já instaladas | Core Tools não estava instalado. O pacote é JS puro, sem build nativo |
| Alertas para o papel Owner, sem e-mail digitado | Notifica só o titular da assinatura |
| Orçamento anual de 01/12/2026 a 31/01/2027 | Acumula o consumo do período do crédito, em vez de zerar em janeiro |

## 5. Recursos Azure

Assinatura `Azure subscription 1` (Free Trial, limite de gastos ativo), grupo `rg-morphix-test`, região `eastus`.

| Recurso | Uso |
| --- | --- |
| Plano `ASP-rgmorphixtest-2f1a` | Flex Consumption FC1 |
| Function App `morphix-review-pablostefan` | Studio de revisão, API e timer de limpeza |
| Storage `stmorphixpablo01` | Runtime, pacotes de implantação, `$web` do Azure Pipelines e `morphix-review-evidence` |
| Orçamento `morphix-free-credits` | Escopo da assinatura |

Nenhum recurso novo pago foi criado. Application Insights, bancos, Redis e planos dedicados continuam ausentes.

## 6. Configurações aplicadas

| Onde | Configuração | Verificação |
| --- | --- | --- |
| Storage | Contêiner `morphix-review-evidence`, `publicAccess: off` | GET anônimo no blob e na listagem retorna 409 |
| Storage | `minimumTlsVersion: TLS1_2` | `curl --tls-max 1.1` → 400; Studio e site estático → 200 |
| Storage | Política `expire-review-evidence`: `blockBlob`, prefixo `morphix-review-evidence/evidence/pablostefan/morphix-ds-playground/`, exclusão após 37 dias sem modificação | `az storage account management-policy show` |
| Function App | 3 variáveis novas (seção 7) | `az functionapp config appsettings list --query '[].name'` |
| Function App | Pacote publicado com `review` e `cleanupReviewEvidence` | `az functionapp function list` |
| Assinatura | Orçamento R$ 1.174, alertas reais 50/80/90%, papel Owner, `pt-br` | `az rest` em `Microsoft.Consumption/budgets/morphix-free-credits` |

Sem mudança: HTTPS obrigatório, TLS 1.2 na aplicação e no SCM, FTPS Only, autenticação básica de FTP e SCM desligada, depuração remota desligada, CORS vazio, sem identidade gerenciada.

## 7. Variáveis de ambiente

| Variável | Valor público | Observação |
| --- | --- | --- |
| `MORPHIX_EVIDENCE_CONTAINER` | `morphix-review-evidence` | Ativa a retenção e o timer |
| `MORPHIX_EVIDENCE_IDLE_DAYS` | `30` | Entre 1 e 365 |
| `MORPHIX_CLEANUP_SECRET` | secreto | 64 caracteres hexadecimais gerados com `openssl rand -hex 32`, passados direto para `az` e `gh secret set` pela entrada padrão |

As 9 variáveis anteriores não foram alteradas. Nenhuma credencial funcional foi substituída.

## 8. GitHub

| Repositório | Configuração |
| --- | --- |
| `morphix-ds-playground` | Secret `MORPHIX_CLEANUP_SECRET` e variable `MORPHIX_REVIEW_ORIGIN=https://morphix-review-pablostefan.azurewebsites.net` |
| `morphix-ds-playground` | Workflow `Morphix Review Cleanup` na PR #12: `pull_request_target: closed` e `workflow_dispatch` só na branch padrão, `permissions: {}`, sem checkout |
| `morphix-ds-playground` | PR #1 atualizada com a `main` (conflito em `morphix.yaml` resolvido com a versão da `main`, que inclui `fuzz` e `cuts`) e com o Morphix da #46 |
| `morphix` | PR #46 com os commits `eb93cc1` e `9b29afb` mais a documentação |

O bot de revisão existente continua igual: a Function App comenta com o token pessoal de `pablostefan`, a única conta notificada nos testes. Não há workflow de convite no playground. Os convites dos testes foram emitidos pela API com o segredo de emissão lido das configurações da aplicação.

## 9. Retenção e exclusão

| Evento | Comportamento | Estado |
| --- | --- | --- |
| Pedido de ajuste com captura | Copia só o PNG indicado da prévia verificada, até 3 MB | Impl. · Local · Pub. · Real |
| Comentário, resposta, correção, aprovação | Não copia imagem (`evidence: skipped`) | Impl. · Local · Pub. · Real |
| Mesma imagem no mesmo ciclo | Um blob | Impl. · Local · Pub. · Real |
| Novo commit | Imagem preservada e servida ao convite | Impl. · Local · Pub. · Real |
| Fechamento | Convite e imagem respondem 410. A limpeza apaga os blobs | Impl. · Local · Pub. · Real (limpeza chamada manualmente, ver seção 15) |
| Merge | Mesmo caminho do fechamento (`state != OPEN`) | Impl. · Local · Pub. · **Pend.** no ambiente real |
| Reabertura | Convites antigos continuam 410. Novo ciclo sem conversas antigas | Impl. · Local · Pub. · Real |
| Limpeza atrasada após reabertura | Preserva o ciclo novo | Impl. · Local · Pub. · Real |
| 30 dias de inatividade | Timer apaga quando PR e blob têm ≥ 30 dias | Impl. · Local · Pub. · **Pend.** no ambiente real (exige 30 dias) |
| Timer diário | Executa a varredura e retenta PRs encerradas | Impl. · Local · Pub. · Real (execução manual pelo endpoint administrativo) |
| Regra nativa de 37 dias | Proteção adicional | Pub. · **Pend.** no ambiente real (exige 37 dias) |
| Comentários e histórico no GitHub | Nunca apagados | Impl. · Real |
| Falha de armazenamento | Comentário publicado com `evidence: failed` | Impl. · Local (teste com caminho inválido) |

## 10. Testes executados

| Teste | Comando | Resultado |
| --- | --- | --- |
| Worker e adaptador Azure | `cd tools/review-worker && npm test` | 23/23 passaram |
| Build do Studio para a Function App | `npm run build:studio` | OK |
| Análise do playground (PR #1 atualizada) | `flutter analyze --no-fatal-infos` | 10 infos, sem erros |
| CI da PR #46 | `checks`, `flutter-minimum`, `morphix`, Azure Pipelines | Todos verdes ([run](https://github.com/pablostefan/morphix/actions/runs/49439546055)) |
| CI da PR #12 | `checks`, `morphix`, Azure Pipelines | Verdes ([run](https://github.com/pablostefan/morphix-ds-playground/actions/runs/49439502127)) |
| CI da PR #1 | `checks`, `morphix`, Azure Pipelines | Verdes ([run](https://github.com/pablostefan/morphix-ds-playground/actions/runs/49439621725)) |
| Testes do MCP | `very_good dart test` em `packages/morphix_mcp` | 217/217 passaram |
| CI da PR #1 com Studio da #46 | `checks`, `morphix` | Verdes ([run](https://github.com/pablostefan/morphix-ds-playground/actions/runs/49445480556)) |
| CI da PR #13 | dois commits | Verdes ([1](https://github.com/pablostefan/morphix-ds-playground/actions/runs/49440490266), [2](https://github.com/pablostefan/morphix-ds-playground/actions/runs/49442161235)) |

## 11. Evidências no ambiente publicado (15/12/2026, PR #13)

| Cenário | Resultado observado |
| --- | --- |
| `GET /index.html`, `/morphix-branches.json` | 200 |
| `GET /api/review` sem convite | 401 |
| `POST /api/evidence/cleanup` sem token, com token errado | 401, 401 |
| Limpeza com o segredo correto, outro repositório | `{"deleted":0}` 200, 400 |
| HTTP | 301 para HTTPS |
| Convites revisor e desenvolvimento | 201, 201 |
| Pedido com região (`ds_badge/dense/head.png`) | 201, `evidence: stored` |
| Pedido com ponto (`width = height = 0`) na mesma imagem | 201, `stored`, mesmo SHA-256 `0bd0c0d7…` → 1 blob |
| Pedido de acessibilidade no tema escuro | 201, `stored`, SHA-256 `bb1b9e3b…` → 2 blobs no total (17.818 e 18.006 bytes) |
| Pedido sem captura | 201, `skipped` |
| Desenvolvimento: resposta e correção | 201, 201 |
| Desenvolvimento: resolver e aprovar | 403, 403 |
| Revisor: resolver, reabrir pedido aberto, resolver e reabrir | 201, 422, 201, 201 |
| Aprovação do revisor | 201 |
| Blob e listagem anônimos | 409, 409 |
| `GET /api/evidence/<sha>` com convite, sem convite | 200 `image/png`, 401 |
| MCP `morphix_review_threads` (stdio, PR 13) | 4 conversas: 3 abertas, 1 resolvida, 1 reaberta, 1 de acessibilidade, região e `stale: true` após novo commit |
| Novo commit `135a961` publicado | Mesmo convite: GET 200 e as duas imagens originais 200 |
| Fechamento | GET e imagem 410. Limpeza `{"deleted":2}`, contêiner vazio, repetição `{"deleted":0}` |
| Reabertura | Convites antigos 410. Novo convite 201, sem conversas do ciclo anterior |
| Pedido no novo ciclo | `stored` em pasta de ciclo diferente |
| Limpeza atrasada com a PR aberta | `{"deleted":0}`, blob do ciclo novo preservado |
| Timer com a PR aberta | 202, 1 blob preservado |
| Timer após novo fechamento | 202, 0 blobs |
| MCP após a correção (PR 13, reaberta duas vezes) | `morphix_review_threads` e `morphix_review_requests` devolvem só `7720576249`, do ciclo atual. Antes, as 4 conversas do ciclo anterior apareciam |
| Studio do Pages × Azure | Os dois servem `assets/index-CpPHiq1G.js` e `assets/index-lOSkk_KZ.css`. O código de `studio/` é idêntico entre `9b29afb` e `aa663fb` |

Os comentários de validação começam com `[Validação automatizada]` e ficaram na PR #13.

## 12. Links

- Morphix: [PR #46](https://github.com/pablostefan/morphix/pull/46), commits `eb93cc1` (código), `9b29afb` e `f6093e3` (documentação), `aa663fb` (correção do MCP) e o commit desta atualização.
- Playground: [PR #12](https://github.com/pablostefan/morphix-ds-playground/pull/12) (workflow), [PR #1](https://github.com/pablostefan/morphix-ds-playground/pull/1) (atualizada), [PR #13](https://github.com/pablostefan/morphix-ds-playground/pull/13) (descartável, fechada).
- Ambiente: [Studio de revisão](https://morphix-review-pablostefan.azurewebsites.net/index.html).

## 13. Custos

Custo real do grupo entre 15/11 e 14/12/2026 (Cost Management, `ActualCost`): **R$ 0,0094** de Bandwidth e **R$ 0,00001** de Storage. Os dados de custo têm atraso de até 48 horas.

Crédito: US$ 200,00 (≈ R$ 1.174 na cotação de dezembro), nada consumido, válido até 06/01/2027 às 22h54 (Brasília). Free Trial com limite de gastos ativo. Ao fim do crédito ou do prazo, a assinatura é desativada e os serviços param, sem cobrança, a menos que alguém faça o upgrade para pagamento por consumo.

| Item | Premissa | Estimativa mensal |
| --- | --- | --- |
| Evidências | ~18 KB por PNG, até 1.000 pedidos por mês, Hot LRS ≈ US$ 0,02/GB | < US$ 0,01 |
| Operações de evidência | Escritas, leituras, listagens e renovações | < US$ 0,01 |
| Function App | Execuções e GB-s dentro da concessão gratuita mensal do Flex Consumption | US$ 0 |
| Timer | 1 execução por dia, 1 consulta GraphQL por PR com evidência | US$ 0 |
| Site estático `$web` | 96 MB e ~370 escritas por execução do Azure Pipelines | < US$ 0,10 |
| Saída de dados | Dentro da franquia gratuita mensal | US$ 0 |

Estimativa total: menos de US$ 1 por mês. Os preços unitários são de referência e podem variar.

## 14. Riscos e limitações

- **Disparo automático no fechamento ainda inativo.** O workflow está na PR #12, fora da `main`. Até o merge, a limpeza de PRs fechadas depende do timer diário, que já cobre esse caso.
- A regra nativa pode apagar a imagem de uma PR aberta se o timer ficar parado por mais de 7 dias além dos 30.
- PR apagada ou inacessível no GitHub faz a varredura falhar para ela todo dia. A regra nativa remove os blobs depois de 37 dias.
- Os limites de taxa são por processo. Reinícios e escala zeram os contadores.
- Sem Application Insights. Falhas do timer aparecem só nas métricas da função e no log de streaming.
- O site estático `$web` é público e independente desta retenção.
- `--studio-ref` aceita só tag ou branch (`git clone --branch`). A PR #1 acompanha a branch da #46. Um commit novo na #46 muda o Studio da PR #1 na próxima execução, enquanto o SDK continua no SHA fixado até ser atualizado.
- Ao fim do Free Trial, em 06/01/2027, tudo para. Continuar exige decisão sobre upgrade, que o Pablo já descartou por ora.
- `allowSharedKeyAccess` continua habilitado porque o runtime e a implantação usam connection strings.

## 15. Pendências

| Pendência | Responsável |
| --- | --- |
| Merge da PR #12 na `main` do playground para ativar o disparo no fechamento e a execução manual | Decisão humana |
| Validar o disparo automático do workflow em uma PR descartável após o merge da #12 | Feito em 15/12/2026: falhava por `pull_request_target`; corrigido e validado, ver [phase-5-final-validation.md](phase-5-final-validation.md) |
| Validar o cenário de merge real em uma PR descartável | Decisão humana (exige merge na `main`) |
| Decidir sobre o site estático `$web` (seção abaixo) | Decisão humana |
| Inatividade de 30 dias e regra de 37 dias no ambiente real | Observação ao longo do tempo |

### Site estático `$web`

- **Quem publica:** o Azure Pipelines do playground (`azure-pipelines-morphix.yml` com `morphix-azure.yaml`, `previews.target: bucket`, conta `stmorphixpablo01`, contêiner `$web`), usando o template `templates/azure-pipelines/morphix.yml` da branch `feat/azure-github-repo` do Morphix. Roda em todo push na `main` e em toda PR.
- **Conteúdo em 15/12/2026:** 370 arquivos, 96 MB, 234 PNGs: `main/` (49 arquivos), `codex-test-latest-morphix/` (289), `assets/` (30) e o índice.
- **Dependências:** a Function App não usa o site. `PREVIEW_ROOT` aponta para o GitHub Pages. O único consumidor é o check `Morphix Visual Review` do Azure Pipelines, cujo link abre o Studio no site estático. A documentação `docs/azure-pipelines-github.md` também o cita.
- **Duplicação:** sim. O workflow do GitHub Actions publica as mesmas prévias no GitHub Pages (`previews.target: gh-pages`).
- **Limpeza de prévias antigas:** o mesmo pipeline tem um agendamento diário às 03h00 UTC (`always: true`) que executa `morphix ci prune` e remove prévias de PRs fechadas. O conteúdo atual tem só a `main` e a branch da PR #1, que está aberta.
- **Opções:** (a) manter como teste do suporte a Azure Pipelines, custo inferior a US$ 0,10 por mês; (b) desativar o pipeline no Azure DevOps e o site estático e esvaziar `$web`. A opção (b) remove o check do Azure Pipelines nas PRs. Nada foi apagado ou desativado.

## 16. Rollback

1. Desativar a retenção sem perder o resto: remover `MORPHIX_EVIDENCE_CONTAINER`. O timer some e a API passa a responder `evidence: skipped`. Remover também as outras duas variáveis.
2. Código anterior: publicar o pacote do commit `b58deda` (build do Studio + `npm ci --omit=dev`) com `az functionapp deployment source config-zip`.
3. Política: `az storage account management-policy delete -g rg-morphix-test --account-name stmorphixpablo01` (só existe a regra das evidências).
4. Contêiner: esvaziar e excluir `morphix-review-evidence` só depois de conferir os pedidos abertos.
5. TLS: `az storage account update --min-tls-version TLS1_0` só se surgir um cliente legado, o que não é recomendado.
6. Playground: reverter a #12 e remover o secret `MORPHIX_CLEANUP_SECRET` e a variable `MORPHIX_REVIEW_ORIGIN`.
7. Orçamento: `az rest --method delete` em `Microsoft.Consumption/budgets/morphix-free-credits`.
8. Backup do trabalho original do Codex: `~/.codex/worktrees/azure-review/backup-20261214222917/` (patch + arquivos novos).

## 17. Checklist para auditoria (Codex)

- [ ] `git log b58deda..HEAD` na PR #46 contém só a retenção, a documentação e este registro.
- [ ] `npm test` em `tools/review-worker` passa.
- [ ] `azure-evidence.mjs`: lista antes de consultar o GitHub; exclusão com `If-Match`; ciclo ativo preservado com a PR aberta; inatividade exige PR e blob antigos.
- [ ] `worker.mjs`: o endpoint de limpeza usa segredo próprio, distinto dos outros dois, compara em tempo constante e só aceita `REPOSITORY`.
- [ ] Só `request` grava imagem. Limite de 3 MB, assinatura PNG e caminho validados.
- [ ] `functions.mjs`: configuração inválida não derruba `review`.
- [ ] Logs não incluem mensagens de erro, tokens ou URLs com convite.
- [ ] `templates/github-review-cleanup.yml`: `permissions: {}`, sem checkout, `workflow_dispatch` só na branch padrão, entradas validadas.
- [ ] Azure: contêiner privado, 12 variáveis (só nomes), 2 funções, política com uma regra e prefixo restrito, TLS 1.2.
- [ ] GitHub: secret e variable no playground. Workflow ainda fora da `main` até o merge da #12.
- [ ] Assinatura: Free Trial, `spendingLimit: On`, orçamento com alertas 50/80/90%.
- [ ] Nenhum arquivo de `$web` foi apagado e o site continua habilitado.
- [ ] MCP: `reviewEvents` ignora comentários anteriores ao último `reopened` e falha fechado com histórico longo demais.
- [ ] PR #1: SDK em `aa663fb` e `--studio-ref` na branch da #46. Pages e Azure com os mesmos assets do Studio.
- [ ] PR #1 aberta, sem merge. PR #46 sem merge.
