# Azure Pipelines com repositório no GitHub

Este guia mostra como conectar um repositório hospedado no **GitHub** a uma pipeline no **Azure DevOps** para gerar e hospedar o Morphix Studio e os previews diretamente no **Azure Storage (`$web`)**, sem usar `gh-pages`.

## Visão geral

```mermaid
flowchart LR
  GH["GitHub (código + PR)"] -->|dispara build| AZP["Azure Pipelines"]
  MX["pablostefan/morphix (template)"] -->|"@morphix"| AZP
  AZP -->|"AzureCLI@2 (ARM)"| WEB["Azure Storage ($web)"]
  AZP -->|"MORPHIX_TOKEN (PAT)"| GH
```

| Serviço | Papel | Onde fica |
| --- | --- | --- |
| **GitHub** | Código-fonte, PRs, comentários e commit status | Seu repositório |
| **Portal Azure** (`portal.azure.com`) | Hospedagem estática (`$web`) e identidade (Service Principal) | Sua assinatura Azure |
| **Azure DevOps** (`dev.azure.com`) | Execução da pipeline, Service Connections e segredo `MORPHIX_TOKEN` | Sua organização no Azure DevOps |

## Pré-requisitos

- `az` CLI instalado (`brew install azure-cli`) e logado na assinatura Azure (`az login`).
- Organização e projeto criados no [Azure DevOps](https://dev.azure.com).
- PAT do GitHub com permissão para PRs e status (`Pull requests: Read & write` e `Commit statuses: Read & write` em token fine-grained, ou escopo `repo` no clássico).

---

## Passo 1: Criar a hospedagem estática na Azure

No Azure Storage, o recurso **Static website** cria o container `$web` e publica o site em uma URL `https://<conta>.zXX.web.core.windows.net/`.

```bash
# Em assinaturas novas, registre o provider Microsoft.Storage antes da primeira criação
az provider register --namespace Microsoft.Storage --wait

# Resource Group e Storage Account (o nome da conta deve ser único globalmente: 3-24 letras/números minúsculos)
az group create --name rg-morphix-previews --location eastus -o table

az storage account create \
  --name <conta> \
  --resource-group rg-morphix-previews \
  --location eastus \
  --sku Standard_LRS \
  --kind StorageV2 \
  --allow-blob-public-access false \
  -o table

# Habilita Static website ($web)
az storage blob service-properties update \
  --account-name <conta> \
  --static-website \
  --index-document index.html \
  --404-document index.html

# Captura a public_url para colocar no morphix.yaml
az storage account show \
  --name <conta> \
  --resource-group rg-morphix-previews \
  --query primaryEndpoints.web -o tsv
```

---

## Passo 2: Criar Service Principal e permissões (RBAC)

A pipeline autentica na Azure via `AzureCLI@2` usando uma Service Connection ARM ligada a um Service Principal com acesso à Storage Account:

```bash
STORAGE_ID=$(az storage account show -n <conta> -g rg-morphix-previews --query id -o tsv)

# Permissão para ler/gravar blobs em $web
az ad sp create-for-rbac \
  --name sp-morphix-ci \
  --role "Storage Blob Data Contributor" \
  --scopes "$STORAGE_ID" \
  -o json
```

Guarde `appId`, `password` e `tenant` retornados pelo comando. Em seguida, dê `Reader` na assinatura para que o botão **Verify and save** no Azure DevOps consiga validar a conexão:

```bash
SUBSCRIPTION_ID=$(az account show --query id -o tsv)

az role assignment create \
  --assignee <APP_ID> \
  --role Reader \
  --scope "/subscriptions/$SUBSCRIPTION_ID"
```

---

## Passo 3: Criar as Service Connections no Azure DevOps

No projeto do Azure DevOps, acesse **Project settings > Service connections**:

1. **ARM (`azure-morphix-storage`):**
   - **New service connection > Azure Resource Manager > App registration or managed identity (manual)** (ou *Service principal (manual)*) com credencial **Secret**.
   - Preencha **Environment** (`Azure Cloud`), **Scope Level** (`Subscription`), **Subscription Id** (`<SUBSCRIPTION_ID>`), **Subscription Name**, **Application (client) ID** (`<APP_ID>`), **Secret** (`<CLIENT_SECRET>`) e **Tenant ID** (`<TENANT_ID>`).
   - Nome: `azure-morphix-storage`.
   - Marque **Grant access permission to all pipelines** e clique em **Verify and save**.

2. **GitHub (`github-morphix`):**
   - **New service connection > GitHub > Personal access token**.
   - Cole o PAT do GitHub.
   - Nome: `github-morphix`.
   - Marque **Grant access permission to all pipelines** e clique em **Verify and save**.

---

## Passo 4: Configurar os arquivos no repositório do GitHub

### `morphix.yaml`

No agente restrito, substitua `<conta>` pelo nome real e use o endereço HTTPS
do Static website da Storage Account, sem credenciais, SAS ou fragmento.

```yaml
restricted_environment: true
previews:
  target: bucket
  public_url: https://<conta>.z13.web.core.windows.net
  bucket:
    provider: azure
    account: <conta>
    name: '$web'
```

O perfil é opcional. Quando ativo, aceita Azure Blob ou `previews.target: artifact`
para gerar o site sem upload. Os builds locais da Base e da Head incluem
`--no-web-resources-cdn`. O agente ainda precisa ter acesso às dependências
do Flutter e do projeto ou tê-las em cache.

Execute `dart run morphix doctor --json` com as mesmas variáveis do job.
Em PRs do Azure Pipelines, o diagnóstico exige `MORPHIX_TOKEN` ou o token
alternativo do repositório (`GITHUB_TOKEN` para GitHub e `SYSTEM_ACCESSTOKEN`
para Azure Repos). Segredos ausentes ou literais como `$(VAR)` geram erro
também na narração com IA, API da Central de Impacto e notificações configuradas.
A simulação de notificações dispensa os webhooks. O diagnóstico é local e
não comprova conectividade, permissões de escrita ou entrega ao canal.

### Publicação incremental e limpeza no Azure Blob

Reserve um contêiner ou prefixo exclusivo por projeto. Evite sobreposição de
prefixos e serialize as publicações e remoções que usam a mesma pasta. A CLI
recusa curingas e segmentos `.` ou `..` no prefixo, pois `delete-batch` usa
padrões de nome.

A cada publicação do catálogo, o Morphix consulta os blobs da branch com
`az storage blob list --num-results '*'`. Mantém arquivos com o mesmo caminho,
tamanho e Content-MD5 e envia os demais em lote, inclusive os sem checksum.
O log mostra arquivos e bytes enviados e reutilizados. Se sobrarem blobs
na pasta da prévia ausentes do build atual, o log informa a quantidade e
o tamanho (`remote-only`) usando a mesma listagem. Por padrão, preserva esses arquivos. A ausência no build não comprova que podem ser apagados. As métricas excluem
o Studio, o índice e os relatórios de impacto. A comparação reduz transferências
na mesma branch. A listagem consome operações no Storage e a CLI precisa de
espaço temporário para os arquivos alterados.

#### Duplicatas de CanvasKit em prévias ativas

Em uma pipeline confiável, com prefixo exclusivo por projeto e publicações
serializadas, use `previews.prune_duplicate_canvaskit: true` para remover
duplicatas depois de migrar uma prévia para o runtime compartilhado. O padrão
é `false`. Comece pelo log `remote-only` com a opção desligada. Esse total
inclui arquivos que continuarão preservados.

As opções `previews.prune_stale_assets` e `previews.prune_unused_runtimes`
também ficam desligadas por padrão. A primeira inventaria apenas arquivos
gerenciados em `assets/` e `morphix-diff/` e remove, na publicação seguinte,
somente itens ausentes do build atual que ainda tenham o tamanho, MD5 e ETag
registrados. A segunda pode ser usada em uma manutenção serializada para
remover runtimes compartilhados sem referência depois de validar `main`,
pré-visualizações e o conteúdo do runtime. Sem inventário completo, ETag ou
manifesto verificável, nada é removido.

A opção atua na publicação da branch de uma PR interna. Exige os marcadores
anteriores, a mesma branch, o novo manifesto com o SHA esperado, o bootstrap
publicado e o inventário do runtime compartilhado verificados. Só considera
arquivos do CanvasKit presentes no build atual, com o mesmo tamanho e
Content-MD5 da cópia antiga. Cada exclusão usa o nome exato e o ETag original
em `--if-match`. Sem ETag válido o arquivo fica. Uma falha condicional
interrompe a limpeza sem desfazer as exclusões anteriores. A próxima publicação
pode tentar novamente. Para interromper, desative a opção.

O processo não remove arquivos exclusivos da versão anterior, a pasta
compartilhada, o Playground nem a branch padrão. O ETag protege cada arquivo,
mas não torna a publicação atômica. Considere o custo das leituras e exclusões
e a retenção de versões anteriores e blobs excluídos.

A limpeza considera apenas pastas com `index.html` e `morphix_manifest.json`
na raiz e confere a branch gravada no manifesto antes de remover o prefixo
inteiro. A branch padrão e o Playground são preservados. No evento de fechamento,
a branch e o SHA também precisam coincidir com o evento. Se o manifesto não
identificar a prévia, investigue o aviso antes de remover arquivos manualmente.
A conferência e a exclusão são operações distintas.

Em um job confiável com acesso ao Storage e à lista de PRs, simule com
`dart run morphix ci prune --dry-run` e execute `dart run morphix ci prune`
para remover as prévias elegíveis. No Azure Blob a simulação confere o manifesto e mostra, por prévia e no
total, a quantidade de blobs ativos e os bytes elegíveis. Se faltar o tamanho
de algum blob, o total em bytes aparece como indisponível. Versões anteriores,
exclusão reversível e custos de operação ficam fora da estimativa.

Mesmo sem prévias vencidas, a simulação inventaria o CanvasKit compartilhado.
Se houver runtimes, lê um `flutter_bootstrap.js` por publicação, inclusive
a branch principal e o Playground. O resumo separa as versões sem referência
observada e seus bytes da estimativa de remoção. Marcadores inválidos ou
tamanhos desconhecidos tornam o inventário incompleto. Uma publicação em
andamento pode ainda criar referências. Nenhum runtime é excluído.

Para ensaiar a limpeza diária, passe `pruneDryRun: true` ao template. Apenas
execuções com `Build.Reason=Schedule` simulam a poda. Push e PR continuam
publicando normalmente. Depois de revisar o log, defina `pruneDryRun: false`
(padrão) para efetivar a limpeza a partir do próximo agendamento. A execução
real consulta novamente as PRs e os manifestos. Agende o job para recuperar
eventos perdidos. Evidências privadas de revisão seguem [outro ciclo](azure-review.md).

### CanvasKit compartilhado

Com `previews.share_runtime: true` (padrão), o Azure Blob recebe o CanvasKit
em `<prefixo>/_morphix/canvaskit/<sha256>/` antes da prévia. O hash inclui
os caminhos relativos e o conteúdo dos arquivos. Duas branches com o mesmo
runtime usam a mesma pasta. Uma alteração no runtime gera outro endereço,
mesmo com a mesma revisão do Flutter. Sem Content-MD5 remoto, o lote pode
reenviar bytes para o mesmo endereço.

O bootstrap da prévia usa o caminho relativo até essa pasta. O build local
fica intacto. Se uma prévia migrada ainda trouxer uma cópia local do CanvasKit,
a Base evita o segundo download quando o SHA-256 local coincide com o do
bootstrap e a listagem compartilhada confirma caminhos, tamanhos e Content-MD5.
Em caso de divergência ou MD5 ausente, baixa a cópia compartilhada.
Ao baixar a Base, o Morphix valida o hash do runtime e restaura
a pasta local. Se faltar conteúdo ou o hash divergir, a comparação falha com
`MX-202` antes da captura. Bootstrap incompatível ou sem revisão do engine
mantém o CanvasKit local.

Para voltar ao formato anterior, defina `previews.share_runtime: false` e
republique as branches. A leitura continua aceitando prévias compartilhadas.
A limpeza por PR preserva todos os runtimes compartilhados. Não aplique
expiração por idade nessa pasta, pois uma prévia ativa pode depender dela.
Cópias antigas por branch permanecem até a remoção da prévia. A coleta de
runtimes sem referências requer uma etapa separada.

### `azure-pipelines-morphix.yml`

Crie o arquivo na raiz do repositório do GitHub:

```yaml
trigger:
  branches:
    include:
      - main

pr:
  branches:
    include:
      - main

schedules:
  - cron: '0 3 * * *'
    displayName: Remove previews of closed PRs
    branches:
      include:
        - main
    always: true

resources:
  repositories:
    - repository: morphix
      type: github
      name: pablostefan/morphix
      ref: refs/heads/main
      endpoint: github-morphix

pool:
  vmImage: ubuntu-latest

steps:
  - template: templates/azure-pipelines/morphix.yml@morphix
    parameters:
      azureSubscription: azure-morphix-storage
```

Em agentes Azure sem saída para a internet, passe `flutterSdkPath` apontando
para um SDK Flutter já instalado no pool. Sem esse parâmetro, o template mantém
o comportamento padrão de baixar o canal selecionado. Para esse mesmo perfil
restrito, ative `noWebResourcesCdn: true`. O template então usa os recursos web
locais do Flutter e executa a captura sem GPU com timeout de prontidão de 120 s.
Os limites podem ser ajustados por `captureReadyTimeoutMs` e
`captureStartupTimeoutMs` quando o agente for mais lento.

---

## Passo 5: Criar a pipeline e a variável secreta `MORPHIX_TOKEN`

No projeto do Azure DevOps:

1. Vá em **Pipelines > New pipeline > GitHub (YAML)**.
2. Autorize o OAuth / GitHub App **Azure Pipelines** para o seu repositório quando solicitado.
3. Escolha **Existing Azure Pipelines YAML file**, selecione a branch padrão e `/azure-pipelines-morphix.yml`.
4. Antes de rodar, abra **Variables > New variable**:
   - **Name:** `MORPHIX_TOKEN`
   - **Value:** seu PAT do GitHub
   - Marque **Keep this value secret**
5. Salve e rode a pipeline na branch principal para publicar o baseline (e o Morphix Studio) em `public_url`.

### O que fica no Git vs. no Azure DevOps

- **Versionado no Git:** `morphix.yaml` e `azure-pipelines-morphix.yml` (sem segredos).
- **Apenas no Azure DevOps:** Service Connections (`azure-morphix-storage` e `github-morphix`) e variável secreta `MORPHIX_TOKEN`.

---

## Troubleshooting

### `AADSTS530035` no `az login --use-device-code`

Se o Microsoft Entra Security Defaults bloquear o fluxo de device code, autentique informando o tenant no login interativo pelo navegador:

```bash
az login --tenant <TENANT_ID>
```

### `SubscriptionNotFound` ou `Microsoft.Storage` `NotRegistered`

Em assinaturas recém-criadas, o resource provider de Storage pode ainda não estar registrado. Rode:

```bash
az provider register --namespace Microsoft.Storage --wait
```

### `No agent found in pool Azure Pipelines which satisfies the specified demands: Agent.Version -gtVersion 2.199.0`

Organizações novas no Azure DevOps começam com 0 paralelismo nos agentes hospedados (`ubuntu-latest`). Você tem duas opções:

1. Solicitar a cota gratuita de paralelismo à Microsoft ou vincular faturamento à organização.
2. Para testar na hora, registrar um **self-hosted agent** no pool `Default` e trocar `vmImage: ubuntu-latest` por `name: Default` no `azure-pipelines-morphix.yml`:

```bash
# Gere um PAT no Azure DevOps (_usersSettings/tokens) com escopo "Agent Pools (Read & manage)"
./config.sh --unattended \
  --url https://dev.azure.com/<sua-org> \
  --auth pat --token "<AZURE_DEVOPS_PAT>" \
  --pool Default --agent morphix-local --replace --acceptTeeEula
./run.sh
```

Na primeira execução usando o pool `Default`, aprove a permissão de recurso (**View > Permit**) na página do run.

### `403` ao criar Check Run no GitHub

Personal Access Tokens (PATs) do GitHub não podem criar *Check Runs* (`POST /check-runs` retorna `403`, exclusivo de GitHub Apps). Quando `MORPHIX_TOKEN` é um PAT, o Morphix faz fallback automático para **Commit Status** (`POST /statuses/<sha>`), desde que o PAT tenha permissão de `Commit statuses: Read & write` (ou escopo `repo`).
