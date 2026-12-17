import 'dart:convert';
import 'dart:io';

import 'package:morphix/src/ci/ci_config.dart';
import 'package:morphix/src/ci/ci_context.dart';
import 'package:morphix/src/ci/ci_runtime.dart';
import 'package:morphix/src/ci/ci_targets.dart';

// Run only with a new private container that the caller removes after the test.
Future<void> main(List<String> args) async {
  if (args.length != 4 ||
      !RegExp(r'^[a-z0-9]{3,24}$').hasMatch(args[0]) ||
      !RegExp(r'^morphix-smoke-[a-f0-9]{8,24}$').hasMatch(args[1]) ||
      !RegExp(r'^smoke-[a-f0-9]{8,24}$').hasMatch(args[3])) {
    stderr.writeln('Usage: dart run tool/azure_preview_smoke.dart '
        '<account> <morphix-smoke-hex-container> <flutter-build> <smoke-hex-prefix>');
    exitCode = 64;
    return;
  }
  final account = args[0];
  final container = args[1];
  final build = Directory(args[2]).absolute;
  final prefix = args[3];
  if (!File('${build.path}/index.html').existsSync() ||
      !File('${build.path}/canvaskit/canvaskit.wasm').existsSync()) {
    throw StateError('A complete Flutter web build is required.');
  }
  final tmp = await Directory.systemTemp.createTemp('morphix-azure-pilot-');
  try {
    Future<List<String>> blobs() async {
      final result = await Process.run('az', [
        'storage',
        'blob',
        'list',
        '--account-name',
        account,
        '--container-name',
        container,
        '--auth-mode',
        'login',
        '--num-results',
        '*',
        '--query',
        '[].name',
        '-o',
        'json',
        '--only-show-errors',
      ]);
      if (result.exitCode != 0) throw StateError('Blob listing failed.');
      final names = jsonDecode(result.stdout as String);
      if (names is! List || names.any((name) => name is! String)) {
        throw StateError('Invalid blob listing.');
      }
      return names.cast<String>();
    }

    void check(bool valid, String failure) {
      if (!valid) throw StateError(failure);
    }

    final properties = await Process.run('az', [
      'storage',
      'container',
      'show',
      '--account-name',
      account,
      '--name',
      container,
      '--auth-mode',
      'login',
      '--query',
      'properties',
      '-o',
      'json',
      '--only-show-errors',
    ]);
    if (properties.exitCode != 0) {
      throw StateError('The pilot container must exist and be private.');
    }
    final containerProperties = jsonDecode(properties.stdout as String);
    if (containerProperties is! Map ||
        containerProperties['publicAccess'] != null) {
      throw StateError('The pilot container must exist and be private.');
    }
    check((await blobs()).isEmpty, 'The pilot container must be empty.');
    final config = MorphixCiConfig.fromYaml('''
previews:
  target: bucket
  public_url: https://example.invalid
  prune_stale_assets: true
  prune_unused_runtimes: true
  bucket:
    provider: azure
    name: $container
    account: $account
    prefix: $prefix
''', rootDir: tmp.path);
    BucketTarget target(String branch, String sha, CiEvent event) =>
        BucketTarget(
          config: config,
          workDir: '${tmp.path}/work',
          context: CiContext(
            provider: CiProvider.azure,
            event: event,
            branch: branch,
            sha: sha,
            baseBranch: 'main',
            prNumber: '1',
          ),
        );
    Future<Directory> copyBuild(String name, String branch, String sha) async {
      final dest = Directory('${tmp.path}/$name')..createSync();
      await for (final entity
          in build.list(recursive: true, followLinks: false)) {
        final relative = entity.path.substring(build.path.length + 1);
        if (entity is File) {
          final out = File('${dest.path}/$relative');
          await out.parent.create(recursive: true);
          await entity.copy(out.path);
        } else if (entity is Link) {
          throw StateError('Build must not contain symbolic links.');
        }
      }
      final file = File('${dest.path}/morphix_manifest.json');
      final data =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      data['build'] = {
        'branch': branch,
        'branchSlug': branch,
        'sha': sha,
        'shortSha': sha
      };
      await file.writeAsString(jsonEncode(data));
      return dest;
    }

    final mainSite = await copyBuild('main-site', 'main', '111111111111');
    final headSite = await copyBuild('head-site', 'smoke-pr', '222222222222');
    await File('${headSite.path}/canvaskit/morphix-pilot.txt')
        .writeAsString('pilot runtime');
    final report = File('${headSite.path}/morphix-diff/report.json');
    await report.parent.create(recursive: true);
    final image = File('${report.parent.path}/old.png');
    await image.writeAsBytes(base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII='));
    await target('main', '111111111111', CiEvent.push)
        .publish(site: mainSite, slug: 'main', studio: null);
    var head = target('smoke-pr', '222222222222', CiEvent.pullRequest);
    await head.publish(site: headSite, slug: 'smoke-pr', studio: null);
    var names = await blobs();
    check(names.contains('$prefix/smoke-pr/morphix-diff/old.png'),
        'Old image was not published.');
    final headFetch = Directory('${tmp.path}/head-fetch');
    check(
        await head.fetchBranch('smoke-pr', headFetch), 'Could not fetch Head.');
    final oldBootstrap = File('${headFetch.path}/flutter_bootstrap.js');
    check(!oldBootstrap.readAsStringSync().contains('morphix:shared-runtime'),
        'Head runtime was not restored.');
    final base = Directory('${tmp.path}/base-fetch');
    check(await head.fetchBranch('main', base), 'Could not fetch Base.');
    final runner = File.fromUri(
        Platform.script.resolve('../../../tools/visual-diff/src/run-diff.mjs'));
    final diff = await Process.run('node', [
      runner.path,
      '--base-dir',
      base.path,
      '--head-dir',
      headFetch.path,
      '--out-dir',
      report.parent.path,
      '--scope',
      'changed',
      '--components',
      'ds_button',
      '--scale',
      '1',
    ]);
    check(diff.exitCode == 0, 'Visual comparison failed: ${diff.stderr}');
    final review = jsonDecode(await report.readAsString());
    final summary = review['summary'];
    check(
        summary['totalStories'] > 0 &&
            summary['captureFailures'] == 0 &&
            summary['captureWarnings'] == 0 &&
            summary['changedStories'] == 0,
        'The matching Flutter builds failed visual review.');
    stdout.writeln(
        'Visual review passed for ${summary["totalStories"]} stories.');
    await image.delete();
    const nextSha = '333333333333';
    final manifest = File('${headSite.path}/morphix_manifest.json');
    final json =
        jsonDecode(await manifest.readAsString()) as Map<String, dynamic>;
    (json['build'] as Map<String, dynamic>)['sha'] = nextSha;
    (json['build'] as Map<String, dynamic>)['shortSha'] = nextSha;
    await manifest.writeAsString(jsonEncode(json));
    head = target('smoke-pr', nextSha, CiEvent.pullRequest);
    await head.publish(site: headSite, slug: 'smoke-pr', studio: null);
    final updated = Directory('${tmp.path}/updated-fetch');
    check(await head.fetchBranch('smoke-pr', updated),
        'Could not fetch updated Head.');
    final updatedManifest = jsonDecode(
        await File('${updated.path}/morphix_manifest.json').readAsString());
    check(updatedManifest['build']['sha'] == nextSha,
        'Head SHA was not updated.');
    names = await blobs();
    check(!names.contains('$prefix/smoke-pr/morphix-diff/old.png'),
        'Obsolete image was not removed.');
    check(names.contains('$prefix/smoke-pr/morphix-diff/report.json'),
        'Current report was removed.');
    check(
        await File('${updated.path}/morphix-diff/report.json').readAsString() ==
            await report.readAsString(),
        'Published review differs from the local report.');
    check(File('${base.path}/canvaskit/canvaskit.wasm').existsSync(),
        'Base runtime missing.');
    final closed = target('smoke-pr', nextSha, CiEvent.pullRequestClosed);
    await closed.remove('smoke-pr');
    names = await blobs();
    check(!names.any((name) => name.startsWith('$prefix/smoke-pr/')),
        'Closed PR still has blobs.');
    check(names.contains('$prefix/main/index.html'), 'Main was not preserved.');
    final removed = await closed.pruneAzureRuntimes();
    check(removed == 1, 'Expected exactly one unused runtime to be removed.');
    names = await blobs();
    final runtimeFiles = names
        .where((name) => name.startsWith('$prefix/$sharedRuntimeDir/'))
        .toList();
    check(runtimeFiles.isNotEmpty, 'Main shared runtime was removed.');
    final freshBase = Directory('${tmp.path}/base-after-prune');
    check(await head.fetchBranch('main', freshBase),
        'Base was not preserved after cleanup.');
    check(File('${freshBase.path}/canvaskit/canvaskit.wasm').existsSync(),
        'Main runtime was not restored.');
    stdout.writeln(
        'Azure pilot passed: publish, update, report, close and runtime cleanup.');
  } finally {
    await tmp.delete(recursive: true);
  }
}
