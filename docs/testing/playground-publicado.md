# Validação do playground publicado

## Catálogo e limites visuais

A [execução da main](https://github.com/pablostefan/morphix-ds-playground/actions/runs/49690821687) após a [PR #27](https://github.com/pablostefan/morphix-ds-playground/pull/27) publicou o commit `aad65d2`. O manifesto e o relatório de limites visuais servidos pelo Pages eram idênticos aos arquivos de [gh-pages em 41beb2f](https://github.com/pablostefan/morphix-ds-playground/tree/41beb2f/main). Para repetir a conferência em outra versão, compare `build.sha` do manifesto com `sha` do relatório e confirme `done=true` e `truncated=false`.

O relatório cobriu 42 variações e 358 casos. O aviso teve 34 casos e a página de rastreamento teve 10, sem casos inválidos ou achados em ambos. O botão também ficou sem achados. A inspeção dos dados publicados não comprova interação no navegador.

O total caiu de 13 achados em `3b57fb6` para 4 em `aad65d2`. Os quatro também constavam na versão anterior. Com largura de 320 px e escala de texto 2, o banner em claro e escuro excedeu 169 px à direita, o cartão excedeu 84 px abaixo e o histórico de pedidos excedeu 53 px à direita. São quatro achados agrupados, um deles no cartão com dois casos.

## Comparação de versões

Os dois relatórios publicados de v1.1.0 tinham histórico disponível e comparação de limites visuais disponível. Cada intervalo continha uma única PR.

| Intervalo | Alteração | Resultado publicado |
| --- | --- | --- |
| [RC1 → RC2](https://pablostefan.github.io/morphix-ds-playground/_morphix/impact/cuts/diffs/v1-1-0-rc-1__v1-1-0-rc-2.json) | #25, nome acessível do avatar | 1 componente modificado, nenhum token alterado |
| [RC2 → RC3](https://pablostefan.github.io/morphix-ds-playground/_morphix/impact/cuts/diffs/v1-1-0-rc-2__v1-1-0-rc-3.json) | #26, raio médio de 10 para 12 | 5 componentes modificados, 1 token alterado, impacto global |

## Inspeção do Studio publicado

Na mesma versão, o teste independente confirmou que Message e Inverted alteram o aviso e que Show Delivery Note oculta a nota de entrega. View journey abriu Journey. No celular, o percurso Catálogo → Revisar → Impacto → Catálogo preservou Ds Button. A seleção de RC2 e RC3 exibiu as bases e as PRs da tabela.

Em 390 × 850, o status da prévia se sobrepôs ao botão de comparação em Ds Button e Parcel Tracking Page. O defeito foi encaminhado para correção. A rodada inicial não confirmou a troca de marcas nem os controles internos de composição. O tema e o título de Journey ainda exigem conferência.
