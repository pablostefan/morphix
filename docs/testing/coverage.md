# Cobertura de validação

Esta matriz inicial indica onde validar mudanças; não registra execuções nem afirma cobertura medida. Escolha os comandos conforme os arquivos alterados e registre o resultado na revisão.

| Área | Validação disponível | Quando incluir |
| --- | --- | --- |
| SDK e CLI Flutter | `cd packages/morphix && flutter analyze && flutter test` | Alterações em `packages/morphix/` |
| Anotações Dart | `cd packages/morphix_annotations && dart analyze` | Alterações em `packages/morphix_annotations/` |
| Servidor MCP | `cd packages/morphix_mcp && dart analyze && dart test` | Alterações em `packages/morphix_mcp/` |
| Studio | `cd studio && npm test && npm run build && npm run qa` | Alterações em `studio/` |
| Diff visual | `cd tools/visual-diff && npm test` | Alterações em `tools/visual-diff/` |
| Pipeline e integração | Confira a configuração aplicável e os contratos em [`ci.md`](../ci.md) | Alterações em `.github/`, `action.yml`, templates ou documentação de CI |

Quando uma área não puder ser validada localmente, indique o motivo e o aceite pendente. Para registrar falhas conhecidas e retestes, use [regressions.md](regressions.md).

## Jornadas do Studio

| Jornada | Prova atual ou próxima verificação |
| --- | --- |
| Catálogo → revisão | Automática na demo. Teclado no desktop e toque no celular, mantendo o componente na URL |
| Revisão → Impacto → catálogo | Automática na demo desktop, por navegação entre abas |
| Acessibilidade e largura | Automática no catálogo da demo nas duas larguras. Revisar manualmente foco, leitura e cortes internos |
| Propriedades e novos componentes | Pendente. Mudar variante e conferir se um item novo evita comparação sem base |
| Páginas e fluxos | Pendente. Selecionar uma etapa e conferir imagens reais de Antes e Depois, inclusive captura inválida |
| Convites, aprovação e ajustes | Pendente. Testar expiração, papéis, texto, ponto, região e distinção entre revisado e aprovado |
| Grafo, PRs e RCs | Pendente. Conferir conexões, filtros e a origem dos dados exportados |
| Integração com MCP e CI | Pendente. Conferir SHA, disponibilidade do link e consistência entre publicação e relatório |

## Achados iniciais do axe

Reproduzidos em Chromium na demo PT-BR sobre `a0463d2` com a suíte local, nas duas larguras. Para reproduzir, rode `npm run qa` em `studio/` e inspecione o anexo axe.json. Ambos têm impacto serious segundo o axe e aguardam triagem.

- **QA-A11Y-01** — `color-contrast` no texto de Continue, seletor `.demo-stage > div > button > span`. Verificar contraste do texto na demo. Não extrapolar para o componente Flutter.
- **QA-A11Y-02** — `label-content-name-mismatch` em `#toggle-lang-btn`. O rótulo visível EN não está no nome acessível Mudar idioma. Conferir os dois idiomas.

Aceite de cada correção exige remover a exceção correspondente em [studio.e2e.ts](../../studio/e2e/studio.e2e.ts), verificar a ausência do alerta e repetir a interação manualmente.
