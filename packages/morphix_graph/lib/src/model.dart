/// Data model of `morphix-graph/graph.json` (docs/plans/impact-graph.md).
///
/// An edge `A -> B` means "A depends on B". The impact of changing B goes up
/// the edges in reverse.
library;

/// `schemaVersion` of `graph.json` and of the impact result. Changes are
/// additive only.
const graphSchemaVersion = 1;

/// Kinds of node.
abstract final class NodeKind {
  /// A Flutter widget class (`@Morphix` or a subtype of `Widget`).
  static const widget = 'widget';

  /// A class with only static constant fields, or a top-level `const`.
  static const token = 'token';

  /// A theme builder (`@MorphixTheme`, returns `ThemeData`) or the ambient
  /// theme read with `Theme.of(context)` ([ambientThemeId]). Always global.
  static const theme = 'theme';

  /// A function annotated with `@Story` or `@Preview`.
  static const story = 'story';

  /// Any other top-level declaration (enum, helper, `State`, extension...).
  static const symbol = 'symbol';

  /// A Dart file: links the files of a PR to the declarations in them.
  static const file = 'file';

  static const all = {widget, token, theme, story, symbol, file};
}

/// Kinds of edge.
abstract final class EdgeKind {
  /// A instantiates, calls or names B.
  static const uses = 'uses';

  /// A extends, mixes in or implements B.
  static const extendsKind = 'extends';

  /// A reads a member of the token B.
  static const token = 'token';

  /// A reads the theme (`Theme.of(context)`), or the ambient theme is built
  /// by the theme declaration B.
  static const theme = 'theme';

  static const all = {uses, extendsKind, token, theme};
}

/// Synthetic node for the theme a widget reads from its `BuildContext`.
///
/// Widgets that call `Theme.of(context)` point to it; it points to every
/// theme declaration of the package. There is no static edge from a widget
/// to `buildDsTheme`, so this node is what links them.
const ambientThemeId = 'morphix:theme';

class GraphNode {
  const GraphNode({
    required this.id,
    required this.kind,
    required this.name,
    this.file,
    this.component,
    this.hash = '',
    this.global = false,
  });

  factory GraphNode.fromJson(Map<String, Object?> json) => GraphNode(
    id: '${json['id']}',
    kind: '${json['kind']}',
    name: '${json['name'] ?? json['id']}',
    file: json['file'] as String?,
    component: json['component'] as String?,
    hash: '${json['hash'] ?? ''}',
    global: json['global'] == true,
  );

  /// `package:<pkg>/<path>#<Name>` for declarations, the library URI for
  /// files, [ambientThemeId] for the ambient theme.
  final String id;

  /// One of [NodeKind].
  final String kind;

  /// Declaration name (`DsCard`) or file path for file nodes.
  final String name;

  /// Path relative to the analyzed package root, `/` separators. Null for
  /// the ambient theme.
  final String? file;

  /// Morphix component id (`ds_card`): `@Morphix(id:)` or the class name in
  /// snake case. Set for widgets, their `State` class and stories.
  final String? component;

  /// Hash of the declaration tokens (comments and whitespace ignored).
  final String hash;

  /// Changes to this node are reported as one "global change" line.
  final bool global;

  GraphNode copyWith({String? component, bool? global}) => GraphNode(
    id: id,
    kind: kind,
    name: name,
    file: file,
    component: component ?? this.component,
    hash: hash,
    global: global ?? this.global,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind,
    'name': name,
    if (file != null) 'file': file,
    if (component != null) 'component': component,
    'hash': hash,
    if (global) 'global': true,
  };
}

class GraphEdge {
  const GraphEdge({
    required this.from,
    required this.to,
    required this.kind,
    this.uncertain = false,
  });

  factory GraphEdge.fromJson(Map<String, Object?> json) => GraphEdge(
    from: '${json['from']}',
    to: '${json['to']}',
    kind: '${json['kind']}',
    uncertain: json['uncertain'] == true,
  );

  final String from;
  final String to;

  /// One of [EdgeKind].
  final String kind;

  /// The target is only known at runtime (a `Type` literal, a widget passed
  /// as a value). Shown folded.
  final bool uncertain;

  String get key => '$from\u0000$to\u0000$kind';

  Map<String, Object?> toJson() => {
    'from': from,
    'to': to,
    'kind': kind,
    'uncertain': uncertain,
  };
}

/// Contents of `graph.json`.
class Graph {
  const Graph({
    required this.nodes,
    required this.edges,
    this.sha = '',
    this.analyzer = '',
    this.package = '',
    this.errors = 0,
    this.deprecatedUsages,
    this.analyzedPackages = const [],
    this.skippedPackages = const [],
  });

  factory Graph.fromJson(Map<String, Object?> json) {
    final version = json['schemaVersion'];
    if (version != graphSchemaVersion) {
      throw FormatException('Unsupported graph schemaVersion: $version');
    }
    List<Map<String, Object?>> maps(Object? list) => [
      if (list is List)
        for (final e in list)
          if (e is Map) {for (final m in e.entries) '${m.key}': m.value},
    ];
    return Graph(
      sha: '${json['sha'] ?? ''}',
      analyzer: '${json['analyzer'] ?? ''}',
      package: '${json['package'] ?? ''}',
      errors: json['errors'] is int ? json['errors'] as int : 0,
      deprecatedUsages: json['deprecatedUsages'] is List
          ? maps(json['deprecatedUsages'])
          : null,
      analyzedPackages:
          (json['analyzedPackages'] as List?)?.cast<String>() ?? const [],
      skippedPackages:
          (json['skippedPackages'] as List?)?.cast<String>() ?? const [],
      nodes: [for (final m in maps(json['nodes'])) GraphNode.fromJson(m)],
      edges: [for (final m in maps(json['edges'])) GraphEdge.fromJson(m)],
    );
  }

  /// Commit of the analyzed checkout (passed with `--sha`).
  final String sha;

  /// Version of `package:analyzer` that produced the graph.
  final String analyzer;

  /// Name of the analyzed package.
  final String package;

  /// Number of files with resolution errors (missing imports, ...). A graph
  /// with errors is still usable but may miss edges.
  final int errors;

  /// Null for older graphs which did not scan deprecated references.
  final List<Map<String, Object?>>? deprecatedUsages;
  final List<String> analyzedPackages;
  final List<String> skippedPackages;

  /// Sorted by id.
  final List<GraphNode> nodes;

  /// Sorted by `from`, `to`, `kind`.
  final List<GraphEdge> edges;

  Map<String, GraphNode> get nodesById => {for (final n in nodes) n.id: n};

  Map<String, Object?> toJson() => {
    'schemaVersion': graphSchemaVersion,
    'sha': sha,
    'analyzer': analyzer,
    'package': package,
    'errors': errors,
    if (deprecatedUsages != null) ...{
      'deprecatedUsages': deprecatedUsages,
      'analyzedPackages': analyzedPackages,
      'skippedPackages': skippedPackages,
    },
    'nodes': [for (final n in nodes) n.toJson()],
    'edges': [for (final e in edges) e.toJson()],
  };
}
