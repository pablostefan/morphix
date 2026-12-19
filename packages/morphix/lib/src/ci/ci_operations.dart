import 'dart:convert';
import 'dart:io';

import 'ci_report.dart';

/// Small, secret-free execution summary for CI logs and job summaries.
class CiOperationTracker {
  CiOperationTracker(this.event) : _started = DateTime.now().toUtc();

  final String event;
  final DateTime _started;

  Map<String, Object?> finish({String? code}) {
    final finished = DateTime.now().toUtc();
    final elapsed = finished.difference(_started).inMilliseconds;
    return <String, Object?>{
      'schemaVersion': 1,
      'event': event,
      'startedAt': _started.toIso8601String(),
      'finishedAt': finished.toIso8601String(),
      'durationMs': elapsed < 0 ? 0 : elapsed,
      'status': code == null ? 'success' : 'failed',
      if (code != null) 'errorCode': code,
    };
  }
}

void writeOperationSummary(Map<String, Object?> summary) {
  final json = const JsonEncoder.withIndent('  ').convert(summary);
  try {
    writeJobSummary('## Morphix\n\n### Operação\n\n```json\n$json\n```',
        azureFileName: 'morphix-operation.md');
  } on FileSystemException {
    stderr.writeln('Could not write the Morphix operation summary.');
  }
}
