# Azure do Morphix — ambiente de teste e retenção de imagens

Inventário consultado em 14/12/2026 e atualizado em 15/12/2026, após a ativação da retenção, no grupo de recursos de teste. A configuração de [Azure Pipelines com GitHub](azure-pipelines-github.md) é separada. Os nomes abaixo identificam este ambiente. Para outra instalação, substitua os nomes, URLs e repositório.

**Estado publicado (15/12/2026)** — O serviço usa o GitHub para guardar conversas e o GitHub Pages para buscar prévias. A cópia privada de imagens marcadas está **ativa** no contêiner `morphix-review-evidence`, com o timer diário `cleanupReviewEvidence` e a regra nativa `expire-review-evidence`. O site estático do Storage contém outras cópias públicas de prévias, publicadas pelo Azure Pipelines do consumidor. A retenção abaixo só afeta o contêiner privado. O registro da validação está em [azure-review-validation.md](plans/azure-review-validation.md).

## Recursos ativos

No Portal Azure, abra **Grupos de recursos → rg-morphix-test** na assinatura `Azure subscription 1`. Os três recursos estão em `eastus`. O provedor `Microsoft.Web` está registrado.

| Recurso | Configuração observada |
| --- | --- |
| Plano `ASP-rgmorphixtest-2f1a` | Linux, Flex Consumption FC1. 512 MB por instância, máximo de 40 instâncias, nenhuma pré-aquecida. O máximo é um limite de escala, sem reserva de 40 instâncias. |
| Function App `morphix-review-pablostefan` | Em execução, Functions v4, Node.js 22, Always On desligado. Pacote ZIP compilado, implantação pelo contêiner de blobs com `StorageAccountConnectionString`. Sem identidade gerenciada. |
| Storage `stmorphixpablo01` | StorageV2, Standard_LRS, camada Hot, criptografia com chaves gerenciadas pela Microsoft. Conta compartilhada entre runtime, publicação e site estático. |

### Function App

- **Funções** — `review` recebe GET e POST em `{*path}`, sem prefixo do host. [Studio de revisão](https://morphix-review-pablostefan.azurewebsites.net/index.html) e arquivos em `/assets/` são públicos. A função usa `authLevel: anonymous`. A aplicação valida o Bearer nas rotas `/api/*`. A emissão usa uma chave própria e a revisão exige convite assinado para uma PR aberta. Fechar ou integrar a PR invalida o acesso mesmo que a imagem ainda exista.
- **Rede e configuração geral** — entrada pública habilitada, regra Allow, HTTPS obrigatório, TLS mínimo 1.2 na aplicação e no SCM. FTPS Only, HTTP/2 desligado, sem origens CORS configuradas. Mantenha Studio e API na mesma origem. O limite por convite é de 10 chamadas por minuto por categoria (leitura, escrita, imagem) por processo. Reinícios e escala afetam os contadores.
- **Monitoramento** — sem Application Insights vinculado, logs HTTP desativados e sem caminho de health check configurado. Para acompanhar falhas, verifique o histórico do Actions e as métricas da função. Avalie o custo de ingestão antes de habilitar telemetria detalhada.

### As doze variáveis ativas

Em **Function App → Configurações → Variáveis de ambiente**, consulte os nomes. Não copie valores secretos para o repositório, Studio, chamados ou logs.

| Nome | Valor público ou finalidade |
| --- | --- |
| `AzureWebJobsStorage` | Conexão secreta do runtime. A retenção opcional também usa essa conta para o timer e os blobs. |
| `DEPLOYMENT_STORAGE_CONNECTION_STRING` | Conexão secreta do contêiner de implantação. |
| `REVIEW_ORIGIN` | `https://morphix-review-pablostefan.azurewebsites.net` sem barra final. Mesmo valor de `review.endpoint` no consumidor. |
| `REPOSITORY` | `pablostefan/morphix-ds-playground`. Restringe as operações do serviço a esse repositório. |
| `PREVIEW_ROOT` | `https://pablostefan.github.io/morphix-ds-playground/` com barra final. Origem dos manifests e imagens. |
| `MORPHIX_SIGNING_SECRET` | Segredo de assinatura. A troca invalida todos os convites emitidos. |
| `MORPHIX_INVITE_SECRET` | Segredo independente para emitir convites. Sincronize a troca com o emissor confiável. Convites já assinados continuam válidos. |
| `GITHUB_TOKEN` | Token pessoal de acesso restrito. Permissões necessárias no repositório são leitura de pull requests e leitura e escrita de issues. Renove antes de expirar. |
| `MORPHIX_REVIEW_BOT` | `pablostefan`. É a conta pessoal usada pelo token. Trocar o login afeta o reconhecimento dos comentários anteriores. |
| `MORPHIX_EVIDENCE_CONTAINER` | `morphix-review-evidence`. Habilita a retenção e o timer. |
| `MORPHIX_EVIDENCE_IDLE_DAYS` | `30`. |
| `MORPHIX_CLEANUP_SECRET` | Segredo exclusivo da limpeza, igual ao secret de Actions do consumidor. |

Para revogar convites específicos, a variável opcional `REVOKED_INVITES` aceita IDs separados por espaço ou vírgula. Está ausente. Gere cada segredo independente com 32 bytes aleatórios, por exemplo com `openssl rand -hex 32`. Restrinja o acesso às configurações. Ao rotacionar chaves do Storage, atualize as duas conexões afetadas e valide o runtime e a publicação antes de revogar a chave anterior.

### Conta de armazenamento

| Área no Portal | Estado observado |
| --- | --- |
| Rede e segurança | HTTPS obrigatório, firewall com ação padrão Allow. Acesso anônimo a blobs desabilitado. A CLI não retornou valores explícitos para `publicNetworkAccess` e `allowSharedKeyAccess`. |
| TLS | Mínimo `TLS1_2` desde 15/12/2026. Os clientes da conta são o runtime do Functions, o Azure Pipelines (AzCopy e Azure CLI) e navegadores no site estático, todos com TLS 1.2. Após a troca, uma conexão TLS 1.1 recebe 400 e o Studio e o site continuam respondendo. |
| Proteção de dados | Exclusão reversível de blobs desligada. Versionamento e exclusão reversível de contêineres sem habilitação explícita no inventário. Política de ciclo de vida com uma única regra, `expire-review-evidence`, restrita ao prefixo das evidências. |
| Contêineres internos | `azure-webjobs-hosts` e `azure-webjobs-secrets` pertencem ao runtime. `app-package-morphixreviewpablostefan-4870639` contém pacotes de implantação. Não aplicar limpeza de imagens nesses locais. |
| Site estático | [Endpoint público](https://stmorphixpablo01.z13.web.core.windows.net/) habilitado, com `index.html` para entrada e erro 404. O endpoint de site estático permite leitura pública dos arquivos de `$web` mesmo com acesso anônimo de blobs desativado. |

Na consulta, `$web` tinha 370 arquivos (95.893.254 bytes), incluindo 234 PNGs, `main/`, `codex-test-latest-morphix/`, `assets/` e o índice. Isso muda com as publicações. Nunca grave convites, segredos ou evidências privadas em `$web`. Verifique quem publica e consome essas prévias antes de remover uma branch ou desligar o site.

## Retenção opcional de imagens de revisão

**Ativa neste ambiente desde 15/12/2026.** Em outra instalação, sem contêiner configurado, o serviço continua registrando pedidos sem arquivar PNGs. O Studio pode perder a imagem original quando a prévia é substituída. A ativação não recupera imagens antigas.

| Evento | Comportamento com a opção ativa |
| --- | --- |
| Pedido com captura válida | Copia apenas o PNG indicado da prévia verificada, até 3 MB. Conteúdo idêntico ocupa um blob por ciclo da PR, em `evidence/<owner>/<repo>/<pr>/<ciclo>/<sha256>.png`. Falha na cópia não impede o comentário. |
| Novo commit, correção ou resolução | Preserva a captura para validar a solicitação durante a revisão. |
| Fechamento ou merge | O workflow solicita a exclusão. O serviço consulta o estado no GitHub antes de apagar. O acesso por convite termina mesmo se o workflow falhar. |
| Reabertura | Novo ciclo e novo convite. Uma limpeza atrasada remove o ciclo antigo e preserva o novo. |
| PR aberta sem atividade | O timer diário das 03h15 UTC (00h15 em Brasília) exclui cada imagem quando tanto a última atividade da PR no GitHub quanto a criação da imagem têm pelo menos 30 dias por padrão. Também retenta a limpeza das PRs encerradas. |
| Falha ao consultar o GitHub | A limpeza da aplicação preserva as imagens dessa PR para nova tentativa. A regra nativa opcional funciona de maneira independente. |

A remoção não apaga comentários, coordenadas, hashes nem histórico no GitHub. As prévias do Pages e do site estático têm ciclos de publicação próprios. A expiração de um convite individual não exclui a imagem compartilhada com outros revisores.

### Como ativar

1. Publique a versão com suporte a Blob seguindo o [guia da Function App](../tools/review-worker/README.md#azure-functions). Crie na conta do runtime um contêiner exclusivo `morphix-review-evidence`, com acesso privado. O serviço não cria o contêiner.
2. Adicione as variáveis abaixo. Salvar configurações pode reiniciar a aplicação. Verifique se aparecem as funções `review` e `cleanupReviewEvidence`.

| Variável opcional | Configuração |
| --- | --- |
| `MORPHIX_EVIDENCE_CONTAINER` | `morphix-review-evidence`. Habilita armazenamento e timer. Ausente por padrão. |
| `MORPHIX_EVIDENCE_IDLE_DAYS` | Inteiro entre 1 e 365. Padrão de 30 dias. Valor inválido desativa só o armazenamento e o timer, registra `review_evidence_disabled` e mantém o Studio e os comentários funcionando. |
| `MORPHIX_CLEANUP_SECRET` | Segredo exclusivo de pelo menos 32 caracteres para o POST de limpeza. Configure o mesmo valor em Actions Secrets no consumidor. |

3. Instale o [workflow de limpeza](../templates/github-review-cleanup.yml) na branch padrão do consumidor em `.github/workflows/`. Em Actions Variables, configure `MORPHIX_REVIEW_ORIGIN` igual a `REVIEW_ORIGIN`. O workflow usa o evento `pull_request` de fechamento e não faz checkout nem executa código da PR. Ele não usa `pull_request_target`, que o GitHub bloqueia por padrão em repositórios públicos (`startup_failure`). PRs vindas de forks não recebem secrets: o job é ignorado e o timer diário limpa as evidências delas. Há também [execução manual](../tools/review-invite/README.md) para repetir uma tentativa.
4. Opcionalmente, em **Storage → Gerenciamento do ciclo de vida**, adicione a regra abaixo ao conjunto existente. Ajuste o prefixo e o prazo se mudar o repositório ou a retenção. Preserve outras regras da conta.

```json
{
  "rules": [{
    "name": "expire-review-evidence",
    "enabled": true,
    "type": "Lifecycle",
    "definition": {
      "filters": {
        "blobTypes": ["blockBlob"],
        "prefixMatch": ["morphix-review-evidence/evidence/pablostefan/morphix-ds-playground/"]
      },
      "actions": {
        "baseBlob": { "delete": { "daysAfterModificationGreaterThan": 37 } }
      }
    }
  }]
}
```

A regra usa a última modificação do blob, com sete dias de margem sobre os 30 dias de inatividade. O timer renova os metadados das capturas antigas de PRs ativas. **Se o timer parar ou o GitHub ficar indisponível por tempo suficiente, a regra pode apagar imagens de PRs abertas.** A execução do ciclo de vida é assíncrona. Versionamento ou exclusão reversível podem manter cópias faturáveis por mais tempo.

### Verificação e desativação

Em uma PR descartável, solicite um ajuste com imagem e confirme `evidence: stored`. Confira o blob privado, publique outra versão e abra o pedido original. Feche a PR, confirme o sucesso do workflow, a ausência do blob e a rejeição do convite antigo. Repita a limpeza manualmente. Uma segunda chamada bem-sucedida deve retornar `{"deleted":0}`. Em caso de falha, confira as credenciais, o repositório, o acesso ao GitHub e o timer. Uma falha de captura pode aparecer como `review_evidence_failed`.

Para desativar, verifique os pedidos abertos e limpe as PRs encerradas antes de remover o workflow e as três variáveis opcionais. Remover o nome do contêiner interrompe também o timer. Os blobs existentes permanecem até exclusão explícita ou expiração pela política nativa. Não exclua a conta compartilhada. Se precisar reverter o código, publique o pacote anterior e confira o acesso ao Studio e à API.

### Custos e conferência

Em **Cost Management → Análise de custos**, filtre pelo grupo e agrupe por recurso. Acompanhe execuções e memória da Function App, capacidade de blobs, operações de leitura, listagem, escrita, renovação e saída de dados. O timer e o site público também podem gerar consumo. Um orçamento com alerta ajuda a acompanhar gastos e não limita automaticamente a cobrança.

Com Azure CLI autenticada na assinatura correta, confira sem imprimir valores secretos.

```sh
az resource list -g rg-morphix-test --query '[].{nome:name,tipo:type,regiao:location}' -o table
az functionapp config appsettings list -g rg-morphix-test -n morphix-review-pablostefan --query '[].name' -o tsv
az functionapp function list -g rg-morphix-test -n morphix-review-pablostefan --query '[].name' -o tsv
az storage container list --account-name stmorphixpablo01 --auth-mode login --query '[].name' -o tsv
az storage account management-policy show -g rg-morphix-test --account-name stmorphixpablo01 --query 'policy.rules[].name'
```

A listagem de contêineres com a identidade do usuário exige permissão de leitura de dados. `ManagementPolicyNotFound` indica ausência de política.
