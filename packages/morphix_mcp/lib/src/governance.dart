import 'sanitize.dart';

/// The bundle has already passed the shared governance schema validator.
String renderGovernance(
  Map<String, Object?> bundle,
  int pr, {
  String? rc,
  String? module,
  String? rule,
}) {
  final reports = (bundle['reports'] as List).cast<Map<String, Object?>>();
  if (reports.isEmpty) return 'Nenhum relatório de governança publicado.';
  final matches = rc == null
      ? [reports.last]
      : reports.where((report) => report['label'] == rc).toList();
  if (matches.isEmpty) return 'RC não encontrado neste relatório.';
  final report = matches.single;
  final out = StringBuffer(
    '## Governança da PR #$pr — ${mdCode(report['label'])}\n',
  );
  if (report['scope'] != '') {
    out.writeln('Escopo: ${mdCode(report['scope'])}.');
  }
  if (report['baseLabel'] != null) {
    out.writeln('Comparação com ${mdCode(report['baseLabel'])}.');
  }
  if (rule != null) {
    out.writeln(
      'Os totais e deltas são do módulo inteiro; a regra filtra somente os achados.',
    );
  }
  var foundModule = false;
  for (final item in (report['modules'] as List).cast<Map<String, Object?>>()) {
    if (module != null && item['path'] != module) continue;
    foundModule = true;
    final delta = item['delta'] as Map<String, Object?>?;
    String change(String key) {
      if (delta == null) return '';
      final value = delta[key] as int;
      return ' (${value >= 0 ? '+' : ''}$value)';
    }

    out.writeln('### ${mdCode(item['path'])}');
    out.writeln(
      'Usos: ${item['usages']}${change('usages')} · Candidatos: ${item['candidates']}${change('candidates')} · Arquivos: ${item['files']}',
    );
    var foundFinding = false;
    for (final finding
        in (report['findings'] as List).cast<Map<String, Object?>>()) {
      if (finding['module'] != item['path'] ||
          (rule != null && finding['rule'] != rule)) {
        continue;
      }
      foundFinding = true;
      final replacement = finding['replacement'];
      out.writeln(
        '- ${mdCode(finding['file'])}:${finding['line']}:${finding['column']} · ${mdCode(finding['rule'])} · ${mdCode(finding['value'])}${replacement == null ? '' : ' → ${mdCode(replacement)}'}',
      );
      if (out.length > 16000) {
        return '${out}Resultado parcial. Filtre por módulo e regra.';
      }
    }
    if (!foundFinding) out.writeln('Nenhum achado para este filtro.');
    if (out.length > 16000) {
      return '${out}Resultado parcial. Filtre por módulo e regra.';
    }
  }
  if (!foundModule) out.writeln('Módulo não encontrado neste relatório.');
  return out.toString();
}
