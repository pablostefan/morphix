import 'dart:convert';
import 'dart:io';

import 'package:morphix/src/ci/ci_cuts.dart';
import 'package:morphix/src/ci/ci_impact_center.dart';
import 'package:morphix/src/ci/ci_release_notifications.dart';

/// Run the production filters and serializers, replacing transport entirely.
Future<Map<String, Object?>> simulate(String event, {bool fail = false}) async {
  const destinations = {
    'teams': ['LOCAL']
  };
  const environment = {'LOCAL': 'https://localhost.invalid/teams'};
  const studio = 'https://studio.invalid/';
  final logs = <String>[];
  Map<String, Object?>? envelope;
  Future<void> capture(Uri _, Map<String, Object?> body) async {
    envelope = body;
    if (fail) throw const HttpException('Simulated failure');
  }

  switch (event) {
    case 'pr':
    case 'low':
      await sendPrNotifications(
          number: '42',
          changedComponents: 3,
          risk: event == 'low' ? 'low' : 'high',
          studioUrl: '$studio?pr=42',
          destinations: destinations,
          modes: const {'teams': 'high_risk'},
          dryRun: false,
          environment: environment,
          post: capture,
          log: logs.add);
    case 'rc':
      await sendImpactCutDiffReleaseNotifications(
          diff: ImpactCutDiff(
              generatedAt: DateTime.now().toUtc().toIso8601String(),
              from: const ImpactCutRefMeta(
                  id: 'previous',
                  label: 'RC 2',
                  ref: 'v1.1.0-rc.2',
                  sha: 'abc123'),
              to: const ImpactCutRefMeta(
                  id: 'current',
                  label: 'RC 3',
                  ref: 'v1.1.0-rc.3',
                  sha: 'def456'),
              risk: const ImpactRiskResult(
                  level: ImpactRiskLevels.high, reasons: ['global_change']),
              summary: const ImpactCutDiffSummary(
                  prsCount: 2,
                  componentsAdded: 1,
                  componentsModified: 3,
                  componentsRemoved: 0,
                  tokensChanged: 2,
                  internalImpacted: 8,
                  pagesImpacted: 2),
              historyAvailable: true),
          destinations: destinations,
          studioUrl: '$studio?view=impact&section=cuts&to=current',
          dryRun: false,
          environment: environment,
          post: capture,
          log: logs.add);
    default:
      throw ArgumentError.value(event);
  }
  return {'payload': envelope, 'logs': logs};
}

Future<void> main() async {
  const dist = 'node_modules/adaptivecards/dist';
  const files = {
    '/': 'index.html',
    '/app.js': 'app.js',
    '/adaptivecards.js': '$dist/adaptivecards.min.js',
    '/adaptivecards.css': '$dist/adaptivecards.css',
  };
  File asset(String name) => File.fromUri(Platform.script.resolve(name));
  if (!files.values.every((name) => asset(name).existsSync())) {
    stderr.writeln('Execute npm ci --ignore-scripts em tool/teams_local.');
    exitCode = 1;
    return;
  }
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 8794);
  stdout.writeln(
      'Morphix • Teams local http://${server.address.address}:${server.port}');
  await for (final request in server) {
    final response = request.response;
    response.headers.set('Content-Security-Policy',
        "default-src 'self'; style-src 'self' 'unsafe-inline'; frame-ancestors 'none'; object-src 'none'");
    response.headers.set('Cache-Control', 'no-store');
    final path = request.uri.path;
    final file = files[path];
    try {
      if (request.method != 'GET' ||
          request.headers.value('host') != '127.0.0.1:${server.port}') {
        response.statusCode = 403;
      } else if (file != null) {
        response.headers.contentType = ContentType('text',
            file.split('.').last == 'js' ? 'javascript' : file.split('.').last,
            charset: 'utf-8');
        await response.addStream(asset(file).openRead());
      } else if (const ['/pr', '/low', '/rc'].contains(path)) {
        response.headers.contentType = ContentType.json;
        response.write(jsonEncode(await simulate(path.substring(1),
            fail: request.uri.queryParameters['fail'] == '1')));
      } else {
        response.statusCode = 404;
      }
    } catch (_) {
      if (!response.headers.chunkedTransferEncoding) response.statusCode = 500;
    } finally {
      await response.close();
    }
  }
}
