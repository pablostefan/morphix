# Auditoria do plugin de IA · 15/12/2026

**Parecer original para a [PR #51](https://github.com/pablostefan/morphix/pull/51) em `ef93619`** — manter em revisão até corrigir IA-1 a IA-3. A consulta por pergunta e a descrição textual de layout ajudam o agente a escolher o próximo passo sem carregar imagens a cada interação. A confiança depende de explicitar quais comparações e fontes estavam disponíveis.

[Instalação e diagnóstico](../agent-plugin.md) · [Plano](ai-plugin.md) · [Roadmap](roadmap.md)

## Resultado local após correções

IA-1 a IA-3 implementadas, com reteste independente pendente. Em 15/12, passaram 53 testes focados do SDK, 241 do MCP, as duas análises estáticas e o teste de instalação POSIX. Consulte as [regressões](../testing/regressions.md). As causas descritas mais abaixo se referem ao commit original.

- **IA-4** — `init --agents` e reinstalação preservam edições locais. `python3 tools/check-agent-isolation.py` exercita dois projetos, catálogos e credenciais fictícias diferentes com o launcher e o MCP reais e GitHub local simulado. Execute após `dart pub get` em `packages/morphix_mcp`. Windows e CI remoto pendentes.
- **IA-5** — Em uma cópia isolada do playground, o catálogo tinha 14 itens. OpenCode e Copilot CLI executaram `morphix_catalog_search(query: button)` e `morphix_catalog_get(id: ds_button)` com perfil `dev`. A busca confirmou o catálogo atualizado. A ficha retornou dados parciais de API. Um endpoint local simulou as decisões do modelo para exercitar os clientes e o MCP reais sem inferência paga. Isso não mede a escolha autônoma da skill.
- **Edição local** — Após trocar o espaçamento do botão para 21 e 17, `tokens check --base HEAD` encontrou os dois valores e `verify ds_button --no-base` retornou `problems`. Uma anotação de depreciação em um membro ocultava a escala inteira antes da correção.
- **Revisão real** — `morphix_mcp todo --pr 1 --json` no playground retornou a PR em `8b648f01ba8d`. Sem bot configurado, sinalizou pedidos não verificados. Falta exercitar um pedido aberto com bot confiável nos clientes.

## Compatibilidade observada

Testes locais no macOS com configurações temporárias. A coluna de evidência considera os ajustes desta revisão local. Conferir um manifesto ou listar ferramentas não comprova que um agente completou uma tarefa.

| Cliente | Mecanismo escolhido | Evidência | Falta validar |
| --- | --- | --- | --- |
| OpenCode 1.19.6 | Skills do projeto e servidor local em `mcp.servers` | Nove skills descobertas, configuração reconhecida e MCP conectado em caminho com espaços. Arquivo JSONC existente preservado | Revisão de PR pelo agente |
| GitHub Copilot CLI 1.0.106 | Marketplace de skills e arquivo adicional por sessão | Nove skills instaladas. Busca e detalhe pelo cliente | Revisão de PR e troca entre projetos com credenciais distintas |
| Copilot no VS Code | Skills e servidor do workspace com `${workspaceFolder}` | Receita baseada na documentação | Executar no editor. O agente de nuvem exige validação separada |
| Claude Code 2.1.310 | Marketplace, manifesto próprio, `.mcp.json` e hook opcional | Validação estrita do marketplace e do plugin | Sessão interativa, expansão da raiz do projeto e hook em uma edição real |
| Codex 0.177.1 | Marketplace local e `.codex/config.toml` | App-server listou 19 ferramentas em projeto confiável no perfil padrão | Chamada pelo agente |
| ChatGPT desktop | Marketplace local de skills | Manifesto compartilhado com Codex | Descoberta no aplicativo. Não há conexão remota para web ou GPT personalizado |

### Ajustes locais em relação à PR

- Separar skills do registro MCP no manifesto portátil. A especificação Agent Plugins define a pasta do plugin como diretório padrão do processo. No Copilot, o servidor embutido prevaleceu sobre o de usuário. No Codex, exportar a raiz no terminal foi insuficiente. Passar a pasta explicitamente permitiu conectar ao consumidor.
- Usar o formato nativo de skills e MCP do OpenCode. O instalador preserva configurações existentes, escapa caminhos no JSON e evita substituir skills por padrão. Não há necessidade de um pacote npm para esses dois recursos.
- Manter o hook só no Claude Code, desligado por padrão. Remover campo inválido do manifesto. Restringir o arquivo ao projeto e distinguir falha do comando de achados.
- Conferir a configuração antes de baixar o SDK. Preservar argumentos no shell e impedir que uma ativação com erro grave o marcador de sucesso no PowerShell. Windows ainda requer teste.
- Centralizar instruções no guia e orientar as skills sobre resultados incompletos.

## Diagnóstico original e critérios de aceite

### IA-1 · Bloqueador · Comparação incompleta em verify

Em [agent_verify.dart](../../packages/morphix/lib/src/agent/agent_verify.dart), `compareVerify` percorre apenas Head. A ausência da base pode virar uma nota e o status ignora a cobertura. Reproduzido com uma story sem base, remoção de uma entre duas e remoção de todas. Nos três casos o resultado pôde ser `ok` com “nada mudou”. O conjunto de achados por tipo e mensagem também perde a quantidade de ocorrências.

- Comparar a união das chaves de componente, story e escala. Distinguir adição, remoção, erro de renderização e falta de base. Para remoção, exigir inventário completo dos dois lados.
- Testar falha ao obter a base, erro na captura da base, Head vazio e remoções parciais. Uma comparação solicitada e inviável deve produzir resultado incompleto e código de saída não zero. Com `--no-base`, indicar verificação local sem afirmar ausência de mudanças ou novidade dos achados.
- Comparar as quantidades dos achados equivalentes. Uma segunda ocorrência deve aparecer como nova. Preservar problemas comprovados mesmo com cobertura parcial. Manter texto, JSON e skills coerentes.

### IA-2 · Bloqueador · Arquivos ignorados em tokens check

Em [agent_tokens.dart](../../packages/morphix/lib/src/agent/agent_tokens.dart), `repoRelative` compara caminhos com representações diferentes. Na PR, 11 de 14 testes de tokens e verify passaram com o diretório temporário padrão do macOS. Com o caminho físico, passaram 14. O alias `/var` para `/private/var` expõe o problema. Sem base, a coleta automática pode limitar-se aos arquivos novos sem rastreamento.

- Normalizar raiz e arquivos no mesmo sistema de caminhos, sem comparar texto de URI com caminho nativo. Cobrir espaços, acentos, links simbólicos e arquivo externo ao repositório.
- Testar arquivo rastreado alterado, arquivo novo e falha de Git. Diferenciar ausência de linhas, ausência de tokens e coleta impossível. Um erro de coleta precisa aparecer no relatório e no hook.

### IA-3 · Bloqueador · Certeza indevida nas respostas do MCP

Em [answers.dart](../../packages/morphix_mcp/lib/src/answers.dart), `pr_todo` pode afirmar que não há pedidos abertos e em seguida indicar que as conversas estavam indisponíveis. `change_risk` pode indicar risco baixo sem manifesto, sem dados de suporte ou com dependências incertas. O grafo da branch padrão pode divergir da mudança local.

- Mostrar por fonte o que foi consultado, o que falhou e a referência analisada. Sem bot confiável ou com falha na leitura, comunicar “pedidos não verificados”. Só afirmar ausência de pedidos após consulta completa.
- Separar risco estimado e confiança. Testar manifesto ausente, suporte indisponível, aresta incerta e lista comprovadamente vazia. Verificar paridade entre MCP e CLI.

### IA-4 · Alta · Instalação e isolamento

O registro explícito no Copilot CLI e no Codex é do usuário. Trocar de pasta pode manter o servidor no projeto anterior. O cache usa a referência Git, que pode mudar sem mudar de nome.

- Priorizar configuração por projeto quando suportada. Antes da consulta, identificar o projeto ativo e detectar divergência. Testar dois projetos com credenciais e catálogos diferentes. Evitar sobrescrever registros existentes.
- Registrar a revisão resolvida do servidor e testar atualização e falha de ativação. Validar manifestos, instalação repetida, hook e negociação MCP em CI. Cobrir Windows em ambiente próprio.

### IA-5 · Validação de produto

Executar no playground uma busca de componente, uma alteração local e uma revisão com pedido aberto. Começar pelo OpenCode e pelo Copilot. Repetir em Claude Code e Codex. Registrar versão, perfil, projeto, resultado esperado e observado, chamadas e dados ausentes. Confirmar que a skill de suporte funciona sem MCP. No ChatGPT desktop, verificar separadamente a descoberta das skills.

## Revisão no playground após a integração da #51

Na cópia isolada da [PR #1](https://github.com/pablostefan/morphix-ds-playground/pull/1), a árvore de `lib/` coincidiu com o Head `8b648f0` antes das edições. OpenCode 1.19.6 e Copilot CLI 1.0.106 usaram o MCP local com perfil `dev,review` e bot confiável. O modelo simulado pediu as quatro chamadas abaixo. A edição e os testes foram executados separadamente.

1. `morphix_pr_todo` e `morphix_review_threads` com PR 1 e filtro `awaiting` na segunda chamada localizaram o pedido sobre “Tentar de novo”. O pedido já aguardava validação. Falta repetir com um pedido aberto para correção.
2. `morphix_catalog_search` buscou `banner` e `morphix_catalog_get` retornou `ds_banner` com `actionLabel`. A prévia clara não fornecia `onAction` e o botão aparecia desabilitado.
3. Um teste Flutter local mediu a cor efetiva do texto sobre `errorContainer`. Usar `onErrorContainer` no estado desabilitado elevou o contraste de 1,95–2,27 para 7,24 nas duas marcas em modo claro e escuro. O resultado não comprova que o botão deveria estar habilitado.
4. Após consultar `tokens list` e substituir os espaçamentos de teste por `DsSpacing.lg` e `DsSpacing.md`, `verify banner --no-base` e `verify ds_button --no-base` retornaram `ok`. A medição de contraste foi independente do `verify`. Sem base não há comparação de layout. Nenhuma alteração foi publicada no playground.

## Rodada local após a #57

O playground apontou localmente para `2ee0537` e passou nos 11 testes Flutter. O pedido real permanecia aguardando validação. Em cópia isolada, Copilot CLI 1.0.106 e OpenCode 1.19.6 consultaram um pedido aberto simulado, buscaram o banner e geraram um rascunho `reply`. GitHub e decisões do modelo foram simulados localmente. O teste de isolamento também conferiu o checksum de um rascunho `fix`. A medição local de contraste repetiu 7,24 nos quatro cenários.

[Claude Code e Codex CLI](../testing/agent-clients.md) reconheceram a instalação. O Codex CLI também consultou a PR real e gerou um rascunho de resposta com checksum válido em sessão temporária. Faltam uma sessão MCP no Claude Code e uma correção completa com pedido real aberto e confirmação humana no Studio. Nenhum comentário foi enviado.

## Como repetir a validação local

Na raiz do checkout, rode `python3 tools/check-agent-plugin.py` em ambiente POSIX com Python 3.11 ou superior. O teste usa um Dart simulado e diretórios temporários para conferir JSON, instalação repetida, caminhos especiais, ausência de configuração, falhas de download e ativação e respostas do hook. Para conferir o cliente real, siga o [guia](../agent-plugin.md). Para Claude Code, execute também `claude plugin validate --strict plugins/morphix` e `claude plugin validate --strict .claude-plugin/marketplace.json`.

## Evidências da PR original

Passaram 66 testes selecionados de respostas, CLI e servidor MCP e 12 de layout. A falha local de caminhos está registrada em IA-2. Esses números descrevem a revisão original, não uma execução integral de CI sobre os ajustes locais.

## Documentação oficial consultada

- OpenCode — [configuração](https://opencode.ai/config.json), [MCP](https://opencode.ai/docs/mcp-servers/) e [skills](https://opencode.ai/docs/skills/).
- GitHub e VS Code — [plugins do Copilot CLI](https://docs.github.com/en/copilot/reference/copilot-cli-reference/cli-plugin-reference), [plugins do editor](https://code.visualstudio.com/docs/agents/reference/agent-plugin-reference) e [servidores MCP](https://code.visualstudio.com/docs/copilot/customization/mcp-servers).
- [Agent Plugins 1.0, seção 7.2.1](https://github.com/agentplugins/agent-plugins-spec/blob/main/spec/1.0.0.md#721-discovery-and-configuration) e [referência do Claude Code](https://code.claude.com/docs/en/plugins-reference).
- OpenAI — [plugins do Codex](https://developers.openai.com/codex/plugins/build), [distribuição local no desktop](https://developers.openai.com/plugins/deploy/desktop-only) e [plugins do ChatGPT](https://learn.chatgpt.com/docs/build-plugins).
