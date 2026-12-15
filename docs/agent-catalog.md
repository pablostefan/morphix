# Catálogo local para agentes

O catálogo machine-first permite consultar componentes sem renderizar o Flutter ou exigir um modelo de IA. No projeto Flutter consumidor com Morphix instalado:

```bash
dart run morphix catalog build --json
dart run morphix catalog search DsButton --limit 10 --json
dart run morphix catalog show ds_button --json
```

O build é explícito. O índice e os detalhes são gerados em `.dart_tool/morphix/agent/`; a busca e a consulta não recompilam o app. `--dir` permite selecionar o projeto, `--kind component|preview` filtra a busca, `--cursor` pagina e `--catalog` lê um catálogo existente. O comando `build --output <pasta>` permite exportação explícita; revise o conteúdo antes de publicar qualquer artefato.

## Relações diretas no catálogo local

Gere o [grafo de impacto v1](ci.md#grafo-de-impacto) dentro do projeto e informe o caminho relativo à raiz.

```bash
dart run morphix catalog build --graph-file morphix-graph/graph.json --json
```

O catálogo associa cada classe pelo pacote, arquivo e nome. A ficha de `catalog show` e `morphix_catalog_get` inclui até 25 resultados por direção. Se o limite for excedido, `truncated` será verdadeiro.

- `relations.dependencies` mostra o que o componente usa, como tokens e outros widgets.
- `relations.dependents` mostra quem usa o componente, inclusive declarações sem anotação nos pacotes analisados.
- `edgeKind` descreve o vínculo e `uncertain` indica se a referência depende de resolução em tempo de execução.

As relações são parciais. Uma lista vazia não comprova ausência de uso. Sem grafo ou sem correspondência exata, a ficha indica `unavailable` em `relations.status`. Para consultar o grafo publicado, use `morphix_dependents` com uma PR ou a branch padrão.

Quando o grafo informa um SHA e há um HEAD local, o comando rejeita revisões divergentes. Alterar ou remover o JSON depois do build torna o catálogo `stale`. A verificação dos arquivos locais não garante que o grafo reflita alterações nos consumidores. Após editar as fontes, gere novamente o grafo e o catálogo. Para manter as relações locais, `--graph-file` é incompatível com `--output`.

## Limites da ficha

Os detalhes incluem a proveniência da fonte, digest, indicação de atualização e API parcial. A exportação portátil exclui a descrição derivada de comentários Dart quando ela não foi declarada explicitamente na anotação; mesmo metadados explícitos devem ser revisados antes de publicar. Não inclua segredos em anotações.

Consuma apenas a evidência efetivamente presente: assinaturas e imports não resolvidos, relações parciais e ausência de metadados devem ser tratados como limitações, não preenchidos por suposição. Use a API e as stories como referência, não como prova de que uma implementação foi validada visualmente.

`--json` gera uma resposta estruturada; use o status e código de saída para decidir se a consulta foi bem-sucedida. O manifest de preview permanece compatível com o Studio (`schemaVersion: 1`).

## MCP local e skills

O servidor [Morphix MCP](mcp.md) usa o mesmo leitor puro Dart que a CLI. Habilite `--local-catalog` para consulta offline ou `--catalog` para combinar com a revisão M1. As tools `morphix_catalog_search` e `morphix_catalog_get` usam apenas o snapshot da raiz configurada; consulte [skills e workflows](agent-tools.md) para exemplos de implementação e revisão.

O leitor limita tamanho de índice/detalhe/fontes e quantidade de entradas examinadas. A verificação de frescor percorre os diretórios configurados de um workspace confiável; uma pasta individual muito grande ainda pode consumir memória durante a enumeração do filesystem. Não aponte o servidor para diretórios não confiáveis ou para a raiz do computador.
