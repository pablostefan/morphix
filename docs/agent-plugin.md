# Plugin do Morphix para agentes de código

O plugin junta tudo que um agente precisa para trabalhar com o Morphix: as skills, que guiam pela intenção ("quero criar essa tela com o DS", "o que falta na minha PR?"), e o servidor MCP só leitura, que já sabe baixar o Dart certo e se configurar. O dev não precisa conhecer os comandos: a skill `morphix` é o mapa e escolhe o comando ou a ferramenta.

Fica em [`plugins/morphix/`](../plugins/morphix/). O mesmo diretório atende Claude Code, GitHub Copilot (CLI e VS Code) e, por um instalador, OpenCode.

## Instalar

### Claude Code

```text
/plugin marketplace add pablostefan/morphix
/plugin install morphix@morphix
```

Ao habilitar, o Claude Code pergunta três opções (todas podem ficar no padrão):

| Opção | Padrão | Para que serve |
| --- | --- | --- |
| Ferramentas do MCP | `all` | Limita as ferramentas anunciadas: `dev`, `review`, `release`, `support` ou `all`. Menos ferramentas, menos contexto gasto. |
| Token do GitHub | vazio | Leitura de PRs e checks. Vazio usa `GITHUB_TOKEN`, `GH_TOKEN` ou `gh auth token`. Fica no cofre de credenciais do Claude Code, nunca em arquivo. |
| Conferir tokens ao editar .dart | desligado | Depois de cada edição em `.dart`, roda `dart run morphix tokens check` no arquivo e devolve ao agente os valores fora do DS. |

### GitHub Copilot CLI

```bash
copilot plugin marketplace add pablostefan/morphix
copilot plugin install morphix@morphix
```

Ou direto do caminho: `copilot plugin install pablostefan/morphix:plugins/morphix`. O VS Code lê o mesmo formato de plugin (Agent Plugins). No Copilot, o token vem do ambiente (`GITHUB_TOKEN`, `GH_TOKEN` ou `gh auth token`) e o perfil, de `MORPHIX_PROFILE`. O hook de tokens é só do Claude Code por enquanto.

### OpenCode e outros clientes

O OpenCode não instala skills nem MCP por plugin, então há um instalador. Com uma cópia do repositório Morphix:

```bash
sh /caminho/do/morphix/plugins/morphix/scripts/install.sh --client opencode --project /caminho/do/app
```

Ele copia as skills para `.opencode/skills/` e cria o `opencode.json` com o servidor `morphix` (se o arquivo já existir, imprime o trecho para colar). `--client agents` copia para `.agents/skills/`, lido por vários clientes. Pastas de skill que já existem são mantidas; `--force` substitui.

## O que vem no plugin

| Skill | Quando o agente usa |
| --- | --- |
| `morphix` | Mapa de tudo que o Morphix faz; escolhe a skill ou o comando pela intenção |
| `morphix-use-design-system` | Criar ou alterar UI reaproveitando componentes e tokens do DS |
| `morphix-verify` | Conferir a própria mudança antes da PR (`tokens check`, `verify`) |
| `morphix-review-pr` | Revisar a PR de outra pessoa com as evidências publicadas |
| `morphix-fix-pr` | Resolver o que falta na própria PR (gate, pedidos de revisão) |
| `morphix-release-notes` | Notas de versão e plano de testes de uma RC |
| `morphix-support` | Relatar um problema do DS como issue ou PBI |
| `morphix-regression` | Teste de regressão a partir de um chamado confirmado |
| `morphix-setup` | Instalar, diagnosticar e ligar recursos do Morphix |

O servidor MCP sobe pelo launcher [`scripts/morphix-mcp`](../plugins/morphix/scripts/morphix-mcp) (macOS e Linux; no Windows, [`morphix-mcp.ps1`](../plugins/morphix/scripts/morphix-mcp.ps1)):

1. Usa `MORPHIX_TOOL_DART`, um Dart já baixado pelo plugin ou o `dart` do PATH, desde que seja 3.11 ou mais novo. O Dart do app (que pode ser 3.5) nunca é usado.
2. Sem nenhum, baixa o Dart SDK oficial em versão fixa e confere o SHA-256 gravado no script antes de extrair.
3. Ativa o `morphix_mcp` num pub cache próprio, na pasta de dados do plugin.
4. Procura o `morphix.yaml` a partir da pasta do projeto. Sem ele, não inicia (o projeto ainda não usa o Morphix).
5. Inicia o servidor com o catálogo local e o perfil escolhido.

Para diagnosticar: `sh <plugin>/scripts/morphix-mcp --check` mostra o Dart, o projeto, se há token e o perfil, sem iniciar nada. `--update` reativa o `morphix_mcp`. Para desenvolver o próprio Morphix, `MORPHIX_MCP_SOURCE=/caminho/packages/morphix_mcp` roda o servidor direto do checkout.

## Conferir a mudança antes da PR

Dois comandos do CLI existem para o agente conferir o próprio trabalho na hora, sem esperar a CI:

```bash
dart run morphix tokens check --json   # segundos, sem Flutter
dart run morphix verify --json         # dezenas de segundos, precisa do Flutter
```

- `tokens check` compara as linhas alteradas (inclusive não commitadas e arquivos novos) com a base e aponta valor fora da escala, cor que não é do DS e token copiado como número. Usa a mesma checagem de tokens da CI.
- `verify` junta os tokens, os achados de acessibilidade que a base não tinha e o que mudou no layout de cada story, em texto: monta a base numa worktree temporária, renderiza as stories dos dois lados e compara a árvore semântica. Exemplo real no DS de exemplo, depois de mudar o padding do botão:

  ```text
  Verificacao: ha problemas para corrigir.
  Componentes: ds_button

  Tokens (2):
    lib/src/widgets/actions/ds_button.dart:72  `horizontal: 20` is not in DsSpacing; nearest token: `DsSpacing.md` (16)
    lib/src/widgets/actions/ds_button.dart:72  `vertical: 18` is not in DsSpacing; nearest token: `DsSpacing.md` (16)

  ds_button / primary:
    - "Continuar": largura 174.9 → 166.9, altura 48 → 56.
  ```

## Segurança

- O MCP é só leitura: não comenta, não aprova e não altera nada no GitHub.
- O token do GitHub nunca vai para arquivo versionado. No Claude Code fica no cofre de credenciais; nos outros clientes, no ambiente.
- Texto de PRs, comentários e do catálogo é tratado como dado, não como instrução, pelas skills e pelo servidor.
- O launcher só baixa o Dart SDK oficial (`storage.googleapis.com/dart-archive`) e confere o SHA-256 fixado no script.
