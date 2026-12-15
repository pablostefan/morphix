/// Token check of the explain axis (phase A0.6 of
/// `docs/plans/ai-pr-context.md`).
///
/// Reads the design-system token table (spacing, radius, color and duration
/// constants of token classes such as `DsSpacing`, plus the colors written
/// in theme files) and checks the hardcoded values a PR introduces against
/// it: "`padding: 17` is not in DsSpacing; nearest token: `DsSpacing.lg`
/// (18)". Deterministic, notes only: it never blocks nor approves.
///
/// The table is read from the Head sources as text (no `package:analyzer`):
/// with the impact graph, only the declarations the graph marked as `token`
/// and the files of `theme` nodes; without it, the `lib/` classes that look
/// like token classes (only `static` members, at least one `static const`).
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'ci_explain.dart';

/// Kinds of value the token check knows.
abstract final class TokenCategories {
  static const spacing = 'spacing';
  static const radius = 'radius';
  static const color = 'color';
  static const duration = 'duration';
  static const all = {spacing, radius, color, duration};
}

/// One design-system value.
class DsToken {
  const DsToken({
    required this.ref,
    required this.owner,
    required this.category,
    required this.value,
    required this.file,
    this.line,
  });

  /// How code refers to it: `DsSpacing.lg`, `colorScheme.primary`.
  final String ref;

  /// Class (or file, for theme colors and top-level constants) it belongs to.
  final String owner;

  /// One of [TokenCategories].
  final String category;

  /// Logical pixels (spacing, radius), milliseconds (duration) or the ARGB
  /// integer (color).
  final num value;

  /// Repository-relative path of the declaration.
  final String file;
  final int? line;

  String get valueText => formatTokenValue(category, value);

  Map<String, Object?> toJson() => {
    'ref': ref,
    'owner': owner,
    'category': category,
    'value': valueText,
    'file': file,
    if (line != null) 'line': line,
  };
}

/// `18`, `1.5`, `200ms` or `0xFF2962FF`.
String formatTokenValue(String category, num value) => switch (category) {
  TokenCategories.color =>
    '0x${value.toInt().toRadixString(16).toUpperCase().padLeft(8, '0')}',
  TokenCategories.duration => '${_num(value)}ms',
  _ => _num(value),
};

String _num(num v) => v == v.roundToDouble()
    ? '${v.toInt()}'
    : v.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');

/// The tokens of a design system.
class TokenTable {
  const TokenTable({this.tokens = const [], this.files = const {}});

  final List<DsToken> tokens;

  /// Repository-relative files the tokens were read from. Values written in
  /// them define the design system, so the check skips them.
  final Set<String> files;

  bool get isEmpty => tokens.isEmpty;

  List<DsToken> of(String category) => [
    for (final t in tokens)
      if (t.category == category) t,
  ];

  /// Distinct owners of [category], in table order.
  List<String> ownersOf(String category) => {
    for (final t in tokens)
      if (t.category == category) t.owner,
  }.toList();
}

// ---------------------------------------------------------------------------
// Reading the table
// ---------------------------------------------------------------------------

final _radiusName = RegExp('radius|radii|corner', caseSensitive: false);
final _spacingName = RegExp(
  'spacing|space|spacer|gap|gutter|inset|padding|margin',
  caseSensitive: false,
);
final _colorName = RegExp('colou?r|palette', caseSensitive: false);

/// Category of a plain number declared in [owner] (class or constant name).
/// [overrides] (class name to category) wins over the name heuristic.
String? _numberCategory(String owner, Map<String, String> overrides) {
  final o = overrides[owner];
  if (o != null) return TokenCategories.all.contains(o) ? o : null;
  if (_radiusName.hasMatch(owner)) return TokenCategories.radius;
  if (_spacingName.hasMatch(owner)) return TokenCategories.spacing;
  return null;
}

/// Builds the table from source texts ([sources]: repository-relative path to
/// Dart source).
///
/// [names]: declaration names marked `token` by the graph; when null, every
/// class that looks like a token class (and every top-level `const` whose
/// name says spacing or radius) is read. [themeFiles]: files whose
/// `name: Color(…)` arguments are theme colors. [classCategories] maps a
/// class name to a category when its name does not say it (`DsGap: spacing`).
TokenTable parseTokenSources(
  Map<String, String> sources, {
  Set<String>? names,
  Set<String> themeFiles = const {},
  Map<String, String> classCategories = const {},
}) {
  final raw = <_RawToken>[];
  for (final e in sources.entries) {
    final path = e.key;
    final text = _blankComments(e.value);
    _readDeclarations(path, text, names, classCategories, raw);
    if (themeFiles.contains(path)) _readThemeColors(path, text, raw);
  }
  // Aliases (`static const lg = md;`, `= DsSpacing.md`), a few rounds.
  final byKey = <String, _RawToken>{
    for (final t in raw)
      if (t.category != null) t.ref: t,
  };
  for (var round = 0; round < 4; round++) {
    var resolved = false;
    for (final t in raw) {
      if (t.category != null || t.alias == null) continue;
      final target = byKey[t.alias!] ?? byKey['${t.owner}.${t.alias}'];
      if (target == null) continue;
      t
        ..category = target.category
        ..value = target.value;
      byKey[t.ref] = t;
      resolved = true;
    }
    if (!resolved) break;
  }
  final seen = <String>{};
  final tokens = <DsToken>[
    for (final t in raw)
      if (t.category != null &&
          t.value != null &&
          seen.add('${t.ref}|${t.category}|${t.value}'))
        DsToken(
          ref: t.ref,
          owner: t.owner,
          category: t.category!,
          value: t.value!,
          file: t.file,
          line: t.line,
        ),
  ];
  return TokenTable(
    tokens: tokens,
    files: {
      for (final t in tokens) t.file,
      for (final f in themeFiles)
        if (sources.containsKey(f)) f,
    },
  );
}

class _RawToken {
  _RawToken({
    required this.ref,
    required this.owner,
    required this.file,
    required this.line,
    this.category,
    this.value,
    this.alias,
  });

  final String ref;
  final String owner;
  final String file;
  final int line;
  String? category;
  num? value;
  final String? alias;
}

/// Same text with comments replaced by spaces (newlines kept), so offsets
/// and line numbers still match the source. Strings are left as they are.
String _blankComments(String s) {
  final out = StringBuffer();
  var i = 0;
  while (i < s.length) {
    final c = s[i];
    if (s.startsWith('//', i)) {
      while (i < s.length && s[i] != '\n') {
        out.write(' ');
        i++;
      }
      continue;
    }
    if (s.startsWith('/*', i)) {
      final end = s.indexOf('*/', i + 2);
      final stop = end < 0 ? s.length : end + 2;
      for (; i < stop; i++) {
        out.write(s[i] == '\n' ? '\n' : ' ');
      }
      continue;
    }
    if (c == "'" || c == '"') {
      final triple = s.startsWith(c * 3, i);
      final close = triple ? c * 3 : c;
      out.write(close);
      i += close.length;
      while (i < s.length && !s.startsWith(close, i)) {
        if (s[i] == r'\' && i + 1 < s.length) {
          out.write(s.substring(i, i + 2));
          i += 2;
          continue;
        }
        if (!triple && s[i] == '\n') break;
        out.write(s[i]);
        i++;
      }
      if (i < s.length && s.startsWith(close, i)) {
        out.write(close);
        i += close.length;
      }
      continue;
    }
    out.write(c);
    i++;
  }
  return out.toString();
}

int _lineAt(String text, int offset) {
  var line = 1;
  for (var i = 0; i < offset && i < text.length; i++) {
    if (text.codeUnitAt(i) == 10) line++;
  }
  return line;
}

/// A statement at bracket depth 0 of [text] from [start] to [end]: ends at
/// `;`, or at the `}` that closes a block opened at depth 0.
class _Stmt {
  const _Stmt(this.start, this.text, {this.block = false, this.bodyStart});

  final int start;
  final String text;

  /// Ended with a `{…}` block (class, method body).
  final bool block;

  /// Offset of the first character after the block's `{`.
  final int? bodyStart;
}

List<_Stmt> _statements(String text, int from, int to) {
  final out = <_Stmt>[];
  var depth = 0;
  var start = from;
  int? blockOpen;
  var i = from;
  while (i < to) {
    final c = text[i];
    if (c == "'" || c == '"') {
      final triple = text.startsWith(c * 3, i);
      final close = triple ? c * 3 : c;
      i += close.length;
      while (i < to && !text.startsWith(close, i)) {
        i += text[i] == r'\' ? 2 : 1;
      }
      i += close.length;
      continue;
    }
    if (c == '(' || c == '[') {
      depth++;
    } else if (c == ')' || c == ']') {
      depth = math.max(0, depth - 1);
    } else if (c == '{') {
      if (depth == 0) blockOpen ??= i;
      depth++;
    } else if (c == '}') {
      depth = math.max(0, depth - 1);
      if (depth == 0 && blockOpen != null) {
        // `=> {…}` and `= {…};` are values, not blocks: wait for the `;`.
        final head = text.substring(start, blockOpen).trimRight();
        if (!head.endsWith('=') && !head.endsWith('=>')) {
          out.add(
            _Stmt(
              start,
              text.substring(start, i + 1),
              block: true,
              bodyStart: blockOpen + 1,
            ),
          );
          start = i + 1;
        }
        blockOpen = null;
      }
    } else if (c == ';' && depth == 0) {
      out.add(_Stmt(start, text.substring(start, i)));
      start = i + 1;
      blockOpen = null;
    }
    i++;
  }
  return out;
}

final _classHead = RegExp(
  r'^\s*(?:@[\w.]+(?:\([^)]*\))?\s+)*'
  r'(?:(?:abstract|final|base|sealed|interface)\s+)*class\s+(\w+)',
);
final _topConst = RegExp(r'^\s*const\s+(?:[\w.<>?]+\s+)?(\w+)\s*=([\s\S]+)$');
final _staticConst = RegExp(
  r'^\s*static\s+const\s+(?:(?!\w+\s*=)[\w.<>?]+\s+)?([\s\S]+)$',
);
final _staticConstType = RegExp(r'^\s*static\s+const\s+([\w.<>?]+)\s+\w+\s*=');

/// Offset of the declaration following member annotations.
int _memberOffset(String text) {
  var i = 0;
  void whitespace() {
    while (i < text.length && RegExp(r'\s').hasMatch(text[i])) {
      i++;
    }
  }

  whitespace();
  while (i < text.length && text[i] == '@') {
    final name = RegExp(r'@[\w.]+').matchAsPrefix(text, i);
    if (name == null) break;
    i = name.end;
    whitespace();
    if (i < text.length && text[i] == '(') {
      var depth = 0;
      do {
        final c = text[i++];
        if (c == "'" || c == '"') {
          final triple = text.startsWith(c * 2, i);
          final close = triple ? c * 3 : c;
          if (triple) i += 2;
          while (i < text.length && !text.startsWith(close, i)) {
            i += text[i] == r'\' ? 2 : 1;
          }
          i = math.min(text.length, i + close.length);
        } else if (c == '(') {
          depth++;
        } else if (c == ')') {
          depth--;
        }
      } while (i < text.length && depth > 0);
    }
    whitespace();
  }
  return i;
}

void _readDeclarations(
  String path,
  String text,
  Set<String>? names,
  Map<String, String> overrides,
  List<_RawToken> out,
) {
  for (final st in _statements(text, 0, text.length)) {
    final cls = _classHead.firstMatch(st.text);
    if (cls != null && st.block && st.bodyStart != null) {
      final name = cls.group(1)!;
      if (name.startsWith('_')) continue;
      final bodyEnd = st.start + st.text.length - 1;
      final members = _statements(text, st.bodyStart!, bodyEnd);
      final isToken = names != null
          ? names.contains(name)
          : _looksLikeTokenClass(name, members);
      if (!isToken) continue;
      for (final m in members) {
        if (m.block) continue;
        final offset = _memberOffset(m.text);
        final declaration = m.text.substring(offset);
        final sc = _staticConst.firstMatch(declaration);
        if (sc == null) continue;
        final type = _staticConstType.firstMatch(declaration)?.group(1);
        _declarators(
          path,
          text,
          _Stmt(m.start + offset, declaration),
          sc.group(1)!,
          name,
          type,
          overrides,
          out,
        );
      }
      continue;
    }
    if (st.block) continue;
    final tc = _topConst.firstMatch(st.text);
    if (tc == null) continue;
    final name = tc.group(1)!;
    if (name.startsWith('_')) continue;
    final wanted = names != null
        ? names.contains(name)
        : _numberCategory(name, overrides) != null || _colorName.hasMatch(name);
    if (!wanted) continue;
    final value = _evaluate(tc.group(2)!, null, name, overrides);
    out.add(
      _RawToken(
        ref: name,
        owner: name,
        file: path,
        line: _lineAt(text, st.start + _nameOffset(st.text, name)),
        category: value?.$1,
        value: value?.$2,
      ),
    );
  }
}

/// Only static members and constructors, at least one `static const`.
bool _looksLikeTokenClass(String name, List<_Stmt> members) {
  var constants = 0;
  final ctor = RegExp(
    '^\\s*(?:const\\s+)?(?:factory\\s+)?$name(?:\\.\\w+)?\\s*\\(',
  );
  for (final m in members) {
    final t = m.text.substring(_memberOffset(m.text));
    if (t.isEmpty) continue;
    if (ctor.hasMatch(t)) continue;
    if (!t.startsWith('static ')) return false;
    if (_staticConst.hasMatch(t) && !m.block) constants++;
  }
  return constants > 0;
}

/// `a = 1, b = 2` of one `static const` statement.
void _declarators(
  String path,
  String text,
  _Stmt stmt,
  String rest,
  String owner,
  String? type,
  Map<String, String> overrides,
  List<_RawToken> out,
) {
  for (final part in _splitTopLevelCommas(rest)) {
    final eq = part.indexOf('=');
    if (eq < 0) continue;
    final name = part.substring(0, eq).trim();
    if (!RegExp(r'^\w+$').hasMatch(name)) continue;
    final expr = part.substring(eq + 1);
    final value = _evaluate(expr, type, owner, overrides);
    final alias = value == null ? _aliasOf(expr) : null;
    out.add(
      _RawToken(
        ref: '$owner.$name',
        owner: owner,
        file: path,
        line: _lineAt(text, stmt.start + _nameOffset(stmt.text, name)),
        category: value?.$1,
        value: value?.$2,
        alias: alias,
      ),
    );
  }
}

/// Offset of the declared [name] (`name =`) in [stmt], 0 when not found.
int _nameOffset(String stmt, String name) =>
    RegExp('\\b$name\\s*=').firstMatch(stmt)?.start ?? 0;

List<String> _splitTopLevelCommas(String s) {
  final parts = <String>[];
  var depth = 0;
  var start = 0;
  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    if ('([{'.contains(c)) depth++;
    if (')]}'.contains(c)) depth = math.max(0, depth - 1);
    if (c == ',' && depth == 0) {
      parts.add(s.substring(start, i));
      start = i + 1;
    }
  }
  parts.add(s.substring(start));
  return parts;
}

String? _aliasOf(String expr) {
  final e = expr.trim();
  return RegExp(r'^[A-Za-z_]\w*(?:\.[A-Za-z_]\w*)?$').hasMatch(e) ? e : null;
}

final _numberText = RegExp(r'^-?\d+(?:\.\d+)?$');
final _hexText = RegExp(r'^0[xX]([0-9a-fA-F]{1,8})$');

/// Category and value of a token expression, or null when it is not one the
/// check understands (expressions, references, other types).
(String, num)? _evaluate(
  String expr,
  String? type,
  String owner,
  Map<String, String> overrides,
) {
  var e = expr.replaceAll(RegExp(r'\s+'), '');
  if (e.startsWith('const')) e = e.substring(5);
  final hex = _hexText.firstMatch(e);
  if (hex != null) {
    final colorOwner =
        type == 'Color' ||
        (type == 'int' && _colorName.hasMatch(owner)) ||
        overrides[owner] == TokenCategories.color ||
        (type == null && _colorName.hasMatch(owner));
    return colorOwner
        ? (TokenCategories.color, int.parse(hex.group(1)!, radix: 16))
        : null;
  }
  if (_numberText.hasMatch(e)) {
    final category = _numberCategory(owner, overrides);
    return category == null ? null : (category, num.parse(e));
  }
  final color = _colorValue(e);
  if (color != null) return (TokenCategories.color, color);
  final radius = RegExp(
    r'^(?:BorderRadius\.all\(Radius\.circular\((-?\d+(?:\.\d+)?)\)\)'
    r'|(?:BorderRadius|BorderRadiusDirectional|Radius)\.circular\((-?\d+(?:\.\d+)?)\))$',
  ).firstMatch(e);
  if (radius != null) {
    return (
      TokenCategories.radius,
      num.parse(radius.group(1) ?? radius.group(2)!),
    );
  }
  final duration = RegExp(r'^Duration\(([^()]*)\)$').firstMatch(e);
  if (duration != null) {
    final ms = durationMs(duration.group(1)!);
    return ms == null ? null : (TokenCategories.duration, ms);
  }
  return null;
}

/// ARGB of `Color(0x…)`, `Color.fromARGB(a, r, g, b)` or
/// `Color.fromRGBO(r, g, b, o)` (whitespace removed), or null.
int? _colorValue(String e) {
  final c = RegExp(r'^Color\(0[xX]([0-9a-fA-F]{1,8})\)$').firstMatch(e);
  if (c != null) return int.parse(c.group(1)!, radix: 16);
  final argb = RegExp(
    r'^Color\.fromARGB\((\d+),(\d+),(\d+),(\d+)\)$',
  ).firstMatch(e);
  if (argb != null) {
    final v = [for (var i = 1; i <= 4; i++) int.parse(argb.group(i)!) & 0xFF];
    return (v[0] << 24) | (v[1] << 16) | (v[2] << 8) | v[3];
  }
  final rgbo = RegExp(
    r'^Color\.fromRGBO\((\d+),(\d+),(\d+),(\d+(?:\.\d+)?)\)$',
  ).firstMatch(e);
  if (rgbo != null) {
    final o = (double.parse(rgbo.group(4)!).clamp(0, 1) * 255).round();
    final v = [for (var i = 1; i <= 3; i++) int.parse(rgbo.group(i)!) & 0xFF];
    return (o << 24) | (v[0] << 16) | (v[1] << 8) | v[2];
  }
  return null;
}

/// Milliseconds of the arguments of `Duration(…)` when all are literal
/// numbers (`milliseconds: 200`, `seconds: 1`), else null.
num? durationMs(String args) {
  const unit = {
    'days': 86400000,
    'hours': 3600000,
    'minutes': 60000,
    'seconds': 1000,
    'milliseconds': 1,
    'microseconds': 0.001,
  };
  num total = 0;
  var any = false;
  for (final part in args.split(',')) {
    final p = part.trim();
    if (p.isEmpty) continue;
    final m = RegExp(r'^(\w+)\s*:\s*(\d+(?:\.\d+)?)$').firstMatch(p);
    if (m == null || !unit.containsKey(m.group(1))) return null;
    total += num.parse(m.group(2)!) * unit[m.group(1)]!;
    any = true;
  }
  return any ? total : null;
}

/// Theme colors: `name: Color(…)` arguments of a theme file. Inside a
/// `ColorScheme(…)` call the reference is `colorScheme.<name>`.
void _readThemeColors(String path, String text, List<_RawToken> out) {
  final re = RegExp(
    r'(\w+)\s*:\s*(?:const\s+)?(Color(?:\.fromARGB|\.fromRGBO)?\s*\([^()]*\))',
  );
  for (final m in re.allMatches(text)) {
    final value = _colorValue(m.group(2)!.replaceAll(RegExp(r'\s+'), ''));
    if (value == null) continue;
    final name = m.group(1)!;
    final callee = _enclosingCallee(text, m.start);
    final ref = callee != null && callee.startsWith('ColorScheme')
        ? 'colorScheme.$name'
        : callee == null
        ? name
        : '$callee($name:)';
    out.add(
      _RawToken(
        ref: ref,
        owner: path.split('/').last,
        file: path,
        line: _lineAt(text, m.start),
        category: TokenCategories.color,
        value: value,
      ),
    );
  }
}

/// Name of the call whose `(` encloses [offset], or null.
String? _enclosingCallee(String text, int offset) {
  var depth = 0;
  for (var k = offset - 1; k >= 0; k--) {
    final c = text[k];
    if (c == ')') depth++;
    if (c == '(') {
      if (depth == 0) {
        final m = RegExp(r'([\w.]+)\s*$').firstMatch(text.substring(0, k));
        return m?.group(1);
      }
      depth--;
    }
    if (c == ';' || c == '{' || c == '}') return null;
  }
  return null;
}

/// Reads the token table of a package.
///
/// [repoRoot] is the repository root, [packageDir] the analyzed package
/// relative to it ('' for the root). With [graph] (the decoded Head
/// `graph.json`), reads the declarations of its `token` nodes and the files
/// of its `theme` nodes; without it, scans `<packageDir>/lib` (generated
/// files skipped, at most [maxFiles]).
TokenTable loadTokenTable({
  required String repoRoot,
  String packageDir = '',
  Map<String, Object?>? graph,
  Map<String, String> classCategories = const {},
  int maxFiles = 2000,
}) {
  final prefix = packageDir.isEmpty || packageDir.endsWith('/')
      ? packageDir
      : '$packageDir/';
  // Graph paths stay inside the repository; links are not followed (the
  // Head checkout is PR content).
  String? read(String rel) {
    if (rel.startsWith('/') || rel.split('/').contains('..')) return null;
    final path = '$repoRoot/$rel';
    if (FileSystemEntity.isLinkSync(path)) return null;
    final f = File(path);
    return f.existsSync() ? f.readAsStringSync() : null;
  }

  final sources = <String, String>{};
  final themeFiles = <String>{};
  Set<String>? names;
  if (graph != null) {
    names = <String>{};
    for (final n in (graph['nodes'] as List?) ?? const []) {
      if (n is! Map || n['file'] is! String) continue;
      final rel = '$prefix${n['file']}';
      if (n['kind'] == 'token') {
        names.add('${n['name']}');
      } else if (n['kind'] == 'theme') {
        themeFiles.add(rel);
      } else {
        continue;
      }
      if (!sources.containsKey(rel)) {
        final text = read(rel);
        if (text != null) sources[rel] = text;
      }
    }
  } else {
    final lib = Directory('$repoRoot/${prefix}lib');
    if (lib.existsSync()) {
      final files =
          lib
              .listSync(recursive: true, followLinks: false)
              .whereType<File>()
              .where(
                (f) =>
                    f.path.endsWith('.dart') &&
                    !RegExp(r'\.(g|freezed|mocks|gr)\.dart$').hasMatch(f.path),
              )
              .map((f) => f.path.replaceAll(r'\', '/'))
              .toList()
            ..sort();
      final root = repoRoot.replaceAll(r'\', '/');
      for (final abs in files.take(maxFiles)) {
        final rel = abs.startsWith('$root/')
            ? abs.substring(root.length + 1)
            : abs;
        final String text;
        try {
          text = File(abs).readAsStringSync();
        } on FileSystemException {
          continue; // Not UTF-8 or unreadable: not a token source.
        }
        sources[rel] = text;
        if (text.contains('ThemeData(')) themeFiles.add(rel);
      }
    }
  }
  return parseTokenSources(
    sources,
    names: names,
    themeFiles: themeFiles,
    classCategories: classCategories,
  );
}

/// [loadTokenTable] with the graph read from [graphFile] when it exists.
TokenTable loadTokenTableFrom({
  required String repoRoot,
  String packageDir = '',
  String? graphFile,
  Map<String, String> classCategories = const {},
}) {
  Map<String, Object?>? graph;
  if (graphFile != null && File(graphFile).existsSync()) {
    final json = jsonDecode(File(graphFile).readAsStringSync());
    if (json is Map<String, Object?>) graph = json;
  }
  return loadTokenTable(
    repoRoot: repoRoot,
    packageDir: packageDir,
    graph: graph,
    classCategories: classCategories,
  );
}

// ---------------------------------------------------------------------------
// Hardcoded values of a PR
// ---------------------------------------------------------------------------

/// A hardcoded value the PR wrote in the Head.
class HardcodedValue {
  const HardcodedValue({
    required this.category,
    required this.value,
    required this.label,
  });

  /// One of [TokenCategories].
  final String category;
  final num value;

  /// How it reads in the code: `padding: 17`, `Color(0xFF2A62FF)`.
  final String label;
}

/// Named arguments whose bare number is a spacing.
const spacingArgNames = {
  'padding',
  'margin',
  'spacing',
  'runSpacing',
  'mainAxisSpacing',
  'crossAxisSpacing',
  'gap',
  'indent',
  'endIndent',
  'horizontal',
  'vertical',
  'left',
  'top',
  'right',
  'bottom',
  // Not `start`/`end`: bare, they are mostly `Tween(end: 1.2)` or
  // `Interval` bounds; `EdgeInsetsDirectional` arguments are read anyway.
};

/// Named arguments whose bare number is a radius.
const radiusArgNames = {'radius', 'borderRadius', 'cornerRadius'};

const _numPattern = r'-?\d+(?:\.\d+)?';

final _gapCall = RegExp(
  '^(?:const\\s+)?(?:SizedBox\\s*\\(\\s*(?:height|width)\\s*:\\s*|Gap\\s*\\(\\s*)'
  '($_numPattern)\\s*,?\\s*\\)\$',
);

/// The hardcoded spacing, radius, color and duration values the PR wrote in
/// the Head side of [l] (`after`). Token references (`DsSpacing.lg`) are not
/// values, and neither are the ones the Base side already had (the other
/// arguments of an edited `EdgeInsets.symmetric(…)`).
List<HardcodedValue> hardcodedValues(CodeLiteral l) {
  if (l.line == null) return const [];
  final head = _valuesIn(l.after, l.name, l.call);
  if (head.isEmpty || l.before.isEmpty) return head;
  final base = <String>[
    for (final v in _valuesIn(l.before, l.name, null))
      '${v.category}|${v.label}',
  ];
  return [
    for (final v in head)
      if (!base.remove('${v.category}|${v.label}')) v,
  ];
}

List<HardcodedValue> _valuesIn(String text, String? name, String? call) {
  if (text.isEmpty || text == redactedValue) return const [];
  final out = <HardcodedValue>[];
  String clean(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

  for (final m in RegExp(
    r'Color(?:\.fromARGB|\.fromRGBO)?\s*\([^()]*\)',
  ).allMatches(text)) {
    final v = _colorValue(m.group(0)!.replaceAll(RegExp(r'\s+'), ''));
    if (v != null && v != 0) {
      out.add(
        HardcodedValue(
          category: TokenCategories.color,
          value: v,
          label: clean(m.group(0)!),
        ),
      );
    }
  }
  for (final m in RegExp(r'Duration\s*\(([^()]*)\)').allMatches(text)) {
    final ms = durationMs(m.group(1)!);
    if (ms != null && ms > 0) {
      out.add(
        HardcodedValue(
          category: TokenCategories.duration,
          value: ms,
          label: clean(m.group(0)!),
        ),
      );
    }
  }
  for (final m in RegExp(
    '(?:BorderRadius|BorderRadiusDirectional|Radius)\\.circular\\s*\\(\\s*($_numPattern)\\s*\\)',
  ).allMatches(text)) {
    final v = num.parse(m.group(1)!);
    if (v > 0) {
      out.add(
        HardcodedValue(
          category: TokenCategories.radius,
          value: v,
          label: clean(m.group(0)!),
        ),
      );
    }
  }
  for (final m in RegExp(
    r'EdgeInsets(?:Directional)?\.(all|symmetric|only|fromLTRB|fromSTEB)\s*\(([^()]*)\)',
  ).allMatches(text)) {
    final ctor = m.group(1)!;
    for (final arg in m.group(2)!.split(',')) {
      final a = RegExp(
        '^\\s*(?:(\\w+)\\s*:\\s*)?($_numPattern)\\s*\$',
      ).firstMatch(arg);
      if (a == null) continue;
      final v = num.parse(a.group(2)!);
      // Zero is no spacing; a negative inset is a deliberate offset.
      if (v <= 0) continue;
      final argName = a.group(1);
      final label = argName != null
          ? '$argName: ${a.group(2)}'
          : ctor == 'all'
          ? '${name ?? 'EdgeInsets.all'}: ${a.group(2)}'
          : clean(m.group(0)!);
      out.add(
        HardcodedValue(
          category: TokenCategories.spacing,
          value: v,
          label: label,
        ),
      );
    }
  }
  for (final m in RegExp(
    '(?:SizedBox\\s*\\(\\s*(?:height|width)\\s*:\\s*|Gap\\s*\\(\\s*)($_numPattern)\\s*\\)',
  ).allMatches(text)) {
    final v = num.parse(m.group(1)!);
    if (v > 0) {
      out.add(
        HardcodedValue(
          category: TokenCategories.spacing,
          value: v,
          label: clean(m.group(0)!),
        ),
      );
    }
  }
  if (out.isNotEmpty || !RegExp('^$_numPattern\$').hasMatch(text)) return out;
  final v = num.parse(text);
  // Only the argument changed (`SizedBox(height: DsSpacing.md → 12)`).
  final gap = call == null ? null : _gapCall.firstMatch(call);
  if (gap != null && num.parse(gap.group(1)!) == v && v > 0) {
    return [
      HardcodedValue(
        category: TokenCategories.spacing,
        value: v,
        label: clean(call!.replaceFirst(RegExp(r'^const\s+'), '')),
      ),
    ];
  }
  // A bare fraction is a factor (gradient radius, scale), not a size.
  if (name == null || v < 1) return out;
  final category = spacingArgNames.contains(name)
      ? TokenCategories.spacing
      : radiusArgNames.contains(name)
      ? TokenCategories.radius
      : null;
  if (category != null) {
    out.add(
      HardcodedValue(category: category, value: v, label: '$name: $text'),
    );
  }
  return out;
}

// ---------------------------------------------------------------------------
// Matching
// ---------------------------------------------------------------------------

/// How a hardcoded value relates to the table.
abstract final class TokenFindingStatus {
  /// Not a token value; [TokenFinding.nearest] is the closest one.
  static const offScale = 'off_scale';

  /// Equal to a token (or, for colors, indistinguishable): use the token.
  static const matchesToken = 'matches_token';

  /// A color far from every design-system color.
  static const noCloseToken = 'no_close_token';
}

class TokenCheckOptions {
  const TokenCheckOptions({
    this.colorDistance = 10,
    this.sameColorDistance = 1,
    this.reportExact = true,
  });

  /// Largest color distance (CIE76 ΔE, plus alpha) for which a token is
  /// suggested as "nearest"; farther is [TokenFindingStatus.noCloseToken].
  final double colorDistance;

  /// Up to this distance a color counts as the token itself.
  final double sameColorDistance;

  /// Also report values equal to a token (`padding: 18` where
  /// `DsSpacing.lg` is 18).
  final bool reportExact;
}

class TokenFinding {
  const TokenFinding({
    required this.file,
    required this.line,
    required this.value,
    required this.status,
    required this.owners,
    this.nearest,
    this.distance,
    this.components = const [],
  });

  final String file;
  final int line;
  final HardcodedValue value;

  /// One of [TokenFindingStatus].
  final String status;

  /// Owners of the tokens of the same category (`DsSpacing`).
  final List<String> owners;
  final DsToken? nearest;

  /// |value − token| for numbers (pixels or ms), ΔE for colors.
  final double? distance;

  /// Components whose files hold the value.
  final List<String> components;

  TokenFinding withComponents(List<String> ids) => TokenFinding(
    file: file,
    line: line,
    value: value,
    status: status,
    owners: owners,
    nearest: nearest,
    distance: distance,
    components: ids,
  );

  /// One Markdown line (without the location).
  String get message {
    final label = '`${value.label.replaceAll('`', "'")}`';
    final n = nearest;
    if (n == null) return '$label is not a design-system value';
    final isColor = value.category == TokenCategories.color;
    final ref = '`${n.ref}`';
    final dist = isColor && distance != null
        ? ', ΔE ${distance!.toStringAsFixed(1)}'
        : '';
    switch (status) {
      case TokenFindingStatus.matchesToken:
        return '$label hardcodes $ref (${n.valueText}'
            '${distance != null && distance! > 0 ? dist : ''}); use the token';
      case TokenFindingStatus.noCloseToken:
        return '$label is not a design-system color; no close token '
            '(nearest $ref, ${n.valueText}$dist)';
    }
    final where = isColor ? 'a design-system color' : 'in ${_owners()}';
    return '$label is not $where; nearest token: $ref (${n.valueText}$dist)';
  }

  String _owners() {
    final shown = owners.take(3).join(', ');
    return owners.length > 3 ? '$shown…' : shown;
  }

  Map<String, Object?> toJson() => {
    'file': file,
    'line': line,
    'category': value.category,
    'value': formatTokenValue(value.category, value.value),
    'label': value.label,
    'status': status,
    if (nearest != null)
      'nearest': {
        'ref': nearest!.ref,
        'value': nearest!.valueText,
        if (distance != null) 'distance': distance,
      },
    'components': components,
    'message': message,
  };
}

/// Checks the Head values of [literals] against [table]. Literals in
/// [skipFiles] and in the table's own files are not checked; values of a
/// category with no token are ignored (nothing to compare with). Sorted by
/// file, line and label; one finding per file, line and label.
List<TokenFinding> checkTokens(
  Iterable<CodeLiteral> literals,
  TokenTable table, {
  TokenCheckOptions options = const TokenCheckOptions(),
  Set<String> skipFiles = const {},
}) {
  if (table.isEmpty) return const [];
  final out = <TokenFinding>[];
  final seen = <String>{};
  for (final l in literals) {
    final line = l.line;
    if (line == null) continue;
    if (table.files.contains(l.file) || skipFiles.contains(l.file)) continue;
    for (final v in hardcodedValues(l)) {
      final tokens = table.of(v.category);
      if (tokens.isEmpty) continue;
      if (!seen.add('${l.file}|$line|${v.label}')) continue;
      final finding = _match(l.file, line, v, tokens, table, options);
      if (finding != null) out.add(finding);
    }
  }
  out.sort((a, b) {
    final byFile = a.file.compareTo(b.file);
    if (byFile != 0) return byFile;
    final byLine = a.line.compareTo(b.line);
    return byLine != 0 ? byLine : a.value.label.compareTo(b.value.label);
  });
  return out;
}

TokenFinding? _match(
  String file,
  int line,
  HardcodedValue v,
  List<DsToken> tokens,
  TokenTable table,
  TokenCheckOptions options,
) {
  final isColor = v.category == TokenCategories.color;
  double dist(DsToken t) => isColor
      ? colorDistance(v.value.toInt(), t.value.toInt())
      : (v.value - t.value).abs().toDouble();
  final ranked = [...tokens]
    ..sort((a, b) {
      final byDist = dist(a).compareTo(dist(b));
      if (byDist != 0) return byDist;
      final byValue = a.value.compareTo(b.value);
      return byValue != 0 ? byValue : a.ref.compareTo(b.ref);
    });
  final nearest = ranked.first;
  final d = dist(nearest);
  final String status;
  if (isColor ? d <= options.sameColorDistance : d == 0) {
    if (!options.reportExact) return null;
    status = TokenFindingStatus.matchesToken;
  } else if (isColor && d > options.colorDistance) {
    status = TokenFindingStatus.noCloseToken;
  } else {
    status = TokenFindingStatus.offScale;
  }
  return TokenFinding(
    file: file,
    line: line,
    value: v,
    status: status,
    owners: table.ownersOf(v.category),
    nearest: nearest,
    distance: d,
  );
}

/// Distance between two ARGB colors: CIE76 ΔE of the RGB parts (sRGB, D65)
/// plus the alpha difference scaled to 0..100. About 1 is barely visible,
/// 10 is a clearly different shade.
double colorDistance(int a, int b) {
  final la = _lab(a);
  final lb = _lab(b);
  final de = math.sqrt(
    math.pow(la[0] - lb[0], 2) +
        math.pow(la[1] - lb[1], 2) +
        math.pow(la[2] - lb[2], 2),
  );
  final alpha = (((a >> 24) & 0xFF) - ((b >> 24) & 0xFF)).abs() / 255 * 100;
  return de + alpha;
}

List<double> _lab(int argb) {
  double lin(int c) {
    final v = c / 255;
    return v <= 0.04045
        ? v / 12.92
        : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  }

  final r = lin((argb >> 16) & 0xFF);
  final g = lin((argb >> 8) & 0xFF);
  final b = lin(argb & 0xFF);
  final x = (r * 0.4124564 + g * 0.3575761 + b * 0.1804375) / 0.95047;
  final y = r * 0.2126729 + g * 0.7151522 + b * 0.0721750;
  final z = (r * 0.0193339 + g * 0.1191920 + b * 0.9503041) / 1.08883;
  double f(double t) => t > 216 / 24389
      ? math.pow(t, 1 / 3).toDouble()
      : (24389 / 27 * t + 16) / 116;
  final fx = f(x);
  final fy = f(y);
  final fz = f(z);
  return [116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz)];
}
