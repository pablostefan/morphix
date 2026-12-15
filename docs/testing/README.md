# QA e correções do Morphix

Use dois chats em worktrees separados. Desenvolvimento de funcionalidades fica em outra branch. Compartilhe a ocorrência e o SHA, pois chats e contas não compartilham arquivos locais automaticamente.

## Primeira execução

Use Node 22 atualizado (como no CI), npm e Git. A partir da raiz do projeto, em cada worktree novo:

```bash
cd studio
npm ci
npm run qa:install
npm run qa
npm run qa:report
```

No Linux, se faltarem bibliotecas de sistema, use `npx playwright install --with-deps chromium` no lugar de `npm run qa:install`. O relatório HTML abre um servidor local até Ctrl+C. Para repetir só um projeto, use `npm run qa -- --project=mobile` ou `--project=desktop`. Para depurar visualmente, use `npm run qa -- --headed --debug`.

O [Playwright](../../studio/playwright.config.ts) inicia e encerra o Vite em 127.0.0.1 na porta 4179. Uma porta ocupada interrompe a execução para evitar testar outro worktree. Execute uma suíte local por vez. Os [testes](../../studio/e2e/studio.e2e.ts) usam a demo do Studio com requisições externas bloqueadas. Desktop e celular são emulações Chromium. Ainda é necessário verificar builds reais do Flutter, links publicados e aparelhos reais separadamente.

- O relatório contém o anexo axe.json e anotações por regra. Novos achados sérios ou críticos falham. As duas exceções iniciais estão na [matriz](coverage.md). Remova cada uma junto com a correção.
- Em falhas, abra o trace pelo relatório para ver passos, DOM e rede. Capturas e traces ficam em `studio/test-results/` e no relatório em `studio/playwright-report/`. A próxima execução pode substituí-los. Não anexe traces brutos de sessões reais a issues ou commits.
- O workflow [Studio QA](../../.github/workflows/studio-qa.yml) é manual para economizar minutos. Após integração na branch padrão, selecione Actions → Studio QA → Run workflow. Em falha, o relatório da demo fica disponível por três dias. O workflow não publica prévias nem altera o gate das PRs.

## Ferramentas dos chats

No Codex, abra um checkout confiável com Google Chrome instalado, Node e npx no PATH. Revise [.codex/config.toml](../../.codex/config.toml) antes de confiar no projeto. Abra uma nova sessão na raiz e confira `codex mcp list`. A primeira inicialização via npx exige rede. Os servidores usam versões fixas e perfis temporários separados. Cada servidor precisa abrir o alvo por conta própria.

| Ferramenta | Uso |
| --- | --- |
| Playwright MCP | Exploração interativa, toque, teclado e evidências. Reproduza cenários recorrentes em Playwright Test |
| Chrome DevTools MCP | Investigar console, rede, performance e Lighthouse sob demanda. Estatísticas de uso e consulta CrUX desativadas |
| Morphix MCP | Se configurado na conta, consultar PR, impacto, plano e pedidos em modo leitura. Confira a [instalação](../../packages/morphix_mcp/README.md) |
| Dart MCP | Se disponível e conectado ao app Flutter, inspecionar widgets e erros de execução |

Em outro cliente, cadastre os mesmos comandos e argumentos do TOML como servidores stdio e carregue os arquivos SKILL.md como guias. Os testes npm funcionam sem MCP. Para exploração local, use `npm run dev -- --host 127.0.0.1` em studio e abra a URL impressa. Nunca inclua tokens, convites, dados pessoais ou perfis de navegador no repositório.

## Passagem entre chats

1. **QA** usa [morphix-qa](../../.agents/skills/morphix-qa/SKILL.md), [cobertura](coverage.md) e [roteiro de UX](ux-checklist.md). Confere a origem da versão, reproduz e registra o resultado.
2. **Triagem** usa uma ocorrência por problema no [formulário do GitHub](../../.github/ISSUE_TEMPLATE/qa.yml), disponível após integração na branch padrão com Issues habilitado. Sem autorização para publicar, passe a ficha em texto. Não é preciso criar labels.
3. **Correções** usa [morphix-fix](../../.agents/skills/morphix-fix/SKILL.md), reproduz, cria a prova, corrige, testa e atualiza [regressões](regressions.md) na mesma entrega. Informe o SHA acessível ao outro chat ou compartilhe o diff sanitizado.
4. **QA** repete a jornada na versão corrigida e registra o resultado. Se os commits ou artefatos não estiverem disponíveis, sinalize bloqueio. Um resultado de CI sozinho não encerra a ocorrência.

Estados sugeridos para a ficha ou issue: encontrado → confirmado → em correção → aguardando reteste → validado ou reaberto. P0 indica risco crítico, perda de dados ou falso resultado grave. P1 bloqueia uma tarefa principal. P2 tem alternativa. P3 tem baixo impacto. Use melhoria para oportunidades sem defeito demonstrado.

### Prompts para iniciar

**Chat de testes**

> Use $morphix-qa. Valide [jornada] em [PR ou SHA] como [perfil]. Registre evidências, prioridade e aceite por problema. Não altere o produto nem publique sem autorização.

**Chat de correções**

> Use $morphix-fix. Reproduza [ficha ou issue] em [SHA], faça a correção com teste de regressão, documente a causa e devolva a versão para reteste independente.
