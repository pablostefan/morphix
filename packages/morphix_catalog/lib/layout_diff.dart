/// Layout diff between the Base and the Head of one story, in words.
///
/// Both sides are the semantics nodes that `morphix a11y` writes
/// (`morphix-a11y/a11y.json`: label, value, flags and `rect`
/// `[left, top, width, height]` in logical pixels). The diff matches the
/// elements by what a user perceives (label, then role, then occurrence)
/// and describes sizes, positions, values, states and the reading order.
///
/// Pure Dart, shared by the CLI (`morphix verify`) and the MCP
/// (`morphix_what_changed`). Labels and values come from the app and are
/// untrusted: callers choose how to quote them ([describeLayoutDiff]).
library;

/// One semantics node of a story.
class LayoutNode {
  const LayoutNode({
    required this.label,
    this.value = '',
    this.flags = const {},
    this.left = 0,
    this.top = 0,
    this.width = 0,
    this.height = 0,
  });

  /// Parses a node of `a11y.json`; missing fields become empty or zero.
  factory LayoutNode.fromJson(Map<String, Object?> json) {
    final rect = json['rect'];
    final r = rect is List
        ? [for (final v in rect) v is num ? v.toDouble() : 0.0]
        : const <double>[];
    double at(int i) => i < r.length ? r[i] : 0;
    return LayoutNode(
      label: json['label'] is String ? (json['label'] as String).trim() : '',
      value: json['value'] is String ? (json['value'] as String).trim() : '',
      flags: {
        if (json['flags'] case final List<Object?> f)
          for (final e in f)
            if (e is String) e,
      },
      left: at(0),
      top: at(1),
      width: at(2),
      height: at(3),
    );
  }

  final String label;
  final String value;
  final Set<String> flags;
  final double left;
  final double top;
  final double width;
  final double height;

  /// What identifies the element for a user: its label, or its role when
  /// it has no label.
  String get identity {
    if (label.isNotEmpty) return 'label:$label';
    final role = _roleOf(flags);
    return role == null ? 'node' : 'role:$role';
  }

  /// Name shown in sentences: the label, or the role in Portuguese.
  String get displayName => label.isNotEmpty ? label : _roleName(flags);
}

/// Kind of a [LayoutChange].
enum LayoutChangeKind {
  added,
  removed,
  resized,
  moved,
  valueChanged,
  stateChanged
}

/// One difference between Base and Head.
class LayoutChange {
  const LayoutChange({
    required this.kind,
    required this.name,
    this.before,
    this.after,
    this.addedFlags = const {},
    this.removedFlags = const {},
  });

  final LayoutChangeKind kind;

  /// Element name (label or role); untrusted text from the app.
  final String name;
  final LayoutNode? before;
  final LayoutNode? after;
  final Set<String> addedFlags;
  final Set<String> removedFlags;

  double get dx => (after?.left ?? 0) - (before?.left ?? 0);
  double get dy => (after?.top ?? 0) - (before?.top ?? 0);
  double get dw => (after?.width ?? 0) - (before?.width ?? 0);
  double get dh => (after?.height ?? 0) - (before?.height ?? 0);

  /// The text got taller while its width did not grow: it probably wrapped
  /// into more lines (or the font grew).
  bool get likelyWrapped =>
      kind == LayoutChangeKind.resized &&
      before != null &&
      before!.height > 0 &&
      after!.height / before!.height >= 1.6 &&
      dw <= _tolerance;

  Map<String, Object?> toJson() => {
        'kind': kind.name,
        'name': name,
        if (before != null) 'before': _rect(before!),
        if (after != null) 'after': _rect(after!),
        if (kind == LayoutChangeKind.valueChanged) ...{
          'valueBefore': before?.value,
          'valueAfter': after?.value,
        },
        if (addedFlags.isNotEmpty) 'addedFlags': addedFlags.toList()..sort(),
        if (removedFlags.isNotEmpty)
          'removedFlags': removedFlags.toList()..sort(),
        if (likelyWrapped) 'likelyWrapped': true,
      };
}

/// Several elements moved by the same offset: usually the effect of one
/// change above them, described once.
class LayoutShift {
  const LayoutShift({required this.dx, required this.dy, required this.names});

  final double dx;
  final double dy;
  final List<String> names;

  Map<String, Object?> toJson() => {
        'dx': _round(dx),
        'dy': _round(dy),
        'count': names.length,
        'names': names,
      };
}

/// The layout difference of one story.
class LayoutDiff {
  const LayoutDiff({
    required this.changes,
    required this.shifts,
    required this.orderChanged,
  });

  /// Per element, in Head reading order (removed ones last).
  final List<LayoutChange> changes;

  /// Groups of elements that moved together (not repeated in [changes]).
  final List<LayoutShift> shifts;

  /// The matched elements are read in a different order.
  final bool orderChanged;

  bool get isEmpty => changes.isEmpty && shifts.isEmpty && !orderChanged;

  Map<String, Object?> toJson() => {
        'changes': [for (final c in changes) c.toJson()],
        'shifts': [for (final s in shifts) s.toJson()],
        'orderChanged': orderChanged,
      };
}

/// Differences below this many logical pixels are noise (sub-pixel layout).
const _tolerance = 0.5;

/// Smallest group described as one shift instead of element by element.
const _minShiftGroup = 3;

/// Compares the nodes of the same story in Base and Head.
LayoutDiff diffLayout(List<LayoutNode> base, List<LayoutNode> head) {
  final baseByKey = _keyed(base);
  final headByKey = _keyed(head);

  final changes = <LayoutChange>[];
  final moved = <LayoutChange>[];
  final matchedHeadOrder = <String>[];

  for (final entry in headByKey.entries) {
    final after = entry.value;
    final before = baseByKey[entry.key];
    if (before == null) {
      changes.add(
        LayoutChange(
          kind: LayoutChangeKind.added,
          name: after.displayName,
          after: after,
        ),
      );
      continue;
    }
    matchedHeadOrder.add(entry.key);
    final name = after.displayName;
    if (before.value != after.value) {
      changes.add(
        LayoutChange(
          kind: LayoutChangeKind.valueChanged,
          name: name,
          before: before,
          after: after,
        ),
      );
    }
    final added = after.flags.difference(before.flags);
    final removed = before.flags.difference(after.flags);
    if (added.isNotEmpty || removed.isNotEmpty) {
      changes.add(
        LayoutChange(
          kind: LayoutChangeKind.stateChanged,
          name: name,
          before: before,
          after: after,
          addedFlags: added,
          removedFlags: removed,
        ),
      );
    }
    final resized = (after.width - before.width).abs() > _tolerance ||
        (after.height - before.height).abs() > _tolerance;
    final movedNow = (after.left - before.left).abs() > _tolerance ||
        (after.top - before.top).abs() > _tolerance;
    if (resized) {
      changes.add(
        LayoutChange(
          kind: LayoutChangeKind.resized,
          name: name,
          before: before,
          after: after,
        ),
      );
    } else if (movedNow) {
      moved.add(
        LayoutChange(
          kind: LayoutChangeKind.moved,
          name: name,
          before: before,
          after: after,
        ),
      );
    }
  }

  for (final entry in baseByKey.entries) {
    if (!headByKey.containsKey(entry.key)) {
      changes.add(
        LayoutChange(
          kind: LayoutChangeKind.removed,
          name: entry.value.displayName,
          before: entry.value,
        ),
      );
    }
  }

  // Elements that moved by the same offset are one shift.
  final groups = <(int, int), List<LayoutChange>>{};
  for (final m in moved) {
    (groups[(m.dx.round(), m.dy.round())] ??= []).add(m);
  }
  final shifts = <LayoutShift>[];
  for (final group in groups.values) {
    if (group.length >= _minShiftGroup) {
      shifts.add(
        LayoutShift(
          dx: group.first.dx,
          dy: group.first.dy,
          names: [for (final m in group) m.name],
        ),
      );
    } else {
      changes.addAll(group);
    }
  }

  final baseOrder = [
    for (final k in baseByKey.keys)
      if (headByKey.containsKey(k)) k,
  ];
  var orderChanged = false;
  for (var i = 0; i < baseOrder.length; i++) {
    if (baseOrder[i] != matchedHeadOrder[i]) {
      orderChanged = true;
      break;
    }
  }

  return LayoutDiff(
    changes: changes,
    shifts: shifts,
    orderChanged: orderChanged,
  );
}

/// One sentence per difference, in Portuguese, at most [max] (the rest is
/// counted in a last line). [quote] wraps untrusted names and values; the
/// default puts them in double quotes.
List<String> describeLayoutDiff(
  LayoutDiff diff, {
  int max = 12,
  String Function(String text)? quote,
}) {
  final q = quote ?? (String s) => '"$s"';
  final lines = <String>[];
  for (final c in diff.changes) {
    lines.add(switch (c.kind) {
      LayoutChangeKind.added =>
        'Novo elemento ${q(c.name)} (${_size(c.after!)}).',
      LayoutChangeKind.removed => 'Elemento ${q(c.name)} removido.',
      LayoutChangeKind.valueChanged =>
        '${q(c.name)}: valor ${q(c.before!.value)} → ${q(c.after!.value)}.',
      LayoutChangeKind.stateChanged => '${q(c.name)}: ${_states(c)}.',
      LayoutChangeKind.resized => _resized(c, q),
      LayoutChangeKind.moved => '${q(c.name)} ${_offset(c.dx, c.dy)}.',
    });
  }
  for (final s in diff.shifts) {
    lines.add(
      '${s.names.length} elementos ${_offset(s.dx, s.dy, plural: true)} '
      'juntos (provável efeito de um elemento acima ou ao lado), '
      'entre eles ${s.names.take(3).map(q).join(', ')}.',
    );
  }
  if (diff.orderChanged) lines.add('A ordem de leitura mudou.');
  if (lines.length <= max) return lines;
  return [
    ...lines.take(max),
    '… mais ${lines.length - max} diferença(s) de layout.',
  ];
}

String _resized(LayoutChange c, String Function(String) q) {
  final parts = <String>[];
  if (c.dw.abs() > _tolerance) {
    parts.add('largura ${_n(c.before!.width)} → ${_n(c.after!.width)}');
  }
  if (c.dh.abs() > _tolerance) {
    parts.add('altura ${_n(c.before!.height)} → ${_n(c.after!.height)}');
  }
  final moved = c.dx.abs() > _tolerance || c.dy.abs() > _tolerance;
  return '${q(c.name)}: ${parts.join(', ')}'
      '${c.likelyWrapped ? ' (provável quebra em mais linhas)' : ''}'
      '${moved ? '; também ${_offset(c.dx, c.dy)}' : ''}.';
}

String _offset(double dx, double dy, {bool plural = false}) {
  final verb = plural ? 'moveram' : 'moveu';
  final parts = <String>[
    if (dy.abs() > _tolerance)
      '${_n(dy.abs())} px para ${dy > 0 ? 'baixo' : 'cima'}',
    if (dx.abs() > _tolerance)
      '${_n(dx.abs())} px para a ${dx > 0 ? 'direita' : 'esquerda'}',
  ];
  return '$verb ${parts.join(' e ')}';
}

String _states(LayoutChange c) {
  final parts = <String>[
    for (final f in c.addedFlags.toList()..sort()) 'agora ${_flagName(f)}',
    for (final f in c.removedFlags.toList()..sort())
      'deixou de ser ${_flagName(f)}',
  ];
  return parts.join(', ');
}

String _size(LayoutNode n) => '${_n(n.width)}×${_n(n.height)}';

String _n(double v) =>
    v == v.roundToDouble() ? '${v.toInt()}' : v.toStringAsFixed(1);

num _round(double v) =>
    v == v.roundToDouble() ? v.toInt() : double.parse(v.toStringAsFixed(1));

List<num> _rect(LayoutNode n) => [
      _round(n.left),
      _round(n.top),
      _round(n.width),
      _round(n.height),
    ];

/// Nodes keyed by identity and occurrence (`label:OK#2`), in reading order.
Map<String, LayoutNode> _keyed(List<LayoutNode> nodes) {
  final seen = <String, int>{};
  final out = <String, LayoutNode>{};
  for (final n in nodes) {
    final id = n.identity;
    final i = seen[id] = (seen[id] ?? 0) + 1;
    out['$id#$i'] = n;
  }
  return out;
}

String? _roleOf(Set<String> flags) {
  for (final role in const [
    'button',
    'link',
    'textField',
    'image',
    'header',
    'slider',
  ]) {
    if (flags.contains(role)) return role;
  }
  return null;
}

String _roleName(Set<String> flags) => switch (_roleOf(flags)) {
      'button' => 'botão sem rótulo',
      'link' => 'link sem rótulo',
      'textField' => 'campo de texto sem rótulo',
      'image' => 'imagem sem rótulo',
      'header' => 'título sem rótulo',
      'slider' => 'controle deslizante sem rótulo',
      _ => 'elemento sem rótulo',
    };

/// Names of the flags written by the a11y test (`_node` in the hidden
/// catalog): `button`, `link`, `textField`, `header`, `image`, `slider`,
/// `selected`, `checked`, `toggled`, `disabled`.
String _flagName(String flag) => switch (flag) {
      'disabled' => 'desabilitado',
      'checked' => 'marcado',
      'selected' => 'selecionado',
      'toggled' => 'ligado',
      'button' => 'botão',
      'link' => 'link',
      'header' => 'título',
      'image' => 'imagem',
      'textField' => 'campo de texto',
      'slider' => 'controle deslizante',
      _ => flag,
    };
