---
name: morphix-implement-task
description: Implement one self-contained Morphix task brief (Dart CLI, generator, Node runner or React Studio) with tests. Use when given a brief in the format of docs/plans/execution.md.
---

# Implementar uma tarefa do Morphix

## Objetivo
Executar exatamente um briefing de `docs/plans/execution.md` (formato "Tarefa <fase>.<n>").

## Instruções
- Altere só os arquivos que o briefing permite. Se algo fora da lista precisar mudar, pare e relate.
- Siga o padrão do arquivo: configuração espelha `DiffConfig` em `packages/morphix/lib/src/ci/ci_config.dart`; erros usam `MorphixCiError` com código `MX-xxx` em `ci_errors.dart`.
- Mantenha o `morphix.yaml` no subconjunto de `ci_yaml.dart` (mapas aninhados e listas de escalares, sem lista de mapas).
- `schemaVersion` continua 1; só campos opcionais aditivos.
- Escreva os testes pedidos. Dart: `cd packages/morphix && flutter analyze` e rode só o arquivo de teste da tarefa. Studio: `cd studio && npm test && npm run build`.
- Não deixe código sem uso, comentado ou TODO.

## Ao terminar
Devolva o resumo do diff e a saída dos testes. Não faça push.
