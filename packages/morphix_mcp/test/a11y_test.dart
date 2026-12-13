import 'package:morphix_mcp/morphix_mcp.dart';
import 'package:test/test.dart';

Map<String, Object?> story({
  String component = 'banner',
  String name = 'default',
  num scale = 1,
  List<String> labels = const ['Title', 'Close'],
  List<Map<String, Object?>> findings = const [],
}) => {
  'component': component,
  'story': name,
  'textScale': scale,
  'reading': labels,
  'nodes': [
    for (final label in labels) {'label': label, 'flags': <String>[]},
  ],
  'findings': findings,
};

Map<String, Object?> finding(String message, int position) => {
  'kind': 'offscreen',
  'message': message,
  'positions': [position],
};

A11yReport report(List<Map<String, Object?>> stories) =>
    A11yReport.fromJson({'schemaVersion': 1, 'stories': stories});

void main() {
  test('compares findings and reading order by story identity', () {
    final base = report([
      story(findings: [finding('Outside viewport', 2)]),
    ]);
    final head = report([
      story(
        labels: const ['Close', 'Subtitle'],
        findings: [finding('Outside viewport', 1), finding('Clipped', 2)],
      ),
    ]);

    final comparison = compareA11y(head, base);
    final diff = comparison.stories.single;

    expect(comparison.baseAvailable, isTrue);
    expect(comparison.findings, 2);
    expect(comparison.newFindings, 1);
    expect(comparison.fixedFindings, 0);
    expect(comparison.readingChanges, 1);
    expect(diff.removedLines, ['Title']);
    expect(diff.addedLines, ['Subtitle']);
    expect(comparison.groupCount, 1);
  });

  test(
    'compares published speech including values without position numbers',
    () {
      final base = report([
        story()..['reading'] = ['1. Valor, 10', '2. Fechar, botão'],
      ]);
      final head = report([
        story()..['reading'] = ['1. Fechar, botão', '2. Valor, 20'],
      ]);
      final diff = compareA11y(head, base).stories.single;
      expect(diff.removedLines, ['Valor, 10']);
      expect(diff.addedLines, ['Valor, 20']);
    },
  );

  test('unknown Base keeps current findings without claiming novelty', () {
    final head = report([
      story(findings: [finding('Outside viewport', 2)]),
      story(scale: 2, findings: [finding('Outside viewport', 2)]),
    ]);

    final comparison = compareA11y(head, null);

    expect(comparison.baseAvailable, isFalse);
    expect(comparison.findings, 2);
    expect(comparison.newFindings, isNull);
    expect(comparison.groupCount, 1);
  });

  test('rejects unsupported or malformed reports', () {
    expect(
      () => A11yReport.fromJson({'schemaVersion': 2, 'stories': []}),
      throwsFormatException,
    );
    expect(
      () => A11yReport.fromJson({
        'schemaVersion': 1,
        'stories': [null],
      }),
      throwsFormatException,
    );
  });
}
