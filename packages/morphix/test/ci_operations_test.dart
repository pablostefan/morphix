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
}
