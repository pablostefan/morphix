import 'dart:convert';
import 'ci_errors.dart';
import 'ci_report.dart';

/// Small, secret-free execution summary for CI logs and job summaries.
class CiOperationTracker {
  CiOperationTracker(this.event) : _started = DateTime.now().toUtc();

  final String event;
  final DateTime _started;
  DateTime? _finished;
  String? failureCode;

  Map<String, Object?> finish({String? code}) {
    _finished = DateTime.now().toUtc();
    failureCode = code;
    final elapsed = _finished!.difference(_started).inMilliseconds;
    return <String, Object?>{
      'schemaVersion': 1,
      'event': event,
      'startedAt': _started.toIso8601String(),
      'finishedAt': _finished!.toIso8601String(),
      'durationMs': elapsed < 0 ? 0 : elapsed,
      'status': code == null ? 'success' : 'failed',
      if (code != null) 'errorCode': code,
    };
  }
}

void writeOperationSummary(Map<String, Object?> summary) {
  final json = const JsonEncoder.withIndent('  ').convert(summary);
  writeJobSummary('## Morphix\n\n### Operação\n\n```json\n$json\n```');
}

String operationErrorCode(MorphixCiError error) => error.code.code;
