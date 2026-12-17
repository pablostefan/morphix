/// AI narration of the deterministic explanation (A1, BYOK).
///
/// The deterministic explanation (A0, A0.5, A0.6) stays the source of every
/// fact and of the verdict. The provider only rewrites it in plain language;
/// [narrateExplain] sends the facts as data, validates the answer and keeps
/// only narrations whose citations hold. Failures become MX-7xx and never
/// stop the explanation, the visual diff or the comment.
library;

import 'dart:io';

import '../ci_config.dart';
import '../ci_context.dart';
import '../ci_errors.dart';
import '../ci_explain.dart';
import 'cache.dart';
import 'prompt.dart';
import 'provider.dart';
import 'validate.dart';

export 'cache.dart' show AiCache, FileAiCache, aiRequestHash;
export 'prompt.dart' show AiPrompt, buildAiPrompt;
export 'provider.dart' show AiProvider, AiRequest, AiCompletion, createAiProvider;
export 'validate.dart' show AiNarration, AiCause;

/// Result of one narration call, merged into `explain.json`, the review
/// summary and the comment by [ExplainResult.withAi].
class AiExplainResult {
  const AiExplainResult({
    required this.provider,
    required this.model,
    this.narrations = const {},
    this.discarded = const {},
    this.cut = const [],
    this.inputTokens = 0,
    this.outputTokens = 0,
    this.hash,
    this.cached = false,
  });

  final String provider;
  final String model;

  /// Valid narrations by component id.
  final Map<String, AiNarration> narrations;

  /// Components whose narration was discarded (MX-703), with the reason.
  final Map<String, String> discarded;

  /// Candidates left out by the limits (`max_components`,
  /// `max_input_tokens`): they keep the deterministic text.
  final List<String> cut;
  final int inputTokens;
  final int outputTokens;

  /// Hash of the request (provider, model, rules and evidence), the key of
  /// the cache. Null when nothing was sent.
  final String? hash;

  /// The answer came from the cache: the provider was not called.
  final bool cached;

  bool get hasNarrations => narrations.isNotEmpty;

  /// The provider was called (false when no component qualified).
  bool get called =>
      inputTokens > 0 || narrations.isNotEmpty || discarded.isNotEmpty;

  /// The `ai` object of `explain.json`.
  Map<String, Object?> toJson() => {
    'provider': provider,
    'model': model,
    'usage': {'inputTokens': inputTokens, 'outputTokens': outputTokens},
    'narrated': narrations.length,
    if (discarded.isNotEmpty) 'discarded': discarded,
    if (cut.isNotEmpty) 'cut': cut,
    if (hash != null) 'hash': hash,
    if (cached) 'cached': true,
  };
}

/// The provider key from the environment variable named in
/// `ai.api_key_env`, or null when it is missing or empty.
String? aiApiKey(AiConfig config, [Map<String, String>? env]) {
  final v = resolvedSecret((env ?? Platform.environment)[config.apiKeyEnv]);
  return v.isEmpty ? null : v;
}

/// Narrates [explain] (the `explain.json` map) with [provider].
///
/// [diffs] are the unified diffs of the evidence files (from git in the CI,
/// from the GitHub API on `/morphix explain`). Throws [MorphixCiError] with
/// [MorphixCiCode.aiProviderFailed] or [MorphixCiCode.aiOutputInvalid];
/// a partly valid answer returns the valid narrations and lists the rest in
/// [AiExplainResult.discarded].
///
/// With a [cache], an answer already stored for the same request is
/// validated again against the current facts and the provider is not
/// called; only an answer that passed validation is stored.
Future<AiExplainResult> narrateExplain({
  required Map<String, Object?> explain,
  required List<FileDiff> diffs,
  required AiConfig config,
  required AiProvider provider,
  String prTitle = '',
  String prBody = '',
  AiCache? cache,
}) async {
  final prompt = buildAiPrompt(
    explain: explain,
    diffs: diffs,
    config: config,
    prTitle: prTitle,
    prBody: prBody,
  );
  if (prompt.isEmpty) {
    return AiExplainResult(
      provider: provider.name,
      model: provider.model,
      cut: prompt.cut,
    );
  }
  final hash = aiRequestHash(provider.name, provider.model, prompt.request);
  final stored = cache?.read(hash);
  final storedText = stored?['text'];
  if (storedText is String) {
    try {
      final valid = validateAiOutput(storedText, prompt.facts);
      return AiExplainResult(
        provider: provider.name,
        model: provider.model,
        narrations: valid.narrations,
        discarded: valid.discarded,
        cut: prompt.cut,
        hash: hash,
        cached: true,
      );
    } on AiOutputException {
      // A stale or damaged entry: ask the provider again.
    }
  }
  final AiCompletion answer;
  try {
    answer = await provider.complete(prompt.request);
  } on AiProviderException catch (e) {
    throw MorphixCiError.of(MorphixCiCode.aiProviderFailed, detail: e.message);
  }
  final AiValidation valid;
  try {
    valid = validateAiOutput(answer.text, prompt.facts);
  } on AiOutputException catch (e) {
    throw MorphixCiError.of(
      MorphixCiCode.aiOutputInvalid,
      detail:
          '${e.message}'
          '${answer.stopReason == 'max_tokens' ? ' (cut by max_tokens)' : ''}.',
    );
  }
  cache?.write(hash, {
    'text': answer.text,
    'inputTokens': answer.inputTokens,
    'outputTokens': answer.outputTokens,
    'stopReason': answer.stopReason,
  });
  return AiExplainResult(
    provider: provider.name,
    model: provider.model,
    narrations: valid.narrations,
    discarded: valid.discarded,
    cut: prompt.cut,
    inputTokens: answer.inputTokens,
    outputTokens: answer.outputTokens,
    hash: hash,
  );
}

/// [s] safe inside a Markdown line of the PR comment: no HTML, no
/// formatting, no table break, no @mention.
String mdAiText(String s) => s
    .replaceAllMapped(RegExp(r'[\\`*_\[\]<>|#~!]'), (m) => '\\${m[0]}')
    .replaceAll('@', '@​');
