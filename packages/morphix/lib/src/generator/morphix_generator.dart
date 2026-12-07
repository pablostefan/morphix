import 'dart:convert';
import 'dart:io';

/// Thrown when `@MorphixPreview` annotations are invalid or out of sync.
class MorphixGeneratorException implements Exception {
  MorphixGeneratorException(this.message);

  final String message;

  @override
  String toString() => 'MorphixGeneratorException: $message';
}

enum MorphixTargetKind {
  functionWithContext,
  functionWithKnobs,
  functionNoArgs,
  widgetClass,
}

class ParsedMorphixAnnotation {
  const ParsedMorphixAnnotation({
    this.id,
    this.title,
    this.description = '',
    this.category = 'General',
    this.story = 'Default',
    this.sourcePaths = const <String>[],
    this.tags = const <String>[],
    this.defaultDark = false,
    this.figmaUrl,
  });

  final String? id;
  final String? title;
  final String description;
  final String category;
  final String story;
  final List<String> sourcePaths;
  final List<String> tags;
  final bool defaultDark;
  final String? figmaUrl;
}

class DiscoveredPreviewEntry {
  const DiscoveredPreviewEntry({
    required this.relativeFilePath,
    required this.annotation,
    required this.targetKind,
    required this.targetName,
  });

  /// Relative to `lib/`, using `/` separators (e.g. `src/components/ds_button_preview.dart`).
  final String relativeFilePath;
  final ParsedMorphixAnnotation annotation;
  final MorphixTargetKind targetKind;
  final String targetName;
}

class GeneratedStory {
  const GeneratedStory({
    required this.id,
    required this.name,
    required this.defaultDark,
    required this.relativeFilePath,
    required this.targetKind,
    required this.targetName,
  });

  final String id;
  final String name;
  final bool defaultDark;
  final String relativeFilePath;
  final MorphixTargetKind targetKind;
  final String targetName;
}

class GeneratedComponent {
  const GeneratedComponent({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.tags,
    required this.sourcePaths,
    required this.previewFiles,
    required this.stories,
    this.figmaUrl,
  });

  final String id;
  final String title;
  final String description;
  final String category;
  final List<String> tags;
  final List<String> sourcePaths;
  final List<String> previewFiles;
  final List<GeneratedStory> stories;
  final String? figmaUrl;
}

class MorphixGenerationResult {
  const MorphixGenerationResult({
    required this.components,
    required this.catalogDartContent,
    required this.manifestJsonContent,
    required this.catalogOutOfSync,
    required this.manifestOutOfSync,
  });

  final List<GeneratedComponent> components;
  final String catalogDartContent;
  final String manifestJsonContent;
  final bool catalogOutOfSync;
  final bool manifestOutOfSync;

  bool get isInSync => !catalogOutOfSync && !manifestOutOfSync;
}

String slugifyIdentifier(String input, {String fallback = 'default'}) {
  final lower = input.trim().toLowerCase();
  final replaced = lower.replaceAll(RegExp(r'[^a-z0-9]+'), '_');
  final trimmed = replaced.replaceAll(RegExp(r'^_+|_+$'), '');
  return trimmed.isEmpty ? fallback : trimmed;
}

String _deriveComponentIdFromTarget(String targetName) {
  var name = targetName.trim();
  final buildMatch = RegExp(r'^build([A-Z].*)$').firstMatch(name);
  if (buildMatch != null) {
    name = buildMatch.group(1)!;
  }
  final suffixMatch = RegExp(
    r'^(.+?)(?:Preview|Builder)$',
  ).firstMatch(name);
  if (suffixMatch != null) {
    name = suffixMatch.group(1)!;
  }
  final snake = name.replaceAllMapped(
    RegExp(r'([a-z0-9])([A-Z])'),
    (m) => '${m.group(1)}_${m.group(2)}',
  );
  return slugifyIdentifier(snake, fallback: 'component');
}

String _titleFromId(String id) {
  final parts = id.split('_').where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) {
    return 'Component';
  }
  return parts
      .map((part) => '${part[0].toUpperCase()}${part.substring(1)}')
      .join(' ');
}

/// Scans [packageDir] for `@MorphixPreview` annotations and generates (or checks)
/// `lib/morphix_catalog.g.dart` and `web/morphix_manifest.json`.
MorphixGenerationResult runMorphixGenerator({
  required Directory packageDir,
  bool checkOnly = false,
}) {
  final libDir = Directory('${packageDir.path}/lib');
  if (!libDir.existsSync()) {
    throw MorphixGeneratorException(
      'Diretorio lib/ nao encontrado em ${packageDir.path}.',
    );
  }

  final dartFiles = <File>[];
  for (final entity in libDir.listSync(recursive: true, followLinks: false)) {
    if (entity is! File) {
      continue;
    }
    final normalized = entity.path.replaceAll('\\', '/');
    if (!normalized.endsWith('.dart')) {
      continue;
    }
    if (normalized.endsWith('.g.dart') || normalized.endsWith('.freezed.dart')) {
      continue;
    }
    dartFiles.add(entity);
  }
  dartFiles.sort(
    (a, b) => a.path.replaceAll('\\', '/').compareTo(
          b.path.replaceAll('\\', '/'),
        ),
  );

  final libPrefix = '${libDir.path.replaceAll('\\', '/')}/';
  final discovered = <DiscoveredPreviewEntry>[];
  for (final file in dartFiles) {
    final normalizedPath = file.path.replaceAll('\\', '/');
    final relPath = normalizedPath.startsWith(libPrefix)
        ? normalizedPath.substring(libPrefix.length)
        : normalizedPath;
    final content = file.readAsStringSync();
    discovered.addAll(
      parseMorphixPreviewsInSource(
        source: content,
        relativeFilePath: relPath,
      ),
    );
  }

  final components = _groupEntries(discovered);
  final catalogDart = _renderCatalogDart(components);
  final manifestJson = _renderManifestJson(components);

  final catalogFile = File('${packageDir.path}/lib/morphix_catalog.g.dart');
  final webDir = Directory('${packageDir.path}/web');
  final manifestFile = File('${webDir.path}/morphix_manifest.json');

  final currentCatalog = catalogFile.existsSync()
      ? catalogFile.readAsStringSync().replaceAll('\r\n', '\n')
      : null;
  final currentManifest = manifestFile.existsSync()
      ? manifestFile.readAsStringSync().replaceAll('\r\n', '\n')
      : null;

  final catalogOutOfSync = currentCatalog != catalogDart;
  final manifestOutOfSync = currentManifest != manifestJson;

  if (!checkOnly) {
    catalogFile.writeAsStringSync(catalogDart);
    if (!webDir.existsSync()) {
      webDir.createSync(recursive: true);
    }
    manifestFile.writeAsStringSync(manifestJson);
  }

  return MorphixGenerationResult(
    components: components,
    catalogDartContent: catalogDart,
    manifestJsonContent: manifestJson,
    catalogOutOfSync: catalogOutOfSync,
    manifestOutOfSync: manifestOutOfSync,
  );
}

List<GeneratedComponent> _groupEntries(List<DiscoveredPreviewEntry> entries) {
  final grouped = <String, _ComponentAccumulator>{};
  final seenPairs = <String>{};

  for (final entry in entries) {
    final ann = entry.annotation;
    final rawId = (ann.id != null && ann.id!.trim().isNotEmpty)
        ? slugifyIdentifier(ann.id!)
        : _deriveComponentIdFromTarget(entry.targetName);
    final storyId = slugifyIdentifier(ann.story, fallback: 'default');
    final pairKey = '$rawId::$storyId';
    if (!seenPairs.add(pairKey)) {
      throw MorphixGeneratorException(
        'Story duplicada encontrada: componente "$rawId", story "$storyId" '
        '(em lib/${entry.relativeFilePath}, alvo ${entry.targetName}).',
      );
    }

    final acc = grouped.putIfAbsent(rawId, () => _ComponentAccumulator(rawId));
    if (acc.title == null && ann.title != null && ann.title!.trim().isNotEmpty) {
      acc.title = ann.title!.trim();
    }
    if (acc.description.isEmpty && ann.description.trim().isNotEmpty) {
      acc.description = ann.description.trim();
    }
    if (acc.category == 'General' && ann.category.trim().isNotEmpty) {
      acc.category = ann.category.trim();
    }
    if (acc.figmaUrl == null &&
        ann.figmaUrl != null &&
        ann.figmaUrl!.trim().isNotEmpty) {
      acc.figmaUrl = ann.figmaUrl!.trim();
    }
    for (final tag in ann.tags) {
      final clean = tag.trim();
      if (clean.isNotEmpty) {
        acc.tags.add(clean);
      }
    }
    for (final path in ann.sourcePaths) {
      final clean = path.trim().replaceAll('\\', '/');
      if (clean.isNotEmpty) {
        acc.sourcePaths.add(clean);
      }
    }
    acc.previewFiles.add('lib/${entry.relativeFilePath}');
    acc.stories.add(
      GeneratedStory(
        id: storyId,
        name: ann.story.trim().isEmpty ? 'Default' : ann.story.trim(),
        defaultDark: ann.defaultDark,
        relativeFilePath: entry.relativeFilePath,
        targetKind: entry.targetKind,
        targetName: entry.targetName,
      ),
    );
  }

  final ids = grouped.keys.toList()..sort();
  return [
    for (final id in ids) grouped[id]!.build(),
  ];
}

class _ComponentAccumulator {
  _ComponentAccumulator(this.id);

  final String id;
  String? title;
  String description = '';
  String category = 'General';
  String? figmaUrl;
  final Set<String> tags = <String>{};
  final Set<String> sourcePaths = <String>{};
  final Set<String> previewFiles = <String>{};
  final List<GeneratedStory> stories = <GeneratedStory>[];

  GeneratedComponent build() {
    final sortedTags = tags.toList()..sort();
    final sortedSources = sourcePaths.toList()..sort();
    final sortedPreviews = previewFiles.toList()..sort();
    return GeneratedComponent(
      id: id,
      title: title ?? _titleFromId(id),
      description: description,
      category: category,
      tags: sortedTags,
      sourcePaths: sortedSources,
      previewFiles: sortedPreviews,
      stories: List<GeneratedStory>.unmodifiable(stories),
      figmaUrl: figmaUrl,
    );
  }
}

String _escapeDartSingleQuoted(String value) {
  return value
      .replaceAll('\\', r'\\')
      .replaceAll("'", r"\'")
      .replaceAll('\$', r'\$')
      .replaceAll('\n', r'\n')
      .replaceAll('\r', r'\r')
      .replaceAll('\t', r'\t');
}

String _renderCatalogDart(List<GeneratedComponent> components) {
  final importAliases = <String, String>{};
  for (final component in components) {
    for (final story in component.stories) {
      importAliases.putIfAbsent(
        story.relativeFilePath,
        () => '_m${importAliases.length}',
      );
    }
  }
  final sortedPaths = importAliases.keys.toList()..sort();
  final normalizedAliases = <String, String>{
    for (var i = 0; i < sortedPaths.length; i++) sortedPaths[i]: '_m$i',
  };

  final buffer = StringBuffer()
    ..writeln('// GENERATED CODE - DO NOT MODIFY BY HAND')
    ..writeln('// Generated by `dart run morphix generate`.')
    ..writeln('// ignore_for_file: type=lint, prefer_const_constructors')
    ..writeln()
    ..writeln("import 'package:morphix/morphix.dart';");

  if (sortedPaths.isNotEmpty) {
    buffer.writeln();
    for (final path in sortedPaths) {
      final alias = normalizedAliases[path]!;
      buffer.writeln("import '${_escapeDartSingleQuoted(path)}' as $alias;");
    }
  }

  buffer
    ..writeln()
    ..writeln("const String morphixManifestSchemaVersion = '1';")
    ..writeln()
    ..writeln(
      'final List<MorphixComponent> morphixGeneratedComponents = <MorphixComponent>[',
    );

  for (final component in components) {
    buffer
      ..writeln('  MorphixComponent(')
      ..writeln("    id: '${_escapeDartSingleQuoted(component.id)}',")
      ..writeln("    title: '${_escapeDartSingleQuoted(component.title)}',")
      ..writeln(
        "    description: '${_escapeDartSingleQuoted(component.description)}',",
      )
      ..writeln("    category: '${_escapeDartSingleQuoted(component.category)}',")
      ..writeln(
        '    tags: <String>[${component.tags.map((t) => "'${_escapeDartSingleQuoted(t)}'").join(', ')}],',
      )
      ..writeln(
        '    sourcePaths: <String>[${component.sourcePaths.map((p) => "'${_escapeDartSingleQuoted(p)}'").join(', ')}],',
      );
    if (component.figmaUrl != null && component.figmaUrl!.isNotEmpty) {
      buffer.writeln(
        "    figmaUrl: '${_escapeDartSingleQuoted(component.figmaUrl!)}',",
      );
    }
    buffer.writeln('    stories: <MorphixStory>[');

    for (final story in component.stories) {
      final alias = normalizedAliases[story.relativeFilePath]!;
      buffer
        ..writeln('      MorphixStory(')
        ..writeln("        id: '${_escapeDartSingleQuoted(story.id)}',")
        ..writeln("        name: '${_escapeDartSingleQuoted(story.name)}',")
        ..writeln('        defaultDark: ${story.defaultDark},');

      switch (story.targetKind) {
        case MorphixTargetKind.functionWithKnobs:
          buffer.writeln(
            '        knobsBuilder: (context, knobs) => $alias.${story.targetName}(context, knobs),',
          );
        case MorphixTargetKind.functionWithContext:
          buffer.writeln(
            '        builder: (context) => $alias.${story.targetName}(context),',
          );
        case MorphixTargetKind.functionNoArgs:
        case MorphixTargetKind.widgetClass:
          buffer.writeln(
            '        builder: (_) => $alias.${story.targetName}(),',
          );
      }
      buffer.writeln('      ),');
    }

    buffer
      ..writeln('    ],')
      ..writeln('  ),');
  }

  buffer.writeln('];');
  return buffer.toString();
}

String _renderManifestJson(List<GeneratedComponent> components) {
  final payload = <String, dynamic>{
    'schemaVersion': 1,
    'components': [
      for (final component in components)
        <String, dynamic>{
          'id': component.id,
          'title': component.title,
          'description': component.description,
          'category': component.category,
          'tags': component.tags,
          'sourcePaths': component.sourcePaths,
          'previewFiles': component.previewFiles,
          if (component.figmaUrl != null && component.figmaUrl!.isNotEmpty)
            'figmaUrl': component.figmaUrl,
          'stories': [
            for (final story in component.stories)
              <String, dynamic>{
                'id': story.id,
                'name': story.name,
                'defaultDark': story.defaultDark,
              },
          ],
        },
    ],
  };

  return '${const JsonEncoder.withIndent('  ').convert(payload)}\n';
}

/// Parses all top-level `@MorphixPreview` declarations inside [source].
List<DiscoveredPreviewEntry> parseMorphixPreviewsInSource({
  required String source,
  required String relativeFilePath,
}) {
  final cursor = _DartSourceScanner(source);
  final entries = <DiscoveredPreviewEntry>[];
  var braceDepth = 0;

  while (!cursor.isAtEnd) {
    cursor.skipWhitespaceAndComments();
    if (cursor.isAtEnd) {
      break;
    }

    if (cursor.isAtStringStart()) {
      cursor.readStringLiteral();
      continue;
    }

    final ch = cursor.peek();
    if (ch == '{') {
      braceDepth++;
      cursor.advance();
      continue;
    }
    if (ch == '}') {
      if (braceDepth > 0) {
        braceDepth--;
      }
      cursor.advance();
      continue;
    }

    if (braceDepth == 0 && cursor.startsWithAnnotation('MorphixPreview')) {
      final batch = <ParsedMorphixAnnotation>[];
      while (!cursor.isAtEnd) {
        cursor.skipWhitespaceAndComments();
        if (cursor.startsWithAnnotation('MorphixPreview')) {
          batch.add(_parseMorphixPreviewAnnotation(cursor));
          continue;
        }
        if (cursor.peek() == '@') {
          _skipOtherAnnotation(cursor);
          continue;
        }
        break;
      }

      final target = _parseTargetDeclaration(
        cursor: cursor,
        relativeFilePath: relativeFilePath,
      );
      for (final ann in batch) {
        entries.add(
          DiscoveredPreviewEntry(
            relativeFilePath: relativeFilePath,
            annotation: ann,
            targetKind: target.kind,
            targetName: target.name,
          ),
        );
      }
      continue;
    }

    cursor.advance();
  }

  return entries;
}

ParsedMorphixAnnotation _parseMorphixPreviewAnnotation(
  _DartSourceScanner cursor,
) {
  cursor.expect('@MorphixPreview');
  cursor.skipWhitespaceAndComments();

  if (cursor.peek() != '(') {
    return const ParsedMorphixAnnotation();
  }

  final rawArgs = cursor.readBalancedGroup('(', ')');
  final namedArgs = _splitTopLevelArguments(rawArgs);

  String? id;
  String? title;
  var description = '';
  var category = 'General';
  var story = 'Default';
  var sourcePaths = const <String>[];
  var tags = const <String>[];
  var defaultDark = false;
  String? figmaUrl;

  for (final arg in namedArgs) {
    final colonIndex = _findTopLevelColon(arg);
    if (colonIndex <= 0) {
      continue;
    }
    final key = arg.substring(0, colonIndex).trim();
    final valueExpr = arg.substring(colonIndex + 1).trim();

    switch (key) {
      case 'id':
        id = _parseSingleStringExpression(valueExpr);
      case 'title':
        title = _parseSingleStringExpression(valueExpr);
      case 'description':
        description = _parseSingleStringExpression(valueExpr) ?? '';
      case 'category':
        category = _parseSingleStringExpression(valueExpr) ?? 'General';
      case 'story':
        story = _parseSingleStringExpression(valueExpr) ?? 'Default';
      case 'sourcePaths':
        sourcePaths = _parseStringListExpression(valueExpr);
      case 'tags':
        tags = _parseStringListExpression(valueExpr);
      case 'defaultDark':
        defaultDark = valueExpr == 'true';
      case 'figmaUrl':
        figmaUrl = _parseSingleStringExpression(valueExpr);
    }
  }

  return ParsedMorphixAnnotation(
    id: id,
    title: title,
    description: description,
    category: category,
    story: story,
    sourcePaths: sourcePaths,
    tags: tags,
    defaultDark: defaultDark,
    figmaUrl: figmaUrl,
  );
}

void _skipOtherAnnotation(_DartSourceScanner cursor) {
  cursor.advance(); // '@'
  cursor.skipWhitespaceAndComments();
  cursor.readQualifiedIdentifier();
  cursor.skipWhitespaceAndComments();
  if (cursor.peek() == '(') {
    cursor.readBalancedGroup('(', ')');
  }
}

class _ParsedTarget {
  const _ParsedTarget({required this.kind, required this.name});

  final MorphixTargetKind kind;
  final String name;
}

_ParsedTarget _parseTargetDeclaration({
  required _DartSourceScanner cursor,
  required String relativeFilePath,
}) {
  cursor.skipWhitespaceAndComments();

  final preParenTokens = <String>[];
  const classModifiers = <String>{
    'abstract',
    'base',
    'interface',
    'final',
    'sealed',
    'mixin',
  };

  while (!cursor.isAtEnd) {
    cursor.skipWhitespaceAndComments();
    if (cursor.isAtEnd) {
      break;
    }

    final ch = cursor.peek();
    if (ch == '(') {
      if (preParenTokens.isEmpty) {
        throw MorphixGeneratorException(
          'Alvo invalido apos @MorphixPreview em lib/$relativeFilePath.',
        );
      }
      final fnName = preParenTokens.last;
      if (fnName.startsWith('_')) {
        throw MorphixGeneratorException(
          'A funcao "$fnName" em lib/$relativeFilePath e privada e nao pode ser '
          'importada por morphix_catalog.g.dart. Remova o "_" inicial.',
        );
      }
      final paramsRaw = cursor.readBalancedGroup('(', ')');
      final positionalCount = _countPositionalParameters(paramsRaw);
      final MorphixTargetKind kind;
      if (positionalCount >= 2) {
        kind = MorphixTargetKind.functionWithKnobs;
      } else if (positionalCount == 1) {
        kind = MorphixTargetKind.functionWithContext;
      } else {
        kind = MorphixTargetKind.functionNoArgs;
      }
      return _ParsedTarget(
        kind: kind,
        name: fnName,
      );
    }

    if (ch == '<') {
      cursor.readBalancedGroup('<', '>');
      continue;
    }

    if (ch == '{' || ch == ';') {
      throw MorphixGeneratorException(
        'Alvo nao suportado para @MorphixPreview em lib/$relativeFilePath. '
        'Use em uma funcao top-level ou classe Widget.',
      );
    }

    if (_isIdentStart(ch)) {
      final token = cursor.readIdentifier();
      if (token == 'class' &&
          preParenTokens.every(classModifiers.contains)) {
        cursor.skipWhitespaceAndComments();
        final className = cursor.readIdentifier();
        if (className.isEmpty) {
          throw MorphixGeneratorException(
            'Nome de classe nao encontrado apos @MorphixPreview em lib/$relativeFilePath.',
          );
        }
        if (className.startsWith('_')) {
          throw MorphixGeneratorException(
            'A classe "$className" em lib/$relativeFilePath e privada e nao pode ser '
            'importada por morphix_catalog.g.dart.',
          );
        }
        return _ParsedTarget(
          kind: MorphixTargetKind.widgetClass,
          name: className,
        );
      }
      preParenTokens.add(token);
      continue;
    }

    cursor.advance();
  }

  throw MorphixGeneratorException(
    'Nenhuma funcao ou classe encontrada apos @MorphixPreview em lib/$relativeFilePath.',
  );
}

int _countPositionalParameters(String rawParams) {
  final scanner = _DartSourceScanner(rawParams);
  var depthParen = 0;
  var depthBracket = 0;
  var depthBrace = 0;
  var depthAngle = 0;
  final current = StringBuffer();
  var count = 0;

  void flushSegment() {
    final trimmed = current.toString().trim();
    current.clear();
    if (trimmed.isEmpty) return;
    if (trimmed.startsWith('{') || trimmed.startsWith('[')) return;
    count++;
  }

  while (!scanner.isAtEnd) {
    if (scanner.startsLineComment()) {
      scanner.skipLineComment();
      continue;
    }
    if (scanner.startsBlockComment()) {
      scanner.skipBlockComment();
      continue;
    }
    if (scanner.isAtStringStart()) {
      final start = scanner.pos;
      scanner.readStringLiteral();
      current.write(rawParams.substring(start, scanner.pos));
      continue;
    }

    final ch = scanner.peek();
    if (ch == '(') {
      depthParen++;
    } else if (ch == ')') {
      if (depthParen > 0) depthParen--;
    } else if (ch == '[') {
      depthBracket++;
    } else if (ch == ']') {
      if (depthBracket > 0) depthBracket--;
    } else if (ch == '{') {
      depthBrace++;
    } else if (ch == '}') {
      if (depthBrace > 0) depthBrace--;
    } else if (ch == '<') {
      depthAngle++;
    } else if (ch == '>') {
      if (depthAngle > 0) depthAngle--;
    } else if (ch == ',' &&
        depthParen == 0 &&
        depthBracket == 0 &&
        depthBrace == 0 &&
        depthAngle == 0) {
      flushSegment();
      scanner.advance();
      continue;
    }
    current.write(ch);
    scanner.advance();
  }

  flushSegment();
  return count;
}

List<String> _splitTopLevelArguments(String raw) {
  final scanner = _DartSourceScanner(raw);
  final result = <String>[];
  final buffer = StringBuffer();
  var depthParen = 0;
  var depthBracket = 0;
  var depthBrace = 0;

  while (!scanner.isAtEnd) {
    if (scanner.startsLineComment()) {
      scanner.skipLineComment();
      continue;
    }
    if (scanner.startsBlockComment()) {
      scanner.skipBlockComment();
      continue;
    }
    if (scanner.isAtStringStart()) {
      final start = scanner.pos;
      scanner.readStringLiteral();
      buffer.write(raw.substring(start, scanner.pos));
      continue;
    }

    final ch = scanner.peek();
    if (ch == '(') {
      depthParen++;
    } else if (ch == ')') {
      if (depthParen > 0) depthParen--;
    } else if (ch == '[') {
      depthBracket++;
    } else if (ch == ']') {
      if (depthBracket > 0) depthBracket--;
    } else if (ch == '{') {
      depthBrace++;
    } else if (ch == '}') {
      if (depthBrace > 0) depthBrace--;
    } else if (ch == ',' &&
        depthParen == 0 &&
        depthBracket == 0 &&
        depthBrace == 0) {
      final chunk = buffer.toString().trim();
      if (chunk.isNotEmpty) {
        result.add(chunk);
      }
      buffer.clear();
      scanner.advance();
      continue;
    }

    buffer.write(ch);
    scanner.advance();
  }

  final tail = buffer.toString().trim();
  if (tail.isNotEmpty) {
    result.add(tail);
  }
  return result;
}

int _findTopLevelColon(String input) {
  final scanner = _DartSourceScanner(input);
  var depth = 0;
  while (!scanner.isAtEnd) {
    if (scanner.isAtStringStart()) {
      scanner.readStringLiteral();
      continue;
    }
    final ch = scanner.peek();
    if (ch == '(' || ch == '[' || ch == '{') {
      depth++;
    } else if (ch == ')' || ch == ']' || ch == '}') {
      if (depth > 0) depth--;
    } else if (ch == ':' && depth == 0) {
      return scanner.pos;
    }
    scanner.advance();
  }
  return -1;
}

String? _parseSingleStringExpression(String expr) {
  final trimmed = expr.trim();
  if (trimmed == 'null' || trimmed.isEmpty) {
    return null;
  }
  final scanner = _DartSourceScanner(trimmed);
  final out = StringBuffer();
  var foundAny = false;
  while (!scanner.isAtEnd) {
    scanner.skipWhitespaceAndComments();
    if (scanner.isAtEnd) {
      break;
    }
    if (!scanner.isAtStringStart()) {
      return null;
    }
    out.write(scanner.readStringLiteral());
    foundAny = true;
  }
  return foundAny ? out.toString() : null;
}

List<String> _parseStringListExpression(String expr) {
  var trimmed = expr.trim();
  if (trimmed.startsWith('const')) {
    trimmed = trimmed.substring(5).trim();
  }
  if (trimmed.startsWith('<')) {
    final scanner = _DartSourceScanner(trimmed);
    scanner.readBalancedGroup('<', '>');
    trimmed = trimmed.substring(scanner.pos).trim();
  }
  if (!trimmed.startsWith('[') || !trimmed.endsWith(']')) {
    return const <String>[];
  }
  final inner = trimmed.substring(1, trimmed.length - 1);
  final items = _splitTopLevelArguments(inner);
  final result = <String>[];
  for (final item in items) {
    final parsed = _parseSingleStringExpression(item);
    if (parsed != null && parsed.isNotEmpty) {
      result.add(parsed);
    }
  }
  return result;
}

bool _isIdentStart(String ch) {
  if (ch.isEmpty) return false;
  final code = ch.codeUnitAt(0);
  return (code >= 65 && code <= 90) ||
      (code >= 97 && code <= 122) ||
      code == 95 ||
      code == 36;
}

bool _isIdentPart(String ch) {
  if (ch.isEmpty) return false;
  final code = ch.codeUnitAt(0);
  return _isIdentStart(ch) || (code >= 48 && code <= 57);
}

class _DartSourceScanner {
  _DartSourceScanner(this.source);

  final String source;
  int pos = 0;

  bool get isAtEnd => pos >= source.length;

  String peek([int offset = 0]) {
    final idx = pos + offset;
    if (idx >= source.length) return '';
    return source[idx];
  }

  void advance([int count = 1]) {
    pos = (pos + count).clamp(0, source.length);
  }

  bool startsWith(String text) => source.startsWith(text, pos);

  void expect(String text) {
    if (!startsWith(text)) {
      throw MorphixGeneratorException('Esperado "$text" na posicao $pos.');
    }
    pos += text.length;
  }

  bool startsLineComment() => startsWith('//');

  bool startsBlockComment() => startsWith('/*');

  void skipLineComment() {
    pos += 2;
    while (!isAtEnd && source[pos] != '\n') {
      pos++;
    }
  }

  void skipBlockComment() {
    pos += 2;
    var depth = 1;
    while (!isAtEnd && depth > 0) {
      if (startsWith('/*')) {
        depth++;
        pos += 2;
      } else if (startsWith('*/')) {
        depth--;
        pos += 2;
      } else {
        pos++;
      }
    }
  }

  void skipWhitespaceAndComments() {
    while (!isAtEnd) {
      final ch = source[pos];
      if (ch == ' ' || ch == '\t' || ch == '\r' || ch == '\n') {
        pos++;
      } else if (startsLineComment()) {
        skipLineComment();
      } else if (startsBlockComment()) {
        skipBlockComment();
      } else {
        break;
      }
    }
  }

  bool startsWithAnnotation(String name) {
    if (!startsWith('@$name')) {
      return false;
    }
    final nextIdx = pos + 1 + name.length;
    if (nextIdx >= source.length) {
      return true;
    }
    return !_isIdentPart(source[nextIdx]);
  }

  bool isAtStringStart() {
    final ch = peek();
    if (ch == "'" || ch == '"') {
      return true;
    }
    if (ch == 'r' && (peek(1) == "'" || peek(1) == '"')) {
      return true;
    }
    return false;
  }

  String readStringLiteral() {
    var isRaw = false;
    if (peek() == 'r') {
      isRaw = true;
      pos++;
    }
    final quote = peek();
    final isTriple = startsWith('$quote$quote$quote');
    final delimiter = isTriple ? '$quote$quote$quote' : quote;
    pos += delimiter.length;

    final out = StringBuffer();
    while (!isAtEnd) {
      if (startsWith(delimiter)) {
        pos += delimiter.length;
        break;
      }
      final ch = source[pos];
      if (!isRaw && ch == r'\' && pos + 1 < source.length) {
        final next = source[pos + 1];
        pos += 2;
        switch (next) {
          case 'n':
            out.write('\n');
          case 'r':
            out.write('\r');
          case 't':
            out.write('\t');
          case r'\':
            out.write(r'\');
          case "'":
            out.write("'");
          case '"':
            out.write('"');
          case r'$':
            out.write(r'$');
          default:
            out.write(next);
        }
        continue;
      }
      out.write(ch);
      pos++;
    }
    return out.toString();
  }

  String readBalancedGroup(String open, String close) {
    expect(open);
    final start = pos;
    var depth = 1;
    while (!isAtEnd && depth > 0) {
      if (startsLineComment()) {
        skipLineComment();
        continue;
      }
      if (startsBlockComment()) {
        skipBlockComment();
        continue;
      }
      if (isAtStringStart()) {
        readStringLiteral();
        continue;
      }
      final ch = source[pos];
      if (ch == open) {
        depth++;
      } else if (ch == close) {
        depth--;
        if (depth == 0) {
          final inner = source.substring(start, pos);
          pos++;
          return inner;
        }
      }
      pos++;
    }
    return source.substring(start, pos);
  }

  String readIdentifier() {
    final start = pos;
    if (!isAtEnd && _isIdentStart(source[pos])) {
      pos++;
      while (!isAtEnd && _isIdentPart(source[pos])) {
        pos++;
      }
    }
    return source.substring(start, pos);
  }

  void readQualifiedIdentifier() {
    readIdentifier();
    while (peek() == '.') {
      pos++;
      readIdentifier();
    }
  }
}
