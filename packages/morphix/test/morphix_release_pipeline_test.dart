import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/a11y/a11y_runner.dart';
import 'package:morphix/src/ci/ci_command.dart';
import 'package:morphix/src/ci/ci_config.dart';
import 'package:morphix/src/ci/ci_context.dart';
import 'package:morphix/src/ci/ci_cuts.dart';
import 'package:morphix/src/ci/ci_impact_center.dart';

void main() {
  test('release destinations require opt-in and default to simulation', () {
    final defaults =
        MorphixCiConfig.fromYaml('title: Demo', rootDir: '.').impactCenter;
    expect(defaults.releaseDestinations, isEmpty);
    expect(defaults.notificationsDryRun, isTrue);
    final configured = MorphixCiConfig.fromYaml('''
impact_center:
  enabled: true
  notifications:
    dry_run: false
    teams:
      enabled: true
      webhook_envs:
        - GROUP_A
        - GROUP_B
        - GROUP_A
    slack:
      enabled: true
      on_cut: false
    webhook:
      enabled: true
''', rootDir: '.').impactCenter;
    expect(configured.notificationsDryRun, isFalse);
    expect(configured.releaseDestinations, {
      'teams': ['GROUP_A', 'GROUP_B'],
      'webhook': ['MORPHIX_RELEASE_WEBHOOK'],
    });
    expect(configured.prDestinations, {
      'teams': ['GROUP_A', 'GROUP_B'],
      'slack': ['MORPHIX_SLACK_WEBHOOK'],
    });
    expect(configured.prModes, {'teams': 'always', 'slack': 'always'});
    final prOnly = MorphixCiConfig.fromYaml('''
impact_center:
  notifications:
    teams:
      enabled: true
      on_cut: false
      on_pr: never
    slack:
      enabled: true
      on_cut: false
      on_pr: high_risk
''', rootDir: '.').impactCenter;
    expect(prOnly.releaseDestinations, isEmpty);
    expect(prOnly.prDestinations, {'slack': ['MORPHIX_SLACK_WEBHOOK']});
    expect(prOnly.prModes, {'slack': 'high_risk'});
    expect(() => MorphixCiConfig.fromYaml('''
impact_center:
  notifications:
    slack:
      enabled: true
      on_pr: invalid
''', rootDir: '.'), throwsA(isA<Exception>()));
  });

  test('three cuts publish consecutive reports and replay keeps order',
      () async {
    final repo = Directory.systemTemp.createTempSync('release-test-');
    addTearDown(() => repo.deleteSync(recursive: true));
    String git(List<String> args) {
      final result = Process.runSync(
          'git',
          [
            '-c',
            'user.name=Test',
            '-c',
            'user.email=test@example.org',
            '-c',
            'commit.gpgsign=false',
            ...args
          ],
          workingDirectory: repo.path);
      expect(result.exitCode, 0, reason: result.stderr.toString());
      return result.stdout.toString().trim();
    }

    git(['init']);
    final runner = CiRunner(
        config: MorphixCiConfig.fromYaml('title: Demo', rootDir: repo.path),
        ctx: const CiContext(
            provider: CiProvider.local,
            event: CiEvent.push,
            branch: 'main',
            sha: 'HEAD'),
        workDir: repo.path);
    final store = StaticImpactStore(Directory('${repo.path}/site'));
    final staged = <ImpactCutDiff>[];
    final snapshots = <ImpactCutSnapshot>[];
    Future<ImpactCutDiff> publish(ImpactCutSnapshot snapshot) =>
        runner.computeAndPersistCut(
          snapshot: snapshot,
          repoRoot: repo.path,
          staticStore: store,
          onNewCut: staged.add,
          reading: snapshot.id == 'rc3' ? const A11yResult(stories: []) : null,
        );
    for (var i = 1; i <= 3; i++) {
      git(['commit', '--allow-empty', '-m', 'Change (#${39 + i})']);
      final snapshot = buildCutSnapshot(
          label: 'rc$i',
          ref: 'rc$i',
          refKind: 'tag',
          sha: git(['rev-parse', 'HEAD']),
          manifestJson: {'components': []},
          now: DateTime.utc(2026, 1, i));
      snapshots.add(snapshot);
      await publish(snapshot);
    }
    expect(staged.first.historyAvailable, isFalse);
    expect(staged.last.historyAvailable, isTrue);
    expect(staged.last.prs.map((pr) => pr.number), ['42']);
    final legacyIndex = jsonDecode(store.indexFile.readAsStringSync());
    final legacy = legacyIndex['cuts'][1];
    legacy['sha'] = snapshots[1].sha.substring(0, 12);
    legacy.remove('historyAvailable');
    store.indexFile.writeAsStringSync(jsonEncode(legacyIndex));
    await publish(ImpactCutSnapshot.fromJson({
      ...snapshots[1].toJson(),
      'createdAt': '2026-02-01T00:00:00Z',
    }));
    await publish(snapshots[1]);
    expect(staged, hasLength(3));
    final cuts = store.readIndexSync()!.cuts;
    expect(cuts.map((c) => c['id']), ['rc3', 'rc2', 'rc1']);
    expect(cuts.map((c) => c['previousCutId']), ['rc2', 'rc1', null]);
    for (final entry in cuts) {
      final json = jsonDecode(
          store.cutDiffFile(entry['diffFile'] as String).readAsStringSync());
      expect(json['to']['id'], entry['id']);
      expect(json.containsKey('a11y'), entry['id'] == 'rc3');
      expect(json['historyAvailable'], entry['historyAvailable']);
      expect(
          store.cutDiffFile(entry['reportFile'] as String).readAsStringSync(),
          contains(entry['id']));
    }
  });
}
