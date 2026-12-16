---
name: morphix-teams
description: Configurar, simular ou diagnosticar notificações de PRs e versões candidatas (RCs) do Morphix no Microsoft Teams para um design system Flutter. Use para cartões, filtros, Workflows e validação de entrega, sem depender de MCP.
---

# Avisos do Morphix no Teams

Consulte o [guia de configuração](references/teams.md) na etapa correspondente.

1. Identifique se a pessoa quer visualizar cartões fictícios, testar eventos do DS ou ativar um canal real. Para visualizar, use o simulador no checkout do Morphix sem alterar o DS. Para configurar, localize o pacote, o YAML e a CI responsável pela publicação. Se faltar o SDK, encaminhe para `morphix-setup`.
2. Verifique os filtros atuais, a origem do risco, os padrões de tag, o destino das prévias e quais outros provedores compartilham `dry_run`. Preserve integrações ativas. Evite executar `init` sobre configuração existente para tentar habilitar Teams.
3. Comece em simulação quando possível. Se outros destinos já enviam, teste em cópia isolada sem credenciais. Mostre o diff e execute `dart run morphix doctor` no pacote. Nunca peça a URL do webhook no chat. Indique ao responsável onde cadastrar o segredo.
4. Ative envios ou dispare uma mensagem somente com autorização para o destino e evento. Se a organização exigir autenticação que o SDK não suporta, informe o bloqueio e mantenha a simulação. Não flexibilize políticas do tenant.
5. Relate separadamente PR e RC, filtro aplicado, evidência observada, pendência e como desfazer. Não deduza entrega a partir de CI verde ou HTTP 2xx.
