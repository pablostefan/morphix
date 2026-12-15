# Avaliação de UX por jornada

Escolha um objetivo por rodada. Comece sem instruções sobre onde clicar. Anote o primeiro ponto de dúvida, os passos extras, o resultado visível e como voltar. Distingua observações de hipóteses que precisam de validação com pessoas reais.

| Perfil | Tarefa | Sinal de sucesso |
| --- | --- | --- |
| Produto | Descobrir o que mudou e pedir um ajuste | Entende Antes e Depois, reencontra o pedido e distingue revisado de aprovado |
| Design | Comparar uma etapa, trocar variante e marcar um ponto | Conteúdo e escala permitem reconhecer a mudança e o marcador continua ancorado |
| Desenvolvimento | Reproduzir uma solicitação da PR | Versão, componente e etapa levam ao mesmo problema |
| Manutenção do DS | Identificar impacto de uma RC | Reconhece intervalo, consumidores e lacunas de dados |
| Uso com tecnologia assistiva | Chegar à revisão e sair de um diálogo | Ordem de foco previsível, nomes coerentes e retorno ao acionador |

## Verificações

- [ ] A ação principal é visível e compreensível sem vocabulário de Git?
- [ ] Os estados vazio, carregando, falha e sem mudanças são distinguíveis?
- [ ] Cores, espaçamento e seleção seguem o [design do Studio](../studio-design-system.md)? Conferir claro, escuro, PT-BR e inglês.
- [ ] Em 390 × 844, 1440 × 900 e zoom de 200%, há cortes, sobreposição ou controles inacessíveis? Testar toque, rolagem e textos longos.
- [ ] Tab, Shift+Tab, Enter e Escape funcionam com foco visível? Conferir leitura real com VoiceOver no Safari quando disponível. A voz simulada do Studio não valida o leitor de tela.
- [ ] O usuário consegue corrigir um erro, cancelar e reconhecer se algo foi salvo? Testar escrita apenas em ambiente descartável autorizado.
- [ ] Ao abrir um link direto e recarregar, a jornada mantém o contexto esperado?

Use o [WCAG 2.2](https://www.w3.org/TR/WCAG22/) como referência. O axe cobre apenas parte dos critérios. No relatório, separe o que foi automatizado, o que foi observado manualmente e o que ficou pendente.
