import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/analytics_testing.dart';

void main() {
  test(
      'counts the same event independently per step and snapshots missing events',
      () {
    final collector = AnalyticsCollector([
      ExpectedEvent('cart', 'view'),
      ExpectedEvent('review', 'view'),
    ])
      ..record('review', 'view');
    final missing = collector.issues;
    collector.record('cart', 'view');
    expect(collector.issues, isEmpty);
    expect(missing.single.problem, AnalyticsProblem.missingEvent);
    expect(missing.single.step, 'cart');
    collector.record('review', 'view');
    expect(collector.issues.single.problem, AnalyticsProblem.duplicateEvent);
  });

  test(
      'detects wrong, missing and forbidden properties without leaking payloads',
      () {
    final collector = AnalyticsCollector([
      ExpectedEvent('cart', 'buy', properties: {'amount': 2, 'coupon': null}),
    ])
      ..record('cart', 'buy', properties: {'amount': 'secret', 'secret_key': 1})
      ..record('secret_step', 'secret_event');
    expect(
        collector.issues.map((i) => i.problem),
        unorderedEquals([
          AnalyticsProblem.wrongValue,
          AnalyticsProblem.missingProperty,
          AnalyticsProblem.forbiddenProperty,
          AnalyticsProblem.unexpectedEvent,
        ]));
    expect(collector.issues.toString(), isNot(contains('secret')));
  });

  test('rejects invalid contracts and freezes synthetic expectations', () {
    final properties = <String, Object?>{'coupon': null};
    final event = ExpectedEvent('cart', 'buy', properties: properties);
    properties.clear();
    final collector = AnalyticsCollector([event])
      ..record('cart', 'buy', properties: {'coupon': null});
    expect(collector.issues, isEmpty);
    expect(() => AnalyticsCollector([]), throwsArgumentError);
    expect(() => AnalyticsCollector([event, event]), throwsArgumentError);
    expect(() => ExpectedEvent(' ', 'buy'), throwsArgumentError);
    expect(
        () => ExpectedEvent('cart', 'buy', properties: {
              'a': [1]
            }),
        throwsArgumentError);
  });
}
