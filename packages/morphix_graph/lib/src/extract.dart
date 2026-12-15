/// AST visitor that builds the structural graph of a Dart package.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/diagnostic/diagnostic.dart';
import 'package:crypto/crypto.dart';
import 'package:package_config/package_config.dart';
import 'package:path/path.dart' as p;

import 'model.dart';

/// Raised when the package cannot be analyzed (no pubspec, no
/// `package_config.json`). The CLI exits with [exitInput].
class GraphInputException implements Exception {
  GraphInputException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Analyzes the Dart files under [include] (relative to [rootDir], default
/// `lib`) and returns the graph.
///
/// [rootDir] must be a package with `pubspec.yaml` and a resolved
/// `.dart_tool/package_config.json` (`flutter pub get`). [globals] are
/// declaration names (or ids) reported as global changes besides the theme.
Future<Graph> buildGraph({
  required String rootDir,
  String? workspaceRoot,
  List<String> consumers = const [],
  List<String> include = const ['lib'],
  List<String> globals = const [],
  String sha = '',
  String? sdkPath,
  void Function(String relativePath)? onResolvedFile,
}) async {
  final root = p.normalize(p.absolute(rootDir));
  final workspace = p.normalize(p.absolute(workspaceRoot ?? root));
  if (workspace != root && !p.isWithin(workspace, root)) {
    throw GraphInputException('Package root must be inside the workspace.');
  }
  if (!File(p.join(root, 'pubspec.yaml')).existsSync()) {
    throw GraphInputException('No pubspec.yaml in $root.');
  }
  final physicalRoot = Directory(workspace).resolveSymbolicLinksSync();
  bool contained(String path) {
    final resolved = Directory(path).resolveSymbolicLinksSync();
    return resolved == physicalRoot || p.isWithin(physicalRoot, resolved);
  }

  // A parent config may belong to an unrelated app. Only accept actual
  // members of the resolved workspace, including packages with quoted names.
  final configs = <String, PackageConfig>{};
  Future<String?> packageName(String path) async {
    var dir = path;
    while (true) {
      final file = File(p.join(dir, '.dart_tool', 'package_config.json'));
      if (file.existsSync()) {
        try {
          final config = configs[dir] ??= await loadPackageConfigUri(file.uri);
          final uri = Directory(path).uri;
          final package = config.packageOf(uri);
          return package?.root == uri ? package?.name : null;
        } on FormatException {
          return null;
        } on FileSystemException {
          return null;
        }
      }
      if (dir == workspace) return null;
      dir = p.dirname(dir);
    }
  }

  final dirs = <String>{};
  final packages = <String, String>{};
  final skipped = <String>[];
  for (final path in {
    root,
    ...consumers.map((entry) {
      if (entry.trim().isEmpty ||
          p.isAbsolute(entry) ||
          p.split(entry).contains('..')) {
        throw GraphInputException('Invalid consumer path: $entry');
      }
      return p.normalize(p.join(workspace, entry));
    }),
  }) {
    final module = _relative(path, workspace);
    final spec = File(p.join(path, 'pubspec.yaml'));
    if (Directory(path).existsSync() && !contained(path)) {
      throw GraphInputException('Package outside workspace: $module');
    }
    final folders = path == root && include.isNotEmpty
        ? include
        : const ['lib'];
    final sources = <String>[];
    for (final folder in folders) {
      final dir = p.normalize(p.join(path, folder));
      if ((dir != path && !p.isWithin(path, dir)) ||
          (Directory(dir).existsSync() && !contained(dir))) {
        throw GraphInputException('Invalid source folder: $folder');
      }
      if (Directory(dir).existsSync()) sources.add(dir);
    }
    final name = spec.existsSync() ? await packageName(path) : null;
    if (name == null || packages.containsValue(name) || sources.isEmpty) {
      if (path == root) {
        throw GraphInputException(
          'Check source folders and .dart_tool/package_config.json in $root. Run `flutter pub get` there first.',
        );
      }
      skipped.add(module);
      continue;
    }
    packages[path] = name;
    dirs.addAll(sources);
  }
  final extractor = _Extractor(
    root: root,
    workspace: workspace,
    packages: packages,
    globals: globals.toSet(),
  );
  final collection = AnalysisContextCollection(
    includedPaths: dirs.toList(),
    sdkPath: sdkPath,
  );
  final units = <ResolvedUnitResult>[];
  final seen = <String>{};
  try {
    for (final context in collection.contexts) {
      final files =
          context.contextRoot
              .analyzedFiles()
              .where((f) => f.endsWith('.dart'))
              .where((f) => dirs.any((d) => p.isWithin(d, f)))
              .toList()
            ..sort();
      for (final file in files) {
        if (!seen.add(file)) continue;
        if (!contained(p.dirname(file)) || FileSystemEntity.isLinkSync(file)) {
          extractor.errorFiles.add(file);
          continue;
        }
        final result = await context.currentSession.getResolvedUnit(file);
        if (result is! ResolvedUnitResult) {
          extractor.errorFiles.add(file);
          continue;
        }
        if (result.diagnostics.any((d) => d.severity == Severity.error)) {
          extractor.errorFiles.add(file);
        }
        onResolvedFile?.call(_relative(file, workspace));
        units.add(result);
      }
    }
  } finally {
    await collection.dispose();
  }

  for (final unit in units) {
    extractor.declare(unit);
  }
  for (final unit in units) {
    extractor.link(unit);
  }
  return extractor.finish(sha: sha, skipped: skipped);
}

/// Version of `package:analyzer` this tool runs with, `unknown` if its
/// pubspec cannot be read.
String analyzerVersion() {
  try {
    final uri = Isolate.resolvePackageUriSync(
      Uri.parse('package:analyzer/dart/analysis/results.dart'),
    );
    if (uri == null) return 'unknown';
    var dir = File.fromUri(uri).parent;
    while (!File(p.join(dir.path, 'pubspec.yaml')).existsSync()) {
      if (dir.parent.path == dir.path) return 'unknown';
      dir = dir.parent;
    }
    final m = RegExp(
      r'^version:\s*(\S+)',
      multiLine: true,
    ).firstMatch(File(p.join(dir.path, 'pubspec.yaml')).readAsStringSync());
    return m?.group(1) ?? 'unknown';
  } on Object {
    return 'unknown';
  }
}

/// `DsButton` -> `ds_button`, same rule as `componentIdFromClassName` in
/// `packages/morphix/lib/src/generator/morphix_generator.dart`.
String componentIdFromClassName(String className) {
  final snake = className.trim().replaceAllMapped(
    RegExp(r'([a-z0-9])([A-Z])'),
    (m) => '${m.group(1)}_${m.group(2)}',
  );
  return slugifyIdentifier(snake, fallback: 'component');
}

/// Same rule as `slugifyIdentifier` in the Morphix generator.
String slugifyIdentifier(String input, {String fallback = 'default'}) {
  final lower = input.trim().toLowerCase();
  final replaced = lower.replaceAll(RegExp(r'[^a-z0-9]+'), '_');
  final trimmed = replaced.replaceAll(RegExp(r'^_+|_+$'), '');
  return trimmed.isEmpty ? fallback : trimmed;
}

/// Hash of the tokens from [begin] to [end] (inclusive). Comments are not
/// tokens and whitespace is normalized, so editing them keeps the hash.
String hashTokens(Token begin, Token end) {
  final buf = StringBuffer();
  appendTokens(buf, begin, end);
  return hashText(buf.toString());
}

/// Appends the lexemes from [begin] to [end] (inclusive), space separated.
void appendTokens(StringBuffer buf, Token begin, Token end) {
  Token? t = begin;
  while (t != null && !t.isEof) {
    buf
      ..write(t.lexeme)
      ..write(' ');
    if (identical(t, end)) break;
    final next = t.next;
    if (next == null || identical(next, t)) break;
    t = next;
  }
}

String hashText(String text) =>
    sha256.convert(utf8.encode(text)).toString().substring(0, 16);

/// One top-level declaration found in a unit.
class _Decl {
  _Decl({
    required this.id,
    required this.name,
    required this.kind,
    required this.file,
    required this.hash,
    required this.node,
    this.component,
    this.storyTarget,
    this.stateOf,
  });

  final String id;
  final String name;
  String kind;
  final String file;
  final String hash;

  /// AST visited for references.
  final AstNode node;
  String? component;

  /// Id of the widget an `@Story(Widget)` function shows.
  final String? storyTarget;

  /// Id of the widget a `State<Widget>` class belongs to.
  final String? stateOf;
}

String _relative(String path, String base) =>
    p.posix.joinAll(p.split(p.relative(path, from: base)));

class _Extractor {
  _Extractor({
    required this.root,
    required this.workspace,
    required this.packages,
    required this.globals,
  });

  final String root;
  final String workspace;
  final Map<String, String> packages;
  final errorFiles = <String>{};
  final _libraries = <String, String>{};
  final _primary = <String>{};
  final _usages = <(String, int, String), Map<String, Object?>>{};
  String packageOf(String file) => packages.keys
      .where((dir) => p.isWithin(dir, file))
      .reduce((a, b) => a.length > b.length ? a : b);
  final Set<String> globals;
  final _decls = <String, _Decl>{};
  final _files = <String, GraphNode>{};
  final _edges = <String, GraphEdge>{};
  var _readsTheme = false;

  String _rel(String path) =>
      p.posix.joinAll(p.split(p.relative(path, from: root)));

  String _fileId(ResolvedUnitResult unit) {
    final uri = unit.uri;
    return uri.scheme == 'package' ? '$uri' : _rel(unit.path);
  }

  String _libraryId(LibraryElement library, String fallbackPath) {
    final uri = library.uri;
    return uri.scheme == 'package' ? '$uri' : _rel(fallbackPath);
  }

  /// First pass: one node per file and per top-level declaration.
  void declare(ResolvedUnitResult unit) {
    final file = _rel(unit.path);
    final cu = unit.unit;
    _files[_fileId(unit)] = GraphNode(
      id: _fileId(unit),
      kind: NodeKind.file,
      name: file,
      file: file,
      hash: hashTokens(cu.beginToken, cu.endToken),
    );
    final libId = _libraryId(
      unit.libraryElement,
      unit.libraryElement.firstFragment.source.fullName,
    );

    _libraries[libId] = unit.libraryElement.firstFragment.source.fullName;
    for (final member in cu.declarations) {
      if (member is TopLevelVariableDeclaration) {
        final list = member.variables;
        final first = list.variables.first.beginToken.previous!;
        final prefix = StringBuffer();
        appendTokens(prefix, _start(member), first);
        for (final v in list.variables) {
          final element = v.declaredFragment?.element;
          final name = v.name.lexeme;
          final buf = StringBuffer('$prefix');
          appendTokens(buf, v.beginToken, v.endToken);
          final type = element is TopLevelVariableElement ? element.type : null;
          _add(
            _Decl(
              id: '$libId#$name',
              name: name,
              kind: _isThemeType(type)
                  ? NodeKind.theme
                  : list.isConst
                  ? NodeKind.token
                  : NodeKind.symbol,
              file: file,
              hash: hashText(buf.toString()),
              node: v,
            ),
          );
        }
        continue;
      }
      final element = member.declaredFragment?.element;
      if (element == null) continue;
      final name = _declName(element);
      final decl = _Decl(
        id: '$libId#$name',
        name: name,
        kind: _kindOf(member, element),
        file: file,
        hash: hashTokens(_start(member), member.endToken),
        node: member,
        component: _componentOf(member, element),
        storyTarget: _storyTarget(member),
        stateOf: _stateOf(element),
      );
      _add(decl);
    }
  }

  void _add(_Decl decl) {
    // Same name twice (a part re-declaring, invalid code): keep the first.
    if (packageOf(p.normalize(p.join(root, decl.file))) == root) {
      _primary.add(decl.id);
    }
    _decls.putIfAbsent(decl.id, () => decl);
  }

  /// Second pass: edges from each declaration to what it references.
  void link(ResolvedUnitResult unit) {
    final libId = _libraryId(
      unit.libraryElement,
      unit.libraryElement.firstFragment.source.fullName,
    );
    for (final member in unit.unit.declarations) {
      final nodes = <(String, AstNode)>[];
      if (member is TopLevelVariableDeclaration) {
        for (final v in member.variables.variables) {
          nodes.add(('$libId#${v.name.lexeme}', member));
        }
      } else {
        final element = member.declaredFragment?.element;
        if (element == null) continue;
        nodes.add(('$libId#${_declName(element)}', member));
      }
      for (final (id, node) in nodes) {
        if (!_decls.containsKey(id)) continue;
        final visitor = _RefVisitor(this, id, unit);
        if (node is TopLevelVariableDeclaration && nodes.length > 1) {
          // `const a = 1, b = a;`: visit the type and this variable only.
          node.variables.type?.accept(visitor);
          for (final a in node.metadata) {
            a.accept(visitor);
          }
          node.variables.variables
              .firstWhere((v) => '$libId#${v.name.lexeme}' == id)
              .accept(visitor);
        } else {
          node.accept(visitor);
        }
      }
    }
  }

  /// Id of the graph node for a referenced [element], null when it is not
  /// a top-level declaration of the analyzed files.
  String? nodeIdOf(Element? element, String file) {
    final top = _topLevel(element);
    if (top == null) return null;
    final library = top.library;
    if (library == null) return null;
    final uri = library.uri;
    final libId = uri.scheme == 'package'
        ? '$uri'
        : _rel(library.firstFragment.source.fullName);
    if (_libraries.containsKey(libId) &&
        _libraries[libId] != library.firstFragment.source.fullName) {
      errorFiles.add(file);
      return null;
    }
    final id = '$libId#${_declName(top)}';
    return _decls.containsKey(id) ? id : null;
  }

  void addEdge(String from, String to, String kind, {bool uncertain = false}) {
    if (from == to) return;
    final edge = GraphEdge(
      from: from,
      to: to,
      kind: kind,
      uncertain: uncertain,
    );
    final prev = _edges[edge.key];
    // Certain wins: one certain reference is enough.
    if (prev == null || (prev.uncertain && !uncertain)) _edges[edge.key] = edge;
  }

  void readsTheme(String from) {
    _readsTheme = true;
    addEdge(from, ambientThemeId, EdgeKind.theme);
  }

  String edgeKindTo(String to) => switch (_decls[to]?.kind) {
    NodeKind.token => EdgeKind.token,
    NodeKind.theme => EdgeKind.theme,
    _ => EdgeKind.uses,
  };

  Graph finish({required String sha, required List<String> skipped}) {
    // Components of State classes and stories come from their widget.
    for (final d in _decls.values) {
      final owner = d.stateOf ?? d.storyTarget;
      if (d.component == null && owner != null) {
        d.component = _decls[owner]?.component;
      }
    }
    final themeIds = [
      for (final d in _decls.values)
        if (_primary.contains(d.id) && d.kind == NodeKind.theme) d.id,
    ];
    final nodes = <GraphNode>[
      ..._files.values,
      for (final d in _decls.values)
        GraphNode(
          id: d.id,
          kind: d.kind,
          name: d.name,
          file: d.file,
          component: _primary.contains(d.id) ? d.component : null,
          hash: d.hash,
          global:
              _primary.contains(d.id) &&
              (d.kind == NodeKind.theme || _isGlobalName(d.id, d.name)),
        ),
    ];
    if (_readsTheme || themeIds.isNotEmpty) {
      nodes.add(
        GraphNode(
          id: ambientThemeId,
          kind: NodeKind.theme,
          name: 'Theme.of(context)',
          hash: hashText(themeIds.join(',')),
          global: true,
        ),
      );
      for (final id in themeIds) {
        addEdge(ambientThemeId, id, EdgeKind.theme);
      }
    }
    nodes.sort((a, b) => a.id.compareTo(b.id));
    final edges = _edges.values.toList()
      ..sort((a, b) {
        final c = a.from.compareTo(b.from);
        if (c != 0) return c;
        final d = a.to.compareTo(b.to);
        return d != 0 ? d : a.kind.compareTo(b.kind);
      });
    return Graph(
      sha: sha,
      analyzer: analyzerVersion(),
      package: packages[root]!,
      errors: errorFiles.length,
      analyzedPackages:
          packages.keys.map((dir) => _relative(dir, workspace)).toList()
            ..sort(),
      skippedPackages: skipped..sort(),
      deprecatedUsages: _usages.values.toList(),
      nodes: nodes,
      edges: edges,
    );
  }

  bool _isGlobalName(String id, String name) =>
      globals.contains(name) ||
      globals.contains(id) ||
      globals.any((g) => g.contains('#') && id.endsWith(g));

  String _kindOf(CompilationUnitMember member, Element element) {
    if (_hasAnnotation(member, 'MorphixTheme')) return NodeKind.theme;
    if (element is ClassElement) {
      if (_isWidget(element) || _hasAnnotation(member, 'Morphix')) {
        return NodeKind.widget;
      }
      if (_buildsTheme(element)) return NodeKind.theme;
      if (member is ClassDeclaration && _isTokenClass(member)) {
        return NodeKind.token;
      }
      return NodeKind.symbol;
    }
    if (element is TopLevelFunctionElement) {
      if (_hasAnnotation(member, 'Story') ||
          _hasAnnotation(member, 'Preview')) {
        return NodeKind.story;
      }
      if (_isThemeType(element.returnType)) return NodeKind.theme;
    }
    return NodeKind.symbol;
  }

  String? _componentOf(CompilationUnitMember member, Element element) {
    if (element is! ClassElement) return null;
    final morphix = _annotation(member, 'Morphix');
    if (morphix != null) {
      for (final arg in morphix.arguments?.arguments ?? const <Argument>[]) {
        final value = arg.argumentExpression;
        if (arg is NamedArgument &&
            arg.name.lexeme == 'id' &&
            value is SimpleStringLiteral &&
            value.value.trim().isNotEmpty) {
          return slugifyIdentifier(value.value);
        }
      }
      return componentIdFromClassName(element.name ?? '');
    }
    if (_isWidget(element) && !element.isPrivate) {
      return componentIdFromClassName(element.name ?? '');
    }
    return null;
  }

  String? _storyTarget(CompilationUnitMember member) {
    final story = _annotation(member, 'Story');
    final args = story?.arguments?.arguments ?? const <Argument>[];
    if (args.isEmpty || args.first is NamedArgument) return null;
    final first = args.first.argumentExpression;
    if (first is TypeLiteral) return nodeIdOfDeclared(first.type.element);
    if (first is Identifier) return nodeIdOfDeclared(first.element);
    return null;
  }

  String? _stateOf(Element element) {
    if (element is! ClassElement) return null;
    for (final t in element.allSupertypes) {
      if (t.element.name == 'State' &&
          _isFlutter(t.element) &&
          t.typeArguments.isNotEmpty) {
        final arg = t.typeArguments.first;
        if (arg is InterfaceType) return nodeIdOfDeclared(arg.element);
      }
    }
    return null;
  }

  /// Like [nodeIdOf], but usable during [declare] (the target may not be
  /// declared yet).
  String? nodeIdOfDeclared(Element? element) {
    final top = _topLevel(element);
    final library = top?.library;
    if (top == null || library == null) return null;
    final uri = library.uri;
    final libId = uri.scheme == 'package'
        ? '$uri'
        : _rel(library.firstFragment.source.fullName);
    return '$libId#${_declName(top)}';
  }
}

/// Start of a declaration for hashing: its annotations (they change stories
/// and args), never its doc comment.
Token _start(AnnotatedNode node) => node.metadata.isEmpty
    ? node.firstTokenAfterCommentAndMetadata
    : node.metadata.first.beginToken;

Annotation? _annotation(AnnotatedNode node, String name) {
  for (final a in node.metadata) {
    final n = a.name.name;
    if (n == name || n.endsWith('.$name')) return a;
  }
  return null;
}

bool _hasAnnotation(AnnotatedNode node, String name) =>
    _annotation(node, name) != null;

bool _isFlutter(Element element) =>
    element.library?.uri.toString().startsWith('package:flutter/') ?? false;

bool _isWidget(ClassElement element) => element.allSupertypes.any(
  (t) => t.element.name == 'Widget' && _isFlutter(t.element),
);

bool _isThemeType(DartType? type) {
  if (type is! InterfaceType) return false;
  final name = type.element.name;
  return (name == 'ThemeData' || name == 'CupertinoThemeData') &&
      _isFlutter(type.element);
}

/// A class with a static method or getter returning `ThemeData`
/// (`DsTheme.light()`).
bool _buildsTheme(ClassElement element) =>
    element.methods.any((m) => m.isStatic && _isThemeType(m.returnType)) ||
    element.getters.any((g) => g.isStatic && _isThemeType(g.returnType));

/// Only static fields (at least one `static const`), static getters and
/// constructors: `abstract final class DsSpacing { static const sm = 8; }`.
bool _isTokenClass(ClassDeclaration node) {
  var constants = 0;
  for (final m in node.body.members) {
    switch (m) {
      case ConstructorDeclaration():
        continue;
      case FieldDeclaration(:final isStatic, :final fields):
        if (!isStatic) return false;
        if (fields.isConst) constants++;
      case MethodDeclaration(:final isStatic, :final isGetter):
        if (!isStatic || !isGetter) return false;
      default:
        return false;
    }
  }
  return constants > 0;
}

String _declName(Element element) {
  final name = element.name;
  if (name != null && name.isNotEmpty) return name;
  if (element is ExtensionElement) {
    return 'extension on ${element.extendedType.getDisplayString()}';
  }
  return '<unnamed>';
}

/// The top-level declaration that owns [element]: the class of a member,
/// the variable of a synthetic getter, the element itself when top-level.
Element? _topLevel(Element? element) {
  if (element == null) return null;
  var cur = element.baseElement;
  if (cur is PropertyAccessorElement) cur = cur.variable.baseElement;
  while (true) {
    final parent = cur.enclosingElement;
    if (parent == null) return null;
    if (parent is LibraryElement) return cur;
    cur = parent.baseElement;
  }
}

class _RefVisitor extends RecursiveAstVisitor<void> {
  _RefVisitor(this.x, this.from, this.unit);
  final ResolvedUnitResult unit;

  final _Extractor x;
  final String from;

  void _ref(Element? element, AstNode node, {bool typeLiteral = false}) {
    if (element == null) return;
    if (_isThemeRead(element)) {
      x.readsTheme(from);
      return;
    }
    final to = x.nodeIdOf(element, unit.path);
    if (to == null) return;
    if (x._primary.contains(to) &&
        (element.metadata.hasDeprecated ||
            element is PropertyAccessorElement &&
                element.variable.metadata.hasDeprecated)) {
      final offset = switch (node) {
        ConstructorName() => node.name?.offset ?? node.type.name.offset,
        NamedType() => node.name.offset,
        _ => node.offset,
      };
      final owner = x._decls[to]!.name;
      final name = element.displayName;
      final symbol = element is ConstructorElement
          ? (element.name == 'new' ? owner : '$owner.${element.name}')
          : element.enclosingElement is LibraryElement
          ? owner
          : '$owner.$name';
      final location = unit.lineInfo.getLocation(offset);
      final dir = x.packageOf(unit.path);
      x._usages[(unit.path, offset, to)] = {
        'from': from,
        'to': to,
        'symbol': symbol,
        'package': x.packages[dir],
        'module': _relative(dir, x.workspace),
        'file': _relative(unit.path, x.workspace),
        'line': location.lineNumber,
        'column': location.columnNumber,
      };
    }
    final kind = _inHeritage(node) ? EdgeKind.extendsKind : x.edgeKindTo(to);
    x.addEdge(from, to, kind, uncertain: typeLiteral);
  }

  // `/// See [DsButton].` resolves the reference but is not a dependency.
  @override
  void visitComment(Comment node) {}

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    _ref(node.element, node);
    super.visitSimpleIdentifier(node);
  }

  @override
  void visitNamedType(NamedType node) {
    // A bare `DsButton` used as a value (`Type`): the widget is picked at
    // runtime, so the edge is uncertain.
    _ref(node.element, node, typeLiteral: node.parent is TypeLiteral);
    super.visitNamedType(node);
  }

  @override
  void visitConstructorName(ConstructorName node) {
    _ref(node.element, node);
    super.visitConstructorName(node);
  }
}

/// `Theme.of(context)`, `Theme.maybeOf`, `CupertinoTheme.of`...
bool _isThemeRead(Element element) {
  final owner = element.enclosingElement;
  if (owner is! InterfaceElement || !_isFlutter(owner)) return false;
  if (owner.name != 'Theme' && owner.name != 'CupertinoTheme') return false;
  return element is ExecutableElement && element.isStatic;
}

/// Whether [node] is in the `extends`/`with`/`implements`/`on` clause of
/// the declaration (and not in a nested body).
bool _inHeritage(AstNode node) {
  final scope = node.thisOrAncestorMatching(
    (n) =>
        n is ExtendsClause ||
        n is WithClause ||
        n is ImplementsClause ||
        n is MixinOnClause ||
        n is FunctionBody ||
        n is ClassBody,
  );
  return scope != null && scope is! FunctionBody && scope is! ClassBody;
}
