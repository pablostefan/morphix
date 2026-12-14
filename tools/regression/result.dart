import 'dart:convert';

// Flutter wraps widget assertion failures as generic runner errors. Require
// the framework diagnostic AND a completed runner event for the same test.
String verifyResult(
  String output,
  int exitCode,
  String path, {
  required bool before,
}) {
  Never reject() => throw FormatException(
    'Expected one ${before ? "failing assertion" : "passing test"} in $path',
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
      reject();
  } else if (errors.isNotEmpty || tests.single['result'] != 'success') {
    reject();
  }
  return starts.single['name'] as String;
}
