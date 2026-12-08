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
CommentDetails? buildImpactDetails(
  GraphImpact? impact, {
  Map<String, String> titles = const {},
}) {
  if (impact == null) return null;
  final dependents = [
    for (final e in impact.components.entries)
      if (e.value.role == ImpactRoles.dependent) e,
  ]..sort(_byDepthThenId);
  if (dependents.isEmpty && impact.globals.isEmpty) return null;

  // Components named in the bullet list or in a global line, once each.
  final affected = {
    for (final e in dependents) e.key,
    for (final g in impact.globals) ...g.components,
  }.length;
  final summary = impact.hasGlobal
      ? '${_plural(affected, 'component')} affected, global change'
      : _plural(affected, 'dependent');
  final globals = [for (final g in impact.globals) _globalLine(g, titles)];
  final changed = impact.changed.isEmpty ? null : _changedLine(impact.changed);
  String line(MapEntry<String, ImpactComponent> e) =>
      _componentLine(e.key, e.value, titles[e.key]);
  final certain = [
    for (final e in dependents)
      if (!e.value.uncertain) line(e),
  ];
  final uncertain = [
    for (final e in dependents)
      if (e.value.uncertain) line(e),
  ];
  return CommentDetails(
    block: CommentBlock.impact,
    summary: 'Impact ($summary)',
    items: affected,
    render: (budget) =>
        _renderImpact(globals, changed, certain, uncertain, budget),
  );
}

int _byDepthThenId(
  MapEntry<String, ImpactComponent> a,
  MapEntry<String, ImpactComponent> b,
) {
  final byDepth = a.value.depth.compareTo(b.value.depth);
  return byDepth != 0 ? byDepth : a.key.compareTo(b.key);
}

String _plural(int n, String word) => '$n $word${n == 1 ? '' : 's'}';

const _maxChangedNames = 10;
const _maxGlobalComponents = 6;

/// The first [max] of [items] joined, then ", and K more".
String _joinCapped(List<String> items, int max) {
  final more = items.length - max;
  return '${items.take(max).join(', ')}${more > 0 ? ', and $more more' : ''}';
}

String _globalLine(ImpactGlobal g, Map<String, String> titles) {
  final components = g.components.isEmpty
      ? 'no components'
      : _joinCapped([
          for (final id in g.components) titles[id] ?? id,
        ], _maxGlobalComponents);
  final affecting = 'affecting $components.';
  if (g.reason == 'dependent' && g.path.length > 1) {
    return '**Global change:** `${g.name}` reaches `${g.path.last}` '
        '(${g.path.join(' ← ')}), $affecting';
  }
  final fedBy = g.feeders.isEmpty
      ? ''
      : ' (fed by ${_joinCapped([for (final f in g.feeders) '`$f`'], _maxChangedNames)})';
  return '**Global change:** `${g.name}` changed$fedBy, $affecting';
}

String _changedLine(List<ImpactChangedSymbol> changed) =>
    'Changed: ${_joinCapped([for (final c in changed) '`${c.name}`'], _maxChangedNames)}';

String _componentLine(String id, ImpactComponent c, String? title) {
  final via = c.via.isEmpty ? '' : ' via ${c.via.join(', ')}';
  final path = c.path.isEmpty ? '' : ': ${c.path.join(' → ')}';
  return '- **${title ?? id}** (`$id`)$via$path';
}

String _impactTail(int hidden) =>
    '…and $hidden more, see them in Morphix Studio.';

/// Entries are the global lines, then the certain list, then the uncertain
/// list (folded); the "Changed:" paragraph always follows the globals and is
/// not counted. Keeps the longest prefix that fits [budget] with the
/// "…and K more" line; when no entry fits, returns a string longer than
/// [budget] so the caller falls back to its stub.
String _renderImpact(
  List<String> globals,
  String? changed,
  List<String> certain,
  List<String> uncertain,
  int budget,
) {
  final total = globals.length + certain.length + uncertain.length;
  String compose(int n) {
    final g = globals.take(n).toList();
    final c = certain.take(n - g.length).toList();
    final u = uncertain.take(n - g.length - c.length).toList();
    return [
      ...g,
      ?changed,
      if (c.isNotEmpty) c.join('\n'),
      if (u.isNotEmpty)
        '<details><summary>Possibly affected (widget picked at runtime): '
            '${uncertain.length}</summary>\n\n${u.join('\n')}\n\n</details>',
      if (n < total) _impactTail(total - n),
    ].join('\n\n');
  }

  for (var n = total; n > 0; n--) {
    final text = compose(n);
    if (text.length <= budget) return text;
  }
  return ' ' * (budget + 1);
}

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
    this.feeders = const [],
  });

  factory ImpactGlobal.fromJson(Map<String, Object?> json) => ImpactGlobal(
    id: '${json['id'] ?? ''}',
    name: '${json['name'] ?? json['id'] ?? ''}',
    reason: '${json['reason'] ?? ''}',
    path: _strings(json['path']),
    components: _strings(json['components']),
    feeders: _strings(json['feeders']),
  );

  final String id;
  final String name;

  /// `changed` or `dependent`.
  final String reason;
  final List<String> path;

  /// Components that read it at any depth, sorted.
  final List<String> components;

  /// Names of the changed symbols that feed it (e.g. the tokens a changed
  /// theme reads), sorted. Empty when none does.
  final List<String> feeders;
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
///
/// `dependents` and `maxDepth` are not rendered yet: groundwork for G2.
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
          feeders: g.feeders,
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
