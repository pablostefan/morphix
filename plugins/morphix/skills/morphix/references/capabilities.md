# Tudo que o Morphix oferece

Referência para escolher a ferramenta certa. Detalhes de cada item estão na documentação do repositório Morphix (`docs/`).

## Comandos locais (`dart run morphix ...`)

Rodam no pacote com `morphix` em `dev_dependencies`. Não precisam de rede nem de chave de IA, salvo onde indicado.

| Comando | O que faz | Quando usar |
| --- | --- | --- |
| `init [--ci github\|azure\|gitlab\|none] [--with-example]` | cria `morphix.yaml` e o pipeline | projeto sem Morphix |
| `doctor [--json]` | diagnostica config, anotações e CI | algo não funciona |
| `generate` | gera o app de catálogo em `.dart_tool` | validar anotações `@Morphix`/`@Story` |
| `serve [--device chrome]` | gera e abre o catálogo | ver os componentes rodando |
| `catalog build --json` | snapshot legível por agentes (sem build Flutter) | antes de buscar |
| `catalog search <texto> [--kind component\|preview] --json` | busca componentes | achar o id certo |
| `catalog show <id> --json` | API, stories, imports e fontes | confirmar a API |
| `tokens list [--category <c>] [--json]` | tokens do DS com valor e arquivo | escolher o token certo |
| `tokens check [arquivos] [--base <ref>] [--all] [--json] [--fail-on-findings]` | linhas alteradas contra os tokens | conferir a própria edição |
| `verify [componente...] [--base <ref>] [--no-base] [--json]` | tokens + a11y novos + layout em texto (working tree × base) | antes de abrir ou atualizar a PR (precisa do Flutter) |
| `a11y [--component <id>] [--text-scale <n>] [--fail-on-findings]` | leitura estilo VoiceOver e achados | acessibilidade detalhada |
| `report --pr <n> [--json]` | relatório de impacto da PR (usa o `morphix_mcp` instalado) | cliente sem MCP |
| `ci run\|prune\|context\|scopes\|cut` | pipeline de preview e revisão | só na CI ou para depurar a CI |

Saídas de `verify`: `status` `ok` (confira notas, base e stories removidas antes de concluir), `changed` (layout mudou; confirme se era a intenção), `incomplete` (comparação ou coleta insuficiente, exit 1) ou `problems` (tokens fora do DS, achado de acessibilidade novo ou story que não renderiza; exit 1).

## Servidor MCP `morphix` (só leitura)

Perfis (`MORPHIX_PROFILE` ou opção do plugin): `dev`, `review`, `release`, `support`, `all`.

| Ferramenta | Pergunta que responde |
| --- | --- |
| `morphix_pr_todo {"pr":12}` | o que falta fazer na PR, por prioridade |
| `morphix_what_changed {"pr":12[, "component":"id"]}` | o que mudou, em texto (pixels, layout, causa no código, tokens, a11y) |
| `morphix_change_risk {"symbol":"DsButton"}` | risco de mexer em um widget/token na branch padrão |
| `morphix_pr_summary {"pr":12}` | gate, SHAs, resumo visual e de impacto |
| `morphix_component {"pr":12,"component":"id"}` | detalhes por story e tema |
| `morphix_explain {"pr":12}` | causas no código e checagem de tokens da CI |
| `morphix_get_images {"pr":12,"component":"id","story":"s","theme":"t"}` | URLs Base/Head/Diff |
| `morphix_impact_report {"pr":12}` | relatório de impacto completo |
| `morphix_dependents {"symbol":"DsButton"[, "pr":12]}` | quem usa um símbolo (grafo) |
| `morphix_deprecated_usages` | usos de APIs depreciadas |
| `morphix_review_requests` / `morphix_review_threads {"pr":12}` | pedidos e conversas de revisão do Studio |
| `morphix_analytics {"pr":12}` | eventos de analytics por cenário |
| `morphix_test_plan {"pr":12}` ou `{"cut":"rc-2","from":"rc-1"}` | o que testar |
| `morphix_list_cuts` / `morphix_cut_report {"to":"rc-2"[, "from":"rc-1"]}` | versões publicadas e diferença entre elas |
| `morphix_regression_context {"issueId":"id"}` | contexto de um chamado confirmado |
| `morphix_catalog_search` / `morphix_catalog_get` | catálogo local (com `--catalog`) |

Também existem o prompt `review_pr` e o resource `morphix://pr/<n>/impact-report`. Sem MCP, o mesmo binário responde por linha de comando: `morphix_mcp todo --pr 12`, `what-changed --pr 12`, `risk --symbol DsButton`, `report --pr 12 --json`.

## Na PR (CI e Studio)

- A CI publica Base e Head, compara pixels por story e tema, roda a11y, grafo de impacto e explicação do código, e comenta na PR com o gate.
- Comandos em comentário da PR (pessoas com permissão): `/morphix approve` (aceita a mudança visual), `/morphix reset`, `/morphix explain` (explicação, com IA se configurada).
- O Studio mostra Base × Head lado a lado, pedidos de revisão e o Impact Center.

## Fora da PR

- Suporte: relatos viram issues/PBIs (`support.json` publicado), com triagem e testes de regressão por chamado.
- Release: cortes (RC) publicados com relatório entre versões e avisos opcionais.
- Páginas e fluxos: `@MorphixPage` e `@MorphixHarness` comparam telas inteiras.

## O que ainda não existe

Rodar fluxos completos no app, capturar telas arbitrárias fora do catálogo e qualquer escrita pelo MCP. Não prometa essas coisas.
