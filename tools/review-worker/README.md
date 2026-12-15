# Serviço de revisão por convite

O Azure Functions serve o Studio de revisão e a API na mesma origem. As prévias e o catálogo continuam no GitHub Pages, em outra origem. O serviço usa o GitHub para o histórico. O adaptador Azure dispensa Cloudflare. A retenção temporária em Blob Storage é opcional e vem desligada. Consulte o [inventário da Azure, variáveis e política de limpeza](../../docs/azure-review.md).

## Azure Functions

Use Node.js 22 e Azure Functions Core Tools 4. Execute na raiz do Morphix a partir de uma revisão confiável.

```sh
npm ci --prefix studio
cd tools/review-worker
npm ci
npm run build:studio
npm test
```

Crie `local.settings.json` nessa pasta, ignorado pelo Git e pela publicação. Substitua os valores de exemplo. Gere cada segredo separadamente com `openssl rand -hex 32`. O token de bot precisa de leitura de pull requests e escrita em issues somente no repositório escolhido.

```json
{
  "IsEncrypted": false,
  "Values": {
    "FUNCTIONS_WORKER_RUNTIME": "node",
    "AzureWebJobsStorage": "UseDevelopmentStorage=true",
    "REVIEW_ORIGIN": "http://localhost:7071",
    "REPOSITORY": "owner/repo",
    "PREVIEW_ROOT": "https://owner.github.io/repo/",
    "MORPHIX_REVIEW_BOT": "review-bot",
    "GITHUB_TOKEN": "<token do bot>",
    "MORPHIX_SIGNING_SECRET": "<segredo de assinatura>",
    "MORPHIX_INVITE_SECRET": "<segredo de emissão>"
  }
}
```

Inicie o Azurite para o armazenamento local do runtime e execute `npm start`. Acesse `http://localhost:7071/index.html`. Para emitir um convite local, ajuste o número da PR e execute em outro terminal na mesma pasta. O envio de uma solicitação com token real publica um comentário na PR.

```sh
node --input-type=module <<'JS'
import { readFileSync } from 'node:fs';
const { Values: env } = JSON.parse(readFileSync('local.settings.json', 'utf8'));
const response = await fetch(env.REVIEW_ORIGIN + '/api/invites', {
  method: 'POST',
  headers: {
    Authorization: 'Bearer ' + env.MORPHIX_INVITE_SECRET,
    'Content-Type': 'application/json',
  },
  body: JSON.stringify({ repo: env.REPOSITORY, pr: 1, allowComments: true, allowApproval: true }),
});
if (!response.ok) throw new Error('HTTP ' + response.status);
console.log((await response.json()).url);
JS
```

Mantenha o link em sigilo. Para testar o outro papel, inclua `role: 'developer'` e altere `allowApproval` para `false`. Siga o roteiro de teste do passo 5 abaixo.

### Publicação opcional

Use uma Function App Linux dedicada com runtime Node.js 22, Functions v4 e o armazenamento exigido pelo Azure. Configure os valores no ambiente da aplicação, mantendo a configuração de armazenamento do Azure. Em Flex Consumption selecione o runtime no plano. Use HTTPS obrigatório e defina `REVIEW_ORIGIN` com a origem pública exata, sem barra final. Não habilite CORS entre sites na API. Mantenha os segredos nas configurações protegidas ou no Key Vault.

Depois de compilar, execute `func azure functionapp publish NOME_DA_FUNCTION_APP --build remote` em `tools/review-worker`. O build remoto instala as dependências e o pacote inclui o Studio já compilado em `dist/`. Configure `review.endpoint` no projeto consumidor com a mesma origem HTTPS, sem `/index.html` nem `/api`. Confira o [emissor](../review-invite/README.md).

A função HTTP aceita requisições sem chave da plataforma para servir os arquivos públicos. A API exige a credencial de emissão ou um convite assinado, conforme o caminho. O limite de 10 leituras e 10 escritas por minuto e convite vale por processo. Reinícios e novas instâncias têm contadores próprios.

## Alternativa existente em Cloudflare Workers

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
