/// VoiceOver simulation (docs/plans/pages-flows-a11y.md, P1-VO, slice VO-1).
///
/// Pure Dart over the semantics tree that the generated test serializes: no
/// Flutter import, so every rule is unit-tested without a device. The tree is
/// the one VoiceOver reads on iOS, in traversal order; the reading script and
/// the findings are an approximation of it, not the real screen reader.
library;

import 'dart:math' as math;

/// Smallest touch target on iOS, in points (Apple HIG).
const a11yMinTouchTarget = 44.0;

/// The checks, as stable codes (shown in reports, never reused).
abstract final class A11yKinds {
  static const missingLabel = 'missing_label';
  static const imageUnlabeled = 'image_unlabeled';
  static const redundantRole = 'redundant_role';
  static const duplicateLabel = 'duplicate_label';
  static const readingOrder = 'reading_order';
  static const touchTarget = 'touch_target';
  static const offscreen = 'offscreen';
  static const nothingRead = 'nothing_read';

  static const all = [
    missingLabel,
    imageUnlabeled,
    redundantRole,
    duplicateLabel,
    readingOrder,
    touchTarget,
    offscreen,
    nothingRead,
  ];
}

/// Role flags a node can carry (the subset VoiceOver speaks or the rules
/// need). The generated test fills them from `SemanticsData`.
abstract final class A11yFlags {
  static const button = 'button';
  static const link = 'link';
  static const textField = 'textField';
  static const header = 'header';
  static const image = 'image';
  static const slider = 'slider';
  static const selected = 'selected';
  static const checked = 'checked';
  static const toggled = 'toggled';
  static const disabled = 'disabled';
}

/// One stop of the screen reader, in traversal order.
class A11yNode {
  const A11yNode({
    required this.label,
    this.value = '',
    this.hint = '',
    this.flags = const {},
    this.actions = const {},
    this.left = 0,
    this.top = 0,
    this.width = 0,
    this.height = 0,
  });

  factory A11yNode.fromJson(Map<String, Object?> json) {
    final rect = json['rect'];
    final r = rect is List
        ? [for (final v in rect) v is num ? v.toDouble() : 0.0]
        : const <double>[];
    return A11yNode(
      label: _str(json['label']),
      value: _str(json['value']),
      hint: _str(json['hint']),
      flags: {
        if (json['flags'] case final List<Object?> f)
          for (final e in f) '$e',
      },
      actions: {
        if (json['actions'] case final List<Object?> a)
          for (final e in a) '$e',
      },
      left: r.isNotEmpty ? r[0] : 0,
      top: r.length > 1 ? r[1] : 0,
      width: r.length > 2 ? r[2] : 0,
      height: r.length > 3 ? r[3] : 0,
    );
  }

  final String label;
  final String value;
  final String hint;
  final Set<String> flags;
  final Set<String> actions;

  /// Global rectangle, in logical pixels (iOS points at scale 1).
  final double left;
  final double top;
  final double width;
  final double height;

  double get right => left + width;
  double get bottom => top + height;

  bool has(String flag) => flags.contains(flag);

  /// Something the user can activate or edit.
  bool get isInteractive =>
      has(A11yFlags.button) ||
      has(A11yFlags.link) ||
      has(A11yFlags.textField) ||
      has(A11yFlags.slider) ||
      actions.contains('tap') ||
      actions.contains('increase');

  Map<String, Object?> toJson() => {
    'label': label,
    if (value.isNotEmpty) 'value': value,
    if (hint.isNotEmpty) 'hint': hint,
    if (flags.isNotEmpty) 'flags': flags.toList()..sort(),
    if (actions.isNotEmpty) 'actions': actions.toList()..sort(),
    'rect': [left, top, width, height],
  };

  static String _str(Object? v) => v is String ? v.trim() : '';
}

/// One problem found in a story, with the traversal position of its nodes
/// (1-based, the number VoiceOver users would swipe to).
class A11yFinding {
  const A11yFinding({
    required this.kind,
    required this.message,
    this.positions = const [],
  });

  final String kind;
  final String message;
  final List<int> positions;

  Map<String, Object?> toJson() => {
    'kind': kind,
    'message': message,
    if (positions.isNotEmpty) 'positions': positions,
  };
}

/// Where a story is rendered; drives the order and bounds checks.
class A11yViewport {
  const A11yViewport({
    required this.width,
    required this.height,
    this.textScale = 1,
    this.rtl = false,
  });

  final double width;
  final double height;
  final double textScale;
  final bool rtl;
}

final _rolePt = RegExp(
  r'(^|\s)(bot[aã]o|link|imagem|[ií]cone|cabe[cç]alho)(\s|$)',
  caseSensitive: false,
);
final _roleEn = RegExp(
  r'(^|\s)(button|link|image|icon|heading|header)(\s|$)',
  caseSensitive: false,
);

/// Runs every check over [nodes] (traversal order) and returns the findings.
List<A11yFinding> checkA11y(
  List<A11yNode> nodes, {
  required A11yViewport viewport,
}) {
  final out = <A11yFinding>[];

  if (nodes.isEmpty) {
    return [
      const A11yFinding(
        kind: A11yKinds.nothingRead,
        message:
            'VoiceOver finds nothing to read: the story exposes no accessible '
            'element.',
      ),
    ];
  }

  // Per node: label, role, touch target and bounds.
  for (var i = 0; i < nodes.length; i++) {
    final n = nodes[i];
    final pos = i + 1;
    final spoken = n.label.isNotEmpty || n.value.isNotEmpty;

    if (n.has(A11yFlags.image) && n.label.isEmpty) {
      out.add(
        A11yFinding(
          kind: A11yKinds.imageUnlabeled,
          message:
              'Image without a label: VoiceOver reads only "image". Label it '
              'or hide it with ExcludeSemantics if it is decorative.',
          positions: [pos],
        ),
      );
    } else if (n.isInteractive && !spoken) {
      out.add(
        A11yFinding(
          kind: A11yKinds.missingLabel,
          message:
              'Interactive element without a label: VoiceOver reads only its '
              'role. Add a Semantics label, a tooltip or a visible text.',
          positions: [pos],
        ),
      );
    }

    if (n.label.isNotEmpty &&
        (_rolePt.hasMatch(n.label) || _roleEn.hasMatch(n.label)) &&
        (n.isInteractive ||
            n.has(A11yFlags.image) ||
            n.has(A11yFlags.header))) {
      out.add(
        A11yFinding(
          kind: A11yKinds.redundantRole,
          message:
              'The label "${n.label}" repeats the role: VoiceOver already '
              'says it after the label.',
          positions: [pos],
        ),
      );
    }

    if (n.isInteractive && n.width > 0 && n.height > 0) {
      if (n.width < a11yMinTouchTarget || n.height < a11yMinTouchTarget) {
        out.add(
          A11yFinding(
            kind: A11yKinds.touchTarget,
            message:
                '"${_name(n)}" is ${_n(n.width)}x${_n(n.height)}; the iOS '
                'minimum is ${_n(a11yMinTouchTarget)}x${_n(a11yMinTouchTarget)}'
                '.',
            positions: [pos],
          ),
        );
      }
    }

    // Outside the viewport only matters with large text, where fixed
    // layouts push content away; at scale 1 it is usually a scroll view.
    if (viewport.textScale > 1 &&
        n.width > 0 &&
        (n.right > viewport.width + 1 || n.left < -1)) {
      out.add(
        A11yFinding(
          kind: A11yKinds.offscreen,
          message:
              '"${_name(n)}" leaves the screen with text at '
              '${_n(viewport.textScale)}x (Larger Text).',
          positions: [pos],
        ),
      );
    }
  }

  // Same label on several interactive elements: no context to tell apart.
  final byLabel = <String, List<int>>{};
  final shown = <String, String>{};
  for (var i = 0; i < nodes.length; i++) {
    final n = nodes[i];
    if (n.isInteractive && n.label.isNotEmpty) {
      final key = n.label.toLowerCase();
      shown.putIfAbsent(key, () => n.label);
      byLabel.putIfAbsent(key, () => []).add(i + 1);
    }
  }
  for (final e in byLabel.entries) {
    if (e.value.length > 1) {
      out.add(
        A11yFinding(
          kind: A11yKinds.duplicateLabel,
          message:
              '${e.value.length} elements are all read as "${shown[e.key]}": the '
              'user cannot tell them apart. Add the context to each label.',
          positions: e.value,
        ),
      );
    }
  }

  // Reading order against visual order: a stop that sits entirely above the
  // previous one went backwards. Rows read top to bottom are fine in any
  // direction; the horizontal order is only checked inside one row.
  final jumps = <int>[];
  for (var i = 1; i < nodes.length; i++) {
    final a = nodes[i - 1];
    final b = nodes[i];
    if (a.height <= 0 || b.height <= 0) continue;
    final tolerance = math.min(a.height, b.height) / 2;
    final sameRow = (a.top - b.top).abs() < tolerance;
    final wentUp = b.bottom <= a.top + 1 && !sameRow;
    final wentBack =
        sameRow && (viewport.rtl ? b.left > a.right + 1 : b.right < a.left - 1);
    if (wentUp || wentBack) jumps.add(i + 1);
  }
  if (jumps.isNotEmpty) {
    out.add(
      A11yFinding(
        kind: A11yKinds.readingOrder,
        message:
            'VoiceOver reads ${jumps.length == 1 ? 'one element' : '${jumps.length} elements'} '
            'out of the visual order (${viewport.rtl ? 'right to left' : 'top to bottom, left to right'}). '
            'Use a Semantics sortKey (OrdinalSortKey) or reorder the widgets.',
        positions: jumps,
      ),
    );
  }

  return out;
}

String _name(A11yNode n) =>
    n.label.isNotEmpty ? n.label : (n.value.isNotEmpty ? n.value : 'no label');

String _n(double v) => v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);

/// Text a VoiceOver user hears for [node], in the order iOS speaks it:
/// label, value, traits, then the hint after a pause.
///
/// [lang] is `pt` (default) or `en`.
String readingLine(A11yNode node, {String lang = 'pt'}) {
  final t = _traits[lang] ?? _traits['pt']!;
  final parts = <String>[
    if (node.label.isNotEmpty) node.label,
    if (node.value.isNotEmpty && node.value != node.label) node.value,
  ];
  if (node.has(A11yFlags.toggled)) parts.add(t['toggled']!);
  if (node.has(A11yFlags.checked)) parts.add(t['checked']!);
  if (node.has(A11yFlags.selected)) parts.add(t['selected']!);
  if (node.has(A11yFlags.disabled)) parts.add(t['disabled']!);
  if (node.has(A11yFlags.header)) {
    parts.add(t['header']!);
  } else if (node.has(A11yFlags.textField)) {
    parts.add(t['textField']!);
  } else if (node.has(A11yFlags.slider)) {
    parts.add(t['slider']!);
  } else if (node.has(A11yFlags.link)) {
    parts.add(t['link']!);
  } else if (node.has(A11yFlags.button)) {
    parts.add(t['button']!);
  } else if (node.has(A11yFlags.image)) {
    parts.add(t['image']!);
  }
  final spoken = parts.join(', ');
  // Nothing at all to say: show it, instead of an empty line.
  if (spoken.isEmpty && node.hint.isEmpty) {
    return lang == 'en' ? '(no label)' : '(sem rótulo)';
  }
  if (node.hint.isEmpty) return spoken;
  return spoken.isEmpty ? node.hint : '$spoken. ${node.hint}';
}

/// The numbered reading script of a story, one stop per line.
List<String> readingScript(List<A11yNode> nodes, {String lang = 'pt'}) => [
  for (var i = 0; i < nodes.length; i++)
    '${i + 1}. ${readingLine(nodes[i], lang: lang)}',
];

const _traits = {
  'pt': {
    'button': 'botão',
    'link': 'link',
    'textField': 'campo de texto',
    'header': 'cabeçalho',
    'image': 'imagem',
    'slider': 'ajustável',
    'selected': 'selecionado',
    'checked': 'marcado',
    'toggled': 'ligado',
    'disabled': 'esmaecido',
  },
  'en': {
    'button': 'button',
    'link': 'link',
    'textField': 'text field',
    'header': 'heading',
    'image': 'image',
    'slider': 'adjustable',
    'selected': 'selected',
    'checked': 'checked',
    'toggled': 'on',
    'disabled': 'dimmed',
  },
};
