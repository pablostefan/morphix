import 'dart:convert';
import 'dart:io';

import 'sync.dart';

Future<void> main() async {
  final temp = await Directory.systemTemp.createTemp('morphix-transport-');
  HttpServer? server;
  final client = HttpClient();
  try {
    final key = '${temp.path}/key.pem';
    final cert = '${temp.path}/cert.pem';
    final openssl = await Process.run('openssl', [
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
    if (openssl.exitCode != 0) throw StateError('openssl failed');
    final context = SecurityContext()
      ..useCertificateChain(cert)
      ..usePrivateKey(key);
    server = await HttpServer.bindSecure(
      InternetAddress.loopbackIPv4,
      0,
      context,
    );
    final requests = <String>[];
    server.listen((request) async {
      final path = request.uri.path;
      requests.add('${request.method} $path');
      if (request.headers.value('authorization') != 'Bearer test-token' ||
          request.headers.value('user-agent') != 'Morphix-support-sync') {
        request.response.statusCode = 401;
      } else if (path.endsWith('/issues')) {
        if (request.headers.value('x-github-api-version') != '2022-11-28' ||
            request.uri.queryParameters['labels'] != 'morphix-support') {
          request.response.statusCode = 400;
        } else {
          request.response.write(
            jsonEncode([
              {
                'number': 7,
                'title': 'Button broken',
                'labels': [
                  {'name': 'morphix-support'},
                  {'name': 'mx-component:ds_button'},
                ],
              },
            ]),
          );
        }
      } else if (path.endsWith('/wiql')) {
        final body = jsonDecode(await utf8.decoder.bind(request).join()) as Map;
        if (request.method != 'POST' ||
            !(body['query'] as String).contains('morphix-support')) {
          request.response.statusCode = 400;
        } else {
          request.response.write('{"workItems":[{"id":8}]}');
        }
      } else if (path.endsWith('/workitemsbatch')) {
        final body = jsonDecode(await utf8.decoder.bind(request).join()) as Map;
        if (request.method != 'POST' || (body['ids'] as List).single != 8) {
          request.response.statusCode = 400;
        } else {
          request.response.write(
            jsonEncode({
              'value': [
                {
                  'id': 8,
                  'fields': {
                    'System.Title': 'Azure issue',
                    'System.Tags': 'morphix-support; mx-component:ds_card',
                  },
                },
              ],
            }),
          );
        }
      } else if (path == '/redirect') {
        request.response.statusCode = 302;
        request.response.headers.set('location', 'https://example.invalid/');
      } else if (path == '/large') {
        for (var i = 0; i < 11; i++) {
          request.response.add(List<int>.filled(1024 * 1024, 32));
        }
      } else {
        request.response.statusCode = 403;
        request.response.write('private server details');
      }
      await request.response.close();
    });
    final port = server.port;
    client.findProxy = (_) => 'DIRECT';
    client.badCertificateCallback = (_, _, _) => true;
    client.connectionFactory = (uri, proxyHost, proxyPort) =>
        SecureSocket.startConnect(
          InternetAddress.loopbackIPv4,
          port,
          onBadCertificate: (_) => true,
        );
    final impact = Directory('${temp.path}/site/_morphix/impact');
    await impact.create(recursive: true);
    await File('${impact.path}/index.json')
        .writeAsString('{"schemaVersion":1,"prs":[],"cuts":[]}');
    final root = Directory('${temp.path}/site');
    await syncSupport(root, {
      'MORPHIX_SUPPORT_PROVIDER': 'github',
      'GITHUB_REPOSITORY': 'acme/widgets',
    }, authenticatedRequest(client, 'api.github.com', 'test-token'));
    final output = File('${impact.path}/support.json');
    final github = jsonDecode(await output.readAsString()) as Map;
    _expect((github['issues'] as List).single['id'] == '#7', 'GitHub snapshot');
    await output.delete();
    await syncSupport(root, {
      'MORPHIX_SUPPORT_PROVIDER': 'azure',
      'MORPHIX_AZURE_ORG': 'acme',
      'MORPHIX_AZURE_PROJECT': 'web',
    }, authenticatedRequest(client, 'dev.azure.com', 'test-token'));
    final before = await output.readAsString();
    _expect(
      (jsonDecode(before)['issues'] as List).single['id'] == '#8',
      'Azure snapshot',
    );
    final send = authenticatedRequest(client, 'dev.azure.com', 'test-token');
    await _throws<HttpException>(
      () => syncSupport(root, {
        'MORPHIX_SUPPORT_PROVIDER': 'azure',
        'MORPHIX_AZURE_ORG': 'acme',
        'MORPHIX_AZURE_PROJECT': 'web',
      }, authenticatedRequest(client, 'dev.azure.com', 'wrong-token')),
    );
    await _throws<HttpException>(
      () => send(Uri.https('dev.azure.com', '/redirect')),
    );
    await _throws<HttpException>(
      () => send(Uri.https('dev.azure.com', '/denied')),
    );
    await _throws<FormatException>(
      () => send(Uri.https('dev.azure.com', '/large')),
    );
    final count = requests.length;
    await _throws<FormatException>(
      () => send(Uri.https('example.invalid', '/')),
    );
    _expect(requests.length == count, 'unexpected host must not receive token');
    _expect(
      await output.readAsString() == before,
      'failures preserve snapshot',
    );
    _expect(requests.length == 7, 'redirect must not be followed');
    print('transport_test.dart: all checks passed');
  } finally {
    client.close(force: true);
    await server?.close(force: true);
    await temp.delete(recursive: true);
  }
}

Future<void> _throws<T extends Object>(Future<Object?> Function() run) async {
  try {
    await run();
  } catch (error) {
    if (error is T) return;
    rethrow;
  }
  throw StateError('Expected $T');
}

void _expect(bool condition, String message) {
  if (!condition) throw StateError(message);
}
