import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_config.dart';
import 'package:morphix/src/ci/ci_cuts.dart';
import 'package:morphix/src/ci/ci_impact_center.dart';

void main() {
  group('matchesCutRefPattern', () {
    const patterns = ['v*-rc.*', 'rc/*', 'release/*'];

    test('matches RC tags, rc branches, and release branches', () {
      expect(matchesCutRefPattern('v1.4.0-rc.2', patterns), isTrue);
      expect(matchesCutRefPattern('refs/tags/v2.0.0-rc.1', patterns), isTrue);
      expect(matchesCutRefPattern('rc/2026-w15', patterns), isTrue);
      expect(matchesCutRefPattern('refs/heads/rc/2026-w15', patterns), isTrue);
      expect(matchesCutRefPattern('release/1.4', patterns), isTrue);
    });

    test('rejects non-matching branches and empty refs', () {
      expect(matchesCutRefPattern('main', patterns), isFalse);
      expect(matchesCutRefPattern('feat/button', patterns), isFalse);
      expect(matchesCutRefPattern('', patterns), isFalse);
      expect(matchesCutRefPattern('refs/heads/', patterns), isFalse);
    });
  });

  group('cutSlugify', () {
    test('normalizes tags and branch refs into safe slugs', () {
      expect(cutSlugify('v1.4.0-rc.2'), 'v1-4-0-rc-2');
      expect(cutSlugify('refs/tags/v1.4.0-rc.2'), 'v1-4-0-rc-2');
      expect(cutSlugify('refs/heads/rc/2026.05'), 'rc-2026-05');
    });
  });

  group('extractPrNumberFromCommitSubject', () {
    test('recognizes GitHub, Azure DevOps, and GitLab PR/MR formats', () {
      expect(
        extractPrNumberFromCommitSubject(
          'Merge pull request #42 from acme/feat/card',
        ),
        '42',
      );
      expect(
        extractPrNumberFromCommitSubject('feat(button): add ghost (#41)'),
        '41',
      );
      expect(
        extractPrNumberFromCommitSubject('Merged PR 108: Fix card'),
        '108',
      );
      expect(
        extractPrNumberFromCommitSubject(
          'Merge branch feat/x into main\n\nSee merge request org/repo!77',
        ),
        '77',
      );
    });

    test('returns null for plain commits without PR/MR markers', () {
      expect(
        extractPrNumberFromCommitSubject('chore: update readme'),
        isNull,
      );
      expect(
        extractPrNumberFromCommitSubject('fix: handle #123 in middle of line'),
        isNull,
      );
    });
  });

  group('buildCutSnapshot & ImpactCutSnapshot serialization', () {
    test('builds snapshot and round-trips schemaVersion 1 JSON', () {
      final manifestJson = <String, Object?>{
        'components': [
          {
            'id': 'ds_button',
            'title': 'Button',
            'kind': 'component',
            'category': 'Actions',
            'description': 'Primary action button',
            'sourcePaths': ['lib/src/ds_button.dart'],
            'stories': [
              {'name': 'Default'},
              {'name': 'Ghost'},
            ],
          },
          {
            'id': 'ds_card',
            'title': 'Card',
            'kind': 'component',
            'category': 'Surfaces',
            'description': '',
            'sourcePaths': ['lib/src/ds_card.dart'],
            'stories': <Object?>[],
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
            'name': 'DsButton',
            'hash': 'hash_btn_1',
            'component': 'ds_button',
          },
          {
            'id': 'w:DsButtonStyle',
            'kind': 'class',
            'name': 'DsButtonStyle',
            'hash': 'hash_style_1',
            'component': 'ds_button',
          },
          {
            'id': 's:DsButtonStory',
            'kind': 'story',
            'name': 'DsButtonStory',
            'hash': 'hash_story_ignored',
            'component': 'ds_button',
          },
          {
            'id': 'w:DsCard',
            'kind': 'widget',
            'name': 'DsCard',
            'hash': 'hash_card_1',
            'component': 'ds_card',
          },
          {
            'id': 't:primaryColor',
            'kind': 'token',
            'name': 'primaryColor',
            'file': 'lib/src/tokens/colors.dart',
            'hash': 'hash_tok_1',
          },
        ],
        'edges': [
          {'from': 'w:DsCard', 'to': 'w:DsButton', 'kind': 'uses'},
          // Duplicate component edge should be deduplicated.
          {'from': 'w:DsCard', 'to': 'w:DsButtonStyle', 'kind': 'uses'},
          // Self-loop on same component should be ignored.
          {'from': 'w:DsButton', 'to': 'w:DsButtonStyle', 'kind': 'uses'},
          {'from': 'w:DsButton', 'to': 't:primaryColor', 'kind': 'token'},
        ],
      };

      final snapshot = buildCutSnapshot(
        label: 'v1.4.0-rc.2',
        ref: 'refs/tags/v1.4.0-rc.2',
        refKind: 'tag',
        sha: 'abc123def456',
        manifestJson: manifestJson,
        graphJson: graphJson,
        now: DateTime.utc(2026, 6, 10, 15, 30, 0),
      );

      final encoded = snapshot.toJson();
      expect(encoded['schemaVersion'], 1);

      final roundTripped = ImpactCutSnapshot.fromJson(
        jsonDecode(jsonEncode(encoded)) as Map<String, Object?>,
      );

      expect(roundTripped.id, 'v1-4-0-rc-2');
      expect(roundTripped.label, 'v1.4.0-rc.2');
      expect(roundTripped.ref, 'refs/tags/v1.4.0-rc.2');
      expect(roundTripped.refKind, 'tag');
      expect(roundTripped.sha, 'abc123def456');
      expect(roundTripped.createdAt, '2026-06-10T15:30:00Z');
      expect(roundTripped.package, 'acme_ds');

      expect(roundTripped.components, hasLength(2));
      final btn =
          roundTripped.components.firstWhere((c) => c.id == 'ds_button');
      expect(btn.title, 'Button');
      expect(btn.documented, isTrue);
      expect(btn.storyCount, 2);
      expect(btn.sourcePaths, ['lib/src/ds_button.dart']);
      expect(btn.symbolHashes, {
        'DsButton': 'hash_btn_1',
        'DsButtonStyle': 'hash_style_1',
      });

      expect(roundTripped.tokens, hasLength(1));
      expect(roundTripped.tokens.single.id, 't:primaryColor');
      expect(roundTripped.tokens.single.name, 'primaryColor');
      expect(roundTripped.tokens.single.file, 'lib/src/tokens/colors.dart');
      expect(roundTripped.tokens.single.hash, 'hash_tok_1');

      expect(roundTripped.edges, hasLength(2));
      expect(
        roundTripped.edges.map((e) => '${e.from}->${e.to}:${e.kind}').toSet(),
        {'ds_card->ds_button:uses', 'ds_button->primaryColor:token'},
      );
    });
  });

  group('buildCutDiff', () {
    const defaultRisk = ImpactRiskConfig(mediumImpacted: 5, highImpacted: 25);

    const file = 'lib/src/tokens/ds_spacing.dart';
    ImpactCutSnapshot cut(String ref, String radius,
            {String spacing = '60e0acc75557b763'}) =>
        ImpactCutSnapshot(
          id: ref,
          label: ref,
          ref: ref,
          refKind: 'tag',
          sha: ref,
          createdAt: '',
          tokens: [
            ImpactCutTokenSnapshot(
                id: 'spacing', name: 'DsSpacing', file: file, hash: spacing),
            ImpactCutTokenSnapshot(
                id: 'radius', name: 'DsRadius', file: file, hash: radius),
          ],
          edges: const [
            ImpactCutEdgeSnapshot(
                from: 'button', to: 'DsSpacing', kind: 'uses'),
            ImpactCutEdgeSnapshot(from: 'card', to: 'DsRadius', kind: 'uses'),
          ],
        );

    test('only changed declarations in a shared token file seed impact', () {
      final diff = buildCutDiff(
        from: cut('rc1', '9bcb4e31bff0a5ef'),
        to: cut('rc2', 'd2628ddd39bfb91c'),
        changedFiles: const [file],
        riskConfig: defaultRisk,
      );
      expect(diff.tokens.map((t) => t.name), ['DsRadius']);
      expect(diff.summary.tokensChanged, 1);
      expect(diff.impacted.map((d) => d.id), ['card']);
    });

    test('falls back to file changes for absent or malformed token hashes', () {
      final from = cut('rc1', '', spacing: 'invalid');
      final to = cut('rc2', '', spacing: 'invalid');
      for (final touched in [true, false]) {
        final diff = buildCutDiff(
          from: from,
          to: to,
          riskConfig: defaultRisk,
          changedFiles: touched ? const [file] : const [],
        );
        expect(diff.tokens.map((t) => t.name),
            touched ? ['DsRadius', 'DsSpacing'] : isEmpty);
      }
    });

    test(
      'detects added, modified (hash, storyCount, file, PR touch), removed components and token deltas',
      () {
        const from = ImpactCutSnapshot(
          id: 'v1-0-0-rc-1',
          label: 'v1.0.0-rc.1',
          ref: 'v1.0.0-rc.1',
          refKind: 'tag',
          sha: 'sha1',
          createdAt: '2026-06-01T10:00:00Z',
          components: [
            ImpactCutComponentSnapshot(
              id: 'comp_hash',
              title: 'Alpha Hash',
              sourcePaths: ['lib/alpha.dart'],
              symbolHashes: {'Alpha': 'h1'},
              storyCount: 1,
            ),
            ImpactCutComponentSnapshot(
              id: 'comp_story',
              title: 'Beta Story',
              sourcePaths: ['lib/beta.dart'],
              symbolHashes: {'Beta': 'h1'},
              storyCount: 1,
            ),
            ImpactCutComponentSnapshot(
              id: 'comp_file',
              title: 'Gamma File',
              sourcePaths: ['lib/gamma.dart'],
              symbolHashes: {'Gamma': 'h1'},
              storyCount: 1,
            ),
            ImpactCutComponentSnapshot(
              id: 'comp_pr',
              title: 'Delta PR',
              sourcePaths: ['lib/delta.dart'],
              symbolHashes: {'Delta': 'h1'},
              storyCount: 1,
            ),
            ImpactCutComponentSnapshot(
              id: 'comp_unchanged',
              title: 'Epsilon Unchanged',
              sourcePaths: ['lib/epsilon.dart'],
              symbolHashes: {'Epsilon': 'h1'},
              storyCount: 1,
            ),
            ImpactCutComponentSnapshot(
              id: 'comp_removed',
              title: 'Omega Removed',
              sourcePaths: ['lib/omega.dart'],
              symbolHashes: {'Omega': 'h1'},
              storyCount: 1,
            ),
          ],
          tokens: [
            ImpactCutTokenSnapshot(
              id: 't:tokMod',
              name: 'tokMod',
              file: 'lib/tokens.dart',
              hash: 'th1',
            ),
            ImpactCutTokenSnapshot(
              id: 't:tokRem',
              name: 'tokRem',
              file: 'lib/tokens.dart',
              hash: 'th2',
            ),
            ImpactCutTokenSnapshot(
              id: 't:tokSame',
              name: 'tokSame',
              file: 'lib/tokens.dart',
              hash: 'th3',
            ),
          ],
        );

        const to = ImpactCutSnapshot(
          id: 'v1-0-0-rc-2',
          label: 'v1.0.0-rc.2',
          ref: 'v1.0.0-rc.2',
          refKind: 'tag',
          sha: 'sha2',
          createdAt: '2026-06-05T10:00:00Z',
          components: [
            ImpactCutComponentSnapshot(
              id: 'comp_hash',
              title: 'Alpha Hash',
              sourcePaths: ['lib/alpha.dart'],
              symbolHashes: {'Alpha': 'h2'},
              storyCount: 1,
            ),
            ImpactCutComponentSnapshot(
              id: 'comp_story',
              title: 'Beta Story',
              sourcePaths: ['lib/beta.dart'],
              symbolHashes: {'Beta': 'h1'},
              storyCount: 2,
            ),
            ImpactCutComponentSnapshot(
              id: 'comp_file',
              title: 'Gamma File',
              sourcePaths: ['lib/gamma.dart'],
              symbolHashes: {'Gamma': 'h1'},
              storyCount: 1,
            ),
            ImpactCutComponentSnapshot(
              id: 'comp_pr',
              title: 'Delta PR',
              sourcePaths: ['lib/delta.dart'],
              symbolHashes: {'Delta': 'h1'},
              storyCount: 1,
            ),
            ImpactCutComponentSnapshot(
              id: 'comp_unchanged',
              title: 'Epsilon Unchanged',
              sourcePaths: ['lib/epsilon.dart'],
              symbolHashes: {'Epsilon': 'h1'},
              storyCount: 1,
            ),
            ImpactCutComponentSnapshot(
              id: 'comp_added',
              title: 'Zeta Added',
              sourcePaths: ['lib/zeta.dart'],
              symbolHashes: {'Zeta': 'h1'},
              storyCount: 1,
            ),
          ],
          tokens: [
            ImpactCutTokenSnapshot(
              id: 't:tokMod',
              name: 'tokMod',
              file: 'lib/tokens.dart',
              hash: 'th1_updated',
            ),
            ImpactCutTokenSnapshot(
              id: 't:tokSame',
              name: 'tokSame',
              file: 'lib/tokens.dart',
              hash: 'th3',
            ),
            ImpactCutTokenSnapshot(
              id: 't:tokAdd',
              name: 'tokAdd',
              file: 'lib/tokens.dart',
              hash: 'th4',
            ),
          ],
        );

        final diff = buildCutDiff(
          from: from,
          to: to,
          riskConfig: defaultRisk,
          changedFiles: const ['lib/gamma.dart', 'README.md'],
          prsByComponent: const {
            'comp_pr': ['41', '42'],
            'comp_hash': ['41'],
          },
          prs: const [
            ImpactCutDiffPr(number: '42', title: 'PR 42'),
            ImpactCutDiffPr(number: '41', title: 'PR 41'),
          ],
          commitsCount: 3,
          authorsCount: 2,
          now: DateTime.utc(2026, 6, 5, 12, 0, 0),
        );

        final compById = {for (final c in diff.components) c.id: c};
        expect(compById.keys, {
          'comp_hash',
          'comp_story',
          'comp_file',
          'comp_pr',
          'comp_added',
          'comp_removed',
        });
        expect(compById['comp_hash']!.change, 'modified');
        expect(compById['comp_hash']!.prs, ['41']);
        expect(compById['comp_story']!.change, 'modified');
        expect(compById['comp_file']!.change, 'modified');
        expect(compById['comp_pr']!.change, 'modified');
        expect(compById['comp_pr']!.prs, ['41', '42']);
        expect(compById['comp_added']!.change, 'added');
        expect(compById['comp_removed']!.change, 'removed');

        final tokByName = {for (final t in diff.tokens) t.name: t};
        expect(tokByName.keys, {'tokMod', 'tokRem', 'tokAdd'});
        expect(tokByName['tokMod']!.change, 'modified');
        expect(tokByName['tokRem']!.change, 'removed');
        expect(tokByName['tokAdd']!.change, 'added');

        expect(diff.summary.componentsAdded, 1);
        expect(diff.summary.componentsModified, 4);
        expect(diff.summary.componentsRemoved, 1);
        expect(diff.summary.tokensChanged, 3);
        expect(diff.summary.commitsCount, 3);
        expect(diff.summary.prsCount, 2);
        expect(diff.summary.authorsCount, 2);
        expect(diff.nonComponentFilesCount, 1); // README.md

        // High risk because a component was removed.
        expect(diff.risk.level, ImpactRiskLevels.high);
        expect(diff.risk.reasons, contains('removed_components'));
      },
    );

    test(
      'computes transitive reverse-edge blast radius up to depth 3, deduplicating dependents and populating via & chain',
      () {
        const from = ImpactCutSnapshot(
          id: 'rc-1',
          label: 'rc-1',
          ref: 'rc-1',
          refKind: 'tag',
          sha: 's1',
          createdAt: '2026-06-01T00:00:00Z',
          components: [
            ImpactCutComponentSnapshot(
              id: 'seed_a',
              title: 'Seed A',
              symbolHashes: {'A': '1'},
            ),
            ImpactCutComponentSnapshot(
              id: 'seed_b',
              title: 'Seed B',
              symbolHashes: {'B': '1'},
            ),
            ImpactCutComponentSnapshot(id: 'dep_1', title: 'Dep 1'),
            ImpactCutComponentSnapshot(id: 'dep_2', title: 'Dep 2'),
            ImpactCutComponentSnapshot(
              id: 'dep_3',
              title: 'Dep 3',
              kind: 'page',
            ),
            ImpactCutComponentSnapshot(id: 'dep_4', title: 'Dep 4 Too Far'),
          ],
        );

        const to = ImpactCutSnapshot(
          id: 'rc-2',
          label: 'rc-2',
          ref: 'rc-2',
          refKind: 'tag',
          sha: 's2',
          createdAt: '2026-06-02T00:00:00Z',
          components: [
            ImpactCutComponentSnapshot(
              id: 'seed_a',
              title: 'Seed A',
              symbolHashes: {'A': '2'},
            ),
            ImpactCutComponentSnapshot(
              id: 'seed_b',
              title: 'Seed B',
              symbolHashes: {'B': '2'},
            ),
            ImpactCutComponentSnapshot(id: 'dep_1', title: 'Dep 1'),
            ImpactCutComponentSnapshot(id: 'dep_2', title: 'Dep 2'),
            ImpactCutComponentSnapshot(
              id: 'dep_3',
              title: 'Dep 3',
              kind: 'page',
            ),
            ImpactCutComponentSnapshot(id: 'dep_4', title: 'Dep 4 Too Far'),
          ],
          edges: [
            // dep_1 depends on both seed_a and seed_b (depth 1)
            ImpactCutEdgeSnapshot(from: 'dep_1', to: 'seed_a', kind: 'uses'),
            ImpactCutEdgeSnapshot(from: 'dep_1', to: 'seed_b', kind: 'uses'),
            // chain: dep_4 -> dep_3 -> dep_2 -> dep_1 -> seed_a (depths 1..4)
            ImpactCutEdgeSnapshot(from: 'dep_2', to: 'dep_1', kind: 'uses'),
            ImpactCutEdgeSnapshot(from: 'dep_3', to: 'dep_2', kind: 'uses'),
            ImpactCutEdgeSnapshot(from: 'dep_4', to: 'dep_3', kind: 'uses'),
          ],
        );

        final diff = buildCutDiff(
          from: from,
          to: to,
          riskConfig: defaultRisk,
        );

        // Only depths 1, 2, 3 are included; dep_4 (depth 4) is excluded.
        expect(diff.impacted.map((d) => d.id).toList(), [
          'dep_1',
          'dep_2',
          'dep_3',
        ]);

        final dep1 = diff.impacted.firstWhere((d) => d.id == 'dep_1');
        expect(dep1.depth, 1);
        expect(dep1.via, ['seed_a', 'seed_b']);
        expect(dep1.chain, ['Dep 1', 'Seed A']);

        final dep2 = diff.impacted.firstWhere((d) => d.id == 'dep_2');
        expect(dep2.depth, 2);
        expect(dep2.via, ['seed_a', 'seed_b']);
        expect(dep2.chain, ['Dep 2', 'Dep 1', 'Seed A']);

        final dep3 = diff.impacted.firstWhere((d) => d.id == 'dep_3');
        expect(dep3.depth, 3);
        expect(dep3.kind, 'page');
        expect(dep3.via, ['seed_a', 'seed_b']);
        expect(dep3.chain, ['Dep 3', 'Dep 2', 'Dep 1', 'Seed A']);

        expect(diff.summary.internalImpacted, 3);
        expect(diff.summary.pagesImpacted, 1);
        // Each seed caused all 3 dependents.
        final seedA = diff.components.firstWhere((c) => c.id == 'seed_a');
        expect(seedA.impactedCount, 3);
      },
    );

    test(
      'evaluates high risk when internalImpacted >= highImpacted',
      () {
        const from = ImpactCutSnapshot(
          id: 'rc-1',
          label: 'rc-1',
          ref: 'rc-1',
          refKind: 'tag',
          sha: 's1',
          createdAt: '2026-06-01T00:00:00Z',
          components: [
            ImpactCutComponentSnapshot(
              id: 'btn',
              title: 'Button',
              symbolHashes: {'Btn': '1'},
            ),
            ImpactCutComponentSnapshot(id: 'd1', title: 'D1'),
            ImpactCutComponentSnapshot(id: 'd2', title: 'D2'),
          ],
        );
        const to = ImpactCutSnapshot(
          id: 'rc-2',
          label: 'rc-2',
          ref: 'rc-2',
          refKind: 'tag',
          sha: 's2',
          createdAt: '2026-06-02T00:00:00Z',
          components: [
            ImpactCutComponentSnapshot(
              id: 'btn',
              title: 'Button',
              symbolHashes: {'Btn': '2'},
            ),
            ImpactCutComponentSnapshot(id: 'd1', title: 'D1'),
            ImpactCutComponentSnapshot(id: 'd2', title: 'D2'),
          ],
          edges: [
            ImpactCutEdgeSnapshot(from: 'd1', to: 'btn', kind: 'uses'),
            ImpactCutEdgeSnapshot(from: 'd2', to: 'btn', kind: 'uses'),
          ],
        );

        final diff = buildCutDiff(
          from: from,
          to: to,
          riskConfig: const ImpactRiskConfig(mediumImpacted: 1, highImpacted: 2),
        );

        expect(diff.summary.internalImpacted, 2);
        expect(diff.risk.level, ImpactRiskLevels.high);
        expect(diff.risk.reasons, contains('impacted_high_threshold'));
      },
    );
  });

  group('StaticImpactStore.writeCut & read helpers', () {
    test(
      'persists snapshot & diff JSON, sorts cuts newest-first, enforces maxCuts pruning, and reads cut & PR details',
      () async {
        final root = Directory.systemTemp.createTempSync('morphix_cuts_store_');
        addTearDown(() => root.deleteSync(recursive: true));
        final store = StaticImpactStore(root);

        // Seed a PR detail so readAllPrDetailsSync is also verified.
        await store.upsertPr(
          title: 'Acme DS',
          defaultBranch: 'main',
          retentionDays: 90,
          now: DateTime.utc(2026, 6, 1, 10, 0, 0),
          pr: const ImpactPrDetail(
            number: '42',
            title: 'Card elevation',
            branch: 'feat/card',
            branchSlug: 'feat-card',
            baseBranch: 'main',
            author: 'alice',
            state: ImpactPrStates.merged,
            sha: 'abc123',
            updatedAt: '2026-06-01T09:00:00Z',
            risk: ImpactRiskResult(
              level: ImpactRiskLevels.medium,
              reasons: ['changed_components'],
            ),
            summary: ImpactPrSummary(changedComponents: 1, internalImpacted: 3),
          ),
        );
        final allPrs = store.readAllPrDetailsSync();
        expect(allPrs.keys, ['42']);
        expect(allPrs['42']!.author, 'alice');

        Future<void> saveCut({
          required String id,
          required String label,
          required String createdAt,
          String? prevId,
        }) async {
          final snap = ImpactCutSnapshot(
            id: id,
            label: label,
            ref: label,
            refKind: 'tag',
            sha: 'sha_$id',
            createdAt: createdAt,
          );
          final diffFile = prevId == null ? null : '${prevId}__$id.json';
          final diff = ImpactCutDiff(
            generatedAt: createdAt,
            from: prevId == null
                ? null
                : ImpactCutRefMeta(
                    id: prevId,
                    label: prevId,
                    ref: prevId,
                    sha: 'sha_$prevId',
                  ),
            to: ImpactCutRefMeta(
              id: id,
              label: label,
              ref: label,
              sha: 'sha_$id',
            ),
            risk: const ImpactRiskResult(level: ImpactRiskLevels.low),
            summary: const ImpactCutDiffSummary(),
          );
          await store.writeCut(
            title: 'Acme DS',
            defaultBranch: 'main',
            retentionDays: 90,
            maxCuts: 2,
            cutId: id,
            snapshotJson: snap.toJson(),
            indexEntry: diff.toIndexEntry(
              refKind: 'tag',
              createdAt: createdAt,
              diffFile: diffFile,
            ),
            diffJson: diffFile == null ? null : diff.toJson(),
            diffFile: diffFile,
            now: DateTime.parse(createdAt),
          );
        }

        await saveCut(
          id: 'v1-0-0-rc-1',
          label: 'v1.0.0-rc.1',
          createdAt: '2026-06-01T10:00:00Z',
        );
        await saveCut(
          id: 'v1-0-0-rc-2',
          label: 'v1.0.0-rc.2',
          createdAt: '2026-06-02T10:00:00Z',
          prevId: 'v1-0-0-rc-1',
        );

        expect(store.cutSnapshotFile('v1-0-0-rc-1').existsSync(), isTrue);
        expect(store.cutSnapshotFile('v1-0-0-rc-2').existsSync(), isTrue);
        expect(
          store.cutDiffFile('v1-0-0-rc-1__v1-0-0-rc-2.json').existsSync(),
          isTrue,
        );
        expect(store.readCutSnapshotJsonSync('v1-0-0-rc-2')?['id'], 'v1-0-0-rc-2');

        // Writing a 3rd cut with maxCuts: 2 must prune the oldest cut & its diff.
        await saveCut(
          id: 'v1-0-0-rc-3',
          label: 'v1.0.0-rc.3',
          createdAt: '2026-06-03T10:00:00Z',
          prevId: 'v1-0-0-rc-2',
        );

        final index = await store.readIndex();
        expect(index, isNotNull);
        expect(
          index!.cuts.map((c) => c['id']).toList(),
          ['v1-0-0-rc-3', 'v1-0-0-rc-2'],
        );

        // Wait — rc.1 had no diffFile, rc.2 had v1-0-0-rc-1__v1-0-0-rc-2.json.
        // Also test pruning when the oldest dropped cut DOES have a diffFile.
        expect(store.cutSnapshotFile('v1-0-0-rc-1').existsSync(), isFalse);
        expect(store.readCutSnapshotJsonSync('v1-0-0-rc-1'), isNull);
        expect(store.cutSnapshotFile('v1-0-0-rc-2').existsSync(), isTrue);
        expect(store.cutSnapshotFile('v1-0-0-rc-3').existsSync(), isTrue);
        expect(
          store.cutDiffFile('v1-0-0-rc-2__v1-0-0-rc-3.json').existsSync(),
          isTrue,
        );

        // Write a 4th cut so rc.2 (which owns a diffFile) gets pruned from disk.
        await saveCut(
          id: 'v1-0-0-rc-4',
          label: 'v1.0.0-rc.4',
          createdAt: '2026-06-04T10:00:00Z',
          prevId: 'v1-0-0-rc-3',
        );

        final index4 = await store.readIndex();
        expect(
          index4!.cuts.map((c) => c['id']).toList(),
          ['v1-0-0-rc-4', 'v1-0-0-rc-3'],
        );
        expect(store.cutSnapshotFile('v1-0-0-rc-2').existsSync(), isFalse);
        expect(
          store.cutDiffFile('v1-0-0-rc-1__v1-0-0-rc-2.json').existsSync(),
          isFalse,
        );
        expect(
          store.cutDiffFile('v1-0-0-rc-3__v1-0-0-rc-4.json').existsSync(),
          isTrue,
        );
      },
    );
  });

  group('Real Git repo: findPreviousMatchingGitTag & extractCutGitRange', () {
    test('finds previous RC tag and extracts PRs, commits, changed files and knownPrs metadata', () {
      final repoDir = Directory.systemTemp.createTempSync('morphix_cuts_git_');
      addTearDown(() => repoDir.deleteSync(recursive: true));

      void git(List<String> args, {Map<String, String>? env}) {
        final result = Process.runSync(
          'git',
          args,
          workingDirectory: repoDir.path,
          environment: env,
        );
        expect(
          result.exitCode,
          0,
          reason: 'git ${args.join(' ')} failed: ${result.stderr}',
        );
      }

      git(['init']);
      git(['config', 'user.name', 'Test User']);
      git(['config', 'user.email', 'test@example.com']);

      File('${repoDir.path}/lib_button.dart').writeAsStringSync('class Btn {}');
      git(['add', '.']);
      git(
        ['commit', '-m', 'chore: initial release'],
        env: {
          'GIT_AUTHOR_DATE': '2026-06-01T10:00:00Z',
          'GIT_COMMITTER_DATE': '2026-06-01T10:00:00Z',
        },
      );
      git(['tag', 'v1.0.0-rc.1']);

      File('${repoDir.path}/tokens.dart').writeAsStringSync('const c = 1;');
      git(['add', '.']);
      git(
        ['commit', '-m', 'feat(button): update tokens (#41)'],
        env: {
          'GIT_AUTHOR_DATE': '2026-06-02T10:00:00Z',
          'GIT_COMMITTER_DATE': '2026-06-02T10:00:00Z',
        },
      );

      File('${repoDir.path}/card.dart').writeAsStringSync('class Card {}');
      git(['add', '.']);
      git(
        ['commit', '-m', 'Merge pull request #42 from feat/card'],
        env: {
          'GIT_AUTHOR_DATE': '2026-06-03T10:00:00Z',
          'GIT_COMMITTER_DATE': '2026-06-03T10:00:00Z',
        },
      );
      git(['tag', 'v1.0.0-rc.2']);

      expect(findPreviousMatchingGitTag(
        repoRoot: repoDir.path,
        currentRef: 'v1.0.0-rc.1',
        patterns: const ['v*-rc.*'],
      ), isNull);

      final prevTag = findPreviousMatchingGitTag(
        repoRoot: repoDir.path,
        currentRef: 'v1.0.0-rc.2',
        patterns: const ['v*-rc.*'],
      );
      expect(prevTag, 'v1.0.0-rc.1');

      final rangeInfo = extractCutGitRange(
        repoRoot: repoDir.path,
        fromRef: prevTag,
        toRef: 'v1.0.0-rc.2',
        knownPrs: const {
          '42': ImpactPrDetail(
            number: '42',
            title: 'Add elevated Card variant',
            branch: 'feat/card',
            branchSlug: 'feat-card',
            baseBranch: 'main',
            author: 'carol',
            state: ImpactPrStates.merged,
            sha: 'deadbeef',
            prUrl: 'https://github.com/acme/ds/pull/42',
            updatedAt: '2026-06-03T10:00:00Z',
            risk: ImpactRiskResult(
              level: ImpactRiskLevels.high,
              reasons: ['impacted_high_threshold'],
            ),
            summary: ImpactPrSummary(
              changedComponents: 2,
              internalImpacted: 28,
            ),
          ),
        },
      );

      expect(rangeInfo.commitsCount, 2);
      expect(rangeInfo.authors, ['Test User']);
      expect(rangeInfo.changedFiles, containsAll(['tokens.dart', 'card.dart']));
      expect(rangeInfo.prs.map((p) => p.number).toList(), ['42', '41']);

      final pr42 = rangeInfo.prs.firstWhere((p) => p.number == '42');
      expect(pr42.title, 'Add elevated Card variant');
      expect(pr42.author, 'carol');
      expect(pr42.risk, ImpactRiskLevels.high);
      expect(pr42.changedCount, 2);
      expect(pr42.impactedCount, 28);
      expect(pr42.prUrl, 'https://github.com/acme/ds/pull/42');

      final pr41 = rangeInfo.prs.firstWhere((p) => p.number == '41');
      expect(pr41.title, 'feat(button): update tokens (#41)');
      expect(pr41.author, 'Test User');
      expect(pr41.risk, ImpactRiskLevels.low);
    });
  });
}
