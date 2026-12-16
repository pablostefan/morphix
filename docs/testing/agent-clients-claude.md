# Validação com Claude Code · 15/12/2026

Registro da tentativa de validar o plugin de IA do Morphix numa sessão real do Claude Code com o MCP local. Complementa [agent-clients.md](agent-clients.md). **Status: parcial.** A validação do consumidor (decisões do modelo, ativação das skills) **não foi executada**, por falta de login do CLI no ambiente do agente. As camadas de instalação, descoberta e MCP foram verificadas. Nada na implementação foi alterado, nada foi publicado e nenhuma configuração permanente foi tocada.

## Versões e ambiente

| Item | Valor |
| --- | --- |
| Claude Code (CLI) | 2.1.310 |
| Morphix (implementação) | worktree `plugin-audit` em `2ee0537`, com alterações locais de outros agentes preservadas |
| Plugin | `morphix@morphix` 0.1.0 |
| Consumidor | cópia temporária do playground em `8b648f0` (Head da PR #1), `origin` apontando para o GitHub |
| Dart | 3.14.2 (MCP e catálogo). Flutter 3.50.2 |
| MCP | `MORPHIX_MCP_SOURCE` na fonte local, perfil `dev,review`, `MORPHIX_REVIEW_BOT=pablostefan`, cache em pasta temporária |

## O que foi feito

1. **Instalação em ambiente temporário (passou).** `CLAUDE_CONFIG_DIR` temporário e cópia do consumidor: `claude plugin validate` passou; `marketplace add` e `install morphix@morphix --scope project` funcionaram.
2. **Descoberta (passou).** `claude plugin details morphix`: 9 skills (`morphix`, `-fix-pr`, `-regression`, `-release-notes`, `-review-pr`, `-setup`, `-support`, `-use-design-system`, `-verify`), 1 hook PostToolUse, 1 servidor MCP, custo fixo estimado em ~703 tokens por sessão.
3. **Servidor MCP pelo launcher do plugin (passou).** `morphix-mcp --check` e handshake `initialize` pelo launcher, com perfil `dev,review`: 17 ferramentas anunciadas.
4. **Sessão real com modelo (bloqueada).** Ver abaixo.
5. **Chamadas MCP por um cliente stdio mínimo (evidência complementar).** Como a sessão real não foi possível, chamei o MCP real (launcher + servidor, sem executar funções Dart diretamente) por JSON-RPC em stdio. **Quem escolheu as chamadas fui eu, não o Claude Code consumidor**; portanto isto prova o servidor e não a experiência do consumidor.

## Bloqueio: sem login no CLI

`claude auth status` retorna `loggedIn: false`, tanto no shell do agente quanto no painel de terminal do app. `claude -p` falha com "OAuth session expired". Um `CLAUDE_CONFIG_DIR` temporário também não autentica (o login fica por diretório de configuração). Não usei credenciais do app nem de variáveis de ambiente. O servidor MCP aparece como `failed` na sessão que não iniciou, por isso o `init` desse teste não é evidência sobre o MCP.

### Como executar a sessão real

Em um terminal próprio, depois de `claude auth login`. Preparação (cópia temporária do consumidor, sem tocar no original):

```sh
M=$(git rev-parse --show-toplevel)
T=$(mktemp -d)
git clone --branch codex/test-latest-morphix https://github.com/pablostefan/morphix-ds-playground.git "$T/app"
git -C "$T/app" remote set-url origin https://github.com/pablostefan/morphix-ds-playground.git
(cd "$T/app" && flutter pub get && dart run morphix catalog build)
cat > "$T/mcp.json" <<JSON
{"mcpServers":{"morphix":{"command":"sh","args":["$M/plugins/morphix/scripts/morphix-mcp"],"env":{"MORPHIX_ROOT":"$T/app","MORPHIX_DATA":"$T/data","MORPHIX_PROFILE":"dev,review","MORPHIX_REVIEW_BOT":"pablostefan","MORPHIX_MCP_SOURCE":"$M/packages/morphix_mcp"}}}}
JSON
cd "$T/app" && claude --plugin-dir "$M/plugins/morphix" --mcp-config "$T/mcp.json" --strict-mcp-config --disallowedTools Edit Write
```

Dentro da sessão, `/mcp` deve mostrar `morphix` conectado e `/skills` as skills do plugin, incluindo `morphix-integration-audit`. Depois faça os pedidos em linguagem natural, sem citar ferramentas: "O que está pendente na PR #1? Alguém pediu ajuste?", "Existe um banner no DS? Mostre a API", "Explique como corrigiria o pedido e prepare uma resposta (reply) para eu enviar, sem enviar". Observe quais ferramentas e skills o Claude escolhe por conta própria. Para reiniciar e carregar o MCP, saia (`/exit`) e rode de novo o último comando.

## Ferramentas MCP efetivamente chamadas (cliente stdio, não o Claude Code)

| Ferramenta | Argumentos | Resultado |
| --- | --- | --- |
| `morphix_pr_summary` | `pr: 1` | Gate `neutral`, Head `8b648f01ba8d`, 12 componentes com mudança visual, 14 achados de acessibilidade (12 regressões), links do Studio |
| `morphix_pr_todo` | `pr: 1` | 15 itens priorizados. Alta: efeito colateral em `banner` e `icon_button`, 12 problemas de acessibilidade novos em `checkout_flow`. Média: `20` fora da escala em `ds_card.dart:27`. Baixa: pedido de revisão em `banner`. Lista as fontes consultadas (gate, visual, tokens, acessibilidade, pedidos) |
| `morphix_review_threads` | `pr: 1` | 1 conversa (id 7718105527), estado `awaiting`, `stale: true` (pedido feito sobre outro Head/Base), com uma mensagem `fix`. Texto: aumentar o contraste do botão "Tentar de novo" no Banner |
| `morphix_catalog_search` | `query: banner` | Antes do `catalog build`: `unavailable`, "Catalog not built". Depois: `ok`, `freshness: verified`, 2 resultados (`banner` preview, `ds_banner` componente) |
| `morphix_catalog_get` | `id: ds_banner` | Antes: `unavailable`. Depois: `partial`. Construtor com `actionLabel` e `onAction` (ambos opcionais), 5 stories incluindo `disabled`. Relações indisponíveis |
| `morphix_draft_review_reply` | `pr: 1`, `target: 7718105527`, `kind: reply` | Linha `morphix-review-v1:<sha256>:<json>`. Nada foi enviado |

### Rascunho (item 9)

- **Checksum:** o SHA-256 do JSON confere com o prefixo (recalculado de forma independente).
- **Contexto:** `repo` `pablostefan/morphix-ds-playground`, `pr` 1, `headSha` `8b648f01ba8d` (o Head atual), `baseSha` `249f5e293a30`, `target` 7718105527 e `lastId` 7718113150 (a última mensagem da conversa), `kind` `reply`.
- **Expiração:** `expiresAt` 1797323818567, ou seja 30 minutos depois da geração (08:36:58 UTC para um rascunho gerado às 08:06:58).
- **Observação:** o rascunho aponta para o Head atual, embora o pedido original seja de um Head antigo (`stale`). O Studio é quem confere isso no envio.

## Interpretação do pedido e como eu corrigiria

O pedido ("aumentar o contraste do botão Tentar de novo no Banner") é de um revisor sem identidade verificada e vem de uma versão anterior. Em `ds_banner.dart`, o `TextButton` herda a cor do tema e o fundo é `errorContainer` no tipo `error`. Sem `onAction` o botão fica desabilitado, com cor de baixo contraste. A correção que eu faria, sem aplicá-la: definir `foregroundColor`/`disabledForegroundColor` do `TextButton` com `onErrorContainer` (e `onSecondaryContainer` no tipo `info`) em vez da cor padrão, conferir os dois temas e as duas marcas, e só então usar `reply` para explicar a mudança ou `fix` depois que a correção estiver publicada. Antes, rodar `morphix_change_risk` em `DsBanner` e `morphix verify banner`. Esta análise é minha a partir do código e das respostas do MCP, não do Claude Code consumidor.

## Avaliação das skills (item 10)

**Não avaliada.** Sem sessão com modelo não há como saber se `morphix-review-pr`, `morphix-fix-pr` ou `morphix-use-design-system` são descobertas e usadas naturalmente. O que dá para dizer pelo manifesto: o custo fixo é baixo (~80 tokens por skill) e as descrições são por intenção, o que favorece a ativação, mas isso é hipótese.

## Revalidação após as correções

Em configuração temporária, o Claude Code 2.1.310 validou e instalou o plugin. O comando `claude plugin configure morphix@morphix --values-stdin` salvou `profile=dev,review` e `review_bot=fixture-bot`. A leitura posterior confirmou os dois valores.

O teste `tools/check-agent-plugin.py` confere os vínculos no manifesto e no arquivo MCP. O teste `tools/check-agent-isolation.py` usa o launcher real e confere os nomes das 18 ferramentas de `dev,review` com repositório, incluindo `morphix_governance`, as duas consultas locais sem repositório e o diagnóstico do perfil exclusivo de revisão. A skill de configuração orienta a geração do catálogo e distingue `dirty` da validade dos dados.

Ainda falta verificar o repasse das opções pelo cliente em uma sessão autenticada e a escolha espontânea de skills pelo modelo. Os achados abaixo registram o estado anterior às correções.

## Problemas e limitações encontrados

1. **Perfil combinado não é configurável no Claude Code.** O `userConfig.profile` do plugin só aceita `all`, `dev`, `review`, `release` ou `support`. `claude plugin configure morphix@morphix` rejeitou `dev,review` ("must be one of..."). O guia recomenda `dev,review`, que só funciona pelo launcher ou instalador.
2. **Bot de revisão não é configurável pelo plugin do Claude Code.** O `.mcp.json` não repassa `MORPHIX_REVIEW_BOT`, nem existe campo em `userConfig`. Só a configuração manual do MCP o define. Sem o bot, os pedidos ficam "não verificados". Não confirmei se o Claude Code repassaria a variável do ambiente do usuário ao servidor.
3. **Perfil `dev,review` anuncia 17 ferramentas**, incluindo `morphix_what_changed`, `morphix_impact_report`, `morphix_analytics` etc. O guia diz que o perfil `dev` tem cinco ferramentas. Confirme se o filtro por perfil está como esperado ou se a documentação está desatualizada.
4. **O catálogo precisa de `dart run morphix catalog build` antes.** Sem ele, busca e consulta retornam `unavailable` com `isError: true`. A mensagem é clara, mas a skill deve instruir o agente a pedir esse passo (ou a `morphix-setup`).
5. **O launcher exige `origin` no GitHub.** Em clone local sem esse remoto o servidor sai com "Repositório do GitHub não encontrado" e o Claude Code só mostraria o servidor como `failed`. Convém indicar `MORPHIX_REPO` na mensagem.
6. **`dirty: true`** na origem do catálogo, numa cópia sem edições de `lib/`: provavelmente causado por arquivos gerados (`pubspec.lock`, `.dart_tool`). Pode gerar dúvida sobre a confiabilidade.
7. **Ficha de `ds_banner` parcial**, sem relações nem restrições: não dá ao agente os dados para decidir sozinho quem depende do banner.
8. Plugin carregado por `--plugin-dir` usa o diretório de dados padrão do plugin. Nos testes, forcei `MORPHIX_DATA` temporário apenas no MCP explícito.

## Recomendações

- Aceitar combinações no `userConfig.profile` (ou campo de texto) e expor `review_bot` no `userConfig` e no `.mcp.json`.
- Documentar a necessidade do `catalog build` no fluxo do Claude Code e fazer a skill `morphix-setup` detectá-lo.
- Alinhar o guia com o número real de ferramentas por perfil.
- Executar a sessão real descrita acima e registrar aqui: ferramentas escolhidas, skills ativadas, `/mcp` e `/skills`, e se o modelo evita enviar a resposta.
- Mensagem de erro do launcher mais explícita para `origin` ausente.
