---
name: morphix-review-phase
description: Review the full diff of a finished Morphix plan phase against its plan, shared contracts and acceptance criteria before pushing. Use once per phase.
---

# Revisar uma fase do Morphix

## Objetivo
Achar o que quebra contrato, segurança ou critério de aceite antes do push.

## Instruções
1. Leia o plano da fase, `docs/plans/shared-foundation.md` e o diff da fase (`git diff main...<branch>`).
2. Confira: critérios de aceite do plano; contratos entre Dart e Studio (nomes e formas dos campos); comentário de PR idêntico quando não há eixo novo; compatibilidade de `CommentState`; segredos em arquivos ou logs; código sem uso; `docs/ci.md` coerente com o código.
3. A suíte completa roda no CI, não localmente: `gh api -X POST repos/pablostefan/morphix/actions/workflows/ds-preview.yml/dispatches -f ref=<branch>`.
4. Não edite arquivos. Reporte achados como `arquivo:linha` com severidade (bloqueio, corrigir, detalhe).
