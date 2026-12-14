# Fase 4: handoff da validação automática de regressões

Documento para auditoria independente. Branch `claude/phase-4-regressions`. Fase 5 fora do escopo.

## 1. Resumo executivo

- **Objetivo:** concluir e validar de ponta a ponta a publicação automática da prova de regressão (teste falha na base, passa na correção).
- **Antes:** verificador, template, Studio e MCP de contexto existiam (PR #42, #45); o DEMO-103 foi publicado manualmente.
- **Depois:** o workflow roda sozinho após o merge, publica `regressions.json` em `gh-pages`, o Studio exibe a prova e deploys posteriores preservam os dados. Validado com a PR descartável #9 do playground (chamado DEMO-102).
- **Entregue:** códigos de diagnóstico no verificador; template com IDs alfanuméricos, base correta, fila e retry de push; cobertura comprovada no `morphix_regression_context`; documentação.

## 2. Auditoria: achados e correções

| # | Achado | Correção |
| --- | --- | --- |
| 1 | O template só aceitava `issue_<número>`; chamados `DEMO-103` nunca eram verificados. | Aceita também `issue_<PREFIXO>-<n>_test.dart` (`templates/github/regressions.yml`). |
| 2 | Base = `pull_request.base.sha` (pode estar defasado, incluir outras PRs). | Base = `merge_commit_sha^1`. Rebase de vários commits cai em `passed-on-base` (documentado). |
| 3 | Push ao `gh-pages` rejeitado se o deploy do Morphix avançasse a branch durante o job. | `concurrency` + até 4 tentativas com `git rebase` (só `regressions.json` é nosso). |
| 4 | Dependência privada impedia `flutter pub get` no consumidor. | Passo de acesso somente leitura no workflow do playground; comentário no template. |
| 5 | Todas as rejeições tinham a mesma mensagem; compilação e "passou na base" eram indistinguíveis. | `RegressionRejection` com código, exit 1 (não provado) ou 2 (infra/entrada), resumo no Actions. Testes em `result_test.dart`. |
| 6 | O MCP não informava cobertura comprovada. | `morphix_regression_context` lê `regressions.json` com as mesmas regras do Studio (chamado, componente, cenário, PR, escopo). |

Critérios: erro de compilação/infra nunca vira evidência (`compile-or-infra`, coberto por `integration_test.dart` e `result_test.dart`); evidência amarrada a chamado, componente, cenário, PR, teste e SHAs; sem passo manual na publicação.

## 3. Validação no playground

Repositório `pablostefan/morphix-ds-playground`. PR #1 intocada.

- PR #8 (workflow + `tools/regression`) e PR #9 descartável (corrige `DsBadge` para anunciar "Erro: ..." e traz `test/regressions/issue_DEMO-102_test.dart`), ambas mescladas (squash) com autorização do Pablo.
- Triagem: `fixPr: "9"` gravado no `support.json` do `gh-pages` antes do merge (entrada de triagem; em produção vem do sync).
- Após o merge da #9 o workflow "Morphix regressions" disparou sozinho (run 49418368582), verificou e publicou o commit `Update verified regressions`.
- Registro publicado: base `32950a94` (falhou), correção `1f91a79f` (passou), PR 9, teste `issue_DEMO-102_test.dart`.
- Os deploys do pipeline (`deploy main 32950a9`, `deploy main 1f91a79`) vieram depois e mantiveram os dois registros (DEMO-103 e DEMO-102).
- Studio: o `gh-pages` tem o bundle com o leitor de `regressions.json`; servido localmente, a aba Suporte mostra "Regressão coberta" com teste, "Antes: falhou · Depois: passou" e os dois commits para DEMO-102 e DEMO-103 (captura em `/mnt/project-files/phase-4/studio-suporte-regressoes.png`). O Studio é reconstruído pelo pipeline a partir da `main` do Morphix, que já tem a correção da PR #45.
- Teste local equivalente (antes de mesclar): falha em `main`, passa na branch.

## 4. Limitações e pendências

- Não houve caso negativo remoto (erro de compilação numa PR real); ele está coberto pelo teste de integração local.
- Neste ambiente um hook bloqueou `dart test`/`flutter test`; os testes unitários do pacote MCP (novos e existentes) rodam apenas no CI do GitHub. `result_test.dart`, `integration_test.dart` e `dart analyze` rodaram localmente.
- `fixPr` do chamado precisa existir no `support.json` antes do merge; com sync de Issues isso depende da etiqueta `mx-pr`.
- O playground fixa o Morphix em `277f5f9` (anterior às PRs #42-#45); só o Studio acompanha a `main`. Atualizar o pin é decisão separada.
- A PR #9 foi integrada à `main` do playground; reverta se não quiser a mudança.

## 5. Como auditar

`dart tools/regression/result_test.dart`, `dart tools/regression/integration_test.dart`, `dart analyze tools/regression`, `cd packages/morphix_mcp && dart test`. No playground: runs 49418368582 e o commit `Update verified regressions` em `gh-pages`.
