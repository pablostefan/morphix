import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_config.dart';
import 'package:morphix/src/ci/ci_context.dart';
import 'package:morphix/src/ci/ci_diff.dart';
import 'package:morphix/src/ci/ci_errors.dart';
import 'package:morphix/src/ci/ci_report.dart';
import 'package:morphix/src/ci/ci_targets.dart';
import 'package:morphix/src/ci/ci_yaml.dart';

void main() {
  group('parseYamlSubset', () {
    test('reads nested maps, lists, inline values and comments', () {
      final map = parseYamlSubset('''
catalog_dir: catalog # comment
widgets_dirs:
  - lib/a
  - "lib/b"
diff:
  themes: [light, dark]
  fail_on_changes: true
previews:
  bucket:
    provider: r2
''');
      expect(map['catalog_dir'], 'catalog');
      expect(map['widgets_dirs'], ['lib/a', 'lib/b']);
      final diff = map['diff']! as Map;
      expect(diff['themes'], ['light', 'dark']);
      expect('${diff['fail_on_changes']}', 'true');
      expect(((map['previews']! as Map)['bucket']! as Map)['provider'], 'r2');
    });
  });

  group('MorphixCiConfig', () {
    test('defaults to gh-pages and the diff defaults', () {
      final c = MorphixCiConfig.fromYaml(
        'catalog_dir: app\nwidgets_dirs:\n  - lib\n',
        rootDir: '/repo',
      );
      expect(c.catalogPath, '/repo/app');
      expect(c.previews.target, PreviewTargetKind.ghPages);
      expect(c.diff.themes, ['light', 'dark']);
      expect(c.diff.approvalLabel, 'morphix-approved');
    });

    test('bucket target needs a name and a public_url (MX-102)', () {
      expect(
        () => MorphixCiConfig.fromYaml(
          'catalog_dir: app\npreviews:\n  target: bucket\n  bucket:\n    provider: s3\n',
          rootDir: '/repo',
        ),
        throwsA(
          isA<MorphixCiError>().having(
            (e) => e.code,
            'code',
            MorphixCiCode.configInvalid,
          ),
        ),
      );
      final ok = MorphixCiConfig.fromYaml(
        'catalog_dir: app\npreviews:\n  target: bucket\n'
        '  public_url: https://cdn.example.com/ds\n'
        '  bucket:\n    provider: azure\n    name: previews\n    account: acc\n',
        rootDir: '/repo',
      );
      expect(ok.previews.bucket!.provider, BucketProvider.azure);
    });
  });

  group('CiContext.detect', () {
    test('GitHub pull_request payload', () {
      final dir = Directory.systemTemp.createTempSync('morphix_ctx_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final event = File('${dir.path}/event.json')
        ..writeAsStringSync(
          jsonEncode({
            'action': 'synchronize',
            'pull_request': {
              'number': 7,
              'html_url': 'https://github.com/o/r/pull/7',
              'head': {
                'ref': 'feat/Button',
                'sha': 'abcdef1234567890',
                'repo': {'full_name': 'o/r'},
              },
              'base': {'ref': 'main', 'sha': '1111111111111111'},
            },
          }),
        );
      final ctx = CiContext.detect(
        env: {
          'GITHUB_ACTIONS': 'true',
          'GITHUB_EVENT_NAME': 'pull_request',
          'GITHUB_EVENT_PATH': event.path,
          'GITHUB_REPOSITORY': 'o/r',
          'GITHUB_TOKEN': 't',
        },
      );
      expect(ctx.provider, CiProvider.github);
      expect(ctx.event, CiEvent.pullRequest);
      expect(ctx.branchSlug, 'feat-button');
      expect(ctx.prNumber, '7');
      expect(ctx.isFork, isFalse);
      expect(ctx.shortSha, 'abcdef123456');
    });

    test('Azure DevOps pull request build', () {
      final ctx = CiContext.detect(
        env: {
          'TF_BUILD': 'True',
          'BUILD_REASON': 'PullRequest',
          'SYSTEM_PULLREQUEST_PULLREQUESTID': '42',
          'SYSTEM_PULLREQUEST_SOURCEBRANCH': 'refs/heads/feat/x',
          'SYSTEM_PULLREQUEST_TARGETBRANCH': 'refs/heads/main',
          'SYSTEM_PULLREQUEST_SOURCECOMMITID': 'aaa',
          'SYSTEM_COLLECTIONURI': 'https://dev.azure.com/org/',
          'SYSTEM_TEAMPROJECT': 'Proj',
          'BUILD_REPOSITORY_ID': 'repo-id',
          'BUILD_REPOSITORY_NAME': 'ds',
          'SYSTEM_ACCESSTOKEN': 'tok',
        },
      );
      expect(ctx.provider, CiProvider.azure);
      expect(ctx.event, CiEvent.pullRequest);
      expect(ctx.branch, 'feat/x');
      expect(ctx.baseBranch, 'main');
      expect(ctx.apiUrl, 'https://dev.azure.com/org/Proj/_apis');
      expect(ctx.prUrl, contains('/_git/ds/pullrequest/42'));
    });

    test('GitLab merge request from a fork', () {
      final ctx = CiContext.detect(
        env: {
          'GITLAB_CI': 'true',
          'CI_MERGE_REQUEST_IID': '3',
          'CI_MERGE_REQUEST_SOURCE_BRANCH_NAME': 'fix',
          'CI_MERGE_REQUEST_TARGET_BRANCH_NAME': 'main',
          'CI_MERGE_REQUEST_SOURCE_PROJECT_ID': '99',
          'CI_PROJECT_ID': '10',
          'CI_COMMIT_SHA': 'bbb',
        },
      );
      expect(ctx.provider, CiProvider.gitlab);
      expect(ctx.isFork, isTrue);
      expect(ctx.prNumber, '3');
    });
  });

  test('detectChangedComponents finds added, modified and removed', () {
    final changes = detectChangedComponents(
      head: [
        {
          'id': 'button',
          'sourcePaths': ['ds/lib/button.dart'],
          'stories': [],
        },
        {
          'id': 'badge',
          'sourcePaths': ['ds/lib/badge.dart'],
          'stories': [],
        },
        {'id': 'chip', 'stories': []},
      ],
      base: [
        {
          'id': 'button',
          'sourcePaths': ['ds/lib/button.dart'],
          'stories': [],
        },
        {
          'id': 'badge',
          'sourcePaths': ['ds/lib/badge.dart'],
          'stories': [],
        },
        {'id': 'old', 'stories': []},
      ],
      changedFiles: ['ds/lib/button.dart'],
      catalogDir: 'catalog',
      widgetsDirs: const ['ds/lib'],
    );
    expect(changes, {
      'button': ComponentChange.modified,
      'chip': ComponentChange.added,
      'old': ComponentChange.removed,
    });
  });

  group('evaluateGate', () {
    const diff = DiffConfig();
    const changed = DiffSummary(
      changedComponents: 1,
      changedStories: 2,
      totalStories: 10,
      maxPercent: 3.5,
    );

    test('passes with no change and skips without a report', () {
      expect(
        evaluateGate(
          diff: diff,
          summary: const DiffSummary(
            changedComponents: 0,
            changedStories: 0,
            totalStories: 4,
            maxPercent: 0,
          ),
          approved: false,
        ).state,
        GateState.passed,
      );
      expect(
        evaluateGate(diff: diff, summary: null, approved: false).state,
        GateState.skipped,
      );
    });

    test('informational, blocking and approved', () {
      expect(
        evaluateGate(diff: diff, summary: changed, approved: false).state,
        GateState.pending,
      );
      expect(
        evaluateGate(
          diff: const DiffConfig(failOnChanges: true),
          summary: changed,
          approved: false,
        ).state,
        GateState.blocked,
      );
      expect(
        evaluateGate(
          diff: const DiffConfig(failOnChanges: true),
          summary: changed,
          approved: true,
        ).state,
        GateState.approved,
      );
    });

    test('an MX error fails the gate', () {
      final v = evaluateGate(
        diff: diff,
        summary: null,
        approved: false,
        error: MorphixCiError.of(MorphixCiCode.buildFailed),
      );
      expect(v.state, GateState.failed);
      expect(v.title, startsWith('MX-201'));
    });
  });

  test('PR comment carries the marker and a state the approval reads', () {
    const ctx = CiContext(
      provider: CiProvider.gitlab,
      event: CiEvent.pullRequest,
      branch: 'feat/a',
      sha: 'headsha1234567',
      baseBranch: 'main',
      baseSha: 'basesha1234567',
      prNumber: '5',
      prUrl: 'https://gitlab.com/g/p/-/merge_requests/5',
    );
    final config = MorphixCiConfig.fromYaml(
      'catalog_dir: app\n',
      rootDir: '/r',
    );
    final report = {
      'summary': {
        'changedComponents': 1,
        'changedStories': 1,
        'totalStories': 3,
        'maxContentDiffPercent': 2.5,
      },
      'components': {
        'button': {
          'status': 'changed',
          'maxContentDiffPercent': 2.5,
          'changedStories': 1,
          'totalStories': 3,
        },
      },
    };
    final verdict = evaluateGate(
      diff: config.diff,
      summary: DiffSummary.fromReport(report),
      approved: false,
    );
    final md = buildPrComment(
      ctx: ctx,
      config: config,
      head: [
        {'id': 'button', 'title': 'Button', 'stories': []},
      ],
      base: [
        {'id': 'button', 'title': 'Button', 'stories': []},
      ],
      changes: {'button': ComponentChange.modified},
      report: report,
      verdict: verdict,
      links: StudioLinks(
        siteUrl: 'https://cdn.example.com/ds',
        ctx: ctx,
        changedIds: const ['button'],
      ),
    );
    expect(md, startsWith(prCommentMarker));
    expect(md, contains('🔴 2.50% (1/3)'));
    expect(md, contains('prUrl=https%3A%2F%2Fgitlab.com'));
    expect(md, contains('add the `morphix-approved` label'));

    final state = CommentState.parse(md)!;
    expect(state.sha, 'headsha1234567');
    expect(state.summary!.maxPercent, 2.5);

    final approved = evaluateGate(
      diff: config.diff,
      summary: state.summary,
      approved: true,
    );
    expect(
      replaceVerdictLine(md, approved),
      contains('✅ **Visual changes approved.**'),
    );
  });

  test('PR comment folds components past the fifth and drops code noise', () {
    const ctx = CiContext(
      provider: CiProvider.github,
      event: CiEvent.pullRequest,
      branch: 'feat/a',
      sha: 'headsha1234567',
      baseBranch: 'main',
      baseSha: 'basesha1234567',
      prNumber: '5',
      repoSlug: 'o/r',
    );
    final config = MorphixCiConfig.fromYaml(
      'catalog_dir: app\n',
      rootDir: '/r',
    );
    final ids = [for (var i = 0; i < 7; i++) 'c$i'];
    final comps = [
      for (final id in ids) {'id': id, 'title': 'Comp $id', 'stories': []},
    ];
    final report = {
      'summary': {
        'changedComponents': 7,
        'changedStories': 7,
        'totalStories': 7,
        'maxContentDiffPercent': 7.0,
      },
      'components': {
        for (var i = 0; i < ids.length; i++)
          ids[i]: {
            'status': 'changed',
            'maxContentDiffPercent': i + 1.0,
            'changedStories': 1,
            'totalStories': 1,
          },
      },
    };
    final md = buildPrComment(
      ctx: ctx,
      config: config,
      head: comps,
      base: comps,
      changes: {for (final id in ids) id: ComponentChange.modified},
      report: report,
      verdict: evaluateGate(
        diff: config.diff,
        summary: DiffSummary.fromReport(report),
        approved: false,
      ),
      links: StudioLinks(
        siteUrl: 'https://cdn.example.com/ds',
        ctx: ctx,
        changedIds: ids,
      ),
    );
    expect(md, contains('**Base** main → **Head** feat/a'));
    expect(md, isNot(contains('`feat/a`')));
    expect(md, isNot(contains('(`c0`)')));
    expect(md, contains('<summary>+2 more components</summary>'));
    // Biggest diff first; the two smallest are folded.
    expect(md.indexOf('Comp c6'), lessThan(md.indexOf('<details>')));
    expect(md.indexOf('Comp c0'), greaterThan(md.indexOf('<details>')));
  });

  test('writeBranchesIndex lists branch folders, default branch first', () {
    final dir = Directory.systemTemp.createTempSync('morphix_site_');
    addTearDown(() => dir.deleteSync(recursive: true));
    for (final slug in ['feat-a', 'main']) {
      Directory('${dir.path}/$slug').createSync();
      File('${dir.path}/$slug/morphix_manifest.json').writeAsStringSync(
        jsonEncode({
          'components': [{}, {}],
          'build': {'branch': slug, 'shortSha': 'x'},
        }),
      );
    }
    Directory('${dir.path}/assets').createSync();
    writeBranchesIndex(dir, 'main');
    final index =
        jsonDecode(File('${dir.path}/morphix-branches.json').readAsStringSync())
            as Map;
    final slugs = [for (final b in index['branches'] as List) b['slug']];
    expect(slugs, ['main', 'feat-a']);
    expect((index['branches'] as List).first['componentCount'], 2);
  });
}
