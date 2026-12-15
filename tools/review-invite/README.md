# Convites privados para revisão

Esta ferramenta Node.js solicita ao serviço do Morphix um link privado para revisão. Usa apenas módulos nativos do Node.js 20 ou superior.

Adicione esta configuração ao `morphix.yaml`:

```yaml
review:
  enabled: true
  provider: github
  endpoint: https://morphix-review.azurewebsites.net
  allow_comments: true
  allow_approval: false
```

O endpoint deve ser a origem HTTPS do serviço, sem caminho, query ou fragmento. `token_expiration` é opcional: se omitido, o link vale enquanto a PR permanecer aberta. Fechar ou integrar encerra o convite, mesmo que a PR seja reaberta. Se definido, `token_expiration` aceita de `1d` a `30d`. Nesse modo padrão, o serviço pode responder com `expiresAt: null`. Não coloque credenciais no arquivo de configuração. O secret `MORPHIX_INVITE_SECRET` autentica o `POST <endpoint>/api/invites`. O serviço valida a credencial, resolve os SHAs Base e Head e os slugs da PR, e responde `201` com `{ "url", "id", "expiresAt" }`. É preciso permitir comentários, aprovação ou ambos.

## Limpeza de evidências

Copie [`../../templates/github-review-cleanup.yml`](../../templates/github-review-cleanup.yml) para `.github/workflows/`. Configure a variável `MORPHIX_REVIEW_ORIGIN` com a origem HTTPS do serviço e o secret `MORPHIX_CLEANUP_SECRET`. **Morphix Review Cleanup** solicita a limpeza ao fechar ou integrar uma PR da própria branch do repositório. PRs de forks não recebem secrets no evento `pull_request`: o job é ignorado e o timer diário do serviço limpa as evidências delas. Também pode ser executado manualmente, informando o número da PR; o disparo manual só roda na branch padrão. O workflow não faz checkout nem executa código da PR. O endpoint confirma o estado atual no GitHub e remove somente evidências expiradas, de PRs fechadas ou de ciclos anteriores.

Para solicitar a limpeza manualmente com `curl`, use uma sessão autenticada do GitHub CLI no repositório e mantenha o secret em uma variável de ambiente, sem colocá-lo no comando ou no histórico do shell:

```bash
read -r -p 'Número da PR: ' pr
[[ "$pr" =~ ^[1-9][0-9]*$ ]] || { echo 'Número inválido' >&2; exit 2; }
repo="$(gh repo view --json nameWithOwner --jq .nameWithOwner)"
payload="$(jq -n --arg repo "$repo" --argjson pr "$pr" '{repo: $repo, pr: $pr}')"
curl --fail --silent --show-error --output /dev/null \
  --request POST \
  --header "Authorization: Bearer $MORPHIX_CLEANUP_SECRET" \
  --header 'Content-Type: application/json' \
  --data "$payload" \
  "$MORPHIX_REVIEW_ORIGIN/api/evidence/cleanup"
```

## GitHub Actions

Copie [`../../templates/github-review-invite.yml`](../../templates/github-review-invite.yml) para `.github/workflows/`. Configure os secrets `MORPHIX_INVITE_SECRET` e `MORPHIX_INVITE_DELIVERY_WEBHOOK`. O segundo deve apontar por HTTPS para um receptor privado que só permita acesso às pessoas autorizadas; ele recebe um `POST` JSON com `pr`, `repo`, `url`, `id` e `expiresAt`.

Execute **Morphix Review Invite** na branch padrão do repositório e informe o número da PR. O workflow é manual, faz checkout da configuração confiável da branch padrão e baixa o script do repositório `pablostefan/morphix` em `main`. Não faz checkout nem executa código da PR. O link é entregue somente ao webhook privado; não aparece em logs, artefatos ou comentários de PR. Redirecionamentos HTTP são rejeitados tanto na chamada ao serviço quanto na entrega.

## Uso local

```sh
MORPHIX_INVITE_SECRET=... GITHUB_REPOSITORY=owner/repo \
  node tools/review-invite/create-invite.mjs --pr 123 --output ./invite.txt
```

Com `--output`, o arquivo é criado exclusivamente com permissão `0600`; um arquivo existente não é sobrescrito. O URL não é impresso. Guarde o arquivo em local privado e apague-o quando não precisar mais. Sem `--output`, configure `MORPHIX_INVITE_DELIVERY_WEBHOOK`; o link será enviado ao webhook e nunca exibido no terminal.

Para um repositório externo, o template já faz checkout separado do Morphix. Se preferir manter um script local, copie `tools/review-invite/` do repositório Morphix confiável para o repositório, revise as alterações e ajuste o caminho do comando no workflow. Não baixe ou execute o script a partir do Head da PR.

## Papéis

Por padrão o convite é de **revisão** (Produto e Design): pode solicitar ajustes, responder, resolver e reabrir. Use `--role developer` (ou a entrada `role` do workflow) para gerar um link de **desenvolvimento**, que responde e marca "correção disponível", mas não aprova nem resolve. O papel vale apenas dentro do link e não comprova identidade.

Rode os testes focados com `node --test tools/review-invite/create-invite.test.mjs`.
