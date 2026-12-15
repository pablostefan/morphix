---
name: morphix-verify
description: Conferir localmente uma mudança de UI em um app ou DS Flutter com Morphix antes de abrir ou atualizar a PR - valores fora dos tokens, achados de acessibilidade novos e o que mudou no layout de cada story, descrito em texto. Usar depois de editar widgets, telas ou tokens, ou quando o dev perguntar se a mudança está boa.
---

# Conferir a própria mudança

O objetivo é descobrir o problema agora, no working tree, e não três minutos depois na CI.

## Rápido: tokens (segundos, sem Flutter)

No pacote com `morphix` em `dev_dependencies`:

```bash
dart run morphix tokens check --json
```

- Compara as linhas alteradas (inclusive não commitadas e arquivos novos) com a base (merge-base com a branch padrão) e aponta `padding: 17` fora da escala, cor que não é do DS e token copiado como número.
- `--all <arquivo>` confere o arquivo inteiro; `--base <ref>` troca a base.
- Para escolher o token certo: `dart run morphix tokens list --category spacing --json`.
- Corrija trocando o literal pelo token sugerido em `nearest.ref`. Se o valor fora da escala for intencional, diga isso ao dev em vez de esconder.

## Completo: verify (dezenas de segundos, precisa do Flutter)

```bash
dart run morphix verify --json            # componentes cujos arquivos mudaram
dart run morphix verify ds_button --json  # componentes escolhidos
```

- Roda os tokens, renderiza as stories da mudança e da base (numa worktree temporária) e compara a árvore semântica.
- `status`:
  - `problems`: há o que corrigir (tokens, acessibilidade nova, story que não renderiza). Exit 1.
  - `changed`: sem problemas, mas o layout mudou. Leia `layoutText` e confirme com o pedido do dev se era a intenção ("altura 48 → 56 (provável quebra em mais linhas)" num botão que não devia crescer é bug).
  - `ok`: nada mudou no layout e nenhum problema novo.
- `--no-base` pula a comparação (só tokens e acessibilidade da mudança). Use quando não houver branch padrão local.
- Sem componente alterado diretamente (ex.: mudou um token), ele confere todos: avise que pode demorar.

## Relatar

Mostre ao dev, em texto: o status, cada problema com arquivo e linha, e as mudanças de layout que precisam de confirmação. Não diga que a mudança visual está aprovada: o gate da PR (CI) e a revisão humana continuam valendo. `verify` não substitui `flutter analyze` e `flutter test` do projeto.
