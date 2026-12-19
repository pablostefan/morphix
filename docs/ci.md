# Morphix na CI

Toda a pipeline do Morphix está na CLI: `dart run morphix ci`. Ela roda em qualquer CI que tenha Flutter e Node.js 20+. GitHub Actions, Azure Pipelines e GitLab CI têm um adaptador pronto de poucas linhas. O fluxo completo, com fluxogramas, está no doc [Como o Morphix funciona](https://claude.ai/artifact/GQBzPDBUQr8Wkr9FAZryi2).

| Evento | O que o `morphix ci` faz |
| --- | --- |
| Push na branch principal | Compila o catálogo, publica em `<destino>/<branch>/` e atualiza o Studio na raiz. Esse build vira a **Base** das PRs. |
| PR aberta ou atualizada | Compila o **Head**, pega a Base publicada (ou compila a Base na hora), faz o pixel diff em Light e Dark, publica o preview, comenta na PR e marca o status **Morphix Visual Review**. |
| PR de fork | Só compila. Não publica e não usa segredos (aviso `MX-304`). |
| PR fechada | Remove o preview da branch. |
| Label de aprovação ou `/morphix approve` | Reavalia o status com o resultado guardado no comentário, sem recompilar. |

Abra `/playground.html` na raiz do site publicado para explorar os componentes.
Uma URL como `playground.html#component=ds_button&story=primary` abre uma
variação específica. O Studio continua na raiz para revisão e comparação de PRs.

No destino `gh-pages`, um push bem-sucedido da branch padrão também publica
`morphix-playground-static/`, snapshot exclusivo do Playground. PRs não alteram
esse snapshot e preservam o Studio já instalado na raiz. Os nomes
`morphix-playground-static` e `playground.html` são reservados e não devem ser
usados por branches. A publicação confere o commit atual da
branch padrão antes de cada tentativa; se a consulta ou o build falhar, o
último snapshot publicado permanece disponível. Ele pode ficar desatualizado
até a próxima execução bem-sucedida. Bucket e artifact não publicam esse
snapshot. Antes do primeiro push bem-sucedido, o Playground fica indisponível.

No repositório consumidor, mantenha o gatilho `push` da branch padrão sem
filtros de caminhos. Assim, correções em dependências, temas e tokens também
reconstroem o catálogo. Use SDK e Studio com suporte ao Playground e habilite
`a11y.enabled` para publicar a leitura simulada. Recarregue a página depois do
deploy e confira a branch no cabeçalho.

A **Galeria** abre em `playground.html`. Cada cartão visível carrega a primeira
story do componente no build Flutter publicado. As miniaturas compartilham
um único motor Flutter e são desmontadas ao sair da área visível. Ao voltar,
a story é criada novamente com sua animação de entrada, sem repetição forçada.
Regenere o catálogo e publique o build Flutter junto com o Studio para que
ambos usem o mesmo modo de prévia. Selecione o cartão para abrir
os detalhes e use **Galeria** para voltar à busca e à posição anteriores.
Links diretos como `playground.html#component=ds_button&story=primary` continuam
abrindo a story. Em catálogos grandes, mantenha a primeira story leve e sem
efeitos externos, pois várias prévias podem ser executadas ao mesmo tempo.
A opção de pausar animações desativa os tickers Flutter nas miniaturas e começa
ativada quando o navegador indica preferência por movimento reduzido.

Para encontrar `DsButton` também por “Botão de ação”, declare
`@Morphix(figmaName: 'Botão de ação')` na classe. O gerador inclui o nome da
classe e o nome de design no manifesto. A busca ignora acentos, espaços,
pontuação e diferenças de caixa. O nome é opcional e mantido no código,
sem consulta à API do Figma. Catálogos anteriores continuam usando título e ID.

O Playground organiza o catálogo em quatro grupos recolhíveis, na ordem Fundamentos,
Componentes, Páginas e Fluxos. Fundamentos mostra uma entrada por tipo de token
publicado (Cores, Espaçamento, Raio dos cantos e Duração). A busca aceita o nome
da categoria ou a referência do token e expande os grupos com resultados.
O painel de detalhes tem as abas Propriedades, Implementação e Acessibilidade.

Em **Solicitar evolução**, clique na prévia para marcar um ponto ou arraste
para selecionar uma área. Pelo teclado, pressione Enter na prévia e mova o
ponto com as setas. Informe o problema e o resultado esperado. **Enviar ao Teams**
encaminha a solicitação ao fluxo do canal configurado, sem sair do Playground.
O aceite do fluxo não confirma a publicação no canal nem cria PBI.

O envio exige a [API autenticada do Playground](../tools/review-worker/README.md#solicitações-do-playground-para-teams)
na mesma origem. GitHub Pages sozinho só serve a interface. Configure a sessão
autenticada e o canal antes de disponibilizar o envio para a equipe.

O link aponta para a story e inclui versão, tema, escala, marca quando definida
e coordenadas proporcionais. A marcação é sobre a prévia ao vivo, sem captura
de imagem. Se a versão publicada mudar, o Playground avisa e omite a marcação.
As propriedades editadas só entram no link quando você seleciona essa opção.
Elas podem incluir textos. Revise o conteúdo antes de compartilhar. Use uma
URL acessível à equipe e mantenha webhooks e tokens fora do site estático.

O campo opcional `tokens` publica referência, categoria e valor de constantes
públicas reconhecidas nos arquivos ou pastas com `token` ou `tokens` no nome,
dentro de `lib/` nas pastas verificadas. Veja os valores em
`playground.html#view=tokens` ou filtre por tipo, por exemplo em
`playground.html#view=tokens&category=spacing`. Temas dinâmicos podem não aparecer.
O campo `importUri` indica o arquivo de definição no pacote. Ao usar o exemplo
fora dele, prefira a biblioteca pública que exporta o componente.

A aba Implementação mostra e copia somente a chamada do widget. O manifesto
v1 traz o exemplo inicial em `stories[].code` quando o gerador consegue
representá-lo com segurança. O campo opcional `stories[].codeBindings` indica
o tipo e o intervalo de cada valor editável na chamada original (índices UTF-16,
fim exclusivo). Assim, as alterações em Propriedades atualizam o exemplo.
Callbacks habilitados são exemplos vazios, que você deve preencher com a ação
do app. Se faltar o mapeamento de uma propriedade alterada, o Playground
oculta o exemplo até que você restaure os valores originais.

A leitura e os achados correspondem à captura da
story original na escala indicada e não substituem um teste em aparelho.

Quando não há prévia publicada da Base, o Morphix tenta reconstruí-la em uma
worktree do commit histórico. O catálogo usa o `morphix.yaml` dessa versão,
quando presente, e o SDK dessa versão, quando disponível. Repositórios externos
ignorados pelo Git não são copiados para a worktree: se a Base depender de um
deles, disponibilize a versão histórica correspondente ou publique a prévia da
Base. Se a reconstrução falhar, a comparação visual pode ser ignorada; consulte
as notas e os logs da execução.

## Revisão por convite

Para solicitar ajustes e aprovar visualmente sem conta no GitHub, consulte [Revisão por convite](review.md). A integração é opcional e mantém o gate técnico independente.

## Equipes em um monorepo

Quem já usa uma configuração única pode continuar com `ci run --config`. Para escolher jobs por equipe, crie `morphix.workspace.yaml` na raiz Git. Cada escopo tem um identificador único em minúsculas e um `morphix.yaml` próprio. Para um pacote na raiz, use `config: morphix.yaml` e declare `paths` explicitamente (por exemplo, `[lib, test, pubspec.yaml]`). A própria configuração da raiz sempre dispara esse escopo.

```yaml
scopes:
  ui:
    config: packages/ui/morphix.yaml
    paths: [shared/tokens, pubspec.lock]
  checkout:
    config: apps/checkout/morphix.yaml
    paths: [shared/tokens]
```

Para pacotes em subdiretórios, a pasta que contém cada configuração já é monitorada. Em `paths`, inclua arquivos ou diretórios adicionais relativos à raiz, sem glob, barra final ou `..`. Esses caminhos só disparam jobs. O catálogo continua usando `widgets_dirs` do respectivo pacote. Um consumidor sem entrada no arquivo não ganha um job. Uma alteração em `shared/tokens` seleciona ambos. Mover um arquivo entre pacotes inclui origem e destino.

Para começar sem hospedagem, use em **cada** `morphix.yaml` do exemplo, com o `pubspec.yaml` ao lado:

```yaml
widgets_dirs: [lib]
previews:
  target: artifact
```

Rode de um pacote que já tenha a dependência do Morphix resolvida, por exemplo `packages/ui`:

```bash
dart run morphix ci scopes --workspace ../../morphix.workspace.yaml
dart run morphix ci scopes --workspace ../../morphix.workspace.yaml --from origin/main --to HEAD
dart run morphix ci scopes --workspace ../../morphix.workspace.yaml --scope checkout
```

Sem `--from`, o comando lista todos os escopos. Com `--from`, compara desde o ancestral comum até `--to` (padrão `HEAD`). Use o checkout do alvo e histórico completo. O plano lê as configurações do disco e considera apenas alterações commitadas para o filtro Git. Alterar o arquivo de workspace seleciona todos. O filtro opcional `--scope` restringe a seleção. Referências inválidas, configurações ausentes e escopos desconhecidos geram erro.

Exemplo de saída para uma alteração exclusiva de UI:

```json
{"include":[{"scope":"ui","config":"packages/ui/morphix.yaml","package":"packages/ui"}]}
```

O comando imprime a matriz e termina. Para executar os jobs no GitHub Actions, o exemplo abaixo usa uma PR com token somente leitura. A primeira etapa resolve a CLI a partir de um pacote fixo. O segundo job usa um checkout separado por escopo. Use versões da action e do SDK com suporte a `scopes`.

```yaml
on: pull_request
permissions:
  contents: read
jobs:
  plan:
    runs-on: ubuntu-latest
    outputs:
      matrix: ${{ steps.scopes.outputs.matrix }}
    steps:
      - uses: actions/checkout@v4
        with:
          fetch-depth: 0
          persist-credentials: false
      - uses: subosito/flutter-action@v2
        with:
          channel: stable
      - id: scopes
        working-directory: packages/ui
        env:
          BASE: ${{ github.event.pull_request.base.sha }}
          HEAD_SHA: ${{ github.event.pull_request.head.sha }}
        run: |
          flutter pub get
          matrix=$(dart run morphix ci scopes --workspace ../../morphix.workspace.yaml --from "$BASE" --to "$HEAD_SHA")
          echo "matrix=$matrix" >> "$GITHUB_OUTPUT"
  review:
    needs: plan
    if: needs.plan.outputs.matrix != '{"include":[]}'
    runs-on: ubuntu-latest
    strategy:
      fail-fast: false
      matrix: ${{ fromJSON(needs.plan.outputs.matrix) }}
    steps:
      - uses: actions/checkout@v4
        with:
          fetch-depth: 0
          persist-credentials: false
      - uses: pablostefan/morphix@main
        with:
          config: ${{ matrix.config }}
          scope: ${{ matrix.scope }}
          team-sites: ${{ matrix.teamSites }}
```

A action nomeia o artefato `morphix-site-<escopo>`. Para outros provedores, defina `MORPHIX_SCOPE` no job e use `ci run --config` com o caminho absoluto da configuração. O escopo diferencia comentários e status quando há permissão de escrita. Mantenha o mesmo identificador ao reavaliar a PR. A aprovação por label continua sujeita à configuração de cada equipe. Não entregue segredos ou credenciais de escrita a código de PRs não confiáveis.

Quando GitHub Actions e Azure Pipelines avaliam a mesma PR com configurações diferentes, use escopos distintos. Por exemplo, mantenha o GitHub sem escopo e defina `MORPHIX_SCOPE: azure` nas variáveis do pipeline secundário, com destino de prévias próprio. Assim, o comentário e o status `Morphix Visual Review (azure)` não substituem o resultado do GitHub. O escopo também identifica a equipe nos artefatos.

O resumo mostra o veredito da execução e separa a comparação de imagens dos achados de limites visuais e acessibilidade. Mesmo com imagens idênticas, uma combinação de propriedades pode causar um erro de layout e bloquear a revisão. O total de achados inclui os preexistentes. A contagem de novos só aparece com comparação disponível.

### Identificação da equipe e histórico de releases

O Studio e o MCP leem o identificador da equipe em `build.teamScope` do manifesto da prévia e em `teamScope` do índice do Impact Center. Os campos são opcionais. Projetos sem escopo mantêm o formato anterior. No MCP, use [`--root <raiz> --scope ui`](mcp.md#selecionar-uma-equipe-no-workspace) ou `MORPHIX_SCOPE=ui`. Cada equipe mantém os destinos de notificação no próprio `morphix.yaml`. Para identificar impacto entre pacotes, configure [os consumidores do grafo](#consumidores-e-usos-depreciados) na equipe que fornece a biblioteca.

Para habilitar a troca de equipe no Studio, adicione `studio_url` aos escopos que querem compartilhar seus links.

```yaml
scopes:
  ui:
    config: packages/ui/morphix.yaml
    paths: [shared/tokens, pubspec.lock]
    studio_url: https://example.org/ui/
  checkout:
    config: apps/checkout/morphix.yaml
    paths: [shared/tokens]
    studio_url: https://example.org/checkout/
```

Com pelo menos dois endereços distintos, `ci scopes` inclui `teamSites` nos jobs das equipes participantes. A action recebe esse JSON em `team-sites`. Em outras CIs, use `MORPHIX_TEAM_SITES`. Mesmo ao filtrar uma única equipe, o manifesto dela publica em `build.teamSites` todos os identificadores e endereços participantes. Use apenas links HTTPS destinados a esse público, sem credenciais, parâmetros ou fragmentos. Revise esses destinos antes de publicar.

Clique na equipe atual para abrir o diretório. A navegação abre a página inicial da equipe escolhida sem repassar convites, parâmetros da revisão ou o endereço de origem. Cada site mantém seus relatórios e suas permissões. Sem diretório, o Studio mantém o identificador simples.

Reserve um destino e uma URL por equipe. O plano rejeita a mesma branch de Pages, a mesma URL da API de impacto e prefixos iguais ou aninhados no mesmo provedor e bucket. Por exemplo, `ui` e `ui/cards` conflitam. Já `ui` e `ui-kit` podem coexistir. O plano não provisiona sites nem controla acesso.

No armazenamento estático, a CI confere o escopo do índice antes de atualizar o histórico. Se o índice for ilegível ou pertencer a outro escopo, a atualização do Impact Center falha e preserva o histórico anterior. Ao habilitar um escopo em um projeto com histórico sem identificação, use um destino novo. Mantenha o anterior disponível para consulta. Artefatos isolados de CI não acumulam histórico entre execuções por conta própria.

Com `storage: api`, o servidor precisa validar o campo `teamScope` nas gravações e devolvê-lo no índice. Mantenha endpoints separados. Antes de usar em releases, valide o armazenamento e os filtros de tags de cada equipe.

## Instalação por CI

`dart run morphix init` detecta a CI pelo repositório. Para escolher, use `--ci github|azure|gitlab|none`.

### GitHub Actions

```yaml
# .github/workflows/morphix.yml
name: Morphix
on:
  push:
    branches: [main]
  pull_request:
    types: [opened, synchronize, reopened, closed, labeled, unlabeled]
  issue_comment:
    types: [created]
permissions:
  contents: write       # gh-pages
  pull-requests: write  # comentário
  checks: write         # status Morphix Visual Review
  issues: write         # labels e /morphix approve
jobs:
  morphix:
    if: >-
      (github.event_name != 'issue_comment' && github.event.action != 'labeled' && github.event.action != 'unlabeled') ||
      (github.event_name == 'issue_comment' && github.event.issue.pull_request && startsWith(github.event.comment.body, '/morphix')) ||
      github.event.label.name == 'morphix-approved'
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
        with:
          fetch-depth: 0
      - uses: pablostefan/morphix@main
```

Entradas da Action: `config`, `token`, `flutter-channel`, `flutter-version`, `node-version` e `studio-ref`. Saídas: `verdict` e `preview-url`.

### Azure Pipelines

```yaml
# azure-pipelines-morphix.yml
trigger:
  branches:
    include: [main]
schedules:               # limpeza de previews de PRs fechadas (veja abaixo)
  - cron: '0 3 * * *'
    displayName: Remove previews of closed PRs
    branches:
      include: [main]
    always: true
resources:
  repositories:
    - repository: morphix
      type: github
      name: pablostefan/morphix
      ref: refs/heads/main
      endpoint: <sua service connection do GitHub>
pool:
  vmImage: ubuntu-latest
steps:
  - template: templates/azure-pipelines/morphix.yml@morphix
    # parameters:
    #   azureSubscription: <service connection ARM>  # previews em Azure Blob
```

1. Crie o pipeline apontando para esse arquivo.
2. Em **Branch policies** da `main`, adicione-o em **Build validation**. É isso que roda o Morphix nas PRs.
3. Dê ao **Build Service** do projeto a permissão **Contribute to pull requests**. O Morphix usa o `System.AccessToken` para comentar e marcar o status.

O Azure DevOps não avisa quando uma PR fecha. O bloco `schedules` roda o pipeline uma vez por dia e, nessa execução, o Morphix só faz a limpeza (veja [Limpeza de previews](#limpeza-de-previews-de-prs-fechadas)). O `System.AccessToken` também precisa poder ler PRs, o que o **Build Service** já faz por padrão.

#### Azure Pipelines com repositório no GitHub

Quando o código fica no GitHub e o pipeline roda no Azure DevOps:

1. Crie uma variável secreta `MORPHIX_TOKEN` no pipeline com um PAT do GitHub (`Pull requests: Read & write` e `Commit statuses: Read & write` em tokens fine-grained, ou escopo `repo` no token clássico).
2. O Morphix detecta `BUILD_REPOSITORY_PROVIDER=GitHub` automaticamente, comenta na PR do GitHub e posta o status do commit (fazendo fallback automático de Check Run para Commit Status quando o token é um PAT). No Commit Status, que não tem estado neutro, o resultado informativo (`fail_on_changes: false`) é publicado como `success` com a descrição "(informativo)", em vez de ficar `pending` sem conclusão.
3. Para publicar a página na Azure, configure `target: bucket` com `provider: azure`, `name: '$web'` e passe `azureSubscription` ao template.

Veja o passo a passo completo (criação da Storage Account `$web`, RBAC, Service Connections e troubleshooting) em [docs/azure-pipelines-github.md](azure-pipelines-github.md).

### GitLab CI

```yaml
# .gitlab-ci.yml
include:
  - remote: https://raw.githubusercontent.com/pablostefan/morphix/main/templates/gitlab/morphix.gitlab-ci.yml
```

Crie a variável mascarada `MORPHIX_GITLAB_TOKEN` com um project access token de escopo `api`. O `CI_JOB_TOKEN` não pode escrever no MR.

O GitLab também não avisa quando o MR fecha. Crie um **Pipeline schedule** diário na branch padrão (**CI/CD > Schedules**): nessa execução o Morphix só faz a limpeza.

### Limpeza de previews de PRs fechadas

No GitHub o evento de PR fechada remove o preview na hora, e todo `ci run` que publica (push, PR aberta ou atualizada, PR fechada) também remove, ao final, os previews de branches sem PR aberta (`previews.prune_on_run`, ligado por padrão). Isso cobre PRs fechadas enquanto o job estava fora do ar, branches apagadas e previews de `workflow_dispatch`. A poda usa o mesmo token do job (`pull-requests: write` já dá a leitura das PRs) e nunca remove a branch principal, a branch da execução nem a Base dela. Se a poda falhar (token sem acesso, API fora do ar, push recusado), o preview da execução já foi publicado e o diff visual segue normal: a falha vira a nota `MX-305` no comentário. Se qualquer página da lista de PRs falhar, nada é removido. Desligue com:

```yaml
previews:
  prune_on_run: false
```

Onde esse evento não existe, o pipeline agendado roda `dart run morphix ci prune`: lista as PRs abertas pela API da plataforma e remove do destino todo preview cuja branch não tem PR aberta (a branch principal nunca é removida). O `run` já faz isso sozinho quando detecta uma execução agendada (`BUILD_REASON=Schedule`, `CI_PIPELINE_SOURCE=schedule` ou `GITHUB_EVENT_NAME=schedule`). Use `--dry-run` para simular a remoção. No Azure Blob, o [parâmetro `pruneDryRun`](azure-pipelines-github.md#publicação-incremental-e-limpeza-no-azure-blob) ativa a estimativa de arquivos e bytes no agendamento sem excluir dados. No destino `artifact` não há nada para limpar.

### Outra CI

Instale Flutter e Node.js 20+ e rode dentro do app de catálogo:

```bash
flutter pub get
dart run morphix ci --config ../morphix.yaml
```

Sem integração de PR, o comentário sai no log e em `.morphix/comment.md` (aviso `MX-402`). Variáveis como `MORPHIX_BRANCH`, `MORPHIX_BASE_BRANCH`, `MORPHIX_SHA` e `MORPHIX_PR_URL` descrevem a execução. `dart run morphix ci context` mostra o que foi detectado.

## Destino dos previews

```yaml
# morphix.yaml
previews:
  target: gh-pages   # gh-pages | bucket | artifact
```

| Destino | Quando usar | Link na PR |
| --- | --- | --- |
| `gh-pages` | Repo público no GitHub, ou GitHub Enterprise com Pages privado | Sim |
| `bucket` | Repos privados, Azure DevOps e GitLab. Fica atrás do CDN ou da rede da empresa | Sim |
| `artifact` | Nada pode ser publicado. Os previews ficam no artifact `morphix-site` da execução | Não |

### Links da PR no GitHub

Com `target: gh-pages` e sem `previews.public_url`, o Morphix consulta o campo `has_pages` do repositório. Se o Pages estiver desativado ou a consulta falhar, a comparação continua, mas o comentário omite os links e miniaturas do Studio. O check aponta para a execução do CI e a saída `preview-url` fica vazia. Para revisar localmente, sirva a raiz da branch de publicação com `python3 -m http.server 8771 --bind 127.0.0.1` e abra `http://127.0.0.1:8771/`.

O campo confirma que o Pages está habilitado, sem garantir que o deploy já terminou. Para outra hospedagem ou domínio personalizado, configure `previews.public_url`. O Morphix respeita essa URL sem consultar o Pages.

### gh-pages: tamanho do site

O GitHub Pages recusa sites com mais de 1 GB: o deploy estoura o tempo e os previews dão 404. Cada preview tem o `main.dart.js` do catálogo (uns 3 MB) e o runtime do Flutter web (`canvaskit/`, uns 37 MB), que é igual em todas as branches compiladas com a mesma versão do Flutter. Por isso, no `gh-pages`, o Morphix guarda uma cópia só do runtime por revisão do engine:

```text
gh-pages/
├── index.html, assets/        Studio
├── _morphix/canvaskit/<rev>/   runtime do Flutter, uma cópia por revisão do engine
├── main/                       preview da branch principal (sem canvaskit/)
└── feat-x/                     preview de uma branch (sem canvaskit/)
```

Ao publicar, o `canvaskit/` de cada preview vai para `_morphix/canvaskit/<rev>/` (a revisão vem do `engineRevision` do `flutter_bootstrap.js`), e o `flutter_bootstrap.js` do preview ganha um trecho marcado com `morphix:shared-runtime` que passa `config.canvasKitBaseUrl: "../_morphix/canvaskit/<rev>/"` ao `_flutter.loader.load()` (a opção documentada do Flutter web para carregar o CanvasKit de outro lugar). O caminho é relativo ao `<base href>` do preview, então vale para o Studio, para o iframe "Ao vivo" e para o link direto de componente. Previews publicados antes da opção são migrados no próximo commit do Morphix no `gh-pages`, e revisões que nenhum preview usa mais são apagadas. Um preview cujo bootstrap não tem `engineRevision` ou a chamada `_flutter.loader.load(` no início de uma linha (template próprio ou Flutter antigo) fica como está, com o próprio `canvaskit/`.

O build não muda: o Head e a Base são comparados com o build original, e a Base baixada do `gh-pages` volta a ter o `canvaskit/` e o bootstrap sem o trecho antes de ir para o runner de diff. Para voltar a uma cópia por preview:

```yaml
previews:
  share_runtime: false
```

Com a opção desligada, as previews já compartilhadas mantêm a cópia compartilhada (e o trecho no bootstrap) até serem publicadas de novo; só então voltam a ter o próprio `canvaskit/`. As revisões de `_morphix/canvaskit/` que nenhuma preview usa são apagadas nos dois casos. Se a pasta compartilhada de uma revisão sumir, o Morphix tira o trecho do bootstrap e o loader volta ao `canvaskit` padrão.

Nomes de branch que colidem com pastas do site (começam com `_` ou `.`, ou são `assets`) são publicados como `b-<nome>`, por exemplo `_morphix` vira `b-_morphix`.

Depois de cada publicação no `gh-pages`, o Morphix mede o site (sem o `.git`) e escreve o tamanho no log. Passando de `previews.size_warn_mb` (padrão `800`; `0` desliga), a execução adiciona a nota `MX-306` no comentário da PR (ou no resumo do job, em push e PR fechada). A nota não muda o status da PR.

```yaml
previews:
  size_warn_mb: 800
```

### Bucket

```yaml
previews:
  target: bucket
  public_url: https://previews.empresa.com/design-system
  bucket:
    provider: s3        # s3, r2, azure ou gcs
    name: ds-previews
    prefix: morphix     # opcional
    region: us-east-1   # s3
    endpoint: https://<conta>.r2.cloudflarestorage.com   # r2
    account: minhaconta # azure
```

O Morphix usa a CLI do provedor que já estiver logada no job: `aws` (S3 e R2), `az` (Azure Blob) ou `gcloud` (GCS). As credenciais nunca vão no `morphix.yaml`. Prefira OIDC:

- **S3:** `aws-actions/configure-aws-credentials` com `role-to-assume`.
- **R2:** chaves em `AWS_ACCESS_KEY_ID` e `AWS_SECRET_ACCESS_KEY`, mais o `endpoint`.
- **Azure Blob:** `azure/login` no GitHub ou o parâmetro `azureSubscription` no template do Azure. A identidade precisa de **Storage Blob Data Contributor**.
- **GCS:** `google-github-actions/auth` com Workload Identity Federation.

O bucket precisa servir arquivos estáticos em `public_url`. O Studio fica na raiz e cada branch em `<prefix>/<branch>/`.

## Avisos de PR

Veja [Notificações de PR e RC](notifications.md) para escolher canais de Teams e Slack, filtrar por risco e testar em simulação. O envio de PR exige também `MORPHIX_SEND_PR_NOTIFICATIONS=true` em um ambiente confiável.

## Relatórios e avisos de RC

Configure o CI para disparar em pushes de tags como `v1.4.0-rc.3`, fazer checkout do histórico completo (no GitHub Actions, `fetch-depth: 0`) e executar `dart run morphix ci run`. Use tags distintas e publique em ordem, com um único job de publicação por vez. Ative o grafo para incluir dependentes e acessibilidade para incluir os achados da versão alvo.

No `morphix.yaml`, mescle estas chaves com a configuração existente e mantenha apenas os destinos que pretende usar.

```yaml
impact_center:
  enabled: true
  cuts:
    enabled: true
    ref_patterns:
      - "v*-rc.*"
  notifications:
    dry_run: true
    teams:
      enabled: true
      webhook_envs:
        - TEAMS_PRODUCT
        - TEAMS_ENGINEERING
    slack:
      enabled: true
      webhook_env: SLACK_RELEASES
    webhook:
      enabled: true
      webhook_env: RELEASE_AUTOMATION
```

Cada destino é escolhido ao criar o webhook. O YAML contém somente nomes de variáveis. Guarde cada URL HTTPS nos segredos do CI e passe as variáveis apenas ao passo de publicação de releases confiáveis. Não disponibilize esses segredos em PRs. Exemplo de mapeamento no passo do GitHub Actions para um destino:

```yaml
env:
  TEAMS_PRODUCT: ${{ secrets.TEAMS_PRODUCT }}
```

- **Teams** — Em Workflows, crie um fluxo com o gatilho de recebimento de webhook do Teams e uma ação para postar o cartão adaptável no canal ou chat desejado. Copie a URL gerada. O envio usa Adaptive Card 1.4 via POST, sem token OAuth. Se a política exigir autenticação adicional, use uma integração intermediária autorizada.
- **Slack** — Ative Incoming Webhooks no aplicativo, autorize o canal e copie a URL daquele canal.
- **Outras ferramentas** — Use um endpoint que aceite POST JSON com o evento `morphix.release_cut.published`, resumo e `studioUrl`. Um fluxo intermediário pode adaptar esse formato.

`webhook_envs` aceita vários nomes e tem prioridade sobre `webhook_env`. Use `on_cut: false` dentro de um provedor para suspender os avisos dele. Por padrão o envio é simulado. Confira a prévia no log e, para ativar, defina `dry_run: false` antes de publicar a próxima RC. É necessário um Studio com URL HTTPS. A mensagem contém um resumo e um link para o corte. Falhas de entrega não bloqueiam os demais destinos nem a publicação. Reexecutar o mesmo corte e SHA enquanto constarem no índice não reenvia avisos, inclusive após uma simulação ou falha. O comando manual `ci cut` não envia avisos.

Na publicação estática, o índice `_morphix/impact/index.json` aponta para o JSON e o Markdown em `_morphix/impact/cuts/diffs/`. O primeiro corte estabelece a referência. Cada corte seguinte compara com o anterior publicado. Histórico Git indisponível não comprova ausência de PRs. A seção `a11y`, quando presente, descreve o alvo e separa cenários com falha de execução. Consulte [as ferramentas MCP](mcp.md) para usar o relatório com uma LLM.

Com `fuzz.enabled: true`, o push e `ci cut` usam o catálogo inteiro para gerar a evidência dos limites visuais entre RCs. Um snapshot compacto opcional, schema 1, habilita a comparação sem guardar mensagens nem exemplos dos achados. A Central de Impacto apresenta itens novos, existentes e resolvidos; o Studio permite exportar o resultado em Markdown, JSON e CSV, e o MCP lê o diff publicado. A comparação só está disponível para RCs completas com configurações compatíveis: a primeira RC, relatórios legados ou configuração diferente não formam uma base válida. Truncamento ou casos ignorados deixam o resultado parcial. A falta de variação não prova resolução. Se os casos executados ou aceitos pelo construtor mudarem em uma mesma variação, a comparação fica parcial. O snapshot guarda apenas a assinatura desses casos. Esta comparação entre RCs não altera o gate nem o risco da revisão por PR; para o comportamento do eixo, consulte [Fuzz de knobs](plans/knob-fuzz.md#comparação-visual-entre-rcs).

## Governança e adoção do DS

Use `ci governance` como etapa opcional no checkout dos consumidores. O comando usa o analisador isolado do grafo. Cada caminho é um módulo relativo à pasta do `morphix.yaml`. Use diretórios sem sobreposição e com arquivos Dart. As exclusões são caminhos, sem glob.

```yaml
graph:
  consumers: [apps/checkout]
governance:
  paths: [apps/checkout/lib]
  teams:
    apps/checkout/lib: Checkout
  deprecated: true
  exclude: [apps/checkout/lib/generated]
  components: [DsButton, DsCard]
  equivalents:
    ElevatedButton: DsButton
```

Os campos `teams` e `deprecated` são opcionais. Cada chave de `teams` precisa coincidir com um caminho em `paths`. Atribua o mesmo nome a vários módulos para consolidá-los. Quando houver ao menos um time configurado, os demais módulos aparecem em **Sem time**.

Com `deprecated: true`, execute `flutter pub get` no pacote principal e nos consumidores de `graph.consumers` em cada corte. O Analyzer identifica referências a símbolos depreciados do pacote principal, incluindo construtores e membros, independentemente da lista de componentes. Se houver erros de análise, pacotes ignorados ou arquivos selecionados fora da cobertura do grafo, o comando falha. Sem essa opção, a contagem fica indisponível. Ao mudar times ou ativar a análise, regenere os cortes com a mesma configuração antes de compará-los.

Gere o primeiro relatório no checkout da RC 1 e guarde o JSON como artefato. Na RC 2, baixe esse arquivo e execute o segundo comando.

```bash
dart run morphix ci governance --label rc1 --out rc1.json
dart run morphix ci governance --label rc2 --base rc1.json --out rc2.json
```

Sem `--out`, o destino é `build/morphix/governance.json`, com sufixo quando há `MORPHIX_SCOPE`. O rótulo padrão é `HEAD`. A comparação exige a mesma política, os mesmos módulos e o mesmo escopo de equipe.

- `modules` traz arquivos analisados, chamadas do DS (`usages`) e chamadas com equivalente configurado (`candidates`). Com base, `delta` mostra a diferença atual menos anterior para cada contagem.
- `findings` indica arquivo, linha, coluna e nome, sem trechos de código. A análise sinaliza equivalentes e argumentos literais diretos em `Color`, `EdgeInsets` e `TextStyle`.
- Quando habilitado, `modules[].deprecated` conta as referências da regra `deprecated`. Studio e MCP calculam a variação por caminho entre RCs e permitem filtrar por time. O relatório localiza os usos sem executar migrações.
- As contagens de adoção e os candidatos a equivalentes usam nomes pela sintaxe. Símbolos homônimos podem gerar falsos positivos. Revise os candidatos manualmente. As contagens não representam uma porcentagem de adoção.

O comando não altera arquivos Dart, não publica o relatório e não faz parte de `ci run`. Achados permitem concluir a execução. Erros de análise retornam falha.

### Histórico de governança no Studio e no MCP

Gere um relatório por corte com a mesma política e o mesmo escopo. Comece sem base e, para cada corte seguinte, passe o JSON anterior em `--base`. Use rótulos únicos. Monte o histórico do mais antigo para o mais recente no diretório onde o CI executa `ci run`.

```bash
mkdir -p build/morphix
jq -s '{schemaVersion:1,reports:.}' rc1.json rc2.json > build/morphix/governance-history.json
MORPHIX_PUBLISH_GOVERNANCE=true dart run morphix ci run
```

Em jobs separados, transfira o histórico como artefato. A publicação é opcional. A prévia disponibiliza `morphix-governance/governance.json` com a mesma visibilidade do site. Revise nomes de times, módulos, símbolos, caminhos e posições antes de publicar. O relatório da CLI omite o conteúdo dos arquivos.

O limite é 5 MiB. Arquivo ausente, inválido ou acima do limite gera aviso `MX-905` e a comparação visual continua. Em **Central de Impacto → Governança**, selecione uma RC para ver as contagens e a diferença em relação à anterior. O filtro de regra restringe os achados e preserva os totais do módulo.

Quando a prévia contém um `morphix-governance/pr.json` válido, **Impacto → Governança** abre a comparação da PR por padrão, mesmo quando há histórico de RCs; ainda é possível selecionar uma RC. A lista começa em **Novos**. Alterne para **Resolvidos** ou **Todos**; **Todos** inclui achados existentes. Os filtros por time, módulo e regra podem ser combinados. Achados resolvidos mostram o arquivo e a posição na Base.

Cada módulo mostra usos do DS, possíveis equivalentes e ocorrências de cores, espaçamentos e estilos de texto literais. A primeira RC mostra apenas as contagens. A partir da segunda, leia da esquerda para a direita, da RC anterior para a selecionada. O número com sinal indica a variação quando há mudança. Mais usos do DS ou menos achados aparecem em verde. Confira também o número de arquivos, pois remover uma tela pode reduzir as contagens sem melhorar a adoção.

### Alertas de governança por PR e RC

Os alertas são opcionais e informativos. No nível raiz de `morphix.yaml`, liste as regras que devem gerar avisos. As demais continuam disponíveis no relatório e no MCP. Sem a lista, os alertas ficam desligados.

```yaml
governance_alerts: [deprecated, equivalent, color, spacing, style]
```

**PR.** Gere os dois relatórios em checkouts separados dos commits reais, com a mesma política e escopo. Use os SHAs completos que aparecem em `dart run morphix ci context` como `baseSha` e `sha`. Transfira o arquivo da base para o job do Head. No exemplo, `SHARED` é um diretório absoluto de artefatos, fora da árvore analisada.

```bash
# Checkout da Base
dart run morphix ci governance --label "$BASE_SHA" --out "$SHARED/base.json"

# Checkout do Head
dart run morphix ci governance --label "$HEAD_SHA" --base "$SHARED/base.json" --out "$SHARED/head.json"
mkdir -p build/morphix
jq -s '{schemaVersion:1,reports:.}' "$SHARED/base.json" "$SHARED/head.json" > build/morphix/governance-pr.json
MORPHIX_PUBLISH_GOVERNANCE_PR=true dart run morphix ci run
```

A prévia publica `morphix-governance/pr.json` com a mesma visibilidade do site. A publicação exige exatamente dois relatórios, na ordem dos commits da PR, até 5 MiB. Erros geram aviso MX-905 sem afetar a aprovação visual. O comentário existente resume os novos achados por time e mostra até cinco locais. Para consultar todos os tipos de achado pelo [MCP](mcp.md#governança-da-pr), use `morphix_governance` com `{"pr":12,"pullRequestComparison":true,"introducedOnly":true}`.

**RC.** No push que publica um novo corte automático, use `MORPHIX_PUBLISH_GOVERNANCE=true` e o histórico descrito acima. Os dois últimos rótulos devem coincidir com os cortes anterior e atual. O primeiro corte não tem comparação. Para perguntar sobre uma RC pelo MCP, use `introducedOnly: true` e o rótulo em `rc` no histórico publicado na prévia.

O comparador agrupa por módulo, arquivo, regra, valor e substituição. Primeiro preserva posições idênticas e depois desconta ocorrências deslocadas. Renomear arquivos pode gerar novos achados e a posição de duplicatas deslocadas é aproximada. A comparação de depreciados requer coleta nas duas versões. Regenere históricos que misturem versões com e sem coleta.

**Canais.** Defina `MORPHIX_GOVERNANCE_ROUTES` na configuração protegida do CI. O JSON associa o nome exato de cada time aos nomes das variáveis que guardam os webhooks HTTPS.

```json
{"Checkout":{"teams":["CHECKOUT_TEAMS_URL"],"slack":["CHECKOUT_SLACK_URL"]}}
```

O modo padrão simula o envio. Apenas em jobs confiáveis, configure os segredos e `MORPHIX_SEND_GOVERNANCE_ALERTS=true`. Nunca exponha segredos a código de PRs não confiáveis. Cada canal recebe apenas o resumo do time associado e o link do Studio quando disponível. Sem rota ou sem achados novos, nenhum aviso é enviado. Uma nova execução da mesma PR pode reenviar o resumo. Falhas de entrega não bloqueiam a revisão.

## Eixos opcionais

Os eixos de grafo de impacto, IA, Figma e fuzz de knobs vêm desligados por padrão:

```yaml
graph:
  enabled: false
ai:
  enabled: false
figma:
  enabled: false
fuzz:
  enabled: false
a11y:
  enabled: false
```

O `a11y` lê as stories como o VoiceOver leria e compara com a Base; veja [Acessibilidade na PR](#acessibilidade-leitura-de-voiceover-morphix-a11y). O `fuzz` renderiza cada story com valores-limite dos knobs num teste de widget gerado; veja [Fuzz de knobs](#fuzz-de-knobs) e o [plano](plans/knob-fuzz.md).

O grafo de impacto já roda na PR, como descrito abaixo. `ai.enabled: true` liga a explicação determinística do código: sem modelo, sem chave, e nada sai da máquina da CI. O Figma ainda só é lido. `dart run morphix doctor` avisa quando algum eixo está ligado. Valor inválido dá `MX-102`. Segredos nunca ficam no arquivo: só o nome da variável de ambiente.

Detalhes de cada eixo: [Grafo de impacto](plans/impact-graph.md), [Contexto de IA na PR](plans/ai-pr-context.md) e [Comparação com o Figma](plans/figma-comparison.md).

### Grafo de impacto

Com `graph.enabled: true`, a PR mostra quais componentes dependem do que mudou. Chaves do bloco:

```yaml
graph:
  enabled: false         # padrão false
  max_depth: 3           # dependentes transitivos até esta profundidade (padrão 3)
  globals:               # declarações tratadas como mudança global, além do tema
    - buildDsTheme
    - DsBrand
  consumers:             # opcional, diretórios relativos à raiz Git
    - apps/checkout
    - packages/profile
  comment_mermaid: auto  # auto (GitHub e GitLab) | always | never
```

Na PR, o CLI analisa o pacote de `package_dir` com uma ferramenta isolada em `.dart_tool/morphix/graph/`. O `analyzer` não entra no `pubspec.lock` do app. O grafo do Head é comparado com o do Base pelo hash de cada declaração, então editar só um comentário não conta como mudança. Depois, o CLI lista os componentes que dependem do que mudou, até `max_depth`, com o caminho:

```
- **Card** (`ds_card`) via ds_button: DsCard → DsButton
```

Tema (`Theme.of(context)`, funções com `@MorphixTheme` ou que retornam `ThemeData`) e os nomes em `globals` não listam dependentes: geram uma linha só, que nomeia os componentes afetados (pelo título do manifest, até 6 e "and K more") e, quando um token alterado alimenta o tema, quem o alimenta: "**Global change:** `DsTheme` changed (fed by `DsRadius`, `DsSpacing`), affecting Ds Badge, Ds Button, Ds Card.". O título do bloco conta os componentes distintos dessa linha e da lista: "Impact (3 components affected, global change)"; sem mudança global ele conta só os dependentes ("Impact (2 dependents)").

O Base vem do `morphix-graph/graph.json` publicado com o preview da branch padrão (gerado no push para ela) ou é construído localmente. Sem nenhum dos dois, o CLI usa só o Head: toda declaração dos arquivos alterados conta como alterada, e o comentário traz a nota `MX-802`.

O grafo e o bloco "Impact" do comentário nunca bloqueiam a PR. O gate continua sendo o diff visual.

A primeira análise resolve o SDK do Flutter, o que leva cerca de 20 s. O grafo fica em cache em `.dart_tool/morphix/graph/cache/` (chave: fontes do pacote, locks, fontes do `morphix_graph` quando local e versão do Dart). O cache só persiste onde o `.dart_tool` sobrevive, ou seja, em execuções locais; os caches de CI não o incluem, então lá cada execução refaz a análise.

**Diagrama Mermaid.** Com `comment_mermaid` em `auto` (GitHub e GitLab), `always` ou `never`, o topo do bloco "Impact" ganha um diagrama com no máximo 15 nós, contando o nó "+K more". As cores são: borda grossa = alterado; vermelho = pixel mudou; cinza = verificado, sem mudança; tracejado = não comparado; vermelho tracejado = mudança sem aresta do grafo. Arestas pontilhadas são incertas. Quando falta espaço no comentário, o diagrama é o primeiro a sair.

#### Consumidores e usos depreciados

Em `graph.consumers`, liste os pacotes que podem consumir o pacote principal. Cada entrada aponta para um diretório com `pubspec.yaml` e `lib/`, relativo à raiz Git. O grafo percorre apenas os diretórios selecionados. A seleção de equipes por caminhos em `morphix.workspace.yaml` continua independente. Incluir um consumidor não cria catálogo, pipeline ou obrigação de instalar o Morphix nele.

Antes de gerar o grafo, resolva as dependências do workspace ou de cada pacote com `flutter pub get` ou `dart pub get`. A dependência deve apontar para o código local analisado. Com consumidores, o grafo é recalculado para evitar reutilizar resultados anteriores a mudanças externas ao pacote principal. Revise a lista antes de publicar. O artefato contém nomes de declarações, caminhos relativos, posições e relações dos módulos selecionados.

Para executar localmente, entre em `packages/morphix_graph` no checkout do Morphix e ajuste o caminho do monorepo. O analisador isolado requer Dart 3.11 ou superior na série 3.x.

```bash
dart pub get
WORKSPACE=/caminho/do/monorepo
dart run bin/morphix_graph.dart build \
  --workspace-root "$WORKSPACE" --root "$WORKSPACE/packages/ui" \
  --consumer apps/checkout --consumer packages/profile \
  --out "$WORKSPACE/graph.json"
```

No [MCP](../packages/morphix_mcp/README.md), configure `MORPHIX_GRAPH_FILE` ou `serve --graph-file` com o caminho absoluto do JSON. Consulte `morphix_deprecated_usages` sem PR, por exemplo com `{"module":"checkout","symbol":"OldButton","page":1,"page_size":20}`. Gere o arquivo novamente após editar o código. Para examinar o grafo publicado de uma PR, informe `pr` no servidor configurado para o repositório.

No Studio, abra **Grafo → Usos depreciados**. Filtre por módulo ou símbolo e selecione a localização para navegar até a declaração consumidora. Selecione o símbolo para ver a declaração de origem. O Analyzer resolve referências estáticas a classes, construtores, métodos e propriedades do pacote principal marcados com `@Deprecated` ou `@deprecated`. Chamadas dinâmicas sem resolução podem escapar da análise.

O JSON v1 inclui `deprecatedUsages` com arquivo relativo ao workspace, linha e coluna a partir de 1. `analyzedPackages` e `skippedPackages` listam os módulos analisados e ignorados. `errors` conta arquivos com falhas de resolução. Grafos antigos sem `deprecatedUsages` não permitem concluir que há zero usos.

A PR mostra a soma dos aumentos de ocorrências por declaração consumidora, destino e símbolo (`addedDeprecatedUsageCount`). Mudar apenas o número da linha não conta. Renomear uma declaração ou depreciar uma API já utilizada pode aumentar a contagem. A comparação só aparece com Base e Head completos, do mesmo pacote e com os mesmos módulos. Quando o diff Git permite localizar uma chamada nova com segurança, a ocorrência recebe `introduced: true` e o Studio e o MCP indicam **Novo na PR**. Se houver ambiguidade, consulte o total. Ao reconstruir a Base, a CI tenta resolver com `flutter pub get` as dependências dos consumidores no checkout temporário. Confira `skippedPackages` antes de interpretar os resultados.

#### Escopo `affected`

Com `scope: affected`, o diff visual compara só os componentes que o grafo liga à mudança, em vez de todos:

```yaml
graph:
  enabled: true            # exigido por scope: affected
diff:
  scope: affected          # auto | changed | all | affected
  affected_on_global: all  # all (padrão) | readers
```

O conjunto comparado é:

- os componentes alterados no git;
- os de `impact.components` com papel `changed`, `dependent` ou `global`, mais os leitores dos nomes de `graph.globals`;
- os componentes adicionados ou removidos.

Não há teto de stories nem corte alfabético. Uma lista vazia é válida: nada a comparar. Os componentes do conjunto usam o limiar direto (`min-diff-percent` de 0,01%) em qualquer escopo, em vez do limiar indireto de 0,15%.

**Mudança global.** Quando o tema ou um nome de `graph.globals` muda, `affected` compara **todos** os componentes por padrão. O motivo: o tema chega pelo `MaterialApp` a widgets que nunca chamam `Theme.of` (estilo de texto padrão, cores do Material), e o grafo não os liga ao tema. Com `affected_on_global: readers`, só os leitores que o grafo liga ao global são comparados. É a mesma regra que o TurboSnap e o Nx usam para arquivos globais.

**Arquivos que o grafo não vê.** Se a PR muda `pubspec.yaml`, `pubspec.lock` ou um arquivo não Dart do pacote (imagem, fonte, JSON lido em runtime, `morphix.yaml`), `affected` compara tudo. Não contam: documentação (`*.md`, `*.txt`, `LICENSE`), dotfiles, `analysis_options.yaml` e as pastas `test/`, `integration_test/`, `test_driver/`, `doc/`, `docs/`, `.github/`, `build/` e `.dart_tool/`. Arquivos de outro pacote do monorepo (via `path:`) também não são vistos; o job agendado com `scope: all` é a rede de segurança.

**Sem grafo.** Se o grafo está desligado ou a análise falha, o CI cai para `auto` e registra a nota `MX-803` (veja [Códigos de erro](#códigos-de-erro)).

**Recomendação:** `affected` nas PRs e `all` no job agendado da branch padrão (o mesmo que roda o `prune`), como rede de segurança.

#### Cruzamento estrutural × visual

Quando o diff visual roda, cada componente do conjunto de impacto recebe um campo `visual`, que cruza o grafo com o pixel diff:

| Situação | `visual` |
| --- | --- |
| No conjunto de impacto e status `changed`, `added` ou `removed` no relatório | `changed` |
| No conjunto de impacto, status `unchanged` e com pelo menos uma story | `same` |
| No conjunto de impacto, mas fora do relatório (escopo ou corte) ou sem story | `unverified` |
| Fora do conjunto de impacto e status `changed` | `unexpected` (mudança sem aresta) |
| Fora do conjunto de impacto e `added` ou `removed` | sem `impact`: a adição ou remoção explica os pixels |

**Regra de pertinência.** Uma só: `impactRoleOf` decide se um componente está no conjunto de impacto, e o cruzamento e a triagem ([Triagem](#triagem-intencional-ou-revisar)) usam essa mesma regra. Por isso `unexpected_pixels` implica `visual: unexpected`, mas o contrário não vale: a triagem pode achar um literal num arquivo do próprio componente (por exemplo, só diretivas mudaram e nenhuma declaração mudou de hash), e o cruzamento diz "sem aresta". Os dois sinais se completam; não se contradizem. A triagem `unexpected_pixels` é um subconjunto de `visual: unexpected`.

**Bloco "Impact".** Com cruzamento, o bloco fica assim:

- resumo: `Impact (N dependents, K with pixel changes, U without a graph edge)`;
- primeira linha, quando houver: "**Pixels changed without a graph edge:**", o sinal mais forte de regressão;
- globais (com "K with pixel changes"), depois "Changed:";
- os dependentes em três grupos: "**Visually affected (n):**", "**No visual change (n):**" e "**Not compared (n):**".

Um dependente incerto cujo pixel mudou sobe para "Visually affected", porque o pixel confirma a aresta. Os demais incertos continuam recolhidos.

**`morphix-review.json`.** O campo fica em `components.<id>.impact.visual`. Componentes `unexpected` ganham `{"role": "none", "via": [], "path": [], "depth": 0, "visual": "unexpected"}`, e leitores de global sem entrada ganham `role: global`. `axes.impact` ganha os contadores `visuallyConfirmed`, `visuallySame`, `unverified` e `unexpected`, contados sobre o conjunto de impacto inteiro. Tudo é aditivo, com `schemaVersion` 1.

#### Página Graph no Studio

O grafo também aparece no Studio, na aba **Grafo** (atalho `G`), em `?view=graph`. Com `&component=<id>` a página abre focada num componente; com `&symbol=<Nome>`, focada num símbolo.

Os dados vêm de `morphix-graph/graph.json` do preview escolhido. Esse arquivo também é publicado no push da branch padrão. Nas cores de uma PR, a página usa `morphix-graph/impact.json` e `components.<id>.impact` do `morphix-review.json`.

A página mostra quatro faixas, da esquerda para a direita: tokens → tema → widgets → stories. Clicar num nó destaca quem o usa e o que ele usa, com profundidade (o raio de explosão). A propagação para no tema global, a não ser que o botão **Através do tema** (*Through theme*) esteja ligado. Arestas tracejadas são dependências incertas. As cores são **Alterado** (*Changed*), **Dependente** (*Dependent*), **Mudança global** (*Global change*) e **Incerto** (*Uncertain*). O painel de detalhes mostra os ciclos, os tokens mais usados, os tokens sem uso, os componentes sem stories e os componentes usados só por stories. Um link `?view=graph` sem `head=` mostra a branch padrão. Esc limpa a seleção.

Se o preview não tem grafo (`graph.enabled: false` ou um preview anterior à função), a página mostra "Sem grafo neste preview", com a indicação de ligar `graph.enabled` no `morphix.yaml` e fazer push de novo.

### Explicação do código (determinística)

```yaml
ai:
  enabled: true   # ausente ou false: o comentário sai byte a byte igual ao de antes
```

Com `ai.enabled: true`, cada componente alterado ganha um bloco "What changed in the code" no comentário da PR. A explicação é só determinística: lê o diff do código e extrai os valores que mudaram. Nenhum modelo é chamado.

- **O que entra:** os componentes de `changes`, os com pixel alterado e, com grafo, os `changed` e `dependent` do impacto.
- **Evidências com grafo:** os arquivos dos símbolos alterados no caminho do componente (os do caminho e os globais que ele lê).
- **Evidências sem grafo:** os imports diretos dos arquivos do componente, seguindo `export` (barrels). A evidência sai com o aviso "Partial evidence".
- **O que é extraído:** números, cores, durações, `EdgeInsets`, tokens e enums (`DsRadius.md → DsRadius.pill`), e props adicionadas ou removidas. Comentários, formatação, `const` e vírgula final são ignorados.

Cada componente recebe um resultado:

| Resultado | Significado |
| --- | --- |
| `explained` | O código mudou e os valores explicam a mudança |
| `no_visual_change` | Só comentário ou formatação mudou, e nenhum pixel |
| `code_only` | O código mudou, mas nenhum pixel das histórias capturadas |
| `no_cause` | Os pixels mudaram e nenhum arquivo da evidência explica |
| `no_diff` | O diff do código não está disponível (commit da Base desconhecido) |
| `added` | Componente novo |
| `removed` | Componente removido |

No modo determinístico, `verdict` vem da triagem (`intentional`, `review` ou `unknown`, veja [Triagem: intencional ou revisar](#triagem-intencional-ou-revisar)). É só uma dica: nunca muda o gate. `confidence` continua sendo a qualidade da evidência: é `high` em `no_visual_change`, `added` e `removed`; em `explained` e `code_only` é `high` com literais e evidência completa (grafo) e `medium` com evidência parcial ou sem literais; nos demais resultados (`no_cause`, `no_diff`) é `low`.

Exemplo do bloco no comentário (saída real do código para o diff de fixture de `morphix_ci_explain_test.dart`):

```
<details>
<summary>What changed in the code (2 components)</summary>

**Button** (`ds_button`): 6.80% in Primary (light, dark)
- Triage: likely intentional: color `Color(0xFF2196F3)` → `Color(0xFF4CAF50)` in `ds_button.dart:40` explains the change
- `lib/src/ds_button.dart:39` padding: `EdgeInsets.all(8)` → `EdgeInsets.symmetric(horizontal: 12)`
- `lib/src/ds_button.dart:40` color: `Color(0xFF2196F3)` → `Color(0xFF4CAF50)`
- `lib/src/ds_button.dart:41` borderRadius: `DsRadius.md` → `DsRadius.pill`
- `lib/src/ds_button.dart:42` `elevation` added (`2`)
- `lib/src/ds_button.dart:43 (Base)` `shadow` removed (was `true`)
- `lib/src/tokens.dart:2` md: `12` → `28`

**Card** (`ds_card`): no visual change, only comments or formatting changed in `ds_card.dart`

_Partial evidence: without the impact graph only the files each component imports directly were read. Enable `graph` for the full path._

</details>
```

- Cada componente mostra até 6 valores no comentário; o resto fica em `explain.json`.
- O bloco fica depois do "Impact" e antes da comparação com o Figma.
- Se o bloco não couber no orçamento de 60.000 caracteres, o comentário mostra "N items, see them in Morphix Studio."
- Em uma PR só de comentário, o título é "What changed in the code (no visual change)".

O `explain.json` é publicado no preview do Head, em `morphix-explain/explain.json`, ao lado de `morphix-graph/graph.json`. Trecho da saída real para o mesmo diff de fixture (só o `ds_button`, com `causes` e `literals` encurtados para dois itens):

```json
{
  "schemaVersion": 1,
  "sha": "head1",
  "baseSha": "base1",
  "mode": "deterministic",
  "evidence": "imports",
  "components": {
    "ds_button": {
      "verdict": "unknown",
      "confidence": "medium",
      "headline": "color Color(0xFF2196F3) → Color(0xFF4CAF50) in ds_button.dart:40 (+5 more)",
      "causes": [
        {
          "file": "lib/src/ds_button.dart",
          "line": 39,
          "before": "EdgeInsets.all(8)",
          "after": "EdgeInsets.symmetric(horizontal: 12)"
        },
        {
          "file": "lib/src/ds_button.dart",
          "baseLine": 43,
          "before": "true",
          "after": ""
        }
      ],
      "affects": ["primary"],
      "note": "",
      "deterministic": {
        "outcome": "explained",
        "evidence": "imports",
        "partial": true,
        "change": "modified",
        "visual": { "status": "changed", "maxContentDiffPercent": 6.8 },
        "stories": [
          { "id": "primary", "name": "Primary", "percent": 6.8, "themes": ["light", "dark"] }
        ],
        "path": [],
        "files": [
          { "path": "lib/src/ds_button.dart", "change": "modified", "cosmetic": false },
          { "path": "lib/src/tokens.dart", "change": "modified", "cosmetic": false }
        ],
        "literals": [
          {
            "file": "lib/src/ds_button.dart",
            "line": 39,
            "baseLine": 39,
            "kind": "code",
            "name": "padding",
            "before": "EdgeInsets.all(8)",
            "after": "EdgeInsets.symmetric(horizontal: 12)"
          },
          {
            "file": "lib/src/ds_button.dart",
            "baseLine": 43,
            "kind": "prop_removed",
            "name": "shadow",
            "before": "true",
            "after": ""
          }
        ]
      }
    }
  }
}
```

`evidence` é `graph` ou `imports`. `deterministic.path` traz os nomes do caminho do grafo (`DsButton`, `DsRadius`) quando o componente é dependente; o `via` do `impact.json` traz ids. Campos sem valor são omitidos, nunca escritos como `null`: `change` (componente só no diff visual), `visual` (sem comparação visual), `maxContentDiffPercent`, `line` e `baseLine`.

Em `causes`, um valor só removido traz `baseLine` (lado da Base) no lugar de `line`. `morphix-review.json` guarda só `axes.explain` (`enabled`, `mode`, `components`) e, em cada `components.<id>.explain`, `verdict`, `confidence`, `headline` e `reasons` (só os códigos da triagem). O estado do comentário (`morphix-state`) guarda só `axes`, nunca a explicação. O detalhe fica em `explain.json`, que também ganha `tokenCheck` (veja [Checagem de tokens](#checagem-de-tokens)) e, em cada componente, `reasons` com `code`, `effect`, `text` e a localização.

### Triagem: intencional ou revisar

Cada componente explicado recebe um veredito de triagem: a mudança visual parece **intencional**, pede **revisão** ou é **desconhecida**. A triagem cruza três fatos que o CI já tem, sem modelo: os literais do diff de código, o papel do componente no grafo (`changed`, `dependent` ou `global`) e o diff de pixels.

Regra do veredito: `review` se algum sinal pede revisão, senão `intentional` se algum sinal é intencional, senão `unknown`. Sinais com efeito `info` só informam e não mudam o veredito.

| Código | Quando | Efeito |
| --- | --- | --- |
| `unexpected_pixels` | Pixels mudaram e nem o código do componente nem nada de que ele depende mudou (com grafo: sem papel no impacto; sem grafo: nada nos imports diretos) | `review` |
| `cause_outside_evidence` | Pixels mudaram, o grafo liga o componente à mudança, mas os arquivos lidos só mudaram comentário (ou a causa está fora do pacote) | `review` |
| `diff_exceeds_literals` | Só mudanças numéricas pequenas (≤ 2 ou ≤ 10% do valor da Base), num número puro ou numa chamada de tipo de valor em que só os números mudaram (`EdgeInsets.all(12) → EdgeInsets.all(13)`), e uma story mudou ≥ `large_story_percent` (padrão 50%) | `review` |
| `component_removed` | Componente removido (apps consumidores podem quebrar) | `review` |
| `literal_explains` | Pixels mudaram e todos os arquivos com mudança real do próprio componente têm literais de valor, sem outra mudança de código | `intentional` |
| `dependency_explains` | O mesmo, mas os literais estão numa dependência (token, tema, widget interno no caminho do grafo) | `intentional` |
| `component_added` | Componente novo | `intentional` |
| `structural_change` | Código mudou de um jeito que nenhum valor descreve (arquivo novo, binário, mudança grande) | `info` |
| `code_no_pixels` | Código do próprio componente mudou, nenhuma story capturada mudou ("falta story para o comportamento novo?") | `info` |
| `dependent_no_pixels` | Uma dependência mudou, nenhuma story mudou ("as stories podem não exercitar o caminho") | `info` |
| `uncertain_path` | O caminho do grafo passa por widget escolhido em tempo de execução | `info` |
| `cosmetic_only`, `no_visual_comparison`, `no_code_diff` | O que o nome diz; a linha de cabeçalho do bloco já mostra | `info` |

"Literal de valor" aqui é `number`, `color`, `duration`, `token`, `string`, `prop_added`, `prop_removed`, ou `code` quando o valor é uma chamada de tipo de valor inteira (`EdgeInsets.all(DsSpacing.sm) → EdgeInsets.all(17)`) ou um token trocado por número (`DsSpacing.md → 12`). Hexadecimal não conta como número pequeno: mudar uma cor nunca dispara `diff_exceeds_literals`.

Uma mudança global (tema) aparece como uma linha só, como no grafo: componentes que ela alcança sem pixel alterado não ganham entrada no bloco.

Onde o veredito aparece:

- **Comentário:** uma linha `- Triagem: **revisar**: …`, `- Triagem: provavelmente intencional: …` ou `- Triagem: desconhecido: …` logo abaixo do cabeçalho de cada componente, com no máximo dois motivos. O título do bloco indica quantos componentes precisam de revisão, por exemplo "O que mudou no código (2 componentes, 1 para revisar)". Os motivos gerados pela análise ainda podem aparecer em inglês.
- **`explain.json`:** `reasons` de cada componente, com `code`, `effect`, `text` e, quando houver, `story`, `file` e `line`.
- **`morphix-review.json`:** só os códigos, em `components.<id>.explain.reasons`.

A triagem é só uma dica. **Nunca bloqueia nem aprova**: o gate não lê a triagem. A triagem também não lê a descrição da PR.

Os limiares ficam em `ai.triage.large_story_percent` (veja [Checagem de tokens](#checagem-de-tokens) para o bloco de configuração).

### Checagem de tokens

Quando a PR introduz um valor literal onde o design system tem token, o comentário avisa, por exemplo:

```
`padding: 17` is not in DsSpacing; nearest token: `DsSpacing.lg` (18)
```

Isso é só uma nota. **Nunca bloqueia nem aprova.**

**De onde vem a tabela de tokens.** Ela é lida do código-fonte do Head, como texto (sem `package:analyzer` no `morphix`):

- Com grafo: só as declarações `token` e os arquivos `theme` do `graph.json`. O `graph.json` não guarda valores; ele só indica onde ler.
- Sem grafo: os `.dart` de `<package_dir>/lib` (sem `.g.dart`, `.freezed.dart` e `.mocks.dart`), classes que parecem de token (só membros `static`, com ao menos um `static const`) e `const` de topo com nome de espaçamento, raio ou cor.

**O que é verificado.** Só o lado Head dos literais nos arquivos de evidência do componente, e só os valores que a PR escreveu: um valor que o lado Base do mesmo literal já tinha não gera nota (em `EdgeInsets.symmetric(horizontal: 12, vertical: 5) → (horizontal: 13, vertical: 5)` só `horizontal: 13` é verificado).

- `EdgeInsets.*` (cada argumento numérico), `SizedBox(height|width: n)` sozinho e `Gap(n)` → espaçamento, também quando só o argumento mudou (`SizedBox(height: DsSpacing.md → 12)`).
- Número em argumento `padding`, `margin`, `spacing`, `runSpacing`, `mainAxisSpacing`, `crossAxisSpacing`, `gap`, `indent`, `endIndent`, `horizontal`, `vertical`, `left`, `top`, `right` ou `bottom` → espaçamento; em `radius`, `borderRadius` ou `cornerRadius` → raio. `start` e `end` soltos ficam de fora (quase sempre são `Tween(end: …)` ou `Interval`); dentro de `EdgeInsetsDirectional` eles contam.
- `Color(0x…)`, `Color.fromARGB` e `Color.fromRGBO` → cor; `Radius.circular` e `BorderRadius.circular` → raio; `Duration(...)` com literais → duração em ms.
- Número puro fora desses casos entra pelo nome da classe (`radius`, `radii` ou `corner` → raio; `spacing`, `space`, `gap`, `gutter`, `inset`, `padding`, `margin` → espaçamento); se o nome não diz, é ignorado.

**O que é pulado.** Os próprios arquivos de token e de tema, os arquivos de story, os testes, zero, espaçamento e raio negativos (deslocamento proposital), número solto menor que 1 (fator, como o `radius` de um `RadialGradient`), cor totalmente transparente, expressões (`sm * 2`), tamanhos (`width`, `height` fora de um `SizedBox` sozinho), tamanho de fonte, opacidade, `flex`, `elevation` e categorias sem nenhum token no DS (assim não há ruído).

**Status de cada achado:**

- `off_scale`: o valor não está na escala; a nota sugere o token mais próximo.
- `matches_token`: o valor é igual a um token, e a nota pede para usar o token (por exemplo, "hardcodes `DsSpacing.lg` (18); use the token"). Pode ser desligado no código com `report_exact: false`; por enquanto não há chave de configuração para isso.
- `no_close_token`: a cor está longe de todas as cores do DS.

**Como escolher o mais próximo.** Números e durações: menor diferença absoluta; em empate, o menor valor e depois o nome. Cores: distância CIE76 (ΔE em Lab, sRGB D65) somada à diferença de alfa em 0 a 100. Até 1 a nota trata como "o próprio token"; até `color_distance` (padrão 10) sugere o mais próximo; acima disso diz "no close token".

**Saída.** Uma seção "**Token check** (notes only, never blocks)" no fim do bloco "What changed in the code", com até 8 linhas; quando o orçamento aperta, ela é cortada antes de qualquer componente. O título ganha ", N token notes". O `explain.json` ganha `tokenCheck`, com `tokens`, `owners` (categoria → classes) e `findings` (`file`, `line`, `category`, `value`, `label`, `status`, `nearest`, `components` e `message`). Nada muda no `morphix-review.json`.

**Configuração.** É uma sub-chave de `ai`. Ela vale só com `ai.enabled: true`, e fica ligada por padrão nesse caso. Com `ai.enabled: false` (ou ausente), o comentário sai byte a byte igual ao de antes.

```yaml
ai:
  enabled: true
  token_check:            # ou "token_check: false"
    enabled: true         # padrão true (só vale com ai.enabled)
    color_distance: 10    # ΔE máximo para sugerir a cor mais próxima
    classes:              # opcional: classe de token → spacing | radius | color | duration
      DsGap: spacing
  triage:
    large_story_percent: 50   # triagem, diff_exceeds_literals
```

**Erro.** Se a tabela não puder ser lida, o CLI registra `MX-705` como nota e a explicação segue sem a seção de tokens.

**Limites conhecidos.** Tokens calculados (`sm * 2`), `ThemeExtension` com cores em construtor não-`const`, `Colors.*` do Material (sem tabela de valores) e tipografia (tamanho de fonte) ficam de fora. O DS de exemplo hoje só tem `DsSpacing`, então os casos de raio, cor e duração são cobertos por fixtures.


### Explicação com IA (BYOK)

A IA opcional reescreve, em linguagem clara, a explicação que o Morphix já calculou. Ela **nunca aprova nem bloqueia a PR**: o veredito (`intentional`, `review`, `unknown`) e a confiança vêm da triagem determinística, o gate não lê nada disso, e o modelo não decide o que mudou.

Para ligar, o bloco `ai` precisa de `enabled: true` e de `model`. Sem `enabled: true`, o bloco inteiro (inclusive `model`) é ignorado. Sem `model`, fica só a explicação determinística, e nada sai da CI.

```yaml
ai:
  enabled: true              # sem isto, o bloco ai é ignorado
  model: claude-haiku-5-5    # o Morphix não fixa modelo; vazio = só determinística
  mode: auto                 # auto (toda PR) | on_demand (só /morphix explain)
  provider: anthropic        # único provedor no A1
  api_key_env: MORPHIX_AI_KEY  # nome da variável de ambiente, nunca a chave
  language: pt-BR
  max_components: 8
  max_input_tokens: 40000
  min_diff_percent: 0.5
  include_pr_description: true
```

**Chaves e padrões** (todas sob `ai`):

| Chave | Padrão | Uso |
| --- | --- | --- |
| `enabled` | `false` | Liga o eixo `explain` (determinístico e, com `model`, a IA). |
| `mode` | `on_demand` | `auto`: a IA narra toda PR. `on_demand`: só `/morphix explain`. |
| `provider` | `anthropic` | Único provedor no A1. `compatible` (API estilo OpenAI) vem no A2 e hoje é erro MX-102. |
| `model` | `""` | Nome do modelo enviado ao provedor. Vazio = sem IA. |
| `api_key_env` | `MORPHIX_AI_KEY` | Só o **nome** da variável. Um valor que não parece nome de variável é erro MX-102, e a mensagem não repete o valor. |
| `base_url` | `""` | Proxy da empresa ou modelo local. Precisa ser `https` sem credenciais; `http` só para `localhost`. |
| `language` | `pt-BR` | Idioma do texto narrado pela IA (a estrutura do comentário está em português do Brasil). |
| `images` | `false` | Ainda não usado: o A1 envia só texto, e o `doctor` avisa. |
| `max_components` | `8` | Componentes narrados por PR, do maior diff visual para o menor. |
| `max_input_tokens` | `40000` | Orçamento de entrada por PR (mínimo `2000`). Estimativa de 4 caracteres por token; o que passa é cortado. |
| `min_diff_percent` | `0.5` | Só narra componentes com diff visual igual ou acima disso. |
| `include_pr_description` | `true` | Envia título e descrição da PR, como dado não confiável. |
| `redact` | `["**/*.env", "lib/**/secrets/**"]` | Globs, relativos à raiz do repositório, que nunca saem da CI (além da lista fixa abaixo). |
| `effort` | `""` | `low`, `medium`, `high`, `xhigh` ou `max`. Vazio = padrão do provedor. |

Recomendação de modelo: veja [execution.md](plans/execution.md), "Modelo usado pelo próprio Morphix" (Haiku em `auto`, Sonnet em `on_demand`). O custo real por PR ainda não foi medido.

**O que liga o quê.**

- `enabled: true` sem `model`: explicação determinística (A0, A0.5 e A0.6). Nada sai da CI.
- `enabled: true` com `model`, `mode: auto`: a IA reescreve a explicação em toda PR. `/morphix explain` também responde.
- `enabled: true` com `model`, `mode: on_demand`: a IA só responde ao comando `/morphix explain [Componente]` no GitHub.
- Sem chave (ou com a variável vazia), os arquivos publicados ficam byte a byte iguais aos do A0. O comentário também, exceto em `mode: auto`, onde ganha só a nota MX-701.

**O que é enviado ao provedor.** Anthropic Messages API (`POST /v1/messages`, `anthropic-version: 2026-10-21`, saída estruturada por `output_config.format` com JSON schema).

- Para cada componente com mudança visual de pelo menos `min_diff_percent` (até `max_components`): os fatos do `explain.json` (veredito, confiança, headline determinístico, stories com %, caminho do grafo, motivos da triagem, valores Base → Head) e o diff dos arquivos de evidência, com número de linha, cortado pelo `max_input_tokens`.
- Título e descrição da PR, como dado, com `include_pr_description`.
- **Não vão:** arquivos de `ai.redact`; a lista fixa `.env*`, `*.pem`, `*.key`, `*.p12`, `*.pfx`, `*.jks`, `*.keystore`, `key.properties`, `google-services.json`, `GoogleService-Info.plist` e `**/secrets/**`; imagens.
- Toda linha enviada passa pela redação de segredos (chaves conhecidas e strings atribuídas a nomes como `apiKey` ou `password`).

**O que a IA devolve.** Por componente: `headline`, `causes` (cada um com `file`, `line`, `baseLine`, `before` e `after`), `affects` e `note`. Não há `verdict` nem `confidence`. Cada citação é validada contra o que foi enviado: `file` e `line` (Head) ou `baseLine` (Base) precisam ser uma linha alterada que entrou no prompt; `after` precisa estar na linha Head citada, e `before` na linha Base. Todo número do headline precisa existir nos fatos. Citação inválida descarta a narração do componente inteiro (MX-703, fica o texto determinístico). `affects` inválido é removido, e uma nota com número inventado é removida. O texto final não tem URL nem quebra de linha, e Markdown e `@` são escapados no comentário.

**Saídas.** Veja [Saídas do job](#saídas-do-job). Com IA, `explain.json` ganha `mode: ai`, `provider`, `model`, `usage` (`inputTokens`, `outputTokens`) e `ai` (`narrated`, e `discarded` ou `cut` quando houver), e cada componente narrado traz `headline`, `causes`, `affects`, `note`, `narration: ai` e `deterministic.headline` com o texto determinístico. O comentário ganha a linha `**AI reading** (suggestion, never approves or blocks)` acima da tabela, a coluna `Reading`, uma linha `- AI reading:` por componente narrado e um rodapé com provedor, modelo, tokens e o número de descartados.

**`/morphix explain [Componente]` (só GitHub).** Exige permissão de escrita, como `/morphix approve`, e reage com `eyes`. **Não faz checkout nem build**: o evento `issue_comment` tem os secrets mesmo em PR de fork. O comando lê `morphix-explain/explain.json` publicado com o preview do Head (a URL vem do estado do comentário do Morphix) e o diff por `GET pulls/{n}/files`, e responde num comentário separado com o marcador `<!-- morphix-explain -->`, atualizado a cada pedido. Não funciona com `previews.target: artifact` (não há URL pública). Se o preview for de um commit diferente do Head da PR, responde pedindo para esperar a revisão.

**Chave na CI.** A chave entra só por variável de ambiente ou secret. Ela nunca vai para arquivo nem para log. No GitHub, passe o secret ao passo do Morphix:

```yaml
      - uses: pablostefan/morphix@main
        with:
          ai-api-key: ${{ secrets.MORPHIX_AI_KEY }}
```

O input `ai-api-key` vira `MORPHIX_AI_KEY` depois do `flutter pub get`. Se vier vazio, a action mantém um `MORPHIX_AI_KEY` já definido no job. Com outro `api_key_env`, defina essa variável no `env` do job. Em Azure e GitLab, defina a variável secreta `MORPHIX_AI_KEY` no pipeline (veja os templates). Em `auto` a chave é usada em toda PR; `/morphix explain` é só GitHub.

**Erros.** `MX-701`: chave ausente (nota; segue determinístico). `MX-702`: o provedor falhou (timeout de 90 s; 2 novas tentativas com backoff em 408, 409, 429 e 5xx, respeitando `retry-after` de até 30 s; recusa do modelo também é MX-702). `MX-703`: saída inválida ou narração descartada. Nenhum deles muda o gate.

**`doctor`.** O check `ai` é `ok` sem modelo. Com modelo, mostra provedor, modelo, modo, idioma, limites e se a variável existe (sem mostrar o valor). Avisa MX-701 quando a variável falta.

**Ver o que seria enviado.** `dart run morphix ci explain --dry-run` imprime o pedido que a IA receberia (corpo da Messages API, sem chave), os componentes incluídos, os cortados pelos limites e a estimativa de tokens. Lê `.morphix/explain.json` (escrito pelo `ci run`; outro arquivo com `--explain <arquivo>`) e o diff dos arquivos de evidência pelo git, contra o `baseSha` do arquivo ou `--base <ref>`. Não lê a variável da chave e não usa a rede.

**Cache.** A resposta do provedor fica em `<RUNNER_TEMP ou .morphix>/morphix-ai-cache/<hash>.json`, com o hash do pedido inteiro (provedor, modelo, regras, fatos e diff). Um pedido igual não chama o provedor de novo, e a resposta guardada é validada outra vez contra os fatos atuais. Em CI o runner é descartado, então o cache só ajuda em execuções locais ou com a pasta restaurada por cache de CI.

**Pendências desta versão.** Aceite com os cinco cenários do A0 no `morphix-ds-playground` com uma chave real; custo real por PR, a medir antes de recomendar um modelo padrão.

### Fuzz de knobs

Com `fuzz.enabled: true`, o `morphix ci` roda cada story dos componentes alterados da PR num teste de widget gerado em modo debug, que é onde o Flutter reporta `RenderFlex overflowed`. O teste é `test/morphix_knob_fuzz_test.dart`, no catálogo escondido. Cada story é montada no tema claro do DS, com `MediaQuery` de fonte ampliada e largura estreita, em combinações de valores-limite dos knobs: texto longo e texto vazio, número no mínimo e no máximo, bool trocado, primeira e última opção, fonte em 2x e largura estreita. Story sem knob (as fixas) roda só as variações de largura e fonte. Não usa rede nem IA: é determinístico.

Chaves do bloco:

```yaml
fuzz:
  enabled: false                         # padrão false
  gate: warn                             # warn | block
  scope: changed                         # changed | all
  max_stories: 30                        # stories por PR
  max_cases: 12                          # casos por story
  timeout_seconds: 300                   # o teste para sozinho; o processo morre 60 s depois
  text_scale: 2.0                        # escala de texto dos casos ampliados
  narrow_width: 320                      # largura dos casos estreitos, em px
  long_text_length: 160                  # tamanho do texto longo
  kinds: [overflow, layout, exception]   # o que conta como achado
```

| Chave | Padrão | Valores válidos |
| --- | --- | --- |
| `enabled` | `false` | `true` ou `false` |
| `gate` | `warn` | `warn` ou `block` |
| `scope` | `changed` | `changed` ou `all` |
| `max_stories` | `30` | inteiro de 1 a 1000 |
| `max_cases` | `12` | inteiro de 1 a 100 |
| `timeout_seconds` | `300` | inteiro de 10 a 3600 |
| `text_scale` | `2.0` | número maior que 1 e até 5 |
| `narrow_width` | `320` | inteiro de 80 a 4000; o `doctor` avisa se não for menor que a largura de `diff.viewport` |
| `long_text_length` | `160` | inteiro de 10 a 5000 |
| `kinds` | `overflow`, `layout`, `exception` | lista com essas três palavras |

Valor fora da faixa dá `MX-102`.

**O que conta como achado:**

- `overflow`: a mensagem `overflowed by` do Flutter.
- `layout`: outros erros da biblioteca de rendering, como constraints sem limite.
- `exception`: qualquer outro erro lançado ao montar, medir ou pintar.

Achados com o mesmo tipo e mensagem (números ignorados) na mesma story viram um só, com a contagem de casos. **O `assert` do construtor não conta:** quando ele recusa uma combinação de knobs, o caso vai para `invalid`, como no Studio, e não para os achados.

**Gate:**

- `gate: warn` (padrão): o comentário ganha a nota "Knob fuzz" e o bloco `<details>` "Knob fuzz". O status da PR não muda.
- `gate: block`: somente achados classificados como novos em uma comparação completa bloqueiam a PR com `MX-252` até a aprovação. Achados preexistentes não bloqueiam. Se a comparação estiver parcial ou indisponível, a condição é sinalizada e não bloqueia. A aprovação é única: a mesma label `diff.approval_label` (ou `/morphix approve`) aceita os achados do fuzz.

**K2 (implementado localmente; aceite no playground pendente):** no push, publicar `fuzz.json` com cobertura `all` e o SHA do commit quando `fuzz.enabled: true`. Na PR, comparar com o relatório da Base somente se o SHA da Base coincidir e as configurações de fuzz forem idênticas (`width`, `narrowWidth`, `textScale`, `longTextLength`, `maxCases`, versão e `kinds`). O relatório da Base também precisa ser válido, completo e ter cobertura total; relatório ausente, legado ou incompatível não é tratado como Base vazia. A comparação informa se está `available`, `partial` ou `unavailable`. Com `gate: block`, apenas achados **novos** em uma comparação completa bloqueiam; achados **preexistentes** e **sem comparação** não bloqueiam. Truncamento, execução incompleta ou casos ignorados tornam a comparação parcial e não bloqueiam. No Studio, componentes com achados recebem um selo lateral e a revisão por componente mostra a aba **Limites visuais**, com os estados **novo**, **preexistente** e **sem comparação** e sinalização de cobertura parcial ou casos ignorados.

**Custo e limites:**

- `scope: changed` (padrão) testa só os componentes alterados da PR que existem no Head; `scope: all` testa todo o catálogo.
- `max_stories` e `max_cases` limitam o trabalho, e `timeout_seconds` limita o tempo do teste.
- Ao atingir um desses limites, o resultado é parcial e o comentário traz a nota `MX-253`.
- Se o próprio fuzz falhar ou não gravar resultado, vira a nota `MX-251`, e o diff visual roda normalmente.

**Reproduzir localmente.** Na raiz do design system:

1. `dart run morphix generate`: gera o catálogo escondido em `.dart_tool/morphix/catalog`, com o teste.
2. Escreva `build/morphix_fuzz_input.json` dentro do catálogo (`.dart_tool/morphix/catalog/build/`). As chaves são as de `fuzzInput`; `components` é a lista de ids, ou `null` para todos os componentes:

```json
{
  "schemaVersion": 1,
  "components": ["ds_button"],
  "maxStories": 30,
  "maxCases": 12,
  "deadlineMs": 300000,
  "width": 600,
  "height": 1200,
  "narrowWidth": 320,
  "textScale": 2.0,
  "longTextLength": 160
}
```

3. Em `.dart_tool/morphix/catalog`, rode `flutter test test/morphix_knob_fuzz_test.dart`. O resultado é gravado em `build/morphix_fuzz_result.json`.

## Aprovação

A aprovação é a label `diff.approval_label` (padrão `morphix-approved`) na PR. Ela funciona igual nas três plataformas:

- **GitHub:** a label ou o comentário `/morphix approve` (`/morphix reset` remove). Só quem tem permissão de escrita pode usar o comando.
- **GitLab:** a label no MR, inclusive pelo `/label ~morphix-approved` nativo. O status é atualizado na próxima execução do pipeline.
- **Azure DevOps:** a tag na PR. O status é atualizado na próxima execução da build validation.

Com `diff.fail_on_changes: true`, o status falha até a aprovação. Com `false`, ele só informa.

A aprovação é única. Quando o Figma está em `block`, a mesma label (ou `/morphix approve`) aceita também as divergências do Figma, e o comentário diz isso. Com `fuzz.gate: block`, a mesma aprovação aceita também os achados do fuzz de knobs.

### Confiabilidade das capturas

Ao gerar o catálogo, o Morphix avisa sobre possíveis telas com `Scaffold`
anotadas como componentes sem dimensões definidas. Para telas e etapas de
fluxo, use `@MorphixPage` para fornecer um viewport. O aviso é uma heurística
e não muda a anotação automaticamente.

O runner verifica cada lado, variação e tema. No `morphix-diff/report.json`
(schema 1), o campo opcional `captureIssues` identifica `componentId`,
`storyId`, `theme`, `side` (`base` ou `head`) e `reason`.

- `renderError` indica erro reportado pelo Flutter ou uma prévia inválida.
- `notReady` indica que o Flutter não confirmou a variação solicitada.
- `empty` indica uma imagem uniforme ou quase uniforme, inclusive no tema escuro.
  Fundos sólidos podem ser intencionais. Confira a imagem no Studio.

As duas primeiras ocorrências no **Depois** falham o CI mesmo com a etiqueta
de aprovação. Imagens uniformes e problemas no **Antes** geram avisos.
Os limites de diferença visual continuam valendo. O status dos pixels continua
compatível com relatórios anteriores. Para determinar se uma comparação é
confiável, consulte também `captureIssues`. Prévias com SDK antigo podem não
emitir o sinal de erro do Flutter.

## Códigos de erro

Todo erro do `morphix ci` tem um código, aparece no log e no comentário da PR, e diz como resolver.

| Código | Problema | Como resolver |
| --- | --- | --- |
| MX-101 | `morphix.yaml` não encontrado | `dart run morphix init` na raiz, ou `--config` |
| MX-102 | Valor inválido no `morphix.yaml` | Corrija a chave citada; `dart run morphix doctor` confere |
| MX-105 | Falha ao gerar o catálogo | Confira `package_dir`, `widgets_dirs` e as anotações `@Morphix`; `dart run morphix generate` mostra o mesmo erro |
| MX-201 | `flutter build web` falhou | Veja o log do build |
| MX-202 | Sem Base para comparar | Rode o Morphix na branch principal, ou `diff.base_build: local` |
| MX-203 | O build da Base falhou | A branch principal precisa compilar sozinha |
| MX-204 | O runner de diff falhou | Node.js 20+ e download do Chromium |
| MX-205 | Comando obrigatório não instalado | Instale o comando citado ou use o template da sua CI |
| MX-206 | Stories que falham um `assert` do construtor | Ficam fora do preview e do diff. Corrija os valores em `@Morphix(args: ...)` ou use `skipStories` |
| MX-207 | Falha de captura na prévia da PR | Verifique a variação e o tema indicados, corrija a renderização e rode a comparação novamente |
| MX-251 | O fuzz de knobs falhou ou não terminou | Veja o log da etapa do fuzz; o diff visual rodou normalmente. Para repetir, `flutter test test/morphix_knob_fuzz_test.dart` em `.dart_tool/morphix/catalog` |
| MX-252 | O fuzz achou problemas de layout novos em uma comparação completa com `fuzz.gate: block` | Corrija o overflow ou erro citado, ou aprove com a label `diff.approval_label`; com `fuzz.gate: warn` o achado só é reportado |
| MX-253 | O fuzz de knobs atingiu o limite; o resultado é parcial | Aumente `fuzz.max_stories`, `fuzz.max_cases` ou `fuzz.timeout_seconds`, ou mantenha `fuzz.scope: changed` |
| MX-301 | A publicação falhou | Credenciais e permissões do destino |
| MX-302 | Push no gh-pages recusado | `contents: write`, ou outro `previews.target` |
| MX-303 | Credenciais do bucket ausentes ou recusadas | Configure OIDC ou as chaves do provedor |
| MX-304 | PR de fork: compilado mas não publicado | Um mantenedor roda de uma branch do repo |
| MX-305 | A poda de previews sem PR aberta falhou; o preview da execução foi publicado | Token com leitura de PRs e escrita no destino; `ci prune --dry-run` lista o que seria removido; `previews.prune_on_run: false` desliga |
| MX-306 | O site do `gh-pages` passou de `previews.size_warn_mb` (o limite do GitHub Pages é 1 GB) | Feche ou faça merge de PRs antigas, mantenha `previews.share_runtime` ligado ou use `previews.target: bucket` |
| MX-401 | Sem permissão para comentar ou marcar status | Permissões de PR da sua CI (veja acima) |
| MX-402 | CI sem integração de PR | O resultado está no log e em `.morphix/` |
| MX-501 | Mudanças visuais aguardando revisão | Revise no Studio e aplique a label |
| MX-601 | Token do Figma ausente ou sem permissão | Defina a variável citada em `figma.token_env` com um token que leia o arquivo (escopo `file_content:read`) |
| MX-602 | Limite de requisições do Figma | Rode de novo mais tarde; a referência fica em cache por versão do arquivo |
| MX-603 | Node do Figma não encontrado | Confira o `figmaUrl` (node-id) do componente citado |
| MX-604 | Divergências do Figma aguardando revisão | Revise no Studio e aplique a label (aprova também o visual) |
| MX-701 | Chave do provedor de IA ausente | Defina a variável citada em `ai.api_key_env`, ou limpe `ai.model` |
| MX-702 | O provedor de IA falhou ou estourou o limite | A explicação determinística é usada; rode de novo ou confira a cota |
| MX-703 | Saída da IA inválida, descartada | Nada a fazer; a explicação determinística aparece |
| MX-704 | A explicação do código falhou | Veja o log da etapa de explicação; o diff visual rodou normalmente |
| MX-705 | A checagem de tokens falhou | Veja o log da etapa de explicação; a explicação e o diff visual rodaram normalmente |
| MX-801 | A análise de impacto falhou | Veja o log da etapa do grafo; o diff visual rodou normalmente |
| MX-802 | Grafo da Base indisponível | Rode o Morphix na branch principal para publicar o grafo da Base; até lá a análise usa só o Head, e toda declaração alterada conta como mudança |
| MX-803 | `diff.scope: affected` sem grafo | Ligue `graph.enabled` ou veja a nota MX-801; o diff rodou com `auto` |
| MX-804 | Falha na análise de governança | Confira caminhos, sintaxe Dart, política e compatibilidade da base |
| MX-851 | Falha ao atualizar ou publicar o retrato do Impact Center (`_morphix/impact/` ou API) | Veja o log e confira as permissões de destino ou API; não bloqueia o preview nem o diff visual |
| MX-852 | Snapshot ou ref Git de corte/RC indisponível | Garanta `fetch-depth: 0` no checkout ou passe `--from`/`--to` válidos |
| MX-853 | Falha ao enviar notificação para o Microsoft Teams (ou variável `webhook_env` ausente/não HTTPS) | Defina a variável em `webhook_env` com uma URL HTTPS válida e veja o log; não bloqueia a PR nem a RC |
| MX-901 | A leitura de VoiceOver (`morphix a11y`) falhou | Veja o log do teste; rode `flutter test test/morphix_a11y_test.dart` em `.dart_tool/morphix/catalog` |
| MX-902 | A PR introduz problemas de VoiceOver (`a11y.gate: block`) | Corrija o achado citado, ou aplique a label de aprovação |
| MX-903 | Leitura de VoiceOver da Base indisponível | Ligue o `a11y` na branch padrão para publicá-la; até lá nada bloqueia |
| MX-904 | Relatório de analytics indisponível ou inválido | Confira a [publicação do relatório](analytics-testing.md) e o limite de 1 MiB |

`MX-305` e `MX-306` são avisos da publicação: viram nota no comentário (ou no resumo do job) e nunca mudam o status da PR nem derrubam o diff visual.

Os códigos `MX-25x` (fuzz de knobs), `MX-6xx`, `MX-7xx`, `MX-8xx` e `MX-9xx` são dos eixos opcionais (fuzz, Figma, IA, grafo, acessibilidade e analytics). Exceto o `MX-904`, que aparece apenas no log, viram nota no comentário e nunca derrubam o diff visual; só o `MX-604` e o `MX-252` (este com `fuzz.gate: block`) mudam o status da PR.

## Saídas do job

Ao executar `ci run` para push, PR, fechamento, rótulo ou comentário, o Morphix inclui no resumo do job do GitHub Actions ou do Azure Pipelines um bloco JSON de operação. No Azure ele usa `morphix-operation.md` para preservar o relatório da revisão. A versão 1 contém `schemaVersion`, `event`, `startedAt` e `finishedAt` em UTC, `durationMs` e `status` (`success` ou `failed`). Em caso de falha, `errorCode` identifica o código MX, a reprovação da revisão (`gate_failed`), um erro inesperado (`unexpected_error`) ou falha de limpeza (`cleanup_failed`). O bloco não inclui mensagens de exceção, URLs nem credenciais.

O registro começa em `CiRunner.run()`, após a leitura da configuração e do contexto. Não cobre falhas anteriores a essa etapa, execuções agendadas de limpeza ou comandos avulsos como `ci cut`. Uma falha de escrita do bloco gera aviso e preserva o resultado da operação.

Além do comentário, o `morphix ci` grava em `.morphix/`:

- `.morphix/comment.md`: o comentário publicado na PR.
- `.morphix/report.json`: `verdict`, `title`, `summary`, `previewUrl`, `branch`, `sha`, `diff` e o novo `review`.

No preview do Head é publicado o `morphix-review.json`, ao lado do `morphix_manifest.json`. Exemplo:

```json
{
  "schemaVersion": 1,
  "sha": "abc123",
  "baseSha": "def456",
  "axes": {
    "visual": {
      "enabled": true,
      "changedComponents": 1,
      "changedStories": 2,
      "totalStories": 40,
      "maxPercent": 3.2
    },
    "impact": { "enabled": false },
    "figma": { "enabled": false },
    "explain": { "enabled": false }
  },
  "components": {
    "button": {
      "change": "modified",
      "visual": { "status": "changed", "maxContentDiffPercent": 3.2 },
      "impact": null,
      "explain": null,
      "figma": null
    }
  }
}
```

Todo campo novo é opcional. O Studio trata ausência como eixo desligado.

Com `ai.enabled: true`, o preview do Head também publica `morphix-explain/explain.json`. Nele, `mode` é `deterministic` ou `ai`; com IA, o arquivo traz `provider`, `model`, `usage` (tokens de entrada e saída) e `ai` (quantos componentes foram narrados, quantos foram descartados e o que foi cortado). Em `morphix-review.json`, a IA só troca o `headline` do componente, e `axes.explain.mode` vira `ai`.

Com o grafo ligado, o preview do Head também publica `morphix-graph/graph.json`. Ele tem nós `widget`, `token`, `theme`, `story`, `symbol` e `file`, e arestas `uses`, `extends`, `token` e `theme`. Arestas com `uncertain: true` são de widget escolhido em runtime. O arquivo tem `schemaVersion: 1`, e as mudanças nele são só aditivas. Exemplo:

```json
{
  "schemaVersion": 1,
  "sha": "abc1234",
  "package": "morphix_design_system",
  "nodes": [
    { "id": "package:ds/src/widgets/ds_card.dart#DsCard", "kind": "widget", "name": "DsCard", "file": "lib/src/widgets/ds_card.dart", "component": "ds_card", "hash": "9f2c..." }
  ],
  "edges": [
    { "from": "package:ds/src/widgets/ds_card.dart#DsCard", "to": "package:ds/src/widgets/ds_button.dart#DsButton", "kind": "uses", "uncertain": false }
  ]
}
```

No `morphix-review.json`, o grafo aparece em `axes.impact` (resumo do eixo) e em `components.<id>.impact`, com `role` (`changed`, `dependent` ou `global`), `via`, `path` e `depth`. O preview do Head também publica `morphix-graph/impact.json`: a saída de `morphix_graph impact` sem filtro, lida pelo `morphix_mcp` (ver `docs/mcp.md`).

Com `fuzz.enabled: true`, o preview do Head também publica `morphix-fuzz/fuzz.json` (`schemaVersion: 1`), com `components.<id>.stories.<story>` (`cases`, `invalid` e `findings`, cada achado com um exemplo de largura, escala e knobs). Em `morphix-review.json`, o eixo `fuzz` e `components.<id>.fuzz` aparecem só quando o fuzz está ligado.

## Segurança

- O token da CI só é usado para publicar o preview e escrever na PR. Ele nunca aparece no log.
- PRs de fork não recebem segredos e não publicam nada.
- O `/morphix approve` confere a permissão de quem comentou.
- Cada job recebe só as permissões listadas acima.
- No modo determinístico da explicação, nada é enviado para fora da CI.
- Com IA, só vão para o provedor os fatos e o diff descritos em [Explicação com IA (BYOK)](#explicação-com-ia-byok). Arquivos de `ai.redact` e a lista fixa de arquivos com segredo nunca saem, e toda linha passa pela redação.
- `/morphix explain` não executa código da PR. Roda em `issue_comment`, que tem os secrets mesmo em PR de fork, então não faz checkout nem build: lê só o `explain.json` publicado e o diff pela API do GitHub. Quem comenta precisa de permissão de escrita.
- A chave da IA vive só em variável de ambiente ou secret. Ela nunca vai para arquivo nem para log; mensagens de erro do provedor passam pela redação e trocam a própria chave por `[redacted]`.
- O CLI esconde a variável de `ai.api_key_env` de todo processo filho (`flutter build`, git, runner), passando-a vazia. Com outro nome de variável, defina-a só no `env` do job.
- A IA nunca aprova nem bloqueia a PR.
- A tabela da checagem de tokens é lida como texto do código do Head: nenhum código da PR é executado. Caminhos do `graph.json` fora do repositório e links simbólicos são ignorados. As notas mostram só valores dos literais, já com a redação abaixo aplicada.
- Valores com cara de segredo (prefixos de chave de provedor, chave privada, JWT, URL com usuário e senha) e strings de nomes como `apiKey`, `password`, `clientSecret` ou `refreshToken` (nomes que só começam com a palavra, como `passwordLabel` ou `colorToken`, não contam) aparecem como `[redacted]` no comentário e no `explain.json`. O `explain.json` é público quando o preview é público.

## Limites desta versão

- No Azure DevOps e no GitLab, o preview de uma PR fechada é removido pela execução agendada (`morphix ci prune`), não na hora. Sem o schedule ele só é sobrescrito no próximo push da branch.
- O runtime compartilhado (`previews.share_runtime`) funciona no `gh-pages` e no [Azure Blob](azure-pipelines-github.md#canvaskit-compartilhado). Em S3, R2 e GCS cada prévia mantém seu `canvaskit/`. O `main.dart.js` continua separado por prévia em todos os destinos.
- No Azure Blob, `previews.prune_duplicate_canvaskit: true` permite [limpar duplicatas de CanvasKit em PRs internas](azure-pipelines-github.md#duplicatas-de-canvaskit-em-prévias-ativas) ao publicar. Desligado por padrão. Exige prefixo exclusivo e publicações serializadas.
- A poda a cada execução (`previews.prune_on_run`) é só do GitHub. O histórico da branch `gh-pages` continua crescendo a cada deploy; o limite de 1 GB do Pages é sobre o site publicado, não sobre o histórico.
- O grafo de impacto não enxerga chamada dinâmica, reflexão nem código gerado fora de `lib/`. Apps consumidores (quem usa o DS, como o checkout de um app) ficam para uma fase futura.
- A label de aprovação no Azure e no GitLab só vale depois que o pipeline roda de novo.
- O fuzz de knobs roda só no tema claro padrão. K2 já compara com a Base compatível; a comparação e o gate apenas para achados novos dependem de relatório válido, completo e com cobertura total. A validação no playground segue pendente.
- A explicação do código é determinística e cobre só o que está no diff. Mudanças de fonte, asset ou pacote externo aparecem como "no cause found". Sem grafo, a evidência é parcial.
- O leitor de literais lê o diff linha a linha, então três casos dão resultado impreciso: string `'''` de várias linhas (o corpo vira falsos literais numéricos), hunk que começa dentro de um `/* */` aberto antes dele (o texto do comentário é lido como código) e valor reescrito em várias linhas (`line` aponta a linha da chamada inteira, não a do argumento alterado).
- A IA (A1) só reescreve o texto determinístico, sem imagens (`ai.images` ainda não é usado). O `/morphix explain` é só GitHub; no Azure e no GitLab a IA roda só com `mode: auto`.
- O modelo padrão não está fixado: o custo real por PR ainda não foi medido. O aceite do A1 com chave real ainda não foi feito.
- O `morphix_mcp` já lê o `explain.json` (A1.5).


## Acessibilidade: leitura de VoiceOver (`morphix a11y`)

Plano [pages-flows-a11y.md](plans/pages-flows-a11y.md). O comando roda localmente, sem PR e sem gate (VO-1):

```bash
dart run morphix a11y [--component ds_button] [--text-scale 2] [--lang pt|en] [--fail-on-findings]
```

Cada story é renderizada com semântica ligada, em Light, com texto 1x e 2x ("Larger Text" do iOS), e o Morphix lê a **travessia de acessibilidade** do Flutter, a mesma ordem de paradas do VoiceOver. A saída tem, por story, o **roteiro de leitura** numerado ("1. Pagar, botão") e os achados:

| Achado | Quando |
| --- | --- |
| `missing_label` | elemento tocável ou campo sem rótulo nem valor |
| `image_unlabeled` | imagem sem rótulo (rotule ou use `ExcludeSemantics`) |
| `redundant_role` | o rótulo repete o papel ("Botão Pagar") |
| `duplicate_label` | vários elementos tocáveis lidos com o mesmo rótulo |
| `reading_order` | a leitura volta para cima ou para trás na linha (considera RTL) |
| `touch_target` | área de toque menor que 44x44 pt |
| `offscreen` | com texto grande, o elemento sai da tela |
| `nothing_read` | a story não expõe nenhum elemento acessível |

O relatório completo vai para `.morphix/a11y.json`. **É uma simulação** a partir da árvore semântica do Flutter: não cobre gestos, rotor, verbosidade de dicas nem anúncios, e não substitui testar com o VoiceOver em um aparelho.

Se o teste Flutter da leitura falhar, o comando informa `MX-901` mesmo que um
relatório parcial tenha sido gerado; esse relatório não é tratado como uma
leitura concluída. Consulte o log do teste para identificar a causa. A opção
`--fail-on-findings` também faz o comando falhar quando encontra problemas de
acessibilidade, mesmo que a leitura tenha sido concluída.

### Na PR (VO-2)

Com `a11y.enabled: true`, o `morphix ci` faz o mesmo para os componentes alterados da PR e **compara com a leitura da Base**:

```yaml
a11y:
  enabled: true
  gate: warn        # warn | block
  scope: changed    # changed | all
```

- A leitura do Head vai publicada em `morphix-a11y/a11y.json`, junto com o preview. A leitura da Base é a que a branch padrão publicou, então **ligue o `a11y` na branch padrão primeiro**. Sem ela, a PR mostra todos os achados do Head e a nota `MX-903`, e nada bloqueia.
- O campo opcional `readingLocale` do relatório v1 indica o idioma dos termos gerados no roteiro. O CI usa `pt-BR` e a CLI com `morphix a11y --lang en` gera `en-US`. Os rótulos fornecidos pelo aplicativo permanecem originais. Ao ouvir, o Studio usa o idioma do Head. Relatórios antigos ou com valor desconhecido usam o idioma da interface. Gere e publique o relatório novamente para que a voz acompanhe o roteiro independentemente da interface.
- O comentário ganha o bloco **VoiceOver**: tabela dos achados que a PR **introduz** (ausentes na Base) e o diff do roteiro de leitura ("- Pagar, botão / + botão"). Um achado antigo não aparece nem bloqueia; a identidade do achado é o tipo mais o rótulo e o papel dos elementos, então mover um elemento não o torna novo.
- `gate: warn` só informa. `gate: block` barra a PR com `MX-902` quando ela introduz achados, e a aprovação normal (label ou `/morphix approve`) a libera.
- `morphix-review.json` ganha `axes.a11y` (`findings`, `newFindings`, `readingChanges`, `components`, `baseAvailable`, `blocking`) e `components.<id>.a11y`. Os campos são opcionais e o `schemaVersion` continua 1.
- Se a leitura falhar, vira a nota `MX-901` e nunca derruba o diff visual.
