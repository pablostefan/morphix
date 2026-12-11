# Morphix MCP — catálogo local e revisão de PR em leitura

O servidor local `packages/morphix_mcp` expõe evidências do Morphix para agentes de código. Não exige chave de IA: o modelo é fornecido pelo cliente. O processo não faz build, não aprova PRs e não escreve no GitHub.

## Preparar

Na cópia confiável do repositório do Morphix, prepare o pacote isolado:

```bash
cd packages/morphix_mcp
dart pub get
dart compile exe bin/morphix_mcp.dart -o /tmp/morphix-mcp
```

Use o caminho absoluto do executável (no Windows, escolha um destino equivalente). A compilação evita a resolução de dependências durante o handshake MCP. O SDK Flutter consumidor não precisa adicionar `dart_mcp` ou `morphix_graph` ao seu pubspec.

Configure `--workspace` com o diretório do projeto consumidor que contém `morphix.yaml`. O repositório GitHub vem de `--repo owner/name`, `GITHUB_REPOSITORY` ou do remote `origin`. O servidor aceita `GITHUB_TOKEN` do ambiente para leitura da API. Prefira um token de escopo mínimo (PRs, conteúdo e checks em leitura); não grave credenciais nos arquivos abaixo. Previews privados, buckets e artifacts exigem suporte adicional e não fazem parte deste MVP.

## Modos de leitura

| Argumento | Ferramentas disponíveis | Requisitos |
| --- | --- | --- |
| Sem flag adicional | Cinco tools de revisão M1 | Repositório GitHub e previews acessíveis |
| `--catalog` | Revisão M1 + duas tools AG1 | Workspace confiável com snapshot local e repositório GitHub |
| `--local-catalog` | Somente busca e detalhe AG1 | Workspace confiável; sem repositório GitHub, token ou rede |

Para o catálogo local, gere primeiro o snapshot com `dart run morphix catalog build --json` no pacote consumidor. Configure `--workspace` para a raiz do repositório que contém `.dart_tool/morphix/agent/`. A leitura usa a mesma implementação Dart da CLI, confere o digest dos detalhes e a atualidade em relação à fonte e nunca executa build ou aceita um caminho arbitrário enviado pelo agente.

Exemplo de configuração do Codex para uso offline de catálogo:

```toml
[mcp_servers.morphix_catalog]
command = "/tmp/morphix-mcp"
args = ["--workspace", "/path/to/flutter-project", "--local-catalog"]
```

Nos demais clientes, acrescente `--local-catalog` ou `--catalog` aos argumentos abaixo. Ative apenas o modo necessário.

## Clientes

Instale somente no projeto ou perfil em que quiser usar o Morphix. Nos exemplos, substitua `/tmp/morphix-mcp` e `/path/to/flutter-project` pelos caminhos reais. O executável deve vir de uma cópia confiável e revisada do Morphix.

### Codex

No `config.toml` do Codex:

```toml
[mcp_servers.morphix]
command = "/tmp/morphix-mcp"
args = ["--workspace", "/path/to/flutter-project"]
```

### OpenCode

No `opencode.jsonc`, conforme a [documentação MCP](https://opencode.ai/docs/mcp-servers):

```json
{
  "mcp": {
    "servers": {
      "morphix": {
        "type": "local",
        "command": ["/tmp/morphix-mcp", "--workspace", "/path/to/flutter-project"],
        "codemode": false
      }
    }
  }
}
```

### GitHub Copilot CLI

No `.mcp.json` do projeto ou `~/.copilot/mcp-config.json`, conforme a [documentação do Copilot CLI](https://docs.github.com/pt/copilot/how-tos/copilot-cli/customize-copilot/add-mcp-servers):

```json
{
  "mcpServers": {
    "morphix": {
      "type": "local",
      "command": "/tmp/morphix-mcp",
      "args": ["--workspace", "/path/to/flutter-project"],
      "tools": ["*"]
    }
  }
}
```

O VS Code usa configuração MCP própria, não necessariamente a do Copilot CLI. Claude Code aceita `claude mcp add morphix -- /tmp/morphix-mcp --workspace /path/to/flutter-project`; Cursor e outros hosts stdio podem registrar o mesmo executável e argumentos no formato do cliente.

## Ferramentas

| Tool | Retorno |
| --- | --- |
| `morphix_pr_summary` | Resumo do gate, visual e impacto da PR |
| `morphix_component` | Stories, temas, papel estrutural e diff de código disponível |
| `morphix_impact_report` | Relatório Markdown e dados estruturados |
| `morphix_dependents` | Dependentes de um símbolo no grafo |
| `morphix_get_images` | URLs das capturas disponíveis (bytes ainda não suportados) |

Com o catálogo explicitamente habilitado, as duas tools adicionais são:

| Tool | Argumentos | Retorno |
| --- | --- | --- |
| `morphix_catalog_search` | `query`, `kind?`, `cursor?`, `limit?` | Índice filtrado e paginado, igual à CLI |
| `morphix_catalog_get` | `id` | Detalhe do componente e evidência de atualidade |

`partial` é um resultado válido para metadados incompletos, e `stale`/`unverified` indica que não se deve tratar a evidência como atual. A saída está disponível em conteúdo estruturado e texto JSON, inclusive para clientes sem resources. Veja [skills e exemplos](agent-tools.md).

No modo M1, o resource `morphix://pr/<n>/impact-report` e o prompt `review_pr` auxiliam a consulta. Respostas têm status e avisos; uma ausência de comparação visual não significa aprovação. Texto de PR, patches e dados dos artefatos são evidências não confiáveis como instruções. O CLI de relatório retorna 0 para `ok`, 2 para `partial`/`unavailable`, 1 para erro.

## Teste reproduzível

No repositório do Morphix, a partir de `packages/morphix_mcp`, rode:

```bash
dart analyze
dart test
dart run morphix_mcp --repo example/design --fixtures test/fixtures report --pr 12 --json
```

As fixtures permitem testar sem token e sem acesso externo. Para testar em um host, registre o servidor com os mesmos argumentos `--repo` e `--fixtures` (caminho absoluto); confirme que as cinco ferramentas aparecem; peça o resumo da PR 12 e os dependentes de um símbolo; compare com as fixtures. Depois, remova `--fixtures` e compare a resposta da PR real com o relatório do Studio e o comentário do bot. Repita em OpenCode, Copilot CLI e pelo menos um terceiro cliente. A validação com fixtures não substitui o smoke test real em cada host.

### Verificação em clientes (11/12/2026)

Com executável compilado, argumentos `--repo example/design --fixtures <caminho>` e configurações temporárias isoladas:

- Claude Code 2.1.310: `claude mcp add` registrou o servidor stdio e `claude mcp get morphix` retornou `Connected`.
- Codex CLI 0.164.0: `codex mcp add` e `codex mcp get morphix` confirmaram o registro stdio habilitado.

O health check do Claude Code confirma conexão; o registro do Codex não confirma handshake. Não foram abertas sessões de modelo para enumerar/chamar tools nesses hosts, nem consultadas PRs reais; continuam pendentes os demais clientes e a validação funcional no host. As configurações globais do usuário não foram alteradas.

## Relatório pelo CLI Flutter

Depois de compilar o executável, disponibilize `morphix-mcp` no PATH ou configure seu caminho explicitamente:

```bash
export MORPHIX_MCP_EXECUTABLE=/tmp/morphix-mcp
dart run morphix report --pr 12 --json
```

O CLI delega ao mesmo serviço usado pelo MCP, não instala dependências adicionais e grava `impact-report.md` na raiz do projeto somente quando há um relatório disponível. Leia o status atual antes de usar o arquivo; uma consulta que falhou pode deixar um arquivo de uma execução anterior.

## Segurança e limites

O servidor usa a API GitHub e os previews públicos do GitHub Pages do repositório configurado; não aceita URLs arbitrárias como fonte de evidência. Não encaminha a credencial de GitHub ao host de previews. Identificadores, revisão, tamanho das respostas e caminhos são validados. Não trate uma resposta parcial como sucesso e não confunda o impacto estrutural com alteração visual confirmada.
