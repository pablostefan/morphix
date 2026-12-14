import 'dart:convert';
import 'dart:io';

Future<void> main() async {
  final verifier = File.fromUri(Platform.script).parent.parent.parent.uri
      .resolve('tools/regression/verify.dart')
      .toFilePath();
  if (!File(verifier).existsSync()) {
    throw StateError('Regression verifier not found: $verifier');
  }

  final temp = await Directory.systemTemp.createTemp('morphix-regression-');
  try {
    await _verifyRegression(temp, verifier);
    await _verifyCompileFailureHasNoEvidence(temp, verifier);
    stdout.writeln('Regression integration scenarios passed.');
  } finally {
    await temp.delete(recursive: true);
  }
}

Future<void> _verifyRegression(Directory temp, String verifier) async {
  final fixture = await _createFixture(temp, 'regression', compileError: false);
  final result = await _runVerifier(fixture, verifier);
  _expect(
    result.exitCode == 0,
    'Expected regression verification to pass.\n${result.stdout}\n${result.stderr}',
  );

  final report = File('${fixture.site}/_morphix/impact/regressions.json');
  _expect(
    report.existsSync(),
    'Expected regressions.json beside support.json.',
  );
  final decoded =
      jsonDecode(await report.readAsString()) as Map<String, dynamic>;
  final regressions = decoded['regressions'] as List<dynamic>;
  final evidence = regressions.cast<Map<String, dynamic>>().where(
    (entry) => entry['issueId'] == '#107',
  );
  _expect(evidence.length == 1, 'Expected one regression record for #107.');
  final entry = evidence.single;
  _expect(
    entry['baseSha'] == fixture.baseSha,
    'Recorded base SHA did not match.',
  );
  _expect(
    entry['headSha'] == fixture.headSha,
    'Recorded head SHA did not match.',
  );
  _expect(
    entry['testPath'] == 'test/regressions/issue_107_test.dart',
    'Recorded test path did not match.',
  );
  _expect(
    entry['before'] == 'failed',
    'Base result was not recorded as failed.',
  );
  _expect(
    entry['after'] == 'passed',
    'Head result was not recorded as passed.',
  );
  _expect(entry['fixPr'] == '41', 'Fix PR was not recorded.');
}

Future<void> _verifyCompileFailureHasNoEvidence(
  Directory temp,
  String verifier,
) async {
  final fixture = await _createFixture(
    temp,
    'compile-error',
    compileError: true,
  );
  final result = await _runVerifier(fixture, verifier);
  _expect(
    result.exitCode != 0,
    'Expected a base compilation error to reject verification.',
  );

  final report = File('${fixture.site}/_morphix/impact/regressions.json');
  if (!report.existsSync()) return;
  final decoded =
      jsonDecode(await report.readAsString()) as Map<String, dynamic>;
  final regressions = decoded['regressions'] as List<dynamic>? ?? const [];
  _expect(
    !regressions.cast<Map<String, dynamic>>().any(
      (entry) => entry['issueId'] == '#107',
    ),
    'A compilation error in base must not produce regression evidence.',
  );
}

Future<_Fixture> _createFixture(
  Directory temp,
  String name, {
  required bool compileError,
}) async {
  final root = Directory('${temp.path}/$name')..createSync(recursive: true);
  await _git(root, ['init', '-q']);
  await _git(root, ['config', 'user.name', 'Regression Fixture']);
  await _git(root, ['config', 'user.email', 'regression@example.invalid']);
  await _write(root, 'pubspec.yaml', '''
name: regression_fixture
publish_to: none
environment:
  sdk: '>=3.0.0 <4.0.0'
dependencies:
  flutter:
    sdk: flutter
dev_dependencies:
  flutter_test:
    sdk: flutter
''');
  await _write(
    root,
    'lib/badge.dart',
    compileError
        ? 'String badgeLabel = ;\n'
        : "const String badgeLabel = 'old label';\n",
  );
  await _writeImpactFiles(root);
  await _git(root, ['add', 'pubspec.yaml', 'lib/badge.dart', 'site']);
  await _git(root, ['commit', '-qm', 'Create baseline']);
  final baseSha = (await _git(root, ['rev-parse', 'HEAD'])).trim();

  await _write(
    root,
    'lib/badge.dart',
    "const String badgeLabel = 'confirmed fix';\n",
  );
  await _write(root, 'test/regressions/issue_107_test.dart', '''
import 'package:flutter_test/flutter_test.dart';
import 'package:regression_fixture/badge.dart';

void main() {
  testWidgets('issue #107 badge label is fixed', (tester) async {
    expect(badgeLabel, 'confirmed fix');
  });
}
''');
  await _git(root, [
    'add',
    'lib/badge.dart',
    'test/regressions/issue_107_test.dart',
  ]);
  await _git(root, ['commit', '-qm', 'Fix issue 107 and add regression test']);
  final headSha = (await _git(root, ['rev-parse', 'HEAD'])).trim();
  final site = '${root.path}/site';
  return _Fixture(root.path, site, baseSha, headSha);
}

Future<void> _writeImpactFiles(Directory root) async {
  await _write(
    root,
    'site/_morphix/impact/index.json',
    '{"schemaVersion":1,"prs":[],"cuts":[]}\n',
  );
  await _write(root, 'site/_morphix/impact/support.json', '''
{"schemaVersion":1,"issues":[{"id":"#107","componentId":"badge","scenario":"badge label displays the confirmed copy","status":"confirmed","fixPr":"41"}]}
''');
}

Future<ProcessResult> _runVerifier(_Fixture fixture, String verifier) =>
    Process.run(Platform.resolvedExecutable, [
      verifier,
      '--site',
      fixture.site,
      '--issue',
      '#107',
      '--test',
      'test/regressions/issue_107_test.dart',
      '--base',
      fixture.baseSha,
      '--head',
      fixture.headSha,
      '--pr',
      '41',
    ], workingDirectory: fixture.root);

Future<String> _git(Directory root, List<String> args) async {
  final result = await Process.run('git', args, workingDirectory: root.path);
  _expect(
    result.exitCode == 0,
    'git ${args.join(' ')} failed: ${result.stderr}',
  );
  return result.stdout as String;
}

Future<void> _write(
  Directory root,
  String relativePath,
  String contents,
) async {
  final file = File('${root.path}/$relativePath');
  await file.parent.create(recursive: true);
  await file.writeAsString(contents);
}

void _expect(bool condition, String message) {
  if (!condition) throw StateError(message);
}

class _Fixture {
  const _Fixture(this.root, this.site, this.baseSha, this.headSha);

  final String root;
  final String site;
  final String baseSha;
  final String headSha;
}
