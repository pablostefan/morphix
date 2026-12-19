import 'dart:convert';
import 'dart:io';

import 'package:morphix_catalog/governance_report.dart';

import 'ci_errors.dart';
import 'ci_preview_report.dart';
import 'ci_process.dart';
import 'ci_release_notifications.dart';

const _rules = {
  'deprecated': 'usos depreciados',
  'equivalent': 'possíveis equivalentes',
  'color': 'cores literais',
  'spacing': 'espaçamentos literais',
  'style': 'estilos literais',
};

typedef GovernanceRoutes = Map<String, Map<String, List<String>>>;

/// Routing belongs to protected CI configuration, never to PR content.
GovernanceRoutes governanceRoutes(Map<String, String> env) {
  const key = 'MORPHIX_GOVERNANCE_ROUTES';
  hideFromChildProcesses(key);
  if (!env.containsKey(key)) return {};
  try {
    final routes = <String, Map<String, List<String>>>{};
    final raw = jsonDecode(env[key]!) as Map;
    for (final team in raw.entries) {
      final destinations = <String, List<String>>{};
      for (final provider in (team.value as Map).entries) {
        if (!const {'teams', 'slack', 'webhook'}.contains(provider.key)) {
          throw const FormatException();
        }
        final names = (provider.value as List).cast<String>().toSet();
        for (final name in names) {
          if (!RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(name)) {
            throw const FormatException();
          }
          hideFromChildProcesses(name);
        }
        destinations[provider.key] = names.toList();
      }
      routes[team.key] = destinations;
    }
    return routes;
  } on Object {
    logWarn('MX-905: Invalid governance routes. Notifications disabled.');
    return {};
  }
}

Map<String, Object?> publishGovernancePr({
  required Directory dest,
  required String sourcePath,
  required String base,
  required String head,
  required String scope,
}) =>
    publishPreviewReport(
      sourcePath: sourcePath,
      dest: dest,
      limit: maxGovernanceBytes,
      validate: (value) {
        if (!isGovernanceBundle(value)) return false;
        final reports = (value as Map)['reports'] as List;
        return reports.length == 2 &&
            reports.first['label'] == base &&
            reports.last['label'] == head &&
            reports.last['scope'] == scope;
      },
      relativePath: 'morphix-governance/pr.json',
      error: MorphixCiCode.governanceInvalid,
    ) as Map<String, Object?>;

String _safe(String value) {
  final short = String.fromCharCodes(value.runes.take(110));
  return short.replaceAll(RegExp(r'[^a-zA-ZÀ-ÿ0-9_./#→ -]'), '·');
}

class GovernanceAlerts {
  GovernanceAlerts(this.byTeam, this.deprecatedUnavailable);
  final bool deprecatedUnavailable;
  final Map<String?, List<Map<String, Object?>>> byTeam;

  /// Only compare the validated pair belonging to this PR or new cut.
  static GovernanceAlerts? compare(Map<String, Object?> bundle, String base,
      String head, String scope, List<String> rules) {
    final reports = (bundle['reports'] as List).cast<Map<String, Object?>>();
    if (reports.length < 2 ||
        reports.last['label'] != head ||
        reports.last['baseLabel'] != base ||
        reports.last['scope'] != scope) {
      return null;
    }
    final teams = {
      for (final m in reports.last['modules'] as List)
        m['path']: m['team'] as String?,
    };
    final previous = reports[reports.length - 2];
    final alerts = GovernanceAlerts(
        {},
        rules.contains('deprecated') &&
            (!hasGovernanceDeprecations(previous) ||
                !hasGovernanceDeprecations(reports.last)));
    for (final f in introducedGovernanceFindings(previous, reports.last)) {
      if (rules.contains(f['rule']) && _rules.containsKey(f['rule'])) {
        (alerts.byTeam[teams[f['module']]] ??= []).add(f);
      }
    }
    return alerts;
  }

  String summary(String? team) {
    final counts = <String, int>{};
    for (final f in byTeam[team]!) {
      counts.update(_rules[f['rule']]!, (n) => n + 1, ifAbsent: () => 1);
    }
    return '${_safe(team ?? "Sem time")} — ${counts.entries.map((e) => "${e.key}: ${e.value}").join(", ")}';
  }

  String? get note {
    const unavailable =
        'Governança · comparação de depreciados indisponível por falta de análise na base ou na versão atual.';
    if (byTeam.isEmpty) return deprecatedUnavailable ? unavailable : null;
    final findings = byTeam.values.expand((items) => items);
    final lines = [
      '**Governança · novos achados (${findings.length})**',
      if (deprecatedUnavailable) unavailable,
      for (final team in byTeam.keys.take(5)) summary(team),
      if (byTeam.length > 5) 'Mais ${byTeam.length - 5} times.',
      for (final f in findings.take(5))
        '`${_safe(f["file"] as String)}:${f["line"]}:${f["column"]}` · `${_safe(f["value"] as String)}`',
      if (findings.length > 5)
        'Mais ${findings.length - 5} achados no relatório.',
    ];
    return lines.join('  \n> ');
  }

  Future<void> notify(
      String title, String? url, GovernanceRoutes routes) async {
    for (final team in byTeam.keys) {
      final destinations = routes[team];
      if (destinations == null) continue;
      await sendGovernanceNotifications(
        title: 'Governança · ${_safe(title)}',
        summary: summary(team),
        studioUrl: url,
        destinations: destinations,
        dryRun:
            Platform.environment['MORPHIX_SEND_GOVERNANCE_ALERTS'] != 'true',
        retryAttempts: 3,
        log: logInfo,
      );
    }
  }
}
