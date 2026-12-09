/// Provider contract of the AI narration (phase A1 of
/// `docs/plans/ai-pr-context.md`).
///
/// The provider only turns a prompt into text. It never sees tools, never
/// decides the verdict and never writes to the PR: the caller validates the
/// output against the facts it sent (`ai/validate.dart`) and renders it.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../ci_config.dart';
import 'anthropic.dart';

/// One request to the provider: [system] holds the rules, [user] the facts
/// as data. [schema] is the JSON schema the answer must follow.
class AiRequest {
  const AiRequest({
    required this.system,
    required this.user,
    required this.schema,
    this.maxOutputTokens = 4096,
    this.effort = '',
  });

  final String system;
  final String user;
  final Map<String, Object?> schema;
  final int maxOutputTokens;

  /// Provider effort hint; empty sends none.
  final String effort;

  /// Rough input size (4 characters per token), used for the budget.
  int get estimatedInputTokens => ((system.length + user.length) / 4).ceil();
}

/// The provider answer: the raw text (JSON expected) and the token usage.
class AiCompletion {
  const AiCompletion({
    required this.text,
    this.inputTokens = 0,
    this.outputTokens = 0,
    this.stopReason = '',
  });

  final String text;
  final int inputTokens;
  final int outputTokens;

  /// Provider stop reason (`end_turn`, `max_tokens`, `refusal`...).
  final String stopReason;
}

/// The provider failed (network, HTTP error, rate limit, refusal). The
/// message never holds the key.
class AiProviderException implements Exception {
  const AiProviderException(this.message, {this.status, this.retryable = false});

  final String message;
  final int? status;
  final bool retryable;

  @override
  String toString() => message;
}

/// A model provider. One implementation per `ai.provider`.
abstract class AiProvider {
  /// `ai.provider` value (`anthropic`).
  String get name;

  /// `ai.model` value sent to the provider.
  String get model;

  Future<AiCompletion> complete(AiRequest request);
}

/// Minimal HTTP response used by the providers (testable without network).
class AiHttpResponse {
  const AiHttpResponse(this.status, this.body, {this.headers = const {}});

  final int status;
  final String body;

  /// Lower-case header names.
  final Map<String, String> headers;
}

/// Sends one POST. Replaced by a fake in tests.
typedef AiHttpPost =
    Future<AiHttpResponse> Function(
      Uri url,
      Map<String, String> headers,
      String body,
      Duration timeout,
    );

/// [AiHttpPost] over `dart:io` `HttpClient` (no extra dependency).
Future<AiHttpResponse> ioHttpPost(
  Uri url,
  Map<String, String> headers,
  String body,
  Duration timeout,
) async {
  final client = HttpClient()..connectionTimeout = timeout;
  try {
    final req = await client.postUrl(url).timeout(timeout);
    headers.forEach(req.headers.set);
    req.headers.set('User-Agent', 'morphix-ci');
    req.headers.contentType = ContentType.json;
    req.add(utf8.encode(body));
    final res = await req.close().timeout(timeout);
    final text = await res.transform(utf8.decoder).join().timeout(timeout);
    final out = <String, String>{};
    res.headers.forEach((name, values) {
      out[name.toLowerCase()] = values.join(',');
    });
    return AiHttpResponse(res.statusCode, text, headers: out);
  } on TimeoutException {
    throw const AiProviderException(
      'The provider did not answer in time.',
      retryable: true,
    );
  } on SocketException catch (e) {
    throw AiProviderException(
      'Could not reach ${url.host}: ${e.message}',
      retryable: true,
    );
  } on HttpException catch (e) {
    throw AiProviderException(
      'HTTP error talking to ${url.host}: ${e.message}',
      retryable: true,
    );
  } finally {
    client.close(force: true);
  }
}

/// The provider of [config], with the key read by the caller from the
/// environment variable named in `ai.api_key_env`.
AiProvider createAiProvider(
  AiConfig config, {
  required String apiKey,
  AiHttpPost post = ioHttpPost,
}) => switch (config.provider) {
  AiProviders.anthropic => AnthropicProvider(
    apiKey: apiKey,
    model: config.model,
    baseUrl: config.baseUrl,
    post: post,
  ),
  _ => throw ArgumentError.value(config.provider, 'ai.provider'),
};
