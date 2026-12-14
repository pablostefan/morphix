import 'dart:convert';

/// A rejected verification with a stable [code] so maintainers can tell an
/// unproven regression from a build or infrastructure problem.
///
/// Codes: `compile-or-infra` (no runnable test was reported), `skipped`,
/// `passed-on-base` (the test does not reproduce the defect),
/// `failed-on-head` (the fix does not satisfy the test), `not-an-assertion`
/// (the base failed for a reason other than an expectation) and
/// `inconsistent-output`.
class RegressionRejection extends FormatException {
  const RegressionRejection(this.code, String message) : super(message);

  final String code;
}

// Flutter wraps widget assertion failures as generic runner errors. Require
// the framework diagnostic AND a completed runner event for the same test.
String verifyResult(
  String output,
  int exitCode,
  String path, {
  required bool before,
}) {
  Never reject([String code = 'inconsistent-output', String? detail]) =>
      throw RegressionRejection(
        code,
        detail ??
            'Expected one ${before ? "failing assertion" : "passing test"} '
                'in $path',
      );
  final events = <Map>[];
  for (final line in const LineSplitter().convert(output)) {
    if (!line.startsWith('{')) continue;
    final event = jsonDecode(line);
    if (event is Map) events.add(event);
  }
  List<Map> of(String type) => events.where((e) => e['type'] == type).toList();
  final done = of('done');
  final tests = of('testDone').where((e) => e['hidden'] == false).toList();
  final side = before ? 'base' : 'head';
  if (tests.isEmpty) {
    reject(
      'compile-or-infra',
      'No test ran on $side for $path (compile error, missing file or '
          'infrastructure failure). This is not evidence of a regression.',
    );
  }
  if (tests.length == 1 && tests.single['skipped'] == true) {
    reject('skipped', 'The test was skipped on $side in $path.');
  }
  if (tests.length == 1 && tests.single['skipped'] == false) {
    final result = tests.single['result'];
    if (before && result == 'success') {
      reject(
        'passed-on-base',
        'The test passed on the base commit, so it does not reproduce the '
            'defect in $path.',
      );
    }
    if (!before && result != 'success') {
      reject(
        'failed-on-head',
        'The test did not pass on the fixed commit in $path.',
      );
    }
  }
  if (done.length != 1 ||
      done.single['success'] != !before ||
      exitCode != (before ? 1 : 0) ||
      tests.length != 1 ||
      tests.single['skipped'] != false)
    reject();
  final id = tests.single['testID'];
  final starts = of('testStart')
      .map((e) => e['test'])
      .whereType<Map>()
      .where((test) => test['id'] == id)
      .toList();
  if (id is! int ||
      starts.length != 1 ||
      starts.single['name'] is! String ||
      !(starts.single['root_url'] ?? starts.single['url'] ?? '')
          .toString()
          .endsWith('/$path'))
    reject();
  final errors = of('error');
  if (before) {
    final diagnostics = of('print')
        .where((e) => e['testID'] == id)
        .map((e) => e['message'])
        .whereType<String>()
        .where((s) => s.contains('EXCEPTION CAUGHT BY FLUTTER TEST FRAMEWORK'))
        .toList();
    if (errors.length != 1 ||
        errors.single['testID'] != id ||
        tests.single['result'] != 'error' ||
        diagnostics.length != 1 ||
        !diagnostics.single.contains(
          'The following TestFailure was thrown running a test:',
        ) ||
        !diagnostics.single.contains('Expected:') ||
        !diagnostics.single.contains('/$path line '))
      reject(
        'not-an-assertion',
        'The base failed in $path, but not with a Flutter expectation '
            'failure (exception, timeout or build error).',
      );
  } else if (errors.isNotEmpty || tests.single['result'] != 'success') {
    reject();
  }
  return starts.single['name'] as String;
}
