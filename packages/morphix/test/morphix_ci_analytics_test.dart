import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_analytics.dart';
import 'package:morphix/src/ci/ci_errors.dart';

void main() {
  late Directory temp;
  late Directory dest;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('morphix-analytics-');
    dest = Directory('${temp.path}/preview')..createSync();
  });

  tearDown(() => temp.deleteSync(recursive: true));

  File sourceWith(String contents) {
    final source = File('${temp.path}/build/morphix/analytics.json')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(contents);
    return source;
  }

  test('publishes a normalized, valid report at the analytics preview path',
      () {
    final source = sourceWith(jsonEncode({
      'schemaVersion': 1,
      'passed': false,
      'scenarios': [
        {
          'id': 'ci.checkout-1',
          'expectedEvents': 2,
          'observedEvents': 1,
          'passed': false,
          'issues': [
            {
              'problem': 'missingEvent',
              'step': 'checkout',
              'event': 'submit',
            },
          ],
        },
      ],
    }));

    publishAnalyticsReport(sourcePath: source.path, dest: dest);

    final output = File('${dest.path}/morphix-analytics/analytics.json');
    expect(jsonDecode(output.readAsStringSync()),
        jsonDecode(source.readAsStringSync()));
  });

  test('rejects extra fields without exposing their values', () {
    final source = sourceWith('''
      {"schemaVersion":1,"passed":true,"privatePayload":"secret-value",
       "scenarios":[{"id":"ok","expectedEvents":1,"observedEvents":1,
       "passed":true,"issues":[]}]}
    ''');

    expect(
      () => publishAnalyticsReport(sourcePath: source.path, dest: dest),
      throwsA(
        isA<MorphixCiError>()
            .having((error) => error.code.code, 'code', 'MX-904')
            .having((error) => error.message, 'message',
                isNot(contains('secret-value'))),
      ),
    );
    expect(File('${dest.path}/morphix-analytics/analytics.json').existsSync(),
        isFalse);
  });

  test('rejects duplicate scenario ids and inconsistent passing counts', () {
    final duplicateIds = sourceWith('''
      {"schemaVersion":1,"passed":true,"scenarios":[
       {"id":"same","expectedEvents":1,"observedEvents":1,"passed":true,"issues":[]},
       {"id":"same","expectedEvents":1,"observedEvents":1,"passed":true,"issues":[]}]}
    ''');
    expect(
      () => publishAnalyticsReport(sourcePath: duplicateIds.path, dest: dest),
      throwsA(isA<MorphixCiError>()),
    );

    final incomplete = sourceWith('''
      {"schemaVersion":1,"passed":true,"scenarios":[
       {"id":"ok","expectedEvents":2,"observedEvents":1,"passed":true,"issues":[]}]}
    ''');
    expect(
      () => publishAnalyticsReport(sourcePath: incomplete.path, dest: dest),
      throwsA(isA<MorphixCiError>()),
    );
  });

  test('rejects a missing source and a report larger than one MiB', () {
    expect(
      () => publishAnalyticsReport(
        sourcePath: '${temp.path}/missing.json',
        dest: dest,
      ),
      throwsA(isA<MorphixCiError>()),
    );

    final oversized = sourceWith('x' * (1024 * 1024 + 1));
    expect(
      () => publishAnalyticsReport(sourcePath: oversized.path, dest: dest),
      throwsA(isA<MorphixCiError>()),
    );
  });

  test('refuses to publish a symlink source', () {
    final real = sourceWith('{"schemaVersion":1}');
    final link = Link('${temp.path}/analytics-link.json')
      ..createSync(real.path);

    expect(
      () => publishAnalyticsReport(sourcePath: link.path, dest: dest),
      throwsA(isA<MorphixCiError>()),
    );
    expect(File('${dest.path}/morphix-analytics/analytics.json').existsSync(),
        isFalse);
  });
}
