# Microsoft Teams no design system

A CI do Morphix gera um cartão com o resumo da PR ou da versão candidata (RC). No envio real, o fluxo do Teams recebe o cartão por HTTPS e o publica no canal escolhido. O plugin orienta a configuração. O MCP é opcional.

| Objetivo | Onde testar | Evidência |
| --- | --- | --- |
| Ver o formato da mensagem | Navegador local | Cartão e JSON de exemplo |
| Conferir filtros com mudanças do DS | CI em simulação | Quantidade de destinos nos logs |
| Confirmar entrega | Canal de teste autorizado | Cartão recebido e link correto |

## 1. Visualizar sem conta Microsoft

Na raiz de um checkout do **Morphix** que contenha `packages/morphix/tool/teams_local`, com Flutter e npm instalados, execute

```sh
cd packages/morphix
flutter pub get
npm ci --ignore-scripts --prefix tool/teams_local
dart tool/teams_local/server.dart
```

Abra http://127.0.0.1:8794/ no mesmo computador. O simulador usa o código de notificação do SDK, dados fictícios e a biblioteca Adaptive Cards da Microsoft. O transporte fica em memória. Nenhuma configuração do DS é lida e nenhuma mensagem sai para o Teams. Se só tiver o plugin, use um checkout do Morphix para esta etapa ou siga direto à simulação na CI.

Confira a PR de alto risco e a comparação RC 2 → RC 3. A PR de baixo risco e a falha simulada não devem acrescentar cartões. Expanda o JSON para inspecionar o conteúdo. **Abrir Studio** mostra uma URL fictícia. A aparência no aplicativo pode variar. Para encerrar, pressione Ctrl+C.

## 2. Preparar a CI do DS

Com o SDK instalado, em projeto **sem** `morphix.yaml`, use no pacote Flutter

```sh
dart run morphix init --guided --ci github --teams
```

O modo guiado inclui um componente de exemplo. Revise o destino das prévias antes de publicar. No GitHub, o modelo pode usar Pages público. Em Azure ou GitLab, troque o argumento de CI e confira os gatilhos manualmente.

Em projeto existente, o modo guiado apenas diagnostica. Mescle os campos necessários em `morphix.yaml`, sem duplicar chaves ou substituir padrões existentes.

```yaml
impact_center:
  enabled: true
  cuts:
    enabled: true
    ref_patterns:
      - "v*-rc.*"
  notifications:
    dry_run: true
    teams:
      enabled: true
      webhook_env: MORPHIX_TEAMS_WEBHOOK
      on_pr: high_risk
      on_cut: true
```

- Para cada PR publicada use `always`. Para componentes alterados use `changed_only`. Com `high_risk` só passa risco alto confirmado. Risco desconhecido fica de fora. Para receber somente RCs use `never`.
- Para somente PRs use `on_cut: false`. Para várias equipes com a mesma política, substitua `webhook_env` por `webhook_envs` com lista de nomes de variáveis. Cada URL aponta para um destino.
- Para RCs, confirme o disparo por push de tags compatíveis, como `v1.0.0-rc.2`, e o histórico completo, por exemplo `fetch-depth: 0` no checkout do GitHub. A publicação real do cartão de RC exige URL HTTPS do Studio. Um artefato isolado sem URL não basta.

Rode `dart run morphix doctor`. Em uma execução elegível da CI procure `PR notification dry run` ou `Release notification dry run` e confira a quantidade de destinos. O diagnóstico sozinho não executa esses eventos. Para testar uma PR comum em ambiente isolado, use `always` em simulação e restaure a política depois.

**Atenção** — `dry_run` é compartilhado com os outros provedores de notificações. Se algum já envia mensagens, teste em ambiente isolado sem segredos. Alterar essa chave pode interromper ou ativar outros envios.

## 3. Criar o destino no Teams

É necessário acesso corporativo ou educacional com Workflows permitido. Com conta pessoal, as duas etapas anteriores continuam disponíveis.

1. No canal de teste, abra **… → Workflows**. Procure o modelo para publicar em um canal ao receber uma solicitação de webhook. Use Workflows em vez do antigo conector do Office 365.
2. Confirme a conta de conexão, equipe e canal. Se montar manualmente, escolha **When a Teams webhook request is received** e uma ação de publicação de cartão adaptável. Para cada item de `attachments`, use o objeto `content` como cartão, não o envelope inteiro. O SDK gera Adaptive Card 1.4.
3. O SDK envia POST JSON sem token Microsoft. O gatilho que aceita **Anyone** é compatível quando permitido pela organização. Se a política exigir identidade do tenant, interrompa a ativação direta e consulte a equipe responsável. Não altere a política para fazer o teste.
4. Salve o fluxo e guarde a URL HTTPS diretamente no gerenciador de segredos da CI como `MORPHIX_TEAMS_WEBHOOK`. Trate a URL como credencial. Não a inclua no Git, chat, logs ou capturas. Defina quem manterá o fluxo e a conexão.

## 4. Ativar e confirmar

Verifique o destino e a autorização de envio. No GitHub, cadastre o segredo em **Settings → Secrets and variables → Actions** ou no ambiente protegido. Exponha somente no passo confiável que publica pelo Morphix. Exemplo para GitHub Actions com execução confiável de PR e RC

```yaml
env:
  MORPHIX_TEAMS_WEBHOOK: ${{ secrets.MORPHIX_TEAMS_WEBHOOK }}
  MORPHIX_SEND_PR_NOTIFICATIONS: "true"
```

No Azure Pipelines use uma variável secreta e mapeie `MORPHIX_TEAMS_WEBHOOK: $(MORPHIX_TEAMS_WEBHOOK)` em `env` do passo. No GitLab use variável protegida e mascarada. Nunca exponha o segredo onde código de PR não confiável possa acessá-lo. Sem isolamento adequado, mantenha PRs simuladas e limite o segredo às tags confiáveis.

Depois de revisar os demais destinos, defina `dry_run: false`. Sem a variável de autorização de PR, as PRs continuam simuladas. Para receber apenas RCs, omita essa variável e use `on_pr: never`.

| Sintoma | O que conferir |
| --- | --- |
| PR sem cartão | Publicação da prévia, filtro, risco conhecido, variável de autorização e disponibilidade do segredo no passo |
| RC sem cartão | Tag, histórico, URL do Studio e SHA novo. O comando manual `ci cut` não envia. Um corte já registrado no mesmo SHA não reenvia, mesmo após simulação ou falha |
| CI verde e canal vazio | Falhas de aviso não bloqueiam a publicação. Confira logs, histórico do fluxo, conexão e ação de postagem. HTTP 2xx indica recebimento pelo fluxo |
| Mensagem duplicada | Reexecuções de PR podem reenviar. Confira jobs paralelos e destinos repetidos |

Confirme no canal a identificação da PR, o risco e o acesso ao Studio. Para RC, confira a base e o alvo. Na primeira RC pode faltar comparação. Valide com uma nova versão autorizada, sem recriar tags existentes.

Para interromper só o Teams, defina `impact_center.notifications.teams.enabled: false` e retire o segredo do passo. Se a URL tiver sido exposta, revogue-a no fluxo e substitua o segredo.

Fontes da Microsoft — [Workflows e webhooks](https://support.microsoft.com/en-us/office/send-messages-in-teams-using-incoming-webhooks-323660ec-12ca-40b1-a1d3-a3df47e808c4) e [conta do Power Automate](https://learn.microsoft.com/en-us/power-automate/sign-up-sign-in).
