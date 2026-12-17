import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_runtime.dart';

void main() {
  late Directory temp;
  late File log, inventory;
  setUp(() {
    temp = Directory.systemTemp.createTempSync('azure_bucket_');
    log = File('${temp.path}/calls');
    inventory = File('${temp.path}/inventory')..writeAsStringSync('[]');
    File('${temp.path}/az').writeAsStringSync(r'''#!/usr/bin/env python3
import base64, fnmatch, hashlib, json, os, shutil, sys
remote = os.environ.get('AZ_REMOTE')
args = sys.argv[1:]
with open(os.environ['AZ_LOG'], 'a') as f:
    f.write(json.dumps(args) + '\n')
if args[:3] == ['storage', 'blob', 'upload-batch']:
    source = args[args.index('--source') + 1]
    files = [os.path.relpath(os.path.join(root, name), source) for root, _, names in os.walk(source) for name in names]
    with open(os.environ['AZ_LOG'], 'a') as f: f.write(json.dumps(['FILES'] + files) + '\n')
    if remote:
        target = args[args.index('--destination-path') + 1]
        for name in files:
            dest = os.path.join(remote, target, name)
            os.makedirs(os.path.dirname(dest), exist_ok=True)
            shutil.copyfile(os.path.join(source, name), dest)
if args[:3] == ['storage', 'blob', 'list']:
    if os.environ.get('AZ_FAIL_LIST') == '1': sys.exit(1)
    if os.environ.get('AZ_MALFORMED') == '1': print('not json'); sys.exit(0)
    prefix = args[args.index('--prefix') + 1]
    if remote:
        items = []
        for root, _, names in os.walk(remote):
            for name in names:
                path = os.path.join(root, name)
                key = os.path.relpath(path, remote)
                data = open(path, 'rb').read()
                items.append({'name': key, 'size': len(data), 'md5': base64.b64encode(hashlib.md5(data).digest()).decode(), 'etag': 'invalid' if os.environ.get('AZ_INVALID_ETAG') == '1' and '/foo/canvaskit/' in key else '"0x' + hashlib.md5(data).hexdigest().upper() + '"'})
    else: items = json.load(open(os.environ['AZ_INVENTORY']))
    print(json.dumps([item for item in items if item['name'].startswith(prefix)]))
elif args[:3] == ['storage', 'blob', 'delete']:
    name = args[args.index('--name') + 1]
    target = os.path.join(remote, name)
    if os.environ.get('AZ_CHANGE_BEFORE_DELETE') == '1':
        with open(target, 'wb') as f: f.write(b'concurrent-update')
    data = open(target, 'rb').read()
    current = '"0x' + hashlib.md5(data).hexdigest().upper() + '"'
    if args[args.index('--if-match') + 1] != current or os.environ.get('AZ_DELETE_FAIL') == '1': sys.exit(1)
    os.remove(target)
elif args[:3] == ['storage', 'blob', 'download']:
    name = args[args.index('--name') + 1]
    dest = args[args.index('--file') + 1]
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    shutil.copyfile(os.path.join(remote, name), dest)
elif args[:3] == ['storage', 'blob', 'download-batch']:
    dest = args[args.index('--destination') + 1]
    pattern = args[args.index('--pattern') + 1]
    if remote:
        for root, _, names in os.walk(remote):
            for name in names:
                path = os.path.join(root, name)
                key = os.path.relpath(path, remote)
                if fnmatch.fnmatchcase(key, pattern):
                    out = os.path.join(dest, key)
                    os.makedirs(os.path.dirname(out), exist_ok=True)
                    shutil.copyfile(path, out)
    if os.environ.get('AZ_NEW_REFERENCE') and pattern.startswith('team/_morphix/canvaskit/'):
        ref = os.path.join(remote, 'team/late/flutter_bootstrap.js')
        os.makedirs(os.path.dirname(ref), exist_ok=True)
        with open(ref, 'w') as f: f.write('/* morphix:shared-runtime rev=' + pattern.split('/')[3] + ' */')
    pattern = pattern.rstrip('*')
    if not remote and pattern.endswith('morphix_manifest.json'):
        slug = pattern.split('/')[-2]
        path = os.path.join(dest, pattern)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, 'w') as f:
            json.dump({'build': {'branch': slug, 'sha': 'current', 'branchSlug': 'different' if slug == 'forged' else slug}, 'components': []}, f)
''');
    Process.runSync('chmod', ['+x', '${temp.path}/az']);
    File('${temp.path}/runner.dart').writeAsStringSync(r'''
import 'dart:io';
import 'package:morphix/src/ci/ci_config.dart';
import 'package:morphix/src/ci/ci_context.dart';
import 'package:morphix/src/ci/ci_targets.dart';
Future<void> main(List<String> args) async {
  final dir = args[1];
  final branch = args[2];
  final target = BucketTarget(
    context: CiContext(provider: CiProvider.github, event: (args[0].startsWith('cleanup') || args[0].startsWith('assets')) ? CiEvent.pullRequest : CiEvent.pullRequestClosed,
        branch: branch, isFork: args[3] == 'fork', sha: args[0] == 'stale' ? 'previous' : 'current'),
    config: MorphixCiConfig(rootDir: dir,
    previews: PreviewsConfig(target: PreviewTargetKind.bucket,
      shareRuntime: args[0] != 'disabled',
      pruneDuplicateCanvasKit: args[0] == 'cleanup',
      pruneUnusedRuntimes: args[0] == 'collect',
      pruneStaleAssets: args[0] == 'assets',
      bucket: const BucketConfig(provider: BucketProvider.azure, name: 'web',
        account: 'account', prefix: 'team'))), workDir: dir);
  switch (args[0]) {
    case 'assets':
    case 'assets-off':
    case 'cleanup-off':
    case 'cleanup':
    case 'publish':
    case 'disabled':
    case 'second':
      await target.publish(site: Directory('$dir/site'), slug: args[0] == 'second' ? 'bar' : branch, studio: null);
    case 'fetch':
      print('FETCH:${await target.fetchBranch('foo', Directory('$dir/fetched'))}');
    case 'list':
      print('SLUGS:${(await target.listSlugs()).join(',')}');
    case 'collect':
    case 'collect-off':
      print('COLLECT:${await target.pruneAzureRuntimes()}');
    case 'runtime-summary':
      print(await target.azureRuntimeSummary());
    case 'stale':
      await target.remove('foo');
    case 'remove':
      await target.removeAll(['foo', 'main', 'morphix-playground-static', 'other', 'forged']);
  }
}
''');
  });
  tearDown(() => temp.deleteSync(recursive: true));
  Future<ProcessResult> run(String action,
          {String branch = 'foo', bool fork = false, bool failList = false, bool remote = false,
          bool lateReference = false, bool invalidEtag = false, bool changed = false, bool failDelete = false}) =>
      Process.run('dart', [
        '--packages=${File('.dart_tool/package_config.json').absolute.path}',
        '${temp.path}/runner.dart',
        action,
        temp.path,
        branch,
        fork ? 'fork' : 'internal',
      ], environment: {
        'PATH': '${temp.path}:${Platform.environment['PATH']}',
        'AZ_LOG': log.path,
        'AZ_INVENTORY': inventory.path,
        if (remote) 'AZ_REMOTE': '${temp.path}/remote',
        if (failList) 'AZ_FAIL_LIST': '1',
        if (lateReference) 'AZ_NEW_REFERENCE': '1',
        if (invalidEtag) 'AZ_INVALID_ETAG': '1',
        if (changed) 'AZ_CHANGE_BEFORE_DELETE': '1',
        if (failDelete) 'AZ_DELETE_FAIL': '1',
        if (inventory.readAsStringSync() == 'not json') 'AZ_MALFORMED': '1',
      });
  List<List<dynamic>> calls() => log.existsSync()
      ? log.readAsLinesSync().map((line) => jsonDecode(line) as List).toList()
      : [];
  Map<String, Object?> blob(String name, {String? content}) => {
        'name': 'team/$name',
        'size': content?.length ?? 0,
        'md5': content == null
            ? null
            : base64Encode(md5.convert(utf8.encode(content)).bytes),
      };
  test('runtime inventory counts only runtimes without observed references',
      () async {
    final digests = ['a' * 64, 'b' * 64, 'c' * 64];
    void remoteFile(String name, String content) {
      final file = File('${temp.path}/remote/team/$name');
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(content);
    }

    for (final digest in digests) {
      remoteFile('_morphix/canvaskit/$digest/runtime.js', 'data');
    }
    String bootstrap(String digest) => pointToSharedRuntime(
          '_flutter.loader.load({});',
          revision: digest,
          baseUrl: '../_morphix/canvaskit/$digest/',
        )!;
    remoteFile('main/flutter_bootstrap.js', bootstrap(digests[0]));
    remoteFile('morphix-playground-static/flutter_bootstrap.js',
        bootstrap(digests[1]));
    final result = await run('runtime-summary', remote: true);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(
        result.stdout,
        contains(
            'Azure CanvasKit: 3 runtime(s), 1 without observed references (4 bytes).'));
    expect(calls().map((c) => c[2]), everyElement(isIn(['list', 'download'])));
  });

  test('runtime inventory reports incomplete for invalid reference markers',
      () async {
    final file = File('${temp.path}/remote/team/main/flutter_bootstrap.js');
    file.parent.createSync(recursive: true);
    file.writeAsStringSync('/* morphix:shared-runtime rev=invalid */');
    final runtime = File(
        '${temp.path}/remote/team/_morphix/canvaskit/${'a' * 64}/runtime.js');
    runtime.parent.createSync(recursive: true);
    runtime.writeAsStringSync('data');
    final result = await run('runtime-summary', remote: true);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(result.stdout, contains('Azure CanvasKit: incomplete inventory.'));
    expect(calls().map((c) => c[2]), everyElement(isIn(['list', 'download'])));
  });

  Future<ProcessResult> runScheduledDryRun(String response,
      {bool remote = false}) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) {
      request.response.write(response);
      request.response.close();
    });
    final yaml = File('${temp.path}/morphix.yaml')..writeAsStringSync('''
previews:
  target: bucket
  public_url: https://example.test
  bucket:
    provider: azure
    name: web
    account: account
    prefix: team
''');
    return Process.run('dart', [
      '--packages=${File('.dart_tool/package_config.json').absolute.path}',
      'bin/morphix.dart',
      'ci',
      'run',
      '--config',
      yaml.path,
      '--dry-run',
    ], environment: {
      'PATH': '${temp.path}:${Platform.environment['PATH']}',
      'AZ_LOG': log.path,
      'AZ_INVENTORY': inventory.path,
      if (remote) 'AZ_REMOTE': '${temp.path}/remote',
      'GITHUB_ACTIONS': 'false',
      'GITHUB_STEP_SUMMARY': '${temp.path}/summary',
      'TF_BUILD': 'True',
      'BUILD_REASON': 'Schedule',
      'BUILD_REPOSITORY_PROVIDER': 'GitHub',
      'BUILD_REPOSITORY_NAME': 'sample/test',
      'BUILD_SOURCEBRANCH': 'refs/heads/main',
      'GITHUB_API_URL': 'http://127.0.0.1:${server.port}',
      'MORPHIX_TOKEN': 'fake',
    });
  }

  test('scheduled dry run inventories runtimes when no preview is stale',
      () async {
    final runtime = File(
        '${temp.path}/remote/team/_morphix/canvaskit/${'a' * 64}/runtime.js');
    runtime.parent.createSync(recursive: true);
    runtime.writeAsStringSync('data');
    final result = await runScheduledDryRun('[]', remote: true);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(
        result.stdout,
        contains(
            'Azure CanvasKit: 1 runtime(s), 1 without observed references (4 bytes).'));
    expect(calls().map((c) => c[2]), everyElement(isIn(['list', 'download'])));
  });

  test('scheduled dry run measures verified previews without writing',
      () async {
    inventory.writeAsStringSync(jsonEncode([
      for (final slug in ['foo', 'main', 'open', 'forged']) ...[
        blob('$slug/index.html', content: 'web'),
        blob('$slug/morphix_manifest.json', content: 'data'),
        blob('$slug/assets/image.png', content: 'image'),
      ],
    ]));
    final result = await runScheduledDryRun('[{"head":{"ref":"open"}}]');
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(result.stdout,
        contains('1 verified preview(s), 3 live blob(s), 12 bytes'));
    expect(result.stdout, contains('Would remove foo:'));
    expect(
        result.stderr, contains('Skipping unverified Azure preview: forged'));
    expect(calls().map((c) => c[2]),
        everyElement(isIn(['list', 'download-batch'])));
  });

  test('lists only folders with exact preview markers', () async {
    inventory.writeAsStringSync(jsonEncode([
      blob('foo/index.html'),
      blob('foo/morphix_manifest.json'),
      blob('other/index.html'),
      blob('other/nested/morphix_manifest.json'),
      blob('morphix-playground-static/index.html'),
      blob('morphix-playground-static/morphix_manifest.json'),
    ]));
    final result = await run('list');
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(result.stdout, contains('SLUGS:foo'));
    expect(result.stdout, isNot(contains('other')));
    expect(result.stdout, isNot(contains('morphix-playground-static')));
    expect(calls().single,
        containsAll(['--num-results', '*', '--prefix', 'team/', '-o', 'json']));
  });
  test('uploads changed and unverifiable files, skips matching files',
      () async {
    final site = Directory('${temp.path}/site')..createSync();
    File('${site.path}/same.txt').writeAsStringSync('same');
    File('${site.path}/changed.txt').writeAsStringSync('new');
    File('${site.path}/unknown.txt').writeAsStringSync('unknown');
    inventory.writeAsStringSync(jsonEncode([
      blob('foo/same.txt', content: 'same'),
      blob('foo/changed.txt', content: 'old'),
      blob('foo/unknown.txt'),
      blob('foo/index.html'),
      blob('foo/morphix_manifest.json'),
    ]));
    final result = await run('publish');
    expect(result.exitCode, 0, reason: '${result.stderr}');
    final uploadedFiles = calls()
        .where((c) => c.first == 'FILES')
        .expand((c) => c.skip(1))
        .toList();
    expect(result.stdout,
        contains('uploaded 2 file(s), 10 bytes; reused 1 file(s), 4 bytes'));
    expect(uploadedFiles, contains('changed.txt'));
    expect(uploadedFiles, contains('unknown.txt'));
    expect(uploadedFiles, isNot(contains('same.txt')));
    expect(
        calls().any((c) =>
            c.take(3).join(' ') == 'storage blob download-batch' &&
            c.join(' ').contains('foo/morphix_manifest.json')),
        isTrue);
  });
  test('does not upload preview when all files match', () async {
    Directory('${temp.path}/site').createSync();
    File('${temp.path}/site/same.txt').writeAsStringSync('same');
    inventory
        .writeAsStringSync(jsonEncode([blob('foo/same.txt', content: 'same')]));
    final result = await run('publish');
    expect(result.exitCode, 0, reason: '${result.stderr}');
    final uploads = calls()
        .where((c) => c.take(3).join(' ') == 'storage blob upload-batch');
    expect(uploads.any((c) => c.contains('team/foo/')), isFalse);
  });
  test('aborts publication if inventory fails', () async {
    Directory('${temp.path}/site').createSync();
    File('${temp.path}/site/index.html').writeAsStringSync('content');
    final result = await run('publish', failList: true);
    expect(result.exitCode, isNot(0));
    expect(
        calls()
            .any((c) => c.take(3).join(' ').startsWith('storage blob upload')),
        isFalse);
  });
  test('a delayed close event preserves a newer preview', () async {
    inventory.writeAsStringSync(jsonEncode([
      blob('foo/index.html'),
      blob('foo/morphix_manifest.json'),
    ]));
    final result = await run('stale');
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(result.stderr, contains('Skipping unverified Azure preview'));
    expect(calls().any((c) => c.contains('delete-batch')), isFalse);
  });
  test('malformed inventory cannot trigger deletion', () async {
    inventory.writeAsStringSync('not json');
    final result = await run('remove');
    expect(result.exitCode, isNot(0));
    expect(result.stderr, contains('Invalid Azure Blob inventory'));
    expect(calls().any((c) => c.contains('delete-batch')), isFalse);
  });
  test('removes only verified preview folders', () async {
    inventory.writeAsStringSync(jsonEncode([
      for (final slug in [
        'foo',
        'main',
        'morphix-playground-static',
        'forged'
      ]) ...[
        blob('$slug/index.html'),
        blob('$slug/morphix_manifest.json'),
      ],
      blob('other/index.html'),
      blob('other/nested/morphix_manifest.json'),
    ]));
    final result = await run('remove');
    expect(result.exitCode, 0, reason: '${result.stderr}');
    final deletes = calls()
        .where((c) => c.take(3).join(' ') == 'storage blob delete-batch')
        .map((c) => c.join(' '))
        .toList();
    expect(deletes, hasLength(1));
    expect(deletes.single, contains('team/foo/'));
  });
  void runtimeSite({bool compatible = true}) {
    final site = Directory('${temp.path}/site');
    Directory('${site.path}/canvaskit').createSync(recursive: true);
    File('${site.path}/index.html').writeAsStringSync('index');
    File('${site.path}/flutter_bootstrap.js').writeAsStringSync(compatible
        ? '_flutter.buildConfig = {"engineRevision":"abcdef1234567890"};\n_flutter.loader.load({});\n'
        : 'var x=1;_flutter.loader.load({});\n');
    File('${site.path}/canvaskit/canvaskit.js').writeAsStringSync('runtime-js');
    File('${site.path}/canvaskit/canvaskit.wasm')
        .writeAsStringSync('runtime-wasm');
  }

  Future<void> migratedPreview(
      {String oldBranch = 'foo', String oldSha = 'previous'}) async {
    runtimeSite();
    final manifest = File('${temp.path}/site/morphix_manifest.json');
    manifest.writeAsStringSync(jsonEncode({
      'build': {
        'branch': oldBranch,
        'branchSlug': oldBranch,
        'sha': oldSha,
      },
      'components': []
    }));
    final first = await run('disabled', remote: true);
    expect(first.exitCode, 0, reason: '${first.stderr}');
    manifest.writeAsStringSync(jsonEncode({
      'build': {
        'branch': 'foo',
        'branchSlug': 'foo',
        'sha': 'current',
      },
      'components': []
    }));
    log.writeAsStringSync('');
  }

  Future<void> publishManagedAssets() async {
    runtimeSite();
    File('${temp.path}/site/morphix_manifest.json').writeAsStringSync(jsonEncode({
      'build': {'branch': 'foo', 'branchSlug': 'foo', 'sha': 'current'},
      'components': [],
    }));
    for (final name in ['assets/image.png', 'morphix-diff/old.png']) {
      final file = File('${temp.path}/site/$name');
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(name);
    }
    final result = await run('assets', remote: true);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(calls().any((c) => c.contains('delete')), isFalse);
    log.writeAsStringSync('');
  }

  test('stale managed assets are removed and unknown files are preserved', () async {
    await publishManagedAssets();
    final remote = Directory('${temp.path}/remote/team/foo');
    final extra = File('${remote.path}/assets/unknown.png')..writeAsStringSync('unknown');
    for (final name in ['assets/image.png', 'morphix-diff/old.png']) {
      File('${temp.path}/site/$name').deleteSync();
    }
    final result = await run('assets', remote: true);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(File('${remote.path}/assets/image.png').existsSync(), isFalse);
    expect(File('${remote.path}/morphix-diff/old.png').existsSync(), isFalse);
    expect(extra.readAsStringSync(), 'unknown');
    final deletes = calls().where((c) => c.take(3).join(' ') == 'storage blob delete');
    expect(deletes.length, 2);
    expect(deletes.every((c) => c.contains('--if-match')), isTrue);
  });

  test('changed managed assets remain when contents no longer match', () async {
    await publishManagedAssets();
    File('${temp.path}/site/assets/image.png').deleteSync();
    final remote = File('${temp.path}/remote/team/foo/assets/image.png')
      ..writeAsStringSync('external-change');
    final result = await run('assets', remote: true);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(remote.readAsStringSync(), 'external-change');
    expect(calls().any((c) => c.contains('delete')), isFalse);
  });

  test('conditional delete failure preserves file and retries later', () async {
    await publishManagedAssets();
    File('${temp.path}/site/assets/image.png').deleteSync();
    final remote = File('${temp.path}/remote/team/foo/assets/image.png');
    final failed = await run('assets', remote: true, failDelete: true);
    expect(failed.exitCode, 0, reason: '${failed.stderr}');
    expect(remote.existsSync(), isTrue);
    expect('${failed.stdout} ${failed.stderr}', contains('conditional delete failed'));
    final retry = await run('assets', remote: true);
    expect(retry.exitCode, 0, reason: '${retry.stderr}');
    expect(remote.existsSync(), isFalse);
  });

  test('tampered inventory paths disable cleanup', () async {
    await publishManagedAssets();
    File('${temp.path}/site/assets/image.png').deleteSync();
    final sidecar = File('${temp.path}/remote/team/foo/.morphix-managed-assets.json');
    final data = jsonDecode(sidecar.readAsStringSync()) as Map<String, dynamic>;
    (data['files'] as Map<String, dynamic>)['assets/../../main/index.html'] = [0, 'AAAAAAAAAAAAAAAAAAAAAA=='];
    sidecar.writeAsStringSync(jsonEncode(data));
    final result = await run('assets', remote: true);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(File('${temp.path}/remote/team/foo/assets/image.png').existsSync(), isTrue);
    expect(calls().any((c) => c.contains('delete')), isFalse);
  });

  for (final branch in ['main', 'morphix-playground-static', 'fork']) {
    test('managed asset cleanup protects $branch', () async {
      runtimeSite();
      final image = File('${temp.path}/site/assets/image.png');
      image.parent.createSync(recursive: true);
      image.writeAsStringSync('image');
      File('${temp.path}/site/morphix_manifest.json').writeAsStringSync(jsonEncode({
        'build': {'branch': branch, 'branchSlug': branch, 'sha': 'current'},
        'components': [],
      }));
      for (final action in ['assets', 'assets']) {
        final result = await run(action, remote: true, branch: branch, fork: branch == 'fork');
        expect(result.exitCode, 0, reason: '${result.stderr}');
        if (image.existsSync()) image.deleteSync();
      }
      expect(File('${temp.path}/remote/team/$branch/assets/image.png').existsSync(), isTrue);
      expect(calls().any((c) => c.contains('delete')), isFalse);
    });
  }

  for (final branch in ['main', 'morphix-playground-static', 'fork']) {
    test('cleanup protects $branch even when the manifest matches', () async {
      runtimeSite();
      File('${temp.path}/site/morphix_manifest.json')
          .writeAsStringSync(jsonEncode({
        'build': {'branch': branch, 'branchSlug': branch, 'sha': 'current'},
        'components': [],
      }));
      for (final action in ['disabled', 'cleanup']) {
        final result = await run(action,
            remote: true, branch: branch, fork: branch == 'fork');
        expect(result.exitCode, 0, reason: '${result.stderr}');
      }
      expect(
          calls()
              .any((c) => c.contains('delete') || c.contains('delete-batch')),
          isFalse);
      expect(
          File('${temp.path}/remote/team/$branch/canvaskit/canvaskit.js')
              .existsSync(),
          isTrue);
    });
  }

  test('cleanup is opt-in even with a verified migration', () async {
    await migratedPreview();
    final result = await run('cleanup-off', remote: true);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(calls().any((c) => c.contains('delete')), isFalse);
    expect(
        File('${temp.path}/remote/team/foo/canvaskit/canvaskit.js')
            .existsSync(),
        isTrue);
  });

  test('cleanup removes only identical migrated runtime blobs', () async {
    await migratedPreview();
    final root = Directory('${temp.path}/remote/team/foo');
    final extra = File('${root.path}/canvaskit/old.js')
      ..writeAsStringSync('obsolete');
    final result = await run('cleanup', remote: true);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(File('${root.path}/canvaskit/canvaskit.js').existsSync(), isFalse);
    expect(File('${root.path}/canvaskit/canvaskit.wasm').existsSync(), isFalse);
    expect(extra.readAsStringSync(), 'obsolete');
    expect(File('${root.path}/index.html').existsSync(), isTrue);
    final deletes = calls()
        .where((c) => c.take(3).join(' ') == 'storage blob delete')
        .toList();
    expect(deletes, hasLength(2));
    expect(
        deletes.every((c) => c.contains('--if-match') && c.contains('--name')),
        isTrue);
    expect(
        calls().any((c) =>
            c.take(3).join(' ') == 'storage blob download-batch' &&
            c.join(' ').contains('flutter_bootstrap.js')),
        isTrue);
  });

  test('cleanup preserves changed old assets and invalid etags', () async {
    await migratedPreview();
    final root = Directory('${temp.path}/remote/team/foo/canvaskit');
    File('${root.path}/canvaskit.js').writeAsStringSync('changed');
    final result = await run('cleanup', remote: true, invalidEtag: true);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(File('${root.path}/canvaskit.js').readAsStringSync(), 'changed');
    expect(File('${root.path}/canvaskit.wasm').existsSync(), isTrue);
    expect(calls().any((c) => c.take(3).join(' ') == 'storage blob delete'),
        isFalse);
  });

  test('cleanup preserves a changed runtime file with a valid etag', () async {
    await migratedPreview();
    final root = Directory('${temp.path}/remote/team/foo/canvaskit');
    final modified = File('${root.path}/canvaskit.js')
      ..writeAsStringSync('changed');
    final result = await run('cleanup', remote: true);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(modified.readAsStringSync(), 'changed');
    expect(File('${root.path}/canvaskit.wasm').existsSync(), isFalse);
  });

  test('cleanup skips previews with an unverified new manifest', () async {
    await migratedPreview();
    File('${temp.path}/site/morphix_manifest.json')
        .writeAsStringSync(jsonEncode({
      'build': {'branch': 'foo', 'branchSlug': 'foo', 'sha': 'different'},
      'components': [],
    }));
    final result = await run('cleanup', remote: true);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(
        File('${temp.path}/remote/team/foo/canvaskit/canvaskit.js')
            .existsSync(),
        isTrue);
    expect(calls().any((c) => c.take(3).join(' ') == 'storage blob delete'),
        isFalse);
  });

  test('cleanup skips previews with an unverified previous manifest', () async {
    await migratedPreview(oldBranch: 'different');
    final result = await run('cleanup', remote: true);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(
        File('${temp.path}/remote/team/foo/canvaskit/canvaskit.js')
            .existsSync(),
        isTrue);
    expect(calls().any((c) => c.take(3).join(' ') == 'storage blob delete'),
        isFalse);
  });

  for (final scenario in ['changed', 'failure']) {
    test('cleanup stops safely on conditional delete $scenario', () async {
      await migratedPreview();
      final result = await run('cleanup',
          remote: true,
          changed: scenario == 'changed',
          failDelete: scenario == 'failure');
      expect(result.exitCode, 0, reason: '${result.stderr}');
      expect('${result.stdout} ${result.stderr}',
          contains('Azure CanvasKit cleanup stopped'));
      final deletes = calls()
          .where((c) => c.take(3).join(' ') == 'storage blob delete')
          .toList();
      expect(deletes, hasLength(1));
      expect(
          File('${temp.path}/remote/team/foo/index.html').existsSync(), isTrue);
      expect(
          File('${temp.path}/remote/team/foo/canvaskit/canvaskit.js')
              .existsSync(),
          isTrue);
      expect(
          File('${temp.path}/remote/team/foo/canvaskit/canvaskit.wasm')
              .existsSync(),
          isTrue);
    });
  }

  test('migration measures old preview files without deleting them', () async {
    runtimeSite();
    final first = await run('disabled', remote: true);
    expect(first.exitCode, 0, reason: '${first.stderr}');
    final old = File('${temp.path}/remote/team/foo/morphix-diff/old.png');
    old.parent.createSync(recursive: true);
    old.writeAsStringSync('old');
    log.writeAsStringSync('');
    final result = await run('publish', remote: true);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(result.stdout, contains('3 remote-only blob(s), 25 bytes'));
    expect(old.readAsStringSync(), 'old');
    expect(calls().any((c) => c.contains('delete-batch')), isFalse);
    expect(calls().where((c) => c.contains('team/foo/') && c.contains('list')),
        hasLength(1));
  });

  test('shares runtime before preview and reuses it for another slug',
      () async {
    runtimeSite();
    final original =
        File('${temp.path}/site/flutter_bootstrap.js').readAsStringSync();
    final result = await run('publish', remote: true);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    final uploads = calls()
        .where((c) => c.take(3).join(' ') == 'storage blob upload-batch')
        .toList();
    final runtime = uploads
        .indexWhere((c) => c.join(' ').contains('team/_morphix/canvaskit/'));
    final preview = uploads.indexWhere((c) => c.contains('team/foo/'));
    expect(runtime, greaterThanOrEqualTo(0));
    expect(preview, greaterThan(runtime));
    final remote = Directory('${temp.path}/remote/team');
    final bootstrap =
        File('${remote.path}/foo/flutter_bootstrap.js').readAsStringSync();
    final match = RegExp(r'\.\./_morphix/canvaskit/([a-f0-9]{64})/')
        .firstMatch(bootstrap);
    expect(match, isNotNull);
    expect(File('${remote.path}/foo/canvaskit/canvaskit.js').existsSync(),
        isFalse);
    expect(File('${temp.path}/site/flutter_bootstrap.js').readAsStringSync(),
        original);
    expect(
        File('${temp.path}/site/canvaskit/canvaskit.wasm').readAsStringSync(),
        'runtime-wasm');
    log.writeAsStringSync('');
    final second = await run('second', remote: true);
    expect(second.exitCode, 0, reason: '${second.stderr}');
    expect(
        calls()
            .where((c) => c.take(3).join(' ') == 'storage blob upload-batch')
            .any((c) => c.join(' ').contains('team/_morphix/canvaskit/')),
        isFalse);
  });

  test('same engine revision with different bytes keeps both runtimes',
      () async {
    runtimeSite();
    final first = await run('publish', remote: true);
    expect(first.exitCode, 0, reason: '${first.stderr}');
    File('${temp.path}/site/canvaskit/canvaskit.wasm')
        .writeAsStringSync('custom');
    final second = await run('second', remote: true);
    expect(second.exitCode, 0, reason: '${second.stderr}');
    final shared = Directory('${temp.path}/remote/team/_morphix/canvaskit');
    expect(shared.listSync(), hasLength(2));
    final fetched = await run('fetch', remote: true);
    expect(fetched.exitCode, 0, reason: '${fetched.stderr}');
    expect(
        File('${temp.path}/fetched/canvaskit/canvaskit.wasm')
            .readAsStringSync(),
        'runtime-wasm');
  });

  Future<Directory> obsoleteRuntime() async {
    runtimeSite();
    final site = Directory('${temp.path}/site');
    File('${site.path}/morphix_manifest.json').writeAsStringSync(jsonEncode({
      'build': {'branch': 'main', 'branchSlug': 'main', 'sha': 'current'},
      'components': [],
    }));
    for (final value in ['old', 'current']) {
      File('${site.path}/canvaskit/canvaskit.js').writeAsStringSync(value);
      final publish = await run('publish', branch: 'main', remote: true);
      expect(publish.exitCode, 0, reason: '${publish.stderr}');
    }
    log.writeAsStringSync('');
    final shared = Directory('${temp.path}/remote/team/_morphix/canvaskit');
    return shared.listSync().whereType<Directory>().singleWhere((dir) =>
        File('${dir.path}/canvaskit.js').readAsStringSync() == 'old');
  }

  test('runtime collection protects Playground, defaults off and is idempotent', () async {
    final old = await obsoleteRuntime();
    final digest = old.uri.pathSegments.reversed.elementAt(1);
    final file = File('${temp.path}/remote/team/morphix-playground-static/flutter_bootstrap.js');
    file.parent.createSync();
    file.writeAsStringSync(pointToSharedRuntime('_flutter.loader.load({});',
        revision: digest, baseUrl: '../_morphix/canvaskit/$digest/')!);
    expect((await run('collect', remote: true)).stdout, contains('COLLECT:0'));
    file.deleteSync();
    expect((await run('collect-off', remote: true)).stdout, contains('COLLECT:0'));
    expect((await run('collect', remote: true, fork: true)).stdout, contains('COLLECT:0'));
    expect(old.listSync(), hasLength(2));
    final result = await run('collect', remote: true);
    expect(result.stdout, contains('COLLECT:1'), reason: '${result.stderr}');
    expect(old.listSync(), isEmpty);
    expect((await run('collect', remote: true)).stdout, contains('COLLECT:0'));
    final deletes = calls().where((c) => c.contains('delete'));
    expect(deletes, hasLength(2));
    expect(deletes.every((c) => c.contains('--if-match') &&
        c.join(' ').contains('/$digest/')), isTrue);
  });

  test('runtime collection rechecks the snapshot before deleting', () async {
    final old = await obsoleteRuntime();
    final result = await run('collect', remote: true, lateReference: true);
    expect(result.stdout, contains('COLLECT:0'));
    expect(old.listSync(), hasLength(2));
    expect(calls().any((c) => c.contains('delete')), isFalse);
  });

  test('runtime collection stops on incomplete preview and invalid runtime', () async {
    final old = await obsoleteRuntime();
    final partial = File('${temp.path}/remote/team/partial/index.html');
    partial.parent.createSync();
    partial.writeAsStringSync('loading');
    expect((await run('collect', remote: true)).stdout, contains('COLLECT:0'));
    partial.deleteSync();
    File('${old.path}/canvaskit.js').writeAsStringSync('changed');
    expect((await run('collect', remote: true)).stdout, contains('COLLECT:0'));
    expect(calls().any((c) => c.contains('delete')), isFalse);
  });

  test('migrated Base reuses only a matching verified CanvasKit copy', () async {
    runtimeSite();
    for (final action in ['disabled', 'publish']) {
      final result = await run(action, remote: true);
      expect(result.exitCode, 0, reason: '${result.stderr}');
    }
    Future<void> fetch({required bool sharedDownload}) async {
      log.writeAsStringSync('');
      final result = await run('fetch', remote: true);
      expect(result.exitCode, 0, reason: '${result.stderr}');
      expect(calls().any((c) => c.contains('download-batch') &&
          c.join(' ').contains('team/_morphix/canvaskit/')), sharedDownload);
      expect(File('${temp.path}/fetched/canvaskit/canvaskit.js').readAsStringSync(),
          'runtime-js');
      expect(File('${temp.path}/fetched/flutter_bootstrap.js').readAsStringSync(),
          isNot(contains('morphix:shared-runtime')));
    }

    await fetch(sharedDownload: false);
    final root = Directory('${temp.path}/remote/team');
    final local = File('${root.path}/foo/canvaskit/canvaskit.js');
    local.writeAsStringSync('old-engine');
    await fetch(sharedDownload: true);
    local.writeAsStringSync('runtime-js');
    final shared = Directory('${root.path}/_morphix/canvaskit').listSync().single;
    File('${shared.path}/canvaskit.js').deleteSync();
    expect((await run('fetch', remote: true)).exitCode, isNot(0));
  });

  test('fetch restores shared runtime and rejects missing or changed content',
      () async {
    runtimeSite();
    final publish = await run('publish', remote: true);
    expect(publish.exitCode, 0, reason: '${publish.stderr}');
    final bootstrap = File('${temp.path}/remote/team/foo/flutter_bootstrap.js')
        .readAsStringSync();
    final digest = RegExp(r'\.\./_morphix/canvaskit/([a-f0-9]{64})/')
        .firstMatch(bootstrap)!
        .group(1)!;
    log.writeAsStringSync('');
    final fetched = await run('fetch', remote: true);
    expect(fetched.exitCode, 0, reason: '${fetched.stderr}');
    expect(fetched.stdout, contains('FETCH:true'));
    expect(calls().any((c) => c.contains('team/_morphix/canvaskit/$digest/*')),
        isTrue);
    expect(
        File('${temp.path}/fetched/canvaskit/canvaskit.js').readAsStringSync(),
        'runtime-js');
    expect(File('${temp.path}/fetched/flutter_bootstrap.js').readAsStringSync(),
        isNot(contains('morphix:shared-runtime')));
    final wasm = File(
        '${temp.path}/remote/team/_morphix/canvaskit/$digest/canvaskit.wasm');
    wasm.writeAsStringSync('corrupt');
    expect((await run('fetch', remote: true)).exitCode, isNot(0));
    wasm.deleteSync();
    expect((await run('fetch', remote: true)).exitCode, isNot(0));
  });

  for (final scenario in ['disabled', 'incompatible']) {
    test('$scenario keeps the runtime local', () async {
      runtimeSite(compatible: scenario != 'incompatible');
      final original =
          File('${temp.path}/site/flutter_bootstrap.js').readAsStringSync();
      final result = await run(scenario == 'disabled' ? 'disabled' : 'publish',
          remote: true);
      expect(result.exitCode, 0, reason: '${result.stderr}');
      expect(
          File('${temp.path}/remote/team/foo/canvaskit/canvaskit.js')
              .readAsStringSync(),
          'runtime-js');
      expect(
          File('${temp.path}/remote/team/foo/flutter_bootstrap.js')
              .readAsStringSync(),
          original);
      expect(
          calls()
              .where((c) => c.take(3).join(' ') == 'storage blob upload-batch')
              .any((c) => c.join(' ').contains('team/_morphix/canvaskit/')),
          isFalse);
    });
  }
}
