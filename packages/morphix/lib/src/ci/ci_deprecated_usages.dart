import 'dart:convert';
import 'dart:io';

/// Only compare complete snapshots of the same modules. Match declarations
/// rather than line numbers so moving a call down a line isn't a new use.
void compareDeprecatedUsages(File headFile, File baseFile) {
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

  final remaining = <(String, String, String), int>{};
  var added = 0;
  for (final graph in [base, head]) {
    for (final usage in graph['deprecatedUsages'] as List) {
      if (usage
          case {
            'from': String from,
            'to': String to,
            'symbol': String symbol
          }) {
        final key = (from, to, symbol);
        final count = remaining[key] ?? 0;
        if (identical(graph, base)) {
          remaining[key] = count + 1;
        } else if (count > 0) {
          remaining[key] = count - 1;
        } else {
          added++;
        }
      } else {
        return;
      }
    }
  }
  head['addedDeprecatedUsageCount'] = added;
  headFile.writeAsStringSync(jsonEncode(head));
}
