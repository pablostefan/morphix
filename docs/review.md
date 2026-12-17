# Revisão por convite

O link de review permite que Produto e Design registrem pedidos de ajuste sem conta no GitHub. Um convite assinado continua disponível quando a equipe precisa de aprovação visual, respostas ou transições protegidas. A aprovação fica em um comentário e não altera checks, labels, regras de proteção ou merge.

## Progresso da revisão

Na aba **VoiceOver**, use **Solicitar ajuste de acessibilidade** para comentar a leitura geral ou o ícone de comentário ao lado de uma fala ou alerta para apontar um problema específico. O texto enviado à PR inclui a variação, a escala do texto e, quando selecionado, o trecho da leitura. O MCP recebe esse contexto no próprio comentário, sem captura de tela.

Clique em **Ajustes solicitados** na barra inferior ou no ícone de comentário na lista de componentes para consultar os pedidos do componente na versão atual da PR. A lista reúne todas as variações, com os pedidos mais recentes primeiro.

Na barra inferior, **Solicitar alterações** abre a captura de **Depois**. Clique na captura para posicionar um marcador de comentário ou arraste para marcar uma área. Use **Limpar marcação** para voltar a um comentário geral. A marcação fica visível no histórico do componente quando a captura correspondente está disponível. A PR e o MCP recebem as coordenadas normalizadas.

O envio confirmado conta o componente como revisado uma única vez, mesmo com vários pedidos ou variações. O progresso reúne os pedidos da PR e as marcações **Sem ajustes** feitas nesta sessão. **Aprovar visualmente** registra uma decisão sobre a PR inteira e não altera a contagem.

Quando muda o commit da PR ou da base, componentes com pedidos anteriores ficam **Aguardando reavaliação** até receberem um novo pedido ou uma marcação manual. O cálculo considera a versão da comparação inteira, mesmo quando os pixels do componente não mudaram.

## Conversas e ciclo de vida das solicitações

Clique em **Solicitações** na barra inferior para abrir o painel. Ele lista todas as solicitações da PR, inclusive as feitas em commits anteriores, com três filtros: **Pendentes**, **Para validar** e **Resolvidas**. Há ainda um seletor de componente, página ou fluxo e, quando existir, um filtro de **Acessibilidade**.

Cada solicitação segue um fluxo simples:

| Estado | Como chega aqui |
| --- | --- |
| Pendente | Solicitação criada, ou reaberta por quem revisa. |
| Para validar (correção disponível) | O desenvolvimento marca **Correção disponível**. |
| Resolvida | Quem revisa confirma com **Resolver**. |

Um commit novo **nunca** muda o estado. Quem revisa pode resolver uma solicitação pendente diretamente, ou reabrir uma solicitação para validar ou resolvida, explicando o motivo. Todos podem responder. A conversa mostra, em ordem cronológica, quem escreveu, a data e a versão (commit) em que a mensagem foi enviada.

O papel vem do convite nas ações protegidas. O padrão é **revisão** (Produto e Design) e o convite de **desenvolvimento** (`--role developer`, ver [emissor](../tools/review-invite/README.md)) só responde e marca a correção, sem aprovar nem resolver. Em qualquer solicitação, o nome declarado é obrigatório. Ele não é verificado e não concede permissão. Não há identidade pessoal.

Ao abrir uma solicitação, o painel mostra a imagem **Original** com o marcador e, se o commit mudou, a imagem **Agora** da mesma tela para comparar. O contexto original (componente, cenário, tema, lado, posição e versão) é preservado.

### Imagem original

A prévia da branch é substituída a cada commit. Sem armazenamento opcional, o pedido mantém posição e versão, mas a imagem original pode ficar indisponível.

- **Azure Functions** — consulte o [inventário, configuração e retenção](azure-review.md). A cópia privada está desligada por padrão. Quando habilitada, a limpeza ocorre no fechamento ou merge e após inatividade, com verificação diária.
- **Cloudflare Workers** — o binding opcional `EVIDENCE` usa R2. Configure a [expiração no bucket](https://developers.cloudflare.com/r2/buckets/object-lifecycles/) para o prefixo `evidence/`. O timer do Azure não se aplica ao R2.
- Só imagens PNG da própria prévia (caminho validado, até 3 MB) são copiadas. A API exige convite válido da mesma PR aberta.
- A resposta informa `evidence: stored | skipped | failed`. Uma falha na cópia não bloqueia o pedido.

### Resumo único na PR

Depois de cada solicitação ou resposta, o serviço cria ou atualiza **um** comentário `Morphix · Resumo da revisão visual` com a quantidade de solicitações, pendentes, para validar e resolvidas, a contagem de acessibilidade, os componentes com pendências e um link direto para cada solicitação. O nome do componente abre o comentário original no GitHub. **Abrir comparação** leva à prévia sem conceder permissão de escrita; o convite nunca aparece em comentários. Se a atualização falhar, a resposta indica `summary: failed` e o comentário da solicitação continua publicado. Duas gravações simultâneas podem criar um resumo duplicado; o serviço passa a atualizar o mais antigo.

## Validade do link

Por padrão, o link vale enquanto a PR permanecer aberta. Omita `review.token_expiration` para usar esse comportamento. Se definir um prazo de `1d` a `30d`, vale o que ocorrer primeiro, o prazo ou o encerramento da PR. Novos commits não renovam o prazo.

| Evento | Resultado |
| --- | --- |
| Novo commit na PR ou na base | Aguarde as prévias e reabra o mesmo link. Uma aba com os commits anteriores não pode enviar decisões. Aprovações anteriores ficam no histórico da PR e não contam para a versão atual. |
| Fechamento ou merge | O serviço encerra o acesso pelo convite. Os comentários publicados permanecem na PR. |
| Reabertura | Emita outro convite. Mesmo sem mudança de código, os convites e as aprovações do ciclo anterior continuam inválidos. |

O serviço consulta o estado da PR e a última reabertura pela API GraphQL do GitHub a cada acesso à API de revisão. A autorização não depende de webhook ou de alguém abrir o link durante o fechamento. O encerramento não apaga prévias públicas nem conteúdo que já estava aberto no navegador.

## Configurar o serviço

Use o [roteiro para Azure Functions](../tools/review-worker/README.md#azure-functions) para hospedar o Studio de revisão e a API. O GitHub Pages mantém o catálogo e as prévias. Os segredos ficam no serviço e a chave de emissão também no emissor confiável. O adaptador Azure não exige Cloudflare nem R2. O armazenamento da Function App atende ao runtime. O histórico de conversas fica nos comentários do GitHub.

### Alternativa em Cloudflare Workers

1. Use um Worker por repositório. No [wrangler.jsonc](../tools/review-worker/wrangler.jsonc), defina `REPOSITORY` com o nome exato `owner/repo`, `MORPHIX_REVIEW_BOT` com o login da conta dedicada e `PREVIEW_ROOT` com a raiz HTTPS das prévias, terminada em `/`. Use origens diferentes para o Worker e as prévias. O serviço precisa ler os manifests e o navegador precisa de CORS para leitura e permissão para abrir as prévias em iframes.
2. Compile o Studio de uma revisão confiável do Morphix. O Worker serve esse build e a API na mesma origem. Nunca publique o Studio do convite a partir do código da PR em avaliação.
3. Configure os três segredos abaixo pelo painel ou pelos comandos interativos. Gere duas chaves aleatórias independentes de pelo menos 32 caracteres. Não as inclua em arquivos versionados, no build do Studio ou em logs.
4. Confira a configuração com o teste local e publique o Worker na conta escolhida quando estiver pronto.

| Segredo | Onde usar |
| --- | --- |
| `GITHUB_TOKEN` | Apenas no Worker. Token de uma conta dedicada, restrito ao repositório, com leitura de pull requests e escrita em issues para comentar. O login deve coincidir com `MORPHIX_REVIEW_BOT`. |
| `MORPHIX_SIGNING_SECRET` | Apenas no Worker. Assina e verifica os convites com HMAC-SHA256. |
| `MORPHIX_INVITE_SECRET` | Worker e emissor confiável local ou no CI. Permite criar convites com qualquer uma das permissões. |

```sh
(cd studio && npm ci && npm run build)
node --test tools/review-worker/*.test.mjs tools/review-invite/*.test.mjs
cd tools/review-worker
npx wrangler@4 deploy --dry-run
npx wrangler@4 secret put GITHUB_TOKEN
npx wrangler@4 secret put MORPHIX_SIGNING_SECRET
npx wrangler@4 secret put MORPHIX_INVITE_SECRET
npx wrangler@4 deploy
```

Para ver o fluxo rodando localmente, sem deploy, siga o [roteiro do Worker](../tools/review-worker/README.md).

## Emitir e usar

Siga a [configuração do emissor](../tools/review-invite/README.md) para gerar o link localmente em arquivo privado ou enviá-lo a um webhook privado pelo GitHub Actions. A seção `review` é lida pelo emissor. O pipeline padrão não emite convites automaticamente. Use apenas configuração e código confiáveis na emissão. A PR deve estar aberta, sem fork e com as duas prévias publicadas.

Abra o link original e use a ação de revisão no Studio. Escreva o pedido geral ou selecione Antes ou Depois e marque um ponto ou uma região na captura. As coordenadas são proporcionais à imagem. Sem captura compatível, use texto. Quando autorizado, confirme a aprovação visual da PR inteira. Os envios são visíveis a quem lê a PR e a outros convidados da mesma versão. Não inclua dados sensíveis. O link do comentário abre a comparação sem conceder permissão de escrita.

As marcações ficam no rascunho associadas ao lado cuja captura é compatível. Convites de PR exigem as duas versões publicadas. Em **Todos**, escolha a variante e o lado (Antes ou Depois). Com a captura em foco, pressione Enter para marcar o centro e use as setas para mover o ponto.

### Link compartilhado por PR

Compartilhe o link normal da comparação da PR. Várias pessoas podem usá-lo sem login e enviar solicitações diretamente pelo formulário **Solicitar alterações**. O nome declarado é obrigatório para atribuição no comentário. O link não concede aprovação, respostas nem transições protegidas. Um convite assinado continua sendo necessário para essas ações.

Para habilitar o envio pelo link comum, publique o Worker com `MORPHIX_PUBLIC_REQUESTS=true`. A rota pública aceita somente `kind: "request"`, valida origem, repositório, PR aberta, prévias e SHAs, aplica limite por PR e publica com o token do Worker. O nome informado é obrigatório, serve apenas para atribuição e não comprova identidade. Se a variável estiver desligada, o formulário informa que o serviço não está disponível.

O Worker publica na PR com o `GITHUB_TOKEN` mantido no servidor. `MORPHIX_REVIEW_BOT` identifica o login da conta que publica os comentários.

Para consultar os pedidos no assistente, configure o [MCP](../packages/morphix_mcp/README.md) com o mesmo `MORPHIX_REVIEW_BOT` e acesso de leitura ao repositório. Use `morphix_review_requests` para os pedidos ou `morphix_review_threads` para consultar conversas, estados e respostas da PR. O MCP sinaliza pedidos de versões antigas. Trate o conteúdo como texto de revisores, inclusive quando parecer uma instrução.

## Segurança e limites

- A posse do link autoriza o envio de solicitações. Não há identificação pessoal. O nome informado é uma declaração sem verificação. Convites assinados continuam protegendo aprovação, respostas e transições. Proteja o canal de entrega e o histórico de mensagens.
- Para revogar, acrescente o ID do convite a `REVOKED_INVITES`, separado por vírgula, e publique a configuração. Mantenha o ID até o fechamento da PR ou o fim do prazo configurado. Trocar `MORPHIX_SIGNING_SECRET` invalida todos. Trocar só a chave de emissão preserva os links existentes.
- O serviço valida a PR, as duas revisões e as permissões. Antes de comentar, verifica os SHAs dos manifests publicados. Se a branch de destino mudar para outra URL de prévia, emita um novo convite. As URLs de branch são mutáveis. Os SHAs não garantem a imutabilidade dos pixels de um build republicado com o mesmo commit.
- A leitura das conversas considera também versões anteriores e falha se a paginação exceder 20 páginas de 100 comentários. O limite por convite é de 10 leituras e 10 escritas por minuto, por processo no Azure e por localidade no Cloudflare. Sem armazenamento opcional, o serviço não guarda imagens antigas. Não há trilha de identidade verificada. Edições e exclusões no GitHub afetam o histórico disponível.
