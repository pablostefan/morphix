import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'governance.dart';
import 'model.dart';

/// Keep the same definition of adoption across releases.
Map<String, dynamic> governanceReport({
  required Directory root,
  required Object? policy,
  required String scope,
  required String label,
  Object? base,
  Graph? graph,
  Set<String> resolvedFiles = const {},
}) {
  if (policy is! Map<String, dynamic> ||
      policy.keys.any(
        (key) => !const {
          'teams',
          'deprecated',
          'paths',
          'exclude',
          'components',
          'equivalents',
        }.contains(key),
      )) {
    throw const FormatException(
      'Invalid governance policy. Check paths, components, exclude, equivalents, teams and deprecated.',
    );
  }
  List<String> strings(String key) {
    final items = policy[key] ?? (key == 'exclude' ? <String>[] : null);
    if (items is! List ||
        (key != 'exclude' && items.isEmpty) ||
        items.any((v) => v is! String || v.trim().isEmpty || v.trim() != v)) {
      throw FormatException('Invalid governance.$key list.');
    }
    return items.cast<String>().toSet().toList()..sort();
  }

  final paths = strings('paths');
  final owners = policy.containsKey('teams')
      ? policy['teams']
      : <String, String>{};
  if (owners is! Map<String, dynamic> ||
      (policy.containsKey('deprecated') && policy['deprecated'] is! bool)) {
    throw const FormatException(
      'Invalid governance.teams or governance.deprecated.',
    );
  }
  final teams = <String, String>{};
  for (final path in owners.keys.toList()..sort()) {
    final team = owners[path];
    if (!paths.contains(path) ||
        team is! String ||
        team.trim() != team ||
        team.isEmpty ||
        team.contains(RegExp(r'[\x00-\x1f]'))) {
      throw FormatException('Invalid governance.teams entry for $path.');
    }
    teams[path] = team;
  }
  final scanDeprecated = policy['deprecated'] == true;
  if (scanDeprecated &&
      (graph == null ||
          graph.errors != 0 ||
          graph.skippedPackages.isNotEmpty ||
          graph.deprecatedUsages == null)) {
    throw const FormatException(
      'Incomplete deprecation scan. Resolve all packages and analysis errors first.',
    );
  }
  final exclude = strings('exclude');
  final components = strings('components');
  final identifier = RegExp(r'^[A-Za-z_$][A-Za-z0-9_$]*$');
  final mapping = policy['equivalents'] ?? <String, String>{};
  if (!components.every(identifier.hasMatch) ||
      mapping is! Map<String, dynamic>) {
    throw const FormatException('Invalid component names or equivalents.');
  }
  final equivalents = <String, String>{};
  for (final name in mapping.keys.toList()..sort()) {
    final target = mapping[name];
    if (!identifier.hasMatch(name) ||
        components.contains(name) ||
        target is! String ||
        !components.contains(target)) {
      throw FormatException('Invalid governance.equivalents entry for $name.');
    }
    equivalents[name] = target;
  }
  final policyHash = sha256
      .convert(
        utf8.encode(
          jsonEncode([
            paths,
            exclude,
            components,
            equivalents,
            if (teams.isNotEmpty) {'teams': teams},
            if (scanDeprecated)
              {'deprecated': graph!.analyzedPackages, 'package': graph.package},
          ]),
        ),
      )
      .toString();
  final previous = <String, Map>{};
  if (base != null) {
    if (base is! Map ||
        base['schemaVersion'] != 1 ||
        base['policyHash'] != policyHash ||
        base['scope'] != scope ||
        base['label'] is! String ||
        base['modules'] is! List) {
      throw const FormatException(
        'Incompatible governance baseline, scope or policy.',
      );
    }
    for (final m in base['modules'] as List) {
      if (m is! Map ||
          !paths.contains(m['path']) ||
          previous.containsKey(m['path']) ||
          m['team'] != teams[m['path']] ||
          scanDeprecated != m.containsKey('deprecated') ||
          (scanDeprecated &&
              (m['deprecated'] is! int || m['deprecated'] < 0)) ||
          [
            'usages',
            'candidates',
          ].any((k) => m[k] is! int || (m[k] as int) < 0)) {
        throw const FormatException('Invalid baseline module.');
      }
      previous[m['path'] as String] = m;
    }
    if (previous.length != paths.length) {
      throw const FormatException('Incomplete baseline.');
    }
  }
  final report = scanGovernance(
    root: root,
    paths: paths,
    components: components,
    equivalents: equivalents,
    exclude: exclude,
    resolvedFiles: scanDeprecated ? resolvedFiles : null,
    deprecatedUsages: scanDeprecated ? graph!.deprecatedUsages! : const [],
  );
  for (final module in report['modules'] as List) {
    final team = teams[module['path']];
    if (team != null) module['team'] = team;
    final old = previous[module['path']];
    if (old != null) {
      module['delta'] = {
        for (final key in ['usages', 'candidates']) key: module[key] - old[key],
      };
    }
  }
  return {
    ...report,
    'scope': scope,
    'label': label,
    'policyHash': policyHash,
    if (base is Map) 'baseLabel': base['label'],
  };
}
