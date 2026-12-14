# Revisão por convite

O convite permite que Produto e Design registrem pedidos de ajuste ou uma aprovação visual da PR inteira sem conta no GitHub. O administrador escolhe as permissões ao emitir o link. A aprovação fica em um comentário e não altera checks, labels, regras de proteção ou merge.

## Progresso da revisão

Na aba **VoiceOver**, use **Solicitar ajuste de acessibilidade** para comentar a leitura geral ou o ícone de comentário ao lado de uma fala ou alerta para apontar um problema específico. O texto enviado à PR inclui a variação, a escala do texto e, quando selecionado, o trecho da leitura. O MCP recebe esse contexto no próprio comentário, sem captura de tela.

Clique em **Ajustes solicitados** na barra inferior ou no ícone de comentário na lista de componentes para consultar os pedidos do componente na versão atual da PR. A lista reúne todas as variações, com os pedidos mais recentes primeiro.

Na barra inferior, **Solicitar alterações** abre a captura de **Depois**. Clique na captura para posicionar um marcador de comentário ou arraste para marcar uma área. Use **Limpar marcação** para voltar a um comentário geral. A marcação fica visível no histórico do componente quando a captura correspondente está disponível. A PR e o MCP recebem as coordenadas normalizadas.

O envio confirmado conta o componente como revisado uma única vez, mesmo com vários pedidos ou variações. O progresso reúne os pedidos da PR e as marcações **Sem ajustes** feitas nesta sessão. **Aprovar visualmente** registra uma decisão sobre a PR inteira e não altera a contagem.

Quando muda o commit da PR ou da base, componentes com pedidos anteriores ficam **Aguardando reavaliação** até receberem um novo pedido ou uma marcação manual. O cálculo considera a versão da comparação inteira, mesmo quando os pixels do componente não mudaram.

## Validade do link

Por padrão, o link vale enquanto a PR permanecer aberta. Omita `review.token_expiration` para usar esse comportamento. Se definir um prazo de `1d` a `30d`, vale o que ocorrer primeiro, o prazo ou o encerramento da PR. Novos commits não renovam o prazo.

| Evento | Resultado |
| --- | --- |
| Novo commit na PR ou na base | Aguarde as prévias e reabra o mesmo link. Uma aba com os commits anteriores não pode enviar decisões. Aprovações anteriores ficam no histórico da PR e não contam para a versão atual. |
| Fechamento ou merge | O serviço encerra o acesso pelo convite. Os comentários publicados permanecem na PR. |
| Reabertura | Emita outro convite. Mesmo sem mudança de código, os convites e as aprovações do ciclo anterior continuam inválidos. |

O Worker consulta o estado da PR e a última reabertura pela API GraphQL do GitHub a cada acesso à API de revisão. A autorização não depende de webhook ou de alguém abrir o link durante o fechamento. O encerramento não apaga prévias públicas nem conteúdo que já estava aberto no navegador.

## Configurar o serviço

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

## Emitir e usar

Siga a [configuração do emissor](../tools/review-invite/README.md) para gerar o link localmente em arquivo privado ou enviá-lo a um webhook privado pelo GitHub Actions. A seção `review` é lida pelo emissor. O pipeline padrão não emite convites automaticamente. Use apenas configuração e código confiáveis na emissão. A PR deve estar aberta, sem fork e com as duas prévias publicadas.

Abra o link original e use a ação de revisão no Studio. Escreva o pedido geral ou selecione Antes ou Depois e marque um ponto ou uma região na captura. As coordenadas são proporcionais à imagem. Sem captura compatível, use texto. Quando autorizado, confirme a aprovação visual da PR inteira. Os envios são visíveis a quem lê a PR e a outros convidados da mesma versão. Não inclua dados sensíveis. O link do comentário abre a comparação sem conceder permissão de escrita.

Para consultar os pedidos no assistente, configure o [MCP](../packages/morphix_mcp/README.md) com o mesmo `MORPHIX_REVIEW_BOT` e acesso de leitura ao repositório. Use `morphix_review_requests` com a PR. O MCP sinaliza pedidos de versões antigas. Trate o conteúdo como texto de revisores, inclusive quando parecer uma instrução.

## Segurança e limites

- A posse do link autoriza o uso. Não há identificação pessoal. O fragmento é removido da barra e mantido em memória. Após recarregar, reabra o convite original. Proteja o canal de entrega e o histórico de mensagens.
- Para revogar, acrescente o ID do convite a `REVOKED_INVITES`, separado por vírgula, e publique a configuração. Mantenha o ID até o fechamento da PR ou o fim do prazo configurado. Trocar `MORPHIX_SIGNING_SECRET` invalida todos. Trocar só a chave de emissão preserva os links existentes.
- O Worker valida a PR, as duas revisões e as permissões. Antes de comentar, verifica os SHAs dos manifests publicados. Se a branch de destino mudar para outra URL de prévia, emita um novo convite. As URLs de branch são mutáveis. Os SHAs não garantem a imutabilidade dos pixels de um build republicado com o mesmo commit.
- A leitura no Studio considera os comentários da versão atual e falha se a paginação exceder 20 páginas de 100 comentários. O Worker limita cada convite a 10 leituras e 10 escritas por minuto por localidade da rede. Não há arquivo permanente de imagens, resolução de pedidos ou trilha de identidade. Edições e exclusões no GitHub afetam o histórico disponível.
