import 'dart:convert';
import 'dart:io';

import '../generator/morphix_generator.dart';
import '../generator/morphix_hidden_catalog.dart';
import 'ci_config.dart';
import 'ci_errors.dart';
import 'ci_process.dart';
import 'ci_scopes.dart';

/// Information stamped into `morphix_manifest.json` so the Studio can show
/// which commit a preview came from.
class BuildStamp {
  const BuildStamp({
    required this.branch,
    required this.branchSlug,
    required this.sha,
  });

  final String branch;
  final String branchSlug;
  final String sha;

  String get shortSha => sha.length > 12 ? sha.substring(0, 12) : sha;
}

/// Generates the catalog app of the checkout at [rootDir] (default: the
/// config root) under `.dart_tool/morphix/catalog` and returns its path.
String prepareCatalog(MorphixCiConfig config, {String? rootDir}) {
  final root = rootDir ?? config.rootDir;
  final checkoutConfig = catalogConfigForRoot(config, root);
  logStep(
    'Generating the catalog from ${checkoutConfig.widgetsDirs.join(', ')}',
  );
  try {
    final hidden = materializeHiddenCatalog(
      rootDir: root,
      widgetsDirs: checkoutConfig.widgetsDirs,
      title: checkoutConfig.title,
      morphixPackageRoot: _morphixPackageRootAt(root),
    );
    logInfo('${hidden.result.components.length} component(s) found.');
    for (final suggestion in hidden.result.pageSuggestions) {
      logWarn('${suggestion.className} em ${suggestion.file} parece uma tela. '
          'Considere usar @MorphixPage.');
    }
    return hidden.dir.path;
  } on MorphixGeneratorException catch (e) {
    throw MorphixCiError.of(
      MorphixCiCode.catalogGenerationFailed,
      detail: e.message,
    );
  }
}

/// Reads the catalog settings from the checkout being built when it has its
/// own `morphix.yaml`. A local Base worktree must use its historical paths and
/// title instead of the Head checkout's configuration.
MorphixCiConfig catalogConfigForRoot(MorphixCiConfig config, String root) {
  if (root == config.rootDir) return config;
  final path = '$root/morphix.yaml';
  return File(path).existsSync() ? MorphixCiConfig.load(path) : config;
}

String? _morphixPackageRootAt(String root) {
  final packageRoot = '$root/packages/morphix';
  return File('$packageRoot/pubspec.yaml').existsSync() ? packageRoot : null;
}

/// Builds the catalog app at [catalogPath] for the web and prepares the
/// output for hosting under [baseHref]. Returns the ready-to-host build.
Future<Directory> buildCatalogWeb({
  required String catalogPath,
  required String baseHref,
  required BuildStamp stamp,
  required bool restrictedEnvironment,
}) async {
  final catalog = Directory(catalogPath);
  logStep('Resolving catalog dependencies');
  await runStreaming('flutter', ['pub', 'get'], workingDirectory: catalog.path);

  final invalid = await _findInvalidStories(catalog);

  logStep('Building catalog for the web ($baseHref)');
  final buildArgs = <String>[
    'build',
    'web',
    '--release',
    '--pwa-strategy=none',
    '--base-href',
    baseHref,
    if (restrictedEnvironment ||
        Platform.environment['MORPHIX_NO_WEB_RESOURCES_CDN']?.toLowerCase() ==
            'true')
      '--no-web-resources-cdn',
  ];
  await runStreaming('flutter', buildArgs, workingDirectory: catalog.path);

  final out = Directory('$catalogPath/build/web');
  stampBuild(out, stamp);
  _dropInvalidStories(out, invalid);
  return out;
}

/// Builds every story once in debug mode (where `assert`s run) and returns
/// the ones whose constructor failed an `assert`. The web build is a release
/// build, so it cannot tell. A failure of the check itself is not fatal.
Future<List<Map<String, Object?>>> _findInvalidStories(
  Directory catalog,
) async {
  final report = File('${catalog.path}/$invalidStoriesReportPath');
  if (report.existsSync()) report.deleteSync();
  logStep('Checking that every story satisfies its asserts');
  try {
    await runStreaming('flutter', [
      'test',
      'test/$storiesCheckTestName',
    ], workingDirectory: catalog.path);
    if (!report.existsSync()) return const [];
    final decoded = jsonDecode(report.readAsStringSync());
    return [
      for (final item in decoded as List)
        Map<String, Object?>.from(item as Map),
    ];
  } on Object catch (e) {
    logWarn('Assert check skipped: $e');
    return const [];
  }
}

/// Removes the stories that fail an `assert` from the built manifest, so the
/// Studio and the pixel diff skip them, and lists them under
/// `invalidStories` for the PR comment.
void _dropInvalidStories(Directory webDir, List<Map<String, Object?>> invalid) {
  if (invalid.isEmpty) return;
  final file = File('${webDir.path}/morphix_manifest.json');
  if (!file.existsSync()) return;
  final manifest = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
  for (final component in (manifest['components'] as List? ?? const [])) {
    final c = component as Map<String, Object?>;
    final bad = {
      for (final i in invalid)
        if (i['component'] == c['id']) i['story'],
    };
    if (bad.isEmpty) continue;
    final stories = (c['stories'] as List).cast<Map<String, Object?>>();
    final kept = [
      for (final s in stories)
        if (!bad.contains(s['id'])) s,
    ];
    // Keep one story so the component still renders.
    if (kept.isNotEmpty) c['stories'] = kept;
  }
  manifest['invalidStories'] = invalid;
  file.writeAsStringSync(
    '${const JsonEncoder.withIndent('  ').convert(manifest)}\n',
  );
  for (final i in invalid) {
    logWarn(
      '${MorphixCiCode.invalidStories.code}: ${i['component']}/${i['story']} '
      'fails an assert: ${i['message']}',
    );
  }
}

/// Adds cache-busting, build metadata and per-component redirect pages to
/// a Flutter web build.
void stampBuild(Directory webDir, BuildStamp stamp) {
  final version = stamp.shortSha;
  final index = File('${webDir.path}/index.html');
  if (index.existsSync()) {
    index.writeAsStringSync(
      index.readAsStringSync().replaceAll(
        RegExp(r'flutter_bootstrap\.js(?!\?)'),
        'flutter_bootstrap.js?v=$version',
      ),
    );
  }
  final bootstrap = File('${webDir.path}/flutter_bootstrap.js');
  if (bootstrap.existsSync()) {
    bootstrap.writeAsStringSync(
      bootstrap.readAsStringSync().replaceAll(
        RegExp(r'main\.dart\.js(?!\?)'),
        'main.dart.js?v=$version',
      ),
    );
  }

  final manifestFile = File('${webDir.path}/morphix_manifest.json');
  if (!manifestFile.existsSync()) return;
  final manifest =
      jsonDecode(manifestFile.readAsStringSync()) as Map<String, Object?>;
  final sites = readCiTeamSites(Platform.environment);
  manifest['build'] = {
    if (sites.isNotEmpty) 'teamSites': sites,
    if (ciScope.isNotEmpty) 'teamScope': ciScope,
    'branch': stamp.branch,
    'branchSlug': stamp.branchSlug,
    'sha': stamp.sha,
    'shortSha': version,
    'builtAt': '${DateTime.now().toUtc().toIso8601String().split('.').first}Z',
  };
  manifestFile.writeAsStringSync(
    '${const JsonEncoder.withIndent('  ').convert(manifest)}\n',
  );

  final components = manifest['components'];
  if (components is! List) return;
  for (final c in components) {
    if (c is! Map) continue;
    final id = '${c['id'] ?? ''}';
    if (id.isEmpty || !RegExp(r'^[A-Za-z0-9_.-]+$').hasMatch(id)) continue;
    final dir = Directory('${webDir.path}/$id')..createSync(recursive: true);
    File('${dir.path}/index.html').writeAsStringSync('''<!doctype html>
<html>
<head>
  <meta charset="utf-8">
  <title>$id</title>
  <script>window.location.replace('../?component=$id&v=$version');</script>
</head>
<body></body>
</html>
''');
  }
}

/// Stories left out of a built manifest because they fail an `assert`.
List<Map<String, Object?>> readInvalidStories(String manifestPath) {
  final file = File(manifestPath);
  if (!file.existsSync()) return const [];
  final manifest = jsonDecode(file.readAsStringSync());
  final list = manifest is Map ? manifest['invalidStories'] : null;
  if (list is! List) return const [];
  return [for (final i in list) Map<String, Object?>.from(i as Map)];
}

/// Reads the component list of a built manifest (empty when missing).
List<Map<String, Object?>> readManifestComponents(String manifestPath) {
  return readManifestComponentsIfValid(manifestPath) ?? const [];
}

/// Reads components when the manifest exists and has a `components` list.
/// A valid empty list is distinct from an unavailable or invalid manifest.
List<Map<String, Object?>>? readManifestComponentsIfValid(String manifestPath,
    {String repoPrefix = ''}) {
  final file = File(manifestPath);
  if (!file.existsSync()) return null;
  try {
    final json = jsonDecode(file.readAsStringSync());
    final list = json is Map ? json['components'] : null;
    if (list is! List || list.any((component) => component is! Map)) {
      return null;
    }
    final components = [
      for (final component in list) Map<String, Object?>.from(component as Map),
    ];
    // Catalog sources are relative to morphix.yaml. Git reports repository paths.
    if (repoPrefix.isNotEmpty) {
      for (final component in components) {
        for (final key in ['sourcePaths', 'previewFiles']) {
          if (component[key] case final List paths) {
            component[key] = [for (final path in paths) '$repoPrefix/$path'];
          }
        }
      }
    }
    return components;
  } on FormatException {
    return null;
  }
}
