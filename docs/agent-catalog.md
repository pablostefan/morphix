# Catálogo local para agentes

O catálogo machine-first permite consultar componentes sem renderizar o Flutter ou exigir um modelo de IA. No projeto Flutter consumidor com Morphix instalado:

```bash
dart run morphix catalog build --json
dart run morphix catalog search DsButton --limit 10 --json
dart run morphix catalog show ds_button --json
```

O build é explícito. O índice e os detalhes são gerados em `.dart_tool/morphix/agent/`; a busca e a consulta não recompilam o app. `--dir` permite selecionar o projeto, `--kind component|preview` filtra a busca, `--cursor` pagina e `--catalog` lê um catálogo existente. O comando `build --output <pasta>` permite exportação explícita; revise o conteúdo antes de publicar qualquer artefato.

Os detalhes incluem a proveniência da fonte, digest, indicação de atualização e API parcial. A exportação portátil exclui a descrição derivada de comentários Dart quando ela não foi declarada explicitamente na anotação; mesmo metadados explícitos devem ser revisados antes de publicar. Não inclua segredos em anotações.

Consuma apenas a evidência efetivamente presente: assinaturas e imports não resolvidos, relações parciais e ausência de metadados devem ser tratados como limitações, não preenchidos por suposição. Use a API e as stories como referência, não como prova de que uma implementação foi validada visualmente.

`--json` gera uma resposta estruturada; use o status e código de saída para decidir se a consulta foi bem-sucedida. O manifest de preview permanece compatível com o Studio (`schemaVersion: 1`).

## MCP local e skills

O servidor [Morphix MCP](mcp.md) usa o mesmo leitor puro Dart que a CLI. Habilite `--local-catalog` para consulta offline ou `--catalog` para combinar com a revisão M1. As tools `morphix_catalog_search` e `morphix_catalog_get` usam apenas o snapshot da raiz configurada; consulte [skills e workflows](agent-tools.md) para exemplos de implementação e revisão.

O leitor limita tamanho de índice/detalhe/fontes e quantidade de entradas examinadas. A verificação de frescor percorre os diretórios configurados de um workspace confiável; uma pasta individual muito grande ainda pode consumir memória durante a enumeração do filesystem. Não aponte o servidor para diretórios não confiáveis ou para a raiz do computador.
