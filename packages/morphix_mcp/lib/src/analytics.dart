import 'package:morphix_catalog/analytics_report.dart';

import 'sanitize.dart';

String _reason(AnalyticsProblem problem) => switch (problem) {
  AnalyticsProblem.missingEvent => 'Evento esperado não registrado',
  AnalyticsProblem.duplicateEvent => 'Evento duplicado',
  AnalyticsProblem.unexpectedEvent =>
    'Evento fora do contrato, sem etapa identificada',
  AnalyticsProblem.missingProperty => 'Propriedade obrigatória ausente',
  AnalyticsProblem.wrongValue => 'Valor da propriedade diferente do esperado',
  AnalyticsProblem.forbiddenProperty => 'Propriedade não permitida',
};

/// Renders only validated contract identifiers. The report contains no trace
/// of passing steps, so a filter cannot establish that a step ran.
String renderAnalytics(
  Map<String, Object?> report,
  int pr, {
  String? scenario,
  String? step,
}) {
  final out = StringBuffer('## Analytics da PR #$pr\n');
  if (step != null) {
    out.writeln(
      'Problemas na etapa ${mdCode(step)}. As contagens e o resultado são do cenário inteiro.',
    );
  }
  var found = false;
  for (final item
      in (report['scenarios'] as List).cast<Map<String, Object?>>()) {
    if (scenario != null && item['id'] != scenario) continue;
    found = true;
    final status = item['passed'] == true ? 'aprovado' : 'com falhas';
    out.writeln(
      '### ${mdCode(item['id'])} — $status · ${item['observedEvents']}/${item['expectedEvents']} eventos',
    );
    var matched = false;
    for (final issue in (item['issues'] as List).cast<Map<String, Object?>>()) {
      if (step != null && issue['step'] != step) continue;
      matched = true;
      final problem = AnalyticsProblem.values.byName(
        issue['problem'] as String,
      );
      final path = [
        for (final key in ['step', 'event', 'property'])
          if (issue[key] != null) mdCode(issue[key]),
      ].join(' › ');
      out.writeln(
        '- ${path.isEmpty ? '' : '$path — '}${_reason(problem)} (${problem.name})',
      );
      if (out.length > 16000) {
        return '${out}Resultado parcial. Filtre por cenário e etapa.';
      }
    }
    if (!matched && step != null) {
      out.writeln(
        'Nenhum problema atribuído a essa etapa. O relatório não confirma a execução da etapa.',
      );
    }
    if (out.length > 16000) {
      return '${out}Resultado parcial. Filtre por cenário e etapa.';
    }
  }
  if (!found) out.writeln('Cenário não encontrado neste relatório.');
  return out.toString();
}
