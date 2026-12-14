import 'dart:convert';
import 'dart:io';

import 'ci_explain.dart' show parseUnifiedDiff;

/// Only compare complete snapshots of the same modules. Match declarations
/// rather than line numbers so moving a call down a line isn't a new use.
/// When [diff] is available, mark exact Head occurrences on added lines.
void compareDeprecatedUsages(
  File headFile,
  File baseFile, {
  String? diff,
}) {
  final head = jsonDecode(headFile.readAsStringSync());
  final base = jsonDecode(baseFile.readAsStringSync());
  bool complete(dynamic graph) =>
      graph is Map &&
      graph['schemaVersion'] == 1 &&
      graph['errors'] == 0 &&
      graph['skippedPackages'] is List &&
      (graph['skippedPackages'] as List).isEmpty &&
      graph['analyzedPackages'] is List &&
      graph['deprecatedUsages'] is List;
  if (!complete(head) ||
      !complete(base) ||
      head['package'] != base['package'] ||
      jsonEncode(head['analyzedPackages']) !=
          jsonEncode(base['analyzedPackages'])) {
    return;
  }

  final headUsages = head['deprecatedUsages'] as List;
  final baseUsages = base['deprecatedUsages'] as List;
  for (final usage in headUsages) {
    if (usage is Map) usage.remove('introduced');
  }
  final counts = <(String, String, String), int>{};
  for (final usage in baseUsages) {
    if (usage
        case {'from': String from, 'to': String to, 'symbol': String symbol}) {
      final key = (from, to, symbol);
      counts[key] = (counts[key] ?? 0) - 1;
    } else {
      return;
    }
  }
  final headKeys = <(String, String, String)>[];
  for (final usage in headUsages) {
    if (usage
        case {'from': String from, 'to': String to, 'symbol': String symbol}) {
      final key = (from, to, symbol);
      counts[key] = (counts[key] ?? 0) + 1;
      headKeys.add(key);
    } else {
      return;
    }
  }
  final addedCounts = {
    for (final entry in counts.entries)
      if (entry.value > 0) entry.key: entry.value,
  };
  final added = addedCounts.values.fold<int>(0, (sum, value) => sum + value);

  if (diff != null) {
    final addedLines = <String, Set<int>>{};
    try {
      for (final file in parseUnifiedDiff(diff)) {
        for (final hunk in file.hunks) {
          for (final line in hunk.lines) {
            if (line.kind == '+') {
              final number = line.newLine;
              if (number != null) {
                addedLines
                    .putIfAbsent(_normPath(file.path), () => {})
                    .add(number);
              }
            }
          }
        }
      }
    } on Object {
      // A malformed or incomplete diff cannot confirm occurrence locations.
      addedLines.clear();
    }
    if (addedLines.isNotEmpty &&
        headUsages.every(
          (usage) =>
              usage is Map && usage['file'] is String && usage['line'] is int,
        )) {
      final candidates = <(String, String, String), List<int>>{};
      for (var i = 0; i < headUsages.length; i++) {
        final usage = headUsages[i] as Map;
        final path = _normPath(usage['file'] as String);
        final line = usage['line'] as int;
        if (addedLines[path]?.contains(line) ?? false) {
          candidates.putIfAbsent(headKeys[i], () => []).add(i);
        }
      }
      for (final entry in candidates.entries) {
        final indexes = entry.value;
        final locations = indexes.map((i) {
          final usage = headUsages[i] as Map;
          return (_normPath(usage['file'] as String), usage['line'] as int);
        }).toSet();
        if (addedCounts[entry.key] == indexes.length &&
            locations.length == indexes.length) {
          for (final i in indexes) {
            (headUsages[i] as Map)['introduced'] = true;
          }
        }
      }
    }
  }

  // Preserve the aggregate count even when locations cannot be confirmed.
  // Never label an occurrence based only on its list order.
  head['addedDeprecatedUsageCount'] = added;
  headFile.writeAsStringSync(jsonEncode(head));
}

String _normPath(String path) =>
    path.replaceAll(r'\', '/').replaceFirst(RegExp(r'^\./'), '').trim();
