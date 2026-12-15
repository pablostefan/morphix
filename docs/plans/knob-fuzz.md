# Fuzz de knobs: overflow e erros de layout

> Nota: referências ao antigo DS interno neste plano descrevem o contexto da época. O exemplo atual fica no [playground externo](https://github.com/pablostefan/morphix-ds-playground).

**Estado:** K1 implementado (Opus, 09/12/2026): config, teste gerado, parser, relatório, comentário, gate e `doctor`; testes de unidade (K1.S1), `docs/ci.md` (K1.S2) e tipos do Studio (K1.S3) feitos; revisão da fase feita. K2 integrado na [PR #74](https://github.com/pablostefan/morphix/pull/74) e validado localmente com o playground.
**Origem:** ideia 3 de IA/qualidade do Pablo. Sem doc de discussão.
**Depende de:** [shared-foundation.md](shared-foundation.md) (F0). Não depende de grafo nem de IA.

## Objetivo

Achar, na PR, componentes que quebram com valores-limite dos knobs: texto longo ou vazio, número no mínimo e no máximo, bool trocado, fonte em 2x e largura estreita. O `morphix ci` roda cada story num teste de widget gerado (debug, onde o Flutter reporta `RenderFlex overflowed`), captura overflow, erro de layout e exceção, e reporta por componente no `morphix-review.json` e no comentário. Sem rede, sem IA, determinístico.

## Escopo

- **K1 (este):** bloco `fuzz:` no `morphix.yaml`; teste gerado no catálogo escondido; execução no `_review()` depois de saber os componentes alterados; `morphix-fuzz/fuzz.json` publicado com o preview; eixo `fuzz` no `morphix-review.json`; nota e `<details>` no comentário; gate opcional; `doctor`.
- **K2 (integrado):** no push, publicar `fuzz.json` para todos os componentes quando `fuzz.enabled: true`; na PR, comparar com o relatório da Base somente se o SHA da Base e as configurações coincidirem. A Base também precisa ser válida, completa e cobrir todos os componentes. Com `gate: block`, só achados **novos** em uma comparação completa bloqueiam; achados **preexistentes** ou **sem comparação** não bloqueiam. Base ausente ou incompatível, truncamento, execução incompleta e casos ignorados deixam a comparação indisponível ou parcial, sem assumir Base vazia. No Studio, um selo lateral indica achados e a revisão por componente inclui a aba **Limites visuais**, com estados **novo**, **preexistente** ou **sem comparação** e aviso quando a cobertura é parcial ou há casos ignorados.
- **Fora:** rodar no Base local, imagens dos casos, sugestão de correção.

## Como funciona

1. `materializeHiddenCatalog` escreve `test/morphix_knob_fuzz_test.dart` e põe `flutter_test` em `dev_dependencies` do catálogo escondido. O `flutter build web` ignora `test/`.
2. Em `_review()`, com `fuzz.enabled: true`, depois de `detectChangedComponents`: o CLI grava `build/morphix_fuzz_input.json` no catálogo (componentes, limites, larguras) e roda `flutter test test/morphix_knob_fuzz_test.dart`, com o tempo limitado.
3. O teste, por story: monta uma vez sem valores para descobrir os knobs (`MorphixKnobs.descriptors`) e gera casos em ordem de prioridade: padrão; "estresse" (textos longos, números no máximo, largura estreita, fonte 2x); padrão estreito; padrão 2x; e um knob por vez (texto longo, texto vazio, número mínimo e máximo, bool trocado, primeira e última opção). Corta em `max_cases` por story e `max_stories` no total. Story sem knob (as fixas) roda só as variações de largura e fonte.
4. Cada caso monta a story no tema claro do DS, com `FlutterError.onError` interceptado. Classifica: `overflow` (mensagem "overflowed by"), `layout` (outros erros da biblioteca de rendering), `exception` (o resto). `AssertionError` do construtor conta como `invalid` (combinação recusada, como o Studio já faz), não como achado.
5. O teste reescreve `build/morphix_fuzz_result.json` depois de cada story, então um corte por tempo ainda deixa o parcial.
6. O CLI lê o resultado, agrupa por componente e story (mesmo tipo e mensagem = um achado, com o número de casos), grava `morphix-fuzz/fuzz.json` no Head e preenche o eixo.

## Decisões

| # | Decisão | Motivo |
| --- | --- | --- |
| 1 | Desligado por padrão; só roda com `fuzz.enabled: true` | Regra da F0 para eixos novos |
| 2 | `fuzz.gate: warn` por padrão: nota e bloco no comentário, **status inalterado**. Com `block`, somente achados novos em comparação completa bloqueiam com `MX-252`; a aprovação única aceita | Pedido do Pablo: nunca bloqueia salvo config; achados já existentes na Base não bloqueiam |
| 3 | `fuzz.scope: changed` por padrão (componentes alterados da PR); `all` testa todos. No push, K2 publica a cobertura total | Controla o custo das PRs e permite uma Base completa para comparação |
| 4 | Códigos na sub-faixa `MX-25x` | `MX-1xx` a `MX-9xx` já têm dono (`MX-9xx` é do plano de a11y); `MX-25x` fica no grupo de build/diff, onde também está o `MX-206` (checagem de `assert`), e o teste de códigos exige três dígitos |
| 5 | Os valores vêm dos knobs descobertos em tempo de execução, não de `stories[].args` | Os descritores já trazem tipo, `min`/`max` e opções; `args` só tem escalares das stories fixas, que não têm knobs |
| 6 | Falha do próprio fuzz vira nota `MX-251` e nunca derruba o diff | Contrato 3 da F0 |

## Contratos (aditivos, registrados em shared-foundation.md)

```yaml
fuzz:
  enabled: false
  gate: warn              # warn | block
  scope: changed          # changed | all
  max_stories: 30         # stories por PR
  max_cases: 12           # casos por story
  timeout_seconds: 300    # o teste para sozinho; o processo morre em +60 s
  text_scale: 2.0
  narrow_width: 320       # a largura normal é a de diff.viewport
  long_text_length: 160
  kinds: [overflow, layout, exception]
```

- `morphix-review.json`: `axes.fuzz` = `{enabled, components, findings, overflow, layout, exception, storiesRun, casesRun, truncated, blocking}` e `components.<id>.fuzz` = `{findings, kinds, headline}`. **Só aparecem com `fuzz.enabled: true`** (sem fuzz, o arquivo fica idêntico ao de hoje). Se o fuzz falhou: `axes.fuzz = {enabled: true, failed: true}` e nota `MX-251`. Sem componente alterado para testar (`scope: changed`), o eixo vem com contadores zerados.
- `morphix-fuzz/fuzz.json` (publicado): `schemaVersion: 1`, `truncated`, `storiesRun`, `casesRun`, `components.<id>.stories.<story>.{cases, invalid, findings[{kind, message, cases, example{width, textScale, knobs}}]}`.
- Gate: em K2, `axes.fuzz.blocking` conta apenas achados novos quando `gate: block` e a comparação está completa; isso dá `blocked` com `MX-252`. Achados preexistentes não bloqueiam. Comparação parcial ou indisponível é sinalizada e não bloqueia. Aprovação dá `approved`; o re-gate usa os números do estado do comentário.
- Comentário: bloco `<details>` "Knob fuzz" depois do Figma (`CommentBlock.fuzz`), dentro do orçamento, mais uma nota de uma linha.
- Códigos: `MX-251` o fuzz falhou ou não terminou (nota), `MX-252` achados com `gate: block`, `MX-253` limite de stories, casos ou tempo atingido (nota, resultado parcial).

### Comparação visual entre RCs

A implementação local compara relatórios de fuzz entre cortes completos e compatíveis na Central de Impacto. Com `fuzz.enabled: true`, o push e `ci cut` usam o catálogo inteiro, para produzir cobertura adequada ao histórico de releases; o escopo `changed` continua aplicado à revisão de PR.

Um snapshot compacto opcional, schema 1, guarda os dados necessários à comparação sem mensagens nem exemplos dos achados. O Studio exibe os resultados novos, existentes e resolvidos e permite exportar Markdown, JSON e CSV. A primeira RC, um relatório legado ou configurações diferentes tornam a comparação indisponível. Relatórios truncados ou com casos ignorados têm cobertura parcial. Um achado sem variação não é considerado resolvido. Se os casos executados ou aceitos pelo construtor mudarem em uma mesma variação, a comparação fica parcial. O snapshot guarda apenas a assinatura desses casos. Essa comparação histórica não muda o gate nem o risco da revisão. O MCP lê o diff publicado.

## Tarefas do K1

| # | Tarefa | Modelo | Arquivos | Estado |
| --- | --- | --- | --- | --- |
| 1 | Contratos, `FuzzConfig`, códigos `MX-25x`, eixo `fuzz`, gate, teste gerado, `ci_fuzz.dart` (parser, `fuzz.json`, nota, bloco), ligação em `_review()`, `doctor`, `timeout` em `runStreaming` | **O** | `ci_config.dart`, `ci_errors.dart`, `ci_review.dart`, `ci_report.dart`, `ci_process.dart`, `ci_fuzz.dart`, `ci_command.dart`, `morphix_hidden_catalog.dart`, `morphix_doctor.dart` | Feito |
| 2 | K1.S1: testes de unidade (config, parser, eixo, gate, comentário, `doctor`, teste gerado) | **S** | novo `test/morphix_ci_fuzz_test.dart` | Feito |
| 3 | K1.S2: `docs/ci.md` (bloco `fuzz`, códigos, saídas) ‖ | **S** ou **H** | `docs/ci.md` | Feito |
| 4 | K1.S3: tipos do Studio para o eixo `fuzz` (só tipos, sem UI) ‖ | **S** | `studio/src/types/morphix.ts` | Feito |
| 5 | Revisão da fase | **O** | | Feito |

## Perguntas em aberto (para o Pablo)

| # | Pergunta | Padrão enquanto não houver resposta |
| --- | --- | --- |
| 1 | Com `gate: warn`, o status deveria ficar `pending` (como o Figma em `warn`)? | Não: status inalterado, só nota e bloco |
| 2 | Contar só achados novos contra a Base (K2) ou tudo do componente alterado? | Somente novos com comparação completa (K2) |
| 3 | `assert` do construtor recusando um valor-limite é achado? | Não: conta em `invalid` (o MX-206 cuida das stories padrão) |
| 4 | Fuzz também no tema escuro e em outras marcas? | Não: só o tema claro padrão |

## Aceite

- `cd packages/morphix && flutter test`: testes existentes sem mudança; novos testes de config, parser, eixo, gate, comentário e `doctor` (briefing K1.S1).
- No `morphix_design_system`, `dart run morphix generate` e depois `flutter test test/morphix_knob_fuzz_test.dart` no catálogo escondido gravam `build/morphix_fuzz_result.json` válido (validação manual no CI).
- PR de teste no playground com um `Row` sem `Expanded` num texto: o comentário mostra o achado `overflow` com o caso (largura, escala, knob); com `gate: block`, o status fica bloqueado até o label.
- K2 remoto no playground. A [Base 15e21a12](https://github.com/pablostefan/morphix-ds-playground/actions/runs/49647026081) publicou 36 variações e 314 casos sem truncamento. Na [PR descartável #23](https://github.com/pablostefan/morphix-ds-playground/pull/23), o [primeiro teste](https://github.com/pablostefan/morphix-ds-playground/actions/runs/49647614797) retirou a restrição de largura de mensagens com mais de 80 caracteres. A CI detectou 5 novos erros no `ds_banner` e bloqueou a PR com MX-252. O [teste corrigido](https://github.com/pablostefan/morphix-ds-playground/actions/runs/49657180043) (`ba904a8`) cobriu as mesmas 5 variações e 51 casos, encontrou zero erros e liberou o gate sem etiqueta. No playground, `MORPHIX_SCOPE=azure` separa o status informativo do Azure. O GitHub continua responsável pelo bloqueio. A [PR #76](https://github.com/pablostefan/morphix/pull/76) melhorou a comunicação dos resultados no comentário. O cenário local abaixo remove a restrição para todos os textos, por isso produz 7 erros.
- O Tester confirmou os relatórios e o bloqueio. O Codex conferiu o Studio publicado em 390 e 1440 px. A inspeção visual independente ficou pendente.

### MCP de PRs integrado na [PR #77](https://github.com/pablostefan/morphix/pull/77)

O MCP usa o relatório publicado para resumo, tarefas e reprodução dos achados no detalhe por componente, sem executar Flutter. Quando a Base não existe ou não permite comparação, informa indisponibilidade em vez de assumir zero. Com os arquivos publicados das duas execuções, o MCP local reproduziu a mudança de 5 para 0 novos achados. A consulta via stdio à PR #23 confirmou o resultado corrigido em `morphix_pr_summary`, `morphix_component` e `morphix_pr_todo`.

### Reprodução local com Flutter

Com um clone confiável do playground e Flutter compatível com o seu pubspec, execute a partir da raiz do Morphix.

```sh
git -C ../morphix-ds-playground fetch origin main
cd packages/morphix
flutter pub get
dart run tool/visual_limits.dart ../../../morphix-ds-playground
```

O script extrai os fontes de `origin/main` do playground em uma pasta temporária. Usa o SDK local e o catálogo completo com `gate: block`, `max_stories: 100` e `max_cases: 100`. O teste remove o `Flexible` da mensagem do `DsBanner` e confere o bloqueio por overflow, a aprovação, a comparação com achados preexistentes e a restauração. Também verifica que uma Base de outro SHA ou limitada a uma variação não bloqueia. A pasta temporária é apagada ao final.

Na revisão `249f5e2` do playground, as 36 variações geraram 314 casos. Os 13 achados iniciais passaram a 20 com a regressão e voltaram a 13 após a restauração. O limite padrão de 30 variações deixa essa Base parcial. Para reproduzir a cobertura no CI, ajuste os dois limites acima na Base e na PR. A execução local não publica prévias nem altera o GitHub.

## Riscos

| Risco | Mitigação |
| --- | --- |
| Tempo de CI (um `flutter test` a mais, compilação em debug) | Só com `enabled`; `scope: changed`; `max_stories`, `max_cases`, `timeout_seconds`; resultado parcial com `MX-253` |
| Falso positivo de DS legado (overflow já existente) | `warn` por padrão; K2 bloqueia apenas achados novos com comparação completa contra uma Base compatível |
| Widget depende de algo que o teste não dá (rede, `ThemeExtension` de outro tema, plugin) | Só o tema claro padrão é aplicado; erros viram `exception` e o time pode desligar o tipo em `kinds` |
| Conflito com o ramo do `MX-206` (também mexe no pubspec escondido e em `test/`) | Arquivos de teste distintos; o merge só junta o `dev_dependencies` |
| Story com efeito colateral (timer, animação infinita) trava o `pump` | Um `pump` por caso, sem `pumpAndSettle`; prazo interno e `timeout_seconds` |
