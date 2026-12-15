# Analytics e feature flags em testes Flutter

O piloto da fase 6 verifica os eventos emitidos em cada etapa de um checkout.
O teste injeta um coletor em memória no lugar do serviço de analytics e roda
o fluxo com a entrega expressa habilitada e desabilitada. A aplicação recebe
a configuração da flag pelo mecanismo que já usa.

## Como testar um fluxo

1. Importe `package:morphix/analytics_testing.dart` no teste e crie um coletor por cenário.
2. Declare os eventos e parâmetros esperados com dados fictícios. Defina as expectativas a partir da especificação do fluxo, independentemente do que a tela emite.
3. Injete `collector.record` no ponto em que o aplicativo envia eventos. Se o aplicativo usa outra assinatura, adapte a chamada no teste. Desative o envio real e aguarde os eventos assíncronos antes de verificar o resultado.
4. Use `expect(collector.issues, isEmpty)` ao fim de cada cenário. O teste falha no CI se houver divergências.

```dart
final collector = AnalyticsCollector([
  ExpectedEvent('delivery', 'select', properties: {'express': true}),
]);

// Exemplo de chamada feita pelo adaptador durante a interação.
collector.record('delivery', 'select', properties: {'express': false});
expect(collector.issues.single.problem, AnalyticsProblem.wrongValue);
```

Cada par de etapa e evento deve ocorrer uma vez. A mesma ação pode aparecer
em etapas diferentes. A ordem de chegada é livre. Os parâmetros declarados
são obrigatórios e aceitam texto, booleano, número finito ou nulo explícito.
Uma chave extra é proibida. Um evento na etapa errada gera um evento inesperado
e deixa o esperado ausente. Problemas idênticos aparecem uma única vez.

O coletor não envia dados pela rede. Os resultados incluem apenas identificadores
do contrato e o tipo de problema. Valores recebidos e nomes desconhecidos ficam
fora do diagnóstico. Use nomes estáticos no contrato e dados sintéticos no teste.

## Reprodução

Veja o [checkout interativo](../packages/morphix/test/analytics_checkout_test.dart)
e os [casos negativos](../packages/morphix/test/analytics_testing_test.dart).

```bash
cd packages/morphix
flutter pub get
flutter test test/analytics_testing_test.dart test/analytics_checkout_test.dart
```

## Checkout do playground externo

Na raiz do playground, execute `flutter test test/checkout_analytics_test.dart`
com uma revisão do SDK que inclua `analytics_testing.dart`. O fluxo recebe
`collector.record` por callback. Só o teste importa o coletor.

O teste percorre carrinho, entrega, revisão e recibo. Confere as quatro
visualizações, a seleção de entrega e a confirmação do pedido. Com a flag
`expressDelivery` desligada, só há frete grátis. Com a flag ligada, o teste
seleciona a entrega expressa e verifica o acréscimo de R$ 15. Uma alteração
posterior da flag preserva o recibo.

O contrato cobre uma jornada linear. Voltar a uma etapa pode gerar outra
visualização legítima.

## Relatório de CI

Use um coletor por cenário e um único arquivo por suíte. Gere o relatório
em `tearDownAll` para manter o diagnóstico quando uma asserção falhar.
Mantenha também a asserção de `collector.issues` em cada teste. O relatório
descreve o contrato de eventos e o resultado do Flutter cobre as demais
asserções da interface.

```dart
// Com dart:convert e dart:io no teste executado na VM.
final output = Platform.environment['MORPHIX_ANALYTICS_REPORT'];
if (output != null && output.isNotEmpty) {
  tearDownAll(() async {
    final file = File(output);
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode(buildAnalyticsReport(scenarios)));
  });
}
```

`scenarios` associa identificadores públicos como `checkout.standard` aos
coletores. Use apenas letras ASCII, números, ponto, hífen e sublinhado.
Defina todos os cenários antes de iniciar a suíte completa. Uma execução
filtrada pode aparecer com eventos ausentes nos cenários omitidos.

No playground, o job de testes publica `analytics.json` no artefato
`morphix-analytics` do GitHub Actions. Para reproduzir na raiz do playground:

```bash
MORPHIX_ANALYTICS_REPORT=build/morphix/analytics.json flutter test
```

O JSON contém `schemaVersion: 1`, `passed` e `scenarios`. Cada cenário traz
`id`, `passed`, `expectedEvents`, `observedEvents` e `issues`.
A contagem observada considera pares esperados distintos. Duplicações e
eventos desconhecidos geram problemas sem aumentar a contagem.
Cada problema contém `problem` e, quando conhecidos, `step`, `event` e
`property`. Use nomes públicos no contrato. Valores de propriedades e
nomes desconhecidos ficam fora do arquivo.

Se a suíte não iniciar ou for interrompida antes do encerramento, o arquivo
pode faltar. O upload exige o arquivo.

## Publicação e leitura no Studio

No job que executa `dart run morphix ci run`, restaure o artefato da mesma
execução em `build/morphix/analytics.json` no diretório do comando. Defina
`MORPHIX_PUBLISH_ANALYTICS=true` apenas se a restauração funcionar. A publicação
é opcional. Permita que esse job rode mesmo após uma falha nas asserções
para que os problemas fiquem visíveis.

A CLI aceita um arquivo regular de até 1 MiB com o esquema acima e grava
`morphix-analytics/analytics.json` na prévia da branch. Arquivo ausente ou
inválido gera o aviso `MX-904` no log e o diff visual continua. Quem acessa
a prévia também pode ler o JSON. Revise os identificadores antes de publicar.

Abra **Impacto → Analytics** ou use
`?view=impact&section=analytics&head=nome-da-branch`. Os cenários com falha
aparecem primeiro. Mesmo com todos os eventos presentes, uma propriedade
incorreta pode reprovar o cenário. Cada problema mostra a etapa, o evento e
a propriedade quando conhecidos. Sem relatório válido, a aba indica que o
resultado está indisponível. A [consulta pelo MCP](mcp.md#analytics-da-pr)
usa o mesmo arquivo publicado pelo CI.

## Validação real da fase 6

Em 15/12/2026, o [run 49475100075](https://github.com/pablostefan/morphix-ds-playground/actions/runs/49475100075) da [PR #1 do playground](https://github.com/pablostefan/morphix-ds-playground/pull/1) passou no commit `8b648f01ba8d`.

- O artefato `morphix-analytics` (ID `16849321248`) e o [JSON publicado no GitHub Pages](https://pablostefan.github.io/morphix-ds-playground/codex-test-latest-morphix/morphix-analytics/analytics.json) mostraram `checkout.standard` e `checkout.express` aprovados, cada um com 6 eventos esperados, 6 observados e nenhum problema. O relatório omite os valores dos eventos.
- Pelo protocolo MCP via stdio, `morphix_analytics` retornou os dois cenários. Com `scenario=checkout.express`, retornou apenas o cenário solicitado.
- A prévia do status Morphix Visual Review no site estático do Azure Storage respondeu HTTP 200. A conferência visual da aba Impacto → Analytics no navegador continua pendente.
