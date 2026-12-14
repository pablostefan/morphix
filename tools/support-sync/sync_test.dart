import 'dart:convert';
import 'dart:io';

import 'sync.dart';
import 'tracker.dart';

void check(bool condition, String message) {
  if (!condition) throw StateError(message);
}

Future<void> main() async {
  final root = await Directory.systemTemp.createTemp('support-sync-');
  try {
    final impact = await Directory('${root.path}/_morphix/impact')
        .create(recursive: true);
    await File('${impact.path}/index.json').writeAsString(
      '{"schemaVersion":1,"teamScope":"checkout","prs":[],"cuts":[]}',
    );
    final file = File('${impact.path}/support.json');
    const env = {
      'MORPHIX_SCOPE': 'checkout',
      'MORPHIX_SUPPORT_PROVIDER': 'github',
      'GITHUB_REPOSITORY': 'example/ui',
    };
    const tags = ['morphix-support-checkout', 'mx-component:ds_button'];
    Map<String, Object> issue(int id, List<String> labels) => {
      'number': id,
      'title': 'Button label',
      'body': 'Confidential',
      'state': 'closed',
      'labels': [
        for (final name in labels) {'name': name},
      ],
    };
    final input = [
      issue(1, tags),
      issue(2, [...tags, 'mx-status:confirmed', 'mx-pr:41', 'mx-cut:rc2']),
    ];
    Future<Object?> fake(Uri uri, {Map<String, Object?>? body}) async {
      check(uri.queryParameters['labels'] == tags.first, 'Wrong scope');
      return input;
    }

    await syncSupport(root, env, fake);
    final snapshot = await file.readAsString();
    final data = jsonDecode(snapshot);
    check(
      data['teamScope'] == 'checkout' && !snapshot.contains('Confidential'),
      'Unsafe snapshot',
    );
    final issues = data['issues'];
    check(
      issues[0]['id'] == '#2' &&
          issues[0]['fixPr'] == '41' &&
          issues[0]['cutId'] == 'rc2',
      'Missing trace',
    );
    check(issues[1]['status'] == 'pending', 'Closed does not mean confirmed');
    await syncSupport(root, env, fake);
    check(await file.readAsString() == snapshot, 'Unstable output');

    Future<void> rejects(
      Map<String, String> settings,
      TrackerRequest request,
    ) async {
      final previous = await file.readAsString();
      try {
        await syncSupport(root, settings, request);
      } on FormatException {
        check(await file.readAsString() == previous, 'Modified previous file');
        return;
      }
      throw StateError('Expected rejection');
    }

    await rejects({...env, 'MORPHIX_SCOPE': 'other'}, fake);
    await rejects({...env, 'GITHUB_REPOSITORY': 'another/ui'}, fake);
    await rejects(
      env,
      (uri, {body}) async => throw const FormatException('partial response'),
    );
    for (final bad in [
      ['mx-component:ds_button'],
      [tags.first],
      [...tags, 'mx-component:other'],
      [...tags, 'mx-pr:42'],
      [...tags, 'mx-status:confirmed', 'mx-cut:rc2'],
      [...tags, 'mx-status:excluded', 'mx-status:confirmed'],
    ]) {
      await rejects(env, (uri, {body}) async => [issue(3, bad)]);
    }
    await syncSupport(root, env, (uri, {body}) async => []);
    check(
      jsonDecode(await file.readAsString())['issues'].isEmpty,
      'Removed labels must disappear',
    );
    await file.writeAsString(
      '{"schemaVersion":1,"teamScope":"checkout","issues":[]}',
    );
    await rejects(env, fake);
    await file.delete();
    await syncSupport(
      root,
      {
        'MORPHIX_SUPPORT_PROVIDER': 'azure',
        'MORPHIX_AZURE_ORG': 'example',
        'MORPHIX_AZURE_PROJECT': 'UI Team',
        'MORPHIX_SCOPE': 'checkout',
      },
      (uri, {body}) async {
        if (uri.path.endsWith('/wiql'))
          return {
            'workItems': [
              {'id': 7},
            ],
          };
        return {
          'value': [
            {
              'id': 7,
              'fields': {
                'System.Title': 'Button label',
                'System.Tags': '${tags.join('; ')}; mx-status:excluded',
              },
            },
          ],
        };
      },
    );
    final record = jsonDecode(await file.readAsString())['issues'].single;
    check(
      record['id'] == '#7' &&
          record['status'] == 'excluded' &&
          record['url'].startsWith('https://dev.azure.com/'),
      'Invalid Azure record',
    );
  } finally {
    await root.delete(recursive: true);
  }
  stdout.writeln('Support sync tests passed.');
}
