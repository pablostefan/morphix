/// Bounded, deliberately conservative evidence from a single Dart unified diff.
///
/// The file path is supplied by the caller (not extracted from patch headers).
/// No raw lines, snippets or arbitrary string literals leave this extractor.
class CiLiteralChange {
  const CiLiteralChange({
    required this.file,
    required this.baseLine,
    required this.headLine,
    required this.before,
    required this.after,
    this.kind = 'literal',
  });

  final String file;
  final int? baseLine;
  final int? headLine;
  final String before;
  final String after;
  final String kind;

  /// Prefer the Head line for links, falling back to Base for removals.
  int get line => headLine ?? baseLine!;

  Map<String, Object?> toJson() => {
    'file': file,
    'line': line,
    'baseLine': baseLine,
    'headLine': headLine,
    'before': before,
    'after': after,
    'kind': kind,
  };
}

class CiLiteralExtraction {
  CiLiteralExtraction({
    required List<CiLiteralChange> literals,
    required this.hasChanges,
    required this.hasStructuralChanges,
    required this.truncated,
  }) : literals = List.unmodifiable(literals);

  final List<CiLiteralChange> literals;

  /// Includes comment/formatting-only changes.
  final bool hasChanges;

  /// True if changed code could not be fully explained by safe literal pairs.
  /// A constructor parameter deletion is also a structural change.
  final bool hasStructuralChanges;

  /// Evidence could not be fully inspected or the output budget was exceeded.
  final bool truncated;
}

const _maxPatchLength = 256 * 1024;
const _maxPatchLines = 4000;
const _maxLineLength = 2048;
const _maxEvidence = 100;

/// Extracts only allowlisted values in matching expressions within the same
/// contiguous edit. Repeated shapes are ambiguous and are not paired.
///
/// A diff without a contiguous lexical prefix on *both* sides cannot tell if
/// an edit belongs to a string or a block comment opened before its hunk.
/// Such patches, malformed/non-Dart patches, and oversized files fail closed.
/// This is still lexical evidence, not a complete Dart syntax tree.
CiLiteralExtraction extractCiLiterals({
  required String file,
  required String patch,
  int maxLiterals = 20,
}) {
  CiLiteralExtraction unknown({bool truncated = false}) => CiLiteralExtraction(
    literals: const [],
    hasChanges: true,
    hasStructuralChanges: true,
    truncated: truncated,
  );

  if (patch.trim().isEmpty) {
    return CiLiteralExtraction(
      literals: const [],
      hasChanges: false,
      hasStructuralChanges: false,
      truncated: false,
    );
  }
  if (patch.length > _maxPatchLength) return unknown(truncated: true);
  if (!file.endsWith('.dart')) return unknown();
  final lines = patch.split('\n');
  if (lines.length > _maxPatchLines ||
      lines.any((line) => line.length > _maxLineLength)) {
    return unknown(truncated: true);
  }
  final hunks = _readHunks(lines);
  if (hunks == null) return unknown(truncated: true);
  if (hunks.isEmpty) return unknown();

  final evidence = <CiLiteralChange>[];
  final limit = maxLiterals.clamp(0, _maxEvidence);
  var hasChanges = false;
  var hasStructuralChanges = false;
  var truncated = false;

  void add(CiLiteralChange change) {
    if (evidence.length < limit) {
      evidence.add(change);
    } else {
      truncated = true;
    }
  }

  // Constructor formals moved to another hunk are not removals.
  final addedCode = <String>[
    for (final hunk in hunks)
      for (final line in hunk)
        if (line.kind == _DiffKind.added) line.text,
  ].join('\n');

  // Contiguous hunks share lexical state: a multiline comment or string
  // may span their boundary.
  final lexed = _lexHunk(hunks.expand((hunk) => hunk).toList());
  if (lexed == null) return unknown(truncated: true);
  var index = 0;
  while (index < lexed.length) {
    if (lexed[index].diff.kind == _DiffKind.context) {
      index++;
      continue;
    }
    hasChanges = true;
    final start = index;
    while (index < lexed.length &&
        lexed[index].diff.kind != _DiffKind.context) {
      index++;
    }
    final edit = lexed.sublist(start, index);
    final old = edit
        .where(
          (line) => line.diff.kind == _DiffKind.removed && line.code.isNotEmpty,
        )
        .toList();
    final next = edit
        .where(
          (line) => line.diff.kind == _DiffKind.added && line.code.isNotEmpty,
        )
        .toList();
    if (_sameFingerprints(old, next)) continue;

    // A unique line shape is not sufficient if the surrounding edit replaces
    // its enclosing call, deletes another expression, or reorders code.
    // Require an aligned run: every changed code line is either unchanged in
    // substance or uniquely matched by shape, in the same order.
    final oldShapes = [for (final line in old) _literalShape(file, line)];
    final nextShapes = [for (final line in next) _literalShape(file, line)];
    final oldCounts = _shapeCounts(oldShapes);
    final nextCounts = _shapeCounts(nextShapes);
    final pending = <CiLiteralChange>[];
    var aligned = old.length == next.length;
    for (var i = 0; aligned && i < old.length; i++) {
      final before = old[i];
      final after = next[i];
      if (before.fingerprint == after.fingerprint) continue;
      final shape = oldShapes[i];
      final afterShape = nextShapes[i];
      if (shape == null ||
          afterShape == null ||
          shape.key != afterShape.key ||
          oldCounts[shape.key] != 1 ||
          nextCounts[shape.key] != 1 ||
          shape.values.length != afterShape.values.length) {
        aligned = false;
        break;
      }
      for (var j = 0; j < shape.values.length; j++) {
        final from = shape.values[j];
        final to = afterShape.values[j];
        if (from == to) continue;
        pending.add(
          CiLiteralChange(
            file: file,
            baseLine: before.diff.baseLine,
            headLine: after.diff.headLine,
            before: from,
            after: to,
          ),
        );
      }
    }
    if (aligned) {
      pending.forEach(add);
    } else {
      hasStructuralChanges = true;
    }

    // A deleted line alone does not prove a prop was removed. Only report
    // an initializing formal in a surviving constructor argument section.
    if (next.isEmpty && _insideConstructor(lexed, start, index)) {
      for (final before in old) {
        if (!before.eligible) continue;
        final prop = _initializingFormal.firstMatch(before.code)?.group(1);
        if (prop == null ||
            _sensitive.hasMatch(prop) ||
            RegExp(r'\bthis\s*\.\s*' + prop + r'\b').hasMatch(addedCode)) {
          continue;
        }
        add(
          CiLiteralChange(
            file: file,
            baseLine: before.diff.baseLine,
            headLine: null,
            before: prop,
            after: '(removed)',
            kind: 'removedProp',
          ),
        );
      }
    }
  }
  return CiLiteralExtraction(
    literals: evidence,
    hasChanges: hasChanges,
    hasStructuralChanges: hasStructuralChanges,
    truncated: truncated,
  );
}

enum _DiffKind { context, removed, added }

class _DiffLine {
  const _DiffLine(this.kind, this.text, this.baseLine, this.headLine);

  final _DiffKind kind;
  final String text;
  final int? baseLine;
  final int? headLine;
}

final _hunkHeader = RegExp(
  r'^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@(?:.*)$',
);

/// Validate hunk counts before extracting evidence: an incomplete patch or a
/// second file must not be mistaken for a complete single-file diff.
List<List<_DiffLine>>? _readHunks(List<String> lines) {
  final result = <List<_DiffLine>>[];
  List<_DiffLine>? hunk;
  var base = 1;
  var head = 1;
  var oldRemaining = 0;
  var nextRemaining = 0;

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i].replaceFirst(RegExp(r'\r$'), '');
    if (line.isEmpty && i == lines.length - 1) continue;
    if (line == r'\ No newline at end of file') {
      if (hunk == null || hunk.isEmpty) return null;
      continue;
    }

    final header = _hunkHeader.firstMatch(line);
    if (header != null) {
      if (oldRemaining != 0 || nextRemaining != 0) return null;
      final oldStart = int.tryParse(header.group(1)!);
      final nextStart = int.tryParse(header.group(3)!);
      final oldCount = int.tryParse(header.group(2) ?? '1');
      final nextCount = int.tryParse(header.group(4) ?? '1');
      if (oldStart == null ||
          nextStart == null ||
          oldCount == null ||
          nextCount == null ||
          oldStart > 100000000 ||
          nextStart > 100000000 ||
          oldCount > _maxPatchLines ||
          nextCount > _maxPatchLines ||
          // For a zero-length range Git records the preceding line. Every
          // nonempty range must start at the next unconsumed source line.
          oldStart != (oldCount == 0 ? base - 1 : base) ||
          nextStart != (nextCount == 0 ? head - 1 : head)) {
        return null;
      }
      oldRemaining = oldCount;
      nextRemaining = nextCount;
      hunk = <_DiffLine>[];
      result.add(hunk);
      continue;
    }

    if (hunk == null) {
      // Git metadata is not code evidence. GitHub patches omit it entirely.
      if (line.startsWith('@@')) return null;
      continue;
    }
    if (line.isEmpty || (oldRemaining == 0 && nextRemaining == 0)) return null;
    switch (line[0]) {
      case ' ':
        if (oldRemaining <= 0 || nextRemaining <= 0) return null;
        hunk.add(
          _DiffLine(_DiffKind.context, line.substring(1), base++, head++),
        );
        oldRemaining--;
        nextRemaining--;
      case '-':
        if (oldRemaining <= 0) return null;
        hunk.add(_DiffLine(_DiffKind.removed, line.substring(1), base++, null));
        oldRemaining--;
      case '+':
        if (nextRemaining <= 0) return null;
        hunk.add(_DiffLine(_DiffKind.added, line.substring(1), null, head++));
        nextRemaining--;
      default:
        return null;
    }
  }
  if (oldRemaining != 0 || nextRemaining != 0) return null;
  return result;
}

class _LexState {
  int commentDepth = 0;
  final modes = <_LexMode>[];
  bool uncertain = false;
}

sealed class _LexMode {}

class _StringMode extends _LexMode {
  _StringMode(this.quote, this.raw);
  final String quote;
  final bool raw;
}

class _InterpolationMode extends _LexMode {
  int braceDepth = 1;
}

class _CodeLine {
  const _CodeLine(this.diff, this.code, this.eligible, this.fingerprint);

  final _DiffLine diff;
  final String code;
  final bool eligible;
  final String fingerprint;
}

List<_CodeLine>? _lexHunk(List<_DiffLine> hunk) {
  final base = _LexState();
  final head = _LexState();
  final result = <_CodeLine>[];
  for (final line in hunk) {
    switch (line.kind) {
      case _DiffKind.context:
        final old = _lexLine(line, base);
        final next = _lexLine(line, head);
        // Diverging lexical state is structural ambiguity, not a literal edit.
        if (old.fingerprint != next.fingerprint ||
            old.eligible != next.eligible) {
          return null;
        }
        result.add(old);
      case _DiffKind.removed:
        result.add(_lexLine(line, base));
      case _DiffKind.added:
        result.add(_lexLine(line, head));
    }
  }
  // An unterminated string/interpolation or malformed lexical input must
  // not expose values. Block comments can continue outside the final hunk.
  if (base.uncertain ||
      head.uncertain ||
      base.modes.isNotEmpty ||
      head.modes.isNotEmpty ||
      base.commentDepth != head.commentDepth) {
    return null;
  }
  return result;
}

_CodeLine _lexLine(_DiffLine line, _LexState state) {
  final source = line.text;
  final code = StringBuffer();
  var hasString = state.modes.isNotEmpty;
  var i = 0;
  while (i < source.length) {
    final mode = state.modes.lastOrNull;
    if (mode is _StringMode) {
      if (source.startsWith(mode.quote, i)) {
        state.modes.removeLast();
        i += mode.quote.length;
      } else if (!mode.raw && source[i] == r'\') {
        i += 2;
      } else if (!mode.raw && source.startsWith(r'${', i)) {
        state.modes.add(_InterpolationMode());
        i += 2;
      } else {
        i++;
      }
      continue;
    }

    // This includes comments nested inside string interpolation expressions.
    if (state.commentDepth > 0) {
      if (source.startsWith('/*', i)) {
        state.commentDepth++;
        i += 2;
      } else if (source.startsWith('*/', i)) {
        state.commentDepth--;
        i += 2;
        code.write(' ');
      } else {
        i++;
      }
      continue;
    }
    if (source.startsWith('//', i)) break;
    if (source.startsWith('/*', i)) {
      state.commentDepth++;
      code.write(' ');
      i += 2;
      continue;
    }
    if (source.startsWith('*/', i)) {
      state.uncertain = true;
      break;
    }
    final char = source[i];
    if (char == "'" || char == '"') {
      hasString = true;
      final quote = source.startsWith(char * 3, i) ? char * 3 : char;
      final raw =
          i > 0 &&
          source[i - 1] == 'r' &&
          (i < 2 || !_identifierChar(source[i - 2]));
      state.modes.add(_StringMode(quote, raw));
      i += quote.length;
      continue;
    }
    if (mode is _InterpolationMode) {
      if (char == '{') {
        mode.braceDepth++;
      } else if (char == '}') {
        if (--mode.braceDepth == 0) state.modes.removeLast();
      }
    } else {
      code.write(char);
    }
    i++;
  }
  final mode = state.modes.lastOrNull;
  if (mode is _StringMode && mode.quote.length == 1) {
    // A non-multiline string cannot consume a following source line.
    state.uncertain = true;
  }

  // String contents (including interpolation) never become literal evidence.
  // Comparing entire string-containing lines avoids treating lexical ambiguity
  // or a changed string as a comment-only change.
  if (hasString) return _CodeLine(line, source.trim(), false, source);
  final normalized = code.toString().trim();
  return _CodeLine(
    line,
    normalized,
    !normalized.startsWith('*') && !_sensitive.hasMatch(normalized),
    _fingerprint(normalized),
  );
}

final _identifier = RegExp(r'[A-Za-z0-9_$]');
bool _identifierChar(String char) =>
    _identifier.hasMatch(char) || char.codeUnitAt(0) > 127;

final _fingerprintTokens = RegExp(
  r'[A-Za-z_$][A-Za-z0-9_$]*|0[xX][0-9A-Fa-f_]+|'
  r'(?:\d[\d_]*(?:\.[\d_]+)?|\.\d+)(?:[eE][+-]?\d+)?|'
  r'\.\.\.\?|\.\.\.|\?\?=|<<=|>>>=|>>=|~/=|'
  r'>>>|\+\+|--|&&|\|\||\?\?|\?\.|=>|==|!=|<=|>=|<<|>>|'
  r'[+*/%&|^~-]=|~/|[^\s]',
);
String _fingerprint(String source) => _fingerprintTokens
    .allMatches(source)
    .map((m) => m.group(0)!)
    .join('\u0000');

bool _sameFingerprints(List<_CodeLine> left, List<_CodeLine> right) {
  if (left.length != right.length) return false;
  for (var i = 0; i < left.length; i++) {
    if (left[i].fingerprint != right[i].fingerprint) return false;
  }
  return true;
}

// Fail closed on common credential/identifier markers, even if a line also
// contains visual arguments. The allowlist is not a general secret scanner.
final _sensitive = RegExp(
  r'(password|passwd|secret|credential|api[_-]?key|access[_-]?key|private[_-]?key|'
  r'api[_-]?token|access[_-]?token|auth|bearer|token|session|otp|'
  r'\bpin\b|pinCode|\b(?:id|key)\b|userId|accountId|clientId|'
  r'phone|email|ssn|creditCard|cardNumber|cvv)',
  caseSensitive: false,
);

const _numberPattern = r'-?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?';
final _number = RegExp(_numberPattern);
final _color = RegExp(r'Color\s*\(\s*0[xX][a-fA-F0-9]{1,8}\s*\)');
final _insets = RegExp(
  r'EdgeInsets(?:Directional)?\s*\.\s*(all|symmetric|only|fromLTRB|fromSTEB)\s*\(([^()]*)\)',
);
const _designFamily =
    r'(?:Radius|Spacing|Sizes?|Colors?|ColorPalette|Typography|TextStyles?|'
    r'FontSizes?|Shadows?|Elevation|Opacity|Durations?|Breakpoints?|'
    r'Insets|Borders?|BorderRadius|BorderWidth)';
final _designRef = RegExp(
  'Ds$_designFamily'
  r'\s*\.\s*[A-Za-z][A-Za-z0-9_]{0,31}',
);

final _visualProperty = RegExp(
  r'^(?:[A-Za-z_]*(?:Padding|Margin|Radius|Height|Width|Size|Spacing|Gap|'
  r'Opacity|Elevation|Thickness|Blur|Spread|Offset|Scale|Duration|'
  r'FontWeight|LetterSpacing|WordSpacing|StrokeWidth|Color|Flex)|'
  r'top|bottom|left|right|start|end|horizontal|vertical|dx|dy|'
  r'opacity|elevation|blur|spread|flex|aspectRatio|lineHeight)$',
  caseSensitive: false,
);
final _visualCall = RegExp(
  r'\b(?:Radius\.(?:circular|elliptical)|BorderRadius\.(?:circular|all)|'
  r'BorderSide|EdgeInsets(?:Directional)?\.(?:all|symmetric|only|fromLTRB|fromSTEB)|'
  r'Size|Offset|Alignment|BoxConstraints|SizedBox|Duration|TextStyle|'
  r'FontWeight|Matrix4\.diagonal3Values)\s*\($',
);
final _binding = RegExp(r'\b([A-Za-z_$][A-Za-z0-9_$]*)\s*[:=]\s*$');
final _staticConst = RegExp(
  r'\b(?:static\s+)?const\s+(?:double\s+|int\s+|num\s+)?[A-Za-z_]\w*\s*=\s*$',
);
final _designFile = RegExp(
  r'(?:^|/)(?:ds_|design_)?(?:spacing|radius|sizes?|color|colors|'
  r'typography|font_sizes?|elevation|opacity|durations?|breakpoints?|'
  r'insets|border_radius|border_width)\.dart$',
  caseSensitive: false,
);

bool _visualNumber(String file, String code, int start) {
  final prefix = code.substring(0, start);
  final property = _binding.firstMatch(prefix)?.group(1);
  if (property != null) {
    return _visualProperty.hasMatch(property) ||
        (_designFile.hasMatch(file) && _staticConst.hasMatch(prefix));
  }
  final open = prefix.lastIndexOf('(');
  if (open < 0) return false;
  return _visualCall.hasMatch(prefix.substring(0, open + 1)) &&
      !prefix.substring(open + 1).contains(')');
}

bool _validNumber(String value) {
  if (value.length > 18 || _number.matchAsPrefix(value)?.end != value.length) {
    return false;
  }
  final parsed = num.tryParse(value);
  return parsed != null && parsed.isFinite && parsed.abs() <= 1000000;
}

bool _validInsets(Match match) {
  final method = match.group(1)!;
  var args = match.group(2)!.trim();
  if (args.endsWith(',')) args = args.substring(0, args.length - 1).trim();
  if (args.isEmpty) return false;
  final params = args.split(',').map((arg) => arg.trim()).toList();
  if (method == 'all' || method == 'fromLTRB' || method == 'fromSTEB') {
    return params.length == (method == 'all' ? 1 : 4) &&
        params.every(_validNumber);
  }
  final allowed = method == 'symmetric'
      ? const {'horizontal', 'vertical'}
      : const {'top', 'bottom', 'left', 'right', 'start', 'end'};
  final names = <String>{};
  for (final param in params) {
    final parts = param.split(':');
    if (parts.length != 2 ||
        !allowed.contains(parts[0].trim()) ||
        !names.add(parts[0].trim()) ||
        !_validNumber(parts[1].trim())) {
      return false;
    }
  }
  return true;
}

class _Shape {
  const _Shape(this.key, this.values);

  final String key;
  final List<String> values;
}

Map<String, int> _shapeCounts(List<_Shape?> shapes) {
  final counts = <String, int>{};
  for (final shape in shapes) {
    if (shape != null) {
      counts.update(shape.key, (count) => count + 1, ifAbsent: () => 1);
    }
  }
  return counts;
}

/// Use recognized whole expressions before scalar matching. If an expression
/// contains arbitrary code, only individually safe, aligned scalars may match.
_Shape? _literalShape(String file, _CodeLine line) {
  if (!line.eligible || line.code.isEmpty) return null;
  final code = line.code;
  final masked = StringBuffer();
  final values = <String>[];
  var i = 0;
  while (i < code.length) {
    Match? accepted;
    // Neither side may belong to a larger identifier or dotted number.
    if (i == 0 || !_identifierChar(code[i - 1]) && code[i - 1] != '.') {
      final color = _color.matchAsPrefix(code, i);
      final insets = _insets.matchAsPrefix(code, i);
      final design = _designRef.matchAsPrefix(code, i);
      final number = _number.matchAsPrefix(code, i);
      if (color != null && _endsToken(code, color.end)) {
        accepted = color;
      } else if (insets != null &&
          _endsToken(code, insets.end) &&
          _validInsets(insets)) {
        accepted = insets;
      } else if (design != null && _endsToken(code, design.end)) {
        accepted = design;
      } else if (number != null &&
          _endsToken(code, number.end) &&
          _validNumber(number.group(0)!) &&
          _visualNumber(file, code, i)) {
        accepted = number;
      }
    }
    if (accepted == null) {
      masked.write(code[i++]);
      continue;
    }
    final value = accepted.group(0)!.replaceAll(RegExp(r'\s+'), '');
    values.add(value);
    masked.write('\u0001');
    i = accepted.end;
  }
  if (values.isEmpty) return null;
  return _Shape(_fingerprint(masked.toString()), values);
}

bool _endsToken(String code, int end) =>
    end == code.length || (!_identifierChar(code[end]) && code[end] != '.');

final _initializingFormal = RegExp(
  r'^(?:required\s+)?this\s*\.\s*([A-Za-z][A-Za-z0-9_]{0,39})(?:\s*=\s*[^,]+)?\s*,$',
);
final _constructorOpen = RegExp(
  r'^(?:const\s+)?([A-Z][A-Za-z0-9_]*)(?:\.[A-Za-z_]\w*)?\s*\(\s*[{\[]$',
);
final _constructorEnd = RegExp(r'^[}\]]\s*\)');
final _requiredFormal = RegExp(r'^required\s+this\s*\.');
final _classOpen = RegExp(
  r'^(?:(?:abstract|base|interface|final|sealed|mixin)\s+)*class\s+'
  r'([A-Z][A-Za-z0-9_]*)\b[^{}]*\{$',
);

bool _insideConstructor(List<_CodeLine> lines, int start, int end) {
  // Look for an unchanged constructor opening, with no intervening end of its
  // argument list, and another surviving argument or end after the deletion.
  int? opening;
  String? className;
  for (var i = start - 1; i >= 0; i--) {
    final line = lines[i];
    if (_constructorEnd.hasMatch(line.code) ||
        line.code.endsWith(';') ||
        line.code == '}') {
      break;
    }
    if (line.diff.kind == _DiffKind.context) {
      final match = _constructorOpen.firstMatch(line.code);
      if (match != null) {
        opening = i;
        className = match.group(1);
        break;
      }
    }
  }
  if (opening == null || end >= lines.length) return false;
  final following = lines[end];
  if (following.diff.kind != _DiffKind.context ||
      !(_initializingFormal.hasMatch(following.code) ||
          _constructorEnd.hasMatch(following.code) ||
          following.code == 'super.key,')) {
    return false;
  }

  // "Foo({ this.value, ... })" can also be an invocation with a set literal.
  // A required initializing formal or a proof of the matching enclosing class
  // distinguishes a declaration. Otherwise leave it as unknown structural code.
  for (var i = opening + 1; i < lines.length; i++) {
    final line = lines[i];
    if (_constructorEnd.hasMatch(line.code)) break;
    if (_requiredFormal.hasMatch(line.code)) return true;
  }
  for (var i = opening - 1; i >= 0; i--) {
    final line = lines[i];
    if (line.diff.kind != _DiffKind.context) break;
    if (line.code.isEmpty) continue;
    final match = _classOpen.firstMatch(line.code);
    if (match != null) return match.group(1) == className;
    // Permit simple member declarations but not an intervening method body.
    if (!line.code.endsWith(';') || RegExp(r'[{}()]').hasMatch(line.code)) {
      break;
    }
  }
  return false;
}
