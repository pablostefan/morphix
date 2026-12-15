import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_config.dart';
import 'package:morphix/src/ci/ci_errors.dart';
import 'package:morphix/src/ci/ci_governance_alerts.dart';
import 'package:morphix/src/ci/ci_process.dart';
import 'package:morphix_catalog/governance_report.dart';

void main() {
  Map<String, Object?> finding(int line) => {
        'module': 'lib',
        'file': 'lib/a.dart',
        'line': line,
        'column': 5,
        'rule': 'color',
        'value': 'Color',
      };
  final module = {
    'path': 'lib',
    'team': 'Checkout',
    'files': 1,
    'usages': 0,
    'candidates': 0
  };
  final base = {
    'schemaVersion': 1,
    'label': 'base',
    'policyHash': 'a' * 64,
    'scope': '',
    'modules': [module],
    'findings': [finding(10), finding(20)]
  };
  final head = {
    ...base,
    'label': 'head',
    'baseLabel': 'base',
    'modules': [
      {
        ...module,
        'delta': {'usages': 0, 'candidates': 0}
      }
    ],
    'findings': [finding(11), finding(14), finding(20)]
  };
  final bundle = {
    'schemaVersion': 1,
    'reports': [base, head]
  };
  test('missing depreciation scan never sends false new findings', () {
    final current = {
      ...head,
      'modules': [
        {...module, 'deprecated': 1}
      ],
      'findings': [
        {...finding(12), 'rule': 'deprecated', 'value': 'Ds.old'}
      ],
    };
    final comparison = {
      ...bundle,
      'reports': [base, current]
    };
    expect(isGovernanceBundle(comparison), isFalse);
    final alerts = GovernanceAlerts.compare(
        comparison, 'base', 'head', '', ['deprecated'])!;
    expect(alerts.byTeam, isEmpty);
    expect(alerts.note, contains('indisponível'));
    expect(alerts.note, isNot(contains('novos achados')));
  });

  test('preserves exact duplicates and absorbs shifted positions', () {
    expect(introducedGovernanceFindings(base, head), [finding(14)]);
    expect(introducedGovernanceFindings(head, base), isEmpty);
    expect(
        introducedGovernanceFindings(base, {
          ...head,
          'findings': [finding(1), finding(2)]
        }),
        isEmpty);
  });
  test('only selected rules for the latest pair are summarized', () {
    final config = MorphixCiConfig.fromYaml(
        'governance_alerts: [color, spacing]',
        rootDir: '.');
    final alerts = GovernanceAlerts.compare(
        bundle, 'base', 'head', '', config.governanceAlerts)!;
    expect(alerts.byTeam.keys, ['Checkout']);
    expect(alerts.note, contains('lib/a.dart:14:5'));
    expect(alerts.note, isNot(contains('a.dart:20')));
    expect(
        GovernanceAlerts.compare(bundle, 'base', 'head', '', ['style'])!.note,
        isNull);
    expect(GovernanceAlerts.compare(bundle, 'older', 'head', '', ['color']),
        isNull);
    expect(GovernanceAlerts.compare(bundle, 'base', 'head', 'other', ['color']),
        isNull);
  });
  test('PR publication rejects stale labels, other scopes and extra reports',
      () {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final source = File('${dir.path}/input.json')
      ..writeAsStringSync(jsonEncode(bundle));
    final target = File('${dir.path}/morphix-governance/pr.json');
    void publish(String previous, String current, String scope) {
      publishGovernancePr(
          dest: dir,
          sourcePath: source.path,
          base: previous,
          head: current,
          scope: scope);
    }

    for (final args in [
      ('old', 'head', ''),
      ('base', 'old', ''),
      ('base', 'head', 'other')
    ]) {
      expect(() => publish(args.$1, args.$2, args.$3),
          throwsA(isA<MorphixCiError>()));
    }
    expect(target.existsSync(), isFalse);
    publish('base', 'head', '');
    expect(jsonDecode(target.readAsStringSync()), bundle);
    source.writeAsStringSync(jsonEncode({
      ...bundle,
      'reports': [
        base,
        head,
        {...head, 'baseLabel': 'head', 'label': 'next'}
      ]
    }));
    expect(() => publish('head', 'next', ''), throwsA(isA<MorphixCiError>()));
  });
  test('protected routes do not expose webhook names or values to children',
      () {
    const key = 'MORPHIX_GOVERNANCE_ROUTES';
    final routes = governanceRoutes(
        {key: '{"Checkout":{"teams":["TEST_HOOK","TEST_HOOK"]}}'});
    expect(routes['Checkout']!['teams'], ['TEST_HOOK']);
    expect(childProcessEnvironment(null)![key], '');
    expect(childProcessEnvironment(null)!['TEST_HOOK'], '');
    expect(
        governanceRoutes(
            {key: '{"Checkout":{"teams":["https://example.com"]}}'}),
        isEmpty);
  });
}
