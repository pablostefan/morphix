/// Impact axis of the PR review (docs/plans/impact-graph.md).
///
/// This file only reads the `impact.json` written by
/// `morphix_graph impact`. `package:morphix` never depends on
/// `morphix_graph` (it brings `package:analyzer` into the team's app):
/// `ci_graph.dart` runs the tool in `.dart_tool/morphix/graph/` and parses its
/// output with [GraphImpact.fromJson].
library;

import 'ci_context.dart';
import 'ci_cross.dart';
import 'ci_report.dart';

/// The "Impact" `<details>` block of the PR comment (slot
/// [CommentBlock.impact] of `buildPrComment`). Null when there is nothing
/// to show: no [impact], or no dependent component, no global change and no
/// change without an edge.
///
/// [titles] maps component ids to their manifest titles. With [cross] (G2,
/// the visual diff ran), dependents are split into "visually affected",
/// "no visual change" and "not compared", and components whose pixels
/// changed without a graph edge get the first line. With [mermaid], the
/// block starts with a diagram of at most 15 nodes when it fits the budget.
/// Without [cross] and [mermaid] the block is exactly the G1 one.
CommentDetails? buildImpactDetails(
  GraphImpact? impact, {
  Map<String, String> titles = const {},
  ImpactCross? cross,
  bool mermaid = false,
}) {
  if (impact == null) return null;
  final dependents = [
    for (final e in impact.components.entries)
      if (e.value.role == ImpactRoles.dependent) e,
  ]..sort(_byDepthThenId);
  final unexpected = cross?.unexpected ?? const <String>[];
  if (dependents.isEmpty && impact.globals.isEmpty && unexpected.isEmpty) {
    return null;
  }

  // Components named in the bullet list or in a global line, once each.
  final affectedIds = {
    for (final e in dependents) e.key,
    for (final g in impact.globals) ...g.components,
  };
  final affected = affectedIds.length;
  final parts = [
    impact.hasGlobal
        ? '${_plural(affected, 'componente')} ${affected == 1 ? 'afetado' : 'afetados'}, alteração global'
        : _plural(affected, 'dependente'),
    if (cross != null) ...[
      '${affectedIds.where((id) => cross.visual[id] == ImpactVisuals.changed).length} '
          'com alteração nos pixels',
      if (unexpected.isNotEmpty) '${unexpected.length} sem relação no grafo',
    ],
  ];
  final globals = [
    for (final g in impact.globals) _globalLine(g, titles, cross),
  ];
  final changed = impact.changed.isEmpty ? null : _changedLine(impact.changed);
  String line(MapEntry<String, ImpactComponent> e) =>
      _componentLine(e.key, e.value, titles[e.key]);

  final List<_Group> groups;
  if (cross == null) {
    groups = [
      _Group(null, [
        for (final e in dependents)
          if (!e.value.uncertain) line(e),
      ]),
      _Group(
          _uncertainSummary,
          [
            for (final e in dependents)
              if (e.value.uncertain) line(e),
          ],
          folded: true),
    ];
  } else {
    String visualOf(String id) => cross.visual[id] ?? ImpactVisuals.unverified;
    // Pixels confirm an uncertain edge: those go to "visually affected".
    List<String> pick(bool Function(MapEntry<String, ImpactComponent>) test) =>
        [
          for (final e in dependents)
            if (test(e)) line(e),
        ];
    groups = [
      _Group.counted(
        'Afetados visualmente',
        pick((e) => visualOf(e.key) == ImpactVisuals.changed),
      ),
      _Group.counted(
        'Sem alteração visual',
        pick(
          (e) => !e.value.uncertain && visualOf(e.key) == ImpactVisuals.same,
        ),
      ),
      _Group.counted(
        'Não comparados',
        pick(
          (e) =>
              !e.value.uncertain &&
              visualOf(e.key) != ImpactVisuals.same &&
              visualOf(e.key) != ImpactVisuals.changed,
        ),
      ),
      _Group(
        _uncertainSummary,
        pick(
          (e) => e.value.uncertain && visualOf(e.key) != ImpactVisuals.changed,
        ),
        folded: true,
      ),
    ];
  }
  final lead = [
    if (unexpected.isNotEmpty) _unexpectedLine(unexpected, titles),
    ...globals,
  ];
  final diagram =
      mermaid ? buildImpactMermaid(impact, cross: cross, titles: titles) : null;
  return CommentDetails(
    block: CommentBlock.impact,
    summary: 'Impacto (${parts.join(', ')})',
    items: affected + unexpected.length,
    render: (budget) => _renderImpact(lead, changed, groups, diagram, budget),
  );
}

const _uncertainSummary =
    'Possivelmente afetados (widget selecionado em tempo de execução)';

/// A list of the Impact block: plain (no heading), with a bold heading and
/// its count, or folded in a nested `<details>`.
class _Group {
  const _Group(this.heading, this.lines, {this.folded = false});

  _Group.counted(String title, this.lines)
      : heading = '**$title (${lines.length}):**',
        folded = false;

  final String? heading;
  final List<String> lines;
  final bool folded;

  String render(List<String> shown) {
    if (folded) {
      return '<details><summary>$heading: ${lines.length}</summary>\n\n'
          '${shown.join('\n')}\n\n</details>';
    }
    final body = shown.join('\n');
    return heading == null ? body : '$heading\n$body';
  }
}

String _unexpectedLine(List<String> ids, Map<String, String> titles) {
  final names = [for (final id in ids) '**${titles[id] ?? id}** (`$id`)'];
  return '**Pixels alterados sem relação no grafo:** '
      '${_joinCapped(names, _maxChangedNames)}. Nenhuma alteração desta PR '
      'alcança ${ids.length == 1 ? 'este componente' : 'estes componentes'} '
      'no grafo: possível regressão (fonte, recurso, pacote externo ou renderização).';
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
  return '${items.take(max).join(', ')}${more > 0 ? ', e mais $more' : ''}';
}

String _globalLine(
  ImpactGlobal g,
  Map<String, String> titles,
  ImpactCross? cross,
) {
  final components = g.components.isEmpty
      ? 'nenhum componente'
      : _joinCapped([
          for (final id in g.components) titles[id] ?? id,
        ], _maxGlobalComponents);
  final pixels = cross == null
      ? ''
      : '; ${g.components.where((id) => cross.visual[id] == ImpactVisuals.changed).length} '
          'com alteração nos pixels';
  final affecting = 'afetando $components$pixels.';
  if (g.reason == 'dependent' && g.path.length > 1) {
    return '**Alteração global:** `${g.name}` alcança `${g.path.last}` '
        '(${g.path.join(' ← ')}), $affecting';
  }
  final fedBy = g.feeders.isEmpty
      ? ''
      : ' (alimentado por ${_joinCapped([
              for (final f in g.feeders) '`$f`'
            ], _maxChangedNames)})';
  return '**Alteração global:** `${g.name}` foi alterado$fedBy, $affecting';
}

String _changedLine(List<ImpactChangedSymbol> changed) =>
    'Alterado: ${_joinCapped([
          for (final c in changed) '`${c.name}`'
        ], _maxChangedNames)}';

String _componentLine(String id, ImpactComponent c, String? title) {
  final via = c.via.isEmpty ? '' : ' por ${c.via.join(', ')}';
  final path = c.path.isEmpty ? '' : ': ${c.path.join(' → ')}';
  return '- **${title ?? id}** (`$id`)$via$path';
}

String _impactTail(int hidden) => '…e mais $hidden; veja no Morphix Studio.';

/// Entries are the [lead] lines (change without an edge, globals), then the
/// lines of each group in order; the "Changed:" paragraph always follows the
/// lead and is not counted. Keeps the longest prefix that fits [budget] with
/// the "…and K more" line. The [diagram] goes first, only when everything
/// fits with it: it is the first thing dropped. When no entry fits, returns
/// a string longer than [budget] so the caller falls back to its stub.
String _renderImpact(
  List<String> lead,
  String? changed,
  List<_Group> groups,
  String? diagram,
  int budget,
) {
  final total =
      lead.length + groups.fold<int>(0, (sum, g) => sum + g.lines.length);
  String compose(int n) {
    final l = lead.take(n).toList();
    var left = n - l.length;
    final rendered = <String>[];
    for (final g in groups) {
      final shown = g.lines.take(left).toList();
      left -= shown.length;
      if (shown.isNotEmpty) rendered.add(g.render(shown));
    }
    return [
      ...l,
      if (changed != null) changed,
      ...rendered,
      if (n < total) _impactTail(total - n),
    ].join('\n\n');
  }

  if (diagram != null) {
    final full = '$diagram\n\n${compose(total)}';
    if (full.length <= budget) return full;
  }
  for (var n = total; n > 0; n--) {
    final text = compose(n);
    if (text.length <= budget) return text;
  }
  return ' ' * (budget + 1);
}

/// Whether the Impact block carries a Mermaid diagram, from
/// `graph.comment_mermaid`: `always`, `never`, or `auto` (GitHub and GitLab
/// render Mermaid in PR comments; Azure DevOps does not).
bool impactMermaidEnabled(String mode, CiProvider provider) => switch (mode) {
      'always' => true,
      'never' => false,
      _ => provider == CiProvider.github || provider == CiProvider.gitlab,
    };

/// Most nodes in the Impact diagram, the "+K more" node included.
const maxMermaidNodes = 15;

/// Mermaid diagram of the impact, fenced, with its legend line. Null when
/// there is no dependent and no change without an edge (a lone global is
/// already one line of text).
///
/// Nodes, in priority order when there are more than [maxNodes]: changed
/// components and the other changed symbols they are reached through
/// (thick border), components whose pixels changed without an edge, the
/// dependents whose pixels changed, global nodes, then the other
/// dependents. Edges go from the cause to the dependent (dotted when
/// uncertain). With [cross]: red = pixels changed, gray = compared with no
/// change, dashed = not compared. Node ids are generated (`n0`, `n1`...);
/// labels (titles and names come from the repository, so they are
/// untrusted) are escaped with [mermaidLabel].
String? buildImpactMermaid(
  GraphImpact impact, {
  ImpactCross? cross,
  Map<String, String> titles = const {},
  int maxNodes = maxMermaidNodes,
}) {
  final comps = impact.components;
  final dependents = [
    for (final e in comps.entries)
      if (e.value.role == ImpactRoles.dependent) e,
  ]..sort(_byDepthThenId);
  final unexpected = cross?.unexpected ?? const <String>[];
  if (dependents.isEmpty && unexpected.isEmpty) return null;

  String? visualClass(String id) => switch (cross?.visual[id]) {
        ImpactVisuals.changed => 'pixels',
        ImpactVisuals.same => 'same',
        ImpactVisuals.unverified => 'unverified',
        _ => null,
      };
  String key(String via) => comps.containsKey(via) ? 'c:$via' : 's:$via';
  final nodes = <String, _MermaidNode>{};
  void add(String k, String label, List<String> classes) =>
      nodes.putIfAbsent(k, () => _MermaidNode(label, classes));

  final changedIds = [
    for (final e in comps.entries)
      if (e.value.role == ImpactRoles.changed) e.key,
  ]..sort();
  for (final id in changedIds) {
    add('c:$id', titles[id] ?? id, [
      'source',
      if (visualClass(id) case final visual?) visual,
    ]);
  }
  final causes = {
    for (final d in dependents) ...d.value.via,
  }.where((v) => !comps.containsKey(v)).toList()
    ..sort();
  for (final name in causes) {
    add('s:$name', titles[name] ?? name, ['source']);
  }
  for (final id in unexpected) {
    add('c:$id', '${titles[id] ?? id} (sem relação)', ['unexpected']);
  }
  bool pixels(MapEntry<String, ImpactComponent> e) =>
      cross?.visual[e.key] == ImpactVisuals.changed;
  for (final e in dependents.where(pixels)) {
    add('c:${e.key}', titles[e.key] ?? e.key, ['pixels']);
  }
  for (final g in impact.globals) {
    add(
      'g:${g.id}',
      '${g.name} (global, ${_plural(g.components.length, 'componente')})',
      ['source'],
    );
  }
  for (final e in dependents.where((e) => !pixels(e))) {
    add('c:${e.key}', titles[e.key] ?? e.key, [
      if (visualClass(e.key) case final visual?) visual,
    ]);
  }

  var keys = nodes.keys.toList();
  var hidden = 0;
  if (keys.length > maxNodes) {
    hidden = keys.length - (maxNodes - 1);
    keys = keys.take(maxNodes - 1).toList();
  }
  final idOf = {for (var i = 0; i < keys.length; i++) keys[i]: 'n$i'};
  final lines = <String>['flowchart LR'];
  for (final k in keys) {
    lines.add('  ${idOf[k]}["${mermaidLabel(nodes[k]!.label)}"]');
  }
  if (hidden > 0) lines.add('  more["+mais $hidden"]');
  for (final e in dependents) {
    final to = idOf['c:${e.key}'];
    if (to == null) continue;
    for (final v in e.value.via) {
      final from = idOf[key(v)];
      if (from == null || from == to) continue;
      lines.add('  $from ${e.value.uncertain ? '-.->' : '-->'} $to');
    }
  }
  final byClass = <String, List<String>>{};
  for (final k in keys) {
    for (final c in nodes[k]!.classes) {
      (byClass[c] ??= []).add(idOf[k]!);
    }
  }
  for (final c in _mermaidClasses.keys) {
    if (byClass.containsKey(c)) {
      lines.add('  classDef $c ${_mermaidClasses[c]}');
    }
  }
  for (final c in _mermaidClasses.keys) {
    final ids = byClass[c];
    if (ids != null) lines.add('  class ${ids.join(',')} $c');
  }
  final legend = cross == null
      ? 'Borda grossa: alterado nesta PR.'
      : 'Borda grossa: alterado nesta PR · vermelho: pixels alterados · cinza: '
          'sem alteração visual · tracejado: não comparado.';
  return '```mermaid\n${lines.join('\n')}\n```\n\n$legend';
}

class _MermaidNode {
  const _MermaidNode(this.label, this.classes);

  final String label;
  final List<String> classes;
}

/// Styles of the diagram, in the order they are declared.
const _mermaidClasses = {
  'source': 'stroke-width:3px',
  'pixels': 'fill:#ffebe9,stroke:#cf222e,color:#1f2328',
  'same': 'fill:#f6f8fa,stroke:#8c959f,color:#57606a',
  'unverified':
      'fill:#ffffff,stroke:#8c959f,color:#57606a,stroke-dasharray:4 3',
  'unexpected': 'fill:#ffebe9,stroke:#cf222e,color:#1f2328,stroke-width:3px,'
      'stroke-dasharray:4 3',
};

const _maxLabel = 40;
final _safeLabelChar = RegExp(r'[A-Za-z0-9 _.,:/()+-]');

/// Text of a quoted Mermaid label: whitespace collapsed, at most 40
/// characters, and every character outside letters, digits and ` _.,:/()+-`
/// written as a numeric entity (`#60;`), so a title can neither close the
/// label, inject Mermaid statements or HTML, nor close the code fence.
String mermaidLabel(String text) {
  var t = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  final runes = t.runes.toList();
  if (runes.length > _maxLabel) {
    t = '${String.fromCharCodes(runes.take(_maxLabel - 1))}…';
  }
  final out = StringBuffer();
  for (final r in t.runes) {
    final ch = String.fromCharCode(r);
    out.write(_safeLabelChar.hasMatch(ch) ? ch : '#$r;');
  }
  return out.toString();
}

/// Roles of `components.<id>.impact.role` in `morphix-review.json`.
abstract final class ImpactRoles {
  static const changed = 'changed';
  static const dependent = 'dependent';
  static const global = 'global';

  /// Outside the impact set: written only with `visual: unexpected` (G2).
  static const none = 'none';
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
