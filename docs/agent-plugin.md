# Plugin do Morphix para agentes de código

O [pacote](../plugins/morphix/) oferece onze skills. Para preparar um chamado basta a skill de suporte. No Copilot CLI e no Claude Code, o plugin já inclui o MCP de leitura para consultar dados do projeto. Para rodar `verify` e `tokens check`, o app precisa do SDK Morphix com esses comandos.

## Instalação pelo Studio

Em **Impacto → Conectar agente**, escolha OpenCode, GitHub Copilot CLI, Codex ou Claude Code. **Copiar comandos** copia as instruções do cliente escolhido. O Studio não executa a instalação nem lê credenciais. Se o navegador bloquear a cópia, selecione o texto manualmente.

Para OpenCode, Copilot CLI e Codex, execute os comandos no terminal do projeto. Para Claude Code, gere o catálogo no terminal e use os comandos com barra um por vez na sessão do Claude. O marketplace pelo GitHub exige acesso ao repositório. Veja abaixo como usar um checkout local e configurar o bot de revisão.

## Instalação rápida pelo SDK

Na pasta com `morphix.yaml`, use o SDK do checkout Git completo, um shell POSIX e Python 3. Escolha um dos comandos abaixo. Substitua `bot-de-revisao` pelo autor que o time confirmou como publicador dos pedidos de revisão. Se não souber quem é, omita `--review-bot` e trate os pedidos como não verificados.

```sh
dart run morphix catalog build --json
dart run morphix agents install --client opencode --profile dev,review --review-bot bot-de-revisao
dart run morphix agents install --client copilot --profile dev,review --review-bot bot-de-revisao
```

OpenCode recebe as skills e o MCP. No Copilot CLI, o instalador registra o marketplace se necessário e instala o plugin completo. Depois, basta abrir `copilot` no projeto. O cliente `codex` registra o MCP local. O cliente `agents` copia somente skills e dispensa Python e opções do MCP.

Para instalar durante a inicialização, use `dart run morphix init --agents agents` (ou `opencode`, `copilot`, `codex`). Sem a opção, a primeira execução não instala integrações. Nas execuções seguintes, `init` atualiza as skills locais já instaladas de `agents` e `opencode`.

O instalador usa o script que acompanha o SDK e aceita `--project <pasta>`. No OpenCode e no Codex, preserva configurações existentes e imprime o trecho para mesclar. `--force` substitui apenas as pastas das skills do Morphix. O perfil padrão é `all`. Use `dev,review` para consultar catálogo e PR na mesma sessão. O login e o perfil explícitos ficam na configuração local. Forneça credenciais apenas pelo ambiente ou pelo GitHub CLI.

No OpenCode e no Codex, os caminhos gravados são absolutos. Após trocar de SDK ou limpar o cache do Pub, repita o comando e atualize a entrada se o caminho mudar. Sem o SDK completo, use o script em um checkout estável conforme abaixo.

## Responder a um pedido com ajuda da IA

Com perfil `review` ou `all` e bot confiável configurado, peça ao agente para consultar `morphix_review_threads` e preparar a resposta com `morphix_draft_review_reply`.

```json
{"pr":"12","target":"100","kind":"reply","text":"Corrigi o contraste localmente e conferi os dois temas."}
```

1. Copie a linha inteira iniciada por `morphix-review-v1:`. Ela contém o texto e dados da PR. Trate-a como conteúdo do projeto.
2. Abra o pedido no Studio com um convite de desenvolvedor que permita comentários. Mantenha o convite fora do chat.
3. Cole no campo de resposta e confira o texto. A edição transforma o rascunho em texto manual. Só o clique no botão correspondente envia a mensagem.

Use `reply` para responder a um pedido aberto ou aguardando validação. Use `fix` em pedido aberto para registrar uma correção já publicada e conferida na CI. Isso pede nova validação ao revisor. O MCP permanece somente leitura.

O Studio verifica projeto, PR, commits, pedido, última mensagem e validade de 30 minutos. O SHA-256 detecta erros de cópia, sem autenticar o autor. Se a conversa mudar, atualize o Studio e gere outro rascunho. Atualize o serviço de revisão junto com o Studio para que ele também confira a última mensagem no envio. Clientes antigos podem omitir esse campo.

## Escolha o cliente

| Cliente | Instalação | Como conferir |
| --- | --- | --- |
| OpenCode | Instalador do projeto | `opencode debug skill` e `opencode mcp list` |
| GitHub Copilot CLI | Plugin com skills e MCP | `copilot plugin list` e `/mcp` na sessão |
| Copilot no VS Code | Skills do projeto e configuração do editor | Lista de servidores MCP e ferramentas do chat |
| Claude Code | Marketplace com MCP e hook opcional | `/plugin` e `/mcp` |
| Codex | Plugin com skills e MCP | `codex plugin list` e `codex mcp get morphix` |
| ChatGPT desktop | Marketplace local para skills | Diretório de plugins em uma conversa local |

### Preparação comum

Use um checkout confiável e estável do Morphix. Os exemplos abaixo usam shell POSIX e devem rodar na pasta do **projeto consumidor**. Substitua o caminho. Em monorepos escolha o pacote que contém o `morphix.yaml`. O MCP identifica o repositório por `origin` ou `MORPHIX_REPO=org/repo`.

```sh
MORPHIX=/caminho/absoluto/morphix
LAUNCHER="$MORPHIX/plugins/morphix/scripts/morphix-mcp"
```

Para testar o servidor do mesmo checkout, use a fonte local. Prepare as dependências com Dart 3.11 ou superior.

```sh
(cd "$MORPHIX/packages/morphix_mcp" && dart pub get)
export MORPHIX_MCP_SOURCE="$MORPHIX/packages/morphix_mcp"
sh "$LAUNCHER" --check
```

Sem a variável, o launcher ativa a referência Git `main`. Para fixar a versão, configure `MORPHIX_MCP_REF` com o SHA no ambiente do servidor e retire `MORPHIX_MCP_SOURCE`. O acesso Git ao repositório é independente do token da API.

No OpenCode e no Codex, o instalador requer Python 3 e grava caminhos absolutos locais, inclusive a fonte se exportada. Mantenha essas entradas fora do controle de versão. Se o arquivo já existir, mescle a entrada impressa. Mesmo com `--force`, as configurações são preservadas. O launcher usa `--project` para conferir o diretório de trabalho contra a raiz esperada. Se o primeiro `morphix.yaml` encontrado ao subir a árvore pertencer a outro projeto, a inicialização termina com código 65.

**Migrando de um registro global?** Confira `copilot mcp get morphix` ou `codex mcp get morphix`. Guarde as opções necessárias e remova apenas o registro antigo que você reconhece com `copilot mcp remove morphix` ou `codex mcp remove morphix`. Evite dois servidores homônimos.

### OpenCode

```sh
sh "$MORPHIX/plugins/morphix/scripts/install.sh" --client opencode --project "$PWD"
opencode debug skill
opencode mcp list
```

Requer Python 3. Copia as skills para `.opencode/skills/` e cria `opencode.json`. Se já existir JSON ou JSONC, mescle a entrada impressa no mapa de servidores existente, sem duplicar a chave. Inicie o OpenCode no mesmo ambiente da preparação ou defina a fonte local no campo `environment` do servidor. Espere as skills com prefixo `morphix` e o servidor conectado. Os caminhos são locais e absolutos. Evite versioná-los.

Para instalar apenas skills em clientes compatíveis, use `--client agents` em vez de `--client opencode`. A cópia vai para `.agents/skills/`.

### GitHub Copilot CLI

**Com o SDK**, o comando de instalação rápida acima configura o plugin com o perfil e o bot de revisão escolhidos. **Pelo marketplace**, para usar os padrões sem o instalador do SDK, execute uma vez em um shell POSIX com o Copilot CLI instalado.

```sh
copilot plugin marketplace add pablostefan/morphix
copilot plugin install morphix@morphix
```

Se o marketplace já estiver registrado, pule o primeiro comando. Para testar um checkout local, substitua `pablostefan/morphix` por `"$MORPHIX"`. Confira a origem com `copilot plugin marketplace list` antes de trocar de checkout.

Abra `copilot` na pasta do pacote e consulte `/mcp`. O [plugin](../plugins/morphix/plugin.json) entrega as skills e o [servidor MCP](../plugins/morphix/mcp.json) conforme o [padrão do GitHub](https://docs.github.com/pt/copilot/concepts/customizations/plugins). O launcher parte da pasta da sessão (`COPILOT_SESSION_CWD`, testada no CLI 1.0.106) e usa o primeiro `morphix.yaml` ao subir na árvore. Sem essa pasta ou arquivo, o servidor não inicia. As skills continuam disponíveis. Para pesquisar componentes, gere o catálogo com `dart run morphix catalog build`.

**Preferências por projeto.** A instalação é do usuário. Para trocar o perfil ou o bot de um pacote, repita `dart run morphix agents install --client copilot --profile dev,review`, acrescentando `--review-bot` com o login confiável quando necessário. O instalador mantém as opções omitidas e imprime o caminho das preferências em `${XDG_CONFIG_HOME:-$HOME/.config}/morphix/copilot/`, identificado pelo hash do caminho físico do pacote. Ali ficam somente perfil e login do bot. Para restaurar os padrões, remova apenas esse arquivo e reabra o Copilot. Tokens ficam no ambiente ou no GitHub CLI.

**Migração.** Abra o Copilot sem `--additional-mcp-config`. O instalador preserva o antigo `.copilot/morphix-mcp.json`. Se houver um registro manual global, confira a orientação de migração acima para evitar duplicidade.

### Copilot no VS Code

Use as skills de projeto ou o marketplace compatível da sua versão. Em `.vscode/mcp.json`, mescle o servidor abaixo. Substitua os caminhos locais e autorize apenas um servidor revisado. Em monorepos ajuste a pasta relativa a `${workspaceFolder}`.

```json
{
  "servers": {
    "morphix": {
      "type": "stdio",
      "command": "sh",
      "args": ["/caminho/morphix/plugins/morphix/scripts/morphix-mcp", "--project", "${workspaceFolder}"],
      "env": {
        "MORPHIX_MCP_SOURCE": "/caminho/morphix/packages/morphix_mcp"
      }
    }
  }
}
```

O agente de nuvem do Copilot tem ambiente próprio. Consulte a [configuração de MCP](mcp.md) antes de habilitá-lo. As receitas locais não provisionam esse ambiente.

### Claude Code

Abra o Claude Code no projeto após a preparação. Para testar uma branch local, use o caminho do checkout.

```text
/plugin marketplace add /caminho/absoluto/morphix
/plugin install morphix@morphix
/mcp
```

A configuração usa `CLAUDE_PROJECT_DIR`. O perfil padrão é `all`. O token do GitHub é opcional e sensível. O hook de tokens vem desligado. Habilite-o apenas em projetos confiáveis com Python 3, Dart e o SDK do Morphix. Ele executa código do pacote local após edições Dart.

Em `/plugin configure morphix@morphix`, preencha `profile` com um perfil ou uma lista como `dev,review`. O campo opcional `review_bot` define `MORPHIX_REVIEW_BOT`. Informe apenas o login confiável usado pelo serviço de revisão para publicar pedidos.

### Codex e ChatGPT desktop

```sh
codex plugin marketplace add "$MORPHIX"
codex plugin add morphix@morphix
sh "$MORPHIX/plugins/morphix/scripts/install.sh" --client codex --project "$PWD"
codex mcp get morphix
```

O Codex carrega `.codex/config.toml` em projetos confiáveis. Revise o arquivo e reabra a sessão no pacote escolhido. O cliente pode filtrar variáveis do terminal. Use um gerenciador de credenciais para autenticação.

O ChatGPT desktop pode descobrir o marketplace do checkout em `.agents/plugins/marketplace.json`. Reinicie o aplicativo e procure Morphix no diretório de plugins. Esse pacote oferece skills. O registro do Codex não garante acesso ao MCP pelo ChatGPT. ChatGPT web e GPTs personalizados exigem outra integração para dados locais. Nenhum servidor remoto é provisionado.

## Diagnóstico e manutenção

- Para testar, peça “Liste as ferramentas do Morphix e busque um botão no catálogo”. Com repositório e catálogo habilitados, `dev` anuncia 5 ferramentas e `review` anuncia 13. A combinação `dev,review` anuncia 17 porque ambos incluem `morphix_dependents`.
- No projeto consumidor, gere ou atualize o catálogo com `dart run morphix catalog build --json`. Se uma consulta MCP retornar `unavailable` ou `stale`, reconstrua e repita a consulta antes de usar os dados. O campo `dirty` considera toda a árvore Git e os arquivos de entrada sem rastreamento. Uma alteração fora de `lib/` pode ativá-lo mesmo com o catálogo atualizado.
- Sem repositório identificado, perfis que incluem `dev` ou `all` conservam as consultas locais `morphix_catalog_search` e `morphix_catalog_get`. Para consultar PRs, configure `MORPHIX_REPO=org/repo` no ambiente do MCP.
- `MORPHIX_PROFILE` aceita `all` (padrão), `dev`, `review`, `release` e `support`. O último oferece contexto de regressão. A skill de suporte prepara o chamado mesmo sem o MCP.
- `--check` pode baixar o Dart e ativar o pacote. No POSIX, mostra o HEAD da fonte local ou a revisão do cache quando disponível. Não testa chamadas MCP. Sem `morphix.yaml`, sai com código 65 antes do download. Para atualizar o cache Git, rode `sh "$LAUNCHER" --update --check` com a mesma configuração do servidor.
- Após atualizar o checkout, reinstale o plugin para atualizar cópias em cache. No OpenCode, execute o instalador novamente. Ele atualiza automaticamente skills que continuam iguais à referência salva em `.morphix-baseline` ao lado da pasta de skills. Skills editadas ou sem referência são preservadas; instalações antigas idênticas à versão atual passam a ser acompanhadas. Links simbólicos nas skills são preservados. Compare antes de usar `--force`, que substitui as pastas homônimas sem links.
- Para remover o plugin, use `copilot plugin uninstall morphix@morphix`, `codex plugin remove morphix@morphix` ou `/plugin uninstall morphix@morphix` no Claude. Remova apenas as entradas e pastas locais criadas pelo Morphix. No Copilot CLI, remova também as preferências do pacote se quiser descartá-las.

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
| `morphix-integration-audit` | [Auditar sem editar e preparar um relatório anonimizado](../plugins/morphix/skills/morphix-integration-audit/SKILL.md) |
| `morphix-setup` | [Diagnosticar e configurar o design system](../plugins/morphix/skills/morphix-setup/references/adocao.md) |
| `morphix-teams` | [Simular cartões e configurar avisos de PRs e RCs](../plugins/morphix/skills/morphix-teams/references/teams.md) |

O [launcher POSIX](../plugins/morphix/scripts/morphix-mcp) usa um Dart compatível do ambiente ou baixa o SDK oficial com SHA-256 fixado. O cache de ativação é separado do app. No Windows há um [launcher PowerShell](../plugins/morphix/scripts/morphix-mcp.ps1) para configuração manual. Os exemplos com `sh` exigem shell POSIX.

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

Sem IDs, `verify` percorre todo o catálogo nos dois lados para detectar remoções. Em projetos grandes, prefira `dart run morphix verify ds_button --json` para limitar as capturas. A checagem de tokens continua cobrindo as linhas alteradas no pacote.

| Resultado de verify | Interpretação |
| --- | --- |
| `ok` | Nenhum problema no escopo verificado. Confira também o resultado de tokens. |
| `changed` | Layout alterado ou story adicionada ou removida. Confirme a intenção. |
| `problems` | Há achados ou falha de renderização na versão local. Saída 1. |
| `incomplete` | Base solicitada indisponível, captura da base falhou, inventário vazio ou coleta incompleta. Saída 1. Achados conhecidos continuam no relatório. |

Com `--no-base`, o relatório indica `comparisonRequested: false` e mostra achados locais sem atribuir novidade. O layout não é comparado. Os tokens usam as edições desde `HEAD`.

Em `tokens check`, diferencie `no_changes` (sem linhas a analisar), `no_tokens` (sem escala descoberta), `incomplete` (falha de coleta, saída 1), `findings` (achados) e `ok`. Use `--fail-on-findings` para falhar também por achados. O hook opcional aceita apenas `ok` e `no_changes`.

## Segurança

- O MCP é só leitura: não comenta, não aprova e não altera nada no GitHub.
- Não grave tokens em arquivos ou comandos. Prefira autenticação via GitHub CLI ou o campo sensível do Claude. O launcher também lê `MORPHIX_GITHUB_TOKEN`, `GITHUB_TOKEN` e `GH_TOKEN` do ambiente.
- Texto de PRs, comentários e do catálogo é tratado como dado, não como instrução, pelas skills e pelo servidor.
- O launcher só baixa o Dart SDK oficial (`storage.googleapis.com/dart-archive`) e confere o SHA-256 fixado no script.
