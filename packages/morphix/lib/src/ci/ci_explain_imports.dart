/// Conservative lexical scan of a Dart library's directive prefix only.
/// Never examines strings or comments in declaration bodies; unsupported
/// directives stop the scan instead of guessing. No analyzer dependency.
({List<String> uris, bool partial}) directImportUris(String source) {
  final uris = <String>[];
  var i = source.startsWith('\uFEFF') ? 1 : 0;
  final space = RegExp(r'\s+');
  final word = RegExp(r'[A-Za-z_$][A-Za-z0-9_$]*');
  final library = RegExp(r'(?:[A-Za-z_$][A-Za-z0-9_$.]*\s*)?;');
  final suffix = RegExp(
    r'(?:(?:deferred\s+)?as\s+[A-Za-z_$][A-Za-z0-9_$]*\s*)?'
    r'(?:(?:show|hide)\s+[A-Za-z_$][A-Za-z0-9_$]*'
    r'(?:\s*,\s*[A-Za-z_$][A-Za-z0-9_$]*)*\s*)*;',
  );
  bool trivia() {
    while (i < source.length) {
      final blank = space.matchAsPrefix(source, i);
      if (blank != null) {
        i = blank.end;
      } else if (source.startsWith('//', i)) {
        final end = source.indexOf('\n', i);
        i = end == -1 ? source.length : end + 1;
      } else if (source.startsWith('/*', i)) {
        i += 2;
        var depth = 1;
        while (i < source.length && depth > 0) {
          if (source.startsWith('/*', i)) {
            depth++;
            i += 2;
          } else if (source.startsWith('*/', i)) {
            depth--;
            i += 2;
          } else {
            i++;
          }
        }
        if (depth != 0) return false;
      } else {
        break;
      }
    }
    return true;
  }

  while (i < source.length) {
    if (!trivia()) return (uris: uris, partial: true);
    if (i == source.length) break;
    // Metadata on a directive is unsupported; don't search past it.
    if (source[i] == '@') return (uris: uris, partial: true);
    final directive = word.matchAsPrefix(source, i);
    if (directive == null) break;
    final kind = directive.group(0)!;
    if (!const {'library', 'import', 'export', 'part'}.contains(kind)) break;
    i = directive.end;
    if (!trivia()) return (uris: uris, partial: true);
    if (kind == 'library') {
      final end = library.matchAsPrefix(source, i);
      if (end == null) return (uris: uris, partial: true);
      i = end.end;
      continue;
    }
    if (i >= source.length || !const {"'", '"'}.contains(source[i])) {
      return (uris: uris, partial: true);
    }
    final quote = source[i++];
    final start = i;
    while (i < source.length && source[i] != quote) {
      if (const {'\\', r'$', '\r', '\n'}.contains(source[i])) {
        return (uris: uris, partial: true);
      }
      i++;
    }
    if (i == source.length) return (uris: uris, partial: true);
    final uri = source.substring(start, i++);
    if (!trivia()) return (uris: uris, partial: true);
    final end = suffix.matchAsPrefix(source, i);
    if (end == null) return (uris: uris, partial: true);
    i = end.end;
    if (kind == 'import') {
      if (uris.length == 24) return (uris: uris, partial: true);
      uris.add(uri);
    }
  }
  return (uris: uris, partial: false);
}
