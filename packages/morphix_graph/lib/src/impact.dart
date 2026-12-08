/// Base × Head diff of the graph: changed symbols, their dependents up to
/// `max_depth`, and global changes.
library;

import 'model.dart';

/// How a component is affected (the `impact.role` of `morphix-review.json`).
abstract final class ImpactRole {
  /// A declaration of the component itself changed.
  static const changed = 'changed';

  /// It depends on a changed declaration, up to `max_depth` edges away.
  static const dependent = 'dependent';

  /// It is reached by a global change (theme, `graph.globals`). Listed in
  /// `components` but shown in the comment as one line.
  static const global = 'global';
}

/// How a declaration changed between Base and Head.
abstract final class ChangeKind {
  static const added = 'added';
  static const modified = 'modified';
  static const removed = 'removed';

  /// No Base graph: every declaration of a changed file counts as changed.
  static const file = 'file';
}

/// A declaration whose hash differs between Base and Head.
class ChangedSymbol {
  const ChangedSymbol({
    required this.id,
    required this.name,
    required this.kind,
    required this.change,
    this.file,
    this.component,
    this.global = false,
  });

  final String id;
  final String name;
  final String kind;

  /// One of [ChangeKind].
  final String change;
  final String? file;
  final String? component;
  final bool global;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'kind': kind,
    'change': change,
    if (file != null) 'file': file,
    if (component != null) 'component': component,
    if (global) 'global': true,
  };
}

/// A declaration that depends on one or more changed symbols.
class Dependent {
  const Dependent({
    required this.id,
    required this.name,
    required this.kind,
    required this.depth,
    required this.path,
    required this.via,
    this.component,
    this.uncertain = false,
  });

  final String id;
  final String name;
  final String kind;
  final String? component;

  /// Edges between this declaration and the nearest changed symbol.
  final int depth;

  /// Names from this declaration to the changed symbol (`[DsCard,
  /// DsButton]`), shortest certain path first.
  final List<String> path;

  /// Ids of every changed symbol that reaches this one within `max_depth`.
  final List<String> via;

  /// Only reached through an uncertain edge.
  final bool uncertain;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'kind': kind,
    if (component != null) 'component': component,
    'depth': depth,
    'path': path,
    'via': via,
    'uncertain': uncertain,
  };
}

/// A global node (theme, `graph.globals`) that changed or was reached.
class GlobalChange {
  const GlobalChange({
    required this.id,
    required this.name,
    required this.reason,
    required this.path,
    required this.components,
    this.feeders = const [],
  });

  final String id;
  final String name;

  /// `changed` (the global itself changed) or `dependent` (a changed symbol
  /// reaches it, e.g. a token read by the theme).
  final String reason;

  /// Names from the global node to the changed symbol.
  final List<String> path;

  /// Every component that reads it, at any depth, sorted.
  final List<String> components;

  /// Names of the changed non-global symbols that reach it within
  /// `max_depth`, also when the global itself changed (the tokens a changed
  /// theme reads), sorted.
  final List<String> feeders;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'reason': reason,
    'path': path,
    'components': components,
    if (feeders.isNotEmpty) 'feeders': feeders,
  };
}

/// Per-component summary, the shape of `components.<id>.impact` in
/// `morphix-review.json` (without `visual`, added by the visual cross).
class ComponentImpact {
  const ComponentImpact({
    required this.role,
    this.via = const [],
    this.path = const [],
    this.depth = 0,
    this.uncertain = false,
  });

  /// One of [ImpactRole].
  final String role;

  /// Components (or declaration names when not a component) that cause it,
  /// e.g. `[ds_button]` or `[DsSpacing]`.
  final List<String> via;
  final List<String> path;
  final int depth;
  final bool uncertain;

  Map<String, Object?> toJson() => {
    'role': role,
    'via': via,
    'path': path,
    'depth': depth,
    if (uncertain) 'uncertain': true,
  };
}

/// Result of [computeImpact], written by `morphix_graph impact`.
class ImpactResult {
  const ImpactResult({
    required this.baseAvailable,
    required this.maxDepth,
    required this.changed,
    required this.dependents,
    required this.globals,
    required this.components,
  });

  /// False when there was no Base graph: changed symbols are every
  /// declaration in a changed file (MX-802).
  final bool baseAvailable;
  final int maxDepth;
  final List<ChangedSymbol> changed;
  final List<Dependent> dependents;
  final List<GlobalChange> globals;

  /// Component id to its impact, sorted by id.
  final Map<String, ComponentImpact> components;

  Map<String, Object?> toJson() => {
    'schemaVersion': graphSchemaVersion,
    'baseAvailable': baseAvailable,
    'maxDepth': maxDepth,
    'changed': [for (final c in changed) c.toJson()],
    'dependents': [for (final d in dependents) d.toJson()],
    'globals': [for (final g in globals) g.toJson()],
    'components': {for (final e in components.entries) e.key: e.value.toJson()},
  };
}

/// Diffs [base] against [head].
///
/// - With [base]: a declaration changed when it was added, removed or its
///   hash differs. With [changedFiles] (paths relative to the analyzed
///   package root), only declarations in those files count: the published
///   Base may be ahead of the merge base.
/// - Without [base]: every declaration in [changedFiles] counts as changed
///   ([ChangeKind.file]).
///
/// Dependents are collected up the reversed edges up to [maxDepth], never
/// through a global node (reaching one adds a [GlobalChange] instead) nor
/// through another changed symbol (so `via` lists the nearest causes).
/// [globals] adds names (or ids) to the nodes flagged `global` in [head].
ImpactResult computeImpact({
  required Graph head,
  Graph? base,
  List<String>? changedFiles,
  int maxDepth = 3,
  List<String> globals = const [],
}) {
  final headById = head.nodesById;
  final files = changedFiles?.map(_normalizePath).toSet();
  bool inScope(GraphNode n) =>
      files == null || (n.file != null && files.contains(n.file));
  bool isDecl(GraphNode n) => n.kind != NodeKind.file && n.file != null;
  bool isGlobal(GraphNode n) =>
      n.global ||
      globals.contains(n.name) ||
      globals.contains(n.id) ||
      globals.any((g) => g.contains('#') && n.id.endsWith(g));

  // 1. Changed symbols.
  final changed = <ChangedSymbol>[];
  ChangedSymbol symbol(GraphNode n, String change) => ChangedSymbol(
    id: n.id,
    name: n.name,
    kind: n.kind,
    change: change,
    file: n.file,
    component: n.component,
    global: isGlobal(n),
  );
  if (base != null) {
    final baseById = base.nodesById;
    for (final n in head.nodes.where(isDecl).where(inScope)) {
      final b = baseById[n.id];
      if (b == null) {
        changed.add(symbol(n, ChangeKind.added));
      } else if (b.hash != n.hash) {
        changed.add(symbol(n, ChangeKind.modified));
      }
    }
    for (final b in base.nodes.where(isDecl).where(inScope)) {
      if (!headById.containsKey(b.id)) {
        changed.add(symbol(b, ChangeKind.removed));
      }
    }
  } else if (files != null) {
    for (final n in head.nodes.where(isDecl).where(inScope)) {
      changed.add(symbol(n, ChangeKind.file));
    }
  }
  changed.sort((a, b) => a.id.compareTo(b.id));

  // 2. Reverse adjacency: who depends on each node.
  final dependentsOf = <String, List<GraphEdge>>{};
  for (final e in head.edges) {
    (dependentsOf[e.to] ??= []).add(e);
  }

  final seeds = {
    for (final c in changed)
      if (c.change != ChangeKind.removed && headById.containsKey(c.id)) c.id,
  };
  final reached = <String, _Reach>{};
  final globalHits = <String, GlobalChange>{};
  final feeders = <String, Set<String>>{};
  String nameOf(String id) => headById[id]?.name ?? id;

  for (final seed in seeds) {
    // Never expand through a global node or another changed symbol: what
    // lies above another seed is reached (and attributed) from that seed,
    // so `via` names only the nearest changed symbols.
    bool stops(String id) {
      if (id != seed && seeds.contains(id)) return true;
      final n = headById[id];
      return n != null && isGlobal(n);
    }

    final node = headById[seed]!;
    if (isGlobal(node)) {
      globalHits.putIfAbsent(
        seed,
        () => GlobalChange(
          id: seed,
          name: node.name,
          reason: 'changed',
          path: [node.name],
          components: _componentsReaching(seed, dependentsOf, headById),
        ),
      );
      continue;
    }
    for (final hop in _bfs(seed, dependentsOf, maxDepth, stops)) {
      final target = headById[hop.id];
      if (target == null) continue;
      if (isGlobal(target)) {
        (feeders[hop.id] ??= {}).add(node.name);
        if (!seeds.contains(hop.id)) {
          globalHits[hop.id] = GlobalChange(
            id: hop.id,
            name: target.name,
            reason: 'dependent',
            path: [for (final id in hop.path) nameOf(id)],
            components: _componentsReaching(hop.id, dependentsOf, headById),
          );
        }
        continue;
      }
      if (seeds.contains(hop.id)) continue;
      final prev = reached[hop.id];
      if (prev == null) {
        reached[hop.id] = _Reach(hop, {seed});
      } else {
        prev.seeds.add(seed);
        if (hop.betterThan(prev.best)) prev.best = hop;
      }
    }
  }

  final dependents =
      [
        for (final e in reached.entries)
          Dependent(
            id: e.key,
            name: nameOf(e.key),
            kind: headById[e.key]!.kind,
            component: headById[e.key]!.component,
            depth: e.value.best.depth,
            path: [for (final id in e.value.best.path) nameOf(id)],
            via: e.value.seeds.toList()..sort(),
            uncertain: e.value.best.uncertain,
          ),
      ]..sort((a, b) {
        final c = a.depth.compareTo(b.depth);
        return c != 0 ? c : a.id.compareTo(b.id);
      });
  final globalList = [
    for (final g in globalHits.values)
      GlobalChange(
        id: g.id,
        name: g.name,
        reason: g.reason,
        path: g.path,
        components: g.components,
        feeders: (feeders[g.id] ?? const <String>{}).toList()..sort(),
      ),
  ]..sort((a, b) => a.id.compareTo(b.id));

  // 3. Per-component roll-up: changed > dependent > global.
  String label(String id) {
    final n = headById[id];
    return n?.component ?? n?.name ?? id;
  }

  final components = <String, ComponentImpact>{};
  for (final c in changed) {
    final comp = c.component;
    if (comp == null) continue;
    components[comp] = ComponentImpact(
      role: ImpactRole.changed,
      path: [c.name],
    );
  }
  for (final d in dependents) {
    final comp = d.component;
    if (comp == null) continue;
    final via = {for (final s in d.via) label(s)}..remove(comp);
    if (via.isEmpty) continue; // Its own State or story changed.
    final prev = components[comp];
    if (prev != null && prev.role == ImpactRole.changed) continue;
    if (prev != null &&
        prev.role == ImpactRole.dependent &&
        !_better(d.uncertain, d.depth, prev.uncertain, prev.depth)) {
      components[comp] = ComponentImpact(
        role: ImpactRole.dependent,
        via: ({...prev.via, ...via}.toList()..sort()),
        path: prev.path,
        depth: prev.depth,
        uncertain: prev.uncertain,
      );
      continue;
    }
    components[comp] = ComponentImpact(
      role: ImpactRole.dependent,
      via: ({...?prev?.via, ...via}.toList()..sort()),
      path: d.path,
      depth: d.depth,
      uncertain: d.uncertain,
    );
  }
  for (final g in globalList) {
    for (final comp in g.components) {
      final prev = components[comp];
      if (prev != null && prev.role != ImpactRole.global) continue;
      components[comp] = ComponentImpact(
        role: ImpactRole.global,
        via: ({...?prev?.via, g.name}.toList()..sort()),
        path: prev?.path ?? g.path,
        depth: prev?.depth ?? g.path.length - 1,
      );
    }
  }

  return ImpactResult(
    baseAvailable: base != null,
    maxDepth: maxDepth,
    changed: changed,
    dependents: dependents,
    globals: globalList,
    components: {
      for (final id in components.keys.toList()..sort()) id: components[id]!,
    },
  );
}

String _normalizePath(String path) => path
    .replaceAll('\\', '/')
    .replaceFirst(RegExp(r'^\./'), '')
    .replaceAll(RegExp(r'^/+'), '');

bool _better(bool uncertainA, int depthA, bool uncertainB, int depthB) {
  if (uncertainA != uncertainB) return !uncertainA;
  return depthA < depthB;
}

class _Hop {
  _Hop(this.id, this.depth, this.path, this.uncertain);

  final String id;
  final int depth;

  /// Ids from this node back to the seed.
  final List<String> path;
  final bool uncertain;

  bool betterThan(_Hop other) =>
      _better(uncertain, depth, other.uncertain, other.depth);
}

class _Reach {
  _Reach(this.best, this.seeds);

  _Hop best;
  final Set<String> seeds;
}

/// Nodes that depend on [seed], nearest first. Certain paths are explored
/// before uncertain ones, so a node gets an uncertain hop only when no
/// certain path reaches it within [maxDepth]. Nodes where [stop] is true
/// (global nodes) are returned but not expanded.
List<_Hop> _bfs(
  String seed,
  Map<String, List<GraphEdge>> dependentsOf,
  int maxDepth,
  bool Function(String id) stop,
) {
  final best = <String, _Hop>{};
  for (final allowUncertain in const [false, true]) {
    var frontier = [
      _Hop(seed, 0, [seed], false),
    ];
    final seen = {seed};
    while (frontier.isNotEmpty) {
      final next = <_Hop>[];
      for (final hop in frontier) {
        if (hop.depth >= maxDepth) continue;
        for (final e in dependentsOf[hop.id] ?? const <GraphEdge>[]) {
          if (e.uncertain && !allowUncertain) continue;
          if (!seen.add(e.from)) continue;
          final h = _Hop(e.from, hop.depth + 1, [
            e.from,
            ...hop.path,
          ], hop.uncertain || e.uncertain);
          final prev = best[e.from];
          if (prev == null || h.betterThan(prev)) best[e.from] = h;
          if (!stop(e.from)) next.add(h);
        }
      }
      frontier = next;
    }
  }
  return best.values.toList();
}

/// Components of every node that reaches [id], at any depth and through
/// any edge (the "global change in N components" line).
List<String> _componentsReaching(
  String id,
  Map<String, List<GraphEdge>> dependentsOf,
  Map<String, GraphNode> byId,
) {
  final seen = {id};
  final queue = [id];
  final comps = <String>{};
  final own = byId[id]?.component;
  if (own != null) comps.add(own);
  while (queue.isNotEmpty) {
    final cur = queue.removeLast();
    for (final e in dependentsOf[cur] ?? const <GraphEdge>[]) {
      if (!seen.add(e.from)) continue;
      final c = byId[e.from]?.component;
      if (c != null) comps.add(c);
      queue.add(e.from);
    }
  }
  return comps.toList()..sort();
}
