import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  final cliDirectory = Directory.current;

  Future<ProcessResult> runCli(List<String> args) => Process.run(
        'dart',
        ['run', 'bin/morphix.dart', ...args],
        workingDirectory: cliDirectory.path,
      );

  Future<Directory> createProject() async {
    final project = await Directory.systemTemp.createTemp('morphix guided ');
    File(p.join(project.path, 'pubspec.yaml')).writeAsStringSync('''
name: sample_ds
dependencies:
  flutter:
    sdk: flutter
  morphix_annotations: ^0.5.0
dev_dependencies:
  morphix: ^0.5.0
''');
    return project;
  }

  test('init --guided --teams scaffolds, diagnoses, and opts into Teams',
      () async {
    final project = await createProject();
    addTearDown(() => project.delete(recursive: true));

    final result = await runCli([
      'init',
      '--dir',
      project.path,
      '--guided',
      '--teams',
    ]);

    expect(result.exitCode, 0, reason: '${result.stderr}\n${result.stdout}');
    expect(result.stdout, contains('Morphix Doctor'));
    expect(result.stdout, contains('Guia da primeira prévia'));
    final config = File(p.join(project.path, 'morphix.yaml')).readAsStringSync();
    expect(result.stdout, isNot(contains('MX-853')));
    expect(config, contains('dry_run: true'));
    expect(config, contains('on_pr: high_risk'));
    expect(config, contains('impact_center:'));
    expect(config, contains('enabled: true'));
    expect(config, contains('webhook_env: MORPHIX_TEAMS_WEBHOOK'));
    expect(
      File(p.join(project.path, 'lib/src/widgets/sample_button.dart'))
          .existsSync(),
      isTrue,
    );
    final workflow = File(
      p.join(project.path, '.github/workflows/morphix.yml'),
    ).readAsStringSync();
    expect(workflow, contains('- "v*-rc.*"'));

    final doctor = await runCli(['doctor', '--dir', project.path, '--json']);
    expect(doctor.exitCode, 0, reason: '${doctor.stderr}\n${doctor.stdout}');
    expect(doctor.stdout, contains('"hasErrors": false'));
  });

  test('repeating guided init preserves existing files and guided force fails',
      () async {
    final project = await createProject();
    addTearDown(() => project.delete(recursive: true));
    final args = ['init', '--dir', project.path, '--guided', '--teams'];
    final first = await runCli(args);
    expect(first.exitCode, 0, reason: '${first.stderr}\n${first.stdout}');

    final config = File(p.join(project.path, 'morphix.yaml'));
    final workflow = File(
      p.join(project.path, '.github/workflows/morphix.yml'),
    );
    const marker = 'user-owned setting: keep-me\n';
    config.writeAsStringSync('${config.readAsStringSync()}\n$marker');
    workflow.writeAsStringSync('user-owned workflow\n');
    final configBefore = config.readAsBytesSync();
    final workflowBefore = workflow.readAsBytesSync();

    final repeated = await runCli(args);
    expect(repeated.exitCode, 0,
        reason: '${repeated.stderr}\n${repeated.stdout}');
    expect(repeated.stdout, contains('Projeto já configurado'));
    expect(config.readAsBytesSync(), configBefore);
    expect(workflow.readAsBytesSync(), workflowBefore);

    final forced = await runCli([...args, '--force']);
    expect(forced.exitCode, 64);
    expect(forced.stderr, contains('--guided preserva'));
    expect(config.readAsBytesSync(), configBefore);
    expect(workflow.readAsBytesSync(), workflowBefore);
  });

  test('Teams stays opt-in for guided init', () async {
    final project = await createProject();
    addTearDown(() => project.delete(recursive: true));

    final result = await runCli([
      'init',
      '--dir',
      project.path,
      '--guided',
    ]);

    expect(result.exitCode, 0, reason: '${result.stderr}\n${result.stdout}');
    final config = File(p.join(project.path, 'morphix.yaml')).readAsStringSync();
    expect(config, isNot(contains('impact_center:')));
    expect(config, isNot(contains('MORPHIX_TEAMS_WEBHOOK')));
    expect(
      File(p.join(project.path, '.github/workflows/morphix.yml'))
          .readAsStringSync(),
      isNot(contains('v*-rc.*')),
    );
  });
}
