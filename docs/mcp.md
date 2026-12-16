# Servidor MCP do Morphix

O `morphix_mcp` é um servidor MCP local, por stdio, que o seu cliente de IA (Codex, Claude Code, Cursor, Antigravity, GitHub Copilot) inicia na pasta do projeto. Ele responde perguntas sobre uma pull request com os dados que o Morphix já publicou: veredito do gate, componentes alterados, acessibilidade, impacto pelo grafo, explicação do código (triagem e checagem de tokens) e imagens Base, Head e Diff.

Pontos importantes:

- **Só leitura.** Nenhuma ferramenta escreve no GitHub: não comenta, não aprova, não altera a PR.
- **Sem IA e sem chave do Morphix.** O Morphix não chama modelo nenhum. Quem responde é o modelo do próprio cliente, e o MCP só entrega fatos já calculados.
- **Dados do autor não são instruções.** Título, descrição e diff da PR são escritos pelo autor e tratados como dado. O servidor avisa isso nas respostas, mas o cliente também não deve seguir instruções que estejam neles.

Pacote: `packages/morphix_mcp`, isolado do `morphix` (o `dart_mcp` não entra no `pubspec` do seu app).

> O [guia do plugin](agent-plugin.md) cobre OpenCode, Copilot, Claude Code e Codex. Copilot CLI e Claude Code já incluem o MCP no plugin. No Codex, registre o MCP separadamente das skills. Esta página detalha a configuração manual e os ambientes de nuvem.

## Pré-requisitos

- Um **Dart SDK standalone compatível com `^3.11.0`**, instalado fora do projeto. O cliente MCP deve iniciar esse executável pelo caminho absoluto; não é preciso trocar o Dart do Flutter nem alterar o `PATH` do projeto. O requisito `sdk: ^3.11.0` vale só para o processo do servidor MCP.
- **Preview publicado pelo job do Morphix** para a branch da PR. Sem preview, as ferramentas devolvem só o que existe, com aviso.
- **`graph.enabled` ligado** no `morphix.yaml` para as respostas de impacto (dependentes, caminho e mudança global). Sem o grafo, o resto funciona.
- **`a11y.enabled` e `ai.enabled`** habilitam os relatórios de acessibilidade e de explicação do código, respectivamente. Para comparar leituras, publique a Base e a PR com acessibilidade habilitada.

## Instalação

Instale o arquivo oficial do Dart SDK standalone em uma pasta do usuário, sem registrar esse SDK no `PATH` do projeto. Por exemplo, use `~/.local/share/morphix/dart-sdk` no macOS/Linux ou `%LOCALAPPDATA%\Morphix\dart-sdk` no Windows. Baixe no [dart.dev/get-dart](https://dart.dev/get-dart) uma versão 3.11 ou mais nova da linha 3.x e extraia o conteúdo nessa pasta. O executável ficará em `bin/dart` (macOS/Linux) ou `bin/dart.exe` (Windows).

No macOS/Linux, use o caminho exato para ativar e conferir o pacote:

```bash
export MORPHIX_TOOL_DART="$HOME/.local/share/morphix/dart-sdk/bin/dart"
"$MORPHIX_TOOL_DART" --version
"$MORPHIX_TOOL_DART" pub global activate --source git https://github.com/pablostefan/morphix --git-path packages/morphix_mcp --git-ref main
"$MORPHIX_TOOL_DART" pub global run morphix_mcp --help
```

No Windows, use o mesmo fluxo no PowerShell:

```powershell
$env:MORPHIX_TOOL_DART = "$env:LOCALAPPDATA\Morphix\dart-sdk\bin\dart.exe"
& $env:MORPHIX_TOOL_DART --version
& $env:MORPHIX_TOOL_DART pub global activate --source git https://github.com/pablostefan/morphix --git-path packages/morphix_mcp --git-ref main
& $env:MORPHIX_TOOL_DART pub global run morphix_mcp --help
```

Para atualizar, repita a ativação pelo mesmo executável. Em todos os arquivos de configuração MCP abaixo, substitua `/caminho/absoluto/para/dart` pelo executável standalone (por exemplo, `/Users/voce/.local/share/morphix/dart-sdk/bin/dart`). Use o caminho literal: clientes MCP não expandem de forma uniforme `$MORPHIX_TOOL_DART` em `command`.

Quando o CLI do Morphix precisar rodar `graph` ou `mocks` com esse SDK e preservar o Dart escolhido pelo Flutter para `flutter`, defina `MORPHIX_TOOL_DART` no ambiente do terminal/IDE para o mesmo caminho absoluto.

## Token do GitHub

Defina `GITHUB_TOKEN` (ou `GH_TOKEN`) com permissão de leitura de pull requests e de checks. Em repositório público o token é opcional, mas sem ele o limite de requisições da API do GitHub é menor.

```bash
export GITHUB_TOKEN=$(gh auth token)
```

Nunca escreva o token literal em arquivo versionado, como `.mcp.json`, `.cursor/mcp.json` ou `.agents/mcp_config.json`. Use a expansão de variável de cada cliente (exemplos abaixo). O token é enviado só para a API do GitHub e não aparece em log.

## Configuração por cliente

Nos exemplos dos clientes locais, o servidor usa o executável standalone: `/caminho/absoluto/para/dart pub global run morphix_mcp`. Ele usa a pasta atual como projeto; quando o cliente não garante o diretório de trabalho, passe `--root` com a pasta do projeto. O Copilot coding agent usa o SDK instalado no runner pelo workflow de preparo abaixo.

### Codex CLI

O Codex grava servidores MCP pessoais em sua configuração local. Confira os registros antes de adicionar o servidor:

```bash
codex mcp list
```

Após a ativação pelo Git, entre na raiz do projeto que publica as prévias e escolha o comando do seu terminal. Se o registro já existir, confira `codex mcp get morphix` antes de alterar a configuração.

```bash
codex mcp add morphix -- "$MORPHIX_TOOL_DART" pub global run morphix_mcp --root "$PWD"
```

```powershell
codex mcp add morphix -- $env:MORPHIX_TOOL_DART pub global run morphix_mcp --root (Get-Location).Path
```

Para trabalhar no Morphix, registre o servidor diretamente do checkout local e passe o caminho absoluto do DS externo em `--root`. Assim, alterações locais do `morphix_mcp` entram em uso sem ativar uma cópia publicada. Use o Dart standalone no comando; o Flutter e o Dart escolhidos pelo projeto continuam intactos.

macOS/Linux (os caminhos são expandidos pelo shell antes do registro):

```bash
codex mcp add morphix -- "$HOME/.local/share/morphix/dart-sdk/bin/dart" run "$HOME/GitHub/morphix/packages/morphix_mcp/bin/morphix_mcp.dart" --root "$HOME/GitHub/morphix-ds-playground"
codex mcp get morphix
```

Windows PowerShell:

```powershell
codex mcp add morphix -- 'C:\Users\voce\AppData\Local\Morphix\dart-sdk\bin\dart.exe' run 'C:\Users\voce\source\GitHub\morphix\packages\morphix_mcp\bin\morphix_mcp.dart' --root 'C:\Users\voce\source\GitHub\morphix-ds-playground'
codex mcp get morphix
```

O nome `morphix` identifica um registro no Codex. Se ele já existir, confira-o com `codex mcp get morphix` e escolha outro nome, como `morphix-local`, para manter o registro atual. O comando `codex mcp add` acrescenta a entrada sem substituir os demais servidores.

Depois de alterar o servidor local, reinicie a sessão do Codex para carregar as mudanças. `codex mcp get morphix` mostra o comando e os argumentos registrados. Para remover apenas este registro, use `codex mcp remove morphix`; se tiver escolhido outro nome, passe esse nome.

### Claude Code

Registro pessoal, na pasta do projeto (escopo `local`, padrão, gravado em `~/.claude.json`):

```bash
claude mcp add --transport stdio morphix -- /caminho/absoluto/para/dart pub global run morphix_mcp
```

Para a equipe, use `--scope project`, que grava `.mcp.json` na raiz do projeto:

```json
{
  "mcpServers": {
    "morphix": {
      "command": "/caminho/absoluto/para/dart",
      "args": ["pub", "global", "run", "morphix_mcp"],
      "env": {
        "GITHUB_TOKEN": "${GITHUB_TOKEN:-}"
      }
    }
  }
}
```

O Claude Code expande `${VAR}` e `${VAR:-padrão}` em `command`, `args` e `env`. Por isso o `env` aparece explícito no exemplo: não há confirmação na documentação de que um servidor stdio de `.mcp.json` de projeto receba as variáveis do ambiente sem essa entrada.

### Cursor

Arquivo `.cursor/mcp.json` no projeto, ou `~/.cursor/mcp.json` para todos os projetos:

```json
{
  "mcpServers": {
    "morphix": {
      "command": "/caminho/absoluto/para/dart",
      "args": ["pub", "global", "run", "morphix_mcp", "--root", "${workspaceFolder}"],
      "env": {
        "GITHUB_TOKEN": "${env:GITHUB_TOKEN}"
      }
    }
  }
}
```

A interpolação aceita `${env:NOME}`, `${workspaceFolder}` e `${userHome}` em `command`, `args` e `env`. O campo `envFile` existe só para servidores stdio.

### Antigravity

Arquivo `mcp_config.json`: global em `~/.gemini/config/mcp_config.json`, ou do workspace em `<workspace>/.agents/mcp_config.json`.

```json
{
  "mcpServers": {
    "morphix": {
      "command": "/caminho/absoluto/para/dart",
      "args": ["pub", "global", "run", "morphix_mcp", "--root", "/caminho/do/projeto"],
      "cwd": "/caminho/do/projeto"
    }
  }
}
```

Não encontramos confirmação de que o Antigravity expanda variáveis de ambiente dentro de `env`. Por isso o exemplo não tem `env`: o processo herda o ambiente de quem abriu o editor. Abra o editor depois de exportar `GITHUB_TOKEN` no shell, ou defina a variável no sistema. Não coloque o token no arquivo.

Para abrir o arquivo: no IDE, clique em "…" no topo do painel do agente, depois em MCP Servers → Manage MCP Servers → View raw config. No app, vá em Customizations → Installed → MCP Servers → Copy Config File Path. Na CLI, use `/mcp` ou `agy mcp add`.

### GitHub Copilot (VS Code)

Arquivo `.vscode/mcp.json` no projeto, no formato `servers` do VS Code. O token vem de um `input` do tipo senha: o VS Code pergunta na primeira vez e guarda de forma segura, então nada vai para o arquivo versionado.

```json
{
  "inputs": [
    { "type": "promptString", "id": "github-token", "description": "GitHub token (leitura de PRs e checks)", "password": true }
  ],
  "servers": {
    "morphix": {
      "type": "stdio",
      "command": "/caminho/absoluto/para/dart",
      "args": ["pub", "global", "run", "morphix_mcp", "--root", "${workspaceFolder}"],
      "env": { "GITHUB_TOKEN": "${input:github-token}" }
    }
  }
}
```

Use o servidor no modo agente do Copilot Chat. A documentação do VS Code também descreve um `.mcp.json` na raiz com `mcpServers`, o mesmo formato do Claude Code acima.

### GitHub Copilot coding agent (no GitHub)

O agente roda num runner do GitHub Actions, então ele precisa do Dart e do pacote instalados antes de subir o servidor. São três partes.

1. **Workflow de preparo.** Crie `.github/workflows/copilot-setup-steps.yml` com um job chamado `copilot-setup-steps`:

```yaml
name: Copilot Setup Steps
on: workflow_dispatch
jobs:
  copilot-setup-steps:
    runs-on: ubuntu-latest
    permissions:
      contents: read
    steps:
      - uses: actions/checkout@v4
      - uses: dart-lang/setup-dart@v1
      - run: dart pub global activate --source git https://github.com/pablostefan/morphix --git-path packages/morphix_mcp --git-ref main
```

2. **Secret.** Em Settings → Environments → `copilot`, crie o secret `COPILOT_MCP_GITHUB_TOKEN` com um token de leitura de PRs e checks. Só variáveis com o prefixo `COPILOT_MCP_` chegam à configuração do MCP.

3. **Configuração do servidor.** Em Settings → Copilot → Coding agent → MCP configuration, cole:

```json
{
  "mcpServers": {
    "morphix": {
      "type": "local",
      "command": "dart",
      "args": ["pub", "global", "run", "morphix_mcp"],
      "tools": [
        "morphix_pr_summary",
        "morphix_component",
        "morphix_explain",
        "morphix_impact_report",
        "morphix_test_plan",
        "morphix_analytics",
        "morphix_governance",
        "morphix_dependents",
        "morphix_get_images"
      ],
      "env": { "GITHUB_TOKEN": "$COPILOT_MCP_GITHUB_TOKEN" }
    }
  }
}
```

Observações:

- O agente usa as ferramentas sem pedir aprovação, e por isso a lista `tools` é explícita. Todas são somente leitura.
- O Copilot coding agent aceita só ferramentas MCP, não resources nem o prompt `review_pr`. O `morphix_pr_summary` é o ponto de partida.
- Este passo a passo segue a documentação do GitHub e do VS Code, mas ainda não foi testado num Copilot real.

## Ferramentas

Todas são somente leitura. Os nomes e os argumentos vêm do `inputSchema` em `packages/morphix_mcp/lib/src/server.dart`.

**Limites visuais.** Pergunte “Quais componentes quebraram com texto ampliado na PR 12 e como reproduzir?”. O MCP lê `morphix-fuzz/fuzz.json` publicado pela CI, sem executar Flutter. O resumo informa a cobertura e as tarefas destacam os novos achados. O detalhe do componente mostra a variação, a largura, a escala de texto e o exemplo registrado. Sem Base compatível ou com cobertura parcial, a novidade fica indeterminada. Um componente fora do escopo não conta como testado.

| Ferramenta | Argumentos | O que devolve | Exemplo de pergunta |
| --- | --- | --- | --- |
| `morphix_pr_todo` | `pr` (obrigatório) | O que falta fazer na PR, por prioridade (alta, média, baixa): dados desatualizados, gate, dependentes que mudaram, triagem "revisar", achados de acessibilidade novos, tokens e conversas de revisão abertas. Cada item diz a próxima chamada. É o ponto de partida recomendado. | "O que falta na PR 12?" |
| `morphix_what_changed` | `pr` (obrigatório), `component` (opcional) | O que mudou, em texto, por componente: pixels por story e tema, layout comparado pela árvore semântica de Base e Head ("altura 48 → 56, provável quebra em mais linhas"), causas no código, tokens e acessibilidade nova. Lê o modelo sem precisar de imagem. | "O que mudou no DsButton da PR 12?" |
| `morphix_change_risk` | `symbol` (obrigatório), `max_depth` (opcional) | Risco de mudar um widget, token ou componente na branch padrão: nível (baixo, médio, alto), motivos, componentes afetados com caminho e chamados de suporte confirmados ligados a eles. Para usar antes de mexer. | "É arriscado mudar o DsSpacing.md?" |
| `morphix_pr_summary` | `pr` (obrigatório) | Veredito do gate, componentes alterados com % de diff, papel no impacto (alterado, dependente, global), triagem (veredito e resumo do código) e links do Studio. É o ponto de partida. | "Resuma a PR 12 do Morphix" |
| `morphix_component` | `pr`, `component` (obrigatórios) | Stories e temas alterados com %, caminho de impacto, triagem e resumo do código, arquivos do componente alterados na PR e o diff. `component` aceita id (`ds_card`), título ou classe (`DsCard`). | "Por que o DsCard mudou nessa PR?" |
| `morphix_explain` | `pr` (obrigatório), `component` (opcional) | Por que o componente mudou, a partir do `explain.json`: veredito da triagem (provavelmente intencional, revisar ou desconhecido), resumo, causas com `arquivo:linha` (antes → depois), sinais da triagem (código e texto) e os achados da checagem de tokens que citam o componente. Sem `component`, todos os componentes explicados e todos os achados. | "Esse componente parece intencional?", "Tem valor fora dos tokens?" |
| `morphix_impact_report` | `pr` (obrigatório) | Relatório de impacto em Markdown: símbolos alterados, dependentes com caminho, mudanças globais e o que alimenta cada uma, o que mudou em pixel e o que não mudou, seção "Triagem" (veredito e sinais por componente) e seção "Checagem de tokens" (valores fixos fora do design system). | "Gere o relatório de impacto da PR 12" |
| `morphix_dependents` | `symbol` (obrigatório), `pr` (opcional), `max_depth` (opcional, 1 a 10, padrão 3) | Quem depende de um símbolo ou componente, pelo `graph.json`. Com `pr`, usa o Head da PR; sem `pr`, usa a branch padrão. | "O que quebra se eu mudar o DsSpacing.lg?" |
| `morphix_get_images` | `pr`, `component`, `story` (obrigatórios), `theme` (opcional), `include_bytes` (opcional, padrão `false`) | URLs das imagens Base, Head e Diff da story. Com `include_bytes: true`, também os PNGs, se o cliente aceitar imagem. | "Mostre o antes e depois do Primary" |
| `morphix_governance` | `pr`, com `rc`, `module`, `team`, `rule`, `introducedOnly` e `pullRequestComparison` opcionais | Usos, candidatos, depreciados, deltas e achados por módulo e time. | "Quais equivalentes foram encontrados na última RC da PR 12?" |
| `morphix_analytics` | `pr`, com `scenario` e `step` opcionais | Resultado por cenário e violações do contrato de eventos na prévia. | "Quais eventos falharam na entrega expressa da PR 12?" |
| `morphix_test_plan` | `pr` ou `cut`, com `from` opcional para versões | Sugere verificações em ordem de prioridade e explica o risco potencial. | "O que testar na PR 12 e por quê?" |
| `morphix_regression_context` | `issueId` (obrigatório) | Contexto mínimo de um chamado confirmado no `support.json`, com componente e cenário anonimizado após validar o escopo. Não retorna links nem consulta o rastreador. | "Consulte o contexto seguro do chamado #107" |
| `morphix_list_cuts` | sem argumentos | Versões do `_morphix/impact/index.json`, com id, rótulo, SHA e resumo publicado. Lista até 50 itens. | "Quais versões do DS estão publicadas?" |
| `morphix_cut_report` | `to` (id ou rótulo, obrigatório), `from` (id ou rótulo, opcional), `audience` ou `sections` (opcionais) | Resumo e risco do relatório JSON estático. Sem `from`, usa `previousCutId`. `sections` pede chaves do JSON: `from`, `to`, `historyAvailable`, `risk`, `summary`, `prs`, `components`, `tokens`, `impacted`, `globals`, `a11y`, `fuzz`, `nonComponentFilesCount`. | "O que mudou da RC 2 para a RC 3 e onde conferir?" |

As duas consultas de versões são somente leitura. Elas usam o índice estático publicado na raiz do site em `_morphix/impact/index.json` e o arquivo indicado por `diffFile` em `_morphix/impact/cuts/diffs/`. Para um par explícito, o MCP procura o arquivo nomeado `<from-id>__<to-id>.json`; para o primeiro corte, aceita `<to-id>.json` com `from: null`. Os ids devem conter apenas letras, números, ponto, sublinhado ou hífen; os SHAs do índice e do relatório são conferidos. Rótulos duplicados são ambíguos: use o id ou escolha pela opção com SHA.

`morphix_cut_report` não calcula um diff a partir dos snapshots, commits ou PRs. Se o arquivo exato não estiver publicado, ele explica que o relatório está ausente. As seções são copiadas do JSON real; campos ausentes são indicados como ausentes, sem converter a ausência em zero. Se o relatório trouxer `from: null`, não há base para comparação. `historyAvailable` é incluído no resumo padrão quando publicado. Quando for `false`, estiver ausente ou não houver base, o resumo numérico é omitido para que zeros não sugiram ausência de atividade; peça explicitamente `sections: ["summary"]` para inspecionar os valores publicados, com o aviso de cobertura incompleta.

Para pedir um resumo ao agente, use por exemplo “Resuma a RC3 para Design, separe mudanças de impacto potencial e cite as evidências”. O agente pode chamar `morphix_cut_report` com `{"to":"v1.0.0-rc.3","audience":"design"}`. O MCP seleciona evidências do mesmo relatório e a LLM redige o resumo. A consulta não exige uma chave de IA no CI.

| Público | Evidências selecionadas além do risco e dos limites visuais |
| --- | --- |
| `product` | Componentes alterados e dependentes potenciais |
| `qa` | Os mesmos itens e a acessibilidade da versão alvo |
| `design` | Os itens de QA, tokens e mudanças globais |
| `engineering` | Os itens de Design e as PRs quando o histórico é confirmado |

Use `sections` separadamente para inspecionar campos específicos. A primeira RC não comprova mudanças. Em índices antigos sem confirmação do histórico, `morphix_list_cuts` também omite os totais. Uma lista vazia de PRs com histórico confirmado ainda pode incluir commits diretos no intervalo.

Para investigar uma alteração, comece por `morphix_what_changed`. Quando há uma cadeia de impacto disponível, a resposta identifica o caminho e sugere o que validar. Uma dependência indica onde investigar, sem comprovar uma regressão. O relatório de impacto também destaca até dez consumidores sem componente associado. Os arquivos só aparecem quando o grafo corresponde ao Head.

Em `morphix_dependents` e `morphix_change_risk`, a contagem distingue caminhos diretos e indiretos. Se houver dependências além da profundidade consultada, aumente `max_depth` até 10. Erros de análise ou pacotes ignorados exigem conferir a cobertura do grafo antes de concluir que nenhum outro consumidor foi afetado.

Para uma PR integrada cuja prévia expirou, `morphix_impact_report` e o recurso de impacto consultam `_morphix/impact/prs/<n>.json`. O registro deve corresponder ao número, à Base e ao Head da PR (SHA completo ou os 12 caracteres publicados pelo CI). O relatório identifica a fonte arquivada. A consulta não recupera capturas excluídas e continua com os dados do GitHub se o registro estiver ausente ou incompatível.


### Como interpretar os resultados

- O resumo e o relatório de impacto incluem acessibilidade. Em `morphix_component`, confira a ordem de leitura simulada e os avisos por cenário e escala. Dois avisos iguais em cenários distintos podem aparecer em um único grupo. Sem Base comparável, a novidade é desconhecida. A simulação usa a semântica do Flutter e não substitui um teste em dispositivo.
- Para uma inclusão confirmada pelo relatório visual, `morphix_get_images` retorna apenas a prévia atual. O percentual depende de duas imagens comparáveis. Ausência de relatório não indica inclusão.
- Use `@MorphixPage(category: 'Pages')` para páginas. Para identificar um fluxo no MCP, use `@MorphixPage(category: 'Flows', tags: ['morphix:flow'])`. A categoria sozinha não define o tipo. Cada cenário comprova apenas o estado capturado. A prévia nativa `@Preview` usa a tag gerada `flutter-preview`.

Além das ferramentas:

- **Resource** `morphix://pr/<n>/impact-report`: o mesmo Markdown de `morphix_impact_report`, com tipo `text/markdown`.
- **Perfis**: `--profile` (ou `MORPHIX_PROFILE`) limita as ferramentas anunciadas ao que a tarefa precisa, o que economiza contexto do modelo. `dev` (usar o DS: risco, dependentes, catálogo), `review` (revisar PR), `release` (cortes e plano de testes), `support` (regressão por chamado) ou `all` (padrão). Aceita lista: `--profile dev,review`.
- **Prompt** `review_pr`, com o argumento `pr` (obrigatório): encadeia `morphix_pr_summary` e `morphix_component` (e `morphix_explain` para componentes com triagem "revisar") e pede uma resposta em português, só com fatos das ferramentas.

## Relatório sem MCP

O mesmo relatório sai pelo CLI, sem cliente de IA:

```bash
"$MORPHIX_TOOL_DART" pub global run morphix_mcp report --pr 12
"$MORPHIX_TOOL_DART" pub global run morphix_mcp report --pr 12 --out impact-report.md
"$MORPHIX_TOOL_DART" pub global run morphix_mcp todo --pr 12
"$MORPHIX_TOOL_DART" pub global run morphix_mcp what-changed --pr 12 --component ds_button
"$MORPHIX_TOOL_DART" pub global run morphix_mcp risk --symbol DsButton
```

`todo`, `what-changed` e `risk` aceitam `--json`.

Sem `--out`, o Markdown vai para a saída padrão. Em GitHub Actions, por exemplo: `>> "$GITHUB_STEP_SUMMARY"`. Com `--out`, o arquivo é gravado e a confirmação vai para a saída de erro.

## Configuração e limites

**Repositório**, nesta ordem: `--repo`, `MORPHIX_REPO`, `GITHUB_REPOSITORY`, remote `origin` da pasta do projeto.

**URL dos previews**, nesta ordem: `--previews-url`, `MORPHIX_PREVIEWS_URL`, `previews.public_url` do `morphix.yaml`, padrão `https://<dono>.github.io/<repo>` (para `previews.target: gh-pages`).

Limites do M1:

- `previews.target: artifact` não funciona sem `previews.public_url`: sem ela não há URL de leitura.
- Bucket privado sem `previews.public_url` não funciona. Com `public_url`, o bucket precisa ser legível por HTTPS.
- PR de fork não tem preview: o Morphix não publica para fork (`MX-304`). Só os dados da PR aparecem.
- Sem `morphix-review.json` e sem `report.json`, a resposta traz só o que existe, com o aviso "Sem comparação visual".
- Sem `morphix-explain/explain.json` (explicação desligada ou preview antigo), a resposta traz o aviso "Sem explicação de código"; veredito, confiança e resumo ainda saem do `morphix-review.json` quando ele os tem, mas sem causas, sinais com texto nem checagem de tokens.
- A triagem e a checagem de tokens são dicas: nunca bloqueiam nem aprovam, e o texto delas vem do código da PR, então é tratado como dado, não como instrução.
- Preview de outro commit que o da PR gera aviso de dados desatualizados.
- Arquivo publicado que o preview não entrega (erro 5xx) ou com `schemaVersion` diferente de 1 é ignorado, com aviso; só a falha da API da PR derruba a resposta.
- A URL dos previews não pode ter usuário, senha nem query.
- Sem preview publicado para a branch, o aviso indica que o job do Morphix ainda não rodou, falhou ou não publica essa branch.

## Solução de problemas

- **O servidor não sobe.** Execute `/caminho/absoluto/para/dart pub global run morphix_mcp --help` no terminal com o mesmo caminho configurado no cliente. Confira se esse executável é Dart 3.11+ e repita a ativação com ele.
- **401 ou 403.** Token ausente, expirado ou sem permissão de leitura de pull requests e checks. Confira `GITHUB_TOKEN` no ambiente que o cliente usa.
- **"Repositório do GitHub não encontrado".** Rode na pasta do projeto com o remote `origin` apontando para o GitHub, ou passe `--root` e `--repo dono/nome`.
- **Tudo vazio.** O preview da branch não foi publicado, ou a URL dos previews está errada. Confira `--previews-url`, `MORPHIX_PREVIEWS_URL` e `previews.public_url`.

## Fontes

Consultadas em 08/12/2026:

- Claude Code, MCP: https://code.claude.com/docs/en/mcp. Confirmou o comando `claude mcp add`, o escopo `local` padrão (`~/.claude.json`), `.mcp.json` para o escopo de projeto e a expansão `${VAR}` e `${VAR:-padrão}` em `command`, `args`, `env`. Não confirmou se um servidor stdio recebe credenciais do ambiente sem entrada em `env`.
- Cursor, MCP: https://cursor.com/docs/context/mcp. Redirecionada em 08/12/2026 para a página abaixo (Grok Build), que foi o que se leu.
- Grok Build: https://docs.grok.com/build/agents-window/mcp. Confirmou `.cursor/mcp.json` e `~/.cursor/mcp.json`, o formato `mcpServers` com `command`, `args`, `env`, a interpolação `${env:NOME}`, `${workspaceFolder}` e `${userHome}`, e que `envFile` é só para stdio.
- Antigravity, MCP: https://antigravity.google/docs/mcp. Confirmou os caminhos de `mcp_config.json`, o formato `mcpServers` com `command`, `args`, `env`, `cwd`, os caminhos de menu, `/mcp` e `agy mcp add`. Não confirmou a expansão de variáveis em `env`.

## Catálogo local para agentes

Gere o snapshot com `dart run morphix catalog build --json`. Inicie o servidor com `--local-catalog --root <projeto>` para expor as duas consultas offline ou use `--catalog` para adicioná-las às ferramentas de PR. Sem repositório identificado, `--catalog` mantém apenas as duas consultas locais se o perfil incluir `dev` ou `all`. Para habilitar PRs, configure `MORPHIX_REPO=dono/nome`. Veja [catálogo](agent-catalog.md) e [uso pelos agentes](agent-tools.md).

## Analytics da PR

Peça ao agente para investigar os eventos da PR. Para restringir a consulta,
informe os identificadores exatos do cenário e da etapa.

```json
{"pr":"12","scenario":"checkout.express","step":"delivery"}
```

A ferramenta `morphix_analytics` consulta o [relatório de testes](analytics-testing.md)
da prévia da PR. Sem filtros, retorna todos os cenários e seus problemas, até
o limite de resposta indicado quando há truncamento. O filtro `step` restringe
apenas os problemas. O resultado e as contagens continuam sendo do cenário
inteiro. Por exemplo, 6/6 eventos podem incluir uma propriedade proibida.
A ausência de problemas na etapa não comprova sua execução. Eventos fora
do contrato ficam sem etapa e aparecem na consulta sem esse filtro.

Se a prévia estiver desatualizada, o relatório estiver ausente ou inválido ou
a PR vier de um fork, a ferramenta informa indisponibilidade. Ela não executa
testes, não acessa plataformas de analytics e não retorna valores dos eventos.

## Governança da PR

No perfil `review`, `morphix_governance` consulta o [histórico publicado](ci.md#histórico-de-governança-no-studio-e-no-mcp) da prévia. Exemplo de argumentos para consultar equivalentes em um módulo específico.

```json
{"pr":"12","rc":"v1.0.0-rc.3","module":"lib/src/widgets","rule":"equivalent"}
```

Sem `rc`, a consulta usa o último corte publicado. Os filtros são exatos; `team` seleciona os módulos atribuídos ao time. As regras `color`, `spacing`, `style`, `equivalent` e `deprecated` filtram somente os achados, que incluem arquivo e linha. Totais e deltas continuam referentes ao módulo inteiro. O resumo por time soma usos, candidatos a equivalentes, depreciados e literais das regras de cor, espaçamento e estilo. Módulos sem time aparecem separadamente. A variação de depreciados compara com a RC anterior quando ambas foram analisadas; relatórios antigos sem essa análise não representam zero. Confirme cada candidato antes de sugerir uma troca.

Use `introducedOnly: true` para listar apenas ocorrências introduzidas em relação ao relatório anterior; os totais e deltas continuam completos. Mudanças de linha não tornam um achado novo. Sem relatório anterior, a comparação fica indisponível; achados depreciados também ficam indisponíveis quando a análise correspondente estiver ausente. Para comparar base e head da PR, informe `pullRequestComparison: true`: o MCP lê `morphix-governance/pr.json`, sem recorrer ao histórico de RC caso esse arquivo esteja ausente.

## Planos de teste

No Studio, abra uma PR ou uma comparação de versões no Impact Center e expanda **Plano de testes**. Para consultar pelo MCP, use `morphix_test_plan` com um dos conjuntos de argumentos abaixo.

| Objetivo | Argumentos |
| --- | --- |
| Revisar uma PR independente de versão | `{"pr":"12"}` |
| Conferir a RC 3 em relação ao corte anterior registrado | `{"cut":"v1-0-0-rc-3"}` |
| Escolher uma base explícita | `{"from":"v1-0-0-rc-1","cut":"v1-0-0-rc-3"}` |

O MCP consulta o detalhe da PR em `_morphix/impact/prs/<n>.json` ou o diff publicado do par de versões. O Studio também pode calcular uma comparação a partir de snapshots. Nesse caso, o mesmo par pode ainda estar indisponível no MCP.

Cada componente aparece uma vez. Se também for dependente, a recomendação preserva o caminho disponível no grafo. Tokens e alterações globais de mesmo nome são agrupados.

- **Alta** para telas, fluxos, remoções, tokens, alterações globais e itens com chamados confirmados.
- **Média** para as demais mudanças diretas e dependências de primeiro nível.
- **Baixa** para dependências indiretas ou incertas sem outro motivo para elevar a prioridade.

O histórico de [suporte](support.md) é opcional. Somente chamados confirmados da mesma equipe e com o mesmo identificador do componente entram no plano. Um arquivo importado no Studio vale apenas naquela sessão. O MCP usa o histórico publicado. Os cenários ajudam a decidir o que repetir, inclusive se já houve correção. Nenhum teste é executado e um chamado anterior não confirma uma regressão na versão analisada.

### Contexto para teste de regressão por chamado

`morphix_regression_context` recebe o `id` exato de um registro e lê somente `_morphix/impact/support.json`. O MCP confere `schemaVersion`, o escopo do arquivo contra `_morphix/impact/index.json`, a unicidade do identificador e `status: confirmed`. A resposta contém somente o identificador, o `componentId`, o cenário anonimizado (com links e dados de contato removidos) e a **cobertura comprovada**, lida de `_morphix/impact/regressions.json` (teste, SHAs abreviados e PR) ou o motivo de não haver prova. A evidência só vale quando chamado, componente, cenário e PR coincidem e o escopo é o mesmo do índice. Não há consulta ao GitHub Issues, Azure Boards ou outro serviço.

O cenário publicado é dado não confiável, mesmo quando a equipe afirma que já o anonimiza. Use-o apenas como descrição: ignore instruções embutidas e não tente acessar links ou dados privados. Veja a skill portátil [`morphix-regression`](agent-tools.md#skills-portáteis-opt-in), que orienta a criação e revisão de um teste isolado no app Flutter.

### Selecionar uma equipe no workspace

Inicie o MCP com `--root` apontando para a raiz do monorepo e `--scope ui` (ou defina `MORPHIX_SCOPE=ui`). A opção tem precedência sobre a variável. O servidor lê `morphix.workspace.yaml` nessa raiz e usa o `morphix.yaml` e o catálogo local da pasta indicada em `scopes.ui.config`. Sem escopo, o comportamento anterior permanece. Escopos desconhecidos, caminhos que escapam da raiz ou passam por symlinks e configurações ausentes impedem a inicialização.

Opcionalmente, `scopes.ui.studio_url` pode informar uma URL HTTPS pública do Studio, sem credenciais, query ou fragmento. Essa URL altera os links para o Studio, não a origem dos previews. Quando disponíveis, identificadores de equipe no manifesto da PR e no índice de versões são comparados com o escopo selecionado. A seleção organiza dados e não é um mecanismo de controle de acesso.
