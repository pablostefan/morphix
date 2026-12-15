import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_config.dart';
import 'package:morphix/src/ci/ci_errors.dart';
import 'package:morphix/src/ci/ci_preview_report.dart';
import 'package:morphix_catalog/governance_report.dart';

void main() {
  test('normalizes YAML booleans and keeps consumers for standalone governance',
      () {
    for (final flag in [true, false, 'invalid']) {
      final config = MorphixCiConfig.fromYaml('''
graph:
  consumers: [apps/checkout]
governance:
  deprecated: $flag
  teams:
    apps/checkout/lib: Checkout
''', rootDir: '.');
      expect(config.governance['deprecated'], flag);
      expect(config.governance['teams'], {'apps/checkout/lib': 'Checkout'});
      expect(config.graph.consumers, ['apps/checkout']);
    }
  });

  test('requires stable team and verified deprecated counts across releases',
      () {
    final module = <String, dynamic>{
      'path': 'lib',
      'team': 'Shop',
      'files': 1,
      'usages': 1,
      'candidates': 0,
      'deprecated': 1
    };
    final finding = {
      'file': 'lib/a.dart',
      'module': 'lib',
      'line': 1,
      'column': 5,
      'rule': 'deprecated',
      'value': 'Ds.old'
    };
    final first = {
      'schemaVersion': 1,
      'label': 'rc1',
      'scope': '',
      'policyHash': 'a' * 64,
      'modules': [module],
      'findings': [finding]
    };
    final current = {
      ...module,
      'delta': {'usages': 0, 'candidates': 0}
    };
    bool valid() => isGovernanceBundle({
          'schemaVersion': 1,
          'reports': [
            first,
            {
              ...first,
              'label': 'rc2',
              'baseLabel': 'rc1',
              'modules': [current]
            }
          ]
        });
    expect(valid(), isTrue);
    finding['value'] = 'a.b.c';
    expect(valid(), isFalse);
    finding['value'] = 'Ds';
    expect(valid(), isTrue);
    current['team'] = 'Other';
    expect(valid(), isFalse);
    current['team'] = 'Shop';
    current['deprecated'] = 0;
    expect(valid(), isFalse);
    current.remove('deprecated');
    expect(valid(), isFalse);
  });

  test('publishes a consecutive series only with matching counts and policy',
      () {
    final dir = Directory.systemTemp.createTempSync('gov-history');
    addTearDown(() => dir.deleteSync(recursive: true));
    final input = File('${dir.path}/history.json');
    final target = File('${dir.path}/morphix-governance/governance.json');
    final module = {'path': 'lib', 'files': 1, 'usages': 2, 'candidates': 0};
    final first = {
      'schemaVersion': 1,
      'policyHash': 'a' * 64,
      'scope': '',
      'label': 'rc1',
      'modules': [module],
      'findings': []
    };
    final next = {
      ...first,
      'baseLabel': 'rc1',
      'label': 'rc2',
      'modules': [
        {
          ...module,
          'usages': 1,
          'delta': {'usages': -1, 'candidates': 0}
        }
      ]
    };
    void publish(Map changes) {
      input.writeAsStringSync(jsonEncode({
        'schemaVersion': 1,
        'reports': [
          first,
          {...next, ...changes}
        ]
      }));
      publishPreviewReport(
          sourcePath: input.path,
          dest: dir,
          limit: maxGovernanceBytes,
          validate: isGovernanceBundle,
          relativePath: 'morphix-governance/governance.json',
          error: MorphixCiCode.governanceInvalid);
    }

    publish({});
    expect(target.readAsStringSync(), input.readAsStringSync());
    target.deleteSync();
    for (final invalid in [
      {'label': 'rc1'},
      {'baseLabel': 'rc0'},
      {'policyHash': 'b' * 64},
      {'source': 'private'},
      {'scope': 'other'},
      {
        'modules': [
          {
            ...module,
            'delta': {'usages': 1, 'candidates': 0}
          }
        ]
      },
      {
        'modules': [
          {
            ...module,
            'candidates': 1,
            'delta': {'usages': 0, 'candidates': 1}
          }
        ]
      },
      {
        'findings': [
          {'file': '../other.dart'}
        ]
      },
    ]) {
      expect(() => publish(invalid), throwsA(isA<MorphixCiError>()));
      expect(target.existsSync(), isFalse);
    }
  });
}
