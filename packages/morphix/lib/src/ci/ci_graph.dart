/// Runs `morphix_graph` isolated from the team's app and turns its result
/// into the impact axis of the PR review (docs/plans/impact-graph.md).
///
/// `package:morphix` never depends on `morphix_graph` (it brings
/// `package:analyzer`): the tool lives in its own pubspec under
/// [graphToolRelativePath] and runs there with `dart run`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../generator/morphix_hidden_catalog.dart';
import 'ci_assets.dart';
import 'ci_cross.dart';
import 'ci_errors.dart';
import 'ci_impact.dart';
import 'ci_process.dart';
import 'ci_review.dart';

/// Folder of the isolated tool, relative to the repository root.
const graphToolRelativePath = '.dart_tool/morphix/graph';

/// Folder of the published graph inside a preview site.
const graphDirName = 'morphix-graph';

/// File name of the published graph.
const graphFileName = 'graph.json';

/// File name of the published impact (output of `morphix_graph impact`,
/// unfiltered), read by `morphix_mcp` next to [graphFileName].
const impactFileName = 'impact.json';

/// Path of the impact file published with the preview of [headDir], read by
/// `morphix_mcp`.
String publishedImpactPath(String headDir) =>
    '$headDir/$graphDirName/$impactFileName';

const _maxCacheFiles = 10;
const _minGraphDartMinor = 11;
const _graphDartEnvironment = 'MORPHIX_TOOL_DART';

typedef GraphDart = ({String executable, String version});

/// Selects the SDK for the isolated tool. The app still uses Flutter on PATH.
GraphDart resolveGraphDart({Map<String, String>? environment}) {
  final override = (environment ?? Platform.environment)[_graphDartEnvironment];
  final executable = override == null || override.isEmpty ? 'dart' : override;
  MorphixCiError unavailable(String reason) => MorphixCiError.of(
    MorphixCiCode.graphFailed,
    detail:
        '$reason Set $_graphDartEnvironment to the absolute path of '
        'a Dart SDK executable (3.$_minGraphDartMinor.0 or newer, below 4.0).',
  );
  if (override != null && override.isNotEmpty && !File(override).isAbsolute) {
    throw unavailable('$_graphDartEnvironment is a relative path.');
  }

  final ProcessResult result;
  try {
    result = Process.runSync(
      executable,
      ['--version'],
      environment: childProcessEnvironment(null),
      runInShell: Platform.isWindows,
    );
  } on ProcessException {
    throw unavailable('Could not run "$executable".');
  }
  final match = RegExp(
    r'Dart SDK version: ((\d+)\.(\d+)\.\S+)',
  ).firstMatch('${result.stdout}\n${result.stderr}');
  if (result.exitCode != 0 || match == null) {
    throw unavailable('Could not read the Dart SDK version of "$executable".');
  }
  final version = match[1]!;
  if (match[2] != '3' || int.parse(match[3]!) < _minGraphDartMinor) {
    throw unavailable('"$executable" reports Dart $version.');
  }
  return (executable: executable, version: version);
}

/// Re-resolve if the tool was last prepared by another Dart SDK.
bool graphToolNeedsPubGet(String toolDir, GraphDart dart) {
  final file = File('$toolDir/.dart_tool/package_config.json');
  if (!file.existsSync()) return true;
  try {
    final config = jsonDecode(file.readAsStringSync());
    return config is! Map || config['generatorVersion'] != dart.version;
  } on FormatException {
    return true;
  }
}

/// `pubspec.yaml` of the isolated tool package. With [localPath] the tool
/// comes from a checkout of the Morphix repository; otherwise from git at
/// [ref].
String renderGraphToolPubspec({String? localPath, String ref = 'main'}) {
  final b = StringBuffer()
    ..writeln('name: morphix_graph_tool')
    ..writeln('description: Runs morphix_graph isolated from the app.')
    ..writeln('publish_to: none')
    ..writeln('version: 0.0.0')
    ..writeln()
    ..writeln('environment:')
    ..writeln("  sdk: '>=3.$_minGraphDartMinor.0 <4.0.0'")
    ..writeln()
    ..writeln('dependencies:')
    ..writeln('  morphix_graph:');
  if (localPath != null) {
    b.writeln('    path: ${jsonEncode(localPath)}');
  } else {
    b
      ..writeln('    git:')
      ..writeln('      url: $morphixRepoUrl')
      ..writeln('      path: packages/morphix_graph')
      ..writeln('      ref: $ref');
  }
  return b.toString();
}

/// The prepared isolated tool package.
class GraphTool {
  const GraphTool(this.dir, {required this.dart, this.localPath});

  /// Absolute folder with the tool `pubspec.yaml`.
  final String dir;
  final GraphDart dart;

  /// Checkout of `morphix_graph` the tool depends on by path, or null when
  /// it comes from git.
  final String? localPath;
}

/// Writes the tool pubspec under [rootDir] and resolves it with
/// `dart pub get` when it changed.
Future<GraphTool> prepareGraphTool({
  required String rootDir,
  String? ref,
}) async {
  final dart = resolveGraphDart();
  final dir = Directory('$rootDir/$graphToolRelativePath').absolute;
  String? localPath;
  final morphixRoot = resolveMorphixPackageRoot();
  if (morphixRoot != null) {
    final sibling = Directory('$morphixRoot/../morphix_graph');
    if (File('${sibling.path}/pubspec.yaml').existsSync()) {
      localPath = sibling.resolveSymbolicLinksSync().replaceAll('\\', '/');
    }
  }
  final pubspec = renderGraphToolPubspec(
    localPath: localPath,
    ref: ref ?? 'main',
  );
  final file = File('${dir.path}/pubspec.yaml');
  final changed = !file.existsSync() || file.readAsStringSync() != pubspec;
  dir.createSync(recursive: true);
  if (changed) file.writeAsStringSync(pubspec);
  if (changed || graphToolNeedsPubGet(dir.path, dart)) {
    await runStreaming(
      dart.executable,
      ['pub', 'get'],
      workingDirectory: dir.path,
      failCode: MorphixCiCode.graphFailed,
    );
  }
  return GraphTool(dir.path, dart: dart, localPath: localPath);
}

/// A rebuilt Base lives in a fresh Git worktree, without the dependencies
/// resolved by the workflow for Head. Keep missing consumers visible as skipped.
Future<void> resolveBaseConsumers(
    String workspace, List<String> consumers) async {
  if (consumers.isEmpty) return;
  final root = Directory(workspace).resolveSymbolicLinksSync();
  for (final consumer in consumers.toSet()) {
    final dir = p.normalize(p.join(root, consumer));
    final spec = File(p.join(dir, 'pubspec.yaml'));
    if (!p.isWithin(root, dir) || !spec.existsSync()) continue;
    try {
      if (spec.resolveSymbolicLinksSync() != spec.path ||
          File(p.join(dir, '.dart_tool', 'package_config.json')).existsSync()) {
        continue;
      }
      await runStreaming(
        'flutter',
        ['pub', 'get'],
        workingDirectory: dir,
        failCode: MorphixCiCode.graphFailed,
        timeout: const Duration(minutes: 2),
      );
    } on Object catch (e) {
      logWarn('Could not resolve Base consumer $consumer: $e');
    }
  }
}

/// Builds the structural graph of the package at [packageRoot] into
/// [outFile], reusing a cached graph when nothing that feeds it changed.
Future<void> buildStructuralGraph(
  GraphTool tool, {
  required String packageRoot,
  required String workspaceRoot,
  required String sha,
  required List<String> globals,
  List<String> consumers = const [],
  required String outFile,
}) async {
  final watch = Stopwatch()..start();
  final root = Directory(packageRoot).absolute.path;
  final out = File(outFile).absolute;
  out.parent.createSync(recursive: true);

  if (!File('$root/.dart_tool/package_config.json').existsSync()) {
    requireCommand('flutter', why: 'needed to resolve the app dependencies');
    await runStreaming(
      'flutter',
      ['pub', 'get'],
      workingDirectory: root,
      failCode: MorphixCiCode.graphFailed,
    );
  }

  final cacheDir = Directory('${tool.dir}/cache');
  final key = consumers.isEmpty
      ? graphCacheKey(
          toolDir: tool.dir,
          packageRoot: root,
          globals: globals,
          toolSourcesDir: tool.localPath,
          toolDartVersion: tool.dart.version,
        )
      : null;
  final cached = key == null ? null : File('${cacheDir.path}/$key.json');
  if (cached != null && cached.existsSync()) {
    try {
      final json = jsonDecode(cached.readAsStringSync());
      if (json is Map<String, Object?>) {
        out.writeAsStringSync(
          const JsonEncoder.withIndent('  ').convert({...json, 'sha': sha}),
        );
        cached.setLastModifiedSync(DateTime.now());
        logInfo('Graph cache hit (${watch.elapsedMilliseconds} ms).');
        return;
      }
    } on FormatException {
      deleteIfExists(cached.path);
    }
  }

  await runStreaming(
    tool.dart.executable,
    [
      'run',
      'morphix_graph:morphix_graph',
      'build',
      '--root',
      root,
      '--workspace-root',
      Directory(workspaceRoot).absolute.path,
      '--sha',
      sha,
      for (final g in globals) ...['--global', g],
      for (final consumer in consumers) ...['--consumer', consumer],
      '--out',
      out.path,
    ],
    workingDirectory: tool.dir,
    failCode: MorphixCiCode.graphFailed,
  );
  if (cached != null) {
    cacheDir.createSync(recursive: true);
    out.copySync(cached.path);
    _pruneCache(cacheDir);
  }
  logInfo('Graph built in ${watch.elapsedMilliseconds} ms.');
}

/// Attach catalog IDs after cache lookup. The analyzer owns the edges and
/// the generator owns the IDs, including suffixes for name collisions.
void bindCatalogPreviews(File graphFile) {
  final site = graphFile.parent.parent;
  final manifest = File('${site.path}/morphix_manifest.json');
  if (!manifest.existsSync()) return;
  final catalog = jsonDecode(manifest.readAsStringSync());
  final ids = <String, String>{};
  for (final item in catalog['components'] as List) {
    final symbol = item['previewSymbol'];
    if (symbol is String) ids[symbol] = item['id'] as String;
  }
  if (ids.isEmpty) return;

  final graph = jsonDecode(graphFile.readAsStringSync());
  for (final node in graph['nodes'] as List) {
    final id = ids[node['id']];
    if (id != null) node['component'] = id;
  }
  graphFile
      .writeAsStringSync(const JsonEncoder.withIndent('  ').convert(graph));
}

void _pruneCache(Directory dir) {
  final files = [
    for (final e in dir.listSync())
      if (e is File && e.path.endsWith('.json')) e,
  ]..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
  for (final old in files.skip(_maxCacheFiles)) {
    old.deleteSync();
  }
}

/// Cache key of a graph: FNV-1a 64 bits over the Dart version, the tool
/// pubspec and lock, the package lock, [globals], every `.dart` file of
/// `<packageRoot>/lib` and, when the tool is a local checkout
/// ([toolSourcesDir]), its `pubspec.yaml` and `lib/**/*.dart` (relative path
/// and bytes). The commit sha is not part of it.
String graphCacheKey({
  required String toolDir,
  required String packageRoot,
  required List<String> globals,
  String? toolSourcesDir,
  String? toolDartVersion,
}) {
  final hash = _Fnv64();
  void addFile(String path, String label) {
    final f = File(path);
    hash
      ..addString(label)
      ..addBytes(f.existsSync() ? f.readAsBytesSync() : const []);
  }

  hash.addString('dart:${toolDartVersion ?? Platform.version}');
  addFile('$toolDir/pubspec.yaml', 'tool/pubspec.yaml');
  addFile('$toolDir/pubspec.lock', 'tool/pubspec.lock');
  addFile('$packageRoot/pubspec.lock', 'package/pubspec.lock');
  for (final g in globals) {
    hash.addString('global:$g');
  }
  void addDartFiles(String base, String label) {
    final lib = Directory('$base/lib');
    if (!lib.existsSync()) return;
    final root = lib.absolute.path.replaceAll('\\', '/');
    final files = [
      for (final e in lib.listSync(recursive: true, followLinks: false))
        if (e is File && e.path.endsWith('.dart'))
          e.absolute.path.replaceAll('\\', '/'),
    ]..sort();
    for (final path in files) {
      addFile(path, '$label${path.substring(root.length)}');
    }
  }

  addDartFiles(packageRoot, 'lib');
  if (toolSourcesDir != null) {
    addFile('$toolSourcesDir/pubspec.yaml', 'graph/pubspec.yaml');
    addDartFiles(toolSourcesDir, 'graph');
  }
  return hash.hex;
}

class _Fnv64 {
  static const _prime = 0x100000001b3;
  int _h = 0xcbf29ce484222325;

  void addBytes(List<int> bytes) {
    for (final b in bytes) {
      _h = (_h ^ b) * _prime;
    }
    // Separator so that file boundaries matter.
    _h = (_h ^ 0xff) * _prime;
  }

  void addString(String s) => addBytes(utf8.encode(s));

  String get hex => _h.toUnsigned(64).toRadixString(16).padLeft(16, '0');
}

/// Runs `morphix_graph impact` and parses its result. [changedFiles] are
/// relative to the analyzed package; null means a full hash diff of
/// [headGraph] against [baseGraph].
Future<GraphImpact> computeGraphImpact(
  GraphTool tool, {
  required String headGraph,
  String? baseGraph,
  List<String>? changedFiles,
  required int maxDepth,
  required List<String> globals,
  required String outFile,
}) async {
  final out = File(outFile).absolute;
  out.parent.createSync(recursive: true);
  File? changedList;
  if (changedFiles != null) {
    changedList = File('${out.path}.changed.txt')
      ..writeAsStringSync(changedFiles.join('\n'));
  }
  try {
    await runStreaming(
      tool.dart.executable,
      [
        'run',
        'morphix_graph:morphix_graph',
        'impact',
        '--head',
        File(headGraph).absolute.path,
        if (baseGraph != null) ...['--base', File(baseGraph).absolute.path],
        if (changedList != null) ...['--changed-from', changedList.path],
        '--max-depth',
        '$maxDepth',
        for (final g in globals) ...['--global', g],
        '--out',
        out.path,
      ],
      workingDirectory: tool.dir,
      failCode: MorphixCiCode.graphFailed,
    );
    try {
      return GraphImpact.fromJson(jsonDecode(out.readAsStringSync()));
    } on FormatException catch (e) {
      throw MorphixCiError.of(
        MorphixCiCode.graphFailed,
        detail: 'Invalid impact result: ${e.message}',
      );
    }
  } finally {
    if (changedList != null && changedList.existsSync()) {
      changedList.deleteSync();
    }
  }
}

/// Converts [repoPaths] (relative to the repository root, as
/// `gitChangedFiles` returns them) into paths relative to [packageRoot],
/// with `/`. Paths outside the package are dropped.
List<String> packageRelativePaths(
  List<String> repoPaths, {
  required String repoRoot,
  required String packageRoot,
}) {
  final repo = _normalize(repoRoot);
  final pkg = _normalize(packageRoot);
  final prefix = pkg == repo
      ? ''
      : pkg.startsWith('$repo/')
      ? '${pkg.substring(repo.length + 1)}/'
      : null;
  if (prefix == null) return const [];
  return [
    for (final p in repoPaths)
      if (p.replaceAll('\\', '/') case final path when path.startsWith(prefix))
        path.substring(prefix.length),
  ];
}

String _normalize(String path) {
  final dir = Directory(path);
  final real = dir.existsSync() ? dir.resolveSymbolicLinksSync() : path;
  return real.replaceAll('\\', '/').replaceAll(RegExp(r'/+$'), '');
}

/// The `axes.impact` summary of `morphix-review.json`. With [cross] (G2)
/// it also counts, over the impact set, the components whose pixels
/// changed (`visuallyConfirmed`), did not change (`visuallySame`) or were
/// not compared (`unverified`), and the changes without a graph edge
/// (`unexpected`).
ReviewAxis impactReviewAxis(GraphImpact impact, {ImpactCross? cross}) =>
    ReviewAxis(
      enabled: true,
      data: {
        'changed': impact.changed.length,
        'dependents': impact.dependentComponents.length,
        'global': impact.hasGlobal,
        'baseAvailable': impact.baseAvailable,
        if (cross != null) ...{
          'visuallyConfirmed': cross.count(ImpactVisuals.changed),
          'visuallySame': cross.count(ImpactVisuals.same),
          'unverified': cross.count(ImpactVisuals.unverified),
          'unexpected': cross.count(ImpactVisuals.unexpected),
        },
      },
    );

/// The `components.<id>.impact` sub-objects of `morphix-review.json`. A
/// `changed` component also lists the components that depend on it. With
/// [cross] (G2) each one gets `visual`, global readers missing from
/// `components` get a `global` entry, and every change without a graph
/// edge gets `{role: none, visual: unexpected}`.
Map<String, Map<String, Object?>> impactReviewComponents(
  GraphImpact impact, {
  ImpactCross? cross,
}) {
  final out = <String, Map<String, Object?>>{
    for (final e in impact.components.entries)
      e.key: {
        ...e.value.toReviewJson(),
        if (e.value.role == ImpactRoles.changed)
          'dependents': [
            for (final o in impact.components.entries)
              if (o.key != e.key && o.value.via.contains(e.key)) o.key,
          ]..sort(),
      },
  };
  if (cross == null) return out;
  for (final e in cross.visual.entries) {
    final entry = out[e.key] ??= e.value == ImpactVisuals.unexpected
        ? const ImpactComponent(role: ImpactRoles.none).toReviewJson()
        : ImpactComponent(
            role: ImpactRoles.global,
            via: [
              for (final g in impact.globals)
                if (g.components.contains(e.key)) g.name,
            ],
          ).toReviewJson();
    entry['visual'] = e.value;
  }
  return out;
}
