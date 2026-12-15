import 'dart:convert';

import 'package:morphix_catalog/catalog_support.dart';

/// Project only direct edges from the isolated analyzer's graph v1. Keep
/// canonical library IDs so same-named classes in other packages never match.
Map<String, AgentJson> catalogRelations(
  String content,
  String? revision,
  Set<String> declarations,
) {
  const invalid = AgentCatalogException('Invalid impact graph v1.');
  final graph = jsonDecode(content);
  if (graph is! AgentJson ||
      graph['schemaVersion'] != 1 ||
      graph['nodes'] is! List ||
      graph['edges'] is! List) {
    throw invalid;
  }
  final sha = graph['sha'] ?? '';
  if (sha is! String ||
      (sha.isNotEmpty && !RegExp(r'^[a-fA-F0-9]{7,64}$').hasMatch(sha))) {
    throw invalid;
  }
  if (revision != null && !revision.startsWith(sha.toLowerCase())) {
    throw const AgentCatalogException(
      'Graph revision differs from HEAD. Regenerate the graph.',
    );
  }
  final nodes = <String, AgentJson>{};
  final result = <String, AgentJson>{};
  for (final node in graph['nodes'] as List) {
    if (node is! AgentJson) throw invalid;
    final id = node['id'];
    if (id is! String ||
        id.isEmpty ||
        nodes.containsKey(id) ||
        node['name'] is! String ||
        node['kind'] is! String ||
        (node['component'] != null && node['component'] is! String)) {
      throw invalid;
    }
    nodes[id] = node;
    if (declarations.contains(id) && node['kind'] == 'widget') {
      result[id] = {
        'status': 'partial',
        if (sha.isNotEmpty) 'sha': sha,
        'dependencies': <AgentJson>[],
        'dependents': <AgentJson>[],
        'truncated': false,
      };
    }
  }

  void add(String id, String direction, AgentJson other, AgentJson edge) {
    final entry = result[id];
    if (entry == null) return;
    final items = entry[direction] as List<AgentJson>;
    if (items.length >= 25) {
      entry['truncated'] = true;
      return;
    }
    items.add({
      for (final key in ['id', 'name', 'kind', 'component'])
        if (other[key] != null) key: other[key],
      'edgeKind': edge['kind'],
      'uncertain': edge['uncertain'] ?? false,
    });
  }

  for (final edge in graph['edges'] as List) {
    if (edge is! AgentJson) throw invalid;
    final from = edge['from'];
    final to = edge['to'];
    if (from is! String ||
        to is! String ||
        !nodes.containsKey(from) ||
        !nodes.containsKey(to) ||
        edge['kind'] is! String ||
        (edge.containsKey('uncertain') && edge['uncertain'] is! bool)) {
      throw invalid;
    }
    add(from, 'dependencies', nodes[to]!, edge);
    add(to, 'dependents', nodes[from]!, edge);
  }
  return result;
}
