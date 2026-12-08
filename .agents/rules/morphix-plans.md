---
trigger: model_decision
description: Use when implementing, planning or reviewing any phase of the Morphix evolution plans (F0, G0-G2, A0-A4, Figma) under docs/plans/.
---

# Planos de evolução do Morphix

1. Comece por `docs/plans/README.md` (índice e status) e leia só o plano da fase, `docs/plans/shared-foundation.md` e `AGENTS.md`. Não releia o repositório inteiro.
2. `docs/plans/execution.md` diz qual papel faz cada tarefa (arquiteto, implementador, batedor, revisor). No Antigravity, escolha o modelo da conversa conforme o papel: tarefas de contrato, segurança e revisão pedem o modelo mais forte disponível; implementação com briefing fechado pede um modelo médio; busca e documentação pedem o mais barato.
3. Não mude contratos de `shared-foundation.md` sem atualizá-lo antes. Mudanças de formato são aditivas (`schemaVersion: 1`).
4. Não deixe código sem uso, código comentado ou TODOs. A ferramenta não está lançada: remova o que sobrar.
5. Testes: rode só o que falhou durante o trabalho; a suíte completa roda no CI (`ds-preview.yml`).
6. O plano do Figma está parado até o Pablo decidir; não implemente.
7. Ao terminar uma fase, atualize a tabela de status em `docs/plans/README.md`.
