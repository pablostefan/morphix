import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import '../ci/ci_tokens.dart';

part 'agent_source_evidence.dart';

/// Thrown when `@Morphix` / `@Story` annotations are invalid or out of sync.
class MorphixGeneratorException implements Exception {
  MorphixGeneratorException(this.message);

  final String message;

  @override
  String toString() => 'MorphixGeneratorException: $message';
}

/// How a hand-written `@Story` function is called by the generated catalog.
enum MorphixStoryCallKind { noArgs, withContext, withKnobs }

/// Values of `kind` in the manifest.
const String morphixKindComponent = 'component';
const String morphixKindPage = 'page';

/// Device sizes the `viewport` of a page can name.
const Map<String, (double, double)> morphixViewportPresets = {
  'phone': (390, 844),
  'tablet': (820, 1180),
  'desktop': (1280, 800),
};

/// Resolves a `viewport` value (`phone`, `tablet`, `desktop` or `390x844`).
/// Null when it is neither.
(double, double)? parseMorphixViewport(String? value) {
  if (value == null) return null;
  final v = value.trim().toLowerCase();
  final preset = morphixViewportPresets[v];
  if (preset != null) return preset;
  final m = RegExp(r'^(\d+(?:\.\d+)?)\s*x\s*(\d+(?:\.\d+)?)$').firstMatch(v);
  if (m == null) return null;
  final w = double.parse(m.group(1)!);
  final h = double.parse(m.group(2)!);
  return w > 0 && h > 0 ? (w, h) : null;
}

/// Values read from a `@Morphix(...)` annotation.
class ParsedMorphixAnnotation {
  const ParsedMorphixAnnotation({
    this.id,
    this.title,
    this.description,
    this.category,
    this.tags = const <String>[],
    this.figmaUrl,
    this.figmaName,
    this.args = const <String, String>{},
    this.auto = true,
    this.playground = true,
    this.maxBoolStories = 3,
    this.skipStories = const <String>[],
    this.defaultDark = false,
    this.kind = morphixKindComponent,
    this.viewport,
    this.harness,
    this.provides = const <String>[],
    this.inject = const <String, String>{},
  });

  /// Class names the page gets generated fakes for.
  final List<String> provides;

  /// Provided type to wrapper function name.
  final Map<String, String> inject;

  final String? id;
  final String? title;
  final String? description;
  final String? category;
  final List<String> tags;
  final String? figmaUrl;
  final String? figmaName;

  /// `component` (default) or `page`. `@MorphixPage` implies `page`.
  final String kind;

  /// Preset (`phone`, `tablet`, `desktop`) or `WxH` the stories are rendered
  /// at. Pages default to `phone`.
  final String? viewport;

  /// Name of the `@MorphixHarness` that wraps the stories.
  final String? harness;

  /// Parameter name to the Dart expression written in `args`.
  final Map<String, String> args;
  final bool auto;
  final bool playground;
  final int maxBoolStories;
  final List<String> skipStories;
  final bool defaultDark;
}

/// How Morphix fills a constructor parameter.
enum MorphixParamKind {
  string,
  boolean,
  integer,
  decimal,
  enumeration,
  callback0,
  callback1,
  key,
  other,
}

/// A parameter of the unnamed constructor of a `@Morphix` widget.
class MorphixConstructorParam {
  const MorphixConstructorParam({
    required this.name,
    required this.type,
    required this.isNamed,
    required this.isRequired,
    required this.isNullable,
    required this.kind,
    this.defaultValue,
    this.enumName,
    this.typeDeclared = true,
  });

  final String name;

  /// The declared type without the trailing `?`.
  final String type;

  /// Whether the type was read from a declaration, rather than synthesized.
  final bool typeDeclared;
  final bool isNamed;
  final bool isRequired;
  final bool isNullable;
  final MorphixParamKind kind;

  /// The default value expression as written in the constructor, if any.
  final String? defaultValue;

  /// For [MorphixParamKind.enumeration], the enum type name.
  final String? enumName;
}

/// A widget class annotated with `@Morphix`.
class DiscoveredMorphixClass {
  const DiscoveredMorphixClass({
    required this.className,
    required this.annotation,
    required this.file,
    required this.docComment,
    required this.params,
    this.hasExplicitUnnamedConstructor = false,
    this.canConstruct = false,
  });

  final String className;
  final ParsedMorphixAnnotation annotation;
  final MorphixSourceFile file;
  final String docComment;
  final List<MorphixConstructorParam> params;
  final bool hasExplicitUnnamedConstructor;
  final bool canConstruct;
}

/// A top-level function annotated with `@Story(Type)`.
class DiscoveredStoryFunction {
  const DiscoveredStoryFunction({
    required this.componentClass,
    required this.functionName,
    required this.callKind,
    required this.file,
    this.name,
    this.defaultDark = false,
  });

  final String componentClass;
  final String functionName;
  final MorphixStoryCallKind callKind;
  final MorphixSourceFile file;
  final String? name;
  final bool defaultDark;
}

/// A Dart file scanned by the generator.
class MorphixSourceFile {
  const MorphixSourceFile({required this.importUri, required this.repoPath});

  /// `package:` URI used by `lib/morphix_catalog.g.dart` to import the file.
  final String importUri;

  /// Path relative to the repository root, with `/` separators.
  final String repoPath;
}

/// One story of a generated component.
class GeneratedStory {
  const GeneratedStory({
    required this.id,
    required this.name,
    required this.defaultDark,
    this.builderExpression,
    this.knobsBuilderExpression,
    this.code,
    this.codeBindings = const [],
    this.args = const {},
    this.scenario,
    this.kind = 'example',
  });

  final String id;
  final String name;
  final bool defaultDark;

  /// `ok`, `empty`, `error` or `loading` for the stories generated from the
  /// `provides` of a page; null for the others.
  final String? scenario;

  /// Story source classification for the schema v1 manifest.
  final String kind;

  /// Literal scalar arguments of the story, for the manifest (Figma variant,
  /// AI props).
  final Map<String, Object?> args;

  /// Public constructor example for the initial story state, when safe.
  final String? code;
  final List<Map<String, Object>> codeBindings;

  /// Body of `builder: (context) => ...`.
  final String? builderExpression;

  /// Body of `knobsBuilder: (context, knobs) => ...`.
  final String? knobsBuilderExpression;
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
    this.declaration,
    this.previewTarget,
    this.figmaUrl,
    this.kind = morphixKindComponent,
    this.viewport,
    this.harnessCall,
    this.provides = const <String>[],
    this.inject = const <String, String>{},
  });

  /// Types the stories get generated fakes of (`provides`).
  final List<String> provides;

  /// Provided type to wrapper function name.
  final Map<String, String> inject;

  final String id;
  final String title;
  final String description;
  final String category;
  final List<String> tags;
  final List<String> sourcePaths;
  final List<String> previewFiles;
  final List<GeneratedStory> stories;
  final DiscoveredMorphixClass? declaration;
  final DiscoveredPreviewTarget? previewTarget;
  final String? figmaUrl;
  final String kind;

  /// Width and height of the device the stories are rendered at (pages).
  final (double, double)? viewport;

  /// `alias.function` of the `@MorphixHarness` that wraps each story.
  final String? harnessCall;
}

/// A top-level function annotated with `@MorphixHarness`.
class DiscoveredHarnessFunction {
  const DiscoveredHarnessFunction({
    required this.functionName,
    required this.file,
    this.name,
  });

  final String functionName;
  final MorphixSourceFile file;

  /// Harness name, or null for the one that wraps every page.
  final String? name;
}

/// A top-level function annotated with `@MorphixTheme`.
class DiscoveredThemeFunction {
  const DiscoveredThemeFunction({
    required this.functionName,
    required this.file,
    this.name,
    this.dark = false,
  });

  final String functionName;
  final MorphixSourceFile file;

  /// Brand name, or null for the default theme.
  final String? name;
  final bool dark;
}

/// A Dart package whose files the catalog imports.
class MorphixSourcePackage {
  const MorphixSourcePackage(this.name, this.root);

  final String name;

  /// Absolute path of the package folder.
  final String root;
}

class MorphixGenerationResult {
  const MorphixGenerationResult({
    required this.components,
    required this.catalogDartContent,
    required this.manifestJsonContent,
    this.themes = const <DiscoveredThemeFunction>[],
    this.packages = const <MorphixSourcePackage>[],
    this.harnesses = const <DiscoveredHarnessFunction>[],
    this.sourceDigests = const {},
    this.pageSuggestions = const <MorphixPageSuggestion>[],
  });

  /// `@MorphixHarness` functions found while scanning.
  final List<DiscoveredHarnessFunction> harnesses;

  /// `@MorphixTheme` functions found while scanning.
  final List<DiscoveredThemeFunction> themes;

  /// Packages the generated catalog imports.
  final List<MorphixSourcePackage> packages;

  final List<GeneratedComponent> components;
  final String catalogDartContent;
  final String manifestJsonContent;

  /// Absolute source paths and SHA-256 digests of the text actually scanned.
  /// Populated only for the opt-in agent catalog.
  final Map<String, String> sourceDigests;

  /// Non-blocking suggestions for annotated pages that may need a viewport.
  final List<MorphixPageSuggestion> pageSuggestions;
}

class MorphixPageSuggestion {
  const MorphixPageSuggestion({required this.className, required this.file});

  final String className;
  final String file;
}

String slugifyIdentifier(String input, {String fallback = 'default'}) {
  final lower = input.trim().toLowerCase();
  final replaced = lower.replaceAll(RegExp(r'[^a-z0-9]+'), '_');
  final trimmed = replaced.replaceAll(RegExp(r'^_+|_+$'), '');
  return trimmed.isEmpty ? fallback : trimmed;
}

/// `DsButton` -> `ds_button`.
String componentIdFromClassName(String className) {
  final snake = className.trim().replaceAllMapped(
        RegExp(r'([a-z0-9])([A-Z])'),
        (m) => '${m.group(1)}_${m.group(2)}',
      );
  return slugifyIdentifier(snake, fallback: 'component');
}

/// `ds_button` -> `Ds Button`, `isLoading` -> `Is Loading`.
String humanizeIdentifier(String input) {
  final snake = input.replaceAllMapped(
    RegExp(r'([a-z0-9])([A-Z])'),
    (m) => '${m.group(1)}_${m.group(2)}',
  );
  final parts =
      snake.split(RegExp(r'[_\s-]+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) {
    return 'Component';
  }
  return parts
      .map((p) => '${p[0].toUpperCase()}${p.substring(1).toLowerCase()}')
      .join(' ');
}

/// `isLoading` -> `Loading`, `showIcon` -> `Icon`, `dense` -> `Dense`.
String storyNameForBoolParam(String name) {
  final match = RegExp(
    r'^(?:is|has|show|enable|with)([A-Z].*)$',
  ).firstMatch(name);
  return humanizeIdentifier(match != null ? match.group(1)! : name);
}

const Set<String> _genericFolders = <String>{
  'lib',
  'src',
  'widgets',
  'widget',
  'components',
  'component',
  'ui',
};

String _categoryFromPath(String repoPath) {
  final segments = repoPath.split('/');
  if (segments.length < 2) {
    return 'General';
  }
  final folder = segments[segments.length - 2];
  if (_genericFolders.contains(folder.toLowerCase())) {
    return 'General';
  }
  return humanizeIdentifier(folder);
}

// ---------------------------------------------------------------------------
// Project layout
// ---------------------------------------------------------------------------

String _normalize(String path) {
  var p = path.replaceAll('\\', '/');
  while (p.length > 1 && p.endsWith('/')) {
    p = p.substring(0, p.length - 1);
  }
  return p;
}

String _absolute(String path) =>
    _normalize(File(path).absolute.path).replaceAll('/./', '/');

String _canonical(String path) {
  final parts = <String>[];
  for (final part in _absolute(path).split('/')) {
    if (part.isEmpty || part == '.') {
      continue;
    }
    if (part == '..') {
      if (parts.isNotEmpty) parts.removeLast();
      continue;
    }
    parts.add(part);
  }
  return '/${parts.join('/')}';
}

String _relativeTo(String path, String root) {
  final p = _canonical(path);
  final r = _canonical(root);
  if (p == r) return '';
  if (p.startsWith('$r/')) return p.substring(r.length + 1);
  return p;
}

/// Finds the repository root: the closest folder (from [start] upwards) that
/// holds `morphix.yaml`, else the closest one with `.git`, else [start].
String findMorphixRepoRoot(String start) {
  String? gitRoot;
  var dir = Directory(_canonical(start));
  while (true) {
    if (File('${dir.path}/morphix.yaml').existsSync()) {
      return _canonical(dir.path);
    }
    if (gitRoot == null && Directory('${dir.path}/.git').existsSync()) {
      gitRoot = _canonical(dir.path);
    }
    final parent = dir.parent;
    if (parent.path == dir.path) {
      break;
    }
    dir = parent;
  }
  return gitRoot ?? _canonical(start);
}

class _PackageInfo {
  const _PackageInfo(this.root, this.name);

  final String root;
  final String name;
}

_PackageInfo? _findPackage(
  String filePath,
  Map<String, _PackageInfo?> cache, {
  String? boundary,
}) {
  var dir = File(filePath).parent;
  final visited = <String>[];
  while (true) {
    final key = _canonical(dir.path);
    if (cache.containsKey(key)) {
      final hit = cache[key];
      for (final v in visited) {
        cache[v] = hit;
      }
      return hit;
    }
    visited.add(key);
    final pubspec = File('$key/pubspec.yaml');
    if (pubspec.existsSync()) {
      final match = RegExp(
        r'^name:\s*([A-Za-z0-9_]+)',
        multiLine: true,
      ).firstMatch(pubspec.readAsStringSync());
      final info = match == null ? null : _PackageInfo(key, match.group(1)!);
      for (final v in visited) {
        cache[v] = info;
      }
      return info;
    }
    final parent = dir.parent;
    if (parent.path == dir.path || key == boundary) {
      for (final v in visited) {
        cache[v] = null;
      }
      return null;
    }
    dir = parent;
  }
}

List<File> _listDartFiles(Directory dir) {
  if (!dir.existsSync()) {
    return const <File>[];
  }
  final files = <File>[];
  for (final entity in dir.listSync(recursive: true, followLinks: false)) {
    if (entity is! File) continue;
    final p = _normalize(entity.path);
    if (!p.endsWith('.dart')) continue;
    if (p.endsWith('.g.dart') || p.endsWith('.freezed.dart')) continue;
    if (p.contains('/.dart_tool/') || p.contains('/build/')) continue;
    files.add(entity);
  }
  return files;
}

/// Reads top-level part directives without treating comments or strings as code.
({bool isPart, String? ownerUri, List<String> parts}) _readPartDirectives(
  String source,
) {
  final scanner = _DartSourceScanner(source);
  final parts = <String>[];
  var isPart = false;
  String? ownerUri;
  var depth = 0;
  while (!scanner.isAtEnd) {
    scanner.skipWhitespaceAndComments();
    if (scanner.isAtEnd) break;
    if (scanner.isAtStringStart()) {
      scanner.readStringLiteral();
    } else if (scanner.peek() == '{') {
      depth++;
      scanner.advance();
    } else if (scanner.peek() == '}') {
      if (depth > 0) depth--;
      scanner.advance();
    } else if (_isIdentStart(scanner.peek())) {
      final word = scanner.readIdentifier();
      if (depth != 0 || word != 'part') continue;
      scanner.skipWhitespaceAndComments();
      if (scanner.isAtStringStart()) {
        parts.add(scanner.readStringLiteral());
      } else if (_isIdentStart(scanner.peek()) &&
          scanner.readIdentifier() == 'of') {
        isPart = true;
        scanner.skipWhitespaceAndComments();
        if (scanner.isAtStringStart()) ownerUri = scanner.readStringLiteral();
      }
    } else {
      scanner.advance();
    }
  }
  return (isPart: isPart, ownerUri: ownerUri, parts: parts);
}

// ---------------------------------------------------------------------------
// Entry point
// ---------------------------------------------------------------------------

/// Scans [widgetsDirs] (relative to [repoRoot]) for `@Morphix` classes,
/// `@Story` and `@MorphixTheme` functions and Flutter `@Preview`s, and
/// renders the catalog registry and manifest.
///
/// With [outputDir], writes `lib/morphix_catalog.g.dart` and
/// `web/morphix_manifest.json` there (the hidden catalog app, see
/// `morphix_hidden_catalog.dart`).
MorphixGenerationResult runMorphixGenerator({
  required String repoRoot,
  required List<String> widgetsDirs,
  Directory? outputDir,
  bool includeSourceDigests = false,
}) {
  final root = _canonical(repoRoot);
  final filesByPath = <String, File>{};
  for (final rel in widgetsDirs) {
    final dir = Directory(rel.startsWith('/') ? rel : '$root/$rel');
    for (final f in _listDartFiles(dir)) {
      filesByPath[_canonical(f.path)] = f;
    }
  }
  final sortedPaths = filesByPath.keys.toList()..sort();
  final tokenSources = <String, String>{};

  final packageCache = <String, _PackageInfo?>{};

  final classes = <DiscoveredMorphixClass>[];
  final stories = <DiscoveredStoryFunction>[];
  final themes = <DiscoveredThemeFunction>[];
  final harnesses = <DiscoveredHarnessFunction>[];
  final previewTargets = <DiscoveredPreviewTarget>[];
  final enums = <String, _EnumInfo>{};
  final parsedFiles = <_ParsedFile>[];
  final sourceDigests = <String, String>{};
  final pageSuggestions = <MorphixPageSuggestion>[];
  final partOwners = <String, String>{};
  final partFiles = <String>{};

  for (final path in sortedPaths) {
    final content = filesByPath[path]!.readAsStringSync();
    final repoPath = _relativeTo(path, root);
    // shortcut: token-named files only, expand discovery when metadata opts in.
    if (RegExp(r'(^|/)lib/').hasMatch(repoPath) &&
        RegExp(r'(^|/|_)(tokens?)(/|_|\.)', caseSensitive: false)
            .hasMatch(repoPath) &&
        !RegExp(r'(^|/)_[^/]*$').hasMatch(repoPath)) {
      tokenSources[repoPath] = content;
    }
    final directives = _readPartDirectives(content);
    if (directives.isPart) partFiles.add(path);
    for (final uri in directives.parts) {
      if (Uri.tryParse(uri)?.hasScheme == false) {
        partOwners[_canonical('${File(path).parent.path}/$uri')] = path;
      }
    }
    final ownerUri = directives.ownerUri;
    if (ownerUri != null && Uri.tryParse(ownerUri)?.hasScheme == false) {
      partOwners[path] = _canonical('${File(path).parent.path}/$ownerUri');
    }
    if (includeSourceDigests) {
      sourceDigests[path] = sha256.convert(utf8.encode(content)).toString();
    }
    final mentionsMorphix = content.contains('@Morphix') ||
        content.contains('@Story') ||
        content.contains('@MorphixTheme') ||
        content.contains('@MorphixHarness') ||
        content.contains('Preview(');
    final parsed = parseMorphixSource(content);
    for (final candidate in parsed.classes) {
      if (candidate.annotation.kind == morphixKindComponent &&
          candidate.annotation.viewport == null &&
          (candidate.extendsWidget && candidate.buildsScaffold ||
              _hasStatefulScaffold(content, candidate.className))) {
        pageSuggestions.add(
          MorphixPageSuggestion(
            className: candidate.className,
            file: _relativeTo(path, root),
          ),
        );
      }
    }
    for (final e in parsed.enums.entries) {
      enums.putIfAbsent(e.key, () => _EnumInfo(e.value, path));
    }
    if (!mentionsMorphix ||
        (parsed.classes.isEmpty &&
            parsed.stories.isEmpty &&
            parsed.previews.isEmpty &&
            parsed.harnesses.isEmpty &&
            parsed.themes.isEmpty)) {
      if (parsed.enums.isNotEmpty) {
        parsedFiles.add(_ParsedFile(path, parsed));
      }
      continue;
    }
    parsedFiles.add(_ParsedFile(path, parsed));
  }

  final usedPackages = <String, MorphixSourcePackage>{};

  MorphixSourceFile sourceFileFor(String path) {
    final repoPath = _relativeTo(path, root);
    final pkg = _findPackage(
      path,
      packageCache,
      boundary: includeSourceDigests ? root : null,
    );
    if (pkg == null || !path.startsWith('${pkg.root}/lib/')) {
      throw MorphixGeneratorException(
        'O arquivo $repoPath nao esta dentro da pasta lib/ de um pacote Dart, '
        'entao o catalogo nao consegue importa-lo.',
      );
    }
    final previous = usedPackages[pkg.name];
    if (includeSourceDigests && previous != null && previous.root != pkg.root) {
      throw MorphixGeneratorException('Ambiguous package name: ${pkg.name}.');
    }
    usedPackages[pkg.name] = MorphixSourcePackage(pkg.name, pkg.root);
    return MorphixSourceFile(
      importUri: 'package:${pkg.name}/${path.substring(pkg.root.length + 5)}',
      repoPath: repoPath,
    );
  }

  for (final pf in parsedFiles) {
    if (pf.parsed.classes.isEmpty &&
        pf.parsed.stories.isEmpty &&
        pf.parsed.previews.isEmpty &&
        pf.parsed.harnesses.isEmpty &&
        pf.parsed.themes.isEmpty) {
      continue;
    }
    final file = sourceFileFor(pf.path);
    for (final t in pf.parsed.previews) {
      previewTargets.add(DiscoveredPreviewTarget(raw: t, file: file));
    }
    for (final t in pf.parsed.themes) {
      themes.add(
        DiscoveredThemeFunction(
          functionName: t.functionName,
          file: file,
          name: t.name,
          dark: t.dark,
        ),
      );
    }
    for (final h in pf.parsed.harnesses) {
      harnesses.add(
        DiscoveredHarnessFunction(
          functionName: h.functionName,
          file: file,
          name: h.name,
        ),
      );
    }
    for (final c in pf.parsed.classes) {
      classes.add(
        DiscoveredMorphixClass(
          className: c.className,
          annotation: c.annotation,
          file: file,
          docComment: c.docComment,
          hasExplicitUnnamedConstructor: c.hasExplicitUnnamedConstructor,
          canConstruct: c.canConstruct,
          params: c.rawParams
              .map((p) => _classifyParam(p, c.fieldTypes, enums.keys.toSet()))
              .whereType<MorphixConstructorParam>()
              .toList(),
        ),
      );
    }
    for (final s in pf.parsed.stories) {
      stories.add(
        DiscoveredStoryFunction(
          componentClass: s.componentClass,
          functionName: s.functionName,
          callKind: s.callKind,
          file: file,
          name: s.name,
          defaultDark: s.defaultDark,
        ),
      );
    }
  }

  final enumFiles = <String, MorphixSourceFile>{};
  MorphixSourceFile enumFile(String enumName) => enumFiles.putIfAbsent(
        enumName,
        () {
          final path = enums[enumName]!.path;
          if (partFiles.contains(path) && !partOwners.containsKey(path)) {
            throw MorphixGeneratorException(
              'Nao foi possivel encontrar a biblioteca proprietaria do part '
              '${_relativeTo(path, root)}.',
            );
          }
          return sourceFileFor(partOwners[path] ?? path);
        },
      );

  final build = _buildComponents(
    classes: classes,
    stories: stories,
    previews: previewTargets,
    harnesses: harnesses,
    enums: enums,
    enumFile: enumFile,
  );
  final catalogDart = _renderCatalogDart(build);
  final tokens = parseTokenSources(tokenSources)
      .tokens
      .where(
        (token) => token.ref.split('.').every((part) => !part.startsWith('_')),
      )
      .toList();
  final manifestJson = _renderManifestJson(build.components, tokens);

  if (outputDir != null) {
    File('${outputDir.path}/lib/morphix_catalog.g.dart')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(catalogDart);
    File('${outputDir.path}/web/morphix_manifest.json')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(manifestJson);
  }

  return MorphixGenerationResult(
    components: build.components,
    catalogDartContent: catalogDart,
    manifestJsonContent: manifestJson,
    themes: themes,
    harnesses: harnesses,
    sourceDigests: sourceDigests,
    pageSuggestions: pageSuggestions,
    packages: usedPackages.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name)),
  );
}

class _ParsedFile {
  const _ParsedFile(this.path, this.parsed);

  final String path;
  final ParsedMorphixSource parsed;
}

class _EnumInfo {
  const _EnumInfo(this.values, this.path);

  final List<String> values;
  final String path;
}

// ---------------------------------------------------------------------------
// Parameter classification
// ---------------------------------------------------------------------------

const Set<String> _callback0Types = <String>{
  'VoidCallback',
  'GestureTapCallback',
  'GestureLongPressCallback',
  'AsyncCallback',
};

MorphixConstructorParam? _classifyParam(
  RawConstructorParam p,
  Map<String, String> fieldTypes,
  Set<String> enumNames,
) {
  String? type = p.declaredType;
  if ((type == null || type.isEmpty) && p.isThis) {
    type = fieldTypes[p.name];
  }
  final typeDeclared = type != null && type.trim().isNotEmpty;
  if (p.isSuper && p.name == 'key' && !typeDeclared) {
    type = 'Key?';
  }
  final rawType = (type ?? '').trim();
  final isNullable = rawType.endsWith('?');
  final base =
      isNullable ? rawType.substring(0, rawType.length - 1).trim() : rawType;

  MorphixParamKind kind;
  String? enumName;
  if (base == 'String') {
    kind = MorphixParamKind.string;
  } else if (base == 'bool') {
    kind = MorphixParamKind.boolean;
  } else if (base == 'int') {
    kind = MorphixParamKind.integer;
  } else if (base == 'double' || base == 'num') {
    kind = MorphixParamKind.decimal;
  } else if (enumNames.contains(base)) {
    kind = MorphixParamKind.enumeration;
    enumName = base;
  } else if (_callback0Types.contains(base) ||
      RegExp(r'^(?:void|Future<void>)\s+Function\(\s*\)$').hasMatch(base)) {
    kind = MorphixParamKind.callback0;
  } else if (RegExp(r'^(?:ValueChanged|ValueSetter)<.+>$').hasMatch(base) ||
      RegExp(r'^void\s+Function\(\s*[^,()]+\)$').hasMatch(base)) {
    kind = MorphixParamKind.callback1;
  } else if (base == 'Key') {
    kind = MorphixParamKind.key;
  } else {
    kind = MorphixParamKind.other;
  }

  return MorphixConstructorParam(
    name: p.name,
    type: base,
    isNamed: p.isNamed,
    isRequired: p.isRequired,
    isNullable: isNullable,
    kind: kind,
    defaultValue: p.defaultValue,
    enumName: enumName,
    typeDeclared: typeDeclared,
  );
}

// ---------------------------------------------------------------------------
// Component building
// ---------------------------------------------------------------------------

class _BuildOutput {
  const _BuildOutput(this.components, this.aliases);

  final List<GeneratedComponent> components;

  /// Import URI -> alias, for every file the catalog imports.
  final Map<String, String> aliases;
}

String _dartString(String value) => "'${_escapeDartSingleQuoted(value)}'";

_BuildOutput _buildComponents({
  required List<DiscoveredMorphixClass> classes,
  required List<DiscoveredStoryFunction> stories,
  List<DiscoveredPreviewTarget> previews = const [],
  List<DiscoveredHarnessFunction> harnesses = const [],
  required Map<String, _EnumInfo> enums,
  required MorphixSourceFile Function(String enumName) enumFile,
}) {
  final byClass = <String, DiscoveredMorphixClass>{};
  for (final c in classes) {
    final existing = byClass[c.className];
    if (existing != null) {
      throw MorphixGeneratorException(
        'A classe ${c.className} tem @Morphix em ${existing.file.repoPath} e '
        'em ${c.file.repoPath}. Use nomes de classe unicos.',
      );
    }
    byClass[c.className] = c;
  }

  for (final s in stories) {
    if (!byClass.containsKey(s.componentClass)) {
      throw MorphixGeneratorException(
        '@Story(${s.componentClass}) em ${s.file.repoPath} aponta para uma '
        'classe sem @Morphix. Adicione @Morphix() na classe '
        '${s.componentClass}.',
      );
    }
  }

  // Assign import aliases deterministically.
  final uris = <String>{};
  for (final c in classes) {
    uris.add(c.file.importUri);
    for (final p in c.params) {
      if (p.kind == MorphixParamKind.enumeration) {
        uris.add(enumFile(p.enumName!).importUri);
      }
    }
  }
  for (final s in stories) {
    uris.add(s.file.importUri);
  }
  for (final p in previews) {
    uris.add(p.file.importUri);
  }
  for (final h in harnesses) {
    uris.add(h.file.importUri);
  }
  final sortedUris = uris.toList()..sort();
  final aliases = <String, String>{
    for (var i = 0; i < sortedUris.length; i++) sortedUris[i]: '_m$i',
  };

  final harnessByName = <String?, DiscoveredHarnessFunction>{};
  for (final h in harnesses) {
    final existing = harnessByName[h.name];
    if (existing != null) {
      throw MorphixGeneratorException(
        h.name == null
            ? 'Ha mais de um @MorphixHarness sem name '
                '(${existing.file.repoPath} e ${h.file.repoPath}). Dê um name '
                'a um deles e use harness: na pagina.'
            : 'O harness "${h.name}" esta declarado duas vezes '
                '(${existing.file.repoPath} e ${h.file.repoPath}).',
      );
    }
    harnessByName[h.name] = h;
  }

  final components = <GeneratedComponent>[];
  final seenIds = <String, String>{};
  for (final c in classes) {
    final ann = c.annotation;
    final isPage = ann.kind == morphixKindPage;
    if (ann.kind != morphixKindPage && ann.kind != morphixKindComponent) {
      throw MorphixGeneratorException(
        'kind invalido em ${c.className}: "${ann.kind}". Use component ou page.',
      );
    }
    (double, double)? viewport;
    if (ann.viewport != null) {
      viewport = parseMorphixViewport(ann.viewport);
      if (viewport == null) {
        throw MorphixGeneratorException(
          'viewport invalido em ${c.className}: "${ann.viewport}". Use phone, '
          'tablet, desktop ou LARGURAxALTURA (ex.: 390x844).',
        );
      }
    } else if (isPage) {
      viewport = morphixViewportPresets['phone'];
    }
    DiscoveredHarnessFunction? harness;
    if (ann.harness != null) {
      harness = harnessByName[ann.harness];
      if (harness == null) {
        throw MorphixGeneratorException(
          'A classe ${c.className} pede harness "${ann.harness}", mas nenhuma '
          'funcao tem @MorphixHarness(name: \'${ann.harness}\').',
        );
      }
    } else if (isPage) {
      harness = harnessByName[null];
    }
    final id = (ann.id != null && ann.id!.trim().isNotEmpty)
        ? slugifyIdentifier(ann.id!)
        : componentIdFromClassName(c.className);
    final previous = seenIds[id];
    if (previous != null) {
      throw MorphixGeneratorException(
        'As classes $previous e ${c.className} geram o mesmo id "$id". '
        'Defina id: em uma delas.',
      );
    }
    seenIds[id] = c.className;

    final classAlias = aliases[c.file.importUri]!;
    _validateArgs(c);
    for (final entry in ann.inject.entries) {
      if (!ann.provides.contains(entry.key) ||
          !RegExp(r'^[A-Za-z][A-Za-z0-9_]*$').hasMatch(entry.value)) {
        throw MorphixGeneratorException(
          'inject em ${c.className} exige um tipo em provides e uma funcao '
          'publica top-level da mesma biblioteca: ${entry.key}: ${entry.value}.',
        );
      }
    }
    String qualifiedEnum(String enumName) =>
        '${aliases[enumFile(enumName).importUri]!}.$enumName';

    final generated = <GeneratedStory>[];
    final storyIds = <String>{};
    void addStory(GeneratedStory story, String origin) {
      if (!storyIds.add(story.id)) {
        throw MorphixGeneratorException(
          'Story duplicada "${story.name}" no componente ${c.className} '
          '($origin). Renomeie com name: em @Story.',
        );
      }
      generated.add(story);
    }

    if (ann.auto) {
      final skipped = {
        for (final name in ann.skipStories) slugifyIdentifier(name),
      };
      for (final story in _autoStories(c, classAlias, qualifiedEnum, enums)) {
        if (skipped.contains(story.id)) continue;
        addStory(
            story,
            story.scenario == null
                ? 'gerada a partir do construtor'
                : 'cenario dos mocks');
      }
    }

    final classStories =
        stories.where((s) => s.componentClass == c.className).toList();
    for (final s in classStories) {
      final alias = aliases[s.file.importUri]!;
      final name = (s.name != null && s.name!.trim().isNotEmpty)
          ? s.name!.trim()
          : _storyNameFromFunction(s.functionName, c.className);
      final call = '$alias.${s.functionName}';
      addStory(
        GeneratedStory(
          id: slugifyIdentifier(name),
          name: name,
          defaultDark: s.defaultDark,
          kind: 'example',
          builderExpression: switch (s.callKind) {
            MorphixStoryCallKind.noArgs => '$call()',
            MorphixStoryCallKind.withContext => '$call(context)',
            MorphixStoryCallKind.withKnobs => null,
          },
          knobsBuilderExpression: s.callKind == MorphixStoryCallKind.withKnobs
              ? '$call(context, knobs)'
              : null,
        ),
        '${s.file.repoPath}, ${s.functionName}',
      );
    }

    if (ann.playground) {
      final playground = _playgroundStory(c, classAlias, qualifiedEnum, enums);
      if (playground != null) {
        addStory(playground, 'playground gerado');
      }
    }

    if (generated.isEmpty) {
      throw MorphixGeneratorException(
        'O componente ${c.className} (${c.file.repoPath}) ficou sem stories. '
        'Deixe auto: true, adicione funcoes com @Story(${c.className}) ou '
        'parametros que virem knobs.',
      );
    }

    final previewFiles =
        classStories.map((s) => s.file.repoPath).toSet().toList()..sort();
    final description = (ann.description ?? c.docComment).trim();
    components.add(
      GeneratedComponent(
        id: id,
        title: (ann.title != null && ann.title!.trim().isNotEmpty)
            ? ann.title!.trim()
            : humanizeIdentifier(id),
        description: description,
        category: (ann.category != null && ann.category!.trim().isNotEmpty)
            ? ann.category!.trim()
            : _categoryFromPath(c.file.repoPath),
        tags: (ann.tags
            .map((t) => t.trim())
            .where((t) => t.isNotEmpty)
            .toSet()
            .toList()
          ..sort()),
        sourcePaths: <String>[c.file.repoPath],
        previewFiles: previewFiles,
        stories: generated,
        declaration: c,
        kind: ann.kind,
        provides: ann.provides,
        inject: {
          for (final e in ann.inject.entries) e.key: '$classAlias.${e.value}'
        },
        viewport: viewport,
        harnessCall: harness == null
            ? null
            : '${aliases[harness.file.importUri]}.${harness.functionName}',
        figmaUrl: ann.figmaUrl,
      ),
    );
  }

  for (final target in previews) {
    components.add(
      _previewComponent(target, aliases[target.file.importUri]!, seenIds),
    );
  }

  components.sort((a, b) => a.id.compareTo(b.id));
  return _BuildOutput(components, aliases);
}

/// A component for something annotated with Flutter's `@Preview`: one story
/// per annotation.
GeneratedComponent _previewComponent(
  DiscoveredPreviewTarget target,
  String alias,
  Map<String, String> seenIds,
) {
  final raw = target.raw;
  var base = raw.kind == RawPreviewKind.function
      ? raw.name
      : raw.name.replaceAll('.', '_');
  // `bannerPreview` is shown as "Banner", not "Banner Preview".
  if (base.length > 'Preview'.length && base.endsWith('Preview')) {
    base = base.substring(0, base.length - 'Preview'.length);
  }
  var id = componentIdFromClassName(base);
  if (seenIds.containsKey(id)) {
    var n = 2;
    final root = '${id}_preview';
    id = root;
    while (seenIds.containsKey(id)) {
      id = '${root}_${n++}';
    }
  }
  seenIds[id] = raw.name;

  final call = switch (raw.kind) {
    RawPreviewKind.function =>
      '$alias.${raw.name}()${raw.returnsBuilder ? '(context)' : ''}',
    RawPreviewKind.staticMethod =>
      '$alias.${raw.owner}.${raw.name}()${raw.returnsBuilder ? '(context)' : ''}',
    RawPreviewKind.constructor => '$alias.${raw.name}()',
  };

  final list = raw.previews.isEmpty ? const [RawPreview()] : raw.previews;
  final stories = <GeneratedStory>[];
  final storyIds = <String>{};
  for (var i = 0; i < list.length; i++) {
    final pv = list[i];
    final name = (pv.name != null && pv.name!.trim().isNotEmpty)
        ? pv.name!.trim()
        : (list.length == 1 ? 'Preview' : 'Preview ${i + 1}');
    var storyId = slugifyIdentifier(name, fallback: 'preview');
    var n = 2;
    final rootId = storyId;
    while (!storyIds.add(storyId)) {
      storyId = '$rootId-${n++}';
    }
    var expr = call;
    if (pv.wrapper != null) expr = '$alias.${pv.wrapper}($expr)';
    if (pv.width != null && pv.height != null) {
      expr = 'SizedBox(width: ${pv.width}, height: ${pv.height}, child: $expr)';
    }
    stories.add(
      GeneratedStory(
        id: storyId,
        name: name,
        defaultDark: pv.dark,
        builderExpression: expr,
      ),
    );
  }

  final group = list
      .map((p) => p.group?.trim() ?? '')
      .firstWhere((g) => g.isNotEmpty, orElse: () => '');
  return GeneratedComponent(
    id: id,
    title: humanizeIdentifier(id),
    description: '',
    category: group.isNotEmpty ? group : 'Flutter previews',
    tags: const <String>['flutter-preview'],
    sourcePaths: <String>[target.file.repoPath],
    previewFiles: const <String>[],
    stories: stories,
    previewTarget: target,
  );
}

String _storyNameFromFunction(String functionName, String className) {
  final prefix = '${className[0].toLowerCase()}${className.substring(1)}';
  var rest = functionName;
  if (rest.startsWith(prefix) && rest.length > prefix.length) {
    rest = rest.substring(prefix.length);
  }
  return humanizeIdentifier(rest);
}

/// A sensible placeholder for a required constructor parameter of [type]
/// that Morphix can fill without `args`, or null when it cannot.
///
/// The generated catalog imports `package:flutter/material.dart`, so Flutter
/// types are available there.
String? placeholderForType(String type, String paramName) {
  final t = type.trim();
  switch (t) {
    case 'Color':
      return 'const Color(0xFF6750A4)';
    case 'IconData':
      return 'Icons.star';
    case 'Widget':
      return 'Text(${_dartString(humanizeIdentifier(paramName))})';
    case 'Duration':
      return 'const Duration(milliseconds: 300)';
    case 'DateTime':
      return 'DateTime(2024, 1, 1)';
    case 'Uri':
      return "Uri.parse('https://example.com')";
    case 'EdgeInsets':
    case 'EdgeInsetsGeometry':
      return 'const EdgeInsets.all(16)';
    case 'TextStyle':
      return 'const TextStyle()';
    case 'Alignment':
    case 'AlignmentGeometry':
      return 'Alignment.center';
    case 'Size':
      return 'const Size(100, 100)';
    case 'Offset':
      return 'Offset.zero';
    case 'Curve':
      return 'Curves.easeInOut';
    case 'BorderRadius':
    case 'BorderRadiusGeometry':
      return 'const BorderRadius.all(Radius.circular(8))';
  }
  final list = RegExp(r'^(?:List|Iterable)<(.+)>$').firstMatch(t);
  if (list != null) {
    return 'const <${list.group(1)}>[]';
  }
  final set = RegExp(r'^Set<(.+)>$').firstMatch(t);
  if (set != null) {
    return 'const <${set.group(1)}>{}';
  }
  final map = RegExp(r'^Map<(.+)>$').firstMatch(t);
  if (map != null) {
    return 'const <${map.group(1)}>{}';
  }
  return null;
}

/// File the fakes of `provides` are written to, next to the generated catalog.
const String morphixMocksFileName = 'morphix_mocks.g.dart';

/// Placeholder of a generated fake inside a story expression; the renderer
/// swaps it for the accessor of the story's scenario.
const String morphixMockMarkerStart = '@@MOCK:';
const String morphixMockMarkerEnd = '@@';

/// The scenarios of a page with `provides`, in the order of its stories.
const List<String> morphixScenarios = ['ok', 'empty', 'error', 'loading'];
const Map<String, String> _scenarioLabels = {
  'ok': 'Ok',
  'empty': 'Vazio',
  'error': 'Erro',
  'loading': 'Carregando',
};

/// Check only values the scanner can identify. Dart resolves other expressions.
void _validateArgs(DiscoveredMorphixClass c) {
  if (c.annotation.args.isEmpty) return;
  final params = {
    for (final p in c.params)
      if (p.kind != MorphixParamKind.key) p.name: p,
  };
  final location = '${c.className} (${c.file.repoPath})';
  for (final entry in c.annotation.args.entries) {
    final p = params[entry.key];
    if (p == null) {
      final names = params.isEmpty ? 'nenhum' : params.keys.join(', ');
      throw MorphixGeneratorException(
        'args em $location contém "${entry.key}" sem parâmetro correspondente. '
        'Parâmetros aceitos: $names.',
      );
    }
    final value = _literalArg(entry.value);
    if (identical(value, _omitArg)) continue;
    final valid = switch (p.kind) {
      MorphixParamKind.other => true,
      _ when value == null => p.isNullable,
      MorphixParamKind.string => value is String,
      MorphixParamKind.integer => value is int,
      MorphixParamKind.decimal => value is num,
      MorphixParamKind.boolean => value is bool,
      _ => false,
    };
    if (!valid) {
      throw MorphixGeneratorException(
        'args em $location exige ${p.type}${p.isNullable ? '?' : ''} '
        'para "${p.name}".',
      );
    }
  }
}

/// The value passed for [p] in static stories, or `null` to omit it.
String? _baseValue(
  MorphixConstructorParam p,
  DiscoveredMorphixClass c,
  String Function(String) qualifiedEnum,
  Map<String, _EnumInfo> enums,
) {
  final arg = c.annotation.args[p.name];
  if (arg != null) {
    return arg;
  }
  if (c.annotation.provides.contains(p.type)) {
    return '$morphixMockMarkerStart${p.type}$morphixMockMarkerEnd';
  }
  switch (p.kind) {
    case MorphixParamKind.callback0:
      return p.defaultValue ?? '() {}';
    case MorphixParamKind.callback1:
      return p.defaultValue ?? '(_) {}';
    default:
      break;
  }
  if (p.defaultValue != null) {
    return p.defaultValue;
  }
  if (!p.isRequired) {
    if (p.isNamed) {
      return null;
    }
    return 'null';
  }
  if (p.isNullable) {
    return 'null';
  }
  switch (p.kind) {
    case MorphixParamKind.string:
      return _dartString(humanizeIdentifier(p.name));
    case MorphixParamKind.boolean:
      return 'false';
    case MorphixParamKind.integer:
      return '0';
    case MorphixParamKind.decimal:
      return '0.0';
    case MorphixParamKind.enumeration:
      return '${qualifiedEnum(p.enumName!)}.${enums[p.enumName!]!.values.first}';
    case MorphixParamKind.other:
      final placeholder = placeholderForType(p.type, p.name);
      if (placeholder != null) {
        return placeholder;
      }
      throw MorphixGeneratorException(
        'O parametro obrigatorio "${p.name}" (${p.type}) de ${c.className} '
        '(${c.file.repoPath}) precisa de um valor. Adicione '
        "args: {'${p.name}': ...} em @Morphix.",
      );
    case MorphixParamKind.key:
    case MorphixParamKind.callback0:
    case MorphixParamKind.callback1:
      throw MorphixGeneratorException(
        'O parametro obrigatorio "${p.name}" (${p.type}) de ${c.className} '
        '(${c.file.repoPath}) precisa de um valor. Adicione '
        "args: {'${p.name}': ...} em @Morphix.",
      );
  }
}

String _constructorCall(
  DiscoveredMorphixClass c,
  String classAlias,
  Map<String, String?> values, {
  bool multiline = false,
  Set<String> editable = const {},
  List<Map<String, Object>>? bindings,
}) {
  final positional = <(MorphixConstructorParam, String)>[];
  final named = <(MorphixConstructorParam, String)>[];
  for (final p in c.params) {
    final v = values[p.name];
    if (p.isNamed) {
      if (v != null) named.add((p, v));
    } else {
      positional.add((p, v ?? 'null'));
    }
  }
  final args = [...positional, ...named];
  final multi = multiline && args.length > 1;
  final buffer = StringBuffer('$classAlias.${c.className}(');
  if (multi) buffer.write('\n  ');
  for (var i = 0; i < args.length; i++) {
    if (i > 0) buffer.write(multi ? ',\n  ' : ', ');
    final (p, value) = args[i];
    if (p.isNamed) buffer.write('${p.name}: ');
    final start = buffer.length;
    buffer.write(value);
    if (bindings != null && editable.contains(p.name)) {
      bindings.add({
        'id': p.name,
        'start': start +
            (p.kind == MorphixParamKind.enumeration
                ? value.lastIndexOf('.') + 1
                : 0) -
            1,
        'end': buffer.length - 1,
        'kind': p.kind.name,
      });
    }
  }
  if (multi) buffer.write(',\n');
  buffer.write(')');
  return buffer.toString();
}

String? _exampleCall(DiscoveredMorphixClass c, Map<String, String?> values,
    String Function(String) qualifiedEnum, Map<String, _EnumInfo> enums,
    {Set<String> editable = const {}, List<Map<String, Object>>? bindings}) {
  if (c.className.startsWith('_')) return null;
  final publicValues = <String, String?>{};
  for (final p in c.params) {
    final value = values[p.name];
    if (value == null) continue;
    final text = value.trim();
    if (p.kind == MorphixParamKind.enumeration && p.enumName != null) {
      final name = p.enumName!;
      final qualifiedPrefix = '${qualifiedEnum(name)}.';
      final prefix =
          text.startsWith(qualifiedPrefix) ? qualifiedPrefix : '$name.';
      if (!name.startsWith('_') && text.startsWith(prefix)) {
        final member = text.substring(prefix.length);
        if (!member.startsWith('_') && enums[name]!.values.contains(member)) {
          publicValues[p.name] = '$name.$member';
          continue;
        }
      }
    }
    if (text == '() {}' ||
        text == '(_) {}' ||
        !identical(_scalarArg(p, text), _omitArg) &&
            p.kind != MorphixParamKind.enumeration) {
      publicValues[p.name] = text;
      continue;
    }
    if (text == 'null') {
      publicValues[p.name] = text;
      continue;
    }
    return null;
  }
  return _constructorCall(c, '', publicValues,
          multiline: true, editable: editable, bindings: bindings)
      .substring(1);
}

List<GeneratedStory> _autoStories(
  DiscoveredMorphixClass c,
  String classAlias,
  String Function(String) qualifiedEnum,
  Map<String, _EnumInfo> enums,
) {
  final base = <String, String?>{
    for (final p in c.params)
      if (p.kind != MorphixParamKind.key)
        p.name: _baseValue(p, c, qualifiedEnum, enums),
  };
  final dark = c.annotation.defaultDark;
  final stories = <GeneratedStory>[];

  GeneratedStory story(String name, Map<String, String?> overrides) {
    final values = {...base, ...overrides};
    final args = <String, Object?>{};
    for (final p in c.params) {
      final expr = values[p.name] ?? p.defaultValue;
      if (expr == null) continue;
      final value = _scalarArg(p, expr);
      if (!identical(value, _omitArg)) args[p.name] = value;
    }
    final editable = _playgroundStory(
      c,
      classAlias,
      qualifiedEnum,
      enums,
      id: slugifyIdentifier(name),
      name: name,
      initialValues: values,
    );
    return GeneratedStory(
      id: slugifyIdentifier(name),
      name: name,
      defaultDark: dark,
      builderExpression:
          editable == null ? _constructorCall(c, classAlias, values) : null,
      knobsBuilderExpression: editable?.knobsBuilderExpression,
      args: args,
      code: editable?.code ?? _exampleCall(c, values, qualifiedEnum, enums),
      codeBindings: editable?.codeBindings ?? const [],
      kind: 'variant',
    );
  }

  final enumParam = c.params
      .where((p) => p.kind == MorphixParamKind.enumeration && !p.isNullable)
      .firstOrNull;
  if (enumParam != null) {
    final q = qualifiedEnum(enumParam.enumName!);
    for (final value in enums[enumParam.enumName!]!.values) {
      stories.add(
        story(humanizeIdentifier(value), {enumParam.name: '$q.$value'}),
      );
    }
  } else if (c.annotation.provides.isEmpty) {
    stories.add(story('Default', const <String, String?>{}));
  }

  var boolCount = 0;
  for (final p in c.params) {
    if (boolCount >= c.annotation.maxBoolStories) break;
    if (p.kind != MorphixParamKind.boolean || p.isNullable) continue;
    final effective = c.annotation.args[p.name] ?? p.defaultValue ?? 'false';
    if (effective.trim() != 'false') continue;
    stories.add(story(storyNameForBoolParam(p.name), {p.name: 'true'}));
    boolCount++;
  }

  final callbacks = c.params
      .where(
        (p) =>
            p.isNullable &&
            (p.kind == MorphixParamKind.callback0 ||
                p.kind == MorphixParamKind.callback1) &&
            p.name.startsWith('on'),
      )
      .toList();
  if (callbacks.isNotEmpty) {
    stories.add(story('Disabled', {for (final p in callbacks) p.name: 'null'}));
  }
  if (c.annotation.provides.isNotEmpty) {
    // Mock responses vary independently of the widget's enum and bool variants.
    final configured = story('Default', const {});
    for (final scenario in morphixScenarios) {
      stories.add(GeneratedStory(
        id: scenario,
        name: _scenarioLabels[scenario]!,
        defaultDark: dark,
        builderExpression: configured.builderExpression,
        knobsBuilderExpression: configured.knobsBuilderExpression,
        args: configured.args,
        scenario: scenario,
        kind: 'variant',
      ));
    }
  }
  return stories;
}

/// Sentinel returned by [_scalarArg] for expressions that are not scalars.
const Object _omitArg = Object();

/// The JSON value of the Dart expression [expr] passed for [p], or [_omitArg]
/// when it is not a literal scalar.
Object? _scalarArg(MorphixConstructorParam p, String expr) {
  if (p.kind == MorphixParamKind.enumeration) {
    final match = RegExp(r'\.([A-Za-z_]\w*)$').firstMatch(expr.trim());
    if (match != null) return match.group(1);
  }
  return _literalArg(expr);
}

Object? _literalArg(String expr) {
  final text = expr.trim();
  if (text == 'null') return null;
  if (text == 'true') return true;
  if (text == 'false') return false;
  final intValue = int.tryParse(text);
  if (intValue != null) return intValue;
  final doubleValue = double.tryParse(text);
  if (doubleValue != null) return doubleValue;
  if (text.length >= 2 && (text[0] == "'" || text[0] == '"')) {
    return _plainStringLiteral(text) ?? _omitArg;
  }
  return _omitArg;
}

/// The text of a single simple quoted literal, or `null` when [text] has
/// interpolation, concatenation or unsupported escapes.
String? _plainStringLiteral(String text) {
  final quote = text[0];
  if (text[text.length - 1] != quote) return null;
  final out = StringBuffer();
  for (var i = 1; i < text.length - 1; i++) {
    final ch = text[i];
    if (ch == r'$' || ch == quote) return null;
    if (ch != r'\') {
      out.write(ch);
      continue;
    }
    if (++i >= text.length - 1) return null;
    switch (text[i]) {
      case 'n':
        out.write('\n');
      case "'" || '"' || r'\':
        out.write(text[i]);
      default:
        return null;
    }
  }
  return out.toString();
}

double? _numericLiteral(String? expr) =>
    expr == null ? null : double.tryParse(expr.trim());

GeneratedStory? _playgroundStory(
  DiscoveredMorphixClass c,
  String classAlias,
  String Function(String) qualifiedEnum,
  Map<String, _EnumInfo> enums, {
  String id = 'playground',
  String name = 'Playground',
  Map<String, String?> initialValues = const {},
}) {
  final values = <String, String?>{};
  final initialExampleValues = <String, String?>{};
  var knobCount = 0;
  final editable = <String>{};
  for (final p in c.params) {
    final initial = p.kind == MorphixParamKind.key
        ? null
        : initialValues.containsKey(p.name)
            ? initialValues[p.name]
            : _baseValue(p, c, qualifiedEnum, enums);
    if (p.kind != MorphixParamKind.key) initialExampleValues[p.name] = initial;
    final label = _dartString(humanizeIdentifier(p.name));
    final id = _dartString(p.name);
    String? knob;
    if (initial?.startsWith(morphixMockMarkerStart) ?? false) {
      values[p.name] = initial;
      continue;
    }
    switch (p.kind) {
      case MorphixParamKind.string:
        if (initial != null && initial.trim() != 'null') {
          knob = 'knobs.text($id, initial: $initial, label: $label)';
        }
      case MorphixParamKind.boolean:
        if (initial != null && initial.trim() != 'null') {
          knob = 'knobs.boolean($id, initial: $initial, label: $label)';
        }
      case MorphixParamKind.integer:
      case MorphixParamKind.decimal:
        if (initial != null && initial.trim() != 'null') {
          final literal = _numericLiteral(initial) ?? 0;
          final isFraction = p.kind == MorphixParamKind.decimal &&
              literal.abs() <= 1 &&
              literal != literal.roundToDouble();
          final max = isFraction ? 1 : (literal > 100 ? literal * 2 : 100);
          final min = literal < 0 ? literal * 2 : 0;
          final step = isFraction ? ', step: 0.01' : '';
          final call = 'knobs.number($id, initial: ($initial).toDouble(), '
              'min: $min, max: $max$step, label: $label)';
          knob = p.kind == MorphixParamKind.integer ? '$call.round()' : call;
        }
      case MorphixParamKind.enumeration:
        final q = qualifiedEnum(p.enumName!);
        if (initial != null && initial.trim() != 'null') {
          knob = 'knobs.options<$q>($id, initial: $initial, '
              'options: $q.values, label: $label)';
        }
      case MorphixParamKind.callback0:
      case MorphixParamKind.callback1:
        final fn = initial == null || initial.trim() == 'null'
            ? (p.kind == MorphixParamKind.callback0 ? '() {}' : '(_) {}')
            : initial;
        if (p.isNullable) {
          final enabledLabel = _dartString('Habilitado (${p.name})');
          final enabled = initial != 'null';
          knob = '(knobs.boolean($id, initial: $enabled, label: $enabledLabel) '
              '? $fn : null)';
        } else {
          values[p.name] = fn;
        }
      case MorphixParamKind.key:
        break;
      case MorphixParamKind.other:
        if (initial != null) {
          values[p.name] = initial;
        } else if (p.isRequired &&
            !p.isNullable &&
            placeholderForType(p.type, p.name) != null) {
          values[p.name] = placeholderForType(p.type, p.name);
        } else if (p.isRequired && !p.isNullable) {
          throw MorphixGeneratorException(
            'O parametro obrigatorio "${p.name}" (${p.type}) de ${c.className} '
            '(${c.file.repoPath}) precisa de um valor. Adicione '
            "args: {'${p.name}': ...} em @Morphix.",
          );
        } else if (!p.isNamed) {
          values[p.name] = p.defaultValue ?? 'null';
        }
    }
    if (knob != null) {
      values[p.name] = knob;
      knobCount++;
      editable.add(p.name);
    } else if (!values.containsKey(p.name)) {
      if (initial?.trim() == 'null') {
        values[p.name] = 'null';
      } else if (!p.isNamed) {
        values[p.name] = p.defaultValue ?? 'null';
      }
    }
  }
  if (knobCount == 0) {
    return null;
  }
  final bindings = <Map<String, Object>>[];
  final code = _exampleCall(c, initialExampleValues, qualifiedEnum, enums,
      editable: editable, bindings: bindings);
  return GeneratedStory(
    id: id,
    name: name,
    defaultDark: c.annotation.defaultDark,
    kind: id == 'playground' ? 'playground' : 'variant',
    code: code,
    codeBindings: bindings,
    knobsBuilderExpression: _constructorCall(c, classAlias, values),
  );
}

// ---------------------------------------------------------------------------
// Rendering
// ---------------------------------------------------------------------------

String _escapeDartSingleQuoted(String value) {
  return value
      .replaceAll('\\', r'\\')
      .replaceAll("'", r"\'")
      .replaceAll('\$', r'\$')
      .replaceAll('\n', r'\n')
      .replaceAll('\r', r'\r')
      .replaceAll('\t', r'\t');
}

String _renderCatalogDart(_BuildOutput build) {
  final buffer = StringBuffer()
    ..writeln('// GENERATED CODE - DO NOT MODIFY BY HAND')
    ..writeln('// Generated by `dart run morphix generate`.')
    ..writeln(
      '// ignore_for_file: type=lint, unused_import, deprecated_member_use, prefer_const_constructors',
    )
    ..writeln()
    ..writeln("import 'package:flutter/material.dart';")
    ..writeln("import 'package:morphix/morphix.dart';");

  final hasMocks = build.components.any((c) => c.provides.isNotEmpty);
  if (hasMocks) {
    buffer.writeln("import '$morphixMocksFileName' as _mocks;");
  }

  final uris = build.aliases.keys.toList()..sort();
  if (uris.isNotEmpty) {
    buffer.writeln();
    for (final uri in uris) {
      final escaped = _escapeDartSingleQuoted(uri);
      // Unprefixed import so `args` and default values resolve as written.
      buffer
        ..writeln("import '$escaped';")
        ..writeln("import '$escaped' as ${build.aliases[uri]};");
    }
  }

  buffer
    ..writeln()
    ..writeln("const String morphixManifestSchemaVersion = '1';")
    ..writeln()
    ..writeln(
      'final List<MorphixComponent> morphixGeneratedComponents = <MorphixComponent>[',
    );

  for (final component in build.components) {
    buffer
      ..writeln('  MorphixComponent(')
      ..writeln("    id: '${_escapeDartSingleQuoted(component.id)}',")
      ..writeln("    title: '${_escapeDartSingleQuoted(component.title)}',")
      ..writeln(
        "    description: '${_escapeDartSingleQuoted(component.description)}',",
      )
      ..writeln(
        "    category: '${_escapeDartSingleQuoted(component.category)}',",
      )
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
    if (component.kind != morphixKindComponent) {
      buffer.writeln("    kind: '${_escapeDartSingleQuoted(component.kind)}',");
    }
    if (component.viewport != null) {
      buffer
        ..writeln('    viewportWidth: ${component.viewport!.$1},')
        ..writeln('    viewportHeight: ${component.viewport!.$2},');
    }
    final harnessCall = component.harnessCall;
    buffer.writeln('    stories: <MorphixStory>[');
    for (final story in component.stories) {
      // Fakes of `provides`: the scope sits above the harness, so the harness
      // can read them with `morphixMock<T>(context)`.
      final scenario = story.scenario ?? 'ok';
      String mocks(String expr) => expr.replaceAllMapped(
            RegExp('$morphixMockMarkerStart(\\w+)$morphixMockMarkerEnd'),
            (m) => '_mocks.morphixMock${m.group(1)}(MorphixScenario.$scenario)',
          );
      String wrap(String expr) {
        var inner = harnessCall == null
            ? mocks(expr)
            : '$harnessCall(context, ${mocks(expr)})';
        for (final entry in component.inject.entries.toList().reversed) {
          inner = '${entry.value}(_mocks.morphixMock${entry.key}'
              '(MorphixScenario.$scenario), '
              'Builder(builder: (context) => $inner))';
        }
        if (component.provides.isEmpty) return inner;
        return 'MorphixScenarioScope(scenario: MorphixScenario.$scenario, '
            'factories: _mocks.morphixMockFactories, '
            'child: Builder(builder: (context) => $inner))';
      }

      buffer
        ..writeln('      MorphixStory(')
        ..writeln("        id: '${_escapeDartSingleQuoted(story.id)}',")
        ..writeln("        name: '${_escapeDartSingleQuoted(story.name)}',")
        ..writeln('        defaultDark: ${story.defaultDark},');
      if (story.knobsBuilderExpression != null) {
        buffer.writeln(
          '        knobsBuilder: (context, knobs) => ${wrap(story.knobsBuilderExpression!)},',
        );
      } else {
        buffer.writeln(
          '        builder: (context) => ${wrap(story.builderExpression!)},',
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

String _renderManifestJson(
    List<GeneratedComponent> components, List<DsToken> tokens) {
  final payload = <String, dynamic>{
    'schemaVersion': 1,
    if (tokens.isNotEmpty)
      'tokens': [
        for (final token in tokens)
          {
            'ref': token.ref,
            'category': token.category,
            'value': token.valueText
          },
      ],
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
          if (component.declaration != null)
            'className': component.declaration!.className,
          if (component.declaration?.annotation.figmaName case final name?
              when name.isNotEmpty)
            'figmaName': name,
          if (component.declaration != null &&
              !component.declaration!.className.startsWith('_'))
            'importUri': component.declaration!.file.importUri,
          if (component.previewTarget?.raw.kind == RawPreviewKind.function)
            'previewSymbol':
                '${component.previewTarget!.file.importUri}#${component.previewTarget!.raw.name}',
          if (component.figmaUrl != null && component.figmaUrl!.isNotEmpty)
            'figmaUrl': component.figmaUrl,
          if (component.kind != morphixKindComponent) 'kind': component.kind,
          if (component.viewport != null)
            'viewport': <String, dynamic>{
              'width': component.viewport!.$1,
              'height': component.viewport!.$2,
            },
          'stories': [
            for (final story in component.stories)
              <String, dynamic>{
                'id': story.id,
                'name': story.name,
                'defaultDark': story.defaultDark,
                'kind': story.kind,
                if (story.args.isNotEmpty) 'args': story.args,
                if (story.code != null) 'code': story.code,
                if (story.codeBindings.isNotEmpty)
                  'codeBindings': story.codeBindings,
              },
          ],
        },
    ],
  };

  return '${const JsonEncoder.withIndent('  ').convert(payload)}\n';
}

// ---------------------------------------------------------------------------
// Source parsing (pure text scanner, no build_runner / analyzer)
// ---------------------------------------------------------------------------

/// A constructor parameter as written in source.
class RawConstructorParam {
  const RawConstructorParam({
    required this.name,
    required this.isNamed,
    required this.isRequired,
    this.declaredType,
    this.isThis = false,
    this.isSuper = false,
    this.defaultValue,
  });

  final String name;
  final String? declaredType;
  final bool isThis;
  final bool isSuper;
  final bool isNamed;
  final bool isRequired;
  final String? defaultValue;
}

/// A `@Morphix` class as written in source.
class RawMorphixClass {
  const RawMorphixClass({
    required this.className,
    required this.annotation,
    required this.docComment,
    required this.rawParams,
    required this.fieldTypes,
    this.hasExplicitUnnamedConstructor = false,
    this.canConstruct = false,
    this.extendsWidget = false,
    this.buildsScaffold = false,
  });

  final String className;
  final ParsedMorphixAnnotation annotation;
  final String docComment;
  final List<RawConstructorParam> rawParams;
  final Map<String, String> fieldTypes;
  final bool hasExplicitUnnamedConstructor;
  final bool canConstruct;
  final bool extendsWidget;
  final bool buildsScaffold;
}

/// A `@Story` function as written in source.
class RawStoryFunction {
  const RawStoryFunction({
    required this.componentClass,
    required this.functionName,
    required this.callKind,
    this.name,
    this.defaultDark = false,
  });

  final String componentClass;
  final String functionName;
  final MorphixStoryCallKind callKind;
  final String? name;
  final bool defaultDark;
}

/// Everything the generator needs from one Dart file.
/// A function found under `@MorphixTheme`.
/// A function found under `@MorphixHarness`.
class RawHarnessFunction {
  const RawHarnessFunction({required this.functionName, this.name});

  final String functionName;
  final String? name;
}

class RawThemeFunction {
  const RawThemeFunction({
    required this.functionName,
    this.name,
    this.dark = false,
  });

  final String functionName;
  final String? name;
  final bool dark;
}

/// One `@Preview(...)` (Flutter's widget previewer) on a target.
class RawPreview {
  const RawPreview({
    this.name,
    this.group,
    this.dark = false,
    this.width,
    this.height,
    this.wrapper,
  });

  final String? name;
  final String? group;
  final bool dark;
  final double? width;
  final double? height;

  /// Public function of the same file that wraps the previewed widget.
  final String? wrapper;
}

enum RawPreviewKind { function, staticMethod, constructor }

/// A function, static method or constructor annotated with Flutter's
/// `@Preview`.
class RawPreviewTarget {
  const RawPreviewTarget({
    required this.kind,
    required this.name,
    required this.previews,
    this.owner,
    this.returnsBuilder = false,
  });

  final RawPreviewKind kind;

  /// Function or static method name; for a constructor, `Cls` or `Cls.named`.
  final String name;

  /// Class that declares the static method or constructor.
  final String? owner;
  final bool returnsBuilder;
  final List<RawPreview> previews;
}

/// A [RawPreviewTarget] found in [file].
class DiscoveredPreviewTarget {
  const DiscoveredPreviewTarget({required this.raw, required this.file});

  final RawPreviewTarget raw;
  final MorphixSourceFile file;
}

class ParsedMorphixSource {
  const ParsedMorphixSource({
    required this.classes,
    required this.stories,
    required this.enums,
    this.themes = const <RawThemeFunction>[],
    this.previews = const <RawPreviewTarget>[],
    this.harnesses = const <RawHarnessFunction>[],
  });

  final List<RawPreviewTarget> previews;
  final List<RawHarnessFunction> harnesses;

  final List<RawMorphixClass> classes;
  final List<RawStoryFunction> stories;
  final List<RawThemeFunction> themes;

  /// Enum name -> value names, in declaration order.
  final Map<String, List<String>> enums;
}

/// Parses `@Morphix` classes, `@Story` functions and enums declared at the
/// top level of [source].
ParsedMorphixSource parseMorphixSource(String source) {
  final cursor = _DartSourceScanner(source);
  final classes = <RawMorphixClass>[];
  final stories = <RawStoryFunction>[];
  final themes = <RawThemeFunction>[];
  final harnesses = <RawHarnessFunction>[];
  final previews = <RawPreviewTarget>[];
  final enums = <String, List<String>>{};
  var braceDepth = 0;
  String? lastClass;
  String? currentClass;

  while (!cursor.isAtEnd) {
    cursor.skipWhitespaceAndComments();
    if (cursor.isAtEnd) break;

    if (cursor.isAtStringStart()) {
      cursor.readStringLiteral();
      continue;
    }

    final ch = cursor.peek();
    if (ch == '{') {
      if (braceDepth == 0) currentClass = lastClass;
      braceDepth++;
      cursor.advance();
      continue;
    }
    if (ch == '}') {
      if (braceDepth > 0) braceDepth--;
      cursor.advance();
      continue;
    }

    if (ch == '@' &&
        braceDepth <= 1 &&
        _atPreviewAnnotation(cursor) &&
        !cursor.startsWithAnnotation('Morphix')) {
      final target = _parsePreviewTarget(
        cursor,
        source,
        braceDepth == 1 ? currentClass : null,
      );
      if (target != null) previews.add(target);
      continue;
    }

    if (braceDepth == 0 && cursor.startsWithAnnotation('Morphix')) {
      final annotationStart = cursor.pos;
      final annotation = _parseMorphixAnnotation(cursor);
      classes.add(
        _parseMorphixClass(cursor, source, annotationStart, annotation),
      );
      continue;
    }

    if (braceDepth == 0 && cursor.startsWithAnnotation('MorphixPage')) {
      final annotationStart = cursor.pos;
      final annotation = _parseMorphixAnnotation(
        cursor,
        annotationName: 'MorphixPage',
      );
      classes.add(
        _parseMorphixClass(cursor, source, annotationStart, annotation),
      );
      continue;
    }

    if (braceDepth == 0 && cursor.startsWithAnnotation('MorphixHarness')) {
      harnesses.add(_parseHarnessFunction(cursor));
      continue;
    }

    if (braceDepth == 0 && cursor.startsWithAnnotation('Story')) {
      stories.add(_parseStoryFunction(cursor));
      continue;
    }

    if (braceDepth == 0 && cursor.startsWithAnnotation('MorphixTheme')) {
      themes.add(_parseThemeFunction(cursor));
      continue;
    }

    if (_isIdentStart(ch)) {
      final word = cursor.readIdentifier();
      if (braceDepth == 0 && word == 'class') {
        cursor.skipWhitespaceAndComments();
        lastClass = cursor.readIdentifier();
      }
      if (braceDepth == 0 && word == 'enum') {
        cursor.skipWhitespaceAndComments();
        final name = cursor.readIdentifier();
        while (!cursor.isAtEnd && cursor.peek() != '{') {
          if (cursor.peek() == '<') {
            cursor.readBalancedGroup('<', '>');
            continue;
          }
          cursor.advance();
        }
        if (!cursor.isAtEnd && name.isNotEmpty) {
          enums[name] = _parseEnumValues(cursor.readBalancedGroup('{', '}'));
        }
      }
      continue;
    }

    cursor.advance();
  }

  return ParsedMorphixSource(
    classes: classes,
    stories: stories,
    enums: enums,
    themes: themes,
    previews: previews,
    harnesses: harnesses,
  );
}

/// True when the cursor is on `@Preview`, `@pkg.Preview` or a custom
/// annotation whose name ends in `Preview` (a `Preview` subclass).
bool _atPreviewAnnotation(_DartSourceScanner cursor) {
  final saved = cursor.pos;
  cursor.advance();
  final start = cursor.pos;
  cursor.readQualifiedIdentifier();
  final name = cursor.source.substring(start, cursor.pos);
  cursor.pos = saved;
  final last = name.split('.').last;
  return last.endsWith('Preview') && last != 'MorphixPreview';
}

RawPreview _parsePreviewArgs(String? rawArgs, String source) {
  String? name;
  String? group;
  var dark = false;
  double? width;
  double? height;
  String? wrapper;
  if (rawArgs != null) {
    for (final arg in _splitTopLevel(rawArgs)) {
      final colon = _findTopLevelColon(arg);
      if (colon <= 0) continue;
      final key = arg.substring(0, colon).trim();
      final value = arg.substring(colon + 1).trim();
      switch (key) {
        case 'name':
          name = _parseSingleStringExpression(value);
        case 'group':
          group = _parseSingleStringExpression(value);
        case 'brightness':
          dark = value.endsWith('Brightness.dark') || value == '.dark';
        case 'size':
          final m = RegExp(
            r'^(?:const\s+)?Size\(\s*([0-9.]+)\s*,\s*([0-9.]+)\s*\)$',
          ).firstMatch(value);
          if (m != null) {
            width = double.tryParse(m.group(1)!);
            height = double.tryParse(m.group(2)!);
          }
        case 'wrapper':
          // Only a public function of the same file can be called from the
          // generated catalog.
          if (RegExp(r'^[a-zA-Z][A-Za-z0-9_]*$').hasMatch(value) &&
              RegExp('\\b$value\\s*\\(').hasMatch(source)) {
            wrapper = value;
          }
      }
    }
  }
  return RawPreview(
    name: name,
    group: group,
    dark: dark,
    width: width,
    height: height,
    wrapper: wrapper,
  );
}

/// Parses stacked `@Preview` annotations and the declaration under them.
/// Returns null when the target cannot be previewed (private, instance
/// method, constructor with required arguments).
RawPreviewTarget? _parsePreviewTarget(
  _DartSourceScanner cursor,
  String source,
  String? owner,
) {
  final previews = <RawPreview>[];
  final tokens = <String>[];
  while (!cursor.isAtEnd) {
    cursor.skipWhitespaceAndComments();
    final ch = cursor.peek();
    if (ch == '@') {
      if (_atPreviewAnnotation(cursor)) {
        cursor.advance();
        cursor.readQualifiedIdentifier();
        cursor.skipWhitespaceAndComments();
        String? args;
        if (cursor.peek() == '(') {
          args = cursor.readBalancedGroup('(', ')');
        }
        previews.add(_parsePreviewArgs(args, source));
      } else {
        _skipOtherAnnotation(cursor);
      }
      continue;
    }
    if (ch == '<') {
      cursor.readBalancedGroup('<', '>');
      continue;
    }
    if (ch == '(') {
      if (tokens.isEmpty) return null;
      final params = cursor.readBalancedGroup('(', ')').trim();
      final needsArgs = params.isNotEmpty &&
          (params.contains('required ') ||
              !(params.startsWith('{') || params.startsWith('[')));
      if (needsArgs) return null;
      final last = tokens.last;
      if (owner != null) {
        if (last == owner || last.startsWith('$owner.')) {
          if (last.split('.').any((p) => p.startsWith('_'))) return null;
          return RawPreviewTarget(
            kind: RawPreviewKind.constructor,
            name: last,
            owner: owner,
            previews: previews,
          );
        }
        if (!tokens.contains('static') || last.startsWith('_')) return null;
        return RawPreviewTarget(
          kind: RawPreviewKind.staticMethod,
          name: last,
          owner: owner,
          returnsBuilder: tokens.length >= 2 &&
              tokens[tokens.length - 2] == 'WidgetBuilder',
          previews: previews,
        );
      }
      if (last.startsWith('_')) return null;
      return RawPreviewTarget(
        kind: RawPreviewKind.function,
        name: last,
        returnsBuilder:
            tokens.length >= 2 && tokens[tokens.length - 2] == 'WidgetBuilder',
        previews: previews,
      );
    }
    if (_isIdentStart(ch)) {
      final start = cursor.pos;
      cursor.readQualifiedIdentifier();
      final word = cursor.source.substring(start, cursor.pos);
      if (word == 'class') return null;
      tokens.add(word);
      continue;
    }
    if (ch == '{' || ch == ';') return null;
    cursor.advance();
  }
  return null;
}

RawThemeFunction _parseThemeFunction(_DartSourceScanner cursor) {
  cursor.expect('@MorphixTheme');
  cursor.skipWhitespaceAndComments();
  String? name;
  var dark = false;
  if (cursor.peek() == '(') {
    for (final arg in _splitTopLevel(cursor.readBalancedGroup('(', ')'))) {
      final colon = _findTopLevelColon(arg);
      if (colon <= 0) continue;
      final key = arg.substring(0, colon).trim();
      final value = arg.substring(colon + 1).trim();
      if (key == 'name') name = _parseSingleStringExpression(value);
      if (key == 'dark') dark = value == 'true';
    }
  }
  final tokens = <String>[];
  while (!cursor.isAtEnd) {
    cursor.skipWhitespaceAndComments();
    final ch = cursor.peek();
    if (ch == '@') {
      _skipOtherAnnotation(cursor);
      continue;
    }
    if (ch == '<') {
      cursor.readBalancedGroup('<', '>');
      continue;
    }
    if (ch == '(') {
      if (tokens.isEmpty) break;
      final fnName = tokens.last;
      if (fnName.startsWith('_')) {
        throw MorphixGeneratorException(
          'A funcao "$fnName" com @MorphixTheme e privada. Remova o "_" '
          'inicial.',
        );
      }
      return RawThemeFunction(functionName: fnName, name: name, dark: dark);
    }
    if (_isIdentStart(ch)) {
      final word = cursor.readIdentifier();
      if (word == 'class') {
        throw MorphixGeneratorException(
          '@MorphixTheme vai em funcoes top-level que retornam ThemeData.',
        );
      }
      tokens.add(word);
      continue;
    }
    if (ch == '{' || ch == ';') break;
    cursor.advance();
  }
  throw MorphixGeneratorException(
    'Nenhuma funcao encontrada apos @MorphixTheme.',
  );
}

RawHarnessFunction _parseHarnessFunction(_DartSourceScanner cursor) {
  cursor.expect('@MorphixHarness');
  cursor.skipWhitespaceAndComments();
  String? name;
  if (cursor.peek() == '(') {
    for (final arg in _splitTopLevel(cursor.readBalancedGroup('(', ')'))) {
      final colon = _findTopLevelColon(arg);
      if (colon <= 0) continue;
      if (arg.substring(0, colon).trim() == 'name') {
        name = _parseSingleStringExpression(arg.substring(colon + 1).trim());
      }
    }
  }
  final tokens = <String>[];
  while (!cursor.isAtEnd) {
    cursor.skipWhitespaceAndComments();
    final ch = cursor.peek();
    if (ch == '@') {
      _skipOtherAnnotation(cursor);
      continue;
    }
    if (ch == '<') {
      cursor.readBalancedGroup('<', '>');
      continue;
    }
    if (ch == '(') {
      if (tokens.isEmpty) break;
      final fnName = tokens.last;
      if (fnName.startsWith('_')) {
        throw MorphixGeneratorException(
          'A funcao "$fnName" com @MorphixHarness e privada. Remova o "_" '
          'inicial.',
        );
      }
      return RawHarnessFunction(functionName: fnName, name: name);
    }
    if (_isIdentStart(ch)) {
      final word = cursor.readIdentifier();
      if (word == 'class') {
        throw MorphixGeneratorException(
          '@MorphixHarness vai em funcoes top-level: '
          'Widget f(BuildContext context, Widget child).',
        );
      }
      tokens.add(word);
      continue;
    }
    if (ch == '{' || ch == ';') break;
    cursor.advance();
  }
  throw MorphixGeneratorException(
    'Nenhuma funcao encontrada apos @MorphixHarness.',
  );
}

List<String> _parseEnumValues(String body) {
  final scanner = _DartSourceScanner(body);
  var depth = 0;
  var end = body.length;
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
      scanner.readStringLiteral();
      continue;
    }
    final ch = scanner.peek();
    if ('([{'.contains(ch)) depth++;
    if (')]}'.contains(ch)) depth--;
    if (ch == ';' && depth == 0) {
      end = scanner.pos;
      break;
    }
    scanner.advance();
  }
  final values = <String>[];
  for (final segment in _splitTopLevel(body.substring(0, end))) {
    final s = _DartSourceScanner(segment);
    while (!s.isAtEnd) {
      s.skipWhitespaceAndComments();
      if (s.peek() == '@') {
        _skipOtherAnnotation(s);
        continue;
      }
      break;
    }
    final name = s.readIdentifier();
    if (name.isNotEmpty) values.add(name);
  }
  return values;
}

ParsedMorphixAnnotation _parseMorphixAnnotation(
  _DartSourceScanner cursor, {
  String annotationName = 'Morphix',
}) {
  cursor.expect('@$annotationName');
  cursor.skipWhitespaceAndComments();
  final isPage = annotationName == 'MorphixPage';
  if (cursor.peek() != '(') {
    return ParsedMorphixAnnotation(
      kind: isPage ? morphixKindPage : morphixKindComponent,
    );
  }
  final rawArgs = cursor.readBalancedGroup('(', ')');

  String? id;
  String? title;
  String? description;
  String? category;
  var tags = const <String>[];
  String? figmaUrl;
  String? figmaName;
  var args = const <String, String>{};
  var auto = true;
  var playground = true;
  var maxBoolStories = 3;
  var skipStories = const <String>[];
  var defaultDark = false;
  var kind = isPage ? morphixKindPage : morphixKindComponent;
  String? viewport;
  String? harness;
  var provides = const <String>[];
  var inject = const <String, String>{};

  for (final arg in _splitTopLevel(rawArgs)) {
    final colon = _findTopLevelColon(arg);
    if (colon <= 0) continue;
    final key = arg.substring(0, colon).trim();
    final value = arg.substring(colon + 1).trim();
    switch (key) {
      case 'kind':
        if (!isPage) kind = _parseSingleStringExpression(value) ?? kind;
      case 'viewport':
        viewport = _parseSingleStringExpression(value);
      case 'harness':
        harness = _parseSingleStringExpression(value);
      case 'provides':
        provides = _parseStringListExpression(value);
      case 'inject':
        final raw = _parseMapExpression(value, key);
        inject = {};
        for (final entry in raw.entries) {
          final function = _parseSingleStringExpression(entry.value);
          if (function == null) {
            throw MorphixGeneratorException(
                'inject exige nomes de funcoes em strings.');
          }
          inject[entry.key] = function;
        }
      case 'id':
        id = _parseSingleStringExpression(value);
      case 'title':
        title = _parseSingleStringExpression(value);
      case 'description':
        description = _parseSingleStringExpression(value);
      case 'category':
        category = _parseSingleStringExpression(value);
      case 'tags':
        tags = _parseStringListExpression(value);
      case 'figmaUrl':
        figmaUrl = _parseSingleStringExpression(value);
      case 'figmaName':
        figmaName = _parseSingleStringExpression(value);
      case 'args':
        args = _parseMapExpression(value, key);
      case 'auto':
        auto = value != 'false';
      case 'playground':
        playground = value != 'false';
      case 'maxBoolStories':
        maxBoolStories = int.tryParse(value) ?? 3;
      case 'skipStories':
        skipStories = _parseStringListExpression(value);
      case 'defaultDark':
        defaultDark = value == 'true';
    }
  }

  return ParsedMorphixAnnotation(
    id: id,
    title: title,
    description: description,
    category: category,
    tags: tags,
    figmaUrl: figmaUrl,
    figmaName: figmaName,
    args: args,
    auto: auto,
    playground: playground,
    maxBoolStories: maxBoolStories,
    skipStories: skipStories,
    defaultDark: defaultDark,
    kind: kind,
    viewport: viewport,
    harness: harness,
    provides: provides,
    inject: inject,
  );
}

Map<String, String> _parseMapExpression(String expr, String field) {
  var trimmed = expr.trim();
  if (trimmed.startsWith('const')) {
    trimmed = trimmed.substring(5).trim();
  }
  if (trimmed.startsWith('<')) {
    final scanner = _DartSourceScanner(trimmed);
    scanner.readBalancedGroup('<', '>');
    trimmed = trimmed.substring(scanner.pos).trim();
  }
  if (!trimmed.startsWith('{') || !trimmed.endsWith('}')) {
    throw MorphixGeneratorException(
      '$field em @Morphix ou @MorphixPage exige um mapa literal.',
    );
  }
  final result = <String, String>{};
  for (final entry in _splitTopLevel(
    trimmed.substring(1, trimmed.length - 1),
  )) {
    final colon = _findTopLevelColon(entry);
    final key = colon > 0
        ? _parseSingleStringExpression(entry.substring(0, colon))
        : null;
    if (key == null || key.isEmpty || colon == entry.length - 1) {
      throw MorphixGeneratorException(
        '$field exige uma chave de texto literal e um valor por entrada.',
      );
    }
    if (result.containsKey(key)) {
      throw MorphixGeneratorException('Chave duplicada em $field: "$key".');
    }
    result[key] = entry.substring(colon + 1).trim();
  }
  return result;
}

String _extractDocComment(String text) {
  final lines = <String>[];
  for (final raw in text.split('\n')) {
    final line = raw.trim();
    if (line.startsWith('///')) {
      lines.add(line.substring(3).trim());
    }
  }
  return lines
      .join(' ')
      .replaceAllMapped(RegExp(r'\[([A-Za-z0-9_.]+)\]'), (m) => m.group(1)!)
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

String _docCommentBefore(String source, int pos) {
  final before = source.substring(0, pos);
  final lines = before.split('\n');
  final collected = <String>[];
  // The last element is the text on the annotation's own line before '@'.
  for (var i = lines.length - 2; i >= 0; i--) {
    final line = lines[i].trim();
    if (line.startsWith('///')) {
      collected.insert(0, line);
      continue;
    }
    if (line.startsWith('@') || line.startsWith('//')) {
      continue;
    }
    break;
  }
  return _extractDocComment(collected.join('\n'));
}

RawMorphixClass _parseMorphixClass(
  _DartSourceScanner cursor,
  String source,
  int annotationStart,
  ParsedMorphixAnnotation annotation,
) {
  final afterAnnotation = cursor.pos;
  String? className;
  var isAbstract = false;
  while (!cursor.isAtEnd) {
    cursor.skipWhitespaceAndComments();
    if (cursor.peek() == '@') {
      _skipOtherAnnotation(cursor);
      continue;
    }
    if (_isIdentStart(cursor.peek())) {
      final word = cursor.readIdentifier();
      if (word == 'class') {
        cursor.skipWhitespaceAndComments();
        className = cursor.readIdentifier();
        break;
      }
      const modifiers = <String>{
        'abstract',
        'base',
        'interface',
        'final',
        'sealed',
        'mixin',
        'macro',
      };
      if (word == 'abstract' || word == 'sealed') isAbstract = true;
      if (!modifiers.contains(word)) {
        throw MorphixGeneratorException(
          '@Morphix deve ficar sobre uma classe de widget (encontrado "$word").',
        );
      }
      continue;
    }
    throw MorphixGeneratorException(
      '@Morphix deve ficar sobre uma classe de widget.',
    );
  }
  if (className == null || className.isEmpty) {
    throw MorphixGeneratorException('Classe nao encontrada apos @Morphix.');
  }
  if (className.startsWith('_')) {
    throw MorphixGeneratorException(
      'A classe "$className" e privada e nao pode ser usada no catalogo.',
    );
  }

  final docComment = [
    _docCommentBefore(source, annotationStart),
    _extractDocComment(source.substring(afterAnnotation, cursor.pos)),
  ].where((s) => s.isNotEmpty).join(' ');

  cursor.skipWhitespaceAndComments();
  final isGeneric = cursor.peek() == '<';
  final classHeaderStart = cursor.pos;
  while (!cursor.isAtEnd && cursor.peek() != '{') {
    if (cursor.peek() == '<') {
      cursor.readBalancedGroup('<', '>');
      continue;
    }
    if (cursor.peek() == '(') {
      cursor.readBalancedGroup('(', ')');
      continue;
    }
    cursor.advance();
  }
  final classHeader = source.substring(classHeaderStart, cursor.pos);
  final body = cursor.isAtEnd ? '' : cursor.readBalancedGroup('{', '}');

  final declarations = _splitClassBody(body);
  final fieldTypes = <String, String>{};
  List<RawConstructorParam>? params;
  final ctorPattern = RegExp(
    '^(?:const\\s+)?${RegExp.escape(className)}\\s*\\(',
  );
  for (final rawDecl in declarations) {
    final decl = _stripLeadingAnnotations(rawDecl).trim();
    if (decl.isEmpty) continue;
    if (params == null && ctorPattern.hasMatch(decl)) {
      final s = _DartSourceScanner(decl);
      while (!s.isAtEnd && s.peek() != '(') {
        s.advance();
      }
      params = _parseConstructorParams(s.readBalancedGroup('(', ')'));
      continue;
    }
    if (decl.startsWith('static ') ||
        decl.contains('=>') ||
        RegExp(r'\b(?:get|set|operator)\b').hasMatch(decl)) {
      continue;
    }
    final match = RegExp(
      r'^(?:late\s+)?(?:final\s+|const\s+|var\s+)?(.+?)\s+([A-Za-z_$][A-Za-z0-9_$]*)\s*(?:=[\s\S]*)?$',
    ).firstMatch(decl);
    if (match == null) continue;
    final type = match.group(1)!.trim();
    if (type.contains('(') && !type.contains('Function')) continue;
    if (type == 'final' || type == 'late' || type == 'var') continue;
    fieldTypes[match.group(2)!] = type;
  }

  return RawMorphixClass(
    className: className,
    annotation: annotation,
    docComment: docComment,
    rawParams: params ?? const <RawConstructorParam>[],
    fieldTypes: fieldTypes,
    hasExplicitUnnamedConstructor: params != null,
    canConstruct: params != null && !isAbstract && !isGeneric,
    extendsWidget: RegExp(
      r'\bextends\s+(?:StatelessWidget|StatefulWidget)\b',
    ).hasMatch(classHeader),
    buildsScaffold: _buildUsesScaffold(body),
  );
}

bool _buildUsesScaffold(String classBody) {
  final build = RegExp(r'\bbuild\s*\([^)]*\)\s*').firstMatch(classBody);
  if (build == null) return false;
  final tail = classBody.substring(build.end);
  if (tail.startsWith('=>')) {
    final expression = tail.substring(2).split(';').first;
    return RegExp(r'\bScaffold\s*\(').hasMatch(expression);
  }
  if (!tail.startsWith('{')) return false;
  final scanner = _DartSourceScanner(tail);
  final methodBody = scanner.readBalancedGroup('{', '}');
  return RegExp(r'\bScaffold\s*\(').hasMatch(methodBody);
}

bool _hasStatefulScaffold(String source, String className) {
  final stateDeclaration = RegExp(
    r'\bclass\s+[_A-Za-z$][_A-Za-z0-9$]*\s+extends\s+State\s*<\s*'
    '${RegExp.escape(className)}'
    r'\s*>',
  ).firstMatch(source);
  if (stateDeclaration == null) return false;

  final scanner = _DartSourceScanner(source.substring(stateDeclaration.end));
  while (!scanner.isAtEnd && scanner.peek() != '{') {
    scanner.advance();
  }
  if (scanner.isAtEnd) return false;
  final stateBody = scanner.readBalancedGroup('{', '}');
  return _buildUsesScaffold(stateBody);
}

/// Splits a class body into top-level declarations. Method bodies (`{...}`)
/// end a declaration; parentheses and strings are kept as written.
List<String> _splitClassBody(String body) {
  final scanner = _DartSourceScanner(body);
  final result = <String>[];
  final current = StringBuffer();

  void flush() {
    final text = current.toString().trim();
    if (text.isNotEmpty) result.add(text);
    current.clear();
  }

  while (!scanner.isAtEnd) {
    if (scanner.startsLineComment()) {
      scanner.skipLineComment();
      current.write(' ');
      continue;
    }
    if (scanner.startsBlockComment()) {
      scanner.skipBlockComment();
      current.write(' ');
      continue;
    }
    if (scanner.isAtStringStart()) {
      final start = scanner.pos;
      scanner.readStringLiteral();
      current.write(body.substring(start, scanner.pos));
      continue;
    }
    final ch = scanner.peek();
    if (ch == '(') {
      final start = scanner.pos;
      scanner.readBalancedGroup('(', ')');
      current.write(body.substring(start, scanner.pos));
      continue;
    }
    if (ch == '{') {
      scanner.readBalancedGroup('{', '}');
      flush();
      continue;
    }
    if (ch == ';') {
      scanner.advance();
      flush();
      continue;
    }
    current.write(ch);
    scanner.advance();
  }
  flush();
  return result;
}

String _stripLeadingAnnotations(String text) {
  final s = _DartSourceScanner(text);
  while (!s.isAtEnd) {
    s.skipWhitespaceAndComments();
    if (s.peek() == '@') {
      _skipOtherAnnotation(s);
      continue;
    }
    break;
  }
  return text.substring(s.pos);
}

List<RawConstructorParam> _parseConstructorParams(String raw) {
  final params = <RawConstructorParam>[];
  final scanner = _DartSourceScanner(raw);
  final positional = StringBuffer();
  String? namedSection;
  String? optionalSection;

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
      positional.write(raw.substring(start, scanner.pos));
      continue;
    }
    final ch = scanner.peek();
    if (ch == '(' || ch == '<') {
      final start = scanner.pos;
      scanner.readBalancedGroup(ch, ch == '(' ? ')' : '>');
      positional.write(raw.substring(start, scanner.pos));
      continue;
    }
    if (ch == '{') {
      namedSection = scanner.readBalancedGroup('{', '}');
      continue;
    }
    if (ch == '[') {
      optionalSection = scanner.readBalancedGroup('[', ']');
      continue;
    }
    positional.write(ch);
    scanner.advance();
  }

  for (final p in _splitTopLevel(positional.toString())) {
    final parsed = _parseParam(p, isNamed: false, isOptionalPositional: false);
    if (parsed != null) params.add(parsed);
  }
  if (optionalSection != null) {
    for (final p in _splitTopLevel(optionalSection)) {
      final parsed = _parseParam(p, isNamed: false, isOptionalPositional: true);
      if (parsed != null) params.add(parsed);
    }
  }
  if (namedSection != null) {
    for (final p in _splitTopLevel(namedSection)) {
      final parsed = _parseParam(p, isNamed: true, isOptionalPositional: false);
      if (parsed != null) params.add(parsed);
    }
  }
  return params;
}

RawConstructorParam? _parseParam(
  String raw, {
  required bool isNamed,
  required bool isOptionalPositional,
}) {
  var text = _stripLeadingAnnotations(raw).trim();
  if (text.isEmpty) return null;

  var hasRequired = false;
  final requiredMatch = RegExp(r'^required\s+').firstMatch(text);
  if (requiredMatch != null) {
    hasRequired = true;
    text = text.substring(requiredMatch.end);
  }
  text = text.replaceFirst(RegExp(r'^covariant\s+'), '');
  text = text.replaceFirst(RegExp(r'^final\s+'), '');

  String? defaultValue;
  final eq = _findTopLevelChar(text, '=');
  if (eq >= 0) {
    defaultValue = text.substring(eq + 1).trim();
    text = text.substring(0, eq).trim();
  } else if (isNamed) {
    final colon = _findTopLevelColon(text);
    if (colon >= 0) {
      defaultValue = text.substring(colon + 1).trim();
      text = text.substring(0, colon).trim();
    }
  }

  final isRequired = isNamed ? hasRequired : !isOptionalPositional;

  final thisMatch = RegExp(
    r'^(?:(.+?)\s+)?this\.([A-Za-z_$][A-Za-z0-9_$]*)$',
  ).firstMatch(text);
  if (thisMatch != null) {
    return RawConstructorParam(
      name: thisMatch.group(2)!,
      declaredType: thisMatch.group(1)?.trim(),
      isThis: true,
      isNamed: isNamed,
      isRequired: isRequired,
      defaultValue: defaultValue,
    );
  }
  final superMatch = RegExp(
    r'^(?:(.+?)\s+)?super\.([A-Za-z_$][A-Za-z0-9_$]*)$',
  ).firstMatch(text);
  if (superMatch != null) {
    return RawConstructorParam(
      name: superMatch.group(2)!,
      declaredType: superMatch.group(1)?.trim(),
      isSuper: true,
      isNamed: isNamed,
      isRequired: isRequired,
      defaultValue: defaultValue,
    );
  }
  final typed = RegExp(
    r'^([\s\S]+?)\s+([A-Za-z_$][A-Za-z0-9_$]*)$',
  ).firstMatch(text);
  if (typed != null) {
    return RawConstructorParam(
      name: typed.group(2)!,
      declaredType: typed.group(1)!.trim(),
      isNamed: isNamed,
      isRequired: isRequired,
      defaultValue: defaultValue,
    );
  }
  return RawConstructorParam(
    name: text,
    isNamed: isNamed,
    isRequired: isRequired,
    defaultValue: defaultValue,
  );
}

int _findTopLevelChar(String input, String target) {
  final scanner = _DartSourceScanner(input);
  var depth = 0;
  while (!scanner.isAtEnd) {
    if (scanner.isAtStringStart()) {
      scanner.readStringLiteral();
      continue;
    }
    final ch = scanner.peek();
    if ('([{<'.contains(ch)) {
      depth++;
    } else if (')]}>'.contains(ch)) {
      if (depth > 0) depth--;
    } else if (ch == target && depth == 0) {
      if (target == '=' && scanner.peek(1) == '>') {
        scanner.advance(2);
        continue;
      }
      return scanner.pos;
    }
    scanner.advance();
  }
  return -1;
}

RawStoryFunction _parseStoryFunction(_DartSourceScanner cursor) {
  cursor.expect('@Story');
  cursor.skipWhitespaceAndComments();
  if (cursor.peek() != '(') {
    throw MorphixGeneratorException(
      '@Story precisa do componente: @Story(MeuWidget).',
    );
  }
  final args = _splitTopLevel(cursor.readBalancedGroup('(', ')'));
  String? componentClass;
  String? name;
  var defaultDark = false;
  for (final arg in args) {
    final colon = _findTopLevelColon(arg);
    if (colon <= 0) {
      componentClass ??= arg.trim().split('.').last.trim();
      continue;
    }
    final key = arg.substring(0, colon).trim();
    final value = arg.substring(colon + 1).trim();
    if (key == 'name') name = _parseSingleStringExpression(value);
    if (key == 'defaultDark') defaultDark = value == 'true';
  }
  if (componentClass == null || componentClass.isEmpty) {
    throw MorphixGeneratorException(
      '@Story precisa do componente: @Story(MeuWidget).',
    );
  }

  final tokens = <String>[];
  while (!cursor.isAtEnd) {
    cursor.skipWhitespaceAndComments();
    final ch = cursor.peek();
    if (ch == '@') {
      _skipOtherAnnotation(cursor);
      continue;
    }
    if (ch == '<') {
      cursor.readBalancedGroup('<', '>');
      continue;
    }
    if (ch == '(') {
      if (tokens.isEmpty) break;
      final fnName = tokens.last;
      if (fnName.startsWith('_')) {
        throw MorphixGeneratorException(
          'A funcao "$fnName" com @Story e privada. Remova o "_" inicial.',
        );
      }
      final count = _splitTopLevel(cursor.readBalancedGroup('(', ')'))
          .where((p) => !p.trim().startsWith('{') && !p.trim().startsWith('['))
          .length;
      return RawStoryFunction(
        componentClass: componentClass,
        functionName: fnName,
        callKind: count >= 2
            ? MorphixStoryCallKind.withKnobs
            : count == 1
                ? MorphixStoryCallKind.withContext
                : MorphixStoryCallKind.noArgs,
        name: name,
        defaultDark: defaultDark,
      );
    }
    if (_isIdentStart(ch)) {
      final word = cursor.readIdentifier();
      if (word == 'class') {
        throw MorphixGeneratorException(
          '@Story vai em funcoes top-level. Em classes de widget use @Morphix.',
        );
      }
      tokens.add(word);
      continue;
    }
    if (ch == '{' || ch == ';') break;
    cursor.advance();
  }
  throw MorphixGeneratorException(
    'Nenhuma funcao encontrada apos @Story($componentClass).',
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

/// Splits on top-level commas, aware of `()`, `[]`, `{}`, `<>` and strings.
List<String> _splitTopLevel(String raw) {
  final scanner = _DartSourceScanner(raw);
  final result = <String>[];
  final buffer = StringBuffer();
  var depth = 0;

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
    if ('([{<'.contains(ch)) {
      depth++;
    } else if (')]}'.contains(ch) ||
        (ch == '>' && scanner.pos > 0 && raw[scanner.pos - 1] != '=')) {
      if (depth > 0) depth--;
    } else if (ch == ',' && depth == 0) {
      final chunk = buffer.toString().trim();
      if (chunk.isNotEmpty) result.add(chunk);
      buffer.clear();
      scanner.advance();
      continue;
    }
    buffer.write(ch);
    scanner.advance();
  }
  final tail = buffer.toString().trim();
  if (tail.isNotEmpty) result.add(tail);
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
  final items = _splitTopLevel(inner);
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
