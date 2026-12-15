# Worker de revisão por convite

Servidor único (Cloudflare Workers) que serve o Studio e a API `/api/review`. Configuração e segurança: [docs/review.md](../../docs/review.md).

## Ver rodando na sua máquina (sem deploy)

O mesmo código roda localmente com `wrangler dev` (testado). Exemplo com o DS de teste, sem alterar o playground. Requisitos: Node 20+, uma PR **aberta** do playground com as duas prévias publicadas (por exemplo a PR #1) e um token de bot.

1. **Token do bot (GitHub).** Em Settings > Developer settings > Fine-grained tokens, crie um token restrito ao repositório `morphix-ds-playground` com **Pull requests: Read** e **Issues: Read and write**. Prefira uma conta separada; se usar a sua, o login dela é o `MORPHIX_REVIEW_BOT`. O token fica só neste computador.
2. **Compile o Studio** desta branch e crie os segredos locais:

   ```sh
   (cd studio && npm ci && npm run build)
   cd tools/review-worker
   cat > .dev.vars <<EOT
   GITHUB_TOKEN=cole-o-token-aqui
   MORPHIX_SIGNING_SECRET=$(openssl rand -hex 20)
   MORPHIX_INVITE_SECRET=$(openssl rand -hex 20)
   EOT
   ```

   `.dev.vars` já está no `.gitignore`.
3. **Suba o Worker** (troque o login do bot e confira a URL das prévias do playground, que termina em `/`):

   ```sh
   npx wrangler@4 dev --port 8787 \
     --var REPOSITORY:pablostefan/morphix-ds-playground \
     --var PREVIEW_ROOT:https://pablostefan.github.io/morphix-ds-playground/ \
     --var MORPHIX_REVIEW_BOT:LOGIN-DO-BOT
   ```
4. **Gere os convites** (outro terminal, na mesma pasta). Cada comando imprime um `url`; abra no navegador:

   ```sh
   S=$(grep MORPHIX_INVITE_SECRET .dev.vars | cut -d= -f2)
   inv() { curl -s -X POST localhost:8787/api/invites -H "Authorization: Bearer $S" \
     -H 'content-type: application/json' -d "$1"; }
   # Produto/Design: solicita, responde, resolve e reabre
   inv '{"repo":"pablostefan/morphix-ds-playground","pr":1,"allowComments":true,"allowApproval":true}'
   # Desenvolvimento: responde e marca "correção disponível"
   inv '{"repo":"pablostefan/morphix-ds-playground","pr":1,"allowComments":true,"allowApproval":false,"role":"developer"}'
   ```
5. **Roteiro de teste.** Com o link de revisão: escolha um componente, **Solicitar alterações**, marque um ponto e envie. Abra **Solicitações**. Com o link de desenvolvimento: abra a solicitação, responda e use **Correção disponível**. Volte ao link de revisão: a solicitação está em **Para validar**; use **Resolver** ou **Reabrir**. Na PR do playground, confira os comentários do bot e o **Resumo da revisão visual**, atualizado no mesmo comentário. Com `evidence` desligado (sem R2) a imagem original de commits antigos não é guardada.

Os comentários são reais, na PR escolhida. Para limpar, apague os comentários do bot na PR. Pelo MCP, aponte `MORPHIX_REVIEW_BOT` para o mesmo login e use `morphix_review_threads`.

Alternativa: `npx wrangler@4 deploy` publica na sua conta Cloudflare (segredos com `wrangler secret put`), como descrito em [docs/review.md](../../docs/review.md).
