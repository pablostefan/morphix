import 'package:morphix_mcp/src/cut_fuzz.dart';
import 'package:test/test.dart';

void main() {
  Map<String, Object?> data(String comparison, List<Object?> findings) => {
    'fuzz': {
      'comparison': comparison,
      'storiesRun': 3,
      'casesRun': 12,
      'findings': findings,
    },
  };
  Map<String, String> finding(String status) => {
    'component': 'button',
    'story': 'long',
    'kind': 'overflow',
    'status': status,
  };

  test(
    'legacy diff is unchanged and complete comparison includes statuses',
    () {
      expect(renderCutFuzz({}), isNull);
      final text = renderCutFuzz(
        data('available', [finding('new'), finding('resolved')]),
      );
      expect(text, contains('Novo · `button`'));
      expect(text, contains('Resolvido'));
      expect(text, contains('3 stories, 12 casos'));
    },
  );

  for (final comparison in ['partial', 'unavailable']) {
    test('$comparison shows only unknown target findings', () {
      final text = renderCutFuzz(
        data(comparison, [
          finding('new'),
          finding('resolved'),
          finding('unknown'),
        ]),
      );
      expect(text, contains('não é possível determinar novidades'));
      expect(text, contains('Indeterminado'));
      expect(text, isNot(contains('Novo ·')));
      expect(text, isNot(contains('Resolvido')));
    });
  }

  test('malformed data never asserts comparison or zero findings', () {
    for (final value in [
      null,
      {
        'comparison': 'available',
        'storiesRun': 0,
        'casesRun': 0,
        'findings': [],
      },
      data('available', [finding('unknown')])['fuzz'],
      {},
      {
        'comparison': 'available',
        'storiesRun': 0,
        'casesRun': 0,
        'findings': [finding('invalid')],
      },
    ]) {
      final text = renderCutFuzz({'fuzz': value});
      expect(text, contains('dados ausentes ou inválidos'));
      expect(text, isNot(contains('Comparação disponível')));
    }
  });
}
