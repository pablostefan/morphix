import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_config.dart';
import 'package:morphix/src/ci/ci_context.dart';
import 'package:morphix/src/ci/ci_cross.dart';
import 'package:morphix/src/ci/ci_diff.dart';
import 'package:morphix/src/ci/ci_errors.dart';
import 'package:morphix/src/ci/ci_impact.dart';
import 'package:morphix/src/ci/ci_impact_center.dart';
import 'package:morphix/src/ci/ci_review.dart';
import 'package:morphix/src/ci/ci_targets.dart';
import 'package:morphix/src/generator/morphix_doctor.dart';

class _ThrowingHttpClient implements HttpClient {
  _ThrowingHttpClient(this.error);

  final Object error;

  @override
  set connectionTimeout(Duration? value) {}

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    throw error;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('MorphixCiConfig impact_center YAML parsing', () {
    test('defaults when impact_center block is missing', () {
      final config = MorphixCiConfig.fromYaml(
        'title: My DS\n',
        rootDir: '/tmp/ds',
      );
      final ic = config.impactCenter;
      expect(ic.enabled, isFalse);
      expect(ic.storage, ImpactCenterStorage.staticSite);
      expect(ic.apiUrl, isEmpty);
      expect(ic.apiTokenEnv, 'MORPHIX_IMPACT_TOKEN');
      expect(ic.retentionDays, 90);
      expect(ic.risk.mediumImpacted, 5);
      expect(ic.risk.highImpacted, 25);
      expect(ic.cuts.enabled, isTrue);
      expect(ic.cuts.refPatterns, ['v*-rc.*', 'rc/*', 'release/*']);
      expect(ic.cuts.maxCuts, 30);
      expect(ic.teams.enabled, isFalse);
      expect(ic.teams.webhookEnv, 'MORPHIX_TEAMS_WEBHOOK');
      expect(ic.teams.onPr, TeamsPrNotifyMode.always);
      expect(ic.teams.onCut, isTrue);
      expect(ic.teams.maxItems, 8);
    });

    test('parses full valid static impact_center block', () {
      final config = MorphixCiConfig.fromYaml('''
impact_center:
  enabled: true
  storage: static
  retention_days: 60
  risk:
    medium_impacted: 3
    high_impacted: 15
  cuts:
    enabled: false
    ref_patterns:
      - v*-rc.*
      - hotfix/*
    max_cuts: 12
  notifications:
    teams:
      enabled: true
      webhook_env: CUSTOM_TEAMS_HOOK
      on_pr: high_risk
      on_cut: false
      max_items: 5
''', rootDir: '/tmp/ds');
      final ic = config.impactCenter;
      expect(ic.enabled, isTrue);
      expect(ic.storage, ImpactCenterStorage.staticSite);
      expect(ic.retentionDays, 60);
      expect(ic.risk.mediumImpacted, 3);
      expect(ic.risk.highImpacted, 15);
      expect(ic.cuts.enabled, isFalse);
      expect(ic.cuts.refPatterns, ['v*-rc.*', 'hotfix/*']);
      expect(ic.cuts.maxCuts, 12);
      expect(ic.teams.enabled, isTrue);
      expect(ic.teams.webhookEnv, 'CUSTOM_TEAMS_HOOK');
      expect(ic.teams.onPr, TeamsPrNotifyMode.highRisk);
      expect(ic.teams.onCut, isFalse);
      expect(ic.teams.maxItems, 5);
    });

    test('parses full valid api impact_center block', () {
      final config = MorphixCiConfig.fromYaml('''
impact_center:
  enabled: true
  storage: api
  api_url: https://impact.example.com/
  api_token_env: MY_IMPACT_API_TOKEN
  retention_days: 120
  risk:
    medium_impacted: 10
    high_impacted: 40
  cuts:
    enabled: true
    max_cuts: 50
  notifications:
    teams:
      enabled: true
      on_pr: changed_only
      on_cut: true
''', rootDir: '/tmp/ds');
      final ic = config.impactCenter;
      expect(ic.enabled, isTrue);
      expect(ic.storage, ImpactCenterStorage.api);
      expect(ic.apiUrl, 'https://impact.example.com');
      expect(ic.apiTokenEnv, 'MY_IMPACT_API_TOKEN');
      expect(ic.retentionDays, 120);
      expect(ic.risk.mediumImpacted, 10);
      expect(ic.risk.highImpacted, 40);
      expect(ic.cuts.enabled, isTrue);
      expect(ic.cuts.maxCuts, 50);
      expect(ic.teams.enabled, isTrue);
      expect(ic.teams.onPr, TeamsPrNotifyMode.changedOnly);
      expect(ic.teams.onCut, isTrue);
    });

    test('throws MX-102 on invalid impact_center configurations', () {
      void expectInvalid(String yaml, String reason) {
        expect(
          () => MorphixCiConfig.fromYaml(yaml, rootDir: '/tmp/ds'),
          throwsA(
            isA<MorphixCiError>().having(
              (e) => e.code,
              'code',
              MorphixCiCode.configInvalid,
            ),
          ),
          reason: reason,
        );
      }

      expectInvalid('''
impact_center:
  enabled: true
  storage: s3
''', 'invalid storage');

      expectInvalid('''
impact_center:
  enabled: true
  storage: api
''', 'storage api without api_url');

      expectInvalid('''
impact_center:
  enabled: true
  risk:
    medium_impacted: 20
    high_impacted: 10
''', 'high_impacted < medium_impacted');

      expectInvalid('''
impact_center:
  enabled: true
  retention_days: -1
''', 'negative retention_days');

      expectInvalid('''
impact_center:
  enabled: true
  notifications:
    teams:
      on_pr: sometimes
''', 'invalid on_pr');

      expectInvalid('''
impact_center:
  enabled: true
  cuts:
    max_cuts: 0
''', 'max_cuts < 1');
    });
  });

  group('evaluateImpactRisk', () {
    const riskConfig = ImpactRiskConfig(mediumImpacted: 5, highImpacted: 25);

    test('returns low when nothing changed', () {
      final result = evaluateImpactRisk(config: riskConfig);
      expect(result.level, ImpactRiskLevels.low);
      expect(result.reasons, isEmpty);
    });

    test('returns medium with exact reasons for medium triggers', () {
      final byComponents = evaluateImpactRisk(
        config: riskConfig,
        changedComponents: 1,
      );
      expect(byComponents.level, ImpactRiskLevels.medium);
      expect(byComponents.reasons, ['changed_components']);

      final byTokens = evaluateImpactRisk(
        config: riskConfig,
        tokensChanged: 1,
      );
      expect(byTokens.level, ImpactRiskLevels.medium);
      expect(byTokens.reasons, ['tokens_changed']);

      final byVisual = evaluateImpactRisk(
        config: riskConfig,
        visuallyChanged: 2,
      );
      expect(byVisual.level, ImpactRiskLevels.medium);
      expect(byVisual.reasons, ['visual_changes']);

      final byImpacted = evaluateImpactRisk(
        config: riskConfig,
        internalImpacted: 5,
      );
      expect(byImpacted.level, ImpactRiskLevels.medium);
      expect(byImpacted.reasons, ['impacted_medium_threshold']);

      final combined = evaluateImpactRisk(
        config: riskConfig,
        internalImpacted: 6,
        changedComponents: 2,
        tokensChanged: 1,
        visuallyChanged: 3,
      );
      expect(combined.level, ImpactRiskLevels.medium);
      expect(combined.reasons, [
        'impacted_medium_threshold',
        'changed_components',
        'tokens_changed',
        'visual_changes',
      ]);
    });

    test('returns high with exact reasons for high triggers', () {
      expect(
        evaluateImpactRisk(config: riskConfig, globalChange: true),
        isA<ImpactRiskResult>()
            .having((r) => r.level, 'level', ImpactRiskLevels.high)
            .having((r) => r.reasons, 'reasons', ['global_change']),
      );

      expect(
        evaluateImpactRisk(config: riskConfig, removedComponents: 1),
        isA<ImpactRiskResult>()
            .having((r) => r.level, 'level', ImpactRiskLevels.high)
            .having((r) => r.reasons, 'reasons', ['removed_components']),
      );

      expect(
        evaluateImpactRisk(config: riskConfig, internalImpacted: 25),
        isA<ImpactRiskResult>()
            .having((r) => r.level, 'level', ImpactRiskLevels.high)
            .having((r) => r.reasons, 'reasons', ['impacted_high_threshold']),
      );

      expect(
        evaluateImpactRisk(config: riskConfig, unexpectedVisual: 1),
        isA<ImpactRiskResult>()
            .having((r) => r.level, 'level', ImpactRiskLevels.high)
            .having((r) => r.reasons, 'reasons', ['unexpected_visual']),
      );

      expect(
        evaluateImpactRisk(config: riskConfig, blockingA11y: 2),
        isA<ImpactRiskResult>()
            .having((r) => r.level, 'level', ImpactRiskLevels.high)
            .having((r) => r.reasons, 'reasons', ['blocking_a11y']),
      );

      expect(
        evaluateImpactRisk(config: riskConfig, blockingFuzz: 1),
        isA<ImpactRiskResult>()
            .having((r) => r.level, 'level', ImpactRiskLevels.high)
            .having((r) => r.reasons, 'reasons', ['blocking_fuzz']),
      );

      final allHigh = evaluateImpactRisk(
        config: riskConfig,
        globalChange: true,
        removedComponents: 1,
        internalImpacted: 30,
        unexpectedVisual: 1,
        blockingA11y: 1,
        blockingFuzz: 1,
        changedComponents: 4,
      );
      expect(allHigh.level, ImpactRiskLevels.high);
      expect(allHigh.reasons, [
        'global_change',
        'removed_components',
        'impacted_high_threshold',
        'unexpected_visual',
        'blocking_a11y',
        'blocking_fuzz',
      ]);
    });
  });

  group('CiContext Impact Center metadata extraction', () {
    test('extracts prTitle, prAuthor, prMerged and refType from GitHub PR JSON', () {
      final tempDir = Directory.systemTemp.createTempSync('morphix_ctx_gh_');
      addTearDown(() => tempDir.deleteSync(recursive: true));
      final eventFile = File('${tempDir.path}/event.json')
        ..writeAsStringSync(
          jsonEncode({
            'action': 'closed',
            'pull_request': {
              'number': 42,
              'title': 'feat: update primary button tokens',
              'html_url': 'https://github.com/acme/ds/pull/42',
              'merged': true,
              'user': {'login': 'alice'},
              'head': {'ref': 'feat/button-tokens', 'sha': 'abcdef1234567890'},
              'base': {'ref': 'main', 'sha': '1234567890abcdef'},
            },
          }),
        );

      final ctx = CiContext.detect(
        env: {
          'GITHUB_ACTIONS': 'true',
          'GITHUB_EVENT_NAME': 'pull_request',
          'GITHUB_EVENT_PATH': eventFile.path,
          'GITHUB_REPOSITORY': 'acme/ds',
          'GITHUB_RUN_ID': '999',
        },
      );

      expect(ctx.provider, CiProvider.github);
      expect(ctx.event, CiEvent.pullRequestClosed);
      expect(ctx.prNumber, '42');
      expect(ctx.prTitle, 'feat: update primary button tokens');
      expect(ctx.prAuthor, 'alice');
      expect(ctx.prMerged, isTrue);
      expect(ctx.refType, 'branch');
      expect(ctx.branch, 'feat/button-tokens');
      expect(ctx.baseBranch, 'main');
    });

    test('extracts refType tag on GitHub tag push', () {
      final ctx = CiContext.detect(
        env: {
          'GITHUB_ACTIONS': 'true',
          'GITHUB_EVENT_NAME': 'push',
          'GITHUB_REF': 'refs/tags/v1.4.0-rc.1',
          'GITHUB_REF_TYPE': 'tag',
          'GITHUB_SHA': 'deadbeef12345678',
          'GITHUB_REPOSITORY': 'acme/ds',
          'GITHUB_RUN_ID': '1001',
        },
      );

      expect(ctx.provider, CiProvider.github);
      expect(ctx.event, CiEvent.push);
      expect(ctx.refType, 'tag');
      expect(ctx.branch, 'v1.4.0-rc.1');
    });

    test('extracts metadata from local environment variables', () {
      final ctx = CiContext.detect(
        env: {
          'MORPHIX_BRANCH': 'feat/local',
          'MORPHIX_BASE_BRANCH': 'main',
          'MORPHIX_SHA': '1111222233334444',
          'MORPHIX_PR_NUMBER': '77',
          'MORPHIX_PR_TITLE': 'Local PR title',
          'MORPHIX_PR_AUTHOR': 'bob',
          'MORPHIX_PR_MERGED': 'true',
          'MORPHIX_REF_TYPE': 'tag',
        },
      );

      expect(ctx.provider, CiProvider.local);
      expect(ctx.event, CiEvent.pullRequest);
      expect(ctx.prTitle, 'Local PR title');
      expect(ctx.prAuthor, 'bob');
      expect(ctx.prMerged, isTrue);
      expect(ctx.refType, 'tag');
    });
  });

  group('buildImpactInventory & buildImpactPrDetail', () {
    test('buildImpactInventory computes counts, flags, dependentsCount and graphNodeId', () {
      final manifestJson = <String, Object?>{
        'components': [
          {
            'id': 'ds_button',
            'title': 'Button',
            'kind': 'component',
            'category': 'Actions',
            'description': 'Primary action button',
            'stories': [
              {'name': 'Default'},
              {'name': 'Disabled'},
            ],
          },
          {
            'id': 'ds_card',
            'title': 'Card',
            'kind': 'component',
            'category': 'Surfaces',
            'description': '',
            'stories': <Object?>[],
          },
          {
            'id': 'checkout_page',
            'title': 'Checkout Page',
            'kind': 'page',
            'category': 'Pages',
            'description': 'Checkout flow',
            'stories': [
              {'name': 'Default'},
            ],
          },
        ],
      };

      final graphJson = <String, Object?>{
        'schemaVersion': 1,
        'package': 'acme_ds',
        'nodes': [
          {
            'id': 'w:DsButton',
            'kind': 'widget',
            'component': 'ds_button',
          },
          {
            'id': 'w:DsCard',
            'kind': 'widget',
            'component': 'ds_card',
          },
          {
            'id': 'w:CheckoutPage',
            'kind': 'widget',
            'component': 'checkout_page',
          },
          {
            'id': 's:DsButtonStory',
            'kind': 'story',
            'component': 'ds_button_story',
          },
          {
            'id': 'g:DsTheme',
            'kind': 'theme',
            'component': 'ds_theme',
            'global': true,
          },
          {
            'id': 't:primaryColor',
            'kind': 'token',
            'name': 'primaryColor',
            'file': 'lib/src/tokens/colors.dart',
          },
        ],
        'edges': [
          // ds_card depends on ds_button
          {'from': 'w:DsCard', 'to': 'w:DsButton'},
          // checkout_page depends on ds_card (transitive dependent of ds_button)
          {'from': 'w:CheckoutPage', 'to': 'w:DsCard'},
          // story and global nodes must be excluded from dependentsCount
          {'from': 's:DsButtonStory', 'to': 'w:DsButton'},
          {'from': 'g:DsTheme', 'to': 'w:DsButton'},
          // token primaryColor feeds ds_button
          {'from': 'w:DsButton', 'to': 't:primaryColor'},
        ],
      };

      final inventory = buildImpactInventory(
        manifestJson: manifestJson,
        graphJson: graphJson,
        branch: 'main',
        sha: 'abc1234',
        now: DateTime.utc(2026, 6, 1, 12, 0, 0),
      );

      expect(inventory.branch, 'main');
      expect(inventory.sha, 'abc1234');
      expect(inventory.generatedAt, '2026-06-01T12:00:00Z');
      expect(inventory.counts.components, 2);
      expect(inventory.counts.pages, 1);
      expect(inventory.counts.tokens, 1);

      final byId = {for (final item in inventory.items) item.id: item};
      final button = byId['ds_button']!;
      expect(button.package, 'acme_ds');
      expect(button.documented, isTrue);
      expect(button.hasPreview, isTrue);
      expect(button.storyCount, 2);
      expect(button.dependentsCount, 2); // ds_card + checkout_page
      expect(button.graphNodeId, 'w:DsButton');

      final card = byId['ds_card']!;
      expect(card.documented, isFalse);
      expect(card.hasPreview, isFalse);
      expect(card.storyCount, 0);
      expect(card.dependentsCount, 1); // checkout_page
      expect(card.graphNodeId, 'w:DsCard');

      final page = byId['checkout_page']!;
      expect(page.kind, 'page');
      expect(page.dependentsCount, 0);
      expect(page.graphNodeId, 'w:CheckoutPage');

      expect(inventory.tokens.single.id, 't:primaryColor');
      expect(inventory.tokens.single.name, 'primaryColor');
      expect(inventory.tokens.single.file, 'lib/src/tokens/colors.dart');
      expect(inventory.tokens.single.dependentsCount, 3); // ds_button -> ds_card -> checkout_page
    });

    test('buildImpactInventory works in degraded mode when graphJson is null', () {
      final inventory = buildImpactInventory(
        manifestJson: {
          'components': [
            {
              'id': 'ds_badge',
              'title': 'Badge',
              'kind': 'component',
              'description': 'Status badge',
              'stories': [
                {'name': 'Default'},
              ],
            },
          ],
        },
        graphJson: null,
        branch: 'main',
        sha: 'def5678',
        now: DateTime.utc(2026, 6, 1, 12, 0, 0),
      );

      expect(inventory.counts.components, 1);
      expect(inventory.counts.tokens, 0);
      expect(inventory.counts.pages, 0);
      expect(inventory.tokens, isEmpty);
      expect(inventory.items.single.id, 'ds_badge');
      expect(inventory.items.single.documented, isTrue);
      expect(inventory.items.single.hasPreview, isTrue);
      expect(inventory.items.single.dependentsCount, 0);
      expect(inventory.items.single.graphNodeId, isNull);
    });

    test('buildImpactPrDetail populates changedComponents, impacted, nonComponentFiles, pagesImpacted, globals, risk, and externalImpact: null', () {
      const ctx = CiContext(
        provider: CiProvider.github,
        event: CiEvent.pullRequest,
        branch: 'feat/button-tweak',
        sha: '1234567890abcdef',
        baseBranch: 'main',
        baseSha: 'fedcba0987654321',
        prNumber: '108',
        prUrl: 'https://github.com/acme/ds/pull/108',
        prTitle: 'Update Button padding',
        prAuthor: 'carol',
      );

      final headComponents = <Map<String, Object?>>[
        {
          'id': 'ds_button',
          'title': 'Button',
          'kind': 'component',
          'category': 'Actions',
          'sourcePaths': ['lib/src/widgets/ds_button.dart'],
          'previewFiles': ['lib/src/widgets/ds_button.morphix.dart'],
        },
        {
          'id': 'checkout_page',
          'title': 'Checkout Page',
          'kind': 'page',
          'category': 'Pages',
          'sourcePaths': ['lib/src/pages/checkout_page.dart'],
        },
      ];

      final graphJson = <String, Object?>{
        'schemaVersion': 1,
        'nodes': [
          {'id': 'w:DsButton', 'kind': 'widget', 'component': 'ds_button'},
        ],
      };

      const impact = GraphImpact(
        baseAvailable: true,
        maxDepth: 3,
        changed: [
          ImpactChangedSymbol(
            id: 't:spaceMd',
            name: 'spaceMd',
            kind: 'token',
            change: 'modified',
          ),
        ],
        globals: [
          ImpactGlobal(
            id: 'g:DsTheme',
            name: 'DsTheme',
            reason: 'changed',
            components: ['checkout_page'],
            feeders: ['spaceMd'],
          ),
        ],
        components: {
          'ds_button': ImpactComponent(role: ImpactRoles.changed),
          'checkout_page': ImpactComponent(
            role: ImpactRoles.dependent,
            via: ['ds_button'],
            path: ['CheckoutPage', 'DsButton'],
            depth: 1,
            uncertain: false,
          ),
        },
      );

      final review = MorphixReview(
        sha: ctx.shortSha,
        baseSha: ctx.baseShortSha,
        axes: const ReviewAxes(
          visual: ReviewAxis(
            enabled: true,
            data: {'changedComponents': 2},
          ),
        ),
        components: const {
          'ds_button': ComponentReview(
            change: 'modified',
            visual: {'status': 'changed', 'maxContentDiffPercent': 4.5},
            impact: {'visual': ImpactVisuals.changed},
            explain: {'headline': 'Button padding changed'},
          ),
          'checkout_page': ComponentReview(
            visual: {'status': 'changed', 'maxContentDiffPercent': 1.2},
            impact: {'visual': ImpactVisuals.changed},
          ),
        },
      );

      final detail = buildImpactPrDetail(
        ctx: ctx,
        riskConfig: const ImpactRiskConfig(mediumImpacted: 5, highImpacted: 25),
        headComponents: headComponents,
        changes: const {'ds_button': ComponentChange.modified},
        changedFiles: const [
          'lib/src/widgets/ds_button.dart',
          'lib/src/tokens/spacing.dart',
          'README.md',
        ],
        impact: impact,
        graphJson: graphJson,
        review: review,
        now: DateTime.utc(2026, 6, 2, 10, 0, 0),
      );

      expect(detail.number, '108');
      expect(detail.title, 'Update Button padding');
      expect(detail.author, 'carol');
      expect(detail.state, ImpactPrStates.open);
      expect(detail.sha, '1234567890ab');
      expect(detail.baseSha, 'fedcba098765');
      expect(detail.externalImpact, isNull);

      expect(detail.changedComponents, hasLength(1));
      final changedBtn = detail.changedComponents.single;
      expect(changedBtn.id, 'ds_button');
      expect(changedBtn.change, 'modified');
      expect(changedBtn.impactedCount, 1);
      expect(changedBtn.visualStatus, ImpactVisuals.changed);
      expect(changedBtn.maxVisualDiffPercent, 4.5);
      expect(changedBtn.explainHeadline, 'Button padding changed');
      expect(changedBtn.graphNodeId, 'w:DsButton');

      expect(detail.impacted, hasLength(1));
      final dependent = detail.impacted.single;
      expect(dependent.id, 'checkout_page');
      expect(dependent.depth, 1);
      expect(dependent.chain, ['CheckoutPage', 'DsButton']);
      expect(dependent.visualStatus, ImpactVisuals.changed);

      expect(detail.nonComponentFiles, [
        'README.md',
        'lib/src/tokens/spacing.dart',
      ]);
      expect(detail.globals, hasLength(1));
      expect(detail.globals.single.id, 'g:DsTheme');
      expect(detail.globals.single.feeders, ['spaceMd']);

      expect(detail.summary.changedComponents, 1);
      expect(detail.summary.internalImpacted, 1);
      expect(detail.summary.pagesImpacted, 1);
      expect(detail.summary.tokensChanged, 1);
      expect(detail.summary.nonComponentFiles, 2);
      expect(detail.summary.visuallyChanged, 2);
      expect(detail.summary.globalChange, isTrue);

      expect(detail.risk.level, ImpactRiskLevels.high);
      expect(detail.risk.reasons, ['global_change']);
    });
  });

  group('StaticImpactStore lifecycle & retention', () {
    ImpactPrDetail makePr({
      required String number,
      required String branchSlug,
      required String updatedAt,
      List<ImpactPrChangedComponent> changedComponents = const [],
    }) =>
        ImpactPrDetail(
          number: number,
          title: 'PR #$number',
          branch: 'feat/pr-$number',
          branchSlug: branchSlug,
          baseBranch: 'main',
          author: 'dev',
          state: ImpactPrStates.open,
          sha: 'sha$number',
          updatedAt: updatedAt,
          risk: const ImpactRiskResult(
            level: ImpactRiskLevels.medium,
            reasons: ['changed_components'],
          ),
          summary: const ImpactPrSummary(changedComponents: 1),
          changedComponents: changedComponents,
        );

    test('writeInventory, upsertPr, markPrClosed, pruneExpiredPrs and markPrsClosedBySlugs', () async {
      final root = Directory.systemTemp.createTempSync('morphix_static_store_');
      addTearDown(() => root.deleteSync(recursive: true));
      final store = StaticImpactStore(root);

      final day0 = DateTime.utc(2026, 1, 1, 12, 0, 0);
      await store.writeInventory(
        title: 'Acme DS',
        defaultBranch: 'main',
        retentionDays: 90,
        inventory: const ImpactInventory(
          generatedAt: '2026-01-01T12:00:00Z',
          branch: 'main',
          sha: 'mainsha1',
          counts: ImpactInventoryCounts(components: 3, tokens: 2, pages: 1),
        ),
        now: day0,
      );

      expect(store.inventoryFile.existsSync(), isTrue);
      expect(store.indexFile.existsSync(), isTrue);
      final invJson =
          jsonDecode(store.inventoryFile.readAsStringSync()) as Map<String, Object?>;
      expect(invJson['schemaVersion'], 1);
      final idxJson =
          jsonDecode(store.indexFile.readAsStringSync()) as Map<String, Object?>;
      expect(idxJson['schemaVersion'], 1);
      final initialIndex = await store.readIndex();
      expect(initialIndex?.inventory?.components, 3);

      // Upsert PR #10 and PR #11 without overwriting each other.
      await store.upsertPr(
        title: 'Acme DS',
        defaultBranch: 'main',
        retentionDays: 90,
        pr: makePr(
          number: '10',
          branchSlug: 'feat-pr-10',
          updatedAt: '2026-01-02T10:00:00Z',
          changedComponents: const [
            ImpactPrChangedComponent(id: 'ds_button', title: 'Button', change: 'modified'),
            ImpactPrChangedComponent(id: 'Button', title: 'Button', change: 'modified'),
          ],
        ),
        now: DateTime.utc(2026, 1, 2, 10, 0, 0),
      );
      await store.upsertPr(
        title: 'Acme DS',
        defaultBranch: 'main',
        retentionDays: 90,
        pr: makePr(
          number: '11',
          branchSlug: 'feat-pr-11',
          updatedAt: '2026-01-03T10:00:00Z',
        ),
        now: DateTime.utc(2026, 1, 3, 10, 0, 0),
      );

      expect(store.prFile('10').existsSync(), isTrue);
      expect(store.prFile('11').existsSync(), isTrue);
      final indexAfterUpserts = await store.readIndex();
      expect(
        indexAfterUpserts!.prs.map((p) => p.number).toSet(),
        {'10', '11'},
      );
      expect(
        indexAfterUpserts.prs.firstWhere((p) => p.number == '10').componentNames,
        ['ds_button', 'Button'],
      );

      // Mark PR #10 merged; prs/10.json must remain inside 90-day window.
      final day5 = DateTime.utc(2026, 1, 6, 10, 0, 0);
      await store.markPrClosed(
        prNumber: '10',
        merged: true,
        retentionDays: 90,
        now: day5,
      );

      final indexAfterMerge = await store.readIndex();
      final pr10Entry =
          indexAfterMerge!.prs.firstWhere((p) => p.number == '10');
      expect(pr10Entry.state, ImpactPrStates.merged);
      expect(pr10Entry.previewAvailable, isFalse);
      expect(pr10Entry.closedAt, '2026-01-06T10:00:00Z');
      expect(pr10Entry.componentNames, ['ds_button', 'Button']);
      expect(store.prFile('10').existsSync(), isTrue);
      final pr10Detail = store.readPrSync('10')!;
      expect(pr10Detail.state, ImpactPrStates.merged);
      expect(pr10Detail.previewAvailable, isFalse);
      expect(pr10Detail.closedAt, '2026-01-06T10:00:00Z');

      // 91 days after closedAt: pruneExpiredPrs deletes prs/10.json and
      // removes #10 from index.json, while open PR #11 stays intact.
      final day96 = day5.add(const Duration(days: 91));
      await store.pruneExpiredPrs(retentionDays: 90, now: day96);

      expect(store.prFile('10').existsSync(), isFalse);
      expect(store.prFile('11').existsSync(), isTrue);
      final indexAfterPrune = await store.readIndex();
      expect(indexAfterPrune!.prs.map((p) => p.number).toList(), ['11']);

      // Verify subsequent upsertPr also prunes expired closed PRs automatically.
      final closedAtDay97 = day96.add(const Duration(days: 1));
      await store.markPrsClosedBySlugs(
        closedSlugs: {'feat-pr-11'},
        retentionDays: 90,
        now: closedAtDay97,
      );
      final indexAfterSlugClose = await store.readIndex();
      final pr11Closed =
          indexAfterSlugClose!.prs.firstWhere((p) => p.number == '11');
      expect(pr11Closed.state, ImpactPrStates.closed);
      expect(pr11Closed.previewAvailable, isFalse);
      expect(store.prFile('11').existsSync(), isTrue);

      final day188 = closedAtDay97.add(const Duration(days: 91));
      await store.upsertPr(
        title: 'Acme DS',
        defaultBranch: 'main',
        retentionDays: 90,
        pr: makePr(
          number: '12',
          branchSlug: 'feat-pr-12',
          updatedAt: '2026-07-08T10:00:00Z',
        ),
        now: day188,
      );
      expect(store.prFile('11').existsSync(), isFalse);
      expect(store.prFile('12').existsSync(), isTrue);
      final indexFinal = await store.readIndex();
      expect(indexFinal!.prs.map((p) => p.number).toList(), ['12']);
    });
  });

  group('ApiImpactStore', () {
    test('sends Bearer token to /v1/impact/* endpoints and redacts token on failure', () async {
      final requests = <({String method, String path, String? auth, Map<String, Object?>? body})>[];
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      const secretToken = 'secret-impact-token-xyz';
      var failNext = false;

      server.listen((HttpRequest req) async {
        final rawBody = await utf8.decoder.bind(req).join();
        requests.add((
          method: req.method,
          path: req.uri.path,
          auth: req.headers.value(HttpHeaders.authorizationHeader),
          body: rawBody.trim().isEmpty
              ? null
              : jsonDecode(rawBody) as Map<String, Object?>,
        ));

        if (failNext) {
          req.response
            ..statusCode = HttpStatus.internalServerError
            ..write('internal error');
          await req.response.close();
          return;
        }

        if (req.method == 'GET' && req.uri.path == '/v1/impact/index') {
          req.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write(
              jsonEncode({
                'schemaVersion': 1,
                'generatedAt': '2026-06-01T00:00:00Z',
                'title': 'Acme DS',
                'defaultBranch': 'main',
                'retentionDays': 90,
                'prs': <Object?>[],
                'cuts': <Object?>[],
              }),
            );
          await req.response.close();
          return;
        }

        req.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.json
          ..write(jsonEncode({'ok': true}));
        await req.response.close();
      });

      final store = ApiImpactStore(
        apiUrl: 'http://127.0.0.1:${server.port}',
        token: secretToken,
      );

      await store.writeInventory(
        title: 'Acme DS',
        defaultBranch: 'main',
        retentionDays: 90,
        inventory: const ImpactInventory(
          generatedAt: '2026-06-01T00:00:00Z',
          branch: 'main',
          sha: 'abc123',
          counts: ImpactInventoryCounts(components: 4),
        ),
      );

      await store.upsertPr(
        title: 'Acme DS',
        defaultBranch: 'main',
        retentionDays: 90,
        pr: const ImpactPrDetail(
          number: '42',
          title: 'PR 42',
          branch: 'feat/42',
          branchSlug: 'feat-42',
          baseBranch: 'main',
          state: ImpactPrStates.open,
          sha: 'def456',
          updatedAt: '2026-06-01T01:00:00Z',
          risk: ImpactRiskResult(level: ImpactRiskLevels.low),
          summary: ImpactPrSummary(),
        ),
      );

      final index = await store.readIndex();
      expect(index, isNotNull);
      expect(index!.title, 'Acme DS');

      expect(requests, hasLength(3));
      expect(requests[0].method, 'PUT');
      expect(requests[0].path, '/v1/impact/inventory');
      expect(requests[0].auth, 'Bearer $secretToken');
      expect(requests[1].method, 'PUT');
      expect(requests[1].path, '/v1/impact/prs/42');
      expect(requests[1].auth, 'Bearer $secretToken');
      expect(requests[2].method, 'GET');
      expect(requests[2].path, '/v1/impact/index');
      expect(requests[2].auth, 'Bearer $secretToken');

      // Non-2xx HTTP status raises MX-851
      failNext = true;
      await expectLater(
        store.readIndex(),
        throwsA(
          isA<MorphixCiError>()
              .having((e) => e.code, 'code', MorphixCiCode.impactCenterFailed)
              .having((e) => e.detail, 'detail', contains('HTTP 500')),
        ),
      );

      // Underlying network/client exception containing token redacts token and raises MX-851
      final throwingStore = ApiImpactStore(
        apiUrl: 'https://impact.example.com',
        token: secretToken,
        client: _ThrowingHttpClient(
          SocketException('Failed with bearer $secretToken'),
        ),
      );
      await expectLater(
        throwingStore.readIndex(),
        throwsA(
          isA<MorphixCiError>()
              .having((e) => e.code, 'code', MorphixCiCode.impactCenterFailed)
              .having((e) => e.detail, 'detail', contains('[REDACTED]'))
              .having((e) => e.detail, 'detail', isNot(contains(secretToken))),
        ),
      );
    });
  });

  group('ArtifactTarget + StaticImpactStore integration', () {
    test('publish writes _morphix/impact/index.json and excludes _morphix from listSlugs', () async {
      final tempDir = Directory.systemTemp.createTempSync('morphix_artifact_ic_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final siteBuild = Directory('${tempDir.path}/build')..createSync();
      File('${siteBuild.path}/index.html').writeAsStringSync('<html></html>');
      File('${siteBuild.path}/morphix_manifest.json').writeAsStringSync(
        jsonEncode({
          'build': {
            'branch': 'main',
            'shortSha': 'abc123',
            'builtAt': '2026-06-01T00:00:00Z',
          },
          'components': [
            {'id': 'ds_button'},
          ],
        }),
      );

      final siteRoot = Directory('${tempDir.path}/site');
      final config = MorphixCiConfig(
        rootDir: tempDir.path,
        title: 'Acme DS',
        previews: const PreviewsConfig(target: PreviewTargetKind.artifact),
        impactCenter: const ImpactCenterConfig(enabled: true),
      );
      final target = ArtifactTarget(config: config, siteDir: siteRoot.path);

      await target.publish(
        site: siteBuild,
        slug: 'main',
        studio: null,
        impactUpdate: (store) => store.writeInventory(
          title: config.title,
          defaultBranch: config.defaultBranch,
          retentionDays: config.impactCenter.retentionDays,
          inventory: const ImpactInventory(
            generatedAt: '2026-06-01T00:00:00Z',
            branch: 'main',
            sha: 'abc123',
            counts: ImpactInventoryCounts(components: 1),
          ),
        ),
      );

      expect(
        File('${siteRoot.path}/_morphix/impact/index.json').existsSync(),
        isTrue,
      );
      expect(
        File('${siteRoot.path}/morphix-branches.json').existsSync(),
        isTrue,
      );

      final branchesJson = jsonDecode(
        File('${siteRoot.path}/morphix-branches.json').readAsStringSync(),
      ) as Map<String, Object?>;
      final branchSlugs = [
        for (final b in branchesJson['branches'] as List)
          (b as Map)['slug'],
      ];
      expect(branchSlugs, ['main']);

      final slugs = await target.listSlugs();
      expect(slugs, ['main']);
      expect(slugs, isNot(contains('_morphix')));
    });
  });

  group('runMorphixDoctor impact_center checks', () {
    MorphixDoctorReport doctorFor(
      String yaml, {
      Map<String, String> env = const {},
    }) {
      final root = Directory.systemTemp.createTempSync('morphix_doctor_ic_');
      addTearDown(() => root.deleteSync(recursive: true));
      File('${root.path}/morphix.yaml').writeAsStringSync(yaml);
      return runMorphixDoctor(rootDir: root, environment: env);
    }

    test('warns when impact_center is enabled and graph.enabled is false', () {
      final report = doctorFor('''
graph:
  enabled: false
impact_center:
  enabled: true
''');
      final check = report.checks.firstWhere((c) => c.id == 'impact_center');
      expect(check.severity, MorphixCheckSeverity.warning);
      expect(check.detail, contains('graph.enabled esta false'));
    });

    test('warns when teams.enabled is true and webhook_env is missing or is an https URL', () {
      final missingEnv = doctorFor('''
graph:
  enabled: true
impact_center:
  enabled: true
  notifications:
    dry_run: false
    teams:
      enabled: true
      webhook_env: MORPHIX_TEAMS_WEBHOOK
''');
      final missingCheck =
          missingEnv.checks.firstWhere((c) => c.id == 'impact_center');
      expect(missingCheck.severity, MorphixCheckSeverity.warning);
      expect(missingCheck.detail, contains('MORPHIX_TEAMS_WEBHOOK'));

      final rawUrl = doctorFor('''
graph:
  enabled: true
impact_center:
  enabled: true
  notifications:
    teams:
      enabled: true
      webhook_env: https://outlook.office.com/webhook/abc
''');
      final urlCheck = rawUrl.checks.firstWhere((c) => c.id == 'impact_center');
      expect(urlCheck.severity, MorphixCheckSeverity.warning);
      expect(urlCheck.detail, contains('nunca a URL do webhook'));
    });

    test('reports ok when impact_center, graph and teams env are properly configured', () {
      final report = doctorFor(
        '''
graph:
  enabled: true
impact_center:
  enabled: true
  notifications:
    teams:
      enabled: true
      webhook_env: MORPHIX_TEAMS_WEBHOOK
''',
        env: {'MORPHIX_TEAMS_WEBHOOK': 'https://example.webhook.office.com/123'},
      );
      final check = report.checks.firstWhere((c) => c.id == 'impact_center');
      expect(check.severity, MorphixCheckSeverity.ok);
      expect(check.detail, contains('storage static'));
      expect(check.detail, contains('Teams ligado'));
    });
  });
}
