import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_config.dart';
import 'package:morphix/src/ci/ci_context.dart';
import 'package:morphix/src/ci/ci_cross.dart';
import 'package:morphix/src/ci/ci_diff.dart';
import 'package:morphix/src/ci/ci_errors.dart';
import 'package:morphix/src/ci/ci_feedback.dart';
import 'package:morphix/src/ci/ci_impact.dart';
import 'package:morphix/src/ci/ci_process.dart';
import 'package:morphix/src/ci/ci_report.dart';
import 'package:morphix/src/ci/ci_review.dart';
import 'package:morphix/src/ci/ci_targets.dart';
import 'package:morphix/src/ci/ci_yaml.dart';

void main() {
  group('runCaptureRequired', () {
    test('returns stdout for a successful command', () {
      expect(
        runCaptureRequired(
          Platform.isWindows ? 'cmd' : 'printf',
          Platform.isWindows ? ['/c', 'echo', 'ok'] : ['ok'],
        ),
        isNotEmpty,
      );
    });

    test('does not turn a failed command into an empty result', () {
      expect(
        () => runCaptureRequired(
          Platform.resolvedExecutable,
          ['--no-such-option'],
          failCode: MorphixCiCode.bucketCredentials,
        ),
        throwsA(
          isA<MorphixCiError>().having(
            (error) => error.code,
            'code',
            MorphixCiCode.bucketCredentials,
          ),
        ),
      );
    });
  });

  group('StudioLinks review origin', () {
    const ctx = CiContext(
      provider: CiProvider.github,
      event: CiEvent.pullRequest,
      branch: 'feat/review-link',
      sha: 'head1234567890',
      baseBranch: 'main',
      baseSha: 'base1234567890',
      prNumber: '42',
      repoSlug: 'org/design-system',
    );

    test('uses the shared review origin and keeps published previews', () {
      final uri = Uri.parse(StudioLinks(
        siteUrl: 'https://org.github.io/design-system',
        reviewOrigin: 'https://review.example.com/',
        ctx: ctx,
        changedIds: const ['ds_button'],
      ).compare(component: 'ds_button', diff: true));

      expect(uri.origin, 'https://review.example.com');
      expect(uri.queryParameters['component'], 'ds_button');
      expect(uri.queryParameters['mode'], 'diff');
      expect(uri.queryParameters['pr'], '42');
      expect(uri.queryParameters['repo'], 'org/design-system');
      expect(uri.queryParameters['baseUrl'],
          'https://org.github.io/design-system/main/');
      expect(uri.queryParameters['headUrl'],
          'https://org.github.io/design-system/feat-review-link/');
    });

    test('keeps the existing link shape when the origin is absent or invalid', () {
      final links = StudioLinks(
        siteUrl: 'https://org.github.io/design-system',
        reviewOrigin: 'http://review.example.com',
        ctx: ctx,
        changedIds: const ['ds_button'],
      );
      final uri = Uri.parse(links.compare());

      expect(uri.origin, 'https://org.github.io');
      expect(uri.queryParameters.containsKey('baseUrl'), isFalse);
      expect(uri.queryParameters.containsKey('headUrl'), isFalse);
    });

    test('does not accept review origins with paths or credentials', () {
      for (final origin in [
        'https://review.example.com/studio',
        'https://user@review.example.com',
        'https://review.example.com?mode=unsafe',
      ]) {
        final uri = Uri.parse(StudioLinks(
          siteUrl: 'https://org.github.io/design-system',
          reviewOrigin: origin,
          ctx: ctx,
          changedIds: const ['ds_button'],
        ).compare());
        expect(uri.origin, 'https://org.github.io');
      }
    });
  });

  test('Playground snapshot is isolated and excluded from branches', () {
    final root = Directory.systemTemp.createTempSync('morphix-playground-');
    addTearDown(() => root.deleteSync(recursive: true));
    final site = Directory('${root.path}/source')..createSync();
    File('${site.path}/index.html')
        .writeAsStringSync('<base href="/repo/main/">');
    File('${site.path}/morphix_manifest.json')
        .writeAsStringSync('{"components":[]}');
    final published = Directory('${root.path}/published')..createSync();
    writePlaygroundSnapshot(published, site, '/repo/$playgroundSnapshotSlug/');
    final snapshot = Directory('${published.path}/$playgroundSnapshotSlug');
    expect(File('${snapshot.path}/index.html').readAsStringSync(),
        '<base href="/repo/$playgroundSnapshotSlug/">');
    writeBranchesIndex(published, 'main');
    final index = jsonDecode(
        File('${published.path}/morphix-branches.json').readAsStringSync());
    expect(index['branches'], isEmpty);
    File('${site.path}/index.html').writeAsStringSync('invalid');
    expect(() => writePlaygroundSnapshot(published, site, '/bad/'),
        throwsA(isA<MorphixCiError>()));
    expect(File('${snapshot.path}/index.html').readAsStringSync(),
        '<base href="/repo/$playgroundSnapshotSlug/">');
  });

  group('parseYamlSubset', () {
    test('reads nested maps, lists, inline values and comments', () {
      final map = parseYamlSubset('''
title: Catalog # comment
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
      expect(map['title'], 'Catalog');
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
        'package_dir: app\nwidgets_dirs:\n  - lib\n',
        rootDir: '/repo',
      );
      expect(c.commandDir, '/repo/app');
      expect(c.widgetsDirs, ['lib']);
      expect(c.previews.target, PreviewTargetKind.ghPages);
      expect(c.diff.themes, ['light', 'dark']);
      expect(c.diff.approvalLabel, 'morphix-approved');
    });

    test('previews defaults: shared runtime, prune on run, 800 MB', () {
      final c = MorphixCiConfig.fromYaml(
        'previews:\n  target: artifact\n',
        rootDir: '/repo',
      );
      expect(c.previews.shareRuntime, isTrue);
      expect(c.previews.pruneDuplicateCanvasKit, isFalse);
      expect(c.previews.pruneUnusedRuntimes, isFalse);
      expect(c.previews.pruneStaleAssets, isFalse);
      expect(c.previews.pruneOnRun, isTrue);
      expect(c.previews.sizeWarnMb, 800);
    });

    test('previews reads share_runtime, prune_on_run and size_warn_mb', () {
      final c = MorphixCiConfig.fromYaml(
        'previews:\n  share_runtime: false\n  prune_on_run: false\n'
        '  prune_unused_runtimes: true\n  prune_stale_assets: true\n'
        '  size_warn_mb: 0\n  prune_duplicate_canvaskit: true\n',
        rootDir: '/repo',
      );
      expect(c.previews.shareRuntime, isFalse);
      expect(c.previews.pruneDuplicateCanvasKit, isTrue);
      expect(c.previews.pruneUnusedRuntimes, isTrue);
      expect(c.previews.pruneStaleAssets, isTrue);
      expect(c.previews.pruneOnRun, isFalse);
      expect(c.previews.sizeWarnMb, 0);
    });

    test('invalid size_warn_mb is MX-102', () {
      for (final value in ['-1', 'abc']) {
        expect(
          () => MorphixCiConfig.fromYaml(
            'previews:\n  size_warn_mb: $value\n',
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
      }
    });

    test('bucket target needs a name and a public_url (MX-102)', () {
      expect(
        () => MorphixCiConfig.fromYaml(
          'previews:\n  target: bucket\n  bucket:\n    provider: s3\n',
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
        'previews:\n  target: bucket\n'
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

    test('Azure Pipelines pull request for a GitHub repository', () {
      final ctx = CiContext.detect(
        env: {
          'TF_BUILD': 'True',
          'BUILD_REASON': 'PullRequest',
          'BUILD_REPOSITORY_PROVIDER': 'GitHub',
          'BUILD_REPOSITORY_NAME': 'org/ds',
          'BUILD_REPOSITORY_URI': 'https://github.com/org/ds.git',
          'BUILD_BUILDID': '901',
          'SYSTEM_COLLECTIONURI': 'https://dev.azure.com/myorg/',
          'SYSTEM_TEAMPROJECT': 'MyProj',
          'SYSTEM_PULLREQUEST_PULLREQUESTNUMBER': '17',
          'SYSTEM_PULLREQUEST_PULLREQUESTID': '999',
          'SYSTEM_PULLREQUEST_SOURCEBRANCH': 'feat/x',
          'SYSTEM_PULLREQUEST_TARGETBRANCH': 'main',
          'SYSTEM_PULLREQUEST_SOURCECOMMITID': 'abc123',
          'MORPHIX_TOKEN': 'ghp_tok',
          'SYSTEM_ACCESSTOKEN': 'az_tok',
        },
      );
      expect(ctx.provider, CiProvider.github);
      expect(ctx.event, CiEvent.pullRequest);
      expect(ctx.branch, 'feat/x');
      expect(ctx.baseBranch, 'main');
      expect(ctx.sha, 'abc123');
      expect(ctx.prNumber, '17');
      expect(ctx.prUrl, 'https://github.com/org/ds/pull/17');
      expect(ctx.apiUrl, 'https://api.github.com');
      expect(ctx.token, 'ghp_tok');
      expect(ctx.runUrl, contains('/_build/results?buildId=901'));
    });

    test('Azure Pipelines push for GitHub Enterprise repository', () {
      final ctx = CiContext.detect(
        env: {
          'TF_BUILD': 'True',
          'BUILD_REASON': 'IndividualCI',
          'BUILD_REPOSITORY_PROVIDER': 'GitHubEnterprise',
          'BUILD_REPOSITORY_NAME': 'org/ds',
          'BUILD_REPOSITORY_URI': 'https://ghe.corp.com/org/ds',
          'BUILD_SOURCEBRANCH': 'refs/heads/main',
          'BUILD_SOURCEVERSION': 'def456',
          'MORPHIX_TOKEN': r'$(MORPHIX_TOKEN)',
          'SYSTEM_ACCESSTOKEN': 'az_tok',
        },
      );
      expect(ctx.provider, CiProvider.github);
      expect(ctx.event, CiEvent.push);
      expect(ctx.branch, 'main');
      expect(ctx.apiUrl, 'https://ghe.corp.com/api/v3');
      expect(ctx.token, isEmpty);
    });

    test('Azure DevOps ignores unexpanded \$(MORPHIX_TOKEN) placeholder', () {
      final ctx = CiContext.detect(
        env: {
          'TF_BUILD': 'True',
          'BUILD_REASON': 'IndividualCI',
          'BUILD_REPOSITORY_PROVIDER': 'TfsGit',
          'BUILD_REPOSITORY_NAME': 'ds',
          'SYSTEM_COLLECTIONURI': 'https://dev.azure.com/org/',
          'SYSTEM_TEAMPROJECT': 'Proj',
          'MORPHIX_TOKEN': r'$(MORPHIX_TOKEN)',
          'SYSTEM_ACCESSTOKEN': 'az_tok',
        },
      );
      expect(ctx.provider, CiProvider.azure);
      expect(ctx.token, 'az_tok');
    });

    test('GitHub and GitLab ignore unexpanded token placeholders', () {
      final github = CiContext.detect(
        env: {
          'GITHUB_ACTIONS': 'true',
          'GITHUB_EVENT_NAME': 'push',
          'GITHUB_REPOSITORY': 'org/ds',
          'MORPHIX_TOKEN': r'$(MORPHIX_TOKEN)',
        },
      );
      final gitlab = CiContext.detect(
        env: {
          'GITLAB_CI': 'true',
          'CI_PROJECT_PATH': 'org/ds',
          'MORPHIX_GITLAB_TOKEN': r'$(MORPHIX_GITLAB_TOKEN)',
        },
      );
      expect(github.token, isEmpty);
      expect(gitlab.token, isEmpty);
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

    test('capture failures survive approval, suspicions stay advisory', () {
      for (final reason in ['renderError', 'notReady', 'empty']) {
        for (final side in ['head', 'base']) {
          final summary = DiffSummary.fromReport({
            'captureIssues': [
              {'reason': reason, 'side': side},
            ],
          });
          final state =
              CommentState(sha: 'abc', studioUrl: '', summary: summary);
          final verdict = evaluateGate(
            diff: diff,
            summary: CommentState.parse(state.encode())!.summary,
            approved: true,
          );
          if (side == 'head' && reason != 'empty') {
            expect(verdict.state, GateState.failed);
            expect(verdict.title, contains('MX-207'));
          } else {
            expect(verdict.state, GateState.pending);
            expect(verdict.ok, isTrue);
          }
        }
      }
    });

    test('approving a change does not validate a missing base capture', () {
      const strict = DiffConfig(failOnChanges: true);
      const summary = DiffSummary(
        changedComponents: 1,
        changedStories: 1,
        totalStories: 1,
        maxPercent: 80,
        captureWarnings: 1,
      );
      expect(
        evaluateGate(diff: strict, summary: summary, approved: false).state,
        GateState.blocked,
      );
      final verdict = evaluateGate(diff: strict, summary: summary, approved: true);
      expect(verdict.ok, isTrue);
      expect(verdict.state, GateState.pending);
      expect(verdict.title, contains('inconclusiva'));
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

  test('PR distinguishes image changes, layout and accessibility evidence', () {
    const ctx = CiContext(
      provider: CiProvider.github,
      event: CiEvent.pullRequest,
      branch: 'banner',
      sha: 'abc',
      baseBranch: 'main',
      baseSha: 'def',
      prNumber: '23',
    );
    const config = MorphixCiConfig(rootDir: '/r');
    final report = {
      'summary': {'totalStories': 5}
    };
    String comment(ReviewAxes axes) => buildPrComment(
          ctx: ctx,
          config: config,
          head: const [],
          base: const [],
          changes: const {},
          report: report,
          verdict: evaluateGate(
            diff: config.diff,
            summary: DiffSummary.fromReport(report),
            approved: false,
            axes: axes,
          ),
          axes: axes,
          links: StudioLinks(siteUrl: '', ctx: ctx, changedIds: const []),
        );
    const axes = ReviewAxes(
      fuzz: ReviewAxis(enabled: true, data: {
        'comparison': 'available',
        'findings': 7,
        'newFindings': 5,
        'blocking': 5,
      }),
      a11y: ReviewAxis(enabled: true, data: {
        'baseAvailable': false,
        'findings': 2,
        'newFindings': 0,
      }),
    );
    final blocked = comment(axes);
    expect(blocked, contains('Revisão bloqueada · MX-252'));
    expect(blocked, contains('**Imagens** · 0/5'));
    expect(blocked, contains('**Limites visuais** · 7 achados (5 novos)'));
    expect(
        blocked, contains('**Acessibilidade** · 2 achados (sem comparação)'));
    final accepted = replaceVerdictLine(
        blocked,
        evaluateGate(
          diff: config.diff,
          summary: DiffSummary.fromReport(report),
          approved: true,
          axes: axes,
        ));
    expect(accepted, isNot(contains('Revisão bloqueada')));
    expect(accepted, contains('7 achados (5 novos)'));

    final partial = comment(const ReviewAxes(
      fuzz: ReviewAxis(enabled: true, data: {
        'comparison': 'partial',
        'findings': 1,
        'newFindings': 0,
      }),
      a11y: ReviewAxis(enabled: true, data: {'failed': true}),
    ));
    expect(partial, contains('1 achado (análise parcial)'));
    expect(partial, contains('**Acessibilidade** · falha na análise'));
    expect(partial, isNot(contains('Nenhuma regressão visual')));
    expect(partial, isNot(contains('0 novos')));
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
    const config = MorphixCiConfig(rootDir: '/r');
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
    expect(md, contains('adicione a etiqueta `morphix-approved`'));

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
      contains('✅ **Alterações visuais aprovadas.**'),
    );
    expect(
      replaceVerdictLine(
        md.replaceFirst(
            '## Revisão visual do Morphix', '## Morphix Visual Review'),
        approved,
      ),
      contains('✅ **Alterações visuais aprovadas.**'),
    );
  });

  test('PR comment presents new components without a comparison', () {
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
    const config = MorphixCiConfig(rootDir: '/r');
    final report = <String, Object?>{
      'components': {
        'button': {
          'status': 'added',
          'stories': {
            'default': {
              'status': 'added',
              'headImage': 'morphix-diff/button/default/head.png'
            },
          },
        },
      },
    };
    String build(String site, Map<String, Object?>? diff) => buildPrComment(
          ctx: ctx,
          config: config,
          head: [
            {
              'id': 'button',
              'title': 'Button',
              'stories': [
                {'id': 'default', 'name': 'Padrão'}
              ]
            }
          ],
          base: const [],
          changes: {'button': ComponentChange.added},
          report: diff,
          verdict:
              evaluateGate(diff: config.diff, summary: null, approved: false),
          links: StudioLinks(
              siteUrl: site, ctx: ctx, changedIds: const ['button']),
        );
    final md = build('https://cdn.example.com/ds', report);
    final warning = build('', {
      ...report,
      'captureIssues': [
        {
          'componentId': 'button',
          'storyId': 'default',
          'theme': 'dark',
          'side': 'head',
          'reason': 'empty'
        },
      ],
    });
    expect(warning, contains('button/default'));
    expect(warning, contains('Depois · dark · imagem possivelmente vazia'));
    expect(warning, contains('@MorphixPage'));
    expect(md, contains('Novos componentes para conhecer'));
    expect(md, contains('morphix-diff/button/default/head.png'));
    expect(md, contains('Ver componente no Morphix Studio'));
    expect(md, isNot(contains('[Comparar]')));
    expect(md, isNot(contains('mode=diff')));
    expect(build('https://cdn.example.com/ds', null), contains('🆕 novo'));
    expect(build('', report), isNot(contains('<img')));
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
    const config = MorphixCiConfig(rootDir: '/r');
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
    expect(md, contains('<summary>+2 outros componentes</summary>'));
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

  group('F0 review contracts', () {
    const glCtx = CiContext(
      provider: CiProvider.gitlab,
      event: CiEvent.pullRequest,
      branch: 'feat/a',
      sha: 'headsha1234567',
      baseBranch: 'main',
      baseSha: 'basesha1234567',
      prNumber: '5',
      prUrl: 'https://gitlab.com/g/p/-/merge_requests/5',
    );
    const ghCtx = CiContext(
      provider: CiProvider.github,
      event: CiEvent.pullRequest,
      branch: 'feat/a',
      sha: 'headsha1234567',
      baseBranch: 'main',
      baseSha: 'basesha1234567',
      prNumber: '5',
      repoSlug: 'o/r',
      runUrl: 'https://github.com/o/r/actions/runs/1',
    );
    const config = MorphixCiConfig(rootDir: '/r');
    final buttonReport = <String, Object?>{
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

    String buttonComment({
      ReviewAxes? axes,
      String aiSummary = '',
      Map<String, String>? figmaColumn,
      Map<String, String>? readingColumn,
      List<CommentDetails> details = const [],
    }) =>
        buildPrComment(
          ctx: glCtx,
          config: config,
          head: [
            {'id': 'button', 'title': 'Button', 'stories': []},
          ],
          base: [
            {'id': 'button', 'title': 'Button', 'stories': []},
          ],
          changes: {'button': ComponentChange.modified},
          report: buttonReport,
          verdict: evaluateGate(
            diff: config.diff,
            summary: DiffSummary.fromReport(buttonReport),
            approved: false,
            axes: axes,
          ),
          links: StudioLinks(
            siteUrl: 'https://cdn.example.com/ds',
            ctx: glCtx,
            changedIds: const ['button'],
          ),
          axes: axes,
          aiSummary: aiSummary,
          figmaColumn: figmaColumn,
          readingColumn: readingColumn,
          details: details,
        );

    test('comment without new axes is byte-identical to the F0 baseline', () {
      expect(buttonComment(), _buttonCommentSnapshot);
      // A visual-only axes object (what F0 writes) changes nothing either.
      expect(
        buttonComment(
          axes: ReviewAxes(
            visual: ReviewAxis.visual(
              enabled: true,
              summary: DiffSummary.fromReport(buttonReport),
            ),
            figma: const ReviewAxis(),
          ),
        ),
        _buttonCommentSnapshot,
      );
      final empty = buildPrComment(
        ctx: ghCtx,
        config: config,
        head: const [],
        base: const [],
        changes: const {},
        report: null,
        verdict: evaluateGate(
          diff: config.diff,
          summary: null,
          approved: false,
        ),
        links: StudioLinks(siteUrl: '', ctx: ghCtx, changedIds: const []),
      );
      expect(empty, _emptyCommentSnapshot);
    });

    test('axis slots add columns, the AI line and ordered details', () {
      final md = buttonComment(
        aiSummary: '> AI: radius change looks intentional.',
        figmaColumn: {'button': '🟡 4.1%'},
        readingColumn: const {},
        details: [
          CommentDetails(
            block: CommentBlock.figma,
            summary: 'Figma: divergent tokens',
            items: 1,
            render: (_) => 'figma body',
          ),
          CommentDetails(
            block: CommentBlock.impact,
            summary: 'Impact (2 dependents)',
            items: 2,
            render: (_) => 'impact body',
          ),
        ],
      );
      expect(
        md,
        contains(
          '| Componente | Alteração | Variações | Diferença visual | Figma | Leitura '
          '| Links |',
        ),
      );
      expect(md, contains('| 🔴 2.50% (1/3) | 🟡 4.1% | — | [Comparar]'));
      expect(md, contains('> AI: radius change looks intentional.\n'));
      expect(md.indexOf('impact body'), lessThan(md.indexOf('figma body')));
      expect(
        md.indexOf('figma body'),
        lessThan(md.indexOf('Para aprovar estas alterações visuais')),
      );
    });

    test('comment stays under 60,000 characters with many components', () {
      final ids = [for (var i = 0; i < 150; i++) 'component_$i'];
      final comps = [
        for (final id in ids) {'id': id, 'title': 'Title $id', 'stories': []},
      ];
      final report = {
        'summary': {
          'changedComponents': ids.length,
          'changedStories': ids.length,
          'totalStories': ids.length,
          'maxContentDiffPercent': 9.0,
        },
        'components': {
          for (var i = 0; i < ids.length; i++)
            ids[i]: {
              'status': 'changed',
              'maxContentDiffPercent': (i % 90) / 10,
              'changedStories': 1,
              'totalStories': 1,
            },
        },
      };
      String build(List<CommentDetails> details) => buildPrComment(
            ctx: ghCtx,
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
              ctx: ghCtx,
              changedIds: ids,
            ),
            details: details,
          );

      final md = build(const []);
      expect(md.length, lessThanOrEqualTo(maxCommentLength));
      expect(md, contains('<summary>+145 outros componentes</summary>'));
      expect(
        md,
        matches(RegExp(r'\+\d+ outros componentes, veja no Morphix')),
      );
      expect(
        md,
        endsWith(
            '<sub>Publicado por [esta execução](${ghCtx.runUrl}).</sub>\n'),
      );

      final withDetails = build([
        for (final block in CommentBlock.values)
          CommentDetails(
            block: block,
            summary: 'Block ${block.name}',
            items: 300,
            render: (budget) => 'x' * 70000,
          ),
      ]);
      expect(withDetails.length, lessThanOrEqualTo(maxCommentLength));
      for (final block in CommentBlock.values) {
        expect(withDetails, contains('<summary>Block ${block.name}</summary>'));
      }
      expect(withDetails, contains('300 item(ns), veja no Morphix Studio.'));
    });

    test(
      'details fill the budget in the fixed order and get stubbed after',
      () {
        const bodies = {
          CommentBlock.impact: 'i',
          CommentBlock.explain: 'e',
          CommentBlock.figma: 'f',
        };
        const sizes = {
          CommentBlock.impact: 3000,
          CommentBlock.explain: 3000,
          CommentBlock.figma: 1000,
        };
        final md = buildPrComment(
          ctx: glCtx,
          config: config,
          head: const [],
          base: const [],
          changes: const {},
          report: null,
          verdict: evaluateGate(
            diff: config.diff,
            summary: null,
            approved: false,
          ),
          links: StudioLinks(siteUrl: '', ctx: glCtx, changedIds: const []),
          maxLength: 5000,
          details: [
            for (final block in CommentBlock.values.reversed)
              if (bodies.containsKey(block))
                CommentDetails(
                  block: block,
                  summary: block.name,
                  items: 7,
                  render: (_) => bodies[block]! * sizes[block]!,
                ),
          ],
        );
        expect(md.length, lessThanOrEqualTo(5000));
        // impact is first and fits; explain no longer fits and becomes a
        // stub; figma, smaller, still fits in what is left.
        expect(md, contains('i' * 3000));
        expect(md, isNot(contains('e' * 3000)));
        expect(md, contains('<summary>explain</summary>\n\n7 item(ns)'));
        expect(md, contains('f' * 1000));
        expect(
          md.indexOf('<summary>impact'),
          lessThan(md.indexOf('<summary>explain')),
        );
        expect(
          md.indexOf('<summary>explain'),
          lessThan(md.indexOf('<summary>figma')),
        );
      },
    );

    group('G2 impact block in the comment', () {
      final impact = GraphImpact.fromJson({
        'schemaVersion': 1,
        'components': {
          for (var i = 0; i < 300; i++)
            'c${i.toString().padLeft(3, '0')}': {
              'role': 'dependent',
              'via': ['DsSpacing'],
              'path': ['Widget$i', 'DsSpacing'],
              'depth': 1,
            },
        },
      });
      final cross = crossImpact(impact, {
        'components': {
          'c000': {'status': 'changed', 'totalStories': 1},
          'c001': {'status': 'unchanged', 'totalStories': 1},
        },
      });

      test(
        '300 dependents stay under the limit and the diagram goes first',
        () {
          final withDiagram = buttonComment(
            details: [buildImpactDetails(impact, cross: cross, mermaid: true)!],
          );
          expect(withDiagram.length, lessThanOrEqualTo(maxCommentLength));

          final plain = buttonComment(
            details: [buildImpactDetails(impact, cross: cross)!],
          );
          expect(plain, isNot(contains('```mermaid')));
          expect(plain, contains('- **c299** (`c299`)'));

          // With a limit that fits the lines but not the diagram on top, the
          // diagram is dropped and every line stays.
          String build(CommentDetails block, {int? maxLength}) =>
              buildPrComment(
                ctx: glCtx,
                config: config,
                head: const [],
                base: const [],
                changes: const {},
                report: null,
                verdict: evaluateGate(
                  diff: config.diff,
                  summary: null,
                  approved: false,
                ),
                links: StudioLinks(
                  siteUrl: '',
                  ctx: glCtx,
                  changedIds: const [],
                ),
                maxLength: maxLength ?? maxCommentLength,
                details: [block],
              );
          final lines = build(buildImpactDetails(impact, cross: cross)!);
          final tight = build(
            buildImpactDetails(impact, cross: cross, mermaid: true)!,
            maxLength: lines.length,
          );
          expect(tight, isNot(contains('```mermaid')));
          expect(tight, contains('- **c299** (`c299`)'));
          expect(tight, isNot(contains('see them in Morphix Studio')));
        },
      );

      test('without the new axes the comment keeps the snapshot', () {
        expect(buttonComment(), _buttonCommentSnapshot);
        expect(buttonComment(details: const []), _buttonCommentSnapshot);
        final small = GraphImpact.fromJson({'schemaVersion': 1});
        expect(buildImpactDetails(small), isNull);
        expect(buildImpactDetails(small, mermaid: true), isNull);
      });
    });

    test('CommentState reads old comments and round-trips axes', () {
      const old = '<!-- morphix-state {"sha":"abc","studioUrl":"https://x",'
          '"summary":{"changedComponents":2,"changedStories":3,'
          '"totalStories":9,"maxContentDiffPercent":4.5}} -->';
      final s = CommentState.parse('$prCommentMarker\n$old\n## Morphix')!;
      expect(s.sha, 'abc');
      expect(s.summary!.changedStories, 3);
      expect(s.axes, isNull);

      const visualOnly = CommentState(
        sha: 'abc',
        studioUrl: 'https://x',
        axes: ReviewAxes(visual: ReviewAxis(enabled: true)),
      );
      expect(visualOnly.encode(), isNot(contains('axes')));

      const withFigma = CommentState(
        sha: 'abc',
        axes: ReviewAxes(
          visual: ReviewAxis(enabled: true, data: {'maxPercent': 1.5}),
          figma: ReviewAxis(
            enabled: true,
            data: {'blocking': 2, 'warnings': 1},
          ),
          explain: ReviewAxis(
            enabled: true,
            data: {'mode': 'deterministic -->'},
          ),
        ),
      );
      final encoded = withFigma.encode();
      expect(encoded.indexOf(' -->'), encoded.length - 4);
      final back = CommentState.parse('x\n$encoded\ny')!;
      expect(back.axes!.figma!.count(FigmaAxisKeys.blocking), 2);
      expect(back.axes!.figma!.count(FigmaAxisKeys.warnings), 1);
      expect(back.axes!.explain!.data['mode'], 'deterministic -->');
      expect(back.axes!.impact!.enabled, isFalse);
      expect(back.axes!.visual!.data['maxPercent'], 1.5);
    });

    group('evaluateGate per axis', () {
      const strict = DiffConfig(failOnChanges: true);
      const changed = DiffSummary(
        changedComponents: 1,
        changedStories: 2,
        totalStories: 10,
        maxPercent: 3.5,
      );
      const none = DiffSummary(
        changedComponents: 0,
        changedStories: 0,
        totalStories: 4,
        maxPercent: 0,
      );
      ReviewAxes figma({int blocking = 0, int warnings = 0}) => ReviewAxes(
            figma: ReviewAxis(
              enabled: true,
              data: {'blocking': blocking, 'warnings': warnings},
            ),
          );

      test('identical without new axes', () {
        for (final diff in const [DiffConfig(), strict]) {
          for (final summary in const [null, none, changed]) {
            for (final approved in const [false, true]) {
              final before = evaluateGate(
                diff: diff,
                summary: summary,
                approved: approved,
              );
              for (final axes in [
                const ReviewAxes(),
                const ReviewAxes(
                  impact: ReviewAxis(enabled: true, data: {'dependents': 9}),
                  explain: ReviewAxis(enabled: true),
                  figma: ReviewAxis(data: {'blocking': 3}),
                ),
                figma(),
              ]) {
                final after = evaluateGate(
                  diff: diff,
                  summary: summary,
                  approved: approved,
                  axes: axes,
                );
                expect(after.state, before.state);
                expect(after.title, before.title);
                expect(after.summary, before.summary);
              }
            }
          }
        }
      });

      test('Figma at block level blocks with MX-604 until approved', () {
        final v = evaluateGate(
          diff: const DiffConfig(),
          summary: none,
          approved: false,
          axes: figma(blocking: 1),
        );
        expect(v.state, GateState.blocked);
        expect(v.title, startsWith('MX-604'));
        expect(
          evaluateGate(
            diff: const DiffConfig(),
            summary: null,
            approved: false,
            axes: figma(blocking: 1),
          ).state,
          GateState.blocked,
        );
        expect(
          evaluateGate(
            diff: strict,
            summary: changed,
            approved: true,
            axes: figma(blocking: 1),
          ).state,
          GateState.approved,
        );
      });

      test('worst state wins and mentions the other axis', () {
        final warn = evaluateGate(
          diff: const DiffConfig(),
          summary: none,
          approved: false,
          axes: figma(warnings: 2),
        );
        expect(warn.state, GateState.pending);
        final both = evaluateGate(
          diff: strict,
          summary: changed,
          approved: false,
          axes: figma(warnings: 2),
        );
        expect(both.state, GateState.blocked);
        expect(both.title, startsWith('MX-501'));
        expect(both.summary, contains('Também: Divergências do Figma'));
        final error = evaluateGate(
          diff: strict,
          summary: changed,
          approved: false,
          error: MorphixCiError.of(MorphixCiCode.buildFailed),
          axes: figma(blocking: 1),
        );
        expect(error.state, GateState.failed);
      });

      test('the comment says that approving also accepts Figma', () {
        final axes = figma(blocking: 1);
        final md = buttonComment(axes: axes);
        expect(md,
            contains('A aprovação também aceita as divergências do Figma.'));
        expect(CommentState.parse(md)!.axes!.figma!.enabled, isTrue);
      });
    });

    test('buildReview and writeReview produce morphix-review.json', () {
      final dir = Directory.systemTemp.createTempSync('morphix_review_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final review = buildReview(
        sha: 'headsha',
        baseSha: 'basesha',
        visualEnabled: true,
        changes: {
          'button': ComponentChange.modified,
          'old': ComponentChange.removed,
        },
        report: {
          ...buttonReport,
          'components': {
            ...(buttonReport['components']! as Map),
            'card': {'status': 'unchanged'},
          },
        },
      );
      final file = writeReview(dir.path, review);
      expect(file.path, endsWith('/$reviewFileName'));
      final json = jsonDecode(file.readAsStringSync()) as Map;
      expect(json['schemaVersion'], 1);
      expect(json['sha'], 'headsha');
      expect(json['baseSha'], 'basesha');
      final axes = json['axes'] as Map;
      expect(axes['visual'], {
        'enabled': true,
        'changedComponents': 1,
        'changedStories': 1,
        'totalStories': 3,
        'maxPercent': 2.5,
      });
      for (final axis in ['impact', 'explain', 'figma']) {
        expect(axes[axis], {'enabled': false});
      }
      final comps = json['components'] as Map;
      expect(comps.keys.toList(), ['button', 'old', 'card']);
      expect(comps['button'], {
        'change': 'modified',
        'visual': {'status': 'changed', 'maxContentDiffPercent': 2.5},
        'impact': null,
        'explain': null,
        'figma': null,
      });
      expect((comps['old'] as Map)['visual'], isNull);
      expect((comps['card'] as Map).containsKey('change'), isFalse);

      final read = readReview(file.path)!;
      expect(read.axes.visual!.count('changedStories'), 1);
      expect(read.components['button']!.change, 'modified');
      expect(readReview('${dir.path}/missing.json'), isNull);

      final noDiff = buildReview(
        sha: 's',
        baseSha: '',
        visualEnabled: true,
        changes: const {},
        report: null,
      );
      expect(
        noDiff.toJson()['axes'],
        containsPair('visual', {'enabled': true}),
      );

      final withImpact = review.withAxis(
        'impact',
        const ReviewAxis(enabled: true, data: {'dependents': 1}),
        components: {
          'card': {'role': 'dependent'},
        },
      );
      expect(withImpact.axes.hasExtraAxes, isTrue);
      expect(withImpact.components['card']!.impact, {'role': 'dependent'});
      expect(withImpact.components['card']!.visual, {'status': 'unchanged'});
    });

    test('writeReview then readReview round-trips the whole review', () {
      final dir = Directory.systemTemp.createTempSync('morphix_review_rt_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final review = buildReview(
        sha: 'headsha',
        baseSha: 'basesha',
        visualEnabled: true,
        changes: {'button': ComponentChange.modified},
        report: buttonReport,
      ).withAxis(
        'impact',
        const ReviewAxis(enabled: true, data: {'dependents': 1}),
        components: {
          'button': {'role': 'changed'},
        },
      );
      final file = writeReview(dir.path, review);
      expect(readReview(file.path)!.toJson(), review.toJson());
    });

    test('withAxis fills figma with per-component data', () {
      final review = MorphixReview(
        sha: 's',
        baseSha: 'b',
        components: const {'button': ComponentReview(change: 'modified')},
      );
      final filled = review.withAxis(
        'figma',
        const ReviewAxis(enabled: true, data: {'blocking': 1, 'warnings': 0}),
        components: {
          'button': {'status': 'divergent'},
          'card': {'status': 'ok'},
        },
      );
      final json = filled.toJson();
      expect((json['axes']! as Map)['figma'], {
        'enabled': true,
        'blocking': 1,
        'warnings': 0,
      });
      final comps = json['components']! as Map;
      expect(comps['button'], containsPair('figma', {'status': 'divergent'}));
      expect(comps['button'], containsPair('change', 'modified'));
      expect(comps['card'], containsPair('figma', {'status': 'ok'}));
      expect(review.axes.figma, isNull);
    });

    test('withAxis rejects an unknown axis', () {
      const review = MorphixReview(sha: 's', baseSha: 'b');
      expect(
        () => review.withAxis('graph', const ReviewAxis(enabled: true)),
        throwsArgumentError,
      );
    });
  });

  group('GitHubFeedback.setStatus', () {
    test('falls back to Commit Status when check-runs returns 403', () async {
      final calls =
          <({String method, String path, Map<String, Object?> body})>[];
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen((req) async {
        final raw = await utf8.decoder.bind(req).join();
        final body = raw.isEmpty
            ? <String, Object?>{}
            : (jsonDecode(raw) as Map<String, Object?>);
        calls.add((method: req.method, path: req.uri.path, body: body));
        if (req.uri.path.endsWith('/check-runs')) {
          req.response
            ..statusCode = HttpStatus.forbidden
            ..write(
                '{"message":"Resource not accessible by personal access token"}');
        } else {
          req.response
            ..statusCode = HttpStatus.created
            ..write('{"state":"failure"}');
        }
        await req.response.close();
      });

      final fb = GitHubFeedback(
        CiContext(
          provider: CiProvider.github,
          event: CiEvent.pullRequest,
          branch: 'feat/x',
          sha: 'abc123',
          baseBranch: 'main',
          prNumber: '17',
          repoSlug: 'org/ds',
          token: 'ghp_tok',
          apiUrl: 'http://127.0.0.1:${server.port}',
        ),
      );
      await fb.setStatus(
        const GateVerdict(GateState.blocked, 'Visual changes blocked', 'diff'),
        targetUrl: 'https://previews.example.com',
      );

      expect(calls, hasLength(2));
      expect(calls[0].method, 'POST');
      expect(calls[0].path, '/repos/org/ds/check-runs');
      expect(calls[1].method, 'POST');
      expect(calls[1].path, '/repos/org/ds/statuses/abc123');
      expect(calls[1].body['state'], 'failure');
      expect(calls[1].body['context'], reviewStatusName);
      expect(calls[1].body['target_url'], 'https://previews.example.com');
      expect(calls[1].body['description'], 'Visual changes blocked');
    });

    test('PAT fallback never leaves an informational status pending', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final states = <String>[];
      server.listen((req) async {
        final raw = await utf8.decoder.bind(req).join();
        if (req.uri.path.endsWith('/check-runs')) {
          req.response.statusCode = HttpStatus.forbidden;
        } else {
          states.add((jsonDecode(raw) as Map)['state'] as String);
          req.response.statusCode = HttpStatus.created;
          req.response.write('{}');
        }
        await req.response.close();
      });

      final fb = GitHubFeedback(
        CiContext(
          provider: CiProvider.github,
          event: CiEvent.pullRequest,
          branch: 'feat/x',
          sha: 'abc123',
          baseBranch: 'main',
          prNumber: '17',
          repoSlug: 'org/ds',
          token: 'ghp_tok',
          apiUrl: 'http://127.0.0.1:${server.port}',
        ),
      );
      await fb.setStatus(
        const GateVerdict(GateState.pending, 'Informational', 'diff'),
      );

      expect(states, ['success']);
    });
  });

  group('GitHubFeedback.previewUrl', () {
    CiContext contextFor(HttpServer server) => CiContext(
          provider: CiProvider.github,
          event: CiEvent.pullRequest,
          branch: 'feat/x',
          sha: 'abc123',
          baseBranch: 'main',
          prNumber: '17',
          repoSlug: 'org/ds',
          token: 'ghp_tok',
          apiUrl: 'http://127.0.0.1:${server.port}',
        );

    test('returns the base URL when repository metadata has Pages enabled',
        () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) async {
        expect(request.method, 'GET');
        expect(request.uri.path, '/repos/org/ds');
        request.response
          ..statusCode = HttpStatus.ok
          ..write('{"has_pages":true}');
        await request.response.close();
      });

      final url = await GitHubFeedback(contextFor(server)).previewUrl(
        const PreviewsConfig(),
        'https://org.github.io/ds',
      );

      expect(url, 'https://org.github.io/ds');
    });

    test('returns an empty URL when repository metadata disables Pages',
        () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) async {
        request.response
          ..statusCode = HttpStatus.ok
          ..write('{"has_pages":false}');
        await request.response.close();
      });

      final url = await GitHubFeedback(contextFor(server)).previewUrl(
        const PreviewsConfig(),
        'https://org.github.io/ds',
      );

      expect(url, isEmpty);
    });

    test('returns an empty URL when repository metadata responds with an error',
        () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) async {
        request.response
          ..statusCode = HttpStatus.forbidden
          ..write('{"message":"forbidden"}');
        await request.response.close();
      });

      final url = await GitHubFeedback(contextFor(server)).previewUrl(
        const PreviewsConfig(),
        'https://org.github.io/ds',
      );

      expect(url, isEmpty);
    });

    test('keeps the base URL for an explicit URL or a non-Pages target',
        () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      var requests = 0;
      server.listen((request) async {
        requests++;
        request.response
          ..statusCode = HttpStatus.ok
          ..write('{"has_pages":false}');
        await request.response.close();
      });
      final fb = GitHubFeedback(contextFor(server));

      expect(
        await fb.previewUrl(
          const PreviewsConfig(publicUrl: 'https://cdn.example.com'),
          'https://cdn.example.com',
        ),
        'https://cdn.example.com',
      );
      expect(
        await fb.previewUrl(
          const PreviewsConfig(target: PreviewTargetKind.artifact),
          'https://org.github.io/ds',
        ),
        'https://org.github.io/ds',
      );
      expect(requests, 0);
    });
  });

  test('PR comment explains unavailable GitHub Pages without artifact links', () {
    const ctx = CiContext(
      provider: CiProvider.github,
      event: CiEvent.pullRequest,
      branch: 'feat/x',
      sha: 'abc123',
      baseBranch: 'main',
      prNumber: '17',
      repoSlug: 'org/ds',
    );
    const config = MorphixCiConfig(rootDir: '/repo');
    final comment = buildPrComment(
      ctx: ctx,
      config: config,
      head: const [],
      base: const [],
      changes: const {},
      report: null,
      verdict: evaluateGate(diff: config.diff, summary: null, approved: false),
      links: StudioLinks(
        siteUrl: '',
        pagesUnavailable: true,
        ctx: ctx,
        changedIds: const [],
      ),
    );

    expect(comment, contains('GitHub Pages'));
    expect(comment, isNot(contains('morphix-site')));
    expect(comment, isNot(contains('artefato')));
    expect(comment, isNot(contains('[**Abrir no Morphix Studio**]')));
  });
}

/// PR comment of `ci_report.dart` before the F0 axis slots existed.
const _buttonCommentSnapshot = r'''<!-- morphix-pr-compare -->
<!-- morphix-state {"sha":"headsha1234567","studioUrl":"https://cdn.example.com/ds/?compare=1&component=button&base=main&head=feat-a&vbase=basesha12345&vhead=headsha12345&changed=button&prUrl=https%3A%2F%2Fgitlab.com%2Fg%2Fp%2F-%2Fmerge_requests%2F5&mode=diff","summary":{"changedComponents":1,"changedStories":1,"totalStories":3,"maxContentDiffPercent":2.5}} -->
## Revisão visual do Morphix

👀 **Alterações visuais detectadas (informativo).** 1 componente(s), 1 variação(ões), até 2.50%. Revise no Morphix Studio e adicione a etiqueta "morphix-approved" para aprovar.

**Base** main → **Head** feat/a

[**Abrir no Morphix Studio**](https://cdn.example.com/ds/?compare=1&component=button&base=main&head=feat-a&vbase=basesha12345&vhead=headsha12345&changed=button&prUrl=https%3A%2F%2Fgitlab.com%2Fg%2Fp%2F-%2Fmerge_requests%2F5&mode=diff)

| Componente | Alteração | Variações | Diferença visual | Links |
| --- | :---: | :---: | :---: | --- |
| **Button** | modificado | 0 | 🔴 2.50% (1/3) | [Comparar](https://cdn.example.com/ds/?compare=1&component=button&base=main&head=feat-a&vbase=basesha12345&vhead=headsha12345&changed=button&prUrl=https%3A%2F%2Fgitlab.com%2Fg%2Fp%2F-%2Fmerge_requests%2F5&mode=diff) · [Base](https://cdn.example.com/ds/main/button?v=basesha12345) · [Head](https://cdn.example.com/ds/feat-a/button?v=headsha12345) |

Para aprovar estas alterações visuais, adicione a etiqueta `morphix-approved`.
''';

const _emptyCommentSnapshot = r'''<!-- morphix-pr-compare -->
<!-- morphix-state {"sha":"headsha1234567","studioUrl":""} -->
## Revisão visual do Morphix

ℹ️ **Comparação visual não realizada nesta execução.** A versão base ainda não foi publicada ou a comparação está desativada.

**Base** main → **Head** feat/a

As prévias foram salvas no artefato `morphix-site` desta execução. Baixe-o e abra `index.html` usando um servidor estático.

Nenhum componente foi alterado nesta pull request.

<sub>Publicado por [esta execução](https://github.com/o/r/actions/runs/1).</sub>
''';
