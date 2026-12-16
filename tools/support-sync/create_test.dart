import 'dart:convert';
import 'dart:io';

import 'create.dart';

Future<void> main() async {
  final temp = await Directory.systemTemp.createTemp('morphix-create-');
  HttpServer? server;
  final client = HttpClient();
  try {
    final key = '${temp.path}/key.pem';
    final cert = '${temp.path}/cert.pem';
    final result = await Process.run('openssl', [
      'req',
      '-x509',
      '-newkey',
      'rsa:2048',
      '-nodes',
      '-days',
      '1',
      '-subj',
      '/CN=localhost',
      '-keyout',
      key,
      '-out',
      cert,
    ]);
    if (result.exitCode != 0) throw StateError('openssl failed');
    final context = SecurityContext()
      ..useCertificateChain(cert)
      ..usePrivateKey(key);
    server = await HttpServer.bindSecure(
      InternetAddress.loopbackIPv4,
      0,
      context,
    );
    var count = 0;
    server.listen((request) async {
      count++;
      final payload = jsonDecode(await utf8.decoder.bind(request).join());
      _expect(request.method == 'POST', 'method');
      _expect(
        request.headers.value('authorization') == 'Bearer create-token',
        'token',
      );
      if (request.uri.path.endsWith('/issues')) {
        _expect(
          request.headers.contentType!.mimeType == 'application/json',
          'github content type',
        );
        _expect(
          payload['title'] == 'Botão 📦' &&
              payload['body'] == '<secret> ação 📦',
          'github payload',
        );
        _expect((payload['labels'] as List).isEmpty, 'no automatic labels');
        request.response.statusCode = 201;
        request.response.write('{"number":7}');
      } else {
        _expect(
          request.headers.contentType!.mimeType ==
              'application/json-patch+json',
          'azure content type',
        );
        _expect(
          request.uri.pathSegments.last == r'$Bug',
          'azure work item type',
        );
        _expect(
          payload[1]['value'] == '<pre>&lt;secret&gt; ação 📦</pre>',
          'HTML escaped',
        );
        _expect(payload.length == 2, 'no automatic tags');
        request.response.write('{"id":8}');
      }
      await request.response.close();
    });
    final port = server.port;
    client.findProxy = (_) => 'DIRECT';
    client.connectionFactory = (uri, proxyHost, proxyPort) =>
        SecureSocket.startConnect(
          InternetAddress.loopbackIPv4,
          port,
          onBadCertificate: (_) => true,
        );
    final githubInput = {
      'provider': 'github',
      'repository': 'acme/widgets',
      'visibility': 'private',
      'title': 'Botão 📦',
      'body': '<secret> ação 📦',
    };
    final github = SupportDraft.fromJson(githubInput);
    final preview = github.preview();
    _expect(
      preview.contains('acme/widgets') &&
          preview.contains('<secret> ação 📦') &&
          preview.contains('private'),
      'preview includes destination, visibility, content',
    );
    _expect(count == 0, 'preview sends nothing');
    final draftFile = File('${temp.path}/draft.json');
    await draftFile.writeAsString(jsonEncode(githubInput));
    final cli = await Process.run(Platform.resolvedExecutable, [
      'tools/support-sync/create.dart',
      draftFile.path,
    ]);
    _expect(
      cli.exitCode == 0 && cli.stdout.toString().contains('<secret> ação 📦'),
      'CLI defaults to preview',
    );
    final nonInteractive = await Process.run(Platform.resolvedExecutable, [
      'tools/support-sync/create.dart',
      draftFile.path,
      '--create',
    ]);
    _expect(
      nonInteractive.exitCode != 0 && count == 0,
      'no noninteractive creation',
    );
    final issue = await createSupport(client, github, 'create-token');
    _expect(issue == 'https://github.com/acme/widgets/issues/7', 'GitHub URL');
    final azure = SupportDraft.fromJson({
      'provider': 'azure',
      'organization': 'acme',
      'project': 'web',
      'workItemType': 'Bug',
      'visibility': 'private',
      'title': 'Botão 📦',
      'body': '<secret> ação 📦',
    });
    final workItem = await createSupport(client, azure, 'create-token');
    _expect(
      workItem == 'https://dev.azure.com/acme/web/_workitems/edit/8',
      'Azure URL',
    );
    _expect(count == 2, 'exactly one request per creation');
    try {
      SupportDraft.fromJson({...githubInput, 'repository': 'acme/../other'});
      throw StateError('invalid destination accepted');
    } on FormatException {
      // No request was made.
    }
    _expect(count == 2, 'invalid destination rejected locally');
    print('create_test.dart: all checks passed');
  } finally {
    client.close(force: true);
    await server?.close(force: true);
    await temp.delete(recursive: true);
  }
}

void _expect(bool value, String message) {
  if (!value) throw StateError(message);
}
