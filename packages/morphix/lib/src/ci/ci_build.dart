import 'dart:convert';
import 'dart:io';

import '../generator/morphix_generator.dart';
import '../generator/morphix_hidden_catalog.dart';
import 'ci_config.dart';
import 'ci_errors.dart';
import 'ci_process.dart';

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
  logStep('Generating the catalog from ${config.widgetsDirs.join(', ')}');
  try {
    final hidden = materializeHiddenCatalog(
      rootDir: root,
      widgetsDirs: config.widgetsDirs,
      title: config.title,
    );
    logInfo('${hidden.result.components.length} component(s) found.');
    return hidden.dir.path;
  } on MorphixGeneratorException catch (e) {
    throw MorphixCiError.of(
      MorphixCiCode.catalogGenerationFailed,
      detail: e.message,
    );
  }
}

/// Builds the catalog app at [catalogPath] for the web and prepares the
/// output for hosting under [baseHref]. Returns the ready-to-host build.
Future<Directory> buildCatalogWeb({
  required String catalogPath,
  required String baseHref,
  required BuildStamp stamp,
}) async {
  final catalog = Directory(catalogPath);
  logStep('Resolving catalog dependencies');
  await runStreaming('flutter', ['pub', 'get'], workingDirectory: catalog.path);

  logStep('Building catalog for the web ($baseHref)');
  await runStreaming('flutter', [
    'build',
    'web',
    '--release',
    '--pwa-strategy=none',
    '--base-href',
    baseHref,
  ], workingDirectory: catalog.path);

  final out = Directory('$catalogPath/build/web');
  stampBuild(out, stamp);
  return out;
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
  manifest['build'] = {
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

/// Reads the component list of a built manifest (empty when missing).
List<Map<String, Object?>> readManifestComponents(String manifestPath) {
  final file = File(manifestPath);
  if (!file.existsSync()) return const [];
  try {
    final json = jsonDecode(file.readAsStringSync());
    final list = json is Map ? json['components'] : null;
    if (list is! List) return const [];
    return list.whereType<Map<String, Object?>>().toList();
  } on FormatException {
    return const [];
  }
}
