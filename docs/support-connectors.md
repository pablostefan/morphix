# Conectores de suporte

A sincronização lê GitHub Issues ou Azure Boards e gera `_morphix/impact/support.json` para o Impact Center. É somente leitura no rastreador: não cria chamados nem altera etiquetas. Consulte [Suporte](support.md#sincronização-agendada) para marcação, visibilidade, instalação e publicação segura.

## Configuração

Copie `tools/support-sync/` para o repositório confiável e execute `dart tools/support-sync/sync.dart <raiz-do-site>` em uma cópia do site que já contenha `_morphix/impact/index.json`. Use um token secreto com acesso de leitura ao rastreador e configure:

| Variável | GitHub | Azure |
| --- | --- | --- |
| `MORPHIX_SUPPORT_PROVIDER` | `github` | `azure` |
| `MORPHIX_SUPPORT_TOKEN` | Token Bearer com leitura de issues | Token Bearer com leitura de work items, por exemplo `System.AccessToken` |
| `GITHUB_REPOSITORY` | `organização/repositório` | — |
| `MORPHIX_AZURE_ORG` | — | Organização Azure DevOps |
| `MORPHIX_AZURE_PROJECT` | — | Projeto Azure DevOps |
| `MORPHIX_SCOPE` | Opcional; igual ao `teamScope` do índice | Opcional; igual ao `teamScope` do índice |

O transporte usa Bearer também no Azure; não informe um PAT supondo autenticação Basic. Os modelos de [GitHub](../templates/github/support-sync.yml) e [Azure](../templates/azure-pipelines/support-sync.yml) ilustram autenticação e publicação. Não coloque tokens no comando, em arquivos versionados ou logs. Restrinja permissões e visibilidade do site: o título do chamado é publicado como cenário.

O GitHub consulta issues abertas e fechadas em páginas de 100, excluindo PRs. O Azure consulta IDs por WIQL, busca detalhes em lotes de 200 e exige correspondência exata da tag. Ambos exigem etiqueta de inclusão e componente; triagem e vínculos são explícitos. Falhas de rede, autorização, resposta inválida ou marcação incorreta interrompem a execução e preservam o último arquivo válido. O transporte aceita somente o host HTTPS do provedor, não segue redirecionamentos e limita cada resposta a 10 MiB. A execução tem timeout de 45 segundos por requisição; o job pode ser executado novamente após falha.

## Verificação local

Na raiz deste repositório, com Dart e OpenSSL instalados:

```sh
dart tools/support-sync/github_test.dart
dart tools/support-sync/azure_test.dart
dart tools/support-sync/sync_test.dart
dart tools/support-sync/transport_test.dart
```

O teste de transporte usa servidor TLS local e credencial fictícia, sem acesso aos provedores. Ele cobre autenticação, métodos e JSON, geração de snapshots dos dois provedores, rejeição de redirecionamento e erro HTTP, origem inesperada e preservação do snapshot em falha. Certificados de teste são aceitos apenas nesse teste. A validação com permissões e dados reais de cada organização, incluindo o fluxo de publicação, continua necessária antes de habilitar o agendamento.

## Abertura interativa de chamado

O comando independente `tools/support-sync/create.dart` pode criar uma issue ou um work item quando não houver ferramenta autorizada do cliente. Ele não pesquisa duplicatas: consulte o destino, inclusive itens encerrados, antes de criar. A [skill de suporte](agent-tools.md#suporte-sem-morphix-no-aplicativo) orienta coleta, revisão e confirmação. O gerador `draft.dart` da skill produz `title` e `body` que podem ser copiados para o JSON abaixo; confira se o rascunho está completo e remova dados pessoais, segredos, caminhos e referências privadas.

```json
{
  "provider": "github",
  "repository": "equipe/design-system",
  "visibility": "private",
  "title": "[Suporte] Botão — texto cortado",
  "body": "Descrição e passos revisados",
  "labels": []
}
```

Para Azure, use `"provider": "azure"`, `"organization"`, `"project"` e `"workItemType"` (por exemplo, `"Bug"`) no lugar de `repository`. Escolha um tipo compatível com o processo do projeto. `visibility` deve ser `public`, `private` ou `unknown`: é uma declaração para revisão, não uma verificação automática. Não há etiquetas automáticas; inclua `labels` apenas após revisar os efeitos no site. O Azure recebe o corpo como texto escapado em HTML; não são enviados anexos ou comentários.

```sh
dart tools/support-sync/create.dart chamado.json
dart tools/support-sync/create.dart chamado.json --create
```

O primeiro comando só imprime uma prévia local. O segundo exibe novamente destino, visibilidade e payload exato e exige digitar `CREATE` em um terminal interativo; não aceita confirmação por pipe. A confirmação vale para o conteúdo carregado nessa execução. Configure `MORPHIX_SUPPORT_CREATE_TOKEN` como segredo Bearer separado, com permissão mínima de escrita no destino; a variável de leitura da sincronização não é usada. O token não aparece na prévia. Para Azure use um token Bearer autorizado; PAT via Basic não é implementado.

Se o provedor não confirmar a criação, o resultado pode ser incerto. Consulte o rastreador antes de tentar novamente para evitar duplicatas. A ferramenta valida resposta e monta o link a partir do destino e ID, sem seguir redirecionamentos nem repetir envios. Alguns processos Azure exigem campos adicionais que este comando não preenche; nesse caso use o cliente do rastreador. A visibilidade, permissões e o envio real com cada provedor ainda exigem validação no ambiente da equipe.

Teste local sem credenciais ou envios externos: `dart tools/support-sync/create_test.dart` (Dart e OpenSSL).
