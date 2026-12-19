import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'ci_cuts.dart';
import 'ci_impact_center.dart';

const _requestTimeout = Duration(seconds: 10);

/// Sends one team's governance summary to its configured destinations.
Future<void> sendGovernanceNotifications({
  required String title,
  required String summary,
  required String? studioUrl,
  required Map<String, List<String>> destinations,
  required bool dryRun,
  required void Function(String) log,
  String event = 'morphix.governance.alert',
  String logLabel = 'Governance',
  Map<String, String>? environment,
  Future<void> Function(Uri, Map<String, Object?>) post = _postNotification,
  int retryAttempts = 1,
}) async {
  final targets = <({String provider, String environmentName})>[];
  for (final entry in destinations.entries) {
    if (!_supportedProviders.contains(entry.key)) {
      _logSafely(log, '$logLabel notification skipped: unsupported provider.');
      continue;
    }
    for (final name in entry.value) {
      if (!_validEnvironmentName(name)) {
        _logSafely(log,
            '$logLabel notification skipped for ${entry.key}: invalid environment name.');
        continue;
      }
      targets.add((provider: entry.key, environmentName: name));
    }
  }
  if (dryRun) {
    _logSafely(log,
        '$logLabel notification dry run: ${targets.length} destination(s).');
    return;
  }

  final env = environment ?? Platform.environment;
  final studioUri = _httpsUri(studioUrl);
  if (studioUrl != null && studioUri == null) {
    _logSafely(log, '$logLabel notification: invalid Studio link omitted.');
  }
  var sent = 0;
  for (final target in targets) {
    final uri = _httpsUri(env[target.environmentName]);
    if (uri == null) {
      _logSafely(log,
          '$logLabel notification skipped for ${target.provider}: invalid endpoint.');
      continue;
    }
    try {
      await _postWithRetry(
        uri,
        _governancePayload(target.provider, title, summary, studioUri, event),
        post,
        retryAttempts,
      );
      sent++;
    } catch (_) {
      // Exception text may contain a webhook URL or other secret.
      _logSafely(log, '$logLabel notification failed for ${target.provider}.');
    }
  }
  _logSafely(log, '$logLabel notifications sent: $sent/${targets.length}.');
}

Map<String, Object?> _governancePayload(String provider, String title,
    String summary, Uri? studioUri, String event) {
  // Avoid Slack mentions and markup in user-controlled labels.
  String safeText(String value) => value
      .replaceAll(RegExp(r'[\x00-\x1f\x7f<>@]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final safeTitle = safeText(title);
  final safeSummary = safeText(summary);
  final payload = switch (provider) {
    'teams' => {
        'type': 'message',
        'attachments': [
          {
            'contentType': 'application/vnd.microsoft.card.adaptive',
            'content': {
              r'$schema': 'http://adaptivecards.io/schemas/adaptive-card.json',
              'type': 'AdaptiveCard',
              'version': '1.4',
              'body': [
                {
                  'type': 'TextBlock',
                  'text': safeTitle,
                  'weight': 'Bolder',
                  'wrap': true
                },
                {'type': 'TextBlock', 'text': safeSummary, 'wrap': true},
              ],
              if (studioUri != null)
                'actions': [
                  {
                    'type': 'Action.OpenUrl',
                    'title': 'Abrir Studio',
                    'url': studioUri.toString()
                  },
                ],
            },
          },
        ],
      },
    'slack' => {
        'text':
            '$safeTitle\n$safeSummary${studioUri == null ? '' : '\n<${studioUri.toString()}|Abrir Studio>'}',
        'unfurl_links': false,
      },
    _ => {
        'event': event,
        'title': safeTitle,
        'summary': safeSummary,
        if (studioUri != null) 'studioUrl': studioUri.toString(),
      },
  };
  final key = sha256
      .convert(utf8.encode('$event\n$safeTitle\n$safeSummary\n$studioUri'))
      .toString();
  return {...payload, 'idempotencyKey': key};
}

Future<void> _postWithRetry(
  Uri uri,
  Map<String, Object?> payload,
  Future<void> Function(Uri, Map<String, Object?>) post,
  int attempts,
) async {
  final count = attempts.clamp(1, 3);
  for (var attempt = 1; attempt <= count; attempt++) {
    try {
      await post(uri, payload);
      return;
    } catch (error) {
      final transient = error is TimeoutException ||
          (error is SocketException && error is! HandshakeException) ||
          (error is _NotificationFailure && error.transient);
      if (!transient || attempt == count) rethrow;
      await Future<void>.delayed(Duration(milliseconds: 100 * attempt));
    }
  }
}

/// Sends a PR summary after publication. A missing impact report is unknown,
/// not low risk; high-risk-only destinations must not receive it.
Future<void> sendPrNotifications({
  required String number,
  required int changedComponents,
  required String? risk,
  required String? studioUrl,
  required Map<String, List<String>> destinations,
  required Map<String, String> modes,
  required bool dryRun,
  required void Function(String) log,
  Map<String, String>? environment,
  Future<void> Function(Uri, Map<String, Object?>) post = _postNotification,
  int retryAttempts = 1,
}) async {
  final selected = <String, List<String>>{};
  for (final entry in destinations.entries) {
    final mode = modes[entry.key];
    if (mode == 'always' ||
        (mode == 'changed_only' && changedComponents > 0) ||
        (mode == 'high_risk' && risk == ImpactRiskLevels.high)) {
      selected[entry.key] = entry.value;
    }
  }
  if (selected.isEmpty) return;
  await sendGovernanceNotifications(
    title: 'Morphix · PR #${_safeLabel(number)}',
    summary:
        '$changedComponents componentes alterados · risco ${risk == null ? 'indisponível' : _riskLabel(_safeRisk(risk))}',
    studioUrl: studioUrl,
    destinations: selected,
    dryRun: dryRun,
    log: log,
    event: 'morphix.pull_request.published',
    logLabel: 'PR',
    environment: environment,
    post: post,
    retryAttempts: retryAttempts,
  );
}

/// Sends the safe summary of a published release cut to configured webhooks.
///
/// [destinations] maps `teams`, `slack`, or `webhook` to environment variable
/// names containing HTTPS webhook URLs. Secrets are read only from
/// [environment] (or the process environment when omitted), and are never
/// included in log messages.
Future<void> sendImpactCutDiffReleaseNotifications({
  required ImpactCutDiff diff,
  required Map<String, List<String>> destinations,
  String? studioUrl,
  required bool dryRun,
  Map<String, String>? environment,
  void Function(String message)? log,
  Future<void> Function(Uri, Map<String, Object?>) post = _postNotification,
  int retryAttempts = 1,
}) async {
  final safeLog = log ?? _discardLog;
  final targets = <({String provider, String environmentName})>[];
  for (final entry in destinations.entries) {
    if (!_supportedProviders.contains(entry.key)) {
      _logSafely(
          safeLog, 'Release notification skipped: unsupported provider.');
      continue;
    }
    for (final name in entry.value) {
      if (!_validEnvironmentName(name)) {
        _logSafely(
          safeLog,
          'Release notification skipped for ${entry.key}: invalid environment name.',
        );
        continue;
      }
      targets.add((provider: entry.key, environmentName: name));
    }
  }

  if (dryRun) {
    _logSafely(
      safeLog,
      'Release notification dry run: ${_safePreview(diff)}; '
      '${targets.length} destination(s).',
    );
    return;
  }

  final env = environment ?? Platform.environment;
  final studioUri = _httpsUri(studioUrl);
  if (targets.isNotEmpty && studioUri == null) {
    _logSafely(
      safeLog,
      'Release notifications skipped: Studio link must use HTTPS.',
    );
    return;
  }

  var sent = 0;
  for (final target in targets) {
    final rawUrl = env[target.environmentName];
    final uri = _httpsUri(rawUrl);
    if (uri == null) {
      _logSafely(
        safeLog,
        'Release notification skipped for ${target.provider}: invalid endpoint.',
      );
      continue;
    }

    try {
      await _postWithRetry(
        uri,
        _payload(target.provider, diff, studioUri!),
        post,
        retryAttempts,
      );
      sent++;
    } on _NotificationFailure catch (failure) {
      _logSafely(
        safeLog,
        'Release notification failed for ${target.provider}: ${failure.message}.',
      );
    } catch (_) {
      // Never surface exception text: it may contain a webhook URL or secret.
      _logSafely(
        safeLog,
        'Release notification failed for ${target.provider}.',
      );
    }
  }
  _logSafely(safeLog, 'Release notifications sent: $sent/${targets.length}.');
}

const _supportedProviders = {'teams', 'slack', 'webhook'};
final _environmentNamePattern = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');

bool _validEnvironmentName(String name) =>
    _environmentNamePattern.hasMatch(name);

Uri? _httpsUri(String? value) {
  if (value == null || value.trim().isEmpty) return null;
  try {
    final uri = Uri.parse(value.trim());
    if (uri.scheme.toLowerCase() != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment) {
      return null;
    }
    return uri;
  } on FormatException {
    return null;
  }
}

Map<String, Object?> _payload(
  String provider,
  ImpactCutDiff diff,
  Uri studioUri,
) {
  final comparisonAvailable = diff.from != null && diff.historyAvailable;
  final comparison = diff.from == null
      ? 'first cut'
      : diff.historyAvailable
          ? 'available'
          : 'history unavailable';
  final releaseLabel = _safeLabel(diff.to.label);
  final baseLabel = diff.from == null ? null : _safeLabel(diff.from!.label);
  final interval =
      baseLabel == null ? releaseLabel : '$baseLabel → $releaseLabel';
  final risk =
      comparisonAvailable ? _safeRisk(diff.risk.level) : 'not available';
  final summary = <String, Object?>{
    'release': releaseLabel,
    'base': baseLabel,
    'comparison': comparison,
    'risk': risk,
    'pullRequests': comparisonAvailable ? _count(diff.summary.prsCount) : null,
    'componentsAdded':
        comparisonAvailable ? _count(diff.summary.componentsAdded) : null,
    'componentsModified':
        comparisonAvailable ? _count(diff.summary.componentsModified) : null,
    'componentsRemoved':
        comparisonAvailable ? _count(diff.summary.componentsRemoved) : null,
    'tokensChanged':
        comparisonAvailable ? _count(diff.summary.tokensChanged) : null,
    'impactedItems':
        comparisonAvailable ? _count(diff.summary.internalImpacted) : null,
    'pagesImpacted':
        comparisonAvailable ? _count(diff.summary.pagesImpacted) : null,
    'studioUrl': studioUri.toString(),
  };

  final payload = switch (provider) {
    'teams' => {
        'type': 'message',
        'attachments': [
          {
            'contentType': 'application/vnd.microsoft.card.adaptive',
            'content': {
              r'$schema': 'http://adaptivecards.io/schemas/adaptive-card.json',
              'type': 'AdaptiveCard',
              'version': '1.4',
              'body': [
                {
                  'type': 'TextBlock',
                  'text': 'Morphix · $interval',
                  'weight': 'Bolder',
                  'wrap': true,
                },
                {
                  'type': 'FactSet',
                  'facts': [
                    {
                      'title': 'Comparação',
                      'value': _comparisonLabel(comparison)
                    },
                    {'title': 'Risco', 'value': _riskLabel(risk)},
                    if (comparisonAvailable) ...[
                      {
                        'title': 'Pull requests',
                        'value': '${summary['pullRequests']}'
                      },
                      {
                        'title': 'Componentes adicionados',
                        'value': '${summary['componentsAdded']}'
                      },
                      {
                        'title': 'Componentes alterados',
                        'value': '${summary['componentsModified']}'
                      },
                      {
                        'title': 'Componentes removidos',
                        'value': '${summary['componentsRemoved']}'
                      },
                      {
                        'title': 'Tokens alterados',
                        'value': '${summary['tokensChanged']}'
                      },
                      {
                        'title': 'Itens impactados',
                        'value': '${summary['impactedItems']}'
                      },
                      {
                        'title': 'Páginas impactadas',
                        'value': '${summary['pagesImpacted']}'
                      },
                    ],
                  ],
                },
              ],
              'actions': [
                {
                  'type': 'Action.OpenUrl',
                  'title': 'Abrir Studio',
                  'url': summary['studioUrl'],
                },
              ],
            },
          },
        ],
      },
    'slack' => {
        'text': 'Corte publicado: $interval · '
            '${comparisonAvailable ? 'risco ${_riskLabel(risk)} · ' : '${_comparisonLabel(comparison)} · '}'
            '${comparisonAvailable ? '${summary['pullRequests']} PRs · ${summary['componentsAdded']} adicionados, ${summary['componentsModified']} alterados, ${summary['componentsRemoved']} removidos · ${summary['tokensChanged']} tokens · ${summary['impactedItems']} itens impactados · ${summary['pagesImpacted']} páginas · ' : ''}'
            '<${summary['studioUrl']}|Abrir Studio>',
        'unfurl_links': false,
      },
    _ => {
        'event': 'morphix.release_cut.published',
        ...summary,
      },
  };
  final key = sha256
      .convert(
          utf8.encode('morphix.release_cut.published\n${jsonEncode(summary)}'))
      .toString();
  return {...payload, 'idempotencyKey': key};
}

String _safeLabel(String value) {
  // Keep a narrow set of display characters: no mention or markup syntax.
  final cleaned = value
      .replaceAll(RegExp(r'[^A-Za-z0-9 ._-]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (cleaned.isEmpty) return 'Release cut';
  return cleaned.length <= 80 ? cleaned : cleaned.substring(0, 80);
}

String _safeRisk(String value) => switch (value) {
      ImpactRiskLevels.low => 'low',
      ImpactRiskLevels.medium => 'medium',
      ImpactRiskLevels.high => 'high',
      _ => 'unknown',
    };

int _count(int value) => value < 0 ? 0 : value;

Future<void> _postNotification(Uri uri, Map<String, Object?> payload) async {
  final client = HttpClient()..connectionTimeout = _requestTimeout;
  try {
    final request = await client.postUrl(uri).timeout(_requestTimeout);
    request.followRedirects = false;
    request.headers.contentType = ContentType.json;
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    request.headers.set(HttpHeaders.userAgentHeader, 'morphix-ci');
    request.write(jsonEncode(payload));
    final response = await request.close().timeout(_requestTimeout);
    await response.drain<void>().timeout(_requestTimeout);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _NotificationFailure('non-success response',
          transient: response.statusCode == 408 ||
              response.statusCode == 429 ||
              response.statusCode >= 500 && response.statusCode <= 599);
    }
  } on TimeoutException {
    throw const _NotificationFailure('request timed out', transient: true);
  } on HandshakeException {
    throw const _NotificationFailure('network error');
  } on SocketException {
    throw const _NotificationFailure('network error', transient: true);
  } on HttpException {
    throw const _NotificationFailure('network error');
  } finally {
    client.close(force: true);
  }
}

class _NotificationFailure implements Exception {
  const _NotificationFailure(this.message, {this.transient = false});

  final String message;
  final bool transient;
}

String _comparisonLabel(String comparison) => switch (comparison) {
      'first cut' => 'primeiro corte',
      'history unavailable' => 'histórico indisponível',
      _ => 'disponível',
    };

String _riskLabel(String risk) => switch (risk) {
      'low' => 'baixo',
      'medium' => 'médio',
      'high' => 'alto',
      'not available' => 'indisponível',
      _ => 'indeterminado',
    };

String _safePreview(ImpactCutDiff diff) {
  final label = _safeLabel(diff.to.label);
  if (diff.from == null) {
    return 'prévia $label; primeiro corte, comparação indisponível';
  }
  if (!diff.historyAvailable) {
    return 'prévia $label; histórico indisponível';
  }
  return 'prévia $label; risco ${_riskLabel(_safeRisk(diff.risk.level))}; '
      '${_count(diff.summary.prsCount)} PRs; '
      '${_count(diff.summary.componentsAdded)} componentes adicionados, '
      '${_count(diff.summary.componentsModified)} alterados, '
      '${_count(diff.summary.componentsRemoved)} removidos; '
      '${_count(diff.summary.tokensChanged)} tokens; '
      '${_count(diff.summary.internalImpacted)} itens impactados; '
      '${_count(diff.summary.pagesImpacted)} páginas impactadas';
}

void _discardLog(String _) {}

void _logSafely(void Function(String) log, String message) {
  try {
    log(message);
  } catch (_) {
    // A notification logger must not affect CI completion.
  }
}
