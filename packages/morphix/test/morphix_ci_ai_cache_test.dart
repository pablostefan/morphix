import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ai/cache.dart';
import 'package:morphix/src/ci/ai/narrate.dart';
import 'package:morphix/src/ci/ci_command.dart';
import 'package:morphix/src/ci/ci_config.dart';
import 'package:morphix/src/ci/ci_explain.dart';

const _config = AiConfig(enabled: true, model: 'model-a');

Map<String, Object?> _explain() => {
  'evidence': 'diff',
  'baseSha': 'abc',
  'components': {
    'btn': {
      'verdict': 'review',
      'confidence': 'medium',
      'headline': 'Button changed',
      'deterministic': {
        'outcome': 'code_change',
        'partial': false,
        'visual': {'status': 'changed', 'maxContentDiffPercent': 5.0},
        'stories': [
          {'id': 'btn/default', 'name': 'Default', 'percent': 5.0},
        ],
        'files': [
          {'path': 'lib/a.dart'},
        ],
        'literals': <Object?>[],
      },
    },
  },
};

List<FileDiff> _diffs([String after = 'r: 12']) => parseUnifiedDiff('''
diff --git a/lib/a.dart b/lib/a.dart
--- a/lib/a.dart
+++ b/lib/a.dart
@@ -1,3 +1,3 @@
 a
-r: 8
+$after
 b
''');

const _valid =
    '{"components":[{"component":"btn","headline":"Radius changed",'
    '"causes":[],"affects":["btn/default"],"note":""}]}';

class _FakeProvider implements AiProvider {
  _FakeProvider(this.text, {this.model = 'model-a'});

  final String text;
  int calls = 0;

  @override
  String get name => 'anthropic';

  @override
  final String model;

  @override
  Future<AiCompletion> complete(AiRequest request) async {
    calls++;
    return AiCompletion(text: text, inputTokens: 100, outputTokens: 20);
  }
}

class _MemoryCache implements AiCache {
  final entries = <String, Map<String, Object?>>{};

  @override
  Map<String, Object?>? read(String hash) => entries[hash];

  @override
  void write(String hash, Map<String, Object?> json) => entries[hash] = json;
}

Future<AiExplainResult> _narrate(
  _FakeProvider provider,
  AiCache cache, {
  List<FileDiff>? diffs,
}) => narrateExplain(
  explain: _explain(),
  diffs: diffs ?? _diffs(),
  config: _config,
  provider: provider,
  cache: cache,
);

void main() {
  group('aiRequestHash', () {
    const request = AiRequest(system: 's', user: 'u', schema: {'a': 1});

    test('is stable and 16 hex digits', () {
      final h = aiRequestHash('anthropic', 'm', request);
      expect(h, aiRequestHash('anthropic', 'm', request));
      expect(h, matches(RegExp(r'^[0-9a-f]{16}$')));
    });

    test('changes with the model, the provider and the request', () {
      final h = aiRequestHash('anthropic', 'm', request);
      expect(aiRequestHash('anthropic', 'm2', request), isNot(h));
      expect(aiRequestHash('other', 'm', request), isNot(h));
      expect(
        aiRequestHash(
          'anthropic',
          'm',
          const AiRequest(system: 's', user: 'u2', schema: {'a': 1}),
        ),
        isNot(h),
      );
    });

    test('changes when one line of the diff changes', () {
      AiRequest of(String after) => buildAiPrompt(
        explain: _explain(),
        diffs: _diffs(after),
        config: _config,
      ).request;
      expect(
        aiRequestHash('anthropic', 'm', of('r: 12')),
        aiRequestHash('anthropic', 'm', of('r: 12')),
      );
      expect(
        aiRequestHash('anthropic', 'm', of('r: 12')),
        isNot(aiRequestHash('anthropic', 'm', of('r: 13'))),
      );
    });
  });

  group('FileAiCache', () {
    late Directory tmp;
    setUp(() => tmp = Directory.systemTemp.createTempSync('morphix_ai_cache'));
    tearDown(() => tmp.deleteSync(recursive: true));

    test('round trip, creating the folder', () {
      final cache = FileAiCache('${tmp.path}/.morphix/ai-cache');
      expect(cache.read('abc'), isNull);
      cache.write('abc', {'text': 'x', 'inputTokens': 3});
      expect(cache.read('abc'), {'text': 'x', 'inputTokens': 3});
      expect(File('${tmp.path}/.morphix/ai-cache/abc.json').existsSync(), true);
    });

    test('a corrupt or non-object file is a miss, never an error', () {
      final cache = FileAiCache(tmp.path);
      File('${tmp.path}/bad.json').writeAsStringSync('{not json');
      File('${tmp.path}/list.json').writeAsStringSync('[1]');
      expect(cache.read('bad'), isNull);
      expect(cache.read('list'), isNull);
    });
  });

  group('narrateExplain with cache', () {
    test('the second call does not call the provider', () async {
      final cache = _MemoryCache();
      final provider = _FakeProvider(_valid);
      final first = await _narrate(provider, cache);
      final second = await _narrate(provider, cache);

      expect(provider.calls, 1);
      expect(first.cached, false);
      expect(first.inputTokens, 100);
      expect(second.cached, true);
      expect(second.inputTokens, 0);
      expect(second.outputTokens, 0);
      expect(second.hash, first.hash);
      expect(second.narrations.keys, first.narrations.keys);
      expect(second.narrations['btn']!.headline, 'Radius changed');
      expect(second.toJson()['cached'], true);
      expect(second.toJson()['hash'], first.hash);
      expect(first.toJson().containsKey('cached'), false);
    });

    test('another model or another diff is a miss', () async {
      final cache = _MemoryCache();
      await _narrate(_FakeProvider(_valid), cache);
      final other = _FakeProvider(_valid, model: 'model-b');
      await _narrate(other, cache);
      final changed = _FakeProvider(_valid);
      await _narrate(changed, cache, diffs: _diffs('r: 99'));
      expect(other.calls, 1);
      expect(changed.calls, 1);
    });

    test('an invalid answer is not stored', () async {
      final cache = _MemoryCache();
      final provider = _FakeProvider('not json');
      await expectLater(_narrate(provider, cache), throwsA(anything));
      expect(cache.entries, isEmpty);
      await expectLater(_narrate(provider, cache), throwsA(anything));
      expect(provider.calls, 2);
    });

    test('a stored answer that no longer validates is asked again', () async {
      final cache = _MemoryCache();
      final provider = _FakeProvider(_valid);
      final first = await _narrate(provider, cache);
      cache.entries[first.hash!] = {'text': 'garbage'};
      final again = await _narrate(provider, cache);
      expect(provider.calls, 2);
      expect(again.cached, false);
      expect(cache.entries[first.hash!]!['text'], _valid);
    });
  });

  group('aiDryRunPayload', () {
    test('holds the request, the components and the estimate', () {
      final payload = aiDryRunPayload(
        explain: _explain(),
        diffs: _diffs(),
        config: const AiConfig(
          enabled: true,
          model: 'model-a',
          apiKeyEnv: 'MORPHIX_TEST_KEY_NEVER_SET',
        ),
      );
      final request = payload['request']! as Map;
      expect(request['model'], 'model-a');
      expect(request['system'], isA<String>());
      expect(payload['components'], ['btn']);
      expect(payload['cut'], isEmpty);
      expect(payload['estimatedInputTokens'], greaterThan(0));
      final text = jsonEncode(payload);
      expect(text, contains('r: 12'));
      expect(text, isNot(contains('x-api-key')));
    });

    test('works without the key variable and without a model', () {
      expect(
        Platform.environment.containsKey('MORPHIX_TEST_KEY_NEVER_SET'),
        false,
      );
      final payload = aiDryRunPayload(
        explain: _explain(),
        diffs: const [],
        config: const AiConfig(
          enabled: true,
          apiKeyEnv: 'MORPHIX_TEST_KEY_NEVER_SET',
        ),
      );
      expect((payload['request']! as Map)['model'], '');
      expect(payload['components'], ['btn']);
    });
  });
}
