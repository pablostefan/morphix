import 'dart:convert';
import 'dart:io';

import 'package:morphix_mcp/morphix_mcp.dart';
import 'package:test/test.dart';

void main() {
  final fixture =
      jsonDecode(
            File(
              '../../studio/test/fixtures/impact-test-plan.json',
            ).readAsStringSync(),
          )
          as Map<String, Object?>;
  final pr = fixture['pr'] as Map<String, Object?>;
  final support = fixture['support'] as Map<String, Object?>;
  final expected = (fixture['expected'] as List)
      .map((row) => (row as List).cast<String>())
      .toList();

  test('prioritizes, deduplicates and sorts by priority then exact id', () {
    final plan = buildTestPlan(pr, support: support);
    expect(plan.map((item) => [item.id, item.priority]).toList(), expected);
  });

  test('direct change wins but keeps impact path and confirmed scenarios', () {
    final button = buildTestPlan(
      pr,
      support: support,
    ).singleWhere((item) => item.id == 'button');
    expect(button.action, contains('antes e depois'));
    expect(button.via, ['badge']);
    expect(button.chain, ['Button', 'Badge']);
    expect(button.historyScenarios, ['Large text']);
  });

  test('page and flow recommendations have high priority', () {
    final changed = Map<String, Object?>.from(pr)
      ..['changedComponents'] = [
        {'id': 'search', 'title': 'Search', 'kind': 'page', 'change': 'added'},
      ]
      ..['impacted'] = [
        {'id': 'checkout', 'kind': 'flow', 'depth': 4, 'uncertain': true},
      ]
      ..['globals'] = [];
    final plan = buildTestPlan(changed);
    expect(plan.every((item) => item.priority == 'high'), isTrue);
  });

  test('global names are deduplicated and rendered as high priority', () {
    final changed = Map<String, Object?>.from(pr)
      ..['changedComponents'] = []
      ..['impacted'] = []
      ..['globals'] = [
        {'name': 'Color'},
      ]
      ..['tokens'] = [
        {'name': 'Color'},
        {'name': 'Spacing'},
      ];
    final plan = buildTestPlan(changed);
    expect(plan.map((item) => item.id), ['global:Color', 'global:Spacing']);
    expect(plan.map((item) => item.priority), everyElement('high'));
  });

  test(
    'renderer sanitizes external text and states no failure was reproduced',
    () {
      final data = <String, Object?>{
        'changedComponents': [
          {'id': '`evil`', 'title': '<img>', 'kind': 'component'},
        ],
        'impacted': [],
        'globals': [],
      };
      final text = renderTestPlan(buildTestPlan(data));
      expect(text, isNot(contains('<img>')));
      expect(text, contains('Nenhuma falha foi reproduzida'));
    },
  );

  test('invalid support schema contributes no history', () {
    final invalid = {'schemaVersion': 2, 'issues': support['issues']};
    final button = buildTestPlan(
      pr,
      support: invalid,
    ).singleWhere((item) => item.id == 'button');
    expect(button.historyScenarios, isEmpty);
    expect(button.priority, 'medium');
  });
}
