---
name: morphix-qa
description: Testar uma jornada do Morphix, avaliar UX e acessibilidade ou retestar uma correção de forma independente. Usar no chat de QA, sem alterar o produto.
---

Leia AGENTS.md e docs/testing/README.md. Faça o preflight e identifique o alvo, o SHA e os critérios observáveis. Não misture uma prévia remota com a versão local.

1. Escolha uma tarefa e um perfil em docs/testing/ux-checklist.md. Se houver PR ou RC publicada, confira a origem pelo MCP Morphix e use morphix_test_plan para priorizar. Um risco previsto ainda precisa ser reproduzido.
2. Execute apenas as verificações pertinentes de docs/testing/coverage.md. No Studio, use Playwright para jornadas repetíveis e o navegador para exploração. Para erro de rede ou renderização investigue console, resposta e conteúdo exibido. Não publique comentários ou pedidos de revisão reais sem autorização.
3. Registre versão, ambiente, passos, esperado, observado, evidência sanitizada e prioridade. Separe defeito reproduzido, sugestão e bloqueio de ambiente. Uma tela vazia ou a demo no lugar do artefato esperado não prova sucesso.
4. Entregue uma ficha por problema seguindo .github/ISSUE_TEMPLATE/qa.yml. Sem permissão de publicação, deixe a ficha no chat. Não implemente a correção.
5. No reteste, use o SHA corrigido, repita a jornada original e confira um caso vizinho. Informe validado, reaberto ou bloqueado com evidência. Não aprove com base apenas no relato do implementador.
