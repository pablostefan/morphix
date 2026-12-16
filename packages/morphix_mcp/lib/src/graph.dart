/// Read-only queries over a published `morphix-graph/graph.json`
/// (docs/plans/impact-graph.md, "Modelo do grafo"). An edge `A -> B` means
/// "A depends on B"; dependents walk the edges backwards.
library;

class GraphNode {
  const GraphNode({
    required this.id,
    required this.name,
    required this.kind,
    this.file = '',
    this.component = '',
    this.global = false,
  });

  factory GraphNode.fromJson(Map<String, Object?> json) => GraphNode(
    id: '${json['id'] ?? ''}',
    name: '${json['name'] ?? json['id'] ?? ''}',
    kind: '${json['kind'] ?? ''}',
    file: '${json['file'] ?? ''}',
    component: '${json['component'] ?? ''}',
    global: json['global'] == true,
  );

  final String id;
  final String name;
  final String kind;
  final String file;
  final String component;
  final bool global;
}

/// One dependent found by [GraphIndex.dependents].
class Dependent {
  const Dependent({
    required this.node,
    required this.depth,
    required this.path,
    required this.uncertain,
  });

  final GraphNode node;
  final int depth;

  /// Names from the dependent down to the queried symbol.
  final List<String> path;
  final bool uncertain;
}

/// A deprecated API use recorded by graph schema v1.
class DeprecatedUsage {
  const DeprecatedUsage({
    required this.from,
    required this.to,
    required this.symbol,
    required this.package,
    required this.module,
    required this.file,
    required this.line,
    required this.column,
    this.introduced = false,
  });

  factory DeprecatedUsage.fromJson(Map<String, Object?> json) =>
      DeprecatedUsage(
        from: json['from']! as String,
        to: json['to']! as String,
        symbol: json['symbol']! as String,
        package: json['package']! as String,
        module: json['module']! as String,
        file: json['file']! as String,
        line: json['line']! as int,
        column: json['column']! as int,
        introduced: json['introduced'] == true,
      );

  final String from;
  final String to;
  final String symbol;
  final String package;
  final String module;
  final String file;
  final int line;
  final int column;
  final bool introduced;
}

class DependentsResult {
  const DependentsResult({
    required this.target,
    required this.dependents,
    required this.globals,
    required this.maxDepth,
    this.truncated = false,
  });

  final GraphNode target;
  final List<Dependent> dependents;

  /// Global nodes (theme) reached: the walk stops there, because a global
  /// change reaches every component that reads it.
  final List<GraphNode> globals;
  final int maxDepth;
  final bool truncated;

  int get directCount => dependents.where((d) => d.depth == 1).length;
  int get indirectCount => dependents.length - directCount;

  /// Component ids among the dependents (and the target), sorted.
  List<String> get components => {
    if (target.component.isNotEmpty) target.component,
    for (final d in dependents)
      if (d.node.component.isNotEmpty) d.node.component,
  }.toList()..sort();
}

class GraphIndex {
  GraphIndex._(
    this.nodes,
    this._reverse,
    this.sha,
    this.deprecatedUsages,
    this.analyzedPackages,
    this.skippedPackages,
    this.errors,
    this.hasDeprecatedUsages,
  );

  factory GraphIndex.fromJson(Map<String, Object?> json) {
    final nodes = <String, GraphNode>{};
    final rawNodes = json['nodes'];
    for (final n in rawNodes is List ? rawNodes : const []) {
      if (n is Map<String, Object?>) {
        final node = GraphNode.fromJson(n);
        if (node.id.isNotEmpty) nodes[node.id] = node;
      }
    }
    final reverse = <String, List<(String, bool)>>{};
    final rawEdges = json['edges'];
    for (final e in rawEdges is List ? rawEdges : const []) {
      if (e is! Map) continue;
      final from = '${e['from']}';
      final to = '${e['to']}';
      if (!nodes.containsKey(from) || !nodes.containsKey(to)) continue;
      (reverse[to] ??= []).add((from, e['uncertain'] == true));
    }
    final rawUsages = json['deprecatedUsages'];
    final hasDeprecatedUsages = json.containsKey('deprecatedUsages');
    if (hasDeprecatedUsages && rawUsages is! List) {
      throw const FormatException('deprecatedUsages inválido.');
    }
    final usages = <DeprecatedUsage>[];
    if (rawUsages is List) {
      for (final value in rawUsages) {
        if (value is! Map<String, Object?> ||
            value['from'] is! String ||
            value['to'] is! String ||
            value['symbol'] is! String ||
            value['package'] is! String ||
            value['module'] is! String ||
            value['file'] is! String ||
            value['line'] is! int ||
            value['column'] is! int ||
            (value['line'] as int) < 1 ||
            (value['column'] as int) < 1) {
          throw const FormatException('deprecatedUsages inválido.');
        }
        usages.add(DeprecatedUsage.fromJson(value));
      }
    }
    List<String>? packageNames(String key) {
      final value = json[key];
      if (value == null) return null;
      if (value is! List || value.any((item) => item is! String)) {
        throw FormatException('$key inválido.');
      }
      return value.cast<String>();
    }

    final errors = json['errors'];
    if (errors != null && (errors is! int || errors < 0)) {
      throw const FormatException('errors inválido.');
    }
    return GraphIndex._(
      nodes,
      reverse,
      '${json['sha'] ?? ''}',
      usages,
      packageNames('analyzedPackages'),
      packageNames('skippedPackages'),
      errors as int?,
      hasDeprecatedUsages,
    );
  }

  final Map<String, GraphNode> nodes;
  final Map<String, List<(String, bool)>> _reverse;
  final String sha;
  final List<DeprecatedUsage> deprecatedUsages;
  final List<String>? analyzedPackages;
  final List<String>? skippedPackages;
  final int? errors;
  final bool hasDeprecatedUsages;

  /// Finds a node by id, name (`DsSpacing`; `DsSpacing.lg` uses the
  /// declaration, the graph has no member nodes), or component id.
  /// Declarations win over `file` nodes.
  GraphNode? find(String query) {
    final q = query.trim();
    if (q.isEmpty) return null;
    if (nodes[q] case final n?) return n;
    final name = q.contains('.') && !q.contains('/') ? q.split('.').first : q;
    final lower = name.toLowerCase();
    GraphNode? byComponent;
    for (final n in nodes.values) {
      if (n.kind == 'file') continue;
      if (n.name == name) return n;
      if (byComponent == null &&
          (n.name.toLowerCase() == lower ||
              (n.component == lower && n.kind == 'widget'))) {
        byComponent = n;
      }
    }
    return byComponent;
  }

  /// Names close to [query], for "did you mean".
  List<String> suggest(String query, {int max = 5}) {
    final q = query.toLowerCase();
    return [
      for (final n in nodes.values)
        if (n.kind != 'file' && n.name.toLowerCase().contains(q)) n.name,
    ].take(max).toList();
  }

  /// Dependents of [target] up to [maxDepth], breadth first. Certain edges
  /// first; a node reached only through an uncertain edge is marked
  /// uncertain. The walk does not cross global nodes.
  DependentsResult dependents(GraphNode target, {int maxDepth = 3}) {
    final found = <String, Dependent>{};
    final globals = <String, GraphNode>{};
    for (final allowUncertain in [false, true]) {
      var frontier = <(String, List<String>, bool)>[
        (target.id, [target.name], false),
      ];
      final seen = {target.id};
      for (var depth = 1; depth <= maxDepth && frontier.isNotEmpty; depth++) {
        final next = <(String, List<String>, bool)>[];
        for (final (id, path, uncertain) in frontier) {
          for (final (from, edgeUncertain)
              in _reverse[id] ?? const <(String, bool)>[]) {
            if (edgeUncertain && !allowUncertain) continue;
            if (!seen.add(from)) continue;
            final node = nodes[from]!;
            if (node.kind == 'file') continue;
            final p = [node.name, ...path];
            final u = uncertain || edgeUncertain;
            if (node.global) {
              globals[node.id] = node;
              continue;
            }
            found.putIfAbsent(
              from,
              () => Dependent(node: node, depth: depth, path: p, uncertain: u),
            );
            next.add((from, p, u));
          }
        }
        frontier = next;
      }
    }
    final list = found.values.toList()
      ..sort(
        (a, b) => a.depth != b.depth
            ? a.depth.compareTo(b.depth)
            : a.node.name.compareTo(b.node.name),
      );
    // Check the final frontier only after both walks. Cycles, file nodes
    // and nodes already reached by another route do not extend coverage.
    final truncated = list
        .where((d) => d.depth == maxDepth)
        .any(
          (d) =>
              _reverse[d.node.id]?.any((edge) {
                final id = edge.$1;
                return id != target.id &&
                    !found.containsKey(id) &&
                    !globals.containsKey(id) &&
                    nodes[id]!.kind != 'file';
              }) ??
              false,
        );
    return DependentsResult(
      target: target,
      dependents: list,
      globals: globals.values.toList(),
      maxDepth: maxDepth,
      truncated: truncated,
    );
  }

  /// Components that read the global node [global] directly (the theme
  /// readers): what a global change reaches.
  List<String> globalReach(GraphNode global) => {
    for (final (from, _) in _reverse[global.id] ?? const <(String, bool)>[])
      if (nodes[from]!.component.isNotEmpty) nodes[from]!.component,
  }.toList()..sort();

  /// Files (package-relative) of the declarations of component [id].
  List<String> filesOf(String id) => {
    for (final n in nodes.values)
      if (n.component == id && n.file.isNotEmpty) n.file,
  }.toList()..sort();
}
