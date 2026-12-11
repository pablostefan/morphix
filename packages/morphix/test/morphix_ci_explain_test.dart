import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_diff.dart';
import 'package:morphix/src/ci/ci_explain.dart';
import 'package:morphix/src/ci/ci_impact.dart';
import 'package:morphix/src/ci/ci_report.dart';

const _path = 'packages/ds/lib/button.dart';
const _spacing = 'packages/ds/lib/tokens/ds_spacing.dart';
const _card = 'packages/ds/lib/card.dart';
const _buttonBefore = '''class DsButton {
  const DsButton({
    required this.dense,
    this.onPressed,
  });
  Widget build() => Container(
    padding: EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Color(0xFF123456),
      borderRadius: BorderRadius.circular(12),
    ),
  );
  // Base comment
}
''';

const _buttonAfter = '''class DsButton {
  const DsButton({
    this.onPressed,
  });
  Widget build() => Container(
    padding: EdgeInsets.all(24),
    decoration: BoxDecoration(
      color: Color(0xFF112233),
      borderRadius: BorderRadius.circular(28),
    ),
  );
  // Head comment
}
''';

Map<String, Object?> _component(
  String id,
  List<String> paths, {
  String? description,
  String? args,
}) => {
  'id': id,
  'sourcePaths': paths,
  'description': ?description,
  'stories': [
    {
      'id': 'primary',
      if (args != null) 'args': {'text': args},
    },
  ],
};

class _Repo {
  _Repo() : dir = Directory.systemTemp.createTempSync('morphix-explain-test-') {
    git(['init', '-q']);
  }

  final Directory dir;

  String git(List<String> args) {
    final result = Process.runSync('git', [
      '-c',
      'user.email=test@example.com',
      '-c',
      'user.name=Test',
      '-c',
      'commit.gpgsign=false',
      ...args,
    ], workingDirectory: dir.path);
    if (result.exitCode != 0) {
      throw StateError('Fixture git failed: ${result.stderr}');
    }
    return '${result.stdout}'.trim();
  }

  void write(String path, String content) {
    final file = File('${dir.path}/$path');
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(content);
  }

  String commit() {
    git(['add', '.']);
    git(['commit', '-qm', 'fixture', '--allow-empty', '--no-verify']);
    return git(['rev-parse', 'HEAD']);
  }

  void dispose() => dir.deleteSync(recursive: true);
}

Map<String, Object?> _report(
  String baseSha,
  String sha, {
  bool changed = true,
  int totalStories = 1,
}) => {
  'schemaVersion': 1,
  'headSha': sha,
  'baseSha': baseSha,
  'themes': ['light', 'dark'],
  'components': {
    'ds_button': {
      'status': changed ? 'changed' : 'unchanged',
      'maxDiffPercent': changed ? 3.2 : 0.0,
      'maxContentDiffPercent': changed ? 25.1 : 0.0,
      'totalStories': totalStories,
      'stories': {
        'primary': {
          'status': changed ? 'changed' : 'unchanged',
          'contentDiffPercent': changed ? 25.1 : 0.0,
          'variants': {
            'light': {'status': 'unchanged', 'contentDiffPercent': 0.0},
            'dark': {
              'status': changed ? 'changed' : 'unchanged',
              'contentDiffPercent': changed ? 25.1 : 0.0,
              'bbox': {'x': 1, 'y': 2, 'width': 3, 'height': 4},
              'diffImage': 'private://never-publish',
            },
          },
        },
      },
    },
  },
};

void main() {
  late _Repo repo;
  late String sha;
  late String baseSha;
  late List<Map<String, Object?>> head;
  late List<Map<String, Object?>> base;
  setUp(() {
    repo = _Repo();
    repo.write(_path, _buttonBefore);
    repo.write(
      _spacing,
      'class DsSpacing {\n  static const double lg = 12;\n}\n',
    );
    repo.write(_card, 'class DsCard {}\n');
    baseSha = repo.commit();
    repo.write(_path, _buttonAfter);
    repo.write(
      _spacing,
      'class DsSpacing {\n  static const double lg = 28;\n}\n',
    );
    sha = repo.commit();
    base = [
      _component('ds_button', [_path], args: 'old private value'),
    ];
    head = [
      _component(
        'ds_button',
        [_path],
        description: '<script>PRIVATE</script>',
        args: 'new private value',
      ),
    ];
  });
  tearDown(() => repo.dispose());

  Future<DeterministicExplanation?> explain({
    Map<String, Object?>? report,
    GraphImpact? graph,
    Map<String, ComponentChange> changes = const {
      'ds_button': ComponentChange.modified,
    },
    String? baseIdentity,
    String? headIdentity,
    String? manifestBase,
    String? manifestHead,
    List<Map<String, Object?>>? baseComponents,
    List<Map<String, Object?>>? headComponents,
    List<String> changedFiles = const [],
  }) => buildDeterministicExplanation(
    rootDir: repo.dir.path,
    sha: headIdentity ?? sha,
    baseSha: baseIdentity ?? baseSha,
    headManifestSha: manifestHead ?? sha,
    baseManifestSha: manifestBase ?? baseSha,
    head: headComponents ?? head,
    base: baseComponents ?? base,
    changes: changes,
    report: report,
    impact: graph,
    changedFiles: changedFiles,
    packageDir: 'packages/ds',
  );

  Map details(DeterministicExplanation result, [String id = 'ds_button']) =>
      (result.toJson()['components'] as Map)[id] as Map;

  test(
    'exact immutable code and per-theme pixel facts; safe artifact/comment',
    () async {
      final result = (await explain(report: _report(baseSha, sha)))!;
      final data = details(result);
      final code = data['deterministic'] as Map;
      expect(result.axis.toJson(), {
        'enabled': true,
        'mode': 'deterministic',
        'components': 1,
      });
      expect(code['coverage'], 'directSourcesOnly');
      expect(code['status'], 'available');
      expect(
        code['literals'],
        containsAll([
          containsPair('after', 'EdgeInsets.all(24)'),
          containsPair('after', 'Color(0xFF112233)'),
          containsPair('after', '28'),
          containsPair('kind', 'removedProp'),
        ]),
      );
      final visual = data['visual'] as Map;
      expect(visual['status'], 'changed');
      expect(visual['stories']['primary']['variants']['dark']['bbox'], {
        'x': 1,
        'y': 2,
        'width': 3,
        'height': 4,
      });
      expect(data['manifest'], {
        'status': 'compared',
        'changedFields': ['description'],
        'storyArgsChanged': ['primary'],
      });
      expect(data['hypotheses'], isNotEmpty);
      expect(result.components['ds_button']!.keys, isNot(contains('verdict')));
      expect(result.details.block, CommentBlock.explain);
      final body = result.details.render(8000);
      expect(body, contains('(Base): dense → (removed)'));
      expect(body, contains('dark changed (25.1% content)'));
      expect(body, contains('no visual cause or intent is established'));
      expect(body, isNot(contains('PRIVATE')));
      final tiny = result.details.render(180);
      expect(tiny.length <= 180, isTrue);
      expect(tiny, contains('more component'));
      final file = writeExplanation('${repo.dir.path}/preview', result);
      expect(file.path.endsWith('/morphix-explain/explain.json'), isTrue);
      expect(jsonDecode(file.readAsStringSync()), result.toJson());
      expect(file.readAsStringSync(), isNot(contains('private')));
      expect(file.readAsStringSync(), isNot(contains('<script>')));
      expect(file.readAsStringSync(), isNot(contains('diff --git')));
      expect(file.parent.listSync(), hasLength(1));
      expect(
        writeExplanation('${repo.dir.path}/preview', result).readAsStringSync(),
        file.readAsStringSync(),
      );
    },
  );

  test(
    'full SHA and exact manifest/report provenance; no stale claims',
    () async {
      await expectLater(
        explain(baseIdentity: 'HEAD~1'),
        throwsA(isA<StateError>()),
      );
      await expectLater(
        explain(headIdentity: sha.substring(0, 12)),
        throwsA(isA<StateError>()),
      );
      await expectLater(explain(manifestBase: sha), throwsA(isA<StateError>()));
      await expectLater(
        explain(manifestHead: baseSha),
        throwsA(isA<StateError>()),
      );
      await expectLater(
        explain(report: _report(sha, sha)),
        throwsA(isA<StateError>()),
      );
      repo.git(['checkout', '--detach', baseSha]);
      await expectLater(explain(), throwsA(isA<StateError>()));
    },
  );

  test('dirty source disables evidence (tracked and untracked)', () async {
    repo.write('packages/ds/lib/untracked.dart', 'untracked source');
    await expectLater(explain(), throwsA(isA<StateError>()));
    File('${repo.dir.path}/packages/ds/lib/untracked.dart').deleteSync();
    repo.write(_path, 'uncommitted source');
    await expectLater(explain(), throwsA(isA<StateError>()));
    repo.git(['add', _path]);
    await expectLater(explain(), throwsA(isA<StateError>()));
  });

  test('missing or non-regular paths are not considered unchanged', () async {
    const missing = 'packages/ds/lib/missing.dart';
    const folder = 'packages/ds/lib/folder.dart';
    repo.write('$folder/inside.txt', 'not a Dart file');
    baseSha = sha;
    sha = repo.commit();
    final comp = _component('ds_button', [missing, folder]);
    final result = (await explain(
      headComponents: [comp],
      baseComponents: [comp],
    ))!;
    final code = details(result)['deterministic'] as Map;
    expect(code['status'], 'unavailable');
    expect(
      code['files'],
      unorderedEquals([
        {'file': folder, 'status': 'unavailable'},
        {'file': missing, 'status': 'unavailable'},
      ]),
    );
    expect(code['hasChanges'], isFalse);
  });

  test('absent and skipped visual measurements are not unchanged', () async {
    final absent = (await explain(manifestBase: ''))!;
    expect(details(absent)['visual'], {'status': 'notMeasured'});
    final skipped = (await explain(report: {'summary': {}, 'components': {}}))!;
    expect(details(skipped)['visual'], {'status': 'notMeasured'});
    expect(
      skipped.details.render(4000),
      contains('Visual change not measured'),
    );
    final partial = (await explain(
      report: _report(baseSha, sha, changed: false, totalStories: 2),
    ))!;
    expect(details(partial)['visual']['truncated'], isTrue);
    expect(
      details(partial)['headline'],
      contains('in measured stories; coverage partial'),
    );
  });

  test('comment-only change with actual unchanged visual status', () async {
    repo.write(
      _path,
      _buttonAfter.replaceAll('Head comment', 'Another comment'),
    );
    baseSha = sha;
    sha = repo.commit();
    final result = (await explain(
      report: _report(baseSha, sha, changed: false),
    ))!;
    final data = details(result);
    expect(data['deterministic']['literals'], isEmpty);
    expect(data['deterministic']['hasStructuralChanges'], isFalse);
    expect(data['deterministic']['hasChanges'], isTrue);
    expect(
      data['headline'],
      contains('No visual change detected at the configured threshold'),
    );
    expect(data['hypotheses'], isEmpty);
  });

  test(
    'graph association uses seed IDs, not labels, and package-relative path',
    () async {
      const changedSeed = 'package:ds/tokens/ds_spacing.dart#DsSpacing.lg';
      final graph = GraphImpact(
        baseAvailable: true,
        maxDepth: 3,
        changed: const [
          ImpactChangedSymbol(
            id: changedSeed,
            name: 'DsSpacing.lg',
            kind: 'token',
            change: 'modified',
            file: 'lib/tokens/ds_spacing.dart',
          ),
        ],
        dependents: const [
          ImpactDependent(
            id: 'card',
            name: 'DsCard',
            kind: 'widget',
            depth: 1,
            component: 'ds_card',
            via: [changedSeed],
            path: ['DsCard', 'DsSpacing.lg'],
          ),
        ],
        components: const {
          'ds_card': ImpactComponent(
            role: ImpactRoles.dependent,
            via: ['DsSpacing.lg', '<img onerror=alert(1)>'],
            path: ['DsCard', 'DsSpacing.lg'],
          ),
        },
      );
      final card = _component('ds_card', [_card]);
      final result = (await explain(
        graph: graph,
        changes: {},
        headComponents: [card],
        baseComponents: [card],
      ))!;
      final data = details(result, 'ds_card');
      expect(data['impact']['via'], ['DsSpacing.lg']);
      expect(data['deterministic']['coverage'], 'graph');
      expect(
        data['deterministic']['literals'],
        contains(containsPair('file', _spacing)),
      );
      expect(
        data['deterministic']['literals'],
        contains(containsPair('after', '28')),
      );
      expect(
        result.details.render(4000),
        contains('Graph association: via DsSpacing.lg'),
      );
      expect(jsonEncode(result.toJson()), isNot(contains('<img')));
    },
  );

  test(
    'unsafe paths/ids, huge patch, and uncertain lexical context fail closed',
    () async {
      const big = 'packages/ds/lib/large.dart';
      const longString = 'packages/ds/lib/text.dart';
      const longComment = 'packages/ds/lib/comment.dart';
      String source(String marker, String value) =>
          '$marker\n${List.filled(15, '  filler').join('\n')}\n  padding: EdgeInsets.all($value),\n${marker == "'''" ? "'''" : '*/'}\n';
      baseSha = sha;
      repo.write(big, List.filled(2000, '// ${'x' * 100}').join('\n'));
      repo.write(longString, source("'''", '12'));
      repo.write(longComment, source('/*', '12'));
      baseSha = repo.commit();
      repo.write(big, List.filled(2000, '// ${'y' * 100}').join('\n'));
      repo.write(longString, source("'''", '28'));
      repo.write(longComment, source('/*', '28'));
      sha = repo.commit();
      final comp = _component('ds_button', [
        big,
        longString,
        longComment,
        '../private.dart',
        'lib/secret.dart',
        ':(glob)lib/*.dart',
        '<script>.dart',
      ]);
      final result = (await explain(
        headComponents: [
          comp,
          _component('bad@id', [_path]),
        ],
        baseComponents: [comp],
        changedFiles: [big],
      ))!;
      final code = details(result)['deterministic'] as Map;
      expect(code['status'], 'partial');
      expect(
        code['files'],
        contains(
          predicate<Map>(
            (file) => file['file'] == big && file['status'] == 'truncated',
          ),
        ),
      );
      expect(code['literals'], isEmpty);
      final payload = jsonEncode(result.toJson());
      for (final forbidden in [
        '../private',
        'lib/secret',
        'glob',
        '<script>',
        'bad@id',
      ]) {
        expect(payload, isNot(contains(forbidden)));
      }
      expect(result.details.render(4000), contains('unavailable or truncated'));
    },
  );

  test('direct imports from both exact commits include token evidence', () async {
    const oldToken = 'packages/ds/lib/tokens/old.dart';
    const transitive = 'packages/ds/lib/tokens/transitive.dart';
    repo.write('packages/ds/pubspec.yaml', 'name: ds\n');
    repo.write(_path, "import 'tokens/old.dart';\n$_buttonBefore");
    repo.write(
      oldToken,
      "import 'transitive.dart';\nclass Old { static const double lg = 12; }\n",
    );
    repo.write(transitive, 'class Hidden { static const double lg = 12; }\n');
    baseSha = repo.commit();
    repo.write(
      _path,
      "import 'package:ds/tokens/ds_spacing.dart' as spacing;\n$_buttonAfter",
    );
    repo.write(
      oldToken,
      "import 'transitive.dart';\nclass Old { static const double lg = 32; }\n",
    );
    repo.write(transitive, 'class Hidden { static const double lg = 32; }\n');
    repo.write(
      _spacing,
      'class DsSpacing {\n  static const double lg = 44;\n}\n',
    );
    sha = repo.commit();
    final result = (await explain(report: _report(baseSha, sha)))!;
    final code = details(result)['deterministic'] as Map;
    expect(code['coverage'], 'directSourcesAndImports');
    expect(
      code['files'],
      containsAll([
        predicate<Map>(
          (file) => file['file'] == oldToken && file['status'] == 'changed',
        ),
        predicate<Map>(
          (file) => file['file'] == _spacing && file['status'] == 'changed',
        ),
      ]),
    );
    expect(code['literals'], contains(containsPair('file', _spacing)));
    expect(jsonEncode(result.toJson()), isNot(contains(transitive)));
    expect(
      result.details.render(8000),
      contains('direct local import associations (partial coverage)'),
    );
  });

  test(
    'directive scanning ignores comments, bodies and unsafe imports',
    () async {
      const ignored = 'packages/ds/lib/ignored.dart';
      const escaped = 'outside.dart';
      const link = 'packages/ds/lib/link.dart';
      repo.write('packages/ds/pubspec.yaml', 'name: ds\n');
      repo.write(ignored, 'class Ignored {}\n');
      repo.write(escaped, 'class Outside {}\n');
      Link('${repo.dir.path}/$link').createSync(ignored);
      repo.write(_path, """
// import 'ignored.dart';
/* /* nested */ import 'ignored.dart'; */
import 'dart:core';
import 'package:external/private.dart';
import 'https://external.example/private.dart';
import '../../../outside.dart';
import 'link.dart';
import 'tokens/ds_spacing.dart';
const sample = "import 'ignored.dart';";
const multiline = '''
import 'ignored.dart';
''';
""");
      baseSha = repo.commit();
      repo.write(
        _spacing,
        'class DsSpacing {\n  static const double lg = 44;\n}\n',
      );
      sha = repo.commit();
      final result = (await explain())!;
      final code = details(result)['deterministic'] as Map;
      expect(code['coverage'], 'directSourcesAndImports');
      expect(code['status'], 'partial');
      expect(code['literals'], contains(containsPair('file', _spacing)));
      final payload = jsonEncode(result.toJson());
      for (final forbidden in [
        ignored,
        escaped,
        link,
        'external',
        'multiline',
      ]) {
        expect(payload, isNot(contains(forbidden)));
      }
    },
  );

  test(
    'oversized import source and unsupported directives mark evidence partial',
    () async {
      const huge = 'packages/ds/lib/huge.dart';
      repo.write(
        huge,
        "import 'tokens/ds_spacing.dart';\n// ${'x' * (70 * 1024)}",
      );
      repo.write(
        _path,
        "import 'tokens/ds_spacing.dart' if (dart.library.io) 'ignored.dart';\n$_buttonAfter",
      );
      baseSha = repo.commit();
      repo.write(
        _spacing,
        'class DsSpacing {\n  static const double lg = 44;\n}\n',
      );
      sha = repo.commit();
      final comp = _component('ds_button', [_path, huge]);
      final result = (await explain(
        headComponents: [comp],
        baseComponents: [comp],
      ))!;
      final code = details(result)['deterministic'] as Map;
      expect(code['coverage'], 'directSourcesOnly');
      expect(code['status'], 'partial');
      expect(code['truncated'], isTrue);
      expect(jsonEncode(result.toJson()), isNot(contains(_spacing)));
    },
  );

  test('no candidates yields no artifact or Git acquisition', () async {
    expect(await explain(changes: {}, headIdentity: 'bad'), isNull);
  });
}
