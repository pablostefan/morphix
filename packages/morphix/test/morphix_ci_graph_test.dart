import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_assets.dart';
import 'package:morphix/src/ci/ci_config.dart';
import 'package:morphix/src/ci/ci_diff.dart';
import 'package:morphix/src/ci/ci_errors.dart';
import 'package:morphix/src/ci/ci_graph.dart';
import 'package:morphix/src/ci/ci_impact.dart';
import 'package:morphix/src/ci/ci_review.dart';

MorphixCiConfig _parse(String yaml) =>
    MorphixCiConfig.fromYaml(yaml, rootDir: '/repo');

Matcher _configInvalid(String key) => throwsA(
  isA<MorphixCiError>()
      .having((e) => e.code, 'code', MorphixCiCode.configInvalid)
      .having((e) => e.message, 'message', contains(key)),
);

GraphImpact _impact() => GraphImpact.fromJson({
  'schemaVersion': 1,
  'baseAvailable': true,
  'maxDepth': 3,
  'changed': [
    {
      'id': 'lib/ds_button.dart#DsButton',
      'name': 'DsButton',
      'kind': 'widget',
      'change': 'modified',
      'component': 'ds_button',
    },
  ],
  'dependents': [
    {
      'id': 'lib/ds_card.dart#DsCard',
      'name': 'DsCard',
      'kind': 'widget',
      'component': 'ds_card',
      'depth': 1,
      'path': ['DsCard', 'DsButton'],
      'via': ['ds_button'],
    },
  ],
  'globals': <Object?>[],
  'components': {
    'ds_button': {'role': 'changed', 'via': <String>[], 'path': <String>[]},
    'ds_card': {
      'role': 'dependent',
      'via': ['ds_button'],
      'path': ['DsCard', 'DsButton'],
      'depth': 1,
    },
  },
});

void main() {
  test('governance is optional and preserves the module policy', () {
    expect(_parse('title: Demo').governance, isEmpty);
    final config = _parse('''
governance:
  paths: [apps/checkout/lib]
  components: [DsButton]
  equivalents:
    ElevatedButton: DsButton
''');
    expect(config.governance, {
      'paths': ['apps/checkout/lib'],
      'components': ['DsButton'],
      'equivalents': {'ElevatedButton': 'DsButton'},
    });
  });

  group('GraphConfig', () {
    test('defaults without a block', () {
      final g = _parse('title: X\n').graph;
      expect(g.enabled, isFalse);
      expect(g.maxDepth, 3);
      expect(g.globals, isEmpty);
      expect(g.consumers, isEmpty);
      expect(g.commentMermaid, 'auto');
    });

    test('reads the keys', () {
      final g = _parse('''
graph:
  enabled: true
  max_depth: 5
  consumers:
    - apps/demo
    - packages/mobile
  globals:
    - lib/theme.dart#AppTheme
    - lib/tokens.dart#Tokens
  comment_mermaid: never
''').graph;
      expect(g.enabled, isTrue);
      expect(g.maxDepth, 5);
      expect(g.consumers, ['apps/demo', 'packages/mobile']);
      expect(g.globals, ['lib/theme.dart#AppTheme', 'lib/tokens.dart#Tokens']);
      expect(g.commentMermaid, 'never');
    });

    test('rejects invalid values naming the key', () {
      expect(
        () => _parse('graph:\n  max_depth: 0\n'),
        _configInvalid('graph.max_depth'),
      );
      expect(
        () => _parse('graph:\n  max_depth: x\n'),
        _configInvalid('graph.max_depth'),
      );
      expect(
        () => _parse('graph:\n  comment_mermaid: sometimes\n'),
        _configInvalid('graph.comment_mermaid'),
      );
      expect(
        () => _parse('graph:\n  consumers:\n    - ../outside\n'),
        _configInvalid('graph.consumers'),
      );
      expect(
        () => _parse('graph:\n  consumers:\n    - C:\\outside\n'),
        _configInvalid('graph.consumers'),
      );
    });
  });

  group('bindCatalogPreviews', () {
    late Directory tmp;

    setUp(() {
      tmp = Directory.systemTemp.createTempSync('morphix_graph_bind_');
    });

    tearDown(() => tmp.deleteSync(recursive: true));

    test('does not bind external package nodes as catalog components', () {
      final site = Directory('${tmp.path}/site')..createSync();
      final graphDir = Directory('${site.path}/$graphDirName')..createSync();
      File('${site.path}/morphix_manifest.json').writeAsStringSync(
        jsonEncode({
          'components': [
            {'id': 'button', 'previewSymbol': 'Button'},
          ],
        }),
      );
      final graph = File('${graphDir.path}/$graphFileName')
        ..writeAsStringSync(jsonEncode({
          'nodes': [
            {'id': 'Button'},
            {
              'id': 'package:apps/demo/lib/demo.dart#Button',
              'file': '../app/lib/demo.dart',
            },
          ],
        }));

      bindCatalogPreviews(graph);

      final nodes =
          (jsonDecode(graph.readAsStringSync())['nodes'] as List)
              .cast<Map<String, Object?>>();
      expect(nodes[0]['component'], 'button');
      expect(nodes[1].containsKey('component'), isFalse);
    });
  });

  group('renderGraphToolPubspec', () {
    test('uses a path dependency with a local checkout', () {
      final pubspec = renderGraphToolPubspec(localPath: '/m/morphix_graph');
      expect(pubspec, contains('name: morphix_graph_tool'));
      expect(pubspec, contains('publish_to: none'));
      expect(pubspec, contains('path: "/m/morphix_graph"'));
      expect(pubspec, isNot(contains('git:')));
    });

    test('uses a git dependency without one', () {
      final pubspec = renderGraphToolPubspec(ref: 'v1');
      expect(pubspec, contains('git:'));
      expect(pubspec, contains('url: $morphixRepoUrl'));
      expect(pubspec, contains('path: packages/morphix_graph'));
      expect(pubspec, contains('ref: v1'));
    });
  });

  group('resolveGraphDart', () {
    test('requires an absolute path for the SDK override', () {
      expect(
        () => resolveGraphDart(environment: {'MORPHIX_TOOL_DART': 'dart'}),
        throwsA(
          isA<MorphixCiError>()
              .having((e) => e.code, 'code', MorphixCiCode.graphFailed)
              .having(
                (e) => e.detail,
                'detail',
                contains('MORPHIX_TOOL_DART is a relative path'),
              ),
        ),
      );
    });

    test('names the configured SDK if it cannot be run', () {
      final temp = Directory.systemTemp.createTempSync('morphix_dart_test_');
      addTearDown(() => temp.deleteSync());
      final missing = '${temp.path}/missing/dart';
      expect(
        () => resolveGraphDart(environment: {'MORPHIX_TOOL_DART': missing}),
        throwsA(
          isA<MorphixCiError>()
              .having((e) => e.code, 'code', MorphixCiCode.graphFailed)
              .having((e) => e.detail, 'detail', contains(missing))
              .having((e) => e.detail, 'detail', contains('3.11.0')),
        ),
      );
    });
  });

  group('packageRelativePaths', () {
    test('keeps and rewrites the paths inside the package', () {
      expect(
        packageRelativePaths(
          [
            'sample_ds/lib/src/a.dart',
            'README.md',
            'sample_ds/pubspec.yaml',
          ],
          repoRoot: '/repo',
          packageRoot: '/repo/sample_ds',
        ),
        ['lib/src/a.dart', 'pubspec.yaml'],
      );
    });

    test('a package at the repository root keeps everything', () {
      expect(
        packageRelativePaths(
          ['lib/a.dart', 'README.md'],
          repoRoot: '/repo',
          packageRoot: '/repo',
        ),
        ['lib/a.dart', 'README.md'],
      );
    });
  });

  group('graphCacheKey', () {
    late Directory tmp;
    late String tool;
    late String pkg;

    String key({List<String> globals = const [], String? dartVersion}) =>
        graphCacheKey(
          toolDir: tool,
          packageRoot: pkg,
          globals: globals,
          toolDartVersion: dartVersion,
        );

    setUp(() {
      tmp = Directory.systemTemp.createTempSync('morphix_graph_key_');
      tool = '${tmp.path}/tool';
      pkg = '${tmp.path}/pkg';
      Directory(tool).createSync();
      Directory('$pkg/lib/src').createSync(recursive: true);
      File('$tool/pubspec.yaml').writeAsStringSync('name: t\n');
      File('$pkg/pubspec.lock').writeAsStringSync('lock\n');
      File('$pkg/lib/src/a.dart').writeAsStringSync('class A {}\n');
    });

    tearDown(() => tmp.deleteSync(recursive: true));

    test('changes with a lib file or the globals', () {
      final before = key();
      File('$pkg/lib/src/a.dart').writeAsStringSync('class A2 {}\n');
      expect(key(), isNot(before));
      expect(key(globals: ['X']), isNot(key()));
    });

    test('ignores files outside lib', () {
      final before = key();
      File('$pkg/README.md').writeAsStringSync('hello\n');
      Directory('$pkg/test').createSync();
      File('$pkg/test/a_test.dart').writeAsStringSync('void main() {}\n');
      expect(key(), before);
    });

    test('changes with the Dart SDK used by the isolated graph tool', () {
      expect(key(dartVersion: '3.11.0'), isNot(key(dartVersion: '3.14.0')));
    });
  });

  group('impact review axis', () {
    test('summarizes the impact', () {
      final axis = impactReviewAxis(_impact());
      expect(axis.enabled, isTrue);
      expect(axis.data, {
        'changed': 1,
        'dependents': 1,
        'global': false,
        'baseAvailable': true,
      });
    });

    test('lists the dependents of a changed component', () {
      final components = impactReviewComponents(_impact());
      expect(components['ds_button']!['dependents'], ['ds_card']);
      expect(components['ds_card'], {
        'role': 'dependent',
        'via': ['ds_button'],
        'path': ['DsCard', 'DsButton'],
        'depth': 1,
      });
    });

    test('withAxis adds the dependent component to the review', () {
      final impact = _impact();
      final review =
          buildReview(
            sha: 'abc',
            baseSha: 'def',
            visualEnabled: true,
            changes: {'ds_button': ComponentChange.modified},
            report: null,
          ).withAxis(
            'impact',
            impactReviewAxis(impact),
            components: impactReviewComponents(impact),
          );
      final json = review.toJson();
      expect((json['axes'] as Map)['impact'], containsPair('enabled', true));
      final card = (json['components'] as Map)['ds_card'] as Map;
      expect((card['impact'] as Map)['role'], 'dependent');
    });
  });

  test('the package gets neither analyzer nor morphix_graph', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final deps = RegExp(
      r'^dependencies:\n((?:[ \t].*\n|\n)*)',
      multiLine: true,
    ).firstMatch(pubspec)!.group(1)!;
    expect(deps, isNot(contains('analyzer')));
    expect(deps, isNot(contains('morphix_graph')));

    final lock = File('pubspec.lock');
    if (lock.existsSync()) {
      final text = lock.readAsStringSync();
      expect(text, isNot(contains('  analyzer:')));
      expect(text, isNot(contains('  morphix_graph:')));
    }
  });

  group('publishedImpactPath', () {
    test('points at the impact file inside the preview graph folder', () {
      expect(
        publishedImpactPath('/w/head'),
        '/w/head/morphix-graph/impact.json',
      );
    });
  });
}
