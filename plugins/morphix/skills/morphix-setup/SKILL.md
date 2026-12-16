---
name: morphix-setup
description: Instalar, configurar ou consertar o Morphix em um app ou Design System Flutter - morphix.yaml, dependências, anotações, pipeline da CI e o servidor MCP para o agente. Usar quando o projeto ainda não tem Morphix, quando algo do Morphix falha ou quando pedirem para ligar um recurso (acessibilidade, grafo, IA, suporte).
---

# Instalar e manter o Morphix

Para adoção inicial, monorepo ou auditoria de configuração, siga o [roteiro do design system](references/adocao.md). Identifique o pacote e o que já funciona antes de editar. Para avisos de PR e RC no Teams, use a skill `morphix-teams`. O catálogo local dispensa MCP e acesso ao Teams.

## Projeto sem Morphix

1. Confirme a pasta do pacote Flutter do DS (ou do app) e a CI do time (GitHub Actions, Azure Pipelines, GitLab).
2. Adicione em `dev_dependencies` do pacote, com a referência que o time usa (git, `ref: main` enquanto a ferramenta não é publicada):

   ```yaml
   dev_dependencies:
     morphix:
       git: { url: https://github.com/pablostefan/morphix.git, path: packages/morphix }
     morphix_annotations:
       git: { url: https://github.com/pablostefan/morphix.git, path: packages/morphix_annotations }
   ```

3. Rode `flutter pub get`. Para um piloto local com exemplo use `dart run morphix init --guided --ci none`. Para preparar a CI use `dart run morphix init --ci github` (ou `azure`, `gitlab`, `none`); `--with-example` cria um widget de exemplo. Não use `--force` sem o dev pedir: sobrescreve arquivos.
4. Anote os widgets com `@Morphix` e as stories com `@Story` (ou reaproveite `@Preview` do Flutter).
5. `dart run morphix doctor` e `dart run morphix serve` para conferir.

## Algo falhando

- Comece por `dart run morphix doctor --json` e corrija pelos `hint`.
- Erros da CI têm código `MX-xxx` com a correção sugerida na própria mensagem.
- O `morphix.yaml` usa um parser próprio: mapas aninhados e listas de escalares, sem lista de mapas.

## Ligar recursos (no `morphix.yaml`)

- `a11y.enabled: true`: leitura de acessibilidade na PR.
- `graph.enabled: true`: impacto e dependentes (necessário para `morphix_change_risk`).
- `ai.enabled: true`: explicação do código e checagem de tokens; `ai.token_check.classes` mapeia classes de token que o Morphix não reconhece sozinho.
- Suporte e cortes de release: siga a documentação do Morphix (`docs/support.md`, `docs/ci.md`).

## MCP para o agente

- Siga `docs/agent-plugin.md` do Morphix. Claude Code e Copilot CLI incluem o MCP no plugin. No Copilot CLI, confira primeiro `/mcp`. Para instalar ou mudar as preferências, execute `dart run morphix agents install --client copilot --profile dev,review` na pasta com `morphix.yaml` e reabra `copilot`. Evite um segundo registro. OpenCode usa o instalador. Codex precisa de registro separado. Confirme a pasta do projeto antes de alterar registros de usuário. O launcher com `--check` pode baixar dependências. Confirme a conexão listando as ferramentas no cliente.
- Com repositório e catálogo, `dev,review` anuncia 17 ferramentas. `review_bot` é opcional e alimenta `MORPHIX_REVIEW_BOT`; use apenas o login confiável. Sem `origin` GitHub, `dev` e `all` com catálogo permitem busca e consulta locais, mas ferramentas de PR precisam de `MORPHIX_REPO=org/repo` no ambiente do MCP.
- No pacote que contém `morphix.yaml`, crie ou atualize o catálogo com `dart run morphix catalog build --json`. Se o MCP retornar `unavailable` ou `stale`, reconstrua e repita a consulta uma vez. Se o problema persistir, informe a limitação. `dirty` é o estado da árvore Git inteira, incluindo arquivos não rastreados, e não invalida o catálogo por si só.
- Sem plugin: veja `docs/mcp.md` do Morphix. O servidor precisa de um Dart >= 3.11 próprio, fora do Flutter do app.
- Token do GitHub: só leitura de PRs e checks. Nunca grave o token em arquivo versionado.
