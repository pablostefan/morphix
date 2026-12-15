import 'sanitize.dart';

/// Renders only validated published comparison data; null means a legacy diff.
String? renderCutFuzz(Map<String, Object?> diff) {
  if (!diff.containsKey('fuzz')) return null;
  final value = diff['fuzz'];
  const unavailable =
      '## Limites Visuais\n\nComparação indisponível: dados ausentes ou inválidos.\n';
  if (value is! Map) return unavailable;
  final comparison = value['comparison'];
  final stories = value['storiesRun'];
  final cases = value['casesRun'];
  final findings = value['findings'];
  if (!const {'available', 'partial', 'unavailable'}.contains(comparison) ||
      stories is! int ||
      stories < 0 ||
      cases is! int ||
      cases < 0 ||
      (comparison == 'available' && (stories == 0 || cases < stories)) ||
      findings is! List) {
    return unavailable;
  }
  for (final finding in findings) {
    if (finding is! Map ||
        !const {'overflow', 'layout', 'exception'}.contains(finding['kind']) ||
        (comparison == 'available' && finding['status'] == 'unknown') ||
        ['component', 'story', 'kind'].any(
          (key) =>
              finding[key] is! String ||
              (finding[key] as String).trim().isEmpty,
        ) ||
        !const {
          'new',
          'existing',
          'resolved',
          'unknown',
        }.contains(finding['status'])) {
      return unavailable;
    }
  }
  final out = StringBuffer('## Limites Visuais\n\n');
  if (comparison == 'available') {
    out.writeln('Comparação disponível.');
    int count(String status) =>
        findings.where((f) => f['status'] == status).length;
    out.writeln(
      "Novos: ${count('new')} · Preexistentes: ${count('existing')} · Resolvidos: ${count('resolved')}",
    );
  } else {
    out.writeln(
      comparison == 'partial'
          ? 'Comparação parcial; não é possível determinar novidades.'
          : 'Comparação indisponível; não é possível determinar novidades.',
    );
  }
  if (cases > 0) {
    out.writeln('Cobertura do destino: $stories stories, $cases casos.');
  }
  final visible = findings
      .where(
        (finding) =>
            comparison == 'available' || finding['status'] == 'unknown',
      )
      .toList();
  const labels = {
    'new': 'Novo',
    'existing': 'Preexistente',
    'resolved': 'Resolvido',
    'unknown': 'Indeterminado',
  };
  for (final finding in visible.take(50)) {
    out.writeln(
      '- ${labels[finding['status']]} · ${mdCode(finding['component'])} · ${mdInline(finding['story'])} · ${mdInline(finding['kind'])}',
    );
  }
  if (visible.length > 50) out.writeln('Lista limitada a 50 achados.');
  return out.toString();
}
