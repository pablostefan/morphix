/// Public preview contract shared by the CI publisher and read-only clients.
const maxGovernanceBytes = 5 * 1024 * 1024;

final _hash = RegExp(r'^[0-9a-f]{64}$');
final _identifier = RegExp(r'^[A-Za-z_$][A-Za-z0-9_$]*$');

bool _text(Object? v) =>
    v is String && v.trim().isNotEmpty && !v.contains(RegExp(r'[\x00-\x1f]'));
bool _path(Object? v) =>
    v is String &&
    _text(v) &&
    !v.startsWith('/') &&
    !v.contains('\\') &&
    !v.split('/').contains('..');
bool _count(Object? v) => v is int && v >= 0;

/// Only publish complete, consecutive comparisons. Recompute deltas and
/// equivalent counts so a malformed base cannot appear as a change in adoption.
bool isGovernanceBundle(Object? value) {
  if (value is! Map ||
      value.length != 2 ||
      value['schemaVersion'] != 1 ||
      value['reports'] is! List ||
      (value['reports'] as List).isEmpty) {
    return false;
  }
  final labels = <String>{};
  bool? hasDeprecated;
  Map? previous;
  var modules = <String, Map>{};
  for (final report in value['reports'] as List) {
    if (report is! Map ||
        report['schemaVersion'] != 1 ||
        report.length != (previous == null ? 6 : 7) ||
        !_text(report['label']) ||
        !labels.add(report['label']) ||
        report['scope'] is! String ||
        report['policyHash'] is! String ||
        !_hash.hasMatch(report['policyHash']) ||
        report['modules'] is! List ||
        report['findings'] is! List) {
      return false;
    }
    if (previous != null &&
        (report['baseLabel'] != previous['label'] ||
            report['scope'] != previous['scope'] ||
            report['policyHash'] != previous['policyHash'])) {
      return false;
    }
    final current = <String, Map>{};
    final deprecated = <String, int>{};
    final counts = <String, int>{};
    for (final m in report['modules'] as List) {
      if (m is! Map ||
          !_path(m['path']) ||
          current.containsKey(m['path']) ||
          m.length !=
              (previous == null ? 4 : 5) +
                  (m.containsKey('team') ? 1 : 0) +
                  (m.containsKey('deprecated') ? 1 : 0) ||
          (m.containsKey('team') &&
              (!_text(m['team']) || m['team'].trim() != m['team'])) ||
          !_count(m['files']) ||
          !_count(m['usages']) ||
          !_count(m['candidates'])) {
        return false;
      }
      hasDeprecated ??= m.containsKey('deprecated');
      if (hasDeprecated != m.containsKey('deprecated') ||
          (hasDeprecated && !_count(m['deprecated']))) {
        return false;
      }
      if (hasDeprecated) deprecated[m['path']] = 0;
      if (previous != null) {
        final old = modules[m['path']];
        final delta = m['delta'];
        if (old == null ||
            old['team'] != m['team'] ||
            delta is! Map ||
            delta.length != 2) {
          return false;
        }
        for (final key in ['usages', 'candidates']) {
          if (delta[key] is! int || delta[key] != m[key] - old[key]) {
            return false;
          }
        }
      }
      current[m['path']] = m;
      counts[m['path']] = 0;
    }
    if (current.isEmpty ||
        (previous != null && modules.length != current.length)) {
      return false;
    }
    for (final f in report['findings'] as List) {
      if (f is! Map ||
          !current.containsKey(f['module']) ||
          !_path(f['file']) ||
          !(f['file'] as String).endsWith('.dart') ||
          !_count(f['line']) ||
          f['line'] == 0 ||
          !_count(f['column']) ||
          f['column'] == 0 ||
          f['value'] is! String) {
        return false;
      }
      if (f['rule'] == 'deprecated') {
        final parts = (f['value'] as String).split('.');
        if (hasDeprecated != true ||
            f.length != 6 ||
            parts.length > 2 ||
            !parts.every(_identifier.hasMatch)) {
          return false;
        }
        deprecated.update(f['module'], (n) => n + 1);
      } else if (f['rule'] == 'equivalent') {
        if (!_identifier.hasMatch(f['value'])) return false;
        if (f.length != 7 ||
            f['replacement'] is! String ||
            !_identifier.hasMatch(f['replacement'])) {
          return false;
        }
        counts.update(f['module'], (n) => n + 1);
      } else if (f.length != 6 ||
          const {
                'color': 'Color',
                'spacing': 'EdgeInsets',
                'style': 'TextStyle',
              }[f['rule']] !=
              f['value']) {
        return false;
      }
    }
    if (current.keys.any((k) =>
        current[k]!['candidates'] != counts[k] ||
        current[k]!['deprecated'] != deprecated[k])) {
      return false;
    }
    modules = current;
    previous = report;
  }
  return true;
}

bool hasGovernanceDeprecations(Map<String, Object?> report) =>
    (report['modules'] as List).every((m) => m['deprecated'] is int);

/// Compare validated snapshots as multisets. Match exact locations first,
/// then absorb line shifts before reporting extra occurrences in the head.
List<Map<String, Object?>> introducedGovernanceFindings(
  Map<String, Object?> previous,
  Map<String, Object?> current,
) {
  Object identity(Map f) =>
      (f['module'], f['file'], f['rule'], f['value'], f['replacement']);
  Object position(Map f) => (identity(f), f['line'], f['column']);
  final counts = <Object, int>{};
  final positions = <Object, int>{};
  for (final f in previous['findings'] as List) {
    counts.update(identity(f), (n) => n + 1, ifAbsent: () => 1);
    positions.update(position(f), (n) => n + 1, ifAbsent: () => 1);
  }
  bool consume(Map<Object, int> bag, Object key) {
    final n = bag[key] ?? 0;
    if (n == 0) return false;
    bag[key] = n - 1;
    return true;
  }

  final comparable =
      hasGovernanceDeprecations(previous) && hasGovernanceDeprecations(current);
  final unmatched = <Map<String, Object?>>[];
  for (final f in (current['findings'] as List).cast<Map<String, Object?>>()) {
    if (f['rule'] == 'deprecated' && !comparable) continue;
    if (consume(positions, position(f))) {
      consume(counts, identity(f));
    } else {
      unmatched.add(f);
    }
  }
  return unmatched.where((f) => !consume(counts, identity(f))).toList();
}
