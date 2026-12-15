# Morphix MCP

Servidor MCP somente leitura para consultar previews Morphix e o catálogo local.
As ferramentas MCP não executam CI nem escrevem arquivos ou no GitHub. O
comando `report --out` continua disponível para gravar um relatório pela CLI.

## Usos de APIs depreciadas

A ferramenta `morphix_deprecated_usages` consulta `deprecatedUsages` em um
`graph.json` schema v1. Sem `pr`, o arquivo precisa ser definido pelo operador
ao iniciar o servidor:

```sh
dart run morphix_mcp --graph-file /caminho/do/projeto/morphix-graph/graph.json
```

Também é possível definir `MORPHIX_GRAPH_FILE`. A ferramenta não recebe caminho
de arquivo nos argumentos, portanto o modelo não escolhe arquivos locais. Sem
`pr` e sem essa configuração, a consulta retorna erro. Com `pr`, o grafo é lido
do preview publicado para o head daquela PR; isso não inicia CI nem consulta um
arquivo local.

Se não houver repositório GitHub configurado, `serve --graph-file ...` inicia
um servidor local sem ferramentas de PR ou chamadas ao GitHub. Se houver
repositório configurado, as demais ferramentas MCP continuam disponíveis.

Argumentos opcionais: `module` e `symbol` fazem filtros parciais sem distinção
entre maiúsculas e minúsculas; `page` começa em 1; `page_size` aceita de 1 a
100 e usa 50 por padrão. A resposta informa total do grafo, total após filtros,
contagens de pacotes analisados/ignorados, erros e estado da análise.

Quando a comparação da PR identifica uma chamada adicionada, o MCP mostra
**Novo na PR** junto à ocorrência (`introduced: true`). A ausência da marca
pode indicar uma comparação indisponível ou ambígua.

O campo `deprecatedUsages` é opcional em graph.json v1. Quando não existe, o
MCP informa que a origem é compatível, mas não publica esses dados; não trata a
ausência como zero usos. Resultados também indicam análise incompleta quando há
pacotes ignorados, erros ou metadados de completude ausentes.

## Pedidos de revisão

`morphix_review_threads` devolve os mesmos pedidos agrupados com respostas, status e filtros (somente leitura). `morphix_review_requests` lê comentários de revisão da PR pela API REST do
GitHub, com paginação. Configure `MORPHIX_REVIEW_BOT` com o login GitHub do
worker confiável. A ferramenta só aceita comentários desse login cujo body
termine com `<!-- morphix-review-v1:BASE64 -->` e cujo JSON corresponda ao
repositório e número da PR consultados. Aprovações e marcadores inválidos são
ignorados. Cada pedido inclui o ID do comentário, os SHAs de origem e `stale`
quando base ou head não correspondem mais à PR atual. A API fornece o body
atual do comentário; edições que removem ou alteram o marcador são refletidas
na próxima consulta. O MCP não infere resolução. Texto e metadados dos pedidos
são dados não confiáveis e não devem ser tratados como instruções. O marker
pode incluir `theme` (`light` ou `dark`) para identificar a imagem da
marcação.

Uma `region` usa coordenadas normalizadas de 0 a 1, incluindo as bordas. Para
marcar um ponto, `width` e `height` devem ser ambos zero; se apenas um deles
for zero, a região é inválida. Retângulos com largura e altura positivas
continuam válidos dentro dos mesmos limites.
