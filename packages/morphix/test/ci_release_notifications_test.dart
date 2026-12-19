import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_cuts.dart';
import 'package:morphix/src/ci/ci_impact_center.dart';
import 'package:morphix/src/ci/ci_release_notifications.dart';

void main() {
  test('PR modes filter destinations and preserve unknown risk', () async {
    final messages = <Map<String, Object?>>[];
    Future<void> send(int changed, String? risk) => sendPrNotifications(
          number: '42',
          changedComponents: changed,
          risk: risk,
          studioUrl: 'https://studio.example/pr',
          destinations: const {
            'teams': ['TEAM'],
            'slack': ['SLACK']
          },
          modes: const {'teams': 'changed_only', 'slack': 'high_risk'},
          dryRun: false,
          log: (_) {},
          environment: const {
            'TEAM': 'https://example.test/team',
            'SLACK': 'https://example.test/slack'
          },
          post: (_, body) async => messages.add(body),
        );
    await send(0, null);
    expect(messages, isEmpty);
    await send(1, null);
    expect(messages, hasLength(1));
    expect(jsonEncode(messages.single), contains('indisponível'));
    await send(1, 'high');
    expect(messages, hasLength(3));
    expect(messages.last['text'], contains('risco alto'));
  });

  test('real HTTPS transport posts PR and RC payloads and isolates errors',
      () async {
    final temp = await Directory.systemTemp.createTemp('morphix-notify-');
    final key = '${temp.path}/key.pem';
    final cert = '${temp.path}/cert.pem';
    final generated = await Process.run('openssl', [
      'req',
      '-x509',
      '-newkey',
      'rsa:2048',
      '-nodes',
      '-keyout',
      key,
      '-out',
      cert,
      '-days',
      '1',
      '-subj',
      '/CN=localhost'
    ]);
    expect(generated.exitCode, 0);
    final context = SecurityContext()
      ..useCertificateChain(cert)
      ..usePrivateKey(key);
    final server =
        await HttpServer.bindSecure(InternetAddress.loopbackIPv4, 0, context);
    final bodies = <Map<String, dynamic>>[];
    server.listen((request) async {
      bodies.add(jsonDecode(await utf8.decoder.bind(request).join())
          as Map<String, dynamic>);
      request.response.statusCode = switch (request.uri.path) {
        '/fail' => 500,
        '/permanent' => 400,
        '/transient' => 429,
        _ => 200,
      };
      await request.response.close();
    });
    addTearDown(() async {
      await server.close(force: true);
      await temp.delete(recursive: true);
    });
    final base = 'https://localhost:${server.port}';
    final logs = <String>[];
    await HttpOverrides.runZoned(() async {
      await sendPrNotifications(
          number: '42',
          changedComponents: 1,
          risk: 'high',
          studioUrl: 'https://studio.example/pr',
          destinations: const {
            'teams': ['TEAM'],
            'slack': ['SLACK']
          },
          modes: const {'teams': 'always', 'slack': 'always'},
          dryRun: false,
          log: logs.add,
          environment: {'TEAM': '$base/fail', 'SLACK': '$base/slack'});
      await sendImpactCutDiffReleaseNotifications(
          diff: _diff(),
          destinations: const {
            'teams': ['TEAM'],
            'slack': ['SLACK']
          },
          studioUrl: 'https://studio.example/cut',
          dryRun: false,
          log: logs.add,
          environment: {'TEAM': '$base/teams', 'SLACK': '$base/slack'});
    },
        createHttpClient: (context) =>
            _TestHttpOverrides().createHttpClient(context));
    expect(bodies, hasLength(4));
    expect(bodies[0]['attachments'], isNotNull);
    expect(bodies[1]['text'], contains('PR #42'));
    expect(bodies[2]['attachments'], isNotNull);
    expect(bodies[3]['text'], contains('RC 0 → RC 1'));
    expect(bodies[2]['idempotencyKey'], hasLength(64));
    expect(bodies[2]['idempotencyKey'], bodies[3]['idempotencyKey']);
    expect(logs.join(), isNot(contains(base)));
    expect(logs, contains(contains('1/2')));
    expect(logs, contains(contains('2/2')));
    bodies.clear();
    await HttpOverrides.runZoned(() async {
      await sendPrNotifications(
        number: '42',
        changedComponents: 1,
        risk: 'high',
        studioUrl: null,
        destinations: const {
          'webhook': ['PERMANENT', 'TRANSIENT']
        },
        modes: const {'webhook': 'always'},
        dryRun: false,
        retryAttempts: 10,
        log: logs.add,
        environment: {
          'PERMANENT': '$base/permanent',
          'TRANSIENT': '$base/transient'
        },
      );
    },
        createHttpClient: (context) =>
            _TestHttpOverrides().createHttpClient(context));
    expect(bodies, hasLength(4));
    expect(bodies.map((body) => body['idempotencyKey']).toSet(), hasLength(1));
  });
  group('sendImpactCutDiffReleaseNotifications', () {
    test('posts provider payloads and isolates failures without logging URLs',
        () async {
      final logs = <String>[];
      final messages = <Map<String, Object?>>[];
      const studio =
          'https://example.test/?view=impact&section=cuts&to=current';
      await sendImpactCutDiffReleaseNotifications(
        diff: _diff(),
        destinations: const {
          'teams': ['TEAM_A', 'TEAM_B'],
          'slack': ['SLACK'],
          'webhook': ['HOOK'],
        },
        environment: const {
          'TEAM_A': 'https://example.test/secret1',
          'TEAM_B': 'https://example.test/secret2',
          'SLACK': 'https://example.test/secret3',
          'HOOK': 'https://example.test/secret4',
        },
        dryRun: false,
        studioUrl: studio,
        log: logs.add,
        post: (uri, body) async {
          messages.add(body);
          if (messages.length == 1) throw Exception('failed: $uri');
        },
      );
      expect(messages, hasLength(4));
      final card = (messages[1]['attachments'] as List).single['content'];
      expect(card['type'], 'AdaptiveCard');
      expect(card['actions'].single['url'], studio);
      expect(messages[2]['text'], contains('RC 0 → RC 1'));
      expect(messages[2]['text'], contains('7 PRs'));
      expect(messages[3]['event'], 'morphix.release_cut.published');
      expect(messages[3]['studioUrl'], studio);
      expect(logs.last, contains('3/4'));
      expect(logs.join(), isNot(contains('secret')));
    });

    test('dry run previews only sanitized summary and destination count',
        () async {
      final logs = <String>[];
      await sendImpactCutDiffReleaseNotifications(
        diff: _diff(label: 'Release @everyone <img> *RC*'),
        destinations: const {
          'teams': ['TEAMS_HOOK', 'TEAMS_HOOK_2'],
          'slack': ['SLACK_HOOK'],
        },
        studioUrl: 'https://studio.example.test/cut?ref=v1.2.0-rc.1',
        dryRun: true,
        environment: const {'TEAMS_HOOK': 'not read in dry run'},
        log: logs.add,
      );

      expect(logs, hasLength(1));
      expect(logs.single, contains('Release everyone img RC'));
      expect(logs.single, contains('risco alto'));
      expect(logs.single, contains('7 PRs'));
      expect(logs.single, contains('3 componentes adicionados'));
      expect(logs.single, contains('3 destination(s)'));
      expect(logs.single, isNot(contains('@everyone')));
      expect(logs.single, isNot(contains('studio.example.test')));
      expect(logs.single, isNot(contains('TEAMS_HOOK')));
    });

    test('dry run does not present unavailable comparison as zero', () async {
      final logs = <String>[];
      await sendImpactCutDiffReleaseNotifications(
        diff: _diff(label: 'RC 1', from: false, historyAvailable: false),
        destinations: const {
          'webhook': ['GENERIC_HOOK']
        },
        studioUrl: 'https://studio.example.test/cut',
        dryRun: true,
        log: logs.add,
      );
      await sendImpactCutDiffReleaseNotifications(
        diff: _diff(label: 'RC 2', historyAvailable: false),
        destinations: const {
          'webhook': ['GENERIC_HOOK']
        },
        studioUrl: 'https://studio.example.test/cut',
        dryRun: true,
        log: logs.add,
      );

      expect(logs[0], contains('primeiro corte, comparação indisponível'));
      expect(logs[0], isNot(contains('0 PRs')));
      expect(logs[1], contains('histórico indisponível'));
      expect(logs[1], isNot(contains('0 PRs')));
    });

    test('rejects unsafe endpoints and invalid env names without blocking',
        () async {
      final logs = <String>[];
      await expectLater(
        sendImpactCutDiffReleaseNotifications(
          diff: _diff(),
          destinations: const {
            'teams': ['BAD-NAME', 'USERINFO_HOOK', 'HTTP_HOOK'],
            'slack': ['MISSING_HOOK'],
          },
          studioUrl: 'https://studio.example.test/cut',
          dryRun: false,
          environment: const {
            'USERINFO_HOOK': 'https://private:secret@example.test/hook',
            'HTTP_HOOK': 'http://example.test/hook',
          },
          log: logs.add,
        ),
        completes,
      );

      expect(logs.where((line) => line.contains('invalid environment name')),
          hasLength(1));
      expect(logs.where((line) => line.contains('invalid endpoint')),
          hasLength(3));
      expect(logs.last, contains('0/3'));
      expect(logs.join('\n'), isNot(contains('secret')));
      expect(logs.join('\n'), isNot(contains('example.test')));
    });

    test('rejects non-HTTPS Studio links before reading webhook secrets',
        () async {
      final logs = <String>[];
      await sendImpactCutDiffReleaseNotifications(
        diff: _diff(),
        destinations: const {
          'slack': ['SLACK_HOOK']
        },
        studioUrl: 'http://studio.example.test/cut',
        dryRun: false,
        environment: const {
          'SLACK_HOOK': 'https://secret.example.test/hook?token=hidden',
        },
        log: logs.add,
      );

      expect(logs.single, contains('Studio link must use HTTPS'));
      expect(logs.single, isNot(contains('secret')));
      expect(logs.single, isNot(contains('hidden')));
    });
  });

  test('governance keys are stable across providers and vary with the event',
      () async {
    final keys = <Object?>[];
    Future<void> send(String event) => sendGovernanceNotifications(
          title: 'Alert',
          summary: 'Summary',
          studioUrl: 'https://studio.example/',
          destinations: const {
            'teams': ['TEAM'],
            'webhook': ['HOOK']
          },
          dryRun: false,
          log: (_) {},
          event: event,
          environment: const {
            'TEAM': 'https://example.test/team',
            'HOOK': 'https://example.test/hook'
          },
          post: (_, body) async => keys.add(body['idempotencyKey']),
        );
    await send('first');
    await send('first');
    await send('second');
    expect(keys.first, hasLength(64));
    expect(keys.take(4).toSet(), hasLength(1));
    expect(keys[4], keys[5]);
    expect(keys[4], isNot(keys.first));
  });

  test('permanent failures are not retried and transient retries are capped',
      () async {
    Future<int> attemptsFor(Object error) async {
      var attempts = 0;
      await sendPrNotifications(
        number: '42',
        changedComponents: 1,
        risk: 'high',
        studioUrl: null,
        destinations: const {
          'webhook': ['HOOK']
        },
        modes: const {'webhook': 'always'},
        dryRun: false,
        retryAttempts: 10,
        environment: const {'HOOK': 'https://example.test/hook'},
        log: (_) {},
        post: (_, __) async {
          attempts++;
          throw error;
        },
      );
      return attempts;
    }

    expect(await attemptsFor(StateError('permanent')), 1);
    expect(await attemptsFor(const SocketException('temporary')), 3);
  });

  test('retries transient notification failures and emits a stable key',
      () async {
    var attempts = 0;
    Map<String, Object?>? sent;
    await sendPrNotifications(
      number: '42',
      changedComponents: 1,
      risk: 'high',
      studioUrl: 'https://studio.example/pr',
      destinations: const {
        'teams': ['TEAM']
      },
      modes: const {'teams': 'always'},
      dryRun: false,
      retryAttempts: 3,
      environment: const {'TEAM': 'https://example.test/team'},
      log: (_) {},
      post: (_, body) async {
        attempts++;
        sent = body;
        if (attempts < 3) throw const SocketException('temporary');
      },
    );
    expect(attempts, 3);
    expect(sent?['idempotencyKey'], hasLength(64));
  });
}

class _TestHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)
        ..badCertificateCallback = (_, __, ___) => true;
}

ImpactCutDiff _diff({
  String label = 'RC 1',
  bool from = true,
  bool historyAvailable = true,
}) =>
    ImpactCutDiff(
      generatedAt: '2026-12-13T00:00:00Z',
      from: from
          ? const ImpactCutRefMeta(
              id: 'previous',
              label: 'RC 0',
              ref: 'v1.2.0-rc.0',
              sha: 'abc123',
            )
          : null,
      to: ImpactCutRefMeta(
        id: 'current',
        label: label,
        ref: 'v1.2.0-rc.1',
        sha: 'def456',
      ),
      risk: const ImpactRiskResult(
        level: ImpactRiskLevels.high,
        reasons: ['global_change'],
      ),
      summary: const ImpactCutDiffSummary(
        prsCount: 7,
        componentsAdded: 3,
        componentsModified: 2,
        componentsRemoved: 1,
        tokensChanged: 4,
        internalImpacted: 8,
        pagesImpacted: 5,
      ),
      historyAvailable: historyAvailable,
    );
