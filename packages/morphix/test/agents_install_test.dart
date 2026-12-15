import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  if (Platform.isWindows) return;

  Future<ProcessResult> cli(List<String> args) => Process.run(
        'dart',
        ['run', 'bin/morphix.dart', 'agents', ...args],
      );

  test('help is successful and invalid client is rejected', () async {
    final help = await cli(['install', '--help']);
    expect(help.exitCode, 0, reason: '${help.stderr}');
    expect(help.stdout, contains('agents install'));

    final invalid = await cli([
      'install',
      '--client',
      'unknown',
      '--project',
      Directory.systemTemp.path,
    ]);
    expect(invalid.exitCode, 64, reason: '${invalid.stderr}');
  });

  test(
      'OpenCode handles spaces and force preserves config while replacing skills',
      () async {
    final parent = await Directory.systemTemp.createTemp('morphix agents ');
    addTearDown(() => parent.delete(recursive: true));
    final project = Directory(p.join(parent.path, 'design system'))
      ..createSync();
    final config = File(p.join(project.path, 'opencode.json'))
      ..writeAsStringSync('{"existing":true}\n');
    final configBefore = config.readAsBytesSync();
    final skill = Directory(p.join(project.path, '.opencode/skills/morphix'))
      ..createSync(recursive: true);
    File(p.join(skill.path, 'SKILL.md')).writeAsStringSync('old skill');

    final first = await cli([
      'install',
      '--client',
      'opencode',
      '--project',
      project.path,
    ]);
    expect(first.exitCode, 0, reason: '${first.stderr}');
    expect(first.stdout, contains('preservada'));
    expect(config.readAsBytesSync(), configBefore);
    expect(
      File(p.join(skill.path, 'SKILL.md')).readAsStringSync(),
      'old skill',
    );

    final forced = await cli([
      'install',
      '--client',
      'opencode',
      '--project',
      project.path,
      '--force',
    ]);
    expect(forced.exitCode, 0, reason: '${forced.stderr}');
    expect(config.readAsBytesSync(), configBefore);
    expect(
      File(p.join(skill.path, 'SKILL.md')).readAsStringSync(),
      isNot('old skill'),
    );
  });

  test('Copilot preserves an existing config in a project path with spaces',
      () async {
    final parent = await Directory.systemTemp.createTemp('morphix agents ');
    addTearDown(() => parent.delete(recursive: true));
    final project = Directory(p.join(parent.path, 'sample app'))..createSync();
    final config = File(p.join(project.path, '.copilot/morphix-mcp.json'));
    final args = ['install', '--client', 'copilot', '--project', project.path];
    final created = await cli(args);
    expect(created.exitCode, 0, reason: '${created.stderr}');
    expect(config.readAsStringSync(),
        contains(project.resolveSymbolicLinksSync()));
    config.writeAsStringSync('{"custom":{"enabled":true}}\n');
    final configBefore = config.readAsBytesSync();

    final result = await cli(args);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(result.stdout, contains('preservada'));
    expect(config.readAsBytesSync(), configBefore);
  });
}
