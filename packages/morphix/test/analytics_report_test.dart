import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/analytics_testing.dart';

void main() {
  test('reports successful synthetic scenarios with distinct event counts', () {
    final collector = AnalyticsCollector([
      ExpectedEvent('cart', 'view', properties: {'quantity': 1}),
    ])
      ..record('cart', 'view', properties: {'quantity': 1});

    expect(buildAnalyticsReport({'ci.checkout-1': collector}), {
      'schemaVersion': 1,
      'passed': true,
      'scenarios': [
        {
          'id': 'ci.checkout-1',
          'expectedEvents': 1,
          'observedEvents': 1,
          'passed': true,
          'issues': [],
        },
      ],
    });
  });

  test('mixes passing and failing scenarios without exposing payloads', () {
    final passing = AnalyticsCollector([
      ExpectedEvent('checkout', 'submit'),
    ])
      ..record('checkout', 'submit');
    final failing = AnalyticsCollector([
      ExpectedEvent('checkout', 'submit',
          properties: {'token': 'expected-secret-47'}),
    ])
      ..record('checkout', 'submit',
          properties: {'token': 'received-secret-29'})
      ..record('unknown_step', 'unknown_event');

    final report = buildAnalyticsReport({'good': passing, 'bad': failing});
    final scenarios = report['scenarios']! as List<Map<String, Object>>;
    expect(report['schemaVersion'], 1);
    expect(report['passed'], isFalse);
    expect(scenarios[0]['passed'], isTrue);
    expect(scenarios[0]['expectedEvents'], 1);
    expect(scenarios[0]['observedEvents'], 1);
    expect(scenarios[1]['passed'], isFalse);
    expect(scenarios[1]['expectedEvents'], 1);
    expect(scenarios[1]['observedEvents'], 1);
    expect(
        scenarios[1]['issues'],
        unorderedEquals([
          {
            'problem': 'wrongValue',
            'step': 'checkout',
            'event': 'submit',
            'property': 'token'
          },
          {'problem': 'unexpectedEvent'}
        ]));

    final json = jsonEncode(report);
    for (final privateValue in [
      'expected-secret-47',
      'received-secret-29',
      'unknown_step',
      'unknown_event'
    ]) {
      expect(json, isNot(contains(privateValue)));
    }
  });

  test('rejects empty scenario sets and invalid IDs', () {
    final collector = AnalyticsCollector([ExpectedEvent('cart', 'view')]);
    expect(() => buildAnalyticsReport({}), throwsArgumentError);
    for (final id in ['', 'two words', 'slash/id']) {
      expect(() => buildAnalyticsReport({id: collector}), throwsArgumentError);
    }
  });
}
