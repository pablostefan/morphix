import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory temp;
  late File log, inventory;
  setUp(() {
    temp = Directory.systemTemp.createTempSync('azure_bucket_');
    log = File('${temp.path}/calls');
    inventory = File('${temp.path}/inventory')..writeAsStringSync('[]');
    File('${temp.path}/az').writeAsStringSync(r'''#!/usr/bin/env python3
import json, os, sys
args = sys.argv[1:]
with open(os.environ['AZ_LOG'], 'a') as f:
    f.write(json.dumps(args) + '\n')
if args[:3] == ['storage', 'blob', 'upload-batch']:
    source = args[args.index('--source') + 1]
    files = [os.path.relpath(os.path.join(root, name), source) for root, _, names in os.walk(source) for name in names]
    with open(os.environ['AZ_LOG'], 'a') as f: f.write(json.dumps(['FILES'] + files) + '\n')
if args[:3] == ['storage', 'blob', 'list']:
    if os.environ.get('AZ_FAIL_LIST') == '1': sys.exit(1)
    if os.environ.get('AZ_MALFORMED') == '1': print('not json'); sys.exit(0)
    prefix = args[args.index('--prefix') + 1]
    print(json.dumps([item for item in json.load(open(os.environ['AZ_INVENTORY'])) if item['name'].startswith(prefix)]))
elif args[:3] == ['storage', 'blob', 'download-batch']:
    dest = args[args.index('--destination') + 1]
    pattern = args[args.index('--pattern') + 1].rstrip('*')
    if pattern.endswith('morphix_manifest.json'):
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
  final target = BucketTarget(
    context: CiContext(provider: CiProvider.github, event: CiEvent.pullRequestClosed,
        branch: 'foo', sha: args[0] == 'stale' ? 'previous' : 'current'),
    config: MorphixCiConfig(rootDir: dir,
    previews: const PreviewsConfig(target: PreviewTargetKind.bucket,
      bucket: BucketConfig(provider: BucketProvider.azure, name: 'web',
        account: 'account', prefix: 'team'))), workDir: dir);
  switch (args[0]) {
    case 'publish':
      await target.publish(site: Directory('$dir/site'), slug: 'foo', studio: null);
    case 'list':
      print('SLUGS:${(await target.listSlugs()).join(',')}');
    case 'stale':
      await target.remove('foo');
    case 'remove':
      await target.removeAll(['foo', 'main', 'morphix-playground-static', 'other', 'forged']);
  }
}
''');
  });
  tearDown(() => temp.deleteSync(recursive: true));
  Future<ProcessResult> run(String action, {bool failList = false}) =>
      Process.run('dart', [
        '--packages=${File('.dart_tool/package_config.json').absolute.path}',
        '${temp.path}/runner.dart',
        action,
        temp.path,
      ], environment: {
        'PATH': '${temp.path}:${Platform.environment['PATH']}',
        'AZ_LOG': log.path,
        'AZ_INVENTORY': inventory.path,
        if (failList) 'AZ_FAIL_LIST': '1',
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
}
