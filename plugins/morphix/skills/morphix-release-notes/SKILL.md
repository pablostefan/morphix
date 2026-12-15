---
name: morphix-release-notes
description: Montar notas de versão e o plano de testes de uma release candidate de um DS Flutter com Morphix, a partir dos cortes publicados (componentes alterados, impacto, acessibilidade, chamados). Usar quando pedirem changelog do DS, o que mudou entre versões ou o que testar antes de liberar.
---

# Notas de versão e o que testar

## Dados

1. `morphix_list_cuts {}` lista as versões publicadas (cortes). Confirme com o dev qual é a nova e qual é a anterior; não deduza pelo nome.
2. `morphix_cut_report {"to":"<nova>","from":"<anterior>"}` traz componentes alterados, novos e removidos, impacto e acessibilidade entre as duas.
3. `morphix_test_plan {"cut":"<nova>","from":"<anterior>"}` sugere o que testar, por risco.
4. Para entender um componente: `morphix_change_risk {"symbol":"DsButton"}` (quem depende dele hoje).

Sem MCP, peça ao dev o link do Studio do corte; não invente o conteúdo.

## Escrever

- Agrupe em: novidades, mudanças visuais (com o componente e o que mudou), correções, acessibilidade, possíveis quebras (APIs depreciadas ou removidas, mudanças globais de token) e o que testar.
- Escreva para quem consome o DS: o que muda para eles e se precisam fazer algo.
- Marque como hipótese o que vier de inferência e não do relatório.
- Entregue como rascunho. Publicar, marcar versão ou avisar canais é decisão do dev.
