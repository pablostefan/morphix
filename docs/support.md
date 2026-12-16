# Suporte no Impact Center

Acesse **Impacto → Suporte** ou `?view=impact&section=support`. O Studio usa o índice do Impact Center para abrir a PR e a versão da correção. Clique no componente para consultar o grafo da branch selecionada. Na demonstração, os chamados são fictícios.

## Teste local

Salve o exemplo como `support.json` e escolha **Abrir JSON local**. O Studio mantém os registros em memória enquanto o Impact Center estiver aberto. **Fechar arquivo local** restaura a lista anterior. O arquivo não é enviado ao servidor. Ao navegar para o grafo, PR ou versão, os respectivos identificadores entram na URL.

```json
{
  "schemaVersion": 1,
  "issues": [
    {
      "id": "#108",
      "componentId": "ds_button",
      "scenario": "Texto cortado com fonte ampliada",
      "status": "pending"
    },
    {
      "id": "#107",
      "componentId": "ds_badge",
      "scenario": "Contraste baixo no modo escuro",
      "status": "confirmed",
      "fixPr": "41",
      "cutId": "v1-4-0-rc-2"
    }
  ]
}
```

Se o índice tiver `teamScope`, inclua o mesmo valor na raiz do arquivo. Se estiver ausente, omita o campo. O Studio rejeita o arquivo inteiro quando há escopo diferente, identificador duplicado ou registro inválido.

## Triagem e entrega

A [skill de suporte](agent-tools.md#suporte-sem-morphix-no-aplicativo) ajuda a abrir o chamado no rastreador. A equipe escolhe entre uma lista manual e a sincronização agendada com GitHub Issues ou Azure Boards.

- Use um `id` único e estável por chamado, o `componentId` do grafo e um `scenario` anonimizado. O campo opcional `url` aceita HTTPS sem credenciais e abre o registro original.
- Registre o chamado como `pending` até a triagem. Use `excluded` para causas externas ao DS e `confirmed` para defeitos comprovados. Cada confirmado conta uma vez por componente. Abra o filtro de componente para ver os totais em ordem de recorrência.
- Apenas em confirmados, informe `fixPr` como texto numérico sem `#`. Após verificar a entrega no relatório da versão, acrescente `cutId` com o identificador de `cuts[].id` do índice. Uma PR aberta ou integrada não comprova entrega.
- O filtro de versão conta chamados confirmados com entrega registrada. Dois chamados resolvidos pela mesma PR contam como dois. Os vínculos são declarados pela equipe. Quando o histórico já expirou, os identificadores continuam visíveis sem links internos.

## Lista compartilhada

No site estático da equipe, disponibilize o arquivo revisado em `_morphix/impact/support.json`, ao lado de `index.json`. Mantenha uma cópia na origem da publicação. O job de sincronização é independente da comparação visual das PRs. A aba consulta o arquivo ao abrir e funciona sem ele.

A visibilidade do site se aplica a **todo o arquivo**, inclusive campos que o Studio ignora. Não publique dados privados, anexos, links restritos ou trechos de atendimento em um site público. O escopo evita misturar equipes e não substitui o controle de acesso.

## Sincronização agendada

Use um rastreador por site de equipe. O job consulta chamados abertos e fechados e substitui a lista a cada execução bem-sucedida. Ele não altera os chamados. O app consumidor dispensa instalação do Morphix.

Para configuração, testes locais e limites dos conectores, consulte [Conectores de suporte](support-connectors.md).

**Antes de habilitar**, confira quem pode ler o site, o histórico da publicação e o rastreador. O título vira o cenário e futuras edições também serão publicadas. O arquivo revela o repositório ou projeto, número, URL do chamado, componente, triagem e vínculos. Corpo, comentários e anexos ficam de fora. Use apenas destinos com visibilidade compatível e restrinja quem pode aplicar etiquetas. Para publicar resumos anonimizados de chamados privados, mantenha a lista manual.

### Marcação no rastreador

| Etiqueta do GitHub ou tag do Azure Boards | Uso |
| --- | --- |
| `morphix-support` | Inclui o chamado em um site sem escopo. Se o índice contiver `teamScope: checkout`, use `morphix-support-checkout` no lugar dela. |
| `mx-component:ds_button` | Obrigatória. Informe o ID do componente no grafo. |
| `mx-status:confirmed` | Opcional. Aceita `pending` (padrão), `confirmed` ou `excluded`. Fechar o chamado não confirma defeito. |
| `mx-pr:41` | Opcional, apenas após confirmação. Identifica a PR da correção. |
| `mx-cut:v1-4-0-rc-2` | Opcional, exige a PR. Use o ID do corte após verificar a entrega. |

Use um único valor por campo. Remover a etiqueta de inclusão retira o chamado da próxima lista, inclusive quando ela ficar vazia. Isso não apaga publicações anteriores do histórico. Erros de consulta, marcação inválida ou escopo divergente interrompem a atualização.

### Instalação no repositório da equipe

1. Publique o Impact Center estático com `_morphix/impact/index.json`. Copie [tools/support-sync](../tools/support-sync/) para o mesmo caminho na branch principal do repositório da equipe. Execute apenas código confiável, fora de pipelines de PR.
2. Configure um dos modelos abaixo. O comando `dart tools/support-sync/sync.dart <raiz-do-site>` usa Dart standalone e recebe `MORPHIX_SUPPORT_TOKEN` como segredo Bearer. Para validar sem publicar, execute em uma cópia do site e abra o JSON gerado no Studio.
3. A saída inclui `syncSource`. O job recusa substituir uma lista manual ou de outra origem. Para migrar, faça backup, transfira a triagem para as etiquetas, valide em uma cópia sem a lista anterior e só então retire o arquivo antigo do destino. Preserve o arquivo gerenciado nos demais deploys.
4. Para pausar, desative o agendamento. A última lista permanece disponível até ser retirada do site.

#### GitHub Issues e Pages

Copie [support-sync.yml](../templates/github/support-sync.yml) para `.github/workflows/`. O modelo lê as issues do próprio repositório (`MORPHIX_SUPPORT_PROVIDER=github` e `GITHUB_REPOSITORY` automático), ignora PRs e publica apenas o JSON na raiz de `gh-pages`. Configure a variável `MORPHIX_SCOPE` se houver escopo. Teste em **Actions → Morphix support → Run workflow** na branch padrão. A agenda roda a cada hora no minuto 17.

O workflow usa leitura de issues e escrita de conteúdo. Pushes com `GITHUB_TOKEN` não disparam o build automático do Pages por branch. Nesse caso, configure `MORPHIX_PAGES_TOKEN` com escrita de conteúdo limitada ao repositório ou inclua o arquivo no deploy próprio do site. Se outra publicação avançar a branch, o push falha sem forçar a atualização. Rode novamente a partir da nova versão.

#### Azure Boards e Blob Storage

Copie o [modelo de passos](../templates/azure-pipelines/support-sync.yml) para `templates/azure-pipelines/`. Use um agente Linux com Dart e Azure CLI disponíveis. Conceda à identidade do pipeline leitura dos itens do projeto e à conexão de serviço leitura e gravação no contêiner do site. O modelo usa `MORPHIX_SUPPORT_PROVIDER=azure`, `MORPHIX_AZURE_ORG`, `MORPHIX_AZURE_PROJECT` do projeto atual e `System.AccessToken` como Bearer. O upload condicional verifica o ETag ou exige que o arquivo ainda não exista.

```yaml
trigger: none
pr: none
schedules:
  - cron: '17 * * * *'
    branches:
      include: [main]
    always: true
pool:
  name: LinuxComDart
steps:
  - checkout: self
  - template: templates/azure-pipelines/support-sync.yml
    parameters:
      azureSubscription: conexao-do-site
      storageAccount: exemplostorage
      organization: exemplo
      # scope: checkout
```

Restrinja a conexão de serviço e a execução à branch confiável. Ajuste o parâmetro `container` se o site estiver fora de `$web`.

## Testes de regressão

Em **Impacto → Suporte**, cada defeito confirmado começa como **Aguardando teste**. Uma entrega com `cutId` e sem evidência correspondente aparece como **Corrigido sem teste comprovado**. A ausência do arquivo de evidências também produz esse estado. **Regressão coberta** indica que o mesmo teste falhou na base e passou na correção indicada. A prova vale para os commits exibidos. Continue rodando o teste na suíte regular para detectar novas regressões.

### Do chamado à prova

1. Confirme o defeito e revise a anonimização do cenário. Peça à IA do cliente para usar a [skill de regressão](../plugins/morphix/skills/morphix-regression/SKILL.md) com o ID do chamado. O MCP `morphix_regression_context` fornece contexto somente leitura. Confira se o resultado esperado foi informado e se a asserção reproduz o problema.
2. Na PR de correção, inclua um arquivo com um único `testWidgets` independente. Use `expect` diretamente no arquivo e dados fictícios. O teste precisa compilar nas duas versões. Revise o teste, as dependências e a correção. Vincule `fixPr` ao chamado e aguarde a atualização do `support.json`.
3. Execute o verificador em ambiente descartável, sem segredos, apenas com commits confiáveis. Ele executa código Flutter das duas revisões. Copie [tools/regression](../tools/regression/) para o repositório. Use Git, tar, Dart e o Flutter do projeto em Linux ou macOS. No diretório do pacote Flutter, com o histórico disponível e uma cópia do site em `site`, execute por exemplo para uma correção de um commit:

```sh
dart tools/regression/verify.dart --site site --issue '#107' --pr 41 \
  --test test/regressions/issue_107_test.dart \
  --base "$(git rev-parse HEAD^)" --head "$(git rev-parse HEAD)"
```

Em monorepo, ajuste o caminho do script e do site. Use SHAs completos e uma base ancestral anterior a toda a correção. O script extrai duas cópias do repositório com `git archive`, leva apenas o teste do commit corrigido para a base e roda `flutter pub get` e `flutter test --no-pub --machine` em cada uma. Arquivos locais, submódulos e arquivos excluídos do arquivo Git não acompanham a cópia. Fixe SDK e dependências para tornar o resultado reproduzível.

A prova exige sucesso na correção e uma falha de expectativa identificada pelo Flutter na base, com o mesmo nome de teste. Um teste ignorado, erro de compilação, exceção genérica, saída incompatível ou sucesso em ambas as versões impede o registro. O comando retorna erro e preserva o último arquivo válido. A revisão humana determina se a asserção representa a causa do chamado.

### Automação no GitHub

Para um pacote na raiz, copie [o workflow](../templates/github/regressions.yml) para `.github/workflows/` e ajuste a versão do Flutter e, se houver dependência privada, o acesso somente leitura antes do `pub get`. O modelo verifica arquivos adicionados ou modificados em `test/regressions/` após o merge de uma PR interna na branch padrão:

| Arquivo | Chamado |
| --- | --- |
| `issue_107_test.dart` | `#107` |
| `issue_DEMO-103_test.dart` | `DEMO-103` (letras maiúsculas, hífen e número) |

O número da PR precisa coincidir com `fixPr`. A **base** é o commit anterior ao merge (`merge_commit_sha^1`), não o `base.sha` do evento, que pode estar defasado. Merge por rebase de vários commits não é suportado: a base já contém parte da correção e o teste é rejeitado como `passed-on-base`. O job é independente do diff visual, roda um de cada vez (`concurrency`) e, se o deploy do Morphix avançar o `gh-pages` no meio, refaz o rebase e tenta publicar até 4 vezes. Em outros provedores use o mesmo comando em job confiável após a integração.

O modelo lê a branch `gh-pages` e publica somente `_morphix/impact/regressions.json`. Valem os mesmos cuidados de acesso e token da sincronização. O deploy do pipeline do Morphix preserva esse arquivo (validado no playground). Remova os registros antigos conforme a política de retenção da equipe, inclusive ao retirar um chamado do suporte. A associação do chamado à PR (`fixPr`) é dado de triagem: com lista manual, grave-a no `support.json` **antes** do merge.

### Diagnóstico de falhas

O verificador nunca grava evidência em caso de falha e informa um código (também no resumo da execução do GitHub Actions):

| Código | Significado | Saída |
| --- | --- | --- |
| `compile-or-infra` | Nenhum teste rodou (erro de compilação, arquivo ausente, falha de infraestrutura). Não é regressão. | 2 |
| `infra-or-input` | Argumento, site, escopo, git ou Flutter inválidos. | 2 |
| `passed-on-base` | O teste passou na base: não reproduz o defeito. | 1 |
| `failed-on-head` | O teste não passou na correção. | 1 |
| `skipped` | O teste foi ignorado. | 1 |
| `not-an-assertion` | A base falhou por exceção, timeout ou erro que não é uma expectativa do Flutter. | 1 |
| `inconsistent-output` | Saída do Flutter incompatível com o esperado. | 1 |

O MCP (`morphix_regression_context`) lê o mesmo arquivo e informa a cobertura comprovada (teste, commits e PR) ou o motivo de não haver prova: arquivo ausente, sem registro, escopo divergente, ou componente, cenário ou PR que não correspondem mais ao chamado.

### Contrato das evidências

O arquivo contém `schemaVersion: 1`, o mesmo `teamScope` do índice quando presente e uma lista `regressions` com uma prova por `issueId`. Cada entrada inclui `componentId`, `scenario`, `fixPr`, `testPath`, `baseSha`, `headSha`, `before: "failed"` e `after: "passed"`. A lista é separada da triagem para sobreviver à sincronização. O Studio exige coincidência do chamado confirmado, componente, cenário e PR. Alterar o cenário exige nova verificação. Em um JSON local, inclua a lista no próprio arquivo de suporte para simular a visualização. A origem dos dados deve ser confiável, pois o Studio não autentica o conteúdo do JSON.
