# Fase 5 · Validação final da revisão por Produto e Design

Registro da execução de 15/12/2026 (UTC; Brasília = UTC−3), escrito para uma auditoria independente. Nenhum segredo, token, convite ou link privado aparece aqui. Os convites usados nos testes ficaram em um arquivo `0600` temporário fora do repositório, e os segredos do serviço foram lidos das configurações da Function App só para a memória do processo.

**Legenda de estado:** **Impl.** implementado · **Local** testado localmente · **Real** validado no ambiente real (Azure, GitHub, Pages) · **Pend.** pendente de validação · **Bloq.** bloqueado por decisão ou autorização.

## 1. Resumo

- A limpeza automática **não funcionava** em nenhum fechamento de PR. Causa: o GitHub bloqueia `pull_request_target` por padrão em repositórios públicos, e o workflow terminava em `startup_failure`. Não era uma corrida da PR #12. Corrigido trocando o gatilho para `pull_request: closed` (commit `6e34e34`), sem alterar configurações do GitHub. Validado no ambiente real em duas PRs descartáveis e, depois do merge da #16 do playground, pela `main` (PR descartável #17).
- O fluxo de revisão (convites, pedidos de texto, ponto, região, acessibilidade, páginas e etapas de fluxo, conversas, ciclo, resumo, novo commit, expiração, fechamento, reabertura e limpeza) foi validado de ponta a ponta no ambiente real.
- O MCP da `main` foi exercitado pelo protocolo MCP real (stdio, `initialize`, `tools/list`, `tools/call`). Continua somente leitura.
- O check do Azure Pipelines nas PRs ficava “pendente” para sempre por causa do mapeamento do veredito informativo no fallback de Commit Status. Corrigido no commit `623ce8d`. A fila de builds é real e vem do limite de 1 job paralelo do plano gratuito.
- Azure: Free Trial com `spendingLimit: On`, consumo de R$ 0,0094 no orçamento, contêiner de evidências vazio ao final, timer executado hoje às 03h15 UTC. Nenhuma configuração ou recurso da Azure foi alterado.

## 2. Estado inicial encontrado

| Item | Estado |
| --- | --- |
| Morphix `main` | `8c1ce8b` (PR #46 integrada). Alteração local do Pablo em `AGENTS.md` preservada e fora dos commits |
| Function App `morphix-review-pablostefan` | Pacote publicado idêntico à `main` em `worker.mjs`, `azure.mjs`, `azure-evidence.mjs`, `functions.mjs` e `package.json` (comparado com o zip do contêiner de implantação). Studio publicado com os assets `index-CpPHiq1G.js` e `index-lOSkk_KZ.css`; `studio/` não mudou entre `aa663fb` e `8c1ce8b` |
| Funções | `review` e `cleanupReviewEvidence`, ativas |
| Contêiner `morphix-review-evidence` | Vazio, privado |
| Playground `main` | `eb76310` (PR #12), com o workflow `Morphix Review Cleanup` usando `pull_request_target`. Morphix fixado em `31716f6` |
| Execuções do workflow de limpeza | `startup_failure` no fechamento da #12 ([run](https://github.com/pablostefan/morphix-ds-playground/actions/runs/49448608392)); execução manual pela `main` com sucesso ([run](https://github.com/pablostefan/morphix-ds-playground/actions/runs/49448691558)) |
| PR #1 do playground | Aberta, head `135a2f9`, Morphix `8c1ce8b`, `--studio-ref main`. Check `Morphix Visual Review` do Azure Pipelines em `pending` |

## 3. Problemas identificados e causas

| # | Problema | Causa raiz | Situação |
| --- | --- | --- | --- |
| P1 | `Morphix Review Cleanup` termina em `startup_failure` em todo fechamento de PR, não só no da #12 | Anotação do run: “GitHub restricts `pull_request_target` on public repositories by default. To allow the event trigger, configure an Actions policy.” O playground é público. A execução manual funciona porque usa `workflow_dispatch` | Corrigido (`6e34e34`) e validado no ambiente real. Workflow na `main` do playground desde `5cb9436` (#16) e disparo validado pela `main` (seção 11) |
| P2 | O check `Morphix Visual Review` do Azure Pipelines fica `pending` para sempre nas PRs | O pipeline usa um PAT. Check Runs exigem GitHub App (403), então o Morphix cai para Commit Status. Lá o veredito informativo (`fail_on_changes: false`) era publicado como `pending`, que nenhuma execução posterior conclui. No GitHub Actions o mesmo veredito vira `neutral` | Corrigido (`623ce8d`) com teste de regressão. Morphix atualizado na `main` do playground e na PR #1 (seção 11) |
| P3 | Builds do Azure Pipelines esperam na fila | Plano gratuito com 1 job paralelo hospedado (`totalCount: 1`, 1.800 min/mês). Builds de PRs diferentes e o agendamento das 03h00 entram em fila única | Diagnóstico, sem ação (seção 8) |
| P4 | Na `main` do playground, páginas e fluxos aparecem em branco no diff (`contentAreaPixels: 0`) | **Hipótese inicial descartada:** a versão do Morphix não é a causa; a auditoria não achou diferenças no SDK nem no visual-diff entre `31716f6` e `8c1ce8b`. **Causa confirmada:** na `main`, `OrderHistoryPage` e `SignupFlow` usam `@Morphix` e são tratados como componentes; na PR #1 usam `@MorphixPage`. A/B isolado na PR descartável [#17](https://github.com/pablostefan/morphix-ds-playground/pull/17), com o mesmo Morphix `31716f6`, mudando só a página: `order_history_page` passou a renderizar (2.490.240 px de conteúdo, `changed`), e `signup_flow`, mantido com `@Morphix`, continuou em branco (0 px) | Corrigido e integrado na PR [#19](https://github.com/pablostefan/morphix-ds-playground/pull/19) do playground (`main` em `249f5e2`): `@MorphixPage` nas duas telas e `Flexible` na previsão de entrega de `order_history_page.dart`, que transbordava ao renderizar como página (achado reproduzido pelo Codex). Na prévia da #19 (`5907c4a`), `order_history_page` tem 2.446.272 px de conteúdo e `signup_flow` 2.804.193 px. Todos os checks verdes |
| P5 | Convite pedido para uma PR inexistente devolve 502 em vez de 404 | `pullState` trata erro `NOT_FOUND` do GraphQL como falha do GitHub | Registrado como limitação, sem correção (não afeta o fluxo válido) |

## 4. Correções realizadas

| Commit | Arquivos | Mudança | Prova |
| --- | --- | --- | --- |
| `623ce8d`, `118da8c` (formatação) | `packages/morphix/lib/src/ci/ci_feedback.dart`, `packages/morphix/test/morphix_ci_test.dart`, `docs/ci.md` | No fallback de Commit Status, `GateState.pending` passa a `success` com a descrição “(informativo)”. Bloqueio continua `failure` | Teste novo `PAT fallback never leaves an informational status pending`; 37/37 em `morphix_ci_test.dart`; `flutter analyze` sem problemas |
| `6e34e34` | `templates/github-review-cleanup.yml`, `docs/azure-review.md`, `tools/review-invite/README.md` | Gatilho `pull_request: closed`. O job roda só para PRs do próprio repositório (forks não recebem secrets e ficam com o timer diário). `workflow_dispatch` continua restrito à branch padrão. `permissions: {}` e sem checkout | Runs reais com sucesso nas PRs #14 e #15 (seção 6) |

Nenhuma mudança em `tools/review-worker`, `studio/` ou `packages/morphix_mcp`. `npm test` em `tools/review-worker`: 23/23.

## 5. Arquitetura final

```
Pessoa revisora (sem conta GitHub)
  └─ link com convite (#review=…, fica só no fragmento) → Studio na Function App
       └─ /api/review (Bearer = convite assinado) → GitHub (comentários com marcador morphix-review-v1)
            ├─ pedido com captura → copia o PNG da prévia (GitHub Pages) → Blob privado
            │     evidence/<owner>/<repo>/<pr>/<base64url(ciclo)>/<sha256>.png
            └─ resumo único na PR (morphix-review-summary-v1), sem credenciais
Fechamento ou merge da PR
  ├─ workflow `pull_request: closed` → POST /api/evidence/cleanup (segredo próprio)
  │     └─ serviço confere o estado no GitHub e apaga só os blobs daquela PR
  ├─ convites passam a responder 410
  └─ timer diário 03h15 UTC → varre PRs com evidência (rede de segurança, cobre forks)
Regra nativa do Storage: apaga o prefixo de evidências após 37 dias sem modificação
MCP (stdio, somente leitura) → lê os mesmos comentários pela API do GitHub
```

## 6. Validação da limpeza automática

PRs descartáveis: [#14](https://github.com/pablostefan/morphix-ds-playground/pull/14) (alvo; parte do estado da PR #1 e altera badge, página de pedidos, etapa do cadastro e confirmação do checkout) e [#15](https://github.com/pablostefan/morphix-ds-playground/pull/15) (controle, com uma evidência que não pode ser apagada pela #14). As duas foram fechadas sem merge.

| Passo | Resultado esperado | Resultado obtido | Estado |
| --- | --- | --- | --- |
| Pedidos com captura na #14 e na #15 | Blobs por PR e ciclo | 5 blobs na #14 (ciclo 1) e 1 na #15 | Real |
| Fechar a #14 com o workflow antigo da `main` | Limpeza automática | `startup_failure` ([run](https://github.com/pablostefan/morphix-ds-playground/actions/runs/49455216014)). Blobs continuaram. Convites e imagem responderam 410 | Real (falha reproduzida) |
| Reabrir a #14 | Convites antigos inválidos, ciclo novo vazio | `r14` e `d14`: 410. Convite novo: 0 eventos e 0 conversas. MCP: `total: 0` nas duas ferramentas | Real |
| Pedido no ciclo novo | Pasta de ciclo diferente | Blob em outro `cycle` (6 da #14 no total) | Real |
| Fechar a #14 com o workflow corrigido no head | Run automático por `pull_request` e exclusão dos blobs da #14 | [Run com sucesso](https://github.com/pablostefan/morphix-ds-playground/actions/runs/49456466618). Os 6 blobs da #14 (dois ciclos) foram apagados. O blob da #15 continuou. Convite e imagem: 410. O workflow da `main` ainda gerou um run `pull_request_target` com `startup_failure` ([run](https://github.com/pablostefan/morphix-ds-playground/actions/runs/49456466762)) | Real |
| Fechar a #15 com o workflow corrigido | Exclusão do blob da #15 | [Run com sucesso](https://github.com/pablostefan/morphix-ds-playground/actions/runs/49456671128). Contêiner vazio. Convite: 410 | Real |
| Segredo no log | Mascarado | `MORPHIX_CLEANUP_SECRET: ***`, nenhuma linha com `Bearer` | Real |
| Limpeza sem segredo ou com segredo errado | 401 | 401 | Real |
| Timer diário | Execução às 03h15 UTC | Status do timer no Storage do runtime: `Last 2026-12-15T03:15:00Z`, `Next 2026-12-16T03:15:00Z`. Blobs de PRs abertas preservados | Real |

O workflow corrigido roda a partir do head da PR porque `pull_request` usa a versão do arquivo na referência de merge. Por isso foi possível validar sem merge na `main`. Para o disparo automático em PRs normais, o arquivo precisa chegar à `main` do playground.

## 7. Validação do fluxo de revisão (PR #14)

Os pedidos foram enviados pela API do serviço, a mesma usada pelo Studio, e um pedido foi criado pela interface do Studio publicado em um Chrome sem sessão (perfil temporário, sem cookies do GitHub).

| Cenário | Resultado obtido | Estado |
| --- | --- | --- |
| Convites revisor (com aprovação), desenvolvimento e revisor de 60 s | 201, 201, 201. Desenvolvimento com aprovação: 400 | Real |
| Acesso sem conta GitHub | Studio abre pelo link, `GET /api/review` 200, painel de solicitações exibido | Real |
| GET sem convite; evidência sem convite | 401; 401 | Real |
| Pedido só com texto (página) | 201, `evidence: skipped` | Real |
| Pedido com marcador (`width = height = 0`) | 201, `stored` | Real |
| Pedido com região (página de pedidos) | 201, `stored` | Real |
| Pedido de acessibilidade, tema escuro (fluxo de cadastro) | 201, `stored`, `topic: a11y` | Real |
| Pedido em etapa de fluxo (`checkout_flow/confirma_o`) | 201, `stored` | Real |
| Pedido criado pela interface (marcador + texto) | `POST /api/review` 201, `stored` | Real |
| Desenvolvimento: pedido, aprovação, resolver | 403, 403, 403 | Real |
| Aprovação visual do revisor | 201, `summary: skipped`. Comentário diz “Não altera a aprovação técnica”. `reviewDecision` do GitHub vazio, 0 reviews | Real |
| Respostas de desenvolvimento e revisão | 201, 201, autor com papel e nome opcional | Real |
| Correção → resolver → reabrir | `awaiting` → `resolved` → `open`. Correção repetida: 422. Reabrir pedido aberto: 422. Alvo inexistente: 404 | Real |
| Resolver sem correção | 201, `resolved` | Real |
| Resumo na PR | Um único comentário, atualizado a cada mudança, com contadores, acessibilidade e componentes pendentes. Nenhum comentário contém `#review=` | Real |
| Contagem de revisados | Studio: “4 de 12 revisados (33%) · 4 com ajustes solicitados”. Pedido conta como revisado, não como aprovado. A aprovação aparece separada | Real |
| Visão de desenvolvimento | Sem “Solicitar alterações” e sem “Aprovar visualmente” | Real |
| Novo commit (`6f6e28c`) | Mesmo convite: 200. Estados mantidos, `stale: true`. Imagem original: 200. Correção marcada no commit novo: `awaiting`. Studio: “4 aguardando reavaliação” | Real |
| Evidência de outra PR com convite da #15 | 404 | Real |
| Expiração (convite de 60 s) | 401 após expirar | Real |
| Fechamento | Convites e evidência: 410 | Real |
| Reabertura | Convites antigos: 410. Ciclo novo sem conversas | Real |
| Revogação (`REVOKED_INVITES`) | Não exercitada: exige alterar configuração da Function App | Bloq. (coberta por teste local existente) |
| Merge real | Não exercitado: exige merge na `main` do playground | Bloq. (mesmo caminho do fechamento, `state != OPEN`) |

## 8. Validação do MCP

Servidor da árvore desta branch (código do MCP idêntico à `main` `8c1ce8b`), via `dart run bin/morphix_mcp.dart serve`, cliente MCP stdio próprio (`initialize` 2025-06-18, `tools/list`, `tools/call`).

| Verificação | Resultado |
| --- | --- |
| Ferramentas de revisão | `morphix_review_requests (pr)` e `morphix_review_threads (pr, status, component, a11y, reopened)`, ambas `readOnlyHint: true`. Nenhuma ferramenta com `readOnlyHint: false` entre as 14 |
| Solicitações atuais da #14 | `total 5, open 4, resolved 1, reopened 1, a11y 1` |
| Componente, variante e etapa | `component`, `story` (incluindo `checkout_flow/confirma_o`), `side`, `theme` |
| Coordenadas e regiões | `region` normalizada 0..1; ponto com `width = height = 0` |
| Acessibilidade | `a11y: true` e filtro `a11y` |
| Respostas e status | `messages[]` com tipo, texto, papel, nome, SHAs e data; `status` e `reopened` |
| Filtros | `status`, `a11y`, `reopened`, `component`: `matched` 1 em cada caso; status inválido e PR inválida devolvem erro claro; componente inexistente devolve lista vazia |
| Isolamento entre PRs | Consultas da #14 e #15 independentes |
| Reabertura | Após reabrir a #14, `total: 0`; depois do novo pedido, só `7722487252` |
| Histórico indisponível | PR inexistente: erro “PR #999999 não encontrada”, sem falha do servidor |

**Simulação com um agente.** Pergunta: “Quais ajustes Produto e Design pediram na PR 14?”. Com `morphix_review_threads(pr: "14", status: "open")` o agente recebe, por pedido, o componente, a variante, o tema, a região normalizada, o texto, a conversa e se é de acessibilidade. Isso basta para localizar o widget (`ds_badge` → `DsBadge`) e entender o pedido. Lacunas: (1) não há link público para a captura; a imagem guardada exige convite, e o agente precisa montar o caminho da prévia por conta própria; (2) a resposta não informa se a PR está fechada, então pedidos de uma PR encerrada aparecem como `open`; (3) o nome legível da variante se perde em ids como `confirma_o`. São melhorias aditivas para uma próxima etapa, não bloqueiam a fase 5.

## 9. Diagnóstico do Azure Pipelines

| Ponto | Constatação |
| --- | --- |
| Estado atual | Builds 24–37 concluídos. Os builds 32 (PR #15) e 36 (PR #18) falharam em menos de 1 minuto porque as PRs foram fechadas ou integradas antes de o job sair da fila. Nenhum preso |
| Agentes | Pool hospedado `Azure Pipelines`. `resourceusage` (privado): `totalCount: 1`, `totalMinutes: 1800`, 135 minutos usados no início desta execução |
| Fila | Real: build 26 esperou 5,5 min o 25; o agendamento das 03h00 (build 27) esperou 9,5 min. Cada build leva 6–8 min |
| “Permanece em fila” na PR #1 | O build terminou (24, sucesso). O que ficava pendente era o status `Morphix Visual Review` (problema P2) |
| Dependências | Nenhuma entre GitHub Actions e Azure Pipelines. Cada um gera as próprias prévias. A Function App usa só o GitHub Pages (`PREVIEW_ROOT`) |
| Necessidade | Não é necessário para a revisão nem para a limpeza. Serve apenas para testar o suporte do Morphix ao Azure Pipelines |
| Redundância | Sim: as mesmas prévias são publicadas no GitHub Pages e no `$web` do Storage, e cada PR consome um job do Azure além do Actions |
| Template | O pipeline usa `templates/azure-pipelines/morphix.yml` da branch `feat/azure-github-repo`, diferente da `main` em 10 linhas |

**Recomendação.** Manter enquanto o suporte ao Azure Pipelines for objeto de teste, já que o custo é desprezível e os minutos estão longe do limite. Para reduzir fila e ruído, restringir o gatilho de PR do pipeline (por exemplo, só para a PR #1) ou desativá-lo e esvaziar o `$web`. As duas opções exigem autorização e nada foi alterado. **Decisão do Pablo (15/12/2026): manter o Azure Pipelines por enquanto.**

## 10. Segurança, retenção e custos

| Item | Constatação (leitura em 15/12/2026) |
| --- | --- |
| Assinatura | `Enabled`, `quotaId: FreeTrial_2014-09-01`, `spendingLimit: On` |
| Créditos | US$ 200 até 06/01/2027, conforme o registro anterior. Não reverificado por API nesta execução |
| Consumo | Orçamento `morphix-free-credits`: R$ 0,0094 de R$ 1.174 (01/12/2026 a 31/01/2027), alertas 50/80/90% para Owner. A consulta detalhada ao Cost Management retornou 429 |
| Plano | Flex Consumption FC1. Recursos do grupo: Storage, plano e Function App. Nada criado |
| Function App | HTTPS obrigatório, TLS 1.2, 12 configurações (só nomes conferidos) |
| Storage | `TLS1_2`, `allowBlobPublicAccess: false`, Standard_LRS. Contêiner de evidências privado. Política única `expire-review-evidence` (37 dias, prefixo do playground) |
| Retenção | Fechamento (Real), reabertura (Real), timer (Real, execução de hoje). Inatividade de 30 dias e regra de 37 dias: Pend. (exigem tempo) |
| Isolamento | Chave por repositório, PR e ciclo; evidência de outra PR: 404; limpeza só aceita o `REPOSITORY` configurado |
| Segredos | Não aparecem em commits, comentários, logs do workflow nem neste documento |

Nenhuma ação desta execução gera cobrança: só leituras na Azure, execuções de workflows do GitHub e minutos gratuitos do Azure Pipelines.

## 11. Integração após a auditoria (15/12/2026, a partir de 04h06 UTC)

A auditoria do Codex foi aprovada e o Pablo autorizou a sequência abaixo.

| Passo | Resultado | Estado |
| --- | --- | --- |
| Merge da PR [#16](https://github.com/pablostefan/morphix-ds-playground/pull/16) do playground | `main` em `5cb9436`. O próprio merge disparou o workflow novo por `pull_request` ([run](https://github.com/pablostefan/morphix-ds-playground/actions/runs/49460431093), sucesso). Nenhum run `pull_request_target` depois disso | Real |
| Disparo automático pela `main` | PR descartável [#17](https://github.com/pablostefan/morphix-ds-playground/pull/17), sem alterar o workflow: pedido com captura (1 blob), fechamento, [run](https://github.com/pablostefan/morphix-ds-playground/actions/runs/49461259179) com sucesso, contêiner vazio, convite 410 | Real |
| Merge da PR [#49](https://github.com/pablostefan/morphix/pull/49) do Morphix | `main` em `e6d74e8` | Real |
| Morphix fixado na `main` do playground | PR [#18](https://github.com/pablostefan/morphix-ds-playground/pull/18), `31716f6` → `e6d74e8`, `main` em `85d44e2`. O merge também disparou a limpeza ([run](https://github.com/pablostefan/morphix-ds-playground/actions/runs/49461332606), sucesso, sem evidências a apagar) | Real |
| Morphix fixado na PR #1 | Commit `6deba59` na branch `codex/test-latest-morphix` (`8c1ce8b` → `e6d74e8`). PR #1 continua aberta | Real |
| Status `Morphix Visual Review` do Azure Pipelines | Build [37](https://dev.azure.com/pablostefan744/57dad8c7-e3bf-4b77-8c80-a3eb4e0a4cda/_build/results?buildId=37) da PR #1 (commit `6deba59`) com sucesso. Commit Status `Morphix Visual Review`: `success`, “Alterações visuais detectadas (informativo)”, criado às 04h25 UTC. Antes, no `135a2f9`, o mesmo veredito ficava `pending`. O build esperou na fila atrás de outros três (1 job paralelo) | Real |
| Páginas e fluxos em branco | Causa confirmada por A/B e correção integrada na #19 (ver P4 na seção 3) | Real |

## 12. Pendências que dependem de autorização

1. **Merge real com evidência guardada.** Os merges das #16 e #18 dispararam a limpeza, mas nenhuma das duas tinha evidência. O caminho do serviço é o mesmo do fechamento (`state != OPEN`).
2. **Revogação por `REVOKED_INVITES`** no ambiente real (exige alterar configuração da Function App).
3. **Azure Pipelines e `$web`**: mantidos por decisão do Pablo. Reavaliar quando o suporte ao Azure Pipelines deixar de ser objeto de teste.
4. **Fim do Free Trial em 06/01/2027**: tudo para sem cobrança, salvo upgrade, que está descartado.

## 13. Limitações conhecidas

- Forks: o workflow não roda para PRs de forks; o timer diário cobre esses casos.
- MCP: sem estado da PR, sem link da captura, ids de variante sem acentos (seção 8).
- Studio: em duas capturas o lado Antes e o lado Depois apareceram em escalas diferentes no modo Fit. Não foi investigado; pode ser tempo de carregamento ou diferença entre as versões do Morphix das duas prévias.
- Convite para PR inexistente responde 502 (P5).
- Leitura de todo o histórico de comentários a cada escrita, limites de taxa por processo e ausência de Application Insights continuam como descrito em `azure-review-validation.md`.

## 14. Reprodução

1. `cd packages/morphix && very_good test -- test/morphix_ci_test.dart` (37 testes) e `flutter analyze`.
2. `cd tools/review-worker && npm test` (23 testes).
3. No playground, criar uma PR descartável a partir da PR #1 com `templates/github-review-cleanup.yml` em `.github/workflows/morphix-review-cleanup.yml`, aguardar a prévia, emitir convites por `POST /api/invites` com o segredo de emissão lido das configurações (sem imprimir), criar pedidos com `capture` apontando para `morphix-diff/<componente>/<variante>/[dark/]head.png`, fechar a PR e conferir o run `pull_request` e o contêiner.
4. MCP: `GITHUB_TOKEN=… MORPHIX_REVIEW_BOT=pablostefan dart run bin/morphix_mcp.dart serve --repo pablostefan/morphix-ds-playground` e um cliente stdio que chame `initialize`, `tools/list` e `tools/call` com `pr` como string.
5. Azure (somente leitura): `az functionapp function list`, `az storage account management-policy show`, `az rest` na assinatura (`subscriptionPolicies`) e no orçamento; status do timer em `azure-webjobs-hosts/timers/…/status`.

## 15. Checklist para auditoria

- [ ] `git log origin/main..HEAD` na PR [#49](https://github.com/pablostefan/morphix/pull/49) contém só `623ce8d`, `118da8c`, `6e34e34` e a documentação.
- [ ] `ci_feedback.dart`: só o fallback de Commit Status mudou; Check Run continua `neutral`; `blocked`/`failed` continuam `failure`.
- [ ] Teste novo de regressão passa; testes existentes do fallback continuam.
- [ ] `github-review-cleanup.yml`: `pull_request: closed`, condição de mesmo repositório, `workflow_dispatch` só na branch padrão, `permissions: {}`, sem checkout, sem eco do segredo.
- [ ] Runs [49456466618](https://github.com/pablostefan/morphix-ds-playground/actions/runs/49456466618) e [49456671128](https://github.com/pablostefan/morphix-ds-playground/actions/runs/49456671128) com sucesso; runs `pull_request_target` com `startup_failure` e a anotação do GitHub.
- [ ] Contêiner `morphix-review-evidence` vazio após a validação.
- [ ] PR #1 do playground aberta; única mudança desta entrega é o commit `6deba59` (Morphix fixado). PRs #14, #15 e #17 fechadas sem merge.
- [ ] `main` do playground com o workflow `pull_request` (`5cb9436`) e Morphix `e6d74e8` (`85d44e2`); run da #17 com sucesso e contêiner vazio.
- [ ] PR #19 do playground integrada (`249f5e2`): `@MorphixPage` em `OrderHistoryPage` e `SignupFlow` e `Flexible` na previsão de entrega.
- [ ] A/B da #17: `order_history_page` com `@MorphixPage` renderiza e `signup_flow` com `@Morphix` fica em branco, com o mesmo Morphix `31716f6`.
- [ ] Status `Morphix Visual Review` do Azure Pipelines no commit `6deba59` da PR #1 (seção 11).
- [ ] Nenhuma configuração da Azure, do GitHub ou do Azure DevOps alterada; `spendingLimit: On`.
- [ ] Nenhum `#review=` nos comentários das PRs #14, #15 e #17.
