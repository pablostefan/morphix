// Copied from packages/morphix/lib/src/ci/ci_yaml.dart (keep in sync).
// morphix_mcp cannot depend on packages/morphix: it needs the Flutter SDK.

/// A small YAML subset reader for `morphix.yaml`.
///
/// Supports nested maps by indentation, lists of scalars (`- item`),
/// inline lists (`[a, b]`), quoted strings and `#` comments. That covers
/// every key Morphix reads, without adding a YAML dependency to the SDK.
library;

Map<String, Object?> parseYamlSubset(
  String content, {
  bool rejectDuplicateKeys = false,
}) {
  final root = <String, Object?>{};
  // Stack of (indent, container) for maps; lists are attached to a key.
  final stack = <_Frame>[_Frame(-1, root)];
  String? pendingListKey;
  Map<String, Object?>? pendingListOwner;
  var pendingListIndent = -1;

  for (final rawLine in content.split('\n')) {
    final line = _stripComment(rawLine).replaceAll('\r', '');
    if (line.trim().isEmpty) continue;
    final indent = line.length - line.trimLeft().length;
    final text = line.trim();

    if (text.startsWith('- ') || text == '-') {
      if (pendingListKey != null && pendingListOwner != null) {
        final list = pendingListOwner[pendingListKey] is List<Object?>
            ? pendingListOwner[pendingListKey]! as List<Object?>
            : <Object?>[];
        list.add(_scalar(text.length > 1 ? text.substring(2) : ''));
        pendingListOwner[pendingListKey] = list;
      }
      continue;
    }

    final colon = _keyColon(text);
    if (colon < 0) continue;

    while (stack.length > 1 && stack.last.indent >= indent) {
      stack.removeLast();
    }
    if (pendingListKey != null && indent <= pendingListIndent) {
      pendingListKey = null;
      pendingListOwner = null;
    }

    final owner = stack.last.map;
    final key = _unquote(text.substring(0, colon).trim());
    if (rejectDuplicateKeys && owner.containsKey(key)) {
      throw FormatException('Duplicate key: $key');
    }
    final rawValue = text.substring(colon + 1).trim();

    if (rawValue.isEmpty) {
      // Either a nested map or a block list follows.
      final child = <String, Object?>{};
      owner[key] = child;
      stack.add(_Frame(indent, child));
      pendingListKey = key;
      pendingListOwner = owner;
      pendingListIndent = indent;
      continue;
    }

    owner[key] = _scalar(rawValue);
  }

  return _normalizeEmptyMaps(root);
}

Map<String, Object?> _normalizeEmptyMaps(Map<String, Object?> map) {
  // A key followed by a block list was first stored as an empty map and
  // then overwritten with the list, so nothing to fix there. Recurse into
  // children so nested maps keep their shape.
  for (final entry in map.entries.toList()) {
    final value = entry.value;
    if (value is Map<String, Object?>) {
      map[entry.key] = _normalizeEmptyMaps(value);
    }
  }
  return map;
}

Object? _scalar(String raw) {
  final value = raw.trim();
  if (value.startsWith('[') && value.endsWith(']')) {
    final inner = value.substring(1, value.length - 1).trim();
    if (inner.isEmpty) return <Object?>[];
    return inner.split(',').map((e) => _scalar(e)).toList();
  }
  if (value.startsWith('{') && value.endsWith('}')) {
    final inner = value.substring(1, value.length - 1).trim();
    final map = <String, Object?>{};
    if (inner.isEmpty) return map;
    for (final part in inner.split(',')) {
      final idx = part.indexOf(':');
      if (idx < 0) continue;
      map[_unquote(part.substring(0, idx).trim())] = _scalar(
        part.substring(idx + 1),
      );
    }
    return map;
  }
  return _unquote(value);
}

String _unquote(String raw) {
  final t = raw.trim();
  if (t.length >= 2 &&
      ((t.startsWith('"') && t.endsWith('"')) ||
          (t.startsWith("'") && t.endsWith("'")))) {
    return t.substring(1, t.length - 1);
  }
  return t;
}

int _keyColon(String text) {
  var inSingle = false;
  var inDouble = false;
  for (var i = 0; i < text.length; i++) {
    final ch = text[i];
    if (ch == "'" && !inDouble) inSingle = !inSingle;
    if (ch == '"' && !inSingle) inDouble = !inDouble;
    if (ch == ':' && !inSingle && !inDouble) {
      if (i + 1 == text.length || text[i + 1] == ' ') return i;
    }
  }
  return -1;
}

String _stripComment(String line) {
  var inSingle = false;
  var inDouble = false;
  for (var i = 0; i < line.length; i++) {
    final ch = line[i];
    if (ch == "'" && !inDouble) {
      inSingle = !inSingle;
    } else if (ch == '"' && !inSingle) {
      inDouble = !inDouble;
    } else if (ch == '#' && !inSingle && !inDouble) {
      if (i == 0 || line[i - 1] == ' ' || line[i - 1] == '\t') {
        return line.substring(0, i);
      }
    }
  }
  return line;
}

class _Frame {
  _Frame(this.indent, this.map);
  final int indent;
  final Map<String, Object?> map;
}
