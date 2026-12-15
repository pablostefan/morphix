import 'package:morphix_catalog/governance_report.dart';

import 'sanitize.dart';

/// The bundle has already passed the shared governance schema validator.
String renderGovernance(
  Map<String, Object?> bundle,
  int pr, {
  String? rc,
  String? module,
  String? team,
  String? rule,
  bool introducedOnly = false,
}) {
  final reports = (bundle['reports'] as List).cast<Map<String, Object?>>();
  if (reports.isEmpty) return 'Nenhum relatório de governança publicado.';
  final matches = rc == null
      ? [reports.last]
      : reports.where((report) => report['label'] == rc).toList();
  if (matches.isEmpty) return 'RC não encontrado neste relatório.';
  final report = matches.single;
  final reportIndex = reports.indexOf(report);
  final previousModules = reportIndex == 0
      ? <String, Map<String, Object?>>{}
      : {
          for (final item
              in (reports[reportIndex - 1]['modules'] as List)
                  .cast<Map<String, Object?>>())
            item['path'] as String: item,
        };
  final modules = (report['modules'] as List)
      .cast<Map<String, Object?>>()
      .where(
        (item) =>
            (module == null || item['path'] == module) &&
            (team == null || item['team'] == team),
      )
      .toList();
  final findings = (report['findings'] as List).cast<Map<String, Object?>>();
  final previous = reportIndex == 0 ? null : reports[reportIndex - 1];
  final displayedFindings = !introducedOnly
      ? findings
      : previous == null
      ? <Map<String, Object?>>[]
      : introducedGovernanceFindings(previous, report);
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
  if (introducedOnly) {
    out.writeln(
      'Somente achados introduzidos; totais e deltas permanecem completos.',
    );
    if (previous == null) {
      out.writeln(
        'Achados introduzidos indisponíveis: relatório anterior ausente.',
      );
    }
  }
  if ((report['modules'] as List).any((item) => item['team'] != null) &&
      modules.isNotEmpty) {
    out.writeln('### Resumo por time');
    final teams = <String?, List<Map<String, Object?>>>{};
    for (final item in modules) {
      teams.putIfAbsent(item['team'] as String?, () => []).add(item);
    }
    for (final entry in teams.entries) {
      final paths = entry.value.map((item) => item['path']).toSet();
      final usages = entry.value.fold<int>(
        0,
        (sum, item) => sum + (item['usages'] as int),
      );
      final candidates = entry.value.fold<int>(
        0,
        (sum, item) => sum + (item['candidates'] as int),
      );
      final literals = findings
          .where(
            (finding) =>
                paths.contains(finding['module']) &&
                const {'color', 'spacing', 'style'}.contains(finding['rule']),
          )
          .length;
      final hasDeprecated = entry.value.every(
        (item) => item['deprecated'] is int,
      );
      final deprecated = hasDeprecated
          ? entry.value
                .fold<int>(0, (sum, item) => sum + (item['deprecated'] as int))
                .toString()
          : 'não analisados';
      out.writeln(
        '- ${entry.key == null ? 'Sem time' : mdCode(entry.key)} · Usos: $usages · Depreciados: $deprecated · Equivalentes: $candidates · Literais: $literals',
      );
    }
  }
  for (final item in modules) {
    final delta = item['delta'] as Map<String, Object?>?;
    String change(String key) {
      if (delta == null) return '';
      final value = delta[key] as int;
      return ' (${value >= 0 ? '+' : ''}$value)';
    }

    out.writeln('### ${mdCode(item['path'])}');
    if (item['team'] != null) out.writeln('Time: ${mdCode(item['team'])}.');
    out.writeln(
      'Usos: ${item['usages']}${change('usages')} · Candidatos: ${item['candidates']}${change('candidates')} · Arquivos: ${item['files']}',
    );
    final deprecated = item['deprecated'] as int?;
    final oldDeprecated = previousModules[item['path']]?['deprecated'] as int?;
    if (deprecated != null) {
      final difference = oldDeprecated == null
          ? null
          : deprecated - oldDeprecated;
      out.writeln(
        'Depreciados: $deprecated${difference == null ? '' : ' (${difference >= 0 ? '+' : ''}$difference)'}',
      );
    } else {
      out.writeln('Depreciados: não analisados');
    }
    var foundFinding = false;
    final deprecatedUnavailable =
        introducedOnly &&
        previous != null &&
        (deprecated == null || oldDeprecated == null);
    if (deprecatedUnavailable && (rule == null || rule == 'deprecated')) {
      out.writeln(
        'Achados depreciados introduzidos indisponíveis: análise anterior ou atual ausente.',
      );
    }
    for (final finding in displayedFindings) {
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
    if (!foundFinding &&
        !(introducedOnly && previous == null) &&
        !(deprecatedUnavailable && rule == 'deprecated')) {
      out.writeln('Nenhum achado para este filtro.');
    }
    if (out.length > 16000) {
      return '${out}Resultado parcial. Filtre por módulo e regra.';
    }
  }
  if (modules.isEmpty) {
    out.writeln('Módulo ou time não encontrado neste relatório.');
  }
  return out.toString();
}
