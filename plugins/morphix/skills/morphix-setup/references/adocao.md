# Roteiro de adoção em um design system Flutter

Use somente as etapas relevantes. Se o pedido for um diagnóstico, trabalhe em leitura e entregue o plano antes de editar. Um DS com catálogo pronto pode partir direto para a primeira comparação.

## Inventário do projeto

| Decisão | Onde conferir | Resultado esperado |
| --- | --- | --- |
| Qual pacote representa o DS? | Workspace, `pubspec.yaml`, `morphix.yaml` e `package_dir` | Pasta de execução e diretórios de widgets do time |
| Qual SDK usar? | `flutter --version`, constraints, lockfile e versão da CI | Flutter ≥ 3.24 e Dart ≥ 3.5 para o SDK. Confira também a versão fixada do Morphix |
| Como reproduzir a interface? | Temas, marcas, fontes, assets, localização e dependências do componente | Um exemplo determinístico com dados fictícios, sem acesso a produção |
| Quem pode ver as prévias? | Destino atual, branch padrão e política do time | Artefato do job ou hospedagem autorizada. Evite habilitar Pages público por padrão |
| O que já funciona? | CI, configurações e último relatório disponível | Separe configuração presente de execução comprovada |

Em monorepo, procure a configuração na raiz e nos pacotes antes de criar outra. Preserve os escopos dos times e os caminhos relativos existentes. Se houver vários pacotes candidatos, confirme qual deve receber a mudança.

## Primeiro catálogo

Use as dependências do guia principal de setup. Execute os comandos no pacote Flutter. Para um piloto local novo, com exemplo, execute

```sh
flutter pub get
dart run morphix init --guided --ci none
dart run morphix doctor
dart run morphix generate
dart run morphix serve
```

Para usar somente widgets existentes, prefira `init --ci none` sem exemplo. Se já houver YAML, pule o init nesta etapa local. O modo guiado apenas diagnostica projetos já configurados. Não use `--force` para acrescentar opções.

Escolha um componente real com `@Morphix` e uma variação representativa. Use `@MorphixPage` para uma tela que depende do espaço completo. Confira o grupo, a prévia e uma propriedade editável. Em um fluxo confira uma transição e o retorno. Se faltarem dependências, configure uma prévia com repositório falso e dados estáveis antes de comparar imagens. Não versione `.dart_tool`.

Em um pacote compartilhado, compile também um app de exemplo que importe um widget anotado. O `doctor` executado no DS pode passar mesmo quando o app consumidor não consegue resolver `morphix_annotations`. Não adicione a dependência diretamente ao exemplo para mascarar o erro.

## Primeira revisão

1. Escolha `github`, `azure` ou `gitlab`. Se já existe pipeline, ajuste o job existente. Se falta o workflow, use `dart run morphix init --ci github` com o provedor correto, sem modo guiado. Revise o diff e o destino de publicação. Para manter os arquivos na CI use `previews.target: artifact`.
2. Com publicação autorizada, confirme uma execução na branch padrão e o SHA da base. Abra uma PR de teste com uma pequena mudança visível. Sem base, registre que a comparação ficou pendente.
3. Abra Revisar e confira Antes e Depois na mesma variação. Verifique se o comentário da PR leva à prévia correta quando houver URL. Use `morphix-review-pr` para interpretar os resultados. Uma captura vazia ou uma análise ausente exige investigação.

## Recursos opcionais

| Necessidade | Configuração | Como validar |
| --- | --- | --- |
| Conferência local | `morphix-verify` | Execute `dart run morphix verify --json` e confira cobertura e avisos |
| Acessibilidade | `a11y.enabled` | Confira um componente com `dart run morphix a11y --component <id>` e compare a leitura esperada |
| Impacto | `graph.enabled` e `impact_center.enabled` | Confira no grafo um consumidor conhecido do DS |
| Agente de IA | Catálogo local atualizado e MCP quando necessário | Rode `dart run morphix catalog build --json` e consulte um componente conhecido. Para o servidor use Dart ≥ 3.11 separado se necessário |
| Versões | `impact_center.cuts.enabled`, padrões de tag e histórico completo | Com duas RCs publicadas, confira a base e as PRs com `morphix-release-notes` |
| Avisos | `morphix-teams` | Comece em simulação. Valide o canal separadamente |
| Suporte | `morphix-support` | Revise um rascunho fictício antes de integrar o provedor |

Finalize com uma tabela por recurso indicando **validado**, **configurado sem teste**, **pendente** ou **fora do escopo**. Registre evidência, próximo passo e quem precisa conceder acesso. Nunca registre valores de segredos.
