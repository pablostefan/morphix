import 'dart:io';

import 'ci_errors.dart';
import 'ci_process.dart';

/// Where prebuilt Morphix assets are downloaded from.
const morphixRepoUrl = 'https://github.com/pablostefan/morphix';

/// Version of the Studio and the diff runner that match this CLI.
const morphixAssetsVersion = '0.5.0';

/// Resolves the Studio `dist/` folder.
///
/// Order: a `studio/` source folder in [rootDir] (the Morphix repo itself),
/// then the release asset of [ref] (default `v<version>`, falling back to the
/// latest release), then a sparse clone of [ref] built with npm.
Future<Directory> resolveStudioDist({
  required String rootDir,
  required String workDir,
  String? ref,
}) async {
  final local = Directory('$rootDir/studio');
  if (File('${local.path}/package.json').existsSync()) {
    logStep('Building Morphix Studio from ${local.path}');
    return _npmBuild(local);
  }
  final fromRelease = await _downloadAsset(
    asset: 'morphix-studio-dist.tar.gz',
    dest: '$workDir/studio-dist',
    marker: 'index.html',
    ref: ref,
  );
  if (fromRelease != null) return fromRelease;
  final clone = await _sparseClone('studio', '$workDir/studio-src', ref);
  return _npmBuild(clone);
}

/// Resolves the visual diff runner folder (with `src/run-diff.mjs`).
Future<Directory> resolveDiffRunner({
  required String rootDir,
  required String workDir,
  String? ref,
}) async {
  final local = Directory('$rootDir/tools/visual-diff');
  if (File('${local.path}/package.json').existsSync()) return local;
  final fromRelease = await _downloadAsset(
    asset: 'morphix-visual-diff.tar.gz',
    dest: '$workDir/visual-diff',
    marker: 'package.json',
    ref: ref,
  );
  if (fromRelease != null) return fromRelease;
  return _sparseClone('tools/visual-diff', '$workDir/visual-diff-src', ref);
}

Future<Directory?> _downloadAsset({
  required String asset,
  required String dest,
  required String marker,
  String? ref,
}) async {
  requireCommand('curl', why: 'downloads Morphix release assets');
  requireCommand('tar', why: 'unpacks Morphix release assets');
  final tags = <String?>[
    if (ref != null && ref != 'main' && ref != 'latest') ref,
    if (ref == null) 'v$morphixAssetsVersion',
    null, // latest release
  ];
  for (final tag in tags) {
    final url = tag == null
        ? '$morphixRepoUrl/releases/latest/download/$asset'
        : '$morphixRepoUrl/releases/download/$tag/$asset';
    deleteIfExists(dest);
    Directory(dest).createSync(recursive: true);
    final archive = '$dest.tar.gz';
    final ok =
        runCapture('curl', ['-fsSL', url, '-o', archive]) != null &&
        runCapture('tar', ['-xzf', archive, '-C', dest]) != null;
    deleteIfExists(archive);
    if (ok && File('$dest/$marker').existsSync()) {
      logInfo('Using $asset from $url');
      return Directory(dest);
    }
  }
  logWarn('$asset is not available in the releases; building from source.');
  return null;
}

Future<Directory> _sparseClone(String path, String dest, String? ref) async {
  deleteIfExists(dest);
  await runStreaming('git', [
    'clone',
    '--depth',
    '1',
    '--filter=blob:none',
    '--sparse',
    if (ref != null && ref != 'latest') ...['--branch', ref],
    '$morphixRepoUrl.git',
    dest,
  ], failCode: MorphixCiCode.toolMissing);
  await runStreaming(
    'git',
    ['sparse-checkout', 'set', path],
    workingDirectory: dest,
    failCode: MorphixCiCode.toolMissing,
  );
  return Directory('$dest/$path');
}

Future<Directory> _npmBuild(Directory source) async {
  requireCommand('npm', why: 'builds Morphix Studio');
  final hasLock = File('${source.path}/package-lock.json').existsSync();
  await runStreaming('npm', [
    if (hasLock) 'ci' else 'install',
  ], workingDirectory: source.path);
  await runStreaming('npm', ['run', 'build'], workingDirectory: source.path);
  return Directory('${source.path}/dist');
}
