import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_config.dart';
import 'package:morphix/src/ci/ci_cuts.dart';
import 'package:morphix/src/ci/ci_impact_center.dart';

void main() {
  const risk = ImpactRiskResult(level: ImpactRiskLevels.low);

  test('first cut report marks comparison and impact as unavailable', () {
    final diff = buildCutDiff(
      from: null,
      to: const ImpactCutSnapshot(
        id: 'rc-1',
        label: 'rc/1',
        ref: 'refs/tags/rc-1',
        refKind: 'tag',
        sha: 'abc123',
        createdAt: '2026-12-01T00:00:00Z',
      ),
      riskConfig: const ImpactRiskConfig(mediumImpacted: 3, highImpacted: 8),
      historyAvailable: false,
      now: DateTime.utc(2026, 12, 1),
    );

    final report = buildCutMarkdownReport(diff);

    expect(diff.historyAvailable, isFalse);
    expect(report, contains('primeiro corte registrado'));
    expect(report, contains('Comparação de mudanças: indisponível'));
    expect(report, contains('Impacto: indisponível'));
    expect(report, isNot(contains('Commits: 0')));
    expect(report, contains('SHA: `abc123`'));
  });

  test('missing Git range is distinct from a covered zero change', () {
    const from = ImpactCutSnapshot(
      id: 'rc-1',
      label: 'rc/1',
      ref: 'rc/1',
      refKind: 'branch',
      sha: 'aaa111',
      createdAt: '2026-11-01T00:00:00Z',
    );
    const to = ImpactCutSnapshot(
      id: 'rc-2',
      label: 'rc/2',
      ref: 'rc/2',
      refKind: 'branch',
      sha: 'bbb222',
      createdAt: '2026-12-01T00:00:00Z',
    );
    final missingHistory = buildCutDiff(
      from: from,
      to: to,
      riskConfig: const ImpactRiskConfig(mediumImpacted: 3, highImpacted: 8),
      historyAvailable: false,
      now: DateTime.utc(2026, 12, 1),
    );
    final coveredZero = buildCutDiff(
      from: from,
      to: to,
      riskConfig: const ImpactRiskConfig(mediumImpacted: 3, highImpacted: 8),
      now: DateTime.utc(2026, 12, 1),
    );

    final report = buildCutMarkdownReport(missingHistory);
    expect(
        report,
        contains(
            'Histórico: indisponível; não foi possível ler o log ou diff do Git.'));
    expect(report, contains('Commits: indisponível'));
    expect(missingHistory.toJson()['historyAvailable'], isFalse);
    expect(coveredZero.historyAvailable, isTrue);
    expect(buildCutMarkdownReport(coveredZero), contains('Commits: 0'));
  });

  test('report is deterministic, bounded, and includes available PR links', () {
    final diff = ImpactCutDiff(
      generatedAt: '2026-12-01T00:00:00Z',
      from: const ImpactCutRefMeta(
        id: 'rc-1',
        label: 'rc/1',
        ref: 'refs/tags/rc-1',
        sha: 'aaa111',
      ),
      to: const ImpactCutRefMeta(
        id: 'rc-2',
        label: 'rc/2',
        ref: 'refs/tags/rc-2',
        sha: 'bbb222',
      ),
      historyAvailable: true,
      risk: risk,
      summary: const ImpactCutDiffSummary(prsCount: 2),
      prs: const [
        ImpactCutDiffPr(
          number: '42',
          title: 'First',
          prUrl: 'https://example.test/pull/42',
        ),
        ImpactCutDiffPr(number: '41', title: 'Second'),
      ],
    );

    final first = buildCutMarkdownReport(diff, maxItems: 1);
    final second = buildCutMarkdownReport(diff, maxItems: 1);

    expect(first, second);
    expect(first, contains('[#42](https://example.test/pull/42)'));
    expect(first, contains('Itens omitidos: 1 (limite: 1)'));
    expect(first, contains('SHA: `aaa111`'));
    expect(first, contains('SHA: `bbb222`'));
    expect(first, isNot(contains('#41 Second')));
  });

  test('StaticImpactStore publishes and prunes Markdown beside cut diffs',
      () async {
    final temp = Directory.systemTemp.createTempSync('morphix-cut-report-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final store = StaticImpactStore(temp);

    Future<void> write(String id, String createdAt) => store.writeCut(
          title: 'Release',
          defaultBranch: 'main',
          retentionDays: 90,
          maxCuts: 1,
          cutId: id,
          snapshotJson: {'id': id},
          indexEntry: {'id': id, 'createdAt': createdAt},
          diffJson: {'id': id},
          diffFile: '$id.json',
          reportMarkdown: '# $id\n',
          reportFile: '$id.md',
          now: DateTime.utc(2026, 12, 1),
        );

    await write('rc-1', '2026-11-01T00:00:00Z');
    final firstReport = store.cutDiffFile('rc-1.md');
    expect(firstReport.readAsStringSync(), '# rc-1\n');

    await write('rc-2', '2026-12-01T00:00:00Z');

    expect(firstReport.existsSync(), isFalse);
    expect(store.cutDiffFile('rc-2.md').existsSync(), isTrue);
    expect(store.readIndexSync()!.cuts.single['reportFile'], 'rc-2.md');
  });
}
