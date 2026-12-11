part of 'morphix_generator.dart';

/// Resolves only public entry points whose unconditional export chain can be
/// demonstrated by the text scanner. Unknown or ambiguous exports are not
/// evidence of a public API. [readLibrary] reads paths relative to package lib/.
String? resolveAgentPublicImport({
  required String packageName,
  required String libraryPath,
  required String className,
  required String? Function(String libraryPath) readLibrary,
}) {
  final symbol = RegExp(
    '(^|[^A-Za-z0-9_\\\$])${RegExp.escape(className)}'
    '(?=\$|[^A-Za-z0-9_\\\$])',
  );

  // Resolve to the declaration, prove absence, or return unknown. A competing
  // unresolved branch prevents even an otherwise direct export from proving
  // the symbol visible.
  int visit(String path, Set<String> ancestors) {
    if (!ancestors.add(path)) return -1;
    try {
      final source = readLibrary(path);
      if (source == null) return -1;
      final directives = _agentDirectives(source);
      if (directives == null || directives.isPart) return -1;
      if (path == libraryPath) return 1;
      // Do not infer namespace membership from other declarations or parts.
      if (directives.hasParts ||
          _agentMentionsTopLevelSymbol(directives.body, symbol)) {
        return -1;
      }
      var result = 0;
      for (final export in directives.exports) {
        if (!export.includes(className)) continue;
        if (export.conditional) return -1;
        final uri = Uri.tryParse(export.uri);
        if (uri == null ||
            !RegExp(r'^[A-Za-z0-9_./:-]+$').hasMatch(export.uri) ||
            uri.hasAuthority ||
            uri.hasQuery ||
            uri.hasFragment) {
          return -1;
        }
        final resolved = Uri.parse(
          'package:$packageName/$path',
        ).resolveUri(uri);
        final prefix = '$packageName/';
        if (resolved.scheme != 'package' || !resolved.path.startsWith(prefix)) {
          return -1;
        }
        final next = resolved.path.substring(prefix.length);
        if (next
            .split('/')
            .any(
              (segment) => segment.isEmpty || segment == '..' || segment == '.',
            )) {
          return -1;
        }
        final hit = visit(next, ancestors);
        if (hit < 0) return -1;
        if (hit == 1) result = 1;
      }
      return result;
    } finally {
      ancestors.remove(path);
    }
  }

  final conventional = '$packageName.dart';
  if (visit(conventional, {}) == 1) {
    return 'package:$packageName/$conventional';
  }
  if (!libraryPath.startsWith('src/') && visit(libraryPath, {}) == 1) {
    return 'package:$packageName/$libraryPath';
  }
  return null;
}

/// Top-level mentions outside comments and bodies are deliberately treated as
/// ambiguous. Ordinary references inside an unrelated widget body are not
/// declarations in that library's exported namespace.
bool _agentMentionsTopLevelSymbol(String body, RegExp symbol) {
  final scanner = _DartSourceScanner(body);
  while (!scanner.isAtEnd) {
    scanner.skipWhitespaceAndComments();
    if (scanner.isAtEnd) break;
    if (scanner.isAtStringStart()) {
      scanner.readStringLiteral();
    } else if (scanner.peek() == '@') {
      _skipOtherAnnotation(scanner);
    } else if (scanner.peek() == '{') {
      scanner.readBalancedGroup('{', '}');
    } else if (scanner.peek() == '[') {
      scanner.readBalancedGroup('[', ']');
    } else if (scanner.peek() == '(') {
      scanner.readBalancedGroup('(', ')');
    } else if (_isIdentStart(scanner.peek())) {
      if (symbol.hasMatch(scanner.readIdentifier())) return true;
    } else {
      scanner.advance();
    }
  }
  return false;
}

class _AgentExport {
  const _AgentExport(this.uri, this.show, this.hide, this.conditional);

  final String uri;
  final Set<String>? show;
  final Set<String> hide;
  final bool conditional;

  bool includes(String symbol) =>
      (show == null || show!.contains(symbol)) && !hide.contains(symbol);
}

class _AgentDirectives {
  const _AgentDirectives({
    required this.exports,
    required this.isPart,
    required this.hasParts,
    required this.body,
  });

  final List<_AgentExport> exports;
  final bool isPart;
  final bool hasParts;
  final String body;
}

/// Reads directive prologue only: apparent exports in comments, strings or
/// class declarations cannot be used to prove an import. Unsupported directive
/// syntax is unavailable instead of partially parsed.
_AgentDirectives? _agentDirectives(String source) {
  final scanner = _DartSourceScanner(source);
  final exports = <_AgentExport>[];
  var isPart = false;
  var hasParts = false;
  while (!scanner.isAtEnd) {
    scanner.skipWhitespaceAndComments();
    if (scanner.isAtEnd) break;
    if (scanner.peek() == '@') {
      _skipOtherAnnotation(scanner);
      continue;
    }
    final start = scanner.pos;
    final directive = scanner.readIdentifier();
    if (!const {'library', 'import', 'export', 'part'}.contains(directive)) {
      scanner.pos = start;
      break;
    }
    scanner.skipWhitespaceAndComments();
    final contentStart = scanner.pos;
    while (!scanner.isAtEnd && scanner.peek() != ';') {
      if (scanner.isAtStringStart()) {
        scanner.readStringLiteral();
      } else if (scanner.startsLineComment()) {
        scanner.skipLineComment();
      } else if (scanner.startsBlockComment()) {
        scanner.skipBlockComment();
      } else {
        scanner.advance();
      }
    }
    if (scanner.isAtEnd) return null;
    final content = source.substring(contentStart, scanner.pos);
    scanner.advance();
    if (directive == 'part') {
      if (RegExp(r'^of\b').hasMatch(content)) {
        isPart = true;
      } else {
        hasParts = true;
      }
    } else if (directive == 'export') {
      final parsed = _agentExport(content);
      if (parsed == null) return null;
      exports.add(parsed);
    }
  }
  return _AgentDirectives(
    exports: exports,
    isPart: isPart,
    hasParts: hasParts,
    body: source.substring(scanner.pos),
  );
}

_AgentExport? _agentExport(String text) {
  final scanner = _DartSourceScanner(text)..skipWhitespaceAndComments();
  if (!scanner.isAtStringStart()) return null;
  final start = scanner.pos;
  scanner.readStringLiteral();
  final raw = text.substring(start, scanner.pos);
  // Reject raw/escaped/interpolated/triple-quoted paths; simple literal only.
  if (!RegExp(r"""^['"][A-Za-z0-9_./:-]+['"]$""").hasMatch(raw) ||
      raw[0] != raw[raw.length - 1]) {
    return null;
  }
  final uri = raw.substring(1, raw.length - 1);
  Set<String>? show;
  final hide = <String>{};
  while (!scanner.isAtEnd) {
    scanner.skipWhitespaceAndComments();
    if (scanner.isAtEnd) break;
    final modifier = scanner.readIdentifier();
    if (modifier == 'if') {
      // Conditional export is never used as proof even if its default target
      // is the wanted library.
      return _AgentExport(uri, null, const {}, true);
    }
    if (modifier != 'show' && modifier != 'hide') return null;
    final names = <String>{};
    while (true) {
      scanner.skipWhitespaceAndComments();
      final name = scanner.readIdentifier();
      if (name.isEmpty) return null;
      names.add(name);
      scanner.skipWhitespaceAndComments();
      if (scanner.peek() != ',') break;
      scanner.advance();
    }
    if (modifier == 'show') {
      show = show == null ? names : show.intersection(names);
    } else {
      hide.addAll(names);
    }
  }
  return _AgentExport(uri, show, hide, false);
}

/// JSON-safe primitive literal defaults only; expressions are never executed.
Map<String, Object?> agentLiteralDefault(MorphixConstructorParam param) {
  final raw = param.defaultValue?.trim();
  if (raw == null) return const {};
  final scalar = _scalarArg(param, raw);
  if (identical(scalar, _omitArg) || (scalar is double && !scalar.isFinite)) {
    return const {};
  }
  if (param.kind == MorphixParamKind.enumeration) {
    if (raw == 'null') return {'defaultValue': null};
    if (RegExp(r'^[A-Za-z_]\w*\.[A-Za-z_]\w*$').hasMatch(raw) &&
        raw.startsWith('${param.enumName}.')) {
      return {'defaultReference': raw};
    }
    return const {};
  }
  // String values may be private example data; source expressions are never copied.
  if (scalar is String) return const {};
  return {'defaultValue': scalar};
}
