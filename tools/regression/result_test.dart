import 'dart:convert';

import 'result.dart';

void main() {
  const path = 'test/badge_test.dart';
  final start = {
    'type': 'testStart',
    'test': {'id': 3, 'name': 'badge', 'root_url': 'file:///repo/$path'},
  };
  final diagnostic = {
    'type': 'print',
    'testID': 3,
    'message':
        'EXCEPTION CAUGHT BY FLUTTER TEST FRAMEWORK\n'
        'The following TestFailure was thrown running a test:\n'
        'Expected: label\nfile:///repo/$path line 8',
  };
  final error = {'type': 'error', 'testID': 3};
  final end = {
    'type': 'testDone',
    'testID': 3,
    'hidden': false,
    'skipped': false,
    'result': 'error',
  };
  final done = {'type': 'done', 'success': false};
  String read(List<Map> events, {int code = 1, bool before = true}) =>
      verifyResult(
        events.map(jsonEncode).join('\n'),
        code,
        path,
        before: before,
      );
  final failed = [start, diagnostic, error, end, done];
  if (read(failed) != 'badge') throw StateError('Rejected assertion');
  void rejects(List<Map> events, {int code = 1, bool before = true}) {
    try {
      read(events, code: code, before: before);
    } on FormatException {
      return;
    }
    throw StateError('Accepted invalid evidence: $events');
  }

  rejects(failed, code: 2);
  rejects(failed, before: false);
  rejects([start, error, end, done]);
  rejects([start, diagnostic, error, end]);
  rejects([
    start,
    diagnostic,
    error,
    {...end, 'skipped': true},
    done,
  ]);
  rejects([
    start,
    diagnostic,
    {...error, 'testID': 1},
    end,
    done,
  ]);
  rejects([...failed, end]);
  rejects([
    start,
    {...diagnostic, 'message': 'TimeoutException'},
    error,
    end,
    done,
  ]);
  final passed = [
    start,
    {...end, 'result': 'success'},
    {...done, 'success': true},
  ];
  rejects(passed, code: 0);
  rejects([...passed, error], code: 0, before: false);
  if (read(passed, code: 0, before: false) != 'badge')
    throw StateError('Rejected pass');
}
