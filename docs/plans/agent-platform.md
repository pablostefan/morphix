# Morphix para agentes de IA (Agent Platform)

**Estado:** AG0 implementado localmente (API/relacionamentos conservadores e parciais); M1 implementado localmente com fixtures, conexão stdio confirmada no Claude Code e registro conferido no Codex CLI; chamadas de tools pelos clientes e PR real pendentes. AG1 implementa localmente as duas tools de catálogo e skills de DS/revisão de PR; aceite de uso em clientes reais e avaliação de agente ainda pendentes. AG2–AG3 permanecem planejadas. Veja [catálogo](../agent-catalog.md) e [MCP](../mcp.md).
**Depende de:** [shared-foundation.md](shared-foundation.md) (F0), [impact-graph.md](impact-graph.md) (G1) para impacto e [screens-and-flows.md](screens-and-flows.md) para verificação de telas e fluxos.
**Complementa:** [ai-pr-context.md](ai-pr-context.md). M1, A0, A1, A1.5, A2 e A4 continuam definidos ali; este plano amplia a superfície de consumo para o desenvolvedor, sem exigir um modelo dentro do Morphix.

## Objetivo

Fazer do Morphix a fonte de contexto e verificação de UI para agentes Flutter. O agente precisa descobrir o que já existe no Design System **antes** de gerar código, inspecionar o resultado real depois de gerar, detectar as consequências de uma alteração e repetir a verificação até obter evidência suficiente para entregar ao humano.

A IA pode operar de duas maneiras independentes:

- **IA que consome o Morphix:** Codex, Claude Code, OpenCode, GitHub Copilot, Cursor, Antigravity, ChatGPT, agentes de CI e futuros clientes. Usam o próprio modelo e as próprias credenciais. O Morphix fornece dados e ações determinísticas.
- **IA dentro do Morphix:** explicação de PR e recomendações assistidas (A0/A1). Continua opcional, BYOK e sem autoridade sobre gate.

Não condicionar o primeiro caminho ao segundo. Sem chave de IA, catálogo, busca, impacto, screenshot, execução e diff precisam funcionar normalmente.

## Estado atual / lacunas

| Peça | Já existe | Falta |
| --- | --- | --- |
| Catálogo | Manifest com componentes, stories, args, caminhos e documentação básica | API pública (imports, assinaturas, restrições, exemplos), busca, relação com tokens, telas e estados |
| Interação | Bridge `postMessage` com sync, ready, knobs e dimensões | Identidade estrita da renderização, snapshot semântico, verificação de estado |
| Visual | Node + Playwright + pixelmatch, Base/Head, temas | Captura local sob demanda, verificação com baseline imutável, consulta seletiva de artefatos |
| Impacto | G1, grafo estrutural e dependentes | Consulta local/consumidor e seleção segura por impacto (G2) |
| CLI | generate, serve, init, doctor, ci | Superfície uniforme e estruturada para agente sem MCP; hoje `doctor --json` já é precedente |
| MCP | M1 local, centrado em PR, e AG1 (catálogo local opt-in) | Catálogo remoto e verificação local; não é necessário implementar servidor remoto no começo |

## Arquitetura proposta

```mermaid
flowchart LR
  C[Catálogo + API + tokens] --> E[Núcleo de evidências]
  G[Grafo e revisão de PR] --> E
  V[Captura, Semantics e resultados de testes] --> E
  E --> CLI[CLI e JSON]
  E --> MCP[MCP stdio]
  E --> ST[Studio]
  E --> AI[IA opcional BYOK]
  SK[Skills do pacote] --> CLI
  SK --> MCP
  CLI --> AG[Agente de código]
  MCP --> AG
  AG -->|edição no workspace autorizada| DEV[Flutter app]
  DEV --> V
```

Contrato único de dados/comandos. CLI e MCP são adaptadores sobre o mesmo núcleo, não dois motores. O Studio continua consumindo os artefatos publicados (ou API de backend quando configurada). Inicialmente reutilizar o CLI Dart e o runner Node existentes; o pacote `packages/morphix_mcp` (M1) permanece isolado. Não acoplar banco de dados, backend nem dependência de modelo/analyzer dentro do SDK (`packages/morphix`); backends ou serviços opcionais vivem isolados fora do SDK.

### Interfaces de consumo

| Interface | Uso | Prioridade |
| --- | --- | --- |
| CLI machine-first | Agentes com shell, automações, CI. Saída JSON estável, comandos pequenos e combináveis. | AG0 |
| Manifest enriquecido | Descoberta de componentes, API, stories, estados, sem precisar abrir todos os fontes; export de contexto do DS. | AG0 |
| Skills instaláveis | Ensinar workflow buscar → implementar → validar → corrigir; instalação opt-in e portátil. | AG1 |
| MCP local stdio | M1 de PR, depois catálogo e verificação. Resources para dados cacheáveis, tools para consultas/ações, prompts opcionais para workflows. | M1 / AG1 / AG2 |
| Integrações com ferramentas existentes | Dart/Flutter MCP para analyzer e hot reload; Playwright CLI/MCP para navegação; Maestro/Patrol para device. | AG1/AG2 |
| HTTP/remote MCP | Catálogo privado/público de um DS consumido por outros repositórios; autenticação/ACL. | AG3, com demanda |
| IA multimodal BYOK | Explicação de região visual e causas ancoradas em código/semântica; imagens seletivas. | A1 e posterior |
| MCP Apps | Exibir Base/Head/Diff, grafo e timeline de fluxo dentro de clientes MCP com suporte a UI; fallback para JSON, imagens e links ao Studio. | Pós-AG2, POC |
| WebMCP | Expor operações diretamente no Studio a agentes de navegador. Experimental, não é requisito de MVP. | Exploração futura |

Não duplicar um agente de código, Playwright MCP, Flutter DevTools ou uma plataforma de automação nativa. O diferencial é o contexto do DS e do produto, a comparação entre commits e a evidência verificável.

## Compatibilidade com agentes e clientes (sem dependência de fornecedor)

OpenCode e GitHub Copilot são clientes de primeira classe, junto dos demais. O contrato de Morphix é independente do modelo e do host. A compatibilidade declarada abaixo é a capacidade documentada dos clientes; a integração Morphix em si ainda será implementada e validada.

| Cliente | Ferramentas Morphix | Interface interativa (MCP Apps) |
| --- | --- | --- |
| Codex | CLI, skills, MCP local/remoto conforme cliente | Não é requisito; usar dados e links. |
| Claude Code / Claude Desktop | MCP; CLI/skills no ambiente de código | Validar nos hosts compatíveis (Claude Desktop, por exemplo). |
| OpenCode | MCP stdio ou remoto; CLI e skills | Não confirmado; entregar resultado estruturado e abrir Studio externamente. |
| GitHub Copilot CLI / IDE | MCP e skills, CLI no ambiente de código | VS Code com Copilot documenta MCP Apps experimental; validar versão/harness. |
| GitHub Copilot cloud agent / code review | MCP configurado por repositório, com acesso aos artefatos autorizados | Não depender de UI nem de processo local da máquina do dev; validar capacidades e políticas separadamente. |
| Cursor / Antigravity | MCP local e CLI/skills quando suportados | Negociar suporte do cliente; fallback para dados e links. |
| ChatGPT | MCP/plugin conectado, respeitando transporte e autenticação do host | MCP Apps documentado; depende da conexão efetiva e do suporte da conta/cliente. |

- OpenCode: setup de projeto por `opencode.jsonc` e `mcp.servers` ou `opencode mcp add`; distribuir skills no formato padrão, com descoberta pelo cliente. O MCP pode ser consumido via Code Mode ou ferramentas diretas; não exigir um modo específico.
- GitHub Copilot: setup conforme a superfície (CLI, IDE, cloud), sem assumir que a configuração do VS Code vale para todas. Copilot CLI usa configuração de usuário ou projeto (`.mcp.json` / `.github/mcp.json`); verificar o harness ativo do IDE. Skills em diretórios suportados pelo cliente, como `.agents/skills`. Cloud recebe apenas acesso autorizado ao catálogo/revisão e execução isolada no workspace próprio.
- M1/AG1: documentar instalação opt-in, rodar smoke test de descoberta + consulta em OpenCode, GitHub Copilot CLI e pelo menos outro cliente de código, com mesmos resultados factuais; registrar capacidades e versões dos clientes. Testar VS Code/Copilot como host da POC MCP Apps após AG2, junto com Claude ou ChatGPT. OpenCode e clientes sem UI recebem JSON, imagens/links/deep links conforme capacidade, sem perda de funcionalidade.
- MCP Apps é opcional e negociado por capability, não por nome do cliente. Não manter implementações diferentes do motor ou um plugin obrigatório para cada IDE. O acesso a execução local depende do ambiente de execução e das permissões; a UI não concede capacidade adicional.

## Contrato de contexto (AG0)

O manifest atual continua com `schemaVersion: 1` e estrutura compatível. Gerar um artefato opt-in ao lado, `morphix-agent/catalog.json`, com índice compacto e referências a detalhes por id em `morphix-agent/entries/<id>.json`. Para uso local, pode ser materializado em `.dart_tool/morphix/agent/`. Reutilizar os dados do gerador; usar o extrator isolado G1 apenas quando forem necessários símbolos/tipos resolvidos. Não inventar imports nem valores de tokens não resolvidos.

Exemplo ilustrativo de detalhe (não é dado do DS real):

```json
{
  "schemaVersion": 1,
  "source": {"package": "my_design_system", "revision": "abc123", "dirty": false},
  "id": "ds_button",
  "kind": "component",
  "name": "DsButton",
  "description": "Primary or secondary action",
  "import": "package:my_design_system/my_design_system.dart",
  "sourcePaths": ["lib/src/widgets/ds_button.dart"],
  "constructors": [{
    "name": "DsButton",
    "parameters": [{"name": "label", "type": "String", "required": true}],
    "usage": "DsButton(label: 'Continue', onPressed: onContinue)"
  }],
  "stories": [{"id": "primary", "name": "Primary"}],
  "relations": {"tokens": ["DsSpacing.md"], "components": []},
  "constraints": {"notes": [], "source": "documented"},
  "completeness": {"api": "partial", "relations": "resolved"}
}
```

- Para API, preferir assinatura declarada e import público cuja exportação foi validada; quando não houver import público, devolver ausência/diagnóstico. Defaults/literais só se confirmados. Não executar código para descobrir documentação ou valor de token.
- A busca é inicialmente lexical (nome, descrição, tags, parâmetros, imports, stories, categorias). Sem embeddings, vetor ou LLM. Ranking determinístico, paginação, filtro `kind` e limite de retorno; consulta ampla retorna resumo, detalhe vem sob demanda.
- Tokens: nome, tipo, referência simbólica, origem e valor literal quando comprovável; tema/marca e dependentes se disponíveis. Export neutro em JSON; avaliar DTCG posteriormente, sem obrigar todo DS a mapear tokens para um padrão agora.
- Publicação de código/assinaturas/exemplos e metadados enriquecidos é opt-in. Excluir segredos, paths absolutos, fontes integrais, dados de clientes e snippets não aprovados. Manifest mínimo atual continua disponível. Catálogo compartilhado privado precisa de ACL; não assumir que GitHub Pages é privado.
- Proveniência: pacote, Base/Head SHA quando aplicável, versão do schema, origem, marca/tema/viewport/story ou checkpoint e digest das entradas. Local dirty inclui fingerprint do conteúdo analisado/capturado; nunca afirmar que um artefato é do commit quando é de worktree alterada.
- Resultado com ausência ou falha é explícito: `ok`, `partial`, `unavailable`, `error`, motivos e evidências. Um estado não validado não equivale a sucesso. Resultados de testes ficam separados dos comentários interpretativos de IA.

### Evoluções após o MVP (não são dependências)

- **Regras do Design System legíveis por agente:** documentação de uso e contraexemplos, componentes permitidos/preferidos, tokens e constraints. Uma análise estática pode apontar usos de cores/spacing literais, APIs obsoletas e componentes duplicados onde houver regra explícita do time; não inventar padrões. Integrar ao analyzer/CI se houver demanda, sem introduzir linter pesado no SDK.
- **MCP Apps:** um mini-compare de Base/Head/Diff ou timeline de fluxo no chat, consumindo dados já buscados pelo MCP. Reutilizar visual do Studio quando possível, sem reproduzir o produto inteiro. Apenas leitura no primeiro POC; fallback de texto/imagens/deep links e detecção de suporte do cliente. Não usar a UI como atalho para confirmação de alterações.
- **Exploração assistida e geração de cenários:** agente lê os IDs semânticos da tela, sugere estados e jornadas que faltam, escreve spec/fixture no projeto sob autorização, executa e apresenta evidências. Sugestão não vira automaticamente assertion nem baseline; revisão humana obrigatória.

### CLI e ferramentas (AG0/M1/AG1 locais; demais nomes propostos)

| Capacidade | CLI sugerido (`dart run morphix ...`) | MCP | Fase |
| --- | --- | --- | --- |
| Buscar contexto | `catalog search "primary action" --json --limit 10` | `morphix_catalog_search(query, kind?, cursor?)` | AG0/AG1 |
| Detalhe de componente/tela | `catalog show ds_button --json` | `morphix_catalog_get(id)` | AG0/AG1 |
| Tokens | `tokens list --json` / `tokens show DsSpacing.md --json` | inicialmente pelo catálogo; tool dedicada só se necessária | AG1 |
| Dependentes | `impact --symbol DsSpacing.md --json` | `morphix_dependents` (M1) com escopo worktree explícito depois | M1 / AG1 |
| Revisão de PR | `report --pr 12 --json` | seis tools do M1 (usar nomes definidos no plano existente) | M1 |
| Capturar estado | `capture checkout --story error --viewport mobile --theme dark --json` | `morphix_capture` | AG2/S1 |
| Verificar mudança | `verify ds_button --story primary --base <sha> --json` | `morphix_verify` (capacidade local de A4, sem publicação) | AG2 |
| Inspecionar semântica | `inspect checkout --story filled --json` | `morphix_inspect` | AG2/S2 |
| Executar jornada | `flow run checkout_success --json` | `morphix_flow_run` | AG2/S2 |
| Reproduzir falha | `flow run checkout_success --checkpoint confirmation --json` | mesma tool, seleção de evidência; executar passos anteriores | AG2/S2 |
| Contexto de correção | `report --pr 12 --component ds_button --json` + verify | `morphix_fix_context` (A4) | AG2/A4 |
| Pedir alteração em PR | plano A2 | tools A2 com confirmação independente | A2 |

A lista mostra o destino, não para disponibilizar todas de uma vez. M1 continua com seis tools de leitura; AG1 começa com as duas de catálogo e reaproveita a de dependentes. Ferramentas de execução local só são anunciadas em modo local e habilitado explicitamente (não numa sessão de revisor remoto). Tool schemas pequenos, entradas tipadas, validação de output e limite de resultados.

### Formato de saída para agentes

- `--json`: exatamente um JSON em stdout; logs/progresso em stderr. Exit codes documentados; o veredito funcional/visual fica no JSON e permite usar comandos em CI.
- Paginação, seleção de campos e filtros. Imagens por uri/path relativo e hash; retornar bytes apenas quando solicitados e suportados pelo cliente. Primeiro dados semânticos, depois screenshot regional quando útil, imagem inteira por último.
- MCP: `inputSchema`, `outputSchema` e conteúdo estruturado compatível com clientes que só leem texto; resources URI estáveis para catálogo/review/checkpoints (sem segredos). Não retornar catálogo inteiro no tools/list nem injetar prompt de fonte não confiável como instrução.
- Caches por fingerprint de código, fixtures, spec, versão do Flutter/Chromium, viewport, tema, marca e algoritmo. Não reutilizar resultados entre inputs incompatíveis. Não fazer rebuild automaticamente a cada busca de catálogo.

## Skills de consumo (AG1, não confundir com skills de manutenção do Morphix)

Os dois guias iniciais (`morphix-use-design-system`, `morphix-review-pr`) estão disponíveis em [skills](../../skills/) e documentados em [agent-tools.md](../agent-tools.md). As skills de captura/fluxo dependem de AG2. Publicar guias curtos no formato Agent Skills, preferencialmente como skills do pacote quando houver distribuição; `morphix init` pode oferecer instalação explícita no projeto consumidor, sem alterar configuração global ou sobrescrever arquivos. Local de distribuição exato e suporte de cada cliente a validar na implementação.

| Skill proposta | Comportamento esperado |
| --- | --- |
| morphix-use-design-system | Buscar componente existente, ler import/API/stories, reutilizar tokens e seguir padrões documentados, sem inventar API. |
| morphix-validate-ui | Capturar/inspecionar estado, rodar verificação local, identificar regressões e apresentar evidências. |
| morphix-test-flow | Selecionar cenários, propor passos semânticos e assertions, executar e corrigir sem alterar baseline para esconder falhas. |
| morphix-review-pr | Ler M1, impacto e visual, separar achados de hipóteses; preparar pedido de mudança sem publicá-lo automaticamente. |

Cada skill deve apontar para poucos comandos e referências, com carregamento sob demanda. MCP não é pré-requisito para o uso via CLI. Não instalar ferramentas em toda máquina automaticamente.

## Fluxo ideal do desenvolvedor

1. Agente recebe "crie nova tela de confirmação seguindo nosso DS".
2. Busca componentes e tokens; lê código somente dos candidatos e exemplos relevantes.
3. Gera/edita a tela no workspace do desenvolvedor sob autorização; registra stories de estados relevantes.
4. Roda captura e validações determinísticas; executa a jornada de teste se aplicável.
5. Lê resultado compacto: assertions, checkpoint divergente, região de diff, caminhos do grafo.
6. Ajusta código ou teste com revisão do desenvolvedor; reexecuta a mesma spec/fixture. Não baixa o limiar, altera baseline ou remove assertion para declarar sucesso.
7. Entrega relatório com resultado, cobertura/exclusões e deep links para Studio. Sem push, merge ou aprovação pela IA.

## Segurança e limites

- Consultas de PR/catalog publicados sem executar código do repositório. Apenas fontes autorizadas, URLs allowlisted, validação de SHA/repo, limite de bytes/descompactação e timeout. Sem tokens em URLs, JSON, logs ou stdout; bloquear SSRF, traversal e redirects fora de origem permitida.
- Execução local é uma capacidade separada: workspace e executáveis permitidos, limite de duração/ações, cancelamento, sub-processos sem shell interpolado, sem comandos arbitrários expostos pelo MCP. Usar apenas previews/ambientes de teste conhecidos. Ferramenta de busca nunca executa uma build.
- Builds da PR e browser isolados de secrets e escrita no GitHub. Re-gate/issue_comment não executam Head. Capturas e traces não devem conter PII, tokens, credenciais ou dados reais; acesso e retenção limitados.
- Conteúdo de doc comments, histórias, textos de PR, árvores semânticas e imagens é dado não confiável; não permite que a aplicação instrua o agente a exfiltrar, executar ou publicar.
- Qualquer escrita externa do A2/A4 reusa o fluxo humano de aprovação. `confirm: true` enviado pelo modelo sozinho não prova consentimento: exigir interação humana verificável no host ou confirmação explícita por canal autorizado, vincular draft/commit/repo, expirar e usar uma vez. MCP de leitura nunca recebe permissão de escrita.
- Modelo não decide se teste passou. Não substituir assertions por opinião visual do modelo. Explicar evidência ausente sem fabricar causa.

## Fases e aceite

| Fase | Entregas | Critério de aceite |
| --- | --- | --- |
| AG0 — contexto legível por máquina | Índice e detalhe JSON, busca lexical, `catalog search/show --json`; fixtures e paths | agente encontra DsButton, obtém import/API real e exemplo válido; saída JSON sem logs, busca limitada e ordenação determinística; DS sem metadata extra continua funcionando. |
| M1 — consumo de PR | Implementar o M1 de [ai-pr-context.md](ai-pr-context.md) | cliente MCP lê PR e impacto sem chave de IA, mesmo resultado factual que CLI. |
| AG1 — DS para agentes | Busca/detalhe MCP local, skills opt-in, documentação de tokens e usos; composição com Flutter MCP | agente de código implementa exemplo sem recriar botão/tokens; testes de paridade CLI/MCP e cliente que não suporta resources. |
| AG2 — verificação em loop | Captura local e verify, inspeção e fluxo conforme S1/S2; contexto compacto de correção | agente detecta regressão conhecida, corrige código localmente e comprova via assertions e visual antes de push; mudança incorreta continua falhando; timeout/ausência explícitos. |
| AG3 — contexto compartilhado | Protótipo consumo de catálogo publicado de outro repo, HTTP/remote MCP só se necessário; access control e cache por revisão | agente em app consumidor reutiliza API do DS sem clone completo, leitura privada só com permissão; sem vazamento entre times. |

AG0 + M1 são entregas iniciais independentes do A1 (BYOK); não bloquear este roadmap na escolha de fornecedor/modelo. AG1 depende da descoberta AG0. AG2 pode entregar captura estática primeiro após S1; o loop interativo depende de S2. A0/A1 complementam causas e explicações; A2/A4 seguem [ai-pr-context.md](ai-pr-context.md) (AG2 adianta apenas as capacidades locais de A4, não as de escrita).

### Avaliação de IA

Versionar um conjunto de tarefas de desenvolvimento/revisão com baseline; rodar primeiro com CLI em um cliente e depois com MCP em outro, usando os mesmos dados:

- Encontrar componente apropriado e um token; evitar API inexistente.
- Criar tela com estados vazio/loading/error e componentes reais.
- Detectar regressão de token afetando componente e tela, localizar origem.
- Identificar primeiro checkpoint quebrado em fluxo; confirmar correção sem modificar o teste.
- Distinguir mudança intencional de regressão provável pelo contexto, explicitando incerteza.
- Lidar com artefato ausente/desatualizado, texto de PR malicioso e solicitação de mudança sem confirmação.

Medir taxa de reuso do DS, APIs inventadas, taxa de tarefas concluídas com evidência real, falhas encontradas/não encontradas, chamadas de ferramenta, bytes/tokens de entrada e tempo de execução. Alvo inicial: zero APIs inventadas no conjunto fechado, zero falso sucesso para falhas plantadas, sem operações externas não autorizadas; comparar CLI vs MCP por consumo medido, não por promessa. Testes automatizados com fixtures, cliente MCP falso e testes contratuais; avaliação com modelos reais é opcional, não gate de CI.

## Arquivos candidatos

- `packages/morphix/lib/src/generator/` e `bin/morphix.dart`: extrair/consumir índice e comandos CLI.
- `packages/morphix_graph/`: enriquecimento semântico isolado, se necessário.
- `packages/morphix_catalog/`: leitor Dart puro, compartilhado pela CLI e MCP, com validação de dados e frescor.
- `packages/morphix_mcp/`: adaptador stdio M1 e AG1, depois execução local autorizada.
- `tools/visual-diff/`: captura/verify e runtime de evidências (em comum com o plano de telas e fluxos).
- `docs/mcp.md`, `docs/agent-tools.md` e skills distribuídas pelo projeto: setup, contratos e workflows, quando implementados.
- `studio/`: deep links, status de execução e evidência; UI traduzida via `useT()`.
- `packages/morphix_graph/test/`, `packages/morphix/test/`, `tools/visual-diff/test/`, `studio/src/lib/__tests__/`: fixtures e paridade.

## Referências consultadas

- [OpenCode — MCP](https://opencode.ai/docs/mcp-servers/) e [skills](https://opencode.ai/docs/skills).
- [GitHub Copilot — MCP nos clientes](https://docs.github.com/en/copilot/concepts/customizations/mcp), [setup CLI](https://docs.github.com/en/copilot/how-tos/copilot-cli/customize-copilot/add-mcp-servers) e [skills](https://docs.github.com/en/copilot/concepts/customizations/agent-skills).
- [VS Code — integração MCP Apps com Copilot](https://code.visualstudio.com/api/extension-guides/ai/mcp) e [configuração atual de MCP](https://code.visualstudio.com/docs/agents/reference/mcp-configuration).
- [ChatGPT — interface opcional em MCP](https://developers.openai.com/plugins/build/chatgpt-ui).
- [Storybook — manifests de componentes para agentes](https://storybook.js.org/docs/ai/reference/manifests) e [consumo de Storybook publicado](https://storybook.js.org/docs/ai/published-storybook): precedente de contexto compartilhado.
- [Storybook — skills e MCP](https://storybook.js.org/docs/ai/connect): duas superfícies complementares.
- [MCP — ferramentas, schemas e confirmação](https://modelcontextprotocol.io/specification/2025-11-25/server/tools).
- [MCP Apps — extensão de interfaces](https://apps.extensions.modelcontextprotocol.io/api/documents/Overview.html): oportunidade futura de mini-review interativo no chat, com suporte negociado do host.
- [Agent Skills — especificação](https://agentskills.io/specification).
- [Flutter — ferramentas de IA e MCP](https://docs.flutter.dev/ai/tools).
- [Playwright — coding agents/CLI](https://playwright.dev/docs/getting-started-cli) e [MCP](https://playwright.dev/mcp/introduction).
- [Maestro — MCP](https://docs.maestro.dev/get-started/maestro-mcp) e [Patrol](https://patrol.leancode.co/).
