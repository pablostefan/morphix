# Cobertura de validação

Esta matriz inicial indica onde validar mudanças; não registra execuções nem afirma cobertura medida. Escolha os comandos conforme os arquivos alterados e registre o resultado na revisão.

| Área | Validação disponível | Quando incluir |
| --- | --- | --- |
| SDK e CLI Flutter | `cd packages/morphix && flutter analyze && flutter test` | Alterações em `packages/morphix/` |
| Anotações Dart | `cd packages/morphix_annotations && dart analyze` | Alterações em `packages/morphix_annotations/` |
| Servidor MCP | `cd packages/morphix_mcp && dart analyze && dart test` | Alterações em `packages/morphix_mcp/` |
| Studio | `cd studio && npm test && npm run build && npm run qa` | Alterações em `studio/` |
| Diff visual | `cd tools/visual-diff && npm test` e Playwright `captureViewport.e2e.ts` no Studio. Defina `CHROME_PATH` para executar o teste de capturas quando Chrome não estiver em `/usr/bin/google-chrome` | Alterações no gerador ou nas dimensões exibidas para componentes, páginas e fluxos |
| Pipeline e integração | Confira a configuração aplicável e os contratos em [`ci.md`](../ci.md) | Alterações em `.github/`, `action.yml`, templates ou documentação de CI |

Quando uma área não puder ser validada localmente, indique o motivo e o aceite pendente. Para registrar falhas conhecidas e retestes, use [regressions.md](regressions.md).

## Jornadas do Studio

| Jornada | Prova atual ou próxima verificação |
| --- | --- |
| Catálogo → revisão | Automática na demo. Teclado no desktop e toque no celular, mantendo o componente na URL |
| Revisão → Impacto → catálogo | Automática por teclado no desktop e por toque em 390, 840, 841 e 1440 px, preservando o componente |
| Acessibilidade e largura | Automática no catálogo da demo nas duas larguras. Revisar manualmente foco, leitura e cortes internos |
| Foco dos seletores de branch | Playwright `branchFocus.e2e.ts` verifica foco por teclado no catálogo e na revisão, nos dois temas e larguras. Reteste visual com dados reais continua necessário |
| Landmarks de Impacto | Playwright `Impact views expose` aplica quatro regras axe à página completa em desktop e celular, incluindo relatório RC e outras seções de Impacto |
| Suporte | Playwright `Support has` e `Support keeps` validam contraste nos dois temas, título PT/EN, filtros após o grafo, privacidade da busca e troca de arquivo. Conferir também isolamento entre equipes ao mudar a origem dos dados. |
| Voz da leitura | Playwright `voice.e2e.ts` verifica texto e idioma enviados à síntese de voz, troca de idioma da interface e relatório legado. Conferir áudio nativo separadamente |
| Propriedades e novos componentes | Playwright `static captures` cobre troca de variação, recarga e retorno à edição. Pendente validar item novo sem base |
| Páginas e fluxos | Pendente. Selecionar uma etapa e conferir imagens reais de Antes e Depois, inclusive captura inválida |
| Convites, aprovação e ajustes | Playwright `approval.e2e.ts` cobre aprovação por versão, convite compartilhado e distinção entre revisado e aprovado com API simulada. Pendentes expiração, papéis, texto, ponto e região |
| Grafo, PRs e RCs | `GraphView.test.tsx` cobre o estado visual da seleção em PT-BR e inglês e códigos desconhecidos (QA-GRAPH-01). Pendente conferir conexões, filtros e a origem dos dados exportados |
| Tokens entre RCs | `packages/morphix/test/morphix_cuts_test.dart` cobre hashes de declarações no mesmo arquivo, impacto nos dependentes e fallback por arquivo (QA-RC-01). |
| Integração com MCP e CI | Pendente. Conferir SHA, disponibilidade do link e consistência entre publicação e relatório |

## Acessibilidade da demo

Em `studio/`, rode `npm run qa` e confira o anexo `axe.json`. A [suíte](../../studio/e2e/studio.e2e.ts) verifica o catálogo, o contraste dos botões na comparação escura e a troca de idioma EN → PT → EN. Para o reteste manual, confira o texto de Continue nos dois temas e ouça o nome do seletor nos dois idiomas. Veja QA-A11Y-01 e QA-A11Y-02 no [registro](regressions.md). A demo HTML não valida o componente Flutter.

A navegação dentro de páginas com viewport, incluindo tema e troca de variação, tem regressão em `packages/morphix/test/morphix_stage_navigation_test.dart`.

O rodapé de revisão em 320 px e o fechamento do inspetor sobreposto por toque e Escape têm regressão em `studio/e2e/studio.e2e.ts`. Retestar também fluxo e convite com dados reais do playground.
