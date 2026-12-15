import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/agent/agent_tokens.dart';
import 'package:morphix/src/ci/ci_config.dart';
import 'package:morphix/src/ci/ci_explain.dart';
import 'package:morphix/src/ci/ci_tokens.dart';

const _tokens = '''
abstract final class DsSpacing {
  static const double md = 16;
  static const double lg = 24;
}

abstract final class DsColors {
  static const Color primary = Color(0xFF2A62FF);
}
''';

const _widget = '''
class Card extends StatelessWidget {
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(DsSpacing.md),
      child: Container(color: DsColors.primary),
    );
  }
}
''';

void _git(String dir, List<String> args) {
  final r = Process.runSync('git', args, workingDirectory: dir);
  if (r.exitCode != 0) fail('git ${args.join(' ')}: ${r.stderr}');
}

void main() {
  group('wholeFileDiff', () {
    test('checks every line of a new file', () {
      final table = parseTokenSources({'lib/tokens.dart': _tokens});
      final findings = checkLocalSources(
        [
          LocalSource.whole(
            'lib/a.dart',
            _widget
                .replaceFirst('DsSpacing.md', '17')
                .replaceFirst('DsColors.primary', 'const Color(0xFF2A62FE)'),
          ),
        ],
        table,
      );
      expect(findings.map((f) => f.line), [4, 5]);
      expect(findings.first.status, TokenFindingStatus.offScale);
      expect(findings.first.nearest?.ref, 'DsSpacing.md');
      expect(findings.last.status, TokenFindingStatus.matchesToken);
      expect(findings.last.nearest?.ref, 'DsColors.primary');
    });

    test('token references are not findings', () {
      final table = parseTokenSources({'lib/tokens.dart': _tokens});
      expect(
        checkLocalSources([LocalSource.whole('lib/a.dart', _widget)], table),
        isEmpty,
      );
    });
  });

  test('addedLinesDiff keeps only added lines, one block each', () {
    final diff = FileDiff(
      path: 'lib/a.dart',
      hunks: [
        DiffHunk(
          oldStart: 4,
          newStart: 4,
          lines: const [
            DiffLine('-', '      padding: const EdgeInsets.all(16),',
                oldLine: 4),
            DiffLine('+', '      padding: const EdgeInsets.all(18),',
                newLine: 4),
          ],
        ),
      ],
    );
    final out = addedLinesDiff(diff);
    expect(out.hunks.single.lines.map((l) => l.kind), ['+', ' ']);
    final table = parseTokenSources({'lib/tokens.dart': _tokens});
    final findings =
        checkLocalSources([LocalSource.diff(out.path, diff)], table);
    expect(findings.single.line, 4);
    expect(findings.single.value.value, 18);
  });

  group('runLocalTokenCheck (git)', () {
    late Directory repo;

    setUp(() {
      repo = Directory.systemTemp.createTempSync('morphix-tokens-');
      Directory('${repo.path}/lib').createSync();
      File('${repo.path}/lib/tokens.dart').writeAsStringSync(_tokens);
      File('${repo.path}/lib/card.dart').writeAsStringSync(_widget);
      File('${repo.path}/morphix.yaml').writeAsStringSync('version: 1\n');
      _git(repo.path, ['init', '-q', '-b', 'main']);
      _git(repo.path, ['config', 'user.email', 't@example.com']);
      _git(repo.path, ['config', 'user.name', 'T']);
      _git(repo.path, ['add', '.']);
      _git(repo.path, ['commit', '-q', '-m', 'base']);
    });

    tearDown(() => repo.deleteSync(recursive: true));

    MorphixCiConfig config() =>
        MorphixCiConfig.load('${repo.path}/morphix.yaml');

    test('clean tree has nothing to check', () {
      final report = runLocalTokenCheck(config: config());
      expect(report.status, 'ok');
      expect(report.files, isEmpty);
      expect(report.tokenCount, 3);
    });

    test('finds uncommitted edits and untracked files', () {
      File('${repo.path}/lib/card.dart').writeAsStringSync(
        _widget.replaceFirst(
            'EdgeInsets.all(DsSpacing.md)', 'EdgeInsets.all(20)'),
      );
      File('${repo.path}/lib/badge.dart').writeAsStringSync(
        'final c = Color(0xFF2A62FF);\n',
      );
      final report = runLocalTokenCheck(config: config());
      expect(report.status, 'findings');
      expect(report.files, ['lib/badge.dart', 'lib/card.dart']);
      expect(
        report.findings.map((f) => '${f.file}:${f.line}'),
        ['lib/badge.dart:1', 'lib/card.dart:4'],
      );
      expect(report.toText(), contains('lib/card.dart:4'));
      expect(report.toJson()['status'], 'findings');
    });

    test('--all checks whole files', () {
      final report = runLocalTokenCheck(
        config: config(),
        paths: ['${repo.path}/lib/card.dart'],
        all: true,
      );
      expect(report.base, isNull);
      expect(report.files, ['lib/card.dart']);
      expect(report.findings, isEmpty);
    });

    test('unknown base is an error', () {
      expect(
        () => runLocalTokenCheck(config: config(), base: 'nope'),
        throwsA(isA<Object>()),
      );
    });
  });

  test('repoRelative', () {
    expect(repoRelative('/a/b', '/a/b/c/d.dart'), 'c/d.dart');
    expect(repoRelative('/a/b', '/a/b'), '');
    expect(repoRelative('/a/b/', '/a/b/x/../y.dart'), 'y.dart');
  });
}
