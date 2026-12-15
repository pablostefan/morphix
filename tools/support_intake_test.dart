import 'dart:convert';
import 'dart:io';

Future<void> main() async {
  final repository = Directory.current.absolute;
  final script = File(
    '${repository.path}/plugins/morphix/skills/morphix-support/scripts/draft.dart',
  );
  if (!script.existsSync()) {
    fail('Support intake script not found: ${script.path}');
  }

  final consumer = await Directory.systemTemp.createTemp(
    'morphix-support-consumer-',
  );
  try {
    await File('${consumer.path}/pubspec.yaml').writeAsString(
      'name: support_intake_fixture\n\n'
      'environment:\n'
      '  sdk: ">=3.0.0 <4.0.0"\n',
    );

    await _testRequiredFields(script, consumer);
    await _testReproducibleFalseAndFigmaUrl(script, consumer);
    await _testUntrustedFigmaHost(script, consumer);
    await _testLocalVersions(script, consumer);
  } finally {
    await consumer.delete(recursive: true);
  }

  stdout.writeln('Support intake tests passed.');
}

Future<void> _testRequiredFields(File script, Directory consumer) async {
  final result = await _draft(script, consumer, const {});
  _expect(result['ready'] == false, 'Empty intake must not be ready.');
  _expect(
    _stringSet(result['missing'])
        .containsAll({'component', 'problem', 'expected', 'steps'}),
    'Missing fields must identify all required intake fields.',
  );
  _expect(result['body'] is String, 'Result body must be a string.');
  _expect(result['warnings'] is List, 'Warnings must be a list.');
}

Future<void> _testReproducibleFalseAndFigmaUrl(
  File script,
  Directory consumer,
) async {
  final result = await _draft(script, consumer, {
    ..._validIntake,
    'reproducible': false,
    'figma': 'https://www.figma.com/design/abc/Test?node-id=1-2&t=private',
  });

  _expect(
    result['ready'] == true,
    'Valid intake without repro steps is ready.',
  );
  _expect(
    _stringSet(result['missing']).isEmpty,
    'Valid intake has no missing fields.',
  );
  final body = result['body'];
  _expect(
    body is String && body.isNotEmpty,
    'Ready intake must produce a body.',
  );
  _expect(body.contains('PrimaryButton'), 'Body must include the component.');
  _expect(!body.contains('private'), 'Drop sharing parameters.');
  _expect(body.contains('node-id=1-2'), 'Body must include a valid Figma URL.');
  _expect(
    (result['warnings'] as List).isEmpty,
    'Valid Figma URL has no warning.',
  );
}

Future<void> _testUntrustedFigmaHost(File script, Directory consumer) async {
  final result = await _draft(script, consumer, {
    ..._validIntake,
    'reproducible': false,
    'figma': 'https://www.figma.com.attacker.invalid/design/abc/Test',
  });

  _expect(
    result['ready'] == true,
    'Untrusted optional Figma URL must not block.',
  );
  _expect(
    (result['warnings'] as List).isNotEmpty,
    'Untrusted Figma URL must produce a warning.',
  );
  final body = result['body'];
  _expect(
    body is String && !body.contains('attacker.invalid'),
    'Untrusted Figma URL must be omitted from the body.',
  );
}

Future<void> _testLocalVersions(File script, Directory consumer) async {
  final dir = await Directory('${consumer.path}/.dart_tool').create();
  await File('${dir.path}/package_config.json').writeAsString(
    '{"generatorVersion":"3.5.3","flutterVersion":"3.24.3","flutterRoot":"private"}',
  );
  await File('${dir.path}/package_graph.json').writeAsString(
    '{"packages":[{"name":"private","version":"1.0.0"},{"name":"example_ui","version":"2.1.0"}]}',
  );
  final input = {
    ..._validIntake,
    'steps': 'Disable',
    'dsPackage': 'example_ui',
  };
  final result = await _draft(script, consumer, input);
  final body = result['body'] as String;
  _expect(
    result['ready'] == true && !body.contains('Figma'),
    'Figma is optional.',
  );
  _expect(
    body.contains('Flutter 3.24.3') &&
        body.contains('Dart 3.5.3') &&
        body.contains('example_ui 2.1.0') &&
        !body.contains('private'),
    'Only include selected versions.',
  );
  final malformed = await _draft(script, consumer, {
    ...input,
    'figma': 'https://figma.com/design/abc/Test?node-id=%FF',
  });
  _expect(
    malformed['ready'] == true && (malformed['warnings'] as List).isNotEmpty,
    'Malformed optional URL must not block the draft.',
  );
}

const _validIntake = <String, Object>{
  'component': 'PrimaryButton',
  'problem': 'The disabled state is difficult to distinguish.',
  'expected': 'The disabled state should use the muted design token.',
};

Future<Map<String, dynamic>> _draft(
  File script,
  Directory consumer,
  Map<String, Object?> input,
) async {
  final process = await Process.start('dart', [
    script.path,
  ], workingDirectory: consumer.path);
  process.stdin.write(jsonEncode(input));
  await process.stdin.close();

  final outputs = await Future.wait([
    process.stdout.transform(utf8.decoder).join(),
    process.stderr.transform(utf8.decoder).join(),
    process.exitCode,
  ]);
  final stdoutText = outputs[0] as String;
  final stderrText = outputs[1] as String;
  final exitCode = outputs[2] as int;
  _expect(
    exitCode == 0,
    'Draft script exited with $exitCode. stderr: $stderrText',
  );

  final decoded = jsonDecode(stdoutText);
  _expect(
    decoded is Map<String, dynamic>,
    'Draft script must return a JSON object.',
  );
  final result = decoded as Map<String, dynamic>;
  _expect(result['missing'] is List, 'Result missing must be a list.');
  _expect(result['ready'] is bool, 'Result ready must be a boolean.');
  _expect(result['warnings'] is List, 'Result warnings must be a list.');
  return result;
}

Set<String> _stringSet(Object? value) {
  _expect(value is List, 'Expected a list of strings.');
  return (value as List).whereType<String>().toSet();
}

void _expect(bool condition, String message) {
  if (!condition) fail(message);
}

Never fail(String message) => throw StateError(message);
