import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_cuts.dart';
import 'package:morphix/src/ci/ci_impact_center.dart';
import 'package:morphix/src/ci/ci_release_notifications.dart';

void main() {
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
