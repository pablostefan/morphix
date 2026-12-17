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
    "MORPHIX_INVITE_SECRET": "<segredo de emissão>",
    "MORPHIX_PUBLIC_REQUESTS": "true"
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

### Solicitações públicas pelo link de review

Com `MORPHIX_PUBLIC_REQUESTS=true`, qualquer pessoa com o link normal da PR pode enviar uma solicitação pelo próprio formulário **Solicitar alterações**. Não é necessário emitir ou compartilhar outro convite. O nome informado é obrigatório e aparece no comentário da PR como nome declarado; ele não é uma identidade verificada. O formulário envia `POST /api/review/requests` na mesma origem com JSON contendo `repo`, `pr` e o payload de solicitação (`kind: "request"`, `name`, `text`, `component`, `story`, `side`, SHAs e contexto visual). A rota só aceita solicitações; aprovação, respostas e transições de estado continuam protegidas por convite assinado. Ela exige `Origin` igual à origem do Studio, limita requisições por repositório/PR, e confere se a PR está aberta, se as prévias existem e se os SHAs correspondem antes de publicar o comentário.

O recurso fica desligado quando a variável não é exatamente `true`. Ele usa o mesmo token GitHub do Worker para escrever comentários na PR. O nome é útil para atribuição, mas não serve para autenticação ou autorização.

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

## Solicitações do Playground para Teams

`playground/` é uma Function App **separada** da revisão por convite. Seu único endpoint é `POST /api/playground/requests`; não altera a autorização nem os endpoints de PR. Publique essa aplicação separadamente e configure um proxy same-origin que encaminhe somente esse caminho, preserve o host público e proteja o acesso direto à Function App. O Playground e o endpoint devem compartilhar a origem HTTPS.

Habilite Azure App Service Authentication (Easy Auth) nessa Function App, configure o provedor de identidade e exija autenticação para todas as requisições, rejeitando acesso anônimo com HTTP 401. Confirme que a plataforma remove cabeçalhos de identidade fornecidos pelo cliente e injeta `X-MS-CLIENT-PRINCIPAL-ID` somente após autenticar. Não encaminhe esse cabeçalho do cliente pelo proxy. Restrinja também o acesso direto ao backend para impedir bypass do proxy; o controle de origem sozinho não autentica usuários. `WEBSITE_AUTH_ENABLED` deve ser `True` e ser controlado pela plataforma, nunca usado como substituto dessas configurações. Não habilite CORS. O host/proxy deve limitar corpos a 16 KiB antes de encaminhá-los.

Configure nas definições protegidas da aplicação ou Key Vault:

- `PLAYGROUND_ORIGIN`: origem pública exata, por exemplo `https://play.example`, sem barra final.
- `PLAYGROUND_BASE_URL`: URL pública exata da página do Playground, por exemplo `https://play.example/playground.html`, sem query ou fragmento.
- `TEAMS_WORKFLOW_WEBHOOK`: URL HTTPS secreta do gatilho de webhook de um Teams Workflow configurado para publicar o Adaptive Card no destino desejado. Não registre nem exponha a URL.

Instale as dependências em `playground/` com `npm ci`, rode `npm test` e publique o conteúdo dessa pasta como Function App Node.js 22. O proxy deve preservar o host público para validação. A configuração de autenticação, proxy e Workflow precisa ser validada no ambiente real antes do uso.

O corpo JSON aceita exatamente `{ "problem": "...", "expected": "...", "link": "..." }`: cada resposta tem 1–1000 caracteres e não pode ser só espaço; o link absoluto tem até 2000 caracteres, deve usar a página configurada e conter o contexto e uma marca válida no fragmento. O card inclui o contexto e a ação para abrir a marcação. O retorno `{ "accepted": true }` indica somente que o Workflow aceitou a requisição HTTP, não que o Teams publicou a mensagem. Erros de configuração retornam 503, ausência de identidade 401, origem inválida 403, validação 400, limite 429 e falha do Workflow 502. Há limite de dez requisições por minuto por identidade **por processo**; reinícios e múltiplas instâncias têm cotas independentes. O envio ao Workflow tem timeout de cinco segundos e não segue redirecionamentos.
