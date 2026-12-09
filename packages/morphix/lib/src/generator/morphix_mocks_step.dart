import 'dart:io';

import '../ci/ci_graph.dart' show graphToolRelativePath, renderGraphToolPubspec;
import 'morphix_generator.dart';
import 'morphix_hidden_catalog.dart';

/// The package that holds the source of the first component with `provides`
/// and every type name the components provide.
({MorphixSourcePackage package, List<String> types})? mocksRequest(
  MorphixGenerationResult result,
  String rootDir,
) {
  final types = <String>{
    for (final c in result.components) ...c.provides,
  }.toList()..sort();
  if (types.isEmpty) return null;
  final root = rootDir.replaceAll('\\', '/').replaceAll(RegExp(r'/+$'), '');
  final source = result.components
      .firstWhere((c) => c.provides.isNotEmpty)
      .sourcePaths
      .first;
  final absolute = '$root/$source';
  MorphixSourcePackage? best;
  for (final p in result.packages) {
    final prefix = p.root.replaceAll('\\', '/').replaceAll(RegExp(r'/+$'), '');
    if (absolute.startsWith('$prefix/') &&
        (best == null || prefix.length > best.root.length)) {
      best = p;
    }
  }
  if (best == null) return null;
  return (package: best, types: types);
}

/// Writes `lib/morphix_mocks.g.dart` of the hidden catalog with the fakes of
/// every `provides`, by running `morphix_graph mocks` isolated from the app.
///
/// The types must be classes of the package that holds the page; that
/// package must have its dependencies resolved (`pub get`). Throws
/// [MorphixGeneratorException] with what to do when it cannot.
void writeHiddenMocks({
  required HiddenCatalog catalog,
  required String rootDir,
  String? graphPackagePath,
}) {
  final request = mocksRequest(catalog.result, rootDir);
  if (request == null) return;

  final root = rootDir.replaceAll('\\', '/').replaceAll(RegExp(r'/+$'), '');
  final toolDir = Directory('$root/$graphToolRelativePath')
    ..createSync(recursive: true);

  String? localPath = graphPackagePath;
  final morphixRoot = localPath == null ? resolveMorphixPackageRoot() : null;
  if (morphixRoot != null) {
    final sibling = Directory('$morphixRoot/../morphix_graph');
    if (File('${sibling.path}/pubspec.yaml').existsSync()) {
      localPath = sibling.resolveSymbolicLinksSync().replaceAll('\\', '/');
    }
  }
  final pubspec = renderGraphToolPubspec(localPath: localPath);
  final file = File('${toolDir.path}/pubspec.yaml');
  final changed = !file.existsSync() || file.readAsStringSync() != pubspec;
  if (changed) file.writeAsStringSync(pubspec);
  if (changed ||
      !File('${toolDir.path}/.dart_tool/package_config.json').existsSync()) {
    _run(['pub', 'get'], toolDir.path, 'resolver a ferramenta de mocks');
  }

  final out = '${catalog.dir.path}/lib/$morphixMocksFileName';
  _run(
    [
      'run',
      'morphix_graph:morphix_graph',
      'mocks',
      '--root',
      request.package.root,
      for (final t in request.types) ...['--type', t],
      '--out',
      out,
    ],
    toolDir.path,
    'gerar os mocks de ${request.types.join(', ')}',
  );
}

void _run(List<String> args, String workingDirectory, String what) {
  final ProcessResult result;
  try {
    result = Process.runSync(
      'dart',
      args,
      workingDirectory: workingDirectory,
      runInShell: Platform.isWindows,
    );
  } on ProcessException {
    throw MorphixGeneratorException(
      'O comando "dart" nao esta no PATH, entao nao foi possivel $what.',
    );
  }
  if (result.exitCode != 0) {
    final detail = '${result.stderr}'.trim().isEmpty
        ? '${result.stdout}'.trim()
        : '${result.stderr}'.trim();
    throw MorphixGeneratorException(
      'Falha ao $what (dart ${args.join(' ')}):\n$detail\n'
      'Os tipos de provides precisam ser classes do pacote da pagina, com '
      '"pub get" ja rodado nele.',
    );
  }
}
