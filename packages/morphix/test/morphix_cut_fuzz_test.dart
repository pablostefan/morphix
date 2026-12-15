import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_config.dart';
import 'package:morphix/src/ci/ci_cuts.dart';
import 'package:morphix/src/ci/ci_fuzz.dart';

void main() {
  FuzzFinding problem(String kind, int line) => FuzzFinding(
        kind: kind,
        message: 'private message $line pixels',
        location: 'lib/private.dart:$line:2',
        cases: 1,
        example: const {'label': 'secret'},
        status: 'new',
      );
  ImpactCutSnapshot cut(List<FuzzFinding>? findings,
          {String story = 'long',
          int width = 320,
          int cases = 3,
          String? coverage = 'same',
          bool truncated = false,
          int skipped = 0}) =>
      buildCutSnapshot(
          label: 'rc',
          ref: 'rc',
          refKind: 'tag',
          sha: 'abc1234',
          manifestJson: const {},
          fuzz: findings == null
              ? null
              : FuzzResult(
                  settings: {'width': width},
                  storiesRun: 1,
                  casesRun: cases,
                  truncated: truncated,
                  stories: [
                    FuzzStory(
                        component: 'banner',
                        story: story,
                        cases: cases,
                        coverageKey: coverage,
                        skippedCases: skipped,
                        findings: findings)
                  ],
                ));
  ImpactCutDiff compare(ImpactCutSnapshot? base, ImpactCutSnapshot head) =>
      buildCutDiff(from: base, to: head, riskConfig: const ImpactRiskConfig());

  final overflow = problem('overflow', 1);
  final base = cut([overflow, problem('layout', 2)]);
  final head = cut([problem('overflow', 20), problem('exception', 3)]);
  test(
      'round-trip keeps identity across line and pixel changes, without raw details',
      () {
    final json = jsonEncode(base.toJson());
    expect(json, isNot(contains('private')));
    expect(json, isNot(contains('secret')));
    final diff = compare(ImpactCutSnapshot.fromJson(jsonDecode(json)), head);
    expect(diff.fuzz!.comparison, 'available');
    expect(diff.fuzz!.findings.map((f) => f.status),
        ['existing', 'new', 'resolved']);
    expect(ImpactCutDiff.fromJson(diff.toJson()).fuzz!.toJson(),
        diff.fuzz!.toJson());
    expect(buildCutMarkdownReport(diff), contains('Resolvidos: 1'));
    expect(
        buildCutMarkdownReport(diff, maxItems: 1), contains('Mais 2 achados'));
    expect(compare(head, base).fuzz!.findings.last.kind, 'exception');
  });
  test('first, legacy, corrupt and incompatible cuts cannot prove novelty', () {
    final bad = base.toJson();
    (bad['fuzz'] as Map)['casesRun'] = 99;
    for (final prior in [
      null,
      cut(null),
      ImpactCutSnapshot.fromJson(bad),
      cut([], width: 480)
    ]) {
      final diff = compare(prior, head);
      expect(diff.fuzz!.comparison, 'unavailable');
      expect(diff.fuzz!.findings.every((f) => f.status == 'unknown'), isTrue);
      expect(buildCutMarkdownReport(diff), isNot(contains('Novos:')));
    }
    expect(compare(base, cut(null)).fuzz!.comparison, 'unavailable');
    expect(compare(null, cut(null)).toJson(), isNot(contains('fuzz')));
  });
  test('incomplete cuts in either direction never classify regressions', () {
    for (final incomplete in [
      cut([overflow], skipped: 1),
      cut([overflow], truncated: true)
    ]) {
      for (final diff in [
        compare(incomplete, head),
        compare(head, incomplete)
      ]) {
        expect(diff.fuzz!.comparison, 'partial');
        expect(diff.fuzz!.findings.every((f) => f.status == 'unknown'), isTrue);
      }
    }
  });
  test('reduced, replaced or unknown inputs cannot prove resolution', () {
    for (final target in [
      cut([], cases: 1),
      cut([], coverage: 'other'),
      cut([], coverage: null)
    ]) {
      final result = compare(base, target).fuzz!;
      expect(result.comparison, 'partial');
      expect(result.findings, isEmpty);
    }
  });
  test('a removed story is not a fix, a retested clean one is', () {
    expect(compare(base, cut([], story: 'other')).fuzz!.findings, isEmpty);
    expect(compare(base, cut([])).fuzz!.findings.map((f) => f.status),
        ['resolved', 'resolved']);
  });
}
