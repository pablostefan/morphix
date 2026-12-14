import 'dart:convert';
import 'dart:io';

import 'result.dart';

Future<String> run(String command, List<String> args, {String? cwd}) async {
  final result = await Process.run(command, args, workingDirectory: cwd);
  if (result.exitCode != 0) {
    throw ProcessException(
      command,
      args,
      result.stderr.toString(),
      result.exitCode,
    );
  }
  return result.stdout.toString().trim();
}

Future<String> exercise(
  Directory temp,
  String sha,
  String prefix,
  String path, {
  required bool before,
}) async {
  final root = temp.createTempSync('tree');
  final archive = '${root.path}.tar';
  await run('git', [
    'archive',
    '--format=tar',
    '--output=$archive',
    sha,
  ], cwd: await run('git', ['rev-parse', '--show-toplevel']));
  await run('tar', ['-xf', archive, '-C', root.path]);
  final cwd = '${root.path}/$prefix';
  final test = File('$cwd$path');
  var current = root.path;
  for (final segment in '$prefix$path'.split('/')) {
    current = '$current/$segment';
    if (FileSystemEntity.isLinkSync(current)) {
      throw const FormatException('Linked test path');
    }
  }
  final source = File('${temp.path}/source.dart');
  if (before) {
    test.parent.createSync(recursive: true);
    source.copySync(test.path);
  } else {
    test.copySync(source.path);
  }
  await run('flutter', ['pub', 'get'], cwd: cwd);
  final result = await Process.run('flutter', [
    'test',
    '--no-pub',
    '--machine',
    path,
  ], workingDirectory: cwd);
  if (test.readAsStringSync() != source.readAsStringSync()) {
    throw const FormatException('Test changed during execution');
  }
  return verifyResult(
    result.stdout as String,
    result.exitCode,
    path,
    before: before,
  );
}

Future<void> verify(List<String> args) async {
  const allowed = {'--site', '--issue', '--test', '--base', '--head', '--pr'};
  final options = <String, String>{};
  for (var i = 0; i < args.length; i += 2) {
    if (!allowed.contains(args[i]) ||
        options.containsKey(args[i]) ||
        i + 1 >= args.length) {
      throw const FormatException(
        'Expected --site --issue --test --base --head --pr',
      );
    }
    options[args[i]] = args[i + 1];
  }
  String get(String key) {
    final value = options[key];
    if (value == null || value.trim().isEmpty)
      throw FormatException('Missing $key');
    return value;
  }

  final base = get('--base'),
      head = get('--head'),
      path = get('--test'),
      id = get('--issue');
  final sha = RegExp(r'^[a-f0-9]{40}$');
  if (!sha.hasMatch(base) ||
      !sha.hasMatch(head) ||
      base == head ||
      !RegExp(r'^test/(?:[a-zA-Z0-9_-]+/)*[a-zA-Z0-9_-]+_test\.dart$')
          .hasMatch(path)) {
    throw const FormatException(
      'Expected distinct full commit hashes and a test/..._test.dart file',
    );
  }
  final site = Directory(get('--site'));
  final impact = Directory('${site.path}/_morphix/impact');
  final file = File('${impact.path}/regressions.json');
  for (final part in [
    site,
    impact.parent,
    impact,
    file,
    File('${impact.path}/index.json'),
    File('${impact.path}/support.json'),
  ]) {
    if (FileSystemEntity.isLinkSync(part.path))
      throw const FormatException('Linked site path');
  }
  Map read(String name) {
    final data = jsonDecode(
      File('${impact.path}/$name.json').readAsStringSync(),
    );
    if (data is! Map ||
        data['schemaVersion'] != 1 ||
        (data.containsKey('teamScope') && data['teamScope'] is! String))
      throw FormatException('Invalid $name');
    return data;
  }

  final index = read('index'), support = read('support');
  final scope = index['teamScope'];
  if (index['prs'] is! List ||
      index['cuts'] is! List ||
      support['teamScope'] != scope ||
      support['issues'] is! List) {
    throw const FormatException('Invalid index or support scope');
  }
  final matches = (support['issues'] as List)
      .cast<Map>()
      .where((e) => e['id'] == id)
      .toList();
  if (matches.length != 1)
    throw const FormatException('Expected one matching issue');
  final issue = matches.single;
  final pr = issue['fixPr'];
  if (issue['status'] != 'confirmed' ||
      pr is! String ||
      !RegExp(r'^[1-9][0-9]*$').hasMatch(pr) ||
      pr != get('--pr') ||
      ['componentId', 'scenario'].any(
        (k) => issue[k] is! String || (issue[k] as String).trim().isEmpty,
      )) {
    throw const FormatException(
      'Expected confirmed issue with matching fix PR',
    );
  }
  final records = <Map>[];
  // Avoid publishing over another verification started against the same site.
  final original = file.existsSync() ? file.readAsStringSync() : null;
  if (original != null) {
    final previous = read('regressions');
    if (previous['teamScope'] != scope || previous['regressions'] is! List)
      throw const FormatException('Invalid regressions or scope');
    records.addAll(
      (previous['regressions'] as List).cast<Map>().where(
        (e) => e['issueId'] != id,
      ),
    );
  }
  await run('git', ['merge-base', '--is-ancestor', base, head]);
  final prefix = await run('git', ['rev-parse', '--show-prefix']);
  final temp = Directory.systemTemp.createTempSync('morphix-regression-');
  try {
    final after = await exercise(temp, head, prefix, path, before: false);
    final before = await exercise(temp, base, prefix, path, before: true);
    if (before != after) throw const FormatException('Different test names');
  } finally {
    temp.deleteSync(recursive: true);
  }
  records.add({
    'issueId': id,
    'componentId': issue['componentId'],
    'scenario': issue['scenario'],
    'fixPr': pr,
    'testPath': path,
    'baseSha': base,
    'headSha': head,
    'before': 'failed',
    'after': 'passed',
  });
  final output = {
    'schemaVersion': 1,
    if (scope != null) 'teamScope': scope,
    'regressions': records,
  };
  if ((file.existsSync() ? file.readAsStringSync() : null) != original) {
    throw const FileSystemException(
      'Evidence changed during verification. Retry on the updated site.',
    );
  }
  final staging = impact.createTempSync('.verification-');
  try {
    File('${staging.path}/result')
      ..writeAsStringSync(
        '${const JsonEncoder.withIndent("  ").convert(output)}\n',
      )
      ..renameSync(file.path);
  } finally {
    staging.deleteSync(recursive: true);
  }
  stdout.writeln('Verified $path ($base -> $head)');
}

/// Exit code 1: the regression was not proven (the test or fix is wrong, or
/// the base does not fail on an expectation). Exit code 2: the run could not
/// be trusted (invalid input, site, build or infrastructure). Neither writes
/// evidence.
Future<void> main(List<String> args) async {
  try {
    await verify(args);
  } catch (e) {
    final code = e is RegressionRejection ? e.code : 'infra-or-input';
    final text = e is FormatException ? e.message : '$e';
    stderr.writeln('Regression verification failed [$code]: $text');
    final summary = Platform.environment['GITHUB_STEP_SUMMARY'];
    if (summary != null && summary.isNotEmpty) {
      File(summary).writeAsStringSync(
        '### Morphix regression not recorded\n\n'
        '- Reason: `$code`\n- Details: ${text.replaceAll('\n', ' ')}\n\n'
        'No evidence was written. A build or infrastructure failure is never '
        'recorded as a proven regression.\n',
        mode: FileMode.append,
      );
    }
    exitCode = e is RegressionRejection && code != 'compile-or-infra' ? 1 : 2;
  }
}
