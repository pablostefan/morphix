# Fase 5 · Revisão por Produto e Design: handoff para auditoria

PR: [#46](https://github.com/pablostefan/morphix/pull/46) (rascunho, sem merge). Branch `claude/project-thread-8jeqkp`. Escrito para uma auditoria independente: separa o que foi validado do que só foi implementado.

## Atualização após a auditoria

O registro abaixo descreve a entrega original da #46. A revisão em `codex/azure-review` adiciona o [adaptador Azure Functions](../../tools/review-worker/README.md#azure-functions), conecta `morphix_review_threads` ao servidor MCP e mantém a consulta anterior. O resumo público aponta para o comentário original e oferece um link separado para a comparação. A conversa privada exige convite. No Studio, a lista contextual abre no componente, os filtros respeitam o escopo e os dados são atualizados ao abrir a lista ou recuperar o foco. Apenas revisores com permissão solicitam ajustes de acessibilidade. O ambiente Azure publicado está sem arquivo de imagens. A [retenção temporária opcional](../azure-review.md) usa um contêiner privado e separa os ciclos de reabertura.

## Validação final (15/12/2026)

A [validação final](phase-5-final-validation.md) exercitou o fluxo completo no ambiente real (Azure, GitHub e Pages) com as PRs descartáveis #14 e #15 do playground. Ela substitui as pendências de validação real das seções 4, 6 e 8 deste documento. Dois problemas foram corrigidos: o workflow de limpeza terminava em `startup_failure` porque o GitHub bloqueia `pull_request_target` em repositórios públicos, e o status informativo do Azure Pipelines ficava pendente para sempre. Após a auditoria, o workflow corrigido e o Morphix `e6d74e8` chegaram à `main` do playground, e o disparo automático foi confirmado pela `main`. A correção das páginas em branco do playground também foi integrada (PR #19 do playground). Continuam pendentes: um merge real com evidência guardada e a revogação por `REVOKED_INVITES`.

## 1. Resumo executivo

**Objetivo.** Permitir que Produto, Design e Desenvolvimento acompanhem uma solicitação de ajuste da criação até a validação da correção, sem conta no GitHub.

**Estado anterior (PR #44).** Convites por PR, aprovação visual, pedidos gerais, com marcador ou região, pedidos de acessibilidade, histórico só da versão atual, consulta por `morphix_review_requests`, encerramento no fechamento ou merge. Sem respostas, sem estados, sem filtros, sem resumo na PR, sem guardar a imagem original; pedidos de commits antigos eram apenas contados por componente.

**Estado final.**

- Respostas em ordem cronológica, com papel, nome opcional, data e versão.
- Ciclo: Pendente, Para validar (correção disponível), Resolvida, com reabertura. Um commit novo nunca muda o estado.
- Painel "Solicitações" no Studio com filtros Pendentes, Para validar e Resolvidas, componente/página/fluxo e Acessibilidade, com contadores.
- Resumo único e atualizado por comentário na PR, sem credenciais.
- Imagem original preservada em R2 opcional e comparação Original × Agora.
- `morphix_review_threads` no MCP, somente leitura.

## 2. Alterações realizadas

| Arquivo | Responsabilidade |
| --- | --- |
| `tools/review-worker/worker.mjs` | Eventos `reply`, `fix`, `resolve`, `reopen`; papel vindo do convite; `threads` no GET; resumo (`updateSummary`); evidência (`storeEvidence`, `GET /api/evidence/<sha256>`). |
| `tools/review-worker/worker.test.mjs` | Mock com PATCH, R2 e PNG; 4 testes novos (ciclo e papéis, commit novo, papel inválido, evidência). |
| `tools/review-worker/wrangler.jsonc` | Binding R2 `EVIDENCE` comentado (opcional). |
| `tools/review-invite/create-invite.mjs`, `.test.mjs`, `README.md`, `templates/github-review-invite.yml` | `--role reviewer\|developer` (e entrada `role` do workflow). |
| `studio/src/lib/reviewInvite.ts` | Tipos de thread, `fetchEvidenceImage`, payload estendido, `request` do link direto, progresso por threads. |
| `studio/src/lib/reviewThreads.ts` | Filtros, contadores, ações permitidas por papel e transições (espelham o Worker). |
| `studio/src/components/ReviewThreadsPanel.tsx`, `ReviewCaptureMark.tsx`, `ReviewInviteControl.tsx`, `App.tsx`, `styles/studio.css`, `lib/pt.ts` | Painel, integração, estilos (somente tokens), textos PT-BR. |
| `packages/morphix_mcp/lib/src/{sources,service,server}.dart`, `test/server_test.dart` | Parser estendido, `ReviewThread`, ferramenta `morphix_review_threads`. |
| `docs/review.md`, `docs/mcp.md`, `docs/plans/{roadmap,product-design-review,README}.md`, `packages/morphix_mcp/README.md` | Documentação da fase 5. `docs/support.md` não foi alterado: a fase 5 não o toca. |

**Decisões e justificativas.**

1. **Armazenamento nos comentários da PR** (marcador `morphix-review-v1`), como já era. Sem banco novo: zero infraestrutura, histórico auditável, compatível com o MCP. Custo: leitura de até 20 páginas por chamada (limite herdado).
2. **Estado derivado dos eventos**, não gravado. Ordem dos comentários define o estado; transições inválidas são ignoradas (Worker, Studio e MCP usam a mesma tabela).
3. **Três estados** (`open`, `awaiting`, `resolved`); "reaberta" é `open` com um evento `reopen`, sem estado extra.
4. **Papel pelo convite**, sem login: `developer` marca a correção, `reviewer` resolve e reabre; developer não aprova nem cria pedidos. Nome é texto livre, não verificado, usado só para exibição.
5. **Evidência em R2 opcional**, endereçada por hash, servida só a convites válidos da mesma PR. Sem o binding, degrada com aviso.
6. **Resumo único**: um comentário do bot com marcador `morphix-review-summary-v1`, atualizado com PATCH.
7. **MCP**: ferramenta nova em vez de alterar `morphix_review_requests` (contrato e teste existentes preservados).

## 3. Contratos e integrações

**Convite** (`POST /api/invites`): novo campo opcional `role` (`reviewer` padrão; `developer` exige `allowComments` e proíbe `allowApproval`). Payload assinado só inclui `role` quando `developer`; convites antigos continuam válidos como `reviewer`.

**`GET /api/review`** (aditivo): `role`, `evidence` (bool), `threads[]`. Mantidos `events` e `previousRequestComponents`. Thread: `{id, status, component, story, side, theme?, region?, topic?, text, headSha, baseSha, stale, evidence?{sha256,bytes}, author{role,name?,by?}, createdAt, updatedAt, messages[{id,kind,text,author,headSha,baseSha,createdAt}]}`.

**`POST /api/review`**: `kind` agora aceita `reply|fix|resolve|reopen` com `target` (id do comentário do pedido); contexto vem do pedido original, nunca do cliente. Pedido aceita `topic: "a11y"`, `capture` (caminho PNG relativo à prévia do lado) e `name`. Resposta: `{id, evidence: stored|skipped|failed, summary: updated|failed|skipped}`. Erros novos: 404 (alvo ou evidência inexistente), 422 (transição inválida). `fix`, `resolve`, `reopen` exigem prévias coerentes com os SHAs (409 se não); `reply` não.

**`GET /api/evidence/<sha256>`**: PNG, mesmo Bearer, chave `evidence/<repo>/<pr>/<sha256>.png`. Limite de leitura separado do GET normal.

**Marcador `morphix-review-v1`** (aditivo): `target`, `role`, `by` (8 hex do hash do ID do convite), `name`, `topic`, `evidence`. **Correção de base:** `revisions()` agora usa a ponta viva da branch base (`baseRef.target.oid`) em vez de `baseRefOid`, que fica desatualizado quando a base avança sem atualizar a PR e causava 409 em `Solicitar alterações` (achado ao montar o ambiente local). Se o GitHub não devolver `baseRef`, mantém `baseRefOid`.

**Compatibilidade:** o MCP antigo ignora comentários novos (chaves desconhecidas são rejeitadas por completo no parser estrito); atualize o MCP junto com o Worker. Comentários antigos continuam válidos.

**MCP** `morphix_review_threads(pr, status?, component?, a11y?, reopened?)`: retorna `counts`, `matched`, `truncated` (limite 50) e `threads` com o contexto original. `untrustedData: true`. Nenhuma operação de escrita.

**Config:** binding R2 `EVIDENCE` (opcional); `--role` no emissor. Nenhuma chave nova em `morphix.yaml`.

**Persistência:** apenas comentários do bot e, opcionalmente, objetos R2 (sem expiração automática: configurar regra de ciclo de vida).

## 4. Evidências de validação

Executado neste ambiente (Node 22, Dart 3.14.3):

| Comando | Resultado |
| --- | --- |
| `node --test tools/review-worker/*.test.mjs tools/review-invite/*.test.mjs` | 25 testes, 0 falhas (15 do Worker, 10 do emissor, contando os novos) |
| `cd studio && npm test` | 195 testes, 19 arquivos, 0 falhas |
| `cd studio && npm run build` | ok (`tsc -b` e vite) |
| `cd packages/morphix_mcp && dart analyze` | sem problemas |
| `dart test` do MCP | não executado localmente (o hook do ambiente proíbe `dart test` por shell); **passou no CI da PR** (job `checks`, commit `ba9397e`), incluindo o teste novo `review threads tool groups conversation, lifecycle and filters`. |

Capturas do componente real renderizado com dados fictícios (Playwright, tokens do Studio): `/mnt/project-files/morphix-phase5/implementado/` (lista escura, detalhe escuro e claro, celular). A proposta aprovada está em `/mnt/project-files/morphix-phase5/`. Essas capturas **não** são do Studio completo com um convite real.

CI da PR no commit `ba9397e`: `checks` (inclui `dart test` do MCP), `flutter-minimum`, `morphix` e `Morphix Visual Review` concluídos com sucesso (a primeira rodada falhou só em `dart format`, corrigido). Os commits seguintes (adaptador de armazenamento e docs) rodam o CI de novo: https://github.com/pablostefan/morphix/pull/46/checks

## 5. Roteiro de reprodução

1. `node --test tools/review-worker/worker.test.mjs`. Esperado: ciclo `open → awaiting → resolved`, 403 para papel errado, 422 para `fix` repetido, um único resumo atualizado sem `#review=`, evidência `stored` e imagem servida só pelo hash certo.
2. `cd studio && npm ci && npm test`. Esperado: `review threads` passa (filtros, ações por papel, progresso, texto vazio só em fix e resolve).
3. `cd packages/morphix_mcp && dart pub get`, depois o teste `review threads tool ...` pelo `very_good test`. Esperado: contagens `total 2, open 1, resolved 1, reopened 1, a11y 1`; `fix` seguido de `reopen` volta a `open`; `resolve` num pedido ainda aberto é válido (open → resolved) e eventos com alvo inexistente são descartados.
4. Ponta a ponta real (não feito): publicar o Worker, emitir convite `reviewer` e `developer` numa PR do playground, criar um pedido com marcador, marcar a correção, fazer um commit, abrir o Studio com o convite, comparar Original × Agora, resolver e conferir o comentário de resumo e `morphix_review_threads`.

## 6. Matriz de critérios de aceite

| Requisito | Implementado | Validado | Evidência | Pendências |
| --- | --- | --- | --- | --- |
| 3.1 Responder, cronologia, autoria, data e versão | Sim | Local (Worker, lógica do Studio, captura) | testes do Worker; capturas | Sem identidade verificada (por desenho) |
| 3.2 Ciclo e reabertura; commit novo não resolve | Sim | Local | teste "a new commit never resolves" | Sem validação em PR real |
| 3.3 Filtros e contadores | Sim | Local (unitário, captura) | `reviewInvite.test.ts`, capturas | Filtro por tipo (página/fluxo) usa o seletor de componente; sem agrupamento por tipo |
| 3.4 Resumo único na PR, sem credenciais | Sim | Local (mock do GitHub) | teste de ciclo | Corrida de dois envios pode duplicar o resumo (usa o mais antigo depois) |
| 3.5 Evidência preservada e comparação | Sim | Local (mock R2) | teste de evidência | R2 real, retenção e custo não medidos; sem R2 não há original |
| 3.6 MCP somente leitura | Sim | `dart analyze` | código | Testes Dart pendentes do CI |
| 3.7 Visual aprovado, tokens, bilíngue, teclado | Sim | Visual local (captura) | capturas | Teclado e leitor de tela não testados manualmente; datas seguem o idioma do navegador |
| Convite encerrado no fechamento/merge | Preservado | Testes existentes | worker.test.mjs | n/a |
| Aprovação visual ≠ aprovação do GitHub | Preservado | Texto nos comentários | docs/review.md | n/a |

## 7. Segurança e riscos

- **Papel por convite, não identidade:** quem tem o link age com aquele papel. Um link de revisão pode resolver qualquer pedido. Mitigação: revogação existente (`REVOKED_INVITES`) e convites separados por papel.
- **Texto não confiável:** respostas e nomes entram no comentário recuado (inerte) e em code spans no resumo; o MCP os marca como dados não confiáveis.
- **Evidência:** caminho validado, só PNG, 3 MB, origem da prévia; o hash é o nome. Chave inclui repositório e PR. Sem URL pública.
- **Limites herdados:** 20 páginas de comentários por leitura; 10 leituras e 10 escritas por minuto por convite. Cada escrita faz uma leitura completa do histórico (custo de API do GitHub).
- **Compatibilidade:** MCP e Worker precisam ser atualizados juntos; Studio antigo continua funcionando com o Worker novo (campos aditivos).
- **Não testado:** Worker em Cloudflare real, R2 real, GitHub real, Studio completo com convite, teclado e leitor de tela, PRs com milhares de comentários, edição de comentário no GitHub alterando o marcador (o Worker lê o corpo atual).
- **Rollback:** reverter a PR. Comentários novos permanecem na PR, ignorados pelo código antigo; objetos R2 podem ser apagados pelo prefixo `evidence/`.

## Decisão registrada: onde ficam as imagens (14/12/2026)

- **Hoje:** os PNGs do diff ficam só na prévia da branch (`previews.target`: GitHub Pages, bucket ou artifact). A prévia é sobrescrita a cada commit e removida quando a PR fecha. Os comentários guardam apenas texto, coordenadas e SHAs.
- **Decisão do Pablo:** por enquanto **fica assim**: nenhum armazenamento novo é criado. O binding R2 `EVIDENCE` existe no código, mas é opcional e **não há bucket configurado**; sem ele a imagem original de commits antigos fica indisponível e o painel avisa.
- **Preparado para qualquer opção:** o armazenamento é um adaptador `{ put(key, bytes), get(key) }` escolhido em `evidenceStore(env)` (`tools/review-worker/worker.mjs`). Trocar para outro bucket, S3, KV ou serviço HTTP é adicionar um adaptador ali; o formato do marcador (`evidence: {sha256, bytes}`), a chave `evidence/<repo>/<pr>/<sha256>.png`, o endpoint `GET /api/evidence/<sha256>` e o Studio não mudam. A opção 3 (não guardar) já é o comportamento sem binding.
- **A revisitar:** opções (1) R2 próprio com regra de ciclo de vida (sugestão: 90 dias no prefixo `evidence/`), (2) reutilizar o bucket de prévias do projeto, (3) não guardar imagens. Sem prazo definido.

## 8. Pendências

- **Implementado e validado (local):** ciclo e papéis no Worker, resumo, evidência com mock, emissor, lógica e build do Studio, captura visual do painel.
- **Implementado sem validação:** `morphix_review_threads` (`dart analyze` e testes Dart no CI; sem uso real com GitHub), integração do painel no Studio completo (build e tipos, sem navegador com convite real), deep link `request`.
- **Parcialmente implementado:** acessibilidade por teclado e leitor de tela (usa `<dialog>` modal, botões e rótulos, sem teste manual); filtro por página e fluxo (só pelo seletor de componente).
- **Não implementado:** notificação a quem revisa; remoção automática de evidências; escrita pelo MCP (fora de escopo por decisão).
- **Dependente de decisão:** armazenamento e retenção das imagens originais (adiado, ver decisão registrada); papel `developer` por convite separado confirmado pelo Pablo; piloto com Produto e Design.

## 9. Orientações para o auditor

- **Maior atenção:** `tools/review-worker/worker.mjs` (`history`, `buildThreads`, permissões em `api`, `storeEvidence`), `studio/src/components/ReviewThreadsPanel.tsx`, `packages/morphix_mcp/lib/src/sources.dart` (parser).
- **Revisão independente:** a tabela de transições e quem pode cada ação; uso do `by` (hash do ID do convite, 8 hex); exigir prévias coerentes em `fix/resolve/reopen`; risco de DoS pela leitura completa a cada escrita.
- **Reexecutar:** os testes do Worker e do MCP no CI; Worker em Cloudflare com R2 e GitHub reais; Studio com convite real em celular, claro e escuro, com teclado e leitor de tela.
- **Riscos ainda abertos:** duplicação do resumo em escritas concorrentes; convite de revisão com poder de resolver; ausência de expiração de evidências sem regra de ciclo de vida.
