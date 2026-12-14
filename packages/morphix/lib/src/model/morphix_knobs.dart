/// Supported interactive control types for Morphix Knobs.
enum MorphixKnobType { text, boolean, number, options }

/// Serializable metadata describing a single interactive knob discovered
/// while building a preview story.
class MorphixKnobDescriptor {
  const MorphixKnobDescriptor({
    required this.id,
    required this.label,
    required this.type,
    required this.defaultValue,
    required this.value,
    this.min,
    this.max,
    this.step,
    this.options = const <String>[],
  });

  final String id;
  final String label;
  final MorphixKnobType type;
  final Object defaultValue;
  final Object value;
  final double? min;
  final double? max;
  final double? step;
  final List<String> options;

  static Object? _finiteOrNull(Object? value) =>
      value is num && !value.isFinite ? null : value;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'label': label,
    'type': type.name,
    'defaultValue': _finiteOrNull(defaultValue),
    'value': _finiteOrNull(value),
    if (_finiteOrNull(min) case final m?) 'min': m,
    if (_finiteOrNull(max) case final m?) 'max': m,
    if (_finiteOrNull(step) case final s?) 'step': s,
    if (options.isNotEmpty) 'options': options,
  };
}

/// Live knob controller passed into playground builders.
///
/// `@Morphix` already generates a `Playground` story with one knob per
/// constructor parameter. Use [MorphixKnobs] directly only in a hand-written
/// `@Story` function:
///
/// ```dart
/// @Story(DsButton, name: 'Playground custom')
/// Widget dsButtonPlayground(BuildContext context, MorphixKnobs knobs) {
///   return DsButton(
///     label: knobs.text('label', initial: 'Continuar'),
///     onPressed: knobs.boolean('disabled', initial: false) ? null : () {},
///   );
/// }
/// ```
class MorphixKnobs {
  MorphixKnobs({Map<String, dynamic> values = const <String, dynamic>{}})
    : _values = values;

  final Map<String, dynamic> _values;
  final Map<String, MorphixKnobDescriptor> _descriptors =
      <String, MorphixKnobDescriptor>{};

  List<MorphixKnobDescriptor> get descriptors =>
      List<MorphixKnobDescriptor>.unmodifiable(_descriptors.values);

  /// Editable string knob.
  String text(String id, {required String initial, String? label}) {
    final raw = _values[id];
    final resolved = raw is String ? raw : initial;
    _descriptors[id] = MorphixKnobDescriptor(
      id: id,
      label: label ?? _humanizeId(id),
      type: MorphixKnobType.text,
      defaultValue: initial,
      value: resolved,
    );
    return resolved;
  }

  /// Editable boolean toggle knob.
  bool boolean(String id, {required bool initial, String? label}) {
    final raw = _values[id];
    final bool resolved;
    if (raw is bool) {
      resolved = raw;
    } else if (raw is String && (raw == 'true' || raw == 'false')) {
      resolved = raw == 'true';
    } else {
      resolved = initial;
    }
    _descriptors[id] = MorphixKnobDescriptor(
      id: id,
      label: label ?? _humanizeId(id),
      type: MorphixKnobType.boolean,
      defaultValue: initial,
      value: resolved,
    );
    return resolved;
  }

  /// Editable numeric slider knob.
  double number(
    String id, {
    required double initial,
    double min = 0,
    double max = 100,
    double step = 1,
    String? label,
  }) {
    final raw = _values[id];
    double? parsed;
    if (raw is num) {
      parsed = raw.toDouble();
    } else if (raw is String) {
      parsed = double.tryParse(raw);
    }
    final resolved = (parsed ?? initial).clamp(min, max).toDouble();
    _descriptors[id] = MorphixKnobDescriptor(
      id: id,
      label: label ?? _humanizeId(id),
      type: MorphixKnobType.number,
      defaultValue: initial,
      value: resolved,
      min: min,
      max: max,
      step: step,
    );
    return resolved;
  }

  /// Editable enum / options dropdown knob.
  T options<T>(
    String id, {
    required T initial,
    required List<T> options,
    String Function(T)? labelBuilder,
    String? label,
  }) {
    String labelFor(T item) {
      if (labelBuilder != null) return labelBuilder(item);
      if (item is Enum) return item.name;
      return item.toString();
    }

    final optionLabels = <String>[for (final opt in options) labelFor(opt)];
    final defaultLabel = labelFor(initial);

    final raw = _values[id]?.toString();
    var resolved = initial;
    var resolvedLabel = defaultLabel;
    if (raw != null && raw.isNotEmpty) {
      for (var i = 0; i < options.length; i++) {
        if (optionLabels[i] == raw) {
          resolved = options[i];
          resolvedLabel = optionLabels[i];
          break;
        }
      }
    }

    _descriptors[id] = MorphixKnobDescriptor(
      id: id,
      label: label ?? _humanizeId(id),
      type: MorphixKnobType.options,
      defaultValue: defaultLabel,
      value: resolvedLabel,
      options: optionLabels,
    );
    return resolved;
  }

  static String _humanizeId(String id) {
    final parts = id
        .split(RegExp(r'[_-]+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return id;
    return parts.map((p) => '${p[0].toUpperCase()}${p.substring(1)}').join(' ');
  }
}
