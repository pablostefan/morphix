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

A cobertura atual é local ao teste Flutter. A integração com o playground
externo e a apresentação de resultados no Studio e no MCP ainda não fazem parte
do piloto.
