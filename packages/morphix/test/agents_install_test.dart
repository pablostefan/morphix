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
    final stub = File(p.join(parent.path, 'copilot'))
      ..writeAsStringSync(r'''#!/bin/sh
case "$*" in
  "plugin marketplace list --json") echo '[{"name":"morphix","source":"GitHub: pablostefan/morphix"}]' ;;
  "plugin install morphix@morphix") echo "$*" ;;
  *) exit 1 ;;
esac
''');
    await Process.run('chmod', ['+x', stub.path]);
    Future<ProcessResult> install() => Process.run(
          'dart',
          ['run', 'bin/morphix.dart', 'agents', ...args],
          environment: {
            'PATH': '${parent.path}:${Platform.environment['PATH']}',
            'HOME': parent.path,
          },
        );
    final created = await install();
    expect(created.exitCode, 0, reason: '${created.stderr}');
    expect(created.stdout, contains('plugin install morphix@morphix'));
    expect(config.existsSync(), isFalse);
    config.parent.createSync();
    config.writeAsStringSync('{"custom":{"enabled":true}}\n');
    final configBefore = config.readAsBytesSync();

    final result = await install();
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(result.stdout, contains('plugin install morphix@morphix'));
    expect(config.readAsBytesSync(), configBefore);
  });
  test('init installs agents only when opted in and refreshes managed skills',
      () async {
    final project =
        await Directory.systemTemp.createTemp('morphix init agents ');
    addTearDown(() => project.delete(recursive: true));
    Future<ProcessResult> init(List<String> extra) => Process.run(
          'dart',
          [
            'run',
            'bin/morphix.dart',
            'init',
            '--dir',
            project.path,
            '--ci',
            'none',
            ...extra
          ],
        );
    final plain = await init([]);
    expect(plain.exitCode, 0, reason: '${plain.stderr}');
    expect(Directory(p.join(project.path, '.agents')).existsSync(), isFalse);
    final installed = await init(['--agents', 'agents']);
    expect(installed.exitCode, 0, reason: '${installed.stderr}');
    final skill = File(p.join(project.path, '.agents/skills/morphix/SKILL.md'));
    final baseline = File(
        p.join(project.path, '.agents/.morphix-baseline/morphix/SKILL.md'));
    final current = skill.readAsStringSync();
    skill.writeAsStringSync('old version');
    baseline.writeAsStringSync('old version');
    final refreshed = await init([]);
    expect(refreshed.exitCode, 0, reason: '${refreshed.stderr}');
    expect(skill.readAsStringSync(), current);
    skill.writeAsStringSync('local edit');
    final preserved = await init([]);
    expect(preserved.exitCode, 0, reason: '${preserved.stderr}');
    expect(skill.readAsStringSync(), 'local edit');
  });
}
