/// Anthropic Messages API provider over raw HTTP (`dart:io`), with
/// structured output (`output_config.format`), timeout and retry with
/// backoff. No SDK dependency: `packages/morphix` stays light.
library;

import 'dart:convert';
import 'dart:math' as math;

import '../ci_explain.dart' show redactSecretsInText;
import 'provider.dart';

/// API version header sent on every request.
const anthropicApiVersion = '2026-10-21';

const _defaultBaseUrl = 'https://api.anthropic.com';

class AnthropicProvider implements AiProvider {
  AnthropicProvider({
    required String apiKey,
    required this.model,
    String baseUrl = '',
    AiHttpPost post = ioHttpPost,
    this.timeout = const Duration(seconds: 90),
    this.maxRetries = 2,
    Future<void> Function(Duration)? sleep,
  }) : _apiKey = apiKey,
       _post = post,
       _sleep = sleep ?? Future<void>.delayed,
       _url = Uri.parse(
         '${baseUrl.isEmpty ? _defaultBaseUrl : baseUrl}/v1/messages',
       );

  final String _apiKey;
  final AiHttpPost _post;
  final Future<void> Function(Duration) _sleep;
  final Uri _url;
  final Duration timeout;
  final int maxRetries;

  @override
  String get name => 'anthropic';

  @override
  final String model;

  /// Body of the Messages API request (also printed by `--dry-run`).
  Map<String, Object?> requestBody(AiRequest r) => {
    'model': model,
    'max_tokens': r.maxOutputTokens,
    'system': r.system,
    'messages': [
      {'role': 'user', 'content': r.user},
    ],
    'output_config': {
      'format': {'type': 'json_schema', 'schema': r.schema},
      if (r.effort.isNotEmpty) 'effort': r.effort,
    },
  };

  @override
  Future<AiCompletion> complete(AiRequest request) async {
    final body = jsonEncode(requestBody(request));
    final headers = {
      'x-api-key': _apiKey,
      'anthropic-version': anthropicApiVersion,
    };
    for (var attempt = 0; ; attempt++) {
      AiHttpResponse res;
      try {
        res = await _post(_url, headers, body, timeout);
      } on AiProviderException catch (e) {
        if (!e.retryable || attempt >= maxRetries) {
          throw AiProviderException(_clean(e.message), status: e.status);
        }
        await _sleep(_backoff(attempt, null));
        continue;
      }
      if (res.status >= 200 && res.status < 300) return _parse(res.body);
      final retryable =
          res.status == 408 ||
          res.status == 409 ||
          res.status == 429 ||
          res.status >= 500;
      if (!retryable || attempt >= maxRetries) {
        throw AiProviderException(
          'Anthropic returned ${res.status}${_errorText(res.body)}.',
          status: res.status,
        );
      }
      await _sleep(_backoff(attempt, res.headers['retry-after']));
    }
  }

  AiCompletion _parse(String text) {
    Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      throw const AiProviderException('Anthropic answered with invalid JSON.');
    }
    if (json is! Map) {
      throw const AiProviderException('Anthropic answered with no message.');
    }
    final stop = '${json['stop_reason'] ?? ''}';
    final usage = json['usage'] is Map ? json['usage'] as Map : const {};
    final out = StringBuffer();
    for (final block in (json['content'] as List?) ?? const []) {
      if (block is Map && block['type'] == 'text') out.write(block['text']);
    }
    if (stop == 'refusal') {
      throw const AiProviderException('The model declined the request.');
    }
    return AiCompletion(
      text: out.toString(),
      inputTokens: (usage['input_tokens'] as num?)?.toInt() ?? 0,
      outputTokens: (usage['output_tokens'] as num?)?.toInt() ?? 0,
      stopReason: stop,
    );
  }

  /// `: <type>: <message>` of an API error body, short and without secrets.
  String _errorText(String body) {
    try {
      final json = jsonDecode(body);
      if (json is Map && json['error'] is Map) {
        final e = json['error'] as Map;
        final msg = _clean('${e['type'] ?? ''}: ${e['message'] ?? ''}');
        return msg.length > 200 ? ': ${msg.substring(0, 199)}…' : ': $msg';
      }
    } on FormatException {
      // Not JSON (proxy page): say nothing more.
    }
    return '';
  }

  /// Never lets the key (or anything key-shaped) reach a log or a note.
  String _clean(String s) {
    var out = s;
    if (_apiKey.isNotEmpty) out = out.replaceAll(_apiKey, '[redacted]');
    return redactSecretsInText(out);
  }

  Duration _backoff(int attempt, String? retryAfter) {
    final asked = int.tryParse(retryAfter ?? '');
    if (asked != null && asked >= 0) {
      return Duration(seconds: math.min(asked, 30));
    }
    return Duration(milliseconds: 1000 * (1 << attempt));
  }
}
