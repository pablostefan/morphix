# Notificações de PR e RC

Para ver cartões fictícios sem conta corporativa ou configurar um canal, use a skill `morphix-teams` e o [guia do Teams](../plugins/morphix/skills/morphix-teams/references/teams.md).

O Morphix envia resumos após publicar a prévia de uma PR ou um corte de release. Teams usa um fluxo Workflows com gatilho de webhook e ação que publica Adaptive Card 1.4; Slack usa Incoming Webhooks. Cada URL determina seu canal. Para RC, também existe um webhook JSON genérico (`morphix.release_cut.published`).

```yaml
impact_center:
  enabled: true
  cuts:
    enabled: true
  notifications:
    dry_run: true
    teams:
      enabled: true
      webhook_env: MORPHIX_TEAMS_WEBHOOK
      on_pr: changed_only
      on_cut: true
    slack:
      enabled: true
      webhook_env: MORPHIX_SLACK_WEBHOOK
      on_pr: high_risk
      on_cut: true
```

`on_pr` aceita `always`, `changed_only`, `high_risk` ou `never`, para cada provedor; o padrão é `always`. `changed_only` considera componentes detectados como alterados; `high_risk` exige risco alto calculado pela Central de Impacto. Quando o relatório de impacto não está disponível, o risco é desconhecido e não satisfaz `high_risk`. `on_cut` padrão é `true`. Para vários canais use `webhook_envs` como lista de nomes de variáveis, no lugar de `webhook_env`; nomes repetidos são removidos.

Armazene URLs HTTPS nos segredos do CI e exponha-as apenas ao job confiável. Nunca inclua URLs no YAML. Em PRs, configure também `MORPHIX_SEND_PR_NOTIFICATIONS=true` no ambiente protegido do job; sem essa variável as PRs permanecem em simulação, mesmo com `dry_run: false`. Não exponha segredos a código de PR não confiável. Os nomes de variáveis de webhook configurados são removidos do ambiente dos processos filhos do Morphix. O fluxo de governança por equipe é separado: consulte [CI](ci.md#governança).

Com `dry_run: true`, padrão, não há chamadas HTTP. Confira os logs, depois defina `dry_run: false` para ativar. O envio usa POST JSON, exige HTTPS, não segue redirecionamentos e tem timeout de 10 segundos. Falhas e endpoints inválidos são registrados sem URLs e não interrompem a publicação nem os outros destinos. Respostas 2xx indicam que o webhook aceitou a requisição, não comprovam entrega ao usuário. Timeouts, falhas de conexão e respostas HTTP 408, 429 ou 5xx têm até três tentativas na execução da CI; outros erros não são repetidos. Cada payload inclui uma `idempotencyKey` derivada do evento, resumo e link, permitindo deduplicação no destino. PRs podem reenviar em cada execução. RCs já registradas com o mesmo SHA não são reenviadas, inclusive após simulação ou falha; `ci cut` manual não envia. Para RC é necessária URL HTTPS do Studio; PR sem URL válida é enviada sem link. A primeira RC e histórico indisponível não são apresentados como comparação com zero mudanças.

Veja também [relatórios e avisos de RC](ci.md#relatórios-e-avisos-de-rc).
