import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_operations.dart';

void main() {
  test('operation summary records schema, event, status and duration', () {
    final tracker = CiOperationTracker('pull_request');
    final summary = tracker.finish();
    expect(summary['schemaVersion'], 1);
    expect(summary['event'], 'pull_request');
    expect(summary['status'], 'success');
    expect(summary['durationMs'], isA<int>());
    expect(summary['startedAt'], isA<String>());
    expect(summary['finishedAt'], isA<String>());
  });

  for (final azure in [false, true]) {
    test('ci run records setup failure safely on ${azure ? "Azure" : "GitHub"}',
        () async {
      final root = Directory.systemTemp.createTempSync('morphix-operation-');
      addTearDown(() => root.deleteSync(recursive: true));
      final config = File('${root.path}/morphix.yaml')
        ..writeAsStringSync('previews:\n  target: artifact\n');
      final blocked = File('${root.path}/sensitive-path')
        ..writeAsStringSync('keep');
      final report = File('${root.path}/morphix-summary.md')
        ..writeAsStringSync('review');
      final output = File('${root.path}/morphix-operation.md');
      final result = await Process.run(
        'dart',
        [
          'bin/morphix.dart',
          'ci',
          'run',
          '--config',
          config.path,
          '--work-dir',
          blocked.path
        ],
        includeParentEnvironment: false,
        environment: {
          'PATH': Platform.environment['PATH']!,
          if (azure) ...{
            'TF_BUILD': 'True',
            'AGENT_TEMPDIRECTORY': root.path,
            'BUILD_SOURCEBRANCH': 'refs/heads/main',
          } else ...{
            'GITHUB_ACTIONS': 'true',
            'GITHUB_EVENT_NAME': 'push',
            'GITHUB_STEP_SUMMARY': output.path,
          },
        },
      );
      expect(result.exitCode, 1, reason: result.stderr.toString());
      expect(blocked.readAsStringSync(), 'keep');
      expect(report.readAsStringSync(), 'review');
      final markdown = output.readAsStringSync();
      expect('$markdown${result.stderr}', isNot(contains('sensitive-path')));
      final summary =
          jsonDecode(markdown.split('```json').last.split('```').first);
      expect(summary['schemaVersion'], 1);
      expect(summary['event'], 'push');
      expect(summary['finishedAt'], isA<String>());
      expect(summary['status'], 'failed');
      expect(summary['errorCode'], 'unexpected_error');
    });
  }
}
