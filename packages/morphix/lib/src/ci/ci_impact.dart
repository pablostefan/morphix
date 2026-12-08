/// Impact axis of the PR review (docs/plans/impact-graph.md).
///
/// This file only reads the `impact.json` written by
/// `morphix_graph impact`. `package:morphix` never depends on
/// `morphix_graph` (it brings `package:analyzer` into the team's app):
/// `ci_graph.dart` runs the tool in `.dart_tool/morphix/graph/` and parses its
/// output with [GraphImpact.fromJson].
library;

import 'ci_report.dart';

/// The "Impact" `<details>` block of the PR comment (slot
/// [CommentBlock.impact] of `buildPrComment`). Null when there is nothing
/// to show: no [impact], or no dependent component and no global change.
///
/// [titles] maps component ids to their manifest titles.
///
/// TODO(G1, task S-C): render the folded list. Until then the comment has
/// no impact block.
CommentDetails? buildImpactDetails(
  GraphImpact? impact, {
  Map<String, String> titles = const {},
}) => null;

/// Roles of `components.<id>.impact.role` in `morphix-review.json`.
abstract final class ImpactRoles {
  static const changed = 'changed';
  static const dependent = 'dependent';
  static const global = 'global';
}

/// A declaration whose hash changed between Base and Head.
class ImpactChangedSymbol {
  const ImpactChangedSymbol({
    required this.id,
    required this.name,
    required this.kind,
    required this.change,
    this.file,
    this.component,
    this.global = false,
  });

  factory ImpactChangedSymbol.fromJson(Map<String, Object?> json) =>
      ImpactChangedSymbol(
        id: '${json['id'] ?? ''}',
        name: '${json['name'] ?? json['id'] ?? ''}',
        kind: '${json['kind'] ?? ''}',
        change: '${json['change'] ?? ''}',
        file: json['file'] as String?,
        component: json['component'] as String?,
        global: json['global'] == true,
      );

  final String id;
  final String name;

  /// `widget`, `token`, `theme`, `story`, `symbol`.
  final String kind;

  /// `added`, `modified`, `removed` or `file` (no Base graph).
  final String change;
  final String? file;
  final String? component;
  final bool global;
}

/// A declaration that depends on changed symbols, up to `max_depth`.
class ImpactDependent {
  const ImpactDependent({
    required this.id,
    required this.name,
    required this.kind,
    required this.depth,
    this.component,
    this.path = const [],
    this.via = const [],
    this.uncertain = false,
  });

  factory ImpactDependent.fromJson(Map<String, Object?> json) =>
      ImpactDependent(
        id: '${json['id'] ?? ''}',
        name: '${json['name'] ?? json['id'] ?? ''}',
        kind: '${json['kind'] ?? ''}',
        component: json['component'] as String?,
        depth: _int(json['depth']),
        path: _strings(json['path']),
        via: _strings(json['via']),
        uncertain: json['uncertain'] == true,
      );

  final String id;
  final String name;
  final String kind;
  final String? component;
  final int depth;

  /// Names from this declaration to the changed symbol.
  final List<String> path;

  /// Ids of the changed symbols that reach it.
  final List<String> via;
  final bool uncertain;
}

/// A global node (theme, `graph.globals`) that changed or was reached.
class ImpactGlobal {
  const ImpactGlobal({
    required this.id,
    required this.name,
    required this.reason,
    this.path = const [],
    this.components = const [],
  });

  factory ImpactGlobal.fromJson(Map<String, Object?> json) => ImpactGlobal(
    id: '${json['id'] ?? ''}',
    name: '${json['name'] ?? json['id'] ?? ''}',
    reason: '${json['reason'] ?? ''}',
    path: _strings(json['path']),
    components: _strings(json['components']),
  );

  final String id;
  final String name;

  /// `changed` or `dependent`.
  final String reason;
  final List<String> path;

  /// Components that read it at any depth, sorted.
  final List<String> components;
}

/// `components.<id>` of `impact.json`: the `impact` sub-object of
/// `morphix-review.json` without `visual` (added in G2).
class ImpactComponent {
  const ImpactComponent({
    required this.role,
    this.via = const [],
    this.path = const [],
    this.depth = 0,
    this.uncertain = false,
  });

  factory ImpactComponent.fromJson(Map<String, Object?> json) =>
      ImpactComponent(
        role: '${json['role'] ?? ''}',
        via: _strings(json['via']),
        path: _strings(json['path']),
        depth: _int(json['depth']),
        uncertain: json['uncertain'] == true,
      );

  /// One of [ImpactRoles].
  final String role;
  final List<String> via;
  final List<String> path;
  final int depth;
  final bool uncertain;

  /// The `impact` sub-object written to `morphix-review.json`.
  Map<String, Object?> toReviewJson() => {
    'role': role,
    'via': via,
    'path': path,
    'depth': depth,
    if (uncertain) 'uncertain': true,
  };
}

/// Parsed `impact.json` (output of `morphix_graph impact`).
class GraphImpact {
  const GraphImpact({
    required this.baseAvailable,
    required this.maxDepth,
    this.changed = const [],
    this.dependents = const [],
    this.globals = const [],
    this.components = const {},
  });

  /// Throws [FormatException] when [json] is not an impact result of
  /// `schemaVersion: 1`.
  factory GraphImpact.fromJson(Object? json) {
    if (json is! Map) {
      throw const FormatException('impact.json is not an object.');
    }
    if (json['schemaVersion'] != 1) {
      throw FormatException(
        'Unsupported impact schemaVersion: ${json['schemaVersion']}',
      );
    }
    final components = json['components'];
    return GraphImpact(
      baseAvailable: json['baseAvailable'] == true,
      maxDepth: _int(json['maxDepth']),
      changed: [
        for (final m in _maps(json['changed'])) ImpactChangedSymbol.fromJson(m),
      ],
      dependents: [
        for (final m in _maps(json['dependents'])) ImpactDependent.fromJson(m),
      ],
      globals: [
        for (final m in _maps(json['globals'])) ImpactGlobal.fromJson(m),
      ],
      components: {
        if (components is Map)
          for (final e in components.entries)
            if (e.value is Map)
              '${e.key}': ImpactComponent.fromJson(_map(e.value as Map)),
      },
    );
  }

  /// False when the Base graph was not available (MX-802).
  final bool baseAvailable;
  final int maxDepth;
  final List<ImpactChangedSymbol> changed;
  final List<ImpactDependent> dependents;
  final List<ImpactGlobal> globals;

  /// Component id to its impact, sorted by id.
  final Map<String, ImpactComponent> components;

  /// Keeps only the components in [ids] (the Head manifest): the graph
  /// names every public widget, not only Morphix components. Lists of
  /// global changes keep only those ids too.
  GraphImpact onlyComponents(Set<String> ids) => GraphImpact(
    baseAvailable: baseAvailable,
    maxDepth: maxDepth,
    changed: changed,
    dependents: dependents,
    globals: [
      for (final g in globals)
        ImpactGlobal(
          id: g.id,
          name: g.name,
          reason: g.reason,
          path: g.path,
          components: [
            for (final c in g.components)
              if (ids.contains(c)) c,
          ],
        ),
    ],
    components: {
      for (final e in components.entries)
        if (ids.contains(e.key)) e.key: e.value,
    },
  );

  /// Components with role `dependent`.
  Iterable<String> get dependentComponents => [
    for (final e in components.entries)
      if (e.value.role == ImpactRoles.dependent) e.key,
  ];

  /// Whether a global node (theme, `graph.globals`) changed or was reached.
  bool get hasGlobal => globals.isNotEmpty;
}

int _int(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

List<String> _strings(Object? v) => [
  if (v is List)
    for (final s in v) '$s',
];

Map<String, Object?> _map(Map m) => {
  for (final e in m.entries) '${e.key}': e.value,
};

List<Map<String, Object?>> _maps(Object? v) => [
  if (v is List)
    for (final m in v)
      if (m is Map) _map(m),
];
