import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_release_notifications.dart';

void main() {
  test('sends provider payloads and continues after a failed destination',
      () async {
    final payloads = <Map<String, Object?>>[];
    final logs = <String>[];
    await sendGovernanceNotifications(
      title: 'Governança <@everyone>',
      summary: '2 usos depreciados',
      studioUrl: 'https://studio.example/report',
      destinations: {
        'slack': ['FAILED', 'SLACK'],
        'teams': ['TEAMS'],
        'webhook': ['WEBHOOK'],
      },
      dryRun: false,
      environment: {
        'FAILED': 'https://failed.example/secret',
        'SLACK': 'https://slack.example/secret',
        'TEAMS': 'https://teams.example/secret',
        'WEBHOOK': 'https://webhook.example/secret',
      },
      log: logs.add,
      post: (uri, payload) async {
        if (uri.host == 'failed.example') throw Exception(uri.toString());
        payloads.add(payload);
      },
    );
    expect(payloads, hasLength(3));
    expect(payloads[0]['text'], contains('2 usos depreciados'));
    expect(payloads[0]['text'], isNot(contains('<@everyone>')));
    expect(payloads[0]['text'],
        contains('<https://studio.example/report|Abrir Studio>'));
    expect(payloads[1]['attachments'].toString(), contains('AdaptiveCard'));
    expect(
        payloads[1]['attachments'].toString(), contains('2 usos depreciados'));
    expect(payloads[2]['event'], 'morphix.governance.alert');
    expect(logs.join(), isNot(contains('secret')));
    expect(logs.last, contains('3/4'));
  });

  test('dry run never reads or posts destinations', () async {
    final logs = <String>[];
    await sendGovernanceNotifications(
      title: 'Private title',
      summary: 'Private summary',
      studioUrl: null,
      destinations: {
        'slack': ['SLACK']
      },
      dryRun: true,
      log: logs.add,
      post: (_, __) async => fail('must not send'),
    );
    expect(logs.single, contains('1 destination'));
    expect(logs.join(), isNot(contains('Private')));
  });

  test('rejects invalid endpoints and omits an invalid optional Studio URL',
      () async {
    final payloads = <Map<String, Object?>>[];
    final logs = <String>[];
    await sendGovernanceNotifications(
      title: 'Alert',
      summary: 'Summary',
      studioUrl: 'http://invalid.example',
      destinations: {
        'slack': ['BAD-NAME', 'BAD_URL', 'GOOD'],
        'unknown': ['SECRET'],
      },
      dryRun: false,
      log: logs.add,
      environment: {
        'BAD_URL': 'http://secret.example',
        'GOOD': 'https://valid.example'
      },
      post: (_, payload) async => payloads.add(payload),
    );
    expect(payloads, hasLength(1));
    expect(payloads.single['text'], isNot(contains('invalid.example')));
    expect(logs.join(), isNot(contains('secret.example')));
    expect(logs.last, contains('1/2'));
  });
}
