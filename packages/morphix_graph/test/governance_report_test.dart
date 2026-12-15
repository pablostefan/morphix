import 'dart:io';

import 'package:morphix_graph/src/governance_report.dart';
import 'package:test/test.dart';

void main() {
  late Directory root;
  late File page;
  final policy = {
    'paths': ['checkout'],
    'components': ['DsButton', 'DsCard'],
    'equivalents': {'ElevatedButton': 'DsButton'},
  };
  setUp(() {
    root = Directory.systemTemp.createTempSync('governance_report');
    page = File('${root.path}/checkout/page.dart')
      ..createSync(recursive: true)
      ..writeAsStringSync('final button = ElevatedButton();');
  });
  tearDown(() => root.deleteSync(recursive: true));

  Map<String, dynamic> report({
    Object? base,
    String scope = 'shop',
    Object? config,
  }) => governanceReport(
    root: root,
    policy: config ?? policy,
    scope: scope,
    label: base == null ? 'rc1' : 'rc2',
    base: base,
  );

  test('team assignments must match paths and remain stable', () {
    final base = report(
      config: {
        ...policy,
        'teams': {'checkout': 'Shop'},
      },
    );
    for (final teams in [
      {'unknown': 'Shop'},
      {'checkout': ''},
      {'checkout': ' Shop'},
    ]) {
      expect(
        () => report(config: {...policy, 'teams': teams}),
        throwsFormatException,
      );
    }
    expect(
      () => report(
        base: base,
        config: {
          ...policy,
          'teams': {'checkout': 'Other'},
        },
      ),
      throwsFormatException,
    );
    expect(
      report()['policyHash'],
      report(config: {...policy, 'deprecated': false})['policyHash'],
    );
  });

  test('compares adoption with the same policy regardless of list order', () {
    final base = report();
    expect(base['modules'].single.containsKey('delta'), isFalse);
    page.writeAsStringSync('final button = DsButton();');
    final current = report(
      base: base,
      config: {
        ...policy,
        'components': ['DsCard', 'DsButton'],
      },
    );
    expect(current['baseLabel'], 'rc1');
    expect(current['modules'].single['delta'], {'usages': 1, 'candidates': -1});
  });

  test('rejects an incomplete baseline, changed scope or changed policy', () {
    final base = report();
    expect(() => report(base: {...base, 'modules': []}), throwsFormatException);
    expect(() => report(base: base, scope: 'other'), throwsFormatException);
    expect(
      () => report(
        base: base,
        config: {
          ...policy,
          'exclude': ['generated'],
        },
      ),
      throwsFormatException,
    );
  });

  test('rejects an ambiguous mapping or an unknown DS replacement', () {
    for (final mapping in [
      {'DsCard': 'DsButton'},
      {'Other': 'Missing'},
    ]) {
      expect(
        () => report(config: {...policy, 'equivalents': mapping}),
        throwsFormatException,
      );
    }
  });
}
