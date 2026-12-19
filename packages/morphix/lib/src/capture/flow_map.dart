import 'dart:convert';
import 'dart:io';

class FlowAction {
  const FlowAction({required this.label, required this.to});
  final String label;
  final String to;
  Map<String, dynamic> toJson() => {'label': label, 'to': to};
}

class FlowStep {
  const FlowStep(
      {required this.title,
      required this.screen,
      required this.actions,
      required this.end});
  final String title;
  final String screen;
  final Map<String, FlowAction> actions;
  final bool end;
  Map<String, dynamic> toJson() => {
        'title': title,
        'screen': screen,
        if (actions.isNotEmpty)
          'actions': actions.map((key, value) => MapEntry(key, value.toJson())),
        if (end) 'end': true,
      };
}

class FlowMap {
  const FlowMap(
      {required this.id,
      required this.title,
      required this.order,
      required this.steps});
  final String id;
  final String title;
  final List<String> order;
  final Map<String, FlowStep> steps;
  Map<String, dynamic> toJson() => {
        'schemaVersion': 1,
        'id': id,
        'title': title,
        'order': order,
        'steps': steps.map((key, value) => MapEntry(key, value.toJson()))
      };
}

Map<String, FlowMap> loadFlowMaps(Directory root) {
  final flows = Directory('${root.path}/flows');
  if (FileSystemEntity.typeSync(flows.path, followLinks: false) ==
      FileSystemEntityType.notFound) {
    return {};
  }
  if (FileSystemEntity.typeSync(flows.path, followLinks: false) !=
      FileSystemEntityType.directory) {
    throw const FormatException('flows must be a directory, not a link');
  }
  final result = <String, FlowMap>{};
  for (final entity in flows.listSync(recursive: true, followLinks: false)) {
    final type = FileSystemEntity.typeSync(entity.path, followLinks: false);
    if (type == FileSystemEntityType.link) {
      throw FormatException('Links are not allowed: ${entity.path}');
    }
    if (type != FileSystemEntityType.file ||
        !entity.path.endsWith('.flow.yaml')) {
      continue;
    }
    final FlowMap flow;
    try {
      flow = parseFlowMap(File(entity.path).readAsStringSync());
    } on FormatException catch (error) {
      throw FormatException(
          '${entity.uri.pathSegments.last}: ${error.message}');
    }
    if (result.containsKey(flow.id)) {
      throw FormatException('Duplicate flow ID: ${flow.id}');
    }
    result[flow.id] = flow;
  }
  return result;
}

FlowMap parseFlowMap(String source) {
  final root = _Yaml(source).parse();
  _keys(root, {'schemaVersion', 'id', 'title', 'order', 'steps'});
  if (root['schemaVersion'] is! int || root['schemaVersion'] != 1) {
    throw const FormatException('Unsupported schemaVersion');
  }
  final id = _id(root['id']);
  final title = _string(root['title']);
  final rawOrder = root['order'];
  if (rawOrder is! List || rawOrder.isEmpty) {
    throw const FormatException('order must be a nonempty list');
  }
  final order = rawOrder.map(_id).toList();
  final rawSteps = _map(root['steps']);
  if (order.toSet().length != order.length ||
      order.length != rawSteps.length ||
      !order.every(rawSteps.containsKey)) {
    throw const FormatException('order must contain each step once');
  }
  final steps = <String, FlowStep>{};
  for (final entry in rawSteps.entries) {
    _id(entry.key);
    final raw = _map(entry.value);
    _keys(raw, {'title', 'screen', 'actions', 'end'});
    final screen = _string(raw['screen']);
    if (!RegExp(r'^[A-Za-z0-9_-]+/[A-Za-z0-9_-]+/[A-Za-z0-9_-]+$')
        .hasMatch(screen)) {
      throw FormatException('Invalid screen for step ${entry.key}');
    }
    final end = raw['end'];
    if (end != null && end is! bool) {
      throw const FormatException('end must be boolean');
    }
    final actions = <String, FlowAction>{};
    if (raw.containsKey('actions')) {
      for (final action in _map(raw['actions']).entries) {
        _id(action.key);
        final value = _map(action.value);
        _keys(value, {'label', 'to'});
        actions[action.key] =
            FlowAction(label: _string(value['label']), to: _id(value['to']));
      }
    }
    if (end == true ? raw.containsKey('actions') : actions.isEmpty) {
      throw FormatException('Step ${entry.key} must have actions or end');
    }
    steps[entry.key] = FlowStep(
        title: _string(raw['title']),
        screen: screen,
        actions: actions,
        end: end == true);
  }
  for (final step in steps.values) {
    for (final action in step.actions.values) {
      if (!steps.containsKey(action.to)) {
        throw FormatException('Unknown destination: ${action.to}');
      }
    }
  }
  Set<String> visit(String start, Iterable<String> Function(String) next) {
    final seen = <String>{};
    final pending = [start];
    while (pending.isNotEmpty) {
      final item = pending.removeLast();
      if (seen.add(item)) pending.addAll(next(item));
    }
    return seen;
  }

  final reachable =
      visit(order.first, (id) => steps[id]!.actions.values.map((a) => a.to));
  if (reachable.length != steps.length) {
    throw const FormatException('Unreachable step');
  }
  final canEnd = <String>{
    for (final e in steps.entries)
      if (e.value.end) e.key
  };
  var previous = -1;
  while (previous != canEnd.length) {
    previous = canEnd.length;
    for (final e in steps.entries) {
      if (e.value.actions.values.any((a) => canEnd.contains(a.to))) {
        canEnd.add(e.key);
      }
    }
  }
  if (canEnd.length != steps.length) {
    throw const FormatException('Every step must reach an end');
  }
  return FlowMap(
      id: id,
      title: title,
      order: List.unmodifiable(order),
      steps: Map.unmodifiable(steps));
}

Map<String, Object?> _map(Object? value) {
  if (value is! Map<String, Object?>) {
    throw const FormatException('Expected map');
  }
  return value;
}

void _keys(Map<String, Object?> map, Set<String> allowed) {
  for (final key in map.keys) {
    if (!allowed.contains(key)) throw FormatException('Unknown key: $key');
  }
}

String _string(Object? value) {
  if (value is! String || value.trim().isEmpty) {
    throw const FormatException('Expected nonempty string');
  }
  return value;
}

String _id(Object? value) {
  final id = _string(value);
  if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(id)) {
    throw FormatException('Invalid ID: $id');
  }
  return id;
}

class _Line {
  _Line(this.indent, this.text);
  final int indent;
  final String text;
}

class _Yaml {
  _Yaml(String source) {
    for (final raw in const LineSplitter().convert(source)) {
      if (raw.contains('\t')) {
        throw const FormatException('Tabs are not supported');
      }
      final comment = _delimiter(raw, '#');
      final text = (comment < 0 ? raw : raw.substring(0, comment)).trimRight();
      if (text.trim().isEmpty) continue;
      lines.add(_Line(text.length - text.trimLeft().length, text.trimLeft()));
    }
  }
  final lines = <_Line>[];
  int pos = 0;
  Map<String, Object?> parse() {
    if (lines.isEmpty || lines.first.indent != 0) {
      throw const FormatException('Invalid document');
    }
    final result = _block(0);
    if (pos != lines.length) throw const FormatException('Invalid indentation');
    return _map(result);
  }

  Object _block(int indent) {
    final isList = lines[pos].text.startsWith('- ');
    final list = <Object?>[];
    final map = <String, Object?>{};
    while (pos < lines.length && lines[pos].indent == indent) {
      final text = lines[pos++].text;
      if (isList) {
        if (!text.startsWith('- ')) {
          throw const FormatException('Mixed list and map');
        }
        final value = _Inline(text.substring(2)).parse();
        if (value is! String) {
          throw const FormatException('Only scalar lists are supported');
        }
        list.add(value);
      } else {
        final split = _delimiter(text, ':');
        if (split < 0) throw FormatException('Invalid mapping on entry $pos');
        final key = _parseKey(text.substring(0, split));
        if (map.containsKey(key)) throw FormatException('Duplicate key: $key');
        final rest = text.substring(split + 1).trim();
        if (rest.isEmpty) {
          if (pos >= lines.length || lines[pos].indent <= indent) {
            throw FormatException('Missing value: $key');
          }
          map[key] = _block(lines[pos].indent);
        } else {
          map[key] = _Inline(rest).parse();
        }
      }
      if (pos < lines.length && lines[pos].indent > indent) {
        throw const FormatException('Unexpected indentation');
      }
    }
    return isList ? list : map;
  }
}

int _delimiter(String text, String token) {
  var quote = '';
  var escape = false;
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (quote == '"' && c == r'\' && !escape) {
      escape = true;
      continue;
    }
    if (!escape && (c == '"' || c == "'")) {
      if (quote.isEmpty) {
        quote = c;
      } else if (quote == c) {
        quote = '';
      }
    }
    if (c == token &&
        quote.isEmpty &&
        (token == '#'
            ? i == 0 || text[i - 1] == ' '
            : i + 1 == text.length || text[i + 1] == ' ')) {
      return i;
    }
    escape = false;
  }
  return -1;
}

String _parseKey(String text) {
  final value = _Inline(text.trim()).parse();
  if (value is! String || value.isEmpty) {
    throw const FormatException('Invalid key');
  }
  return value;
}

class _Inline {
  _Inline(this.source);
  final String source;
  int pos = 0;
  Object parse() {
    final value = _value();
    _space();
    if (pos != source.length) {
      throw const FormatException('Unexpected inline content');
    }
    return value;
  }

  void _space() {
    while (pos < source.length && source[pos] == ' ') {
      pos++;
    }
  }

  Object _value() {
    _space();
    if (pos >= source.length) throw const FormatException('Missing value');
    if (source[pos] == '[') {
      pos++;
      final list = <Object?>[];
      _space();
      if (pos < source.length && source[pos] == ']') {
        pos++;
        return list;
      }
      while (true) {
        final value = _value();
        if (value is! String) {
          throw const FormatException('Only scalar lists are supported');
        }
        list.add(value);
        _space();
        if (pos >= source.length) throw const FormatException('Unclosed list');
        if (source[pos++] == ']') return list;
        if (source[pos - 1] != ',') throw const FormatException('Invalid list');
      }
    }
    if (source[pos] == '{') {
      pos++;
      final map = <String, Object?>{};
      _space();
      if (pos < source.length && source[pos] == '}') {
        pos++;
        return map;
      }
      while (true) {
        final key = _scalar(stopAtColon: true);
        if (key is! String || key.isEmpty) {
          throw const FormatException('Invalid key');
        }
        _space();
        if (pos >= source.length || source[pos++] != ':') {
          throw const FormatException('Invalid inline map');
        }
        if (map.containsKey(key)) throw FormatException('Duplicate key: $key');
        map[key] = _value();
        _space();
        if (pos >= source.length) throw const FormatException('Unclosed map');
        if (source[pos++] == '}') return map;
        if (source[pos - 1] != ',') throw const FormatException('Invalid map');
      }
    }
    return _scalar();
  }

  Object _scalar({bool stopAtColon = false}) {
    _space();
    if (pos >= source.length) throw const FormatException('Missing scalar');
    final quote = source[pos];
    if (quote == '"' || quote == "'") {
      final start = pos++;
      while (pos < source.length) {
        if (source[pos] == quote) {
          if (quote == "'" &&
              pos + 1 < source.length &&
              source[pos + 1] == "'") {
            pos += 2;
            continue;
          }
          pos++;
          final raw = source.substring(start, pos);
          try {
            return quote == '"'
                ? jsonDecode(raw) as String
                : raw.substring(1, raw.length - 1).replaceAll("''", "'");
          } catch (_) {
            throw const FormatException('Invalid quoted string');
          }
        }
        if (quote == '"' && source[pos] == r'\') pos++;
        pos++;
      }
      throw const FormatException('Unclosed quote');
    }
    final start = pos;
    while (pos < source.length &&
        !',]}'.contains(source[pos]) &&
        !(stopAtColon && source[pos] == ':')) {
      pos++;
    }
    final value = source.substring(start, pos).trim();
    if (value.isEmpty ||
        RegExp(r'''[\[\]{}'"#]''').hasMatch(value) ||
        value.startsWith('&') ||
        value.startsWith('*') ||
        value.startsWith('!') ||
        value.contains(': ')) {
      throw const FormatException('Invalid scalar');
    }
    if (value == 'true') return true;
    if (value == 'false') return false;
    if (num.tryParse(value) case final num number) return number;
    if (value == 'null' || value == '~') {
      throw const FormatException('Null is not supported');
    }
    return value;
  }
}
