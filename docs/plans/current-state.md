# Adoção do Morphix em um design system Flutter

O objetivo do piloto é configurar um pacote consumidor, validar a primeira comparação e coletar falhas reproduzíveis sem expor dados internos. O [roadmap](roadmap.md) reúne as decisões de produto e o [plano de validação](pilot-validation.md) detalha as jornadas.

## Como conduzir o piloto

1. Confira a [instalação do plugin](../agent-plugin.md). Copilot CLI e Claude Code incluem o MCP. OpenCode usa o instalador. No Codex, registre o servidor separadamente.
2. Para configurar, use [morphix-setup](../../plugins/morphix/skills/morphix-setup/SKILL.md). Siga o [roteiro de adoção](../../plugins/morphix/skills/morphix-setup/references/adocao.md) para localizar o pacote, preservar a configuração existente, gerar o catálogo local e preparar a primeira PR. Confirme o destino das prévias antes de publicar.
3. Para diagnosticar, use [morphix-integration-audit](../../plugins/morphix/skills/morphix-integration-audit/SKILL.md), inclusive se a instalação estiver incompleta. A [lista de verificação](../../plugins/morphix/skills/morphix-integration-audit/references/checklist.md) orienta a inspeção. Execute comandos do projeto apenas em cópia isolada. Registre separadamente a simulação do Teams e as evidências de entrega no canal real.
4. Revise o [relatório anonimizado](../../plugins/morphix/skills/morphix-integration-audit/references/report-template.md) antes de compartilhar o resumo manualmente. Reproduza as falhas com dados fictícios. Não inclua nomes institucionais, código do consumidor ou segredos.

## Próximas entregas

- Validar a adoção em ambiente consumidor, com atenção a notificações, suporte, contexto para IA, dependências nas prévias e impacto indireto.
- Atualizar a apresentação no README principal e no site do produto, incluindo a identidade visual e exemplos de integração com IA.

Cobrança e integração opcional com Figma ficam para depois. A implementação de componentes continua a cargo das ferramentas do consumidor.
