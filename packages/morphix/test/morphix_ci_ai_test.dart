import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ai/anthropic.dart';
import 'package:morphix/src/ci/ai/narrate.dart';
import 'package:morphix/src/ci/ai/on_demand.dart';
import 'package:morphix/src/ci/ai/prompt.dart';
import 'package:morphix/src/ci/ai/provider.dart';
import 'package:morphix/src/ci/ai/redact.dart';
import 'package:morphix/src/ci/ai/validate.dart';
import 'package:morphix/src/ci/ci_config.dart';
import 'package:morphix/src/ci/ci_context.dart';
import 'package:morphix/src/ci/ci_diff.dart';
import 'package:morphix/src/ci/ci_errors.dart';
import 'package:morphix/src/ci/ci_explain.dart';
import 'package:morphix/src/ci/ci_report.dart';

/// Provider double: answers [text] (or throws [error]) and keeps the
/// requests it received. No network.
class FakeAiProvider implements AiProvider {
  FakeAiProvider({
    this.text = '{"components":[]}',
    this.error,
    this.inputTokens = 100,
    this.outputTokens = 50,
  });

  String text;
  AiProviderException? error;
  final int inputTokens;
  final int outputTokens;
  final requests = <AiRequest>[];

  @override
  String get name => 'fake';

  @override
  String get model => 'fake-model';

  @override
  Future<AiCompletion> complete(AiRequest request) async {
    requests.add(request);
    final e = error;
    if (e != null) throw e;
    return AiCompletion(
      text: text,
      inputTokens: inputTokens,
      outputTokens: outputTokens,
      stopReason: 'end_turn',
    );
  }
}

// ---------------------------------------------------------------------------
// Fixtures
// ---------------------------------------------------------------------------

/// Head lines: L10 context, L11 padding, L12 color, L13 context, L50 radius.
/// Base lines: B11 padding, B12 color, B50 radius (second hunk).
final _buttonPatch = [
  '@@ -10,4 +10,4 @@',
  ' ctx',
  '-  padding: EdgeInsets.all(8),',
  '-  color: Color(0xFF2196F3),',
  '+  padding: EdgeInsets.all(16),',
  '+  color: Color(0xFF4CAF50),',
  ' tail',
  '@@ -50,1 +50,1 @@',
  '-  radius: 4,',
  '+  radius: 9,',
].join('\n');

const _buttonPath = 'lib/src/ds_button.dart';

FileDiff _diff(String path, String patch) => FileDiff.fromPatch(path, patch);

Map<String, Object?> _component(
  String id, {
  double percent = 6.8,
  String status = 'changed',
  List<String> files = const [_buttonPath],
  List<Map<String, Object?>> literals = const [],
}) => {
  'verdict': 'review',
  'confidence': 'high',
  'headline': 'Padding changed in $id',
  'reasons': const [],
  'deterministic': {
    'outcome': ExplainOutcomes.explained,
    'evidence': 'imports',
    'partial': false,
    'visual': {'status': status, 'maxContentDiffPercent': percent},
    'stories': [
      {'id': 'primary', 'name': 'Primary', 'percent': percent, 'themes': []},
    ],
    'path': const [],
    'files': [
      for (final f in files) {'path': f},
    ],
    'literals': literals,
  },
};

Map<String, Object?> _explainJson(Map<String, Map<String, Object?>> comps) => {
  'evidence': 'imports',
  'components': comps,
};

AiPrompt _prompt({
  Map<String, Object?>? explain,
  List<FileDiff>? diffs,
  AiConfig config = const AiConfig(language: 'fr-CA'),
  String prTitle = '',
  String prBody = '',
}) => buildAiPrompt(
  explain: explain ?? _explainJson({'ds_button': _component('ds_button')}),
  diffs: diffs ?? [_diff(_buttonPath, _buttonPatch)],
  config: config,
  prTitle: prTitle,
  prBody: prBody,
);

/// An answer entry for `ds_button`; override any field.
Map<String, Object?> _entry({
  String component = 'ds_button',
  String headline = 'Padding grows from 8 to 16',
  List<Map<String, Object?>>? causes,
  List<String> affects = const ['primary'],
  String note = '',
}) => {
  'component': component,
  'headline': headline,
  'causes': causes ?? [_cause()],
  'affects': affects,
  'note': note,
};

Map<String, Object?> _cause({
  String file = _buttonPath,
  int line = 11,
  int baseLine = 11,
  String before = 'EdgeInsets.all(8)',
  String after = 'EdgeInsets.all(16)',
}) => {
  'file': file,
  'line': line,
  'baseLine': baseLine,
  'before': before,
  'after': after,
};

String _answer(List<Map<String, Object?>> entries) =>
    jsonEncode({'components': entries});

AiValidation _validate(List<Map<String, Object?>> entries) =>
    validateAiOutput(_answer(entries), _prompt().facts);

/// The only entry is discarded for a reason that is not `missing`.
void _expectDiscarded(Map<String, Object?> entry) {
  final v = _validate([entry]);
  expect(v.narrations, isEmpty);
  expect(v.discarded['ds_button'], isNotNull);
  expect(v.discarded['ds_button'], isNot('missing'));
}

// The explain fixture of the A0 tests, to build a real `explain.json`.
const _prDiff = r'''
diff --git a/lib/src/ds_button.dart b/lib/src/ds_button.dart
index 1111111..2222222 100644
--- a/lib/src/ds_button.dart
+++ b/lib/src/ds_button.dart
@@ -38,9 +38,10 @@ class DsButton extends StatelessWidget {
     return Container(
-      padding: EdgeInsets.all(8),
-      color: Color(0xFF2196F3),
-      borderRadius: BorderRadius.circular(DsRadius.md),
+      padding: EdgeInsets.symmetric(horizontal: 12),
+      color: Color(0xFF4CAF50),
+      borderRadius: BorderRadius.circular(DsRadius.pill),
+      elevation: 2,
       duration: const Duration(milliseconds: 200),
-      shadow: true,
       child: child,
     );
diff --git a/lib/src/ds_card.dart b/lib/src/ds_card.dart
--- a/lib/src/ds_card.dart
+++ b/lib/src/ds_card.dart
@@ -1,4 +1,5 @@
-/// Old doc.
+/// New doc
+/// with two lines.
 class DsCard {
-  final int a = 1;  // trailing
+  final int a   = 1;
 }
''';

Map<String, Object?> _fixtureComponent(String id, String title, String path) =>
    {
      'id': id,
      'title': title,
      'sourcePaths': [path],
      'stories': [
        {'id': 'primary', 'name': 'Primary'},
      ],
    };

Map<String, Object?> _realExplainJson(List<FileDiff> files) {
  final head = [
    _fixtureComponent('ds_button', 'Button', 'lib/src/ds_button.dart'),
    _fixtureComponent('ds_card', 'Card', 'lib/src/ds_card.dart'),
  ];
  return explainChanges(
    sha: 'head1',
    baseSha: 'base1',
    changes: {
      'ds_button': ComponentChange.modified,
      'ds_card': ComponentChange.modified,
    },
    head: head,
    base: head,
    report: {
      'summary': {'changedComponents': 1, 'maxContentDiffPercent': 6.8},
      'components': {
        'ds_button': {
          'status': 'changed',
          'maxContentDiffPercent': 6.8,
          'stories': {
            'primary': {
              'status': 'changed',
              'contentDiffPercent': 6.8,
              'variants': {
                'light': {'status': 'changed'},
                'dark': {'status': 'changed'},
              },
            },
          },
        },
        'ds_card': {'status': 'unchanged', 'maxContentDiffPercent': 0},
      },
    },
    changedFiles: [for (final f in files) f.path],
    loadDiffs: (paths) => [
      for (final f in files)
        if (paths.contains(f.path)) f,
    ],
    readFile: (path) => null,
  ).toJson();
}

// ---------------------------------------------------------------------------
// Anthropic provider
// ---------------------------------------------------------------------------

const _fakeKey = 'sk-ant-api03-FAKEKEY0123456789abcdef';

class _Call {
  _Call(this.url, this.headers, this.body);

  final Uri url;
  final Map<String, String> headers;
  final String body;
}

String _okBody({String stop = 'end_turn', String text = '{"components":[]}'}) =>
    jsonEncode({
      'content': [
        {'type': 'text', 'text': text},
      ],
      'stop_reason': stop,
      'usage': {'input_tokens': 321, 'output_tokens': 45},
    });

/// Provider whose HTTP answers come from [responses] (the last one repeats).
({AnthropicProvider provider, List<_Call> calls, List<Duration> sleeps})
_anthropic(List<AiHttpResponse> responses, {int maxRetries = 2}) {
  final calls = <_Call>[];
  final sleeps = <Duration>[];
  final provider = AnthropicProvider(
    apiKey: _fakeKey,
    model: 'claude-test',
    maxRetries: maxRetries,
    post: (url, headers, body, timeout) async {
      calls.add(_Call(url, headers, body));
      final i = calls.length - 1;
      return responses[i < responses.length ? i : responses.length - 1];
    },
    sleep: (d) async => sleeps.add(d),
  );
  return (provider: provider, calls: calls, sleeps: sleeps);
}

const _request = AiRequest(
  system: 'rules',
  user: '{}',
  schema: aiOutputSchema,
  maxOutputTokens: 777,
);

void main() {
  group('AnthropicProvider', () {
    test('request body, headers and usage', () async {
      final t = _anthropic([AiHttpResponse(200, _okBody())]);
      final out = await t.provider.complete(_request);

      final call = t.calls.single;
      expect(call.url.toString(), 'https://api.anthropic.com/v1/messages');
      expect(call.headers['x-api-key'], _fakeKey);
      expect(call.headers['anthropic-version'], '2026-10-21');
      final body = jsonDecode(call.body) as Map<String, Object?>;
      expect(body['model'], 'claude-test');
      expect(body['max_tokens'], 777);
      expect(body['system'], 'rules');
      final messages = body['messages'] as List;
      expect((messages.first as Map)['role'], 'user');
      expect((messages.first as Map)['content'], '{}');
      final format = (body['output_config'] as Map)['format'] as Map;
      expect(format['type'], 'json_schema');
      expect(format['schema'], isA<Map>());
      expect((body['output_config'] as Map).containsKey('effort'), isFalse);

      expect(out.text, '{"components":[]}');
      expect(out.inputTokens, 321);
      expect(out.outputTokens, 45);
      expect(out.stopReason, 'end_turn');
    });

    test('effort is sent only when it is not empty', () {
      final t = _anthropic([AiHttpResponse(200, _okBody())]);
      const withEffort = AiRequest(
        system: 's',
        user: 'u',
        schema: aiOutputSchema,
        effort: 'low',
      );
      final body = t.provider.requestBody(withEffort);
      expect((body['output_config'] as Map)['effort'], 'low');
    });

    test('baseUrl override and the provider factory', () async {
      final calls = <Uri>[];
      final provider = createAiProvider(
        const AiConfig(
          provider: AiProviders.anthropic,
          model: 'm',
          baseUrl: 'https://proxy.example.com',
        ),
        apiKey: _fakeKey,
        post: (url, headers, body, timeout) async {
          calls.add(url);
          return AiHttpResponse(200, _okBody());
        },
      );
      expect(provider.name, 'anthropic');
      expect(provider.model, 'm');
      await provider.complete(_request);
      expect(calls.single.toString(), 'https://proxy.example.com/v1/messages');
    });

    test('429 and 529 retry up to maxRetries', () async {
      for (final status in [429, 529]) {
        final t = _anthropic([AiHttpResponse(status, '{}')]);
        await expectLater(
          t.provider.complete(_request),
          throwsA(
            isA<AiProviderException>().having((e) => e.status, 'status', status),
          ),
        );
        // 1 attempt + 2 retries, with a wait before each retry.
        expect(t.calls, hasLength(3));
        expect(t.sleeps, hasLength(2));
      }
    });

    test('a retry that succeeds returns the completion', () async {
      final t = _anthropic([
        AiHttpResponse(429, '{}'),
        AiHttpResponse(200, _okBody()),
      ]);
      final out = await t.provider.complete(_request);
      expect(out.inputTokens, 321);
      expect(t.calls, hasLength(2));
    });

    test('maxRetries 0 never retries', () async {
      final t = _anthropic([AiHttpResponse(529, '{}')], maxRetries: 0);
      await expectLater(
        t.provider.complete(_request),
        throwsA(isA<AiProviderException>()),
      );
      expect(t.calls, hasLength(1));
      expect(t.sleeps, isEmpty);
    });

    test('400 does not retry', () async {
      final t = _anthropic([AiHttpResponse(400, '{}')]);
      await expectLater(
        t.provider.complete(_request),
        throwsA(
          isA<AiProviderException>().having((e) => e.status, 'status', 400),
        ),
      );
      expect(t.calls, hasLength(1));
      expect(t.sleeps, isEmpty);
    });

    test('retry-after: 3 waits 3 seconds', () async {
      final t = _anthropic([
        AiHttpResponse(429, '{}', headers: {'retry-after': '3'}),
        AiHttpResponse(200, _okBody()),
      ]);
      await t.provider.complete(_request);
      expect(t.sleeps, [const Duration(seconds: 3)]);
    });

    test('without retry-after the wait backs off', () async {
      final t = _anthropic([AiHttpResponse(529, '{}')]);
      await expectLater(
        t.provider.complete(_request),
        throwsA(isA<AiProviderException>()),
      );
      expect(t.sleeps, [
        const Duration(seconds: 1),
        const Duration(seconds: 2),
      ]);
    });

    test('the error message never holds the key', () async {
      final echo = jsonEncode({
        'error': {
          'type': 'authentication_error',
          'message': 'invalid x-api-key: $_fakeKey',
        },
      });
      final t = _anthropic([AiHttpResponse(401, echo)]);
      await expectLater(
        t.provider.complete(_request),
        throwsA(
          isA<AiProviderException>()
              .having((e) => e.message, 'message', isNot(contains(_fakeKey)))
              .having((e) => e.message, 'message', contains('401'))
              .having(
                (e) => e.toString(),
                'toString',
                isNot(contains(_fakeKey)),
              ),
        ),
      );
    });

    test('a transport error that echoes the key is cleaned', () async {
      final provider = AnthropicProvider(
        apiKey: _fakeKey,
        model: 'm',
        maxRetries: 0,
        post: (url, headers, body, timeout) async =>
            throw const AiProviderException('connect failed for $_fakeKey'),
      );
      await expectLater(
        provider.complete(_request),
        throwsA(
          isA<AiProviderException>().having(
            (e) => e.message,
            'message',
            isNot(contains(_fakeKey)),
          ),
        ),
      );
    });

    test('stop_reason refusal is an AiProviderException', () async {
      final t = _anthropic([
        AiHttpResponse(200, _okBody(stop: 'refusal', text: '')),
      ]);
      await expectLater(
        t.provider.complete(_request),
        throwsA(isA<AiProviderException>()),
      );
    });

    test('a body that is not JSON is an AiProviderException', () async {
      final t = _anthropic([AiHttpResponse(200, '<html>proxy</html>')]);
      await expectLater(
        t.provider.complete(_request),
        throwsA(isA<AiProviderException>()),
      );
    });

    test('an unknown provider name is rejected', () {
      expect(
        () => createAiProvider(
          const AiConfig(provider: 'other'),
          apiKey: _fakeKey,
        ),
        throwsArgumentError,
      );
    });
  });

  // -------------------------------------------------------------------------
  // Redaction
  // -------------------------------------------------------------------------

  group('globToRegExp', () {
    test('**/*.env crosses folders and matches none', () {
      final r = globToRegExp('**/*.env');
      expect(r.hasMatch('x.env'), isTrue);
      expect(r.hasMatch('a/b/x.env'), isTrue);
      expect(r.hasMatch('a/b/x.env.bak'), isFalse);
      expect(r.hasMatch('a/b/x.txt'), isFalse);
    });

    test('lib/**/secrets/** matches with and without a middle folder', () {
      final r = globToRegExp('lib/**/secrets/**');
      expect(r.hasMatch('lib/a/secrets/k.dart'), isTrue);
      expect(r.hasMatch('lib/secrets/k.dart'), isTrue);
      expect(r.hasMatch('lib/a/b/secrets/deep/k.dart'), isTrue);
      expect(r.hasMatch('lib/asecrets/k.dart'), isFalse);
      expect(r.hasMatch('other/secrets/k.dart'), isFalse);
    });

    test('a glob without / matches the file name in any folder', () {
      final r = globToRegExp('pubspec.yaml');
      expect(r.hasMatch('pubspec.yaml'), isTrue);
      expect(r.hasMatch('packages/a/pubspec.yaml'), isTrue);
      expect(r.hasMatch('packages/a/pubspec.yaml.bak'), isFalse);
    });

    test('* and ? stay inside one folder', () {
      expect(globToRegExp('lib/*.dart').hasMatch('lib/a.dart'), isTrue);
      expect(globToRegExp('lib/*.dart').hasMatch('lib/a/b.dart'), isFalse);
      expect(globToRegExp('lib/a?.dart').hasMatch('lib/ab.dart'), isTrue);
      expect(globToRegExp('lib/a?.dart').hasMatch('lib/a/.dart'), isFalse);
    });

    test('regex characters of the glob are literal', () {
      final r = globToRegExp('lib/a+b.dart');
      expect(r.hasMatch('lib/a+b.dart'), isTrue);
      expect(r.hasMatch('lib/aab.dart'), isFalse);
    });
  });

  group('RedactionPolicy', () {
    final policy = RedactionPolicy(const []);

    test('the fixed list is always excluded', () {
      expect(policy.excludes('.env'), isTrue);
      expect(policy.excludes('app/.env.local'), isTrue);
      expect(policy.excludes('android/key.properties'), isTrue);
      expect(policy.excludes('android/app/google-services.json'), isTrue);
      expect(policy.excludes('ios/Runner/GoogleService-Info.plist'), isTrue);
      expect(policy.excludes('certs/server.pem'), isTrue);
    });

    test('paths are normalized', () {
      expect(policy.excludes(r'android\key.properties'), isTrue);
      expect(policy.excludes('./.env'), isTrue);
    });

    test('ordinary files are not excluded', () {
      expect(policy.excludes('lib/src/ds_button.dart'), isFalse);
      expect(policy.excludes('pubspec.yaml'), isFalse);
    });

    test('ai.redact globs add to the fixed list', () {
      final custom = RedactionPolicy(const ['lib/private/**', '  ']);
      expect(custom.excludes('lib/private/a.dart'), isTrue);
      expect(custom.excludes('.env'), isTrue);
      expect(custom.excludes('lib/public/a.dart'), isFalse);
    });

    test('line redacts secret-shaped values', () {
      expect(policy.line("apiKey = 'abc'"), contains(redactedValue));
      expect(policy.line("final padding = 8;"), "final padding = 8;");
    });
  });

  group('redactSecretsInText', () {
    test('credential-shaped values are replaced', () {
      final gh = redactSecretsInText('token: ${'ghp_${'a' * 36}'}');
      expect(gh, isNot(contains('ghp_')));
      expect(gh, contains(redactedValue));

      final sk = redactSecretsInText('key sk-abcdefghijklmnopqrstu end');
      expect(sk, isNot(contains('sk-abc')));
      expect(sk, contains(redactedValue));

      final url = redactSecretsInText('git clone https://user:s3cr3t@host.io/r');
      expect(url, isNot(contains('s3cr3t')));
      expect(url, isNot(contains('user:')));
    });

    test('strings assigned to secret-looking names are replaced', () {
      expect(
        redactSecretsInText("apiKey = 'abc'"),
        "apiKey = '$redactedValue'",
      );
      expect(
        redactSecretsInText('"clientSecret": "x"'),
        '"clientSecret": "$redactedValue"',
      );
      expect(
        redactSecretsInText("const refreshToken = 'abc123';"),
        "const refreshToken = '$redactedValue';",
      );
    });

    test('lookalike names are kept', () {
      expect(
        redactSecretsInText("passwordLabel = 'Senha'"),
        "passwordLabel = 'Senha'",
      );
      expect(
        redactSecretsInText("const colorToken = 'primary';"),
        "const colorToken = 'primary';",
      );
    });

    test('an empty text is returned as is', () {
      expect(redactSecretsInText(''), '');
    });
  });

  // -------------------------------------------------------------------------
  // Prompt
  // -------------------------------------------------------------------------

  group('buildAiPrompt', () {
    test('from a real explain.json only changed components enter', () {
      final explain = _realExplainJson(parseUnifiedDiff(_prDiff));
      final prompt = buildAiPrompt(
        explain: explain,
        diffs: parseUnifiedDiff(_prDiff),
        config: const AiConfig(),
      );
      expect(prompt.facts.components.keys, ['ds_button']);
      final f = prompt.facts.components['ds_button']!;
      expect(f.storyIds, contains('primary'));
      expect(f.files.keys, contains('lib/src/ds_button.dart'));
      expect(f.files['lib/src/ds_button.dart']!.first.added, contains(39));
      expect(prompt.request.user, contains('ds_button'));
      expect(prompt.request.user, isNot(contains('ds_card')));
    });

    test('min_diff_percent leaves out small visual diffs', () {
      final explain = _explainJson({
        'big': _component('big', percent: 6.8),
        'small': _component('small', percent: 0.2),
        'same': _component('same', status: 'unchanged', percent: 0),
      });
      final prompt = _prompt(
        explain: explain,
        config: const AiConfig(minDiffPercent: 0.5),
      );
      expect(prompt.facts.components.keys, ['big']);
      expect(
        _prompt(
          explain: explain,
          config: const AiConfig(minDiffPercent: 10),
        ).isEmpty,
        isTrue,
      );
    });

    test('max_components cuts the rest and lists it in cut', () {
      final explain = _explainJson({
        'a': _component('a'),
        'b': _component('b'),
        'c': _component('c'),
      });
      final prompt = _prompt(
        explain: explain,
        config: const AiConfig(maxComponents: 2),
      );
      expect(prompt.facts.components.keys, ['a', 'b']);
      expect(prompt.cut, ['c']);
    });

    test('a low max_input_tokens cuts the diff and the citable lines', () {
      final patch = [
        '@@ -0,0 +1,100 @@',
        for (var i = 1; i <= 100; i++) '+line $i of the padding code',
      ].join('\n');
      final prompt = _prompt(
        diffs: [_diff(_buttonPath, patch)],
        config: const AiConfig(maxInputTokens: 100),
      );
      expect(prompt.request.user, contains('(diff cut to fit the budget)'));
      final added = prompt.facts.components['ds_button']!
          .files[_buttonPath]!.first.added;
      expect(added, isNotEmpty);
      expect(added.length, lessThan(100));
      expect(added.containsKey(1), isTrue);
      expect(added.containsKey(100), isFalse);
      // Only what was written can be cited.
      for (final n in added.keys) {
        expect(prompt.request.user, contains('+L$n| line $n of'));
      }
    });

    test('files in ai.redact and the fixed list never reach the prompt', () {
      final explain = _explainJson({
        'ds_button': _component(
          'ds_button',
          files: [
            _buttonPath,
            'lib/private/token.dart',
            'android/key.properties',
          ],
          literals: [
            {
              'file': 'lib/private/token.dart',
              'line': 1,
              'kind': 'number',
              'before': '1',
              'after': '2',
            },
          ],
        ),
      });
      final prompt = _prompt(
        explain: explain,
        diffs: [
          _diff(_buttonPath, _buttonPatch),
          _diff('lib/private/token.dart', '@@ -1,1 +1,1 @@\n-a = 1\n+a = 2'),
          _diff('android/key.properties', '@@ -1,1 +1,1 @@\n-k = 1\n+k = 2'),
        ],
        config: const AiConfig(redact: ['lib/private/**']),
      );
      final user = prompt.request.user;
      expect(user, isNot(contains('lib/private')));
      expect(user, isNot(contains('key.properties')));
      expect(user, contains(_buttonPath));
      expect(user, contains('"filesNotSent": 2'));
      final files = prompt.facts.components['ds_button']!.files;
      expect(files.keys, [_buttonPath]);
    });

    test('a line with a secret is sent redacted and cited redacted', () {
      final patch = [
        '@@ -1,1 +1,2 @@',
        " ctx",
        "+  final apiKey = 'abc123SECRET';",
        '+  final t = "ghp_${'A' * 30}";',
      ].join('\n');
      final prompt = _prompt(diffs: [_diff(_buttonPath, patch)]);
      final user = prompt.request.user;
      expect(user, isNot(contains('abc123SECRET')));
      expect(user, isNot(contains('ghp_AAAA')));
      expect(user, contains(redactedValue));
      final added = prompt.facts.components['ds_button']!
          .files[_buttonPath]!.first.added;
      expect(added.values.join(), isNot(contains('abc123SECRET')));
      expect(added.values.join(), contains(redactedValue));
    });

    test('PR title and description only with include_pr_description', () {
      final on = _prompt(
        prTitle: 'Tighten the padding',
        prBody: 'Token ${'ghp_${'b' * 30}'} stays out',
        config: const AiConfig(includePrDescription: true),
      );
      expect(on.request.user, contains('pullRequest'));
      expect(on.request.user, contains('Tighten the padding'));
      expect(on.request.user, isNot(contains('ghp_bbbb')));

      final off = _prompt(
        prTitle: 'Tighten the padding',
        prBody: 'body text',
        config: const AiConfig(includePrDescription: false),
      );
      expect(off.request.user, isNot(contains('pullRequest')));
      expect(off.request.user, isNot(contains('Tighten the padding')));
      expect(off.request.user, isNot(contains('body text')));
    });

    test('the system text holds the configured language and the schema', () {
      final prompt = _prompt(config: const AiConfig(language: 'fr-CA'));
      expect(prompt.request.system, contains('fr-CA'));
      expect(prompt.request.schema, aiOutputSchema);
    });

    test('the effort of the config goes to the request', () {
      final prompt = _prompt(config: const AiConfig(effort: 'low'));
      expect(prompt.request.effort, 'low');
    });
  });

  // -------------------------------------------------------------------------
  // Validation
  // -------------------------------------------------------------------------

  group('validateAiOutput', () {
    test('a valid citation is accepted', () {
      final v = _validate([_entry(note: 'Check the padding.')]);
      expect(v.discarded, isEmpty);
      final n = v.narrations['ds_button']!;
      expect(n.headline, 'Padding grows from 8 to 16');
      expect(n.causes.single.line, 11);
      expect(n.causes.single.baseLine, 11);
      expect(n.causes.single.before, 'EdgeInsets.all(8)');
      expect(n.causes.single.after, 'EdgeInsets.all(16)');
      expect(n.affects, ['primary']);
      expect(n.note, 'Check the padding.');
    });

    test('before and after may be only a part of the line', () {
      final v = _validate([
        _entry(causes: [_cause(before: '8', after: '16')]),
      ]);
      expect(v.narrations, contains('ds_button'));
    });

    test('whitespace differences are tolerated', () {
      final v = _validate([
        _entry(causes: [_cause(after: 'EdgeInsets.all( 16 )')]),
      ]);
      expect(v.narrations, contains('ds_button'));
    });

    test('only the Head side cited: before comes from the same hunk', () {
      final v = _validate([
        _entry(causes: [_cause(baseLine: 0, before: '8')]),
      ]);
      expect(v.narrations, contains('ds_button'));
    });

    test('only the Base side cited is accepted', () {
      final v = _validate([
        _entry(causes: [_cause(line: 0, after: '16')]),
      ]);
      expect(v.narrations, contains('ds_button'));
    });

    test('an answer with no causes is accepted', () {
      final v = _validate([_entry(causes: const [])]);
      expect(v.narrations['ds_button']!.causes, isEmpty);
    });

    test('a line that does not exist is discarded', () {
      _expectDiscarded(_entry(causes: [_cause(line: 999)]));
    });

    test('a Base line that does not exist is discarded', () {
      _expectDiscarded(_entry(causes: [_cause(baseLine: 999)]));
    });

    test('a file that was not sent is discarded', () {
      _expectDiscarded(_entry(causes: [_cause(file: 'lib/other.dart')]));
    });

    test('a context line cannot be cited', () {
      _expectDiscarded(_entry(causes: [_cause(line: 10, after: 'ctx')]));
      _expectDiscarded(_entry(causes: [_cause(baseLine: 10, before: 'ctx')]));
    });

    test('after that is not in the cited line is discarded', () {
      _expectDiscarded(
        _entry(causes: [_cause(line: 11, after: 'Color(0xFF4CAF50)')]),
      );
    });

    test('before that is not in the cited Base line is discarded', () {
      _expectDiscarded(
        _entry(causes: [_cause(baseLine: 11, before: 'Color(0xFF2196F3)')]),
      );
    });

    test('line and baseLine of different hunks are discarded', () {
      _expectDiscarded(
        _entry(
          causes: [_cause(line: 50, baseLine: 11, before: '8', after: '9')],
        ),
      );
    });

    test('before and after both empty are discarded', () {
      _expectDiscarded(_entry(causes: [_cause(before: '', after: '')]));
      _expectDiscarded(_entry(causes: [_cause(before: '  ', after: ' ')]));
    });

    test('before or after over 120 characters are discarded', () {
      final long = 'x' * 121;
      _expectDiscarded(_entry(causes: [_cause(after: long)]));
      _expectDiscarded(_entry(causes: [_cause(before: long)]));
    });

    test('a cause with neither line nor baseLine is discarded', () {
      _expectDiscarded(_entry(causes: [_cause(line: 0, baseLine: 0)]));
    });

    test('a headline with a number that is not in the facts is discarded', () {
      final v = _validate([_entry(headline: 'Padding grows to 777')]);
      expect(v.narrations, isEmpty);
      expect(v.discarded['ds_button'], contains('number'));
    });

    test('an empty headline is discarded', () {
      _expectDiscarded(_entry(headline: '   '));
    });

    test('a number invented in the note empties the note only', () {
      final v = _validate([_entry(note: 'It affects 777 stories.')]);
      expect(v.discarded, isEmpty);
      expect(v.narrations['ds_button']!.note, '');
      expect(v.narrations['ds_button']!.headline, 'Padding grows from 8 to 16');
    });

    test('affects with an unknown story id is dropped', () {
      final v = _validate([
        _entry(affects: const ['primary', 'ghost', 'primary']),
      ]);
      expect(v.narrations['ds_button']!.affects, ['primary']);
    });

    test('a component that was not asked for is ignored', () {
      final v = _validate([_entry(), _entry(component: 'ghost')]);
      expect(v.narrations.keys, ['ds_button']);
      expect(v.discarded, isEmpty);
    });

    test('a repeated component is discarded', () {
      final v = _validate([_entry(), _entry()]);
      expect(v.narrations, isEmpty);
      expect(v.discarded['ds_button'], 'answered twice');
    });

    test('a component that is missing is marked missing', () {
      final v = _validate(const []);
      expect(v.narrations, isEmpty);
      expect(v.discarded['ds_button'], 'missing');
    });

    test('a discarded component does not stop the others', () {
      final explain = _explainJson({
        'ds_button': _component('ds_button'),
        'ds_card': _component('ds_card'),
      });
      final facts = _prompt(explain: explain).facts;
      final v = validateAiOutput(
        _answer([
          _entry(headline: 'Padding grows to 777'),
          _entry(component: 'ds_card', affects: const ['primary']),
        ]),
        facts,
      );
      expect(v.narrations.keys, ['ds_card']);
      expect(v.discarded.keys, ['ds_button']);
    });

    test('text that is not JSON is an AiOutputException', () {
      expect(
        () => validateAiOutput('here is my answer', _prompt().facts),
        throwsA(isA<AiOutputException>()),
      );
    });

    test('JSON without a components list is an AiOutputException', () {
      expect(
        () => validateAiOutput('{"items":[]}', _prompt().facts),
        throwsA(isA<AiOutputException>()),
      );
      expect(
        () => validateAiOutput('[]', _prompt().facts),
        throwsA(isA<AiOutputException>()),
      );
    });

    test('causes that is not a list is discarded', () {
      final v = validateAiOutput(
        jsonEncode({
          'components': [
            {..._entry(), 'causes': 'none'},
          ],
        }),
        _prompt().facts,
      );
      expect(v.narrations, isEmpty);
      expect(v.discarded['ds_button'], isNotNull);
    });
  });

  group('cleanAiText', () {
    test('removes URLs', () {
      expect(
        cleanAiText('see https://evil.example/x?a=1 now', 100),
        'see now',
      );
      expect(cleanAiText('go to www.evil.example today', 100), 'go to today');
    });

    test('removes line breaks and control characters', () {
      expect(cleanAiText('a\nb\r\n\tc\u0000d', 100), 'a b c d');
    });

    test('cuts at max with an ellipsis', () {
      final out = cleanAiText('a' * 50, 10);
      expect(out.length, 10);
      expect(out.endsWith('…'), isTrue);
    });

    test('a short text is kept', () {
      expect(cleanAiText('  Padding  grows ', 100), 'Padding grows');
    });
  });

  // -------------------------------------------------------------------------
  // narrateExplain
  // -------------------------------------------------------------------------

  group('narrateExplain', () {
    final explain = _explainJson({'ds_button': _component('ds_button')});
    final diffs = [_diff(_buttonPath, _buttonPatch)];
    const config = AiConfig(model: 'fake-model');

    test('returns the narrations with the tokens', () async {
      final provider = FakeAiProvider(text: _answer([_entry()]));
      final out = await narrateExplain(
        explain: explain,
        diffs: diffs,
        config: config,
        provider: provider,
      );
      expect(out.provider, 'fake');
      expect(out.model, 'fake-model');
      expect(out.narrations.keys, ['ds_button']);
      expect(out.inputTokens, 100);
      expect(out.outputTokens, 50);
      expect(out.called, isTrue);
      expect(out.hasNarrations, isTrue);
      expect(provider.requests, hasLength(1));
      expect(provider.requests.single.user, contains('ds_button'));
      final json = out.toJson();
      expect(json['narrated'], 1);
      expect(json['usage'], {'inputTokens': 100, 'outputTokens': 50});
    });

    test('a partly valid answer keeps the valid ones', () async {
      final both = _explainJson({
        'ds_button': _component('ds_button'),
        'ds_card': _component('ds_card'),
      });
      final provider = FakeAiProvider(
        text: _answer([_entry(headline: 'Grows to 777')]),
      );
      final out = await narrateExplain(
        explain: both,
        diffs: diffs,
        config: config,
        provider: provider,
      );
      expect(out.narrations, isEmpty);
      expect(out.discarded.keys, ['ds_button', 'ds_card']);
      expect(out.discarded['ds_card'], 'missing');
      expect(out.called, isTrue);
    });

    test('an invalid answer is MX-703', () async {
      final provider = FakeAiProvider(text: 'not json');
      await expectLater(
        narrateExplain(
          explain: explain,
          diffs: diffs,
          config: config,
          provider: provider,
        ),
        throwsA(
          isA<MorphixCiError>().having((e) => e.code.code, 'code', 'MX-703'),
        ),
      );
    });

    test('a provider failure is MX-702', () async {
      final provider = FakeAiProvider(
        error: const AiProviderException('rate limited', status: 429),
      );
      await expectLater(
        narrateExplain(
          explain: explain,
          diffs: diffs,
          config: config,
          provider: provider,
        ),
        throwsA(
          isA<MorphixCiError>()
              .having((e) => e.code.code, 'code', 'MX-702')
              .having((e) => e.detail, 'detail', contains('rate limited')),
        ),
      );
    });

    test('without candidates the provider is not called', () async {
      final provider = FakeAiProvider();
      final out = await narrateExplain(
        explain: _explainJson({
          'ds_button': _component('ds_button', status: 'unchanged', percent: 0),
        }),
        diffs: diffs,
        config: config,
        provider: provider,
      );
      expect(provider.requests, isEmpty);
      expect(out.called, isFalse);
      expect(out.hasNarrations, isFalse);
      expect(out.inputTokens, 0);
    });
  });

  group('aiApiKey', () {
    const config = AiConfig(apiKeyEnv: 'TEAM_AI_KEY');

    test('reads only the variable named in ai.api_key_env', () {
      expect(
        aiApiKey(config, {'TEAM_AI_KEY': 'k-123', 'MORPHIX_AI_KEY': 'other'}),
        'k-123',
      );
      expect(aiApiKey(config, {'MORPHIX_AI_KEY': 'other'}), isNull);
      expect(aiApiKey(config, const {}), isNull);
    });

    test('an empty or blank value is absent', () {
      expect(aiApiKey(config, {'TEAM_AI_KEY': r'$(TEAM_AI_KEY)'}), isNull);
      expect(aiApiKey(config, {'TEAM_AI_KEY': ''}), isNull);
      expect(aiApiKey(config, {'TEAM_AI_KEY': '  \n'}), isNull);
    });
  });

  group('mdAiText', () {
    test('escapes Markdown and mentions', () {
      expect(mdAiText('@user'), '@​user');
      expect(mdAiText('<img src=x>'), r'\<img src=x\>');
      expect(mdAiText('a|b `c` *d*'), r'a\|b \`c\` \*d\*');
    });
  });

  // -------------------------------------------------------------------------
  // /morphix explain
  // -------------------------------------------------------------------------

  group('explainCommandPattern', () {
    test('recognizes /morphix explain with and without a component', () {
      final bare = explainCommandPattern.firstMatch('/morphix explain');
      expect(bare, isNotNull);
      expect(bare!.group(1), '');
      final named = explainCommandPattern.firstMatch(
        '/morphix explain DsButton',
      );
      expect(named, isNotNull);
      expect(named!.group(1), 'DsButton');
      expect(
        explainCommandPattern.hasMatch('/Morphix   explain'),
        isTrue,
      );
    });

    test('does not recognize other commands', () {
      expect(explainCommandPattern.hasMatch('/morphix approve'), isFalse);
      expect(explainCommandPattern.hasMatch('/morphix explained'), isFalse);
      expect(explainCommandPattern.hasMatch('please /morphix explain'), isFalse);
    });
  });

  group('PublishedPreview.fromStudioUrl', () {
    const ctx = CiContext(
      provider: CiProvider.github,
      event: CiEvent.pullRequest,
      branch: 'feat/a',
      sha: 'head1234567890abc',
      baseBranch: 'main',
      baseSha: 'base1234567890abc',
      prNumber: '7',
      repoSlug: 'o/r',
    );

    test('reads site and head from a StudioLinks.compare URL', () {
      final url = StudioLinks(
        siteUrl: 'https://cdn.example.com/ds',
        ctx: ctx,
        changedIds: const ['ds_button'],
      ).compare(diff: true);
      final preview = PublishedPreview.fromStudioUrl(url)!;
      expect(preview.siteUrl, 'https://cdn.example.com/ds');
      expect(preview.headSlug, ctx.branchSlug);
      expect(
        preview.explainUrl('head1234567890abc').toString(),
        'https://cdn.example.com/ds/${ctx.branchSlug}/morphix-explain/'
        'explain.json?v=head12345678',
      );
    });

    test('rejects http', () {
      expect(
        PublishedPreview.fromStudioUrl(
          'http://cdn.example.com/ds/?compare=1&head=feat-a',
        ),
        isNull,
      );
    });

    test('rejects a head slug with / or ..', () {
      for (final head in ['a%2Fb', '..', 'a%2F..%2Fb', 'x%2F']) {
        expect(
          PublishedPreview.fromStudioUrl(
            'https://cdn.example.com/ds/?compare=1&head=$head',
          ),
          isNull,
          reason: head,
        );
      }
    });

    test('rejects a missing head or no query', () {
      expect(
        PublishedPreview.fromStudioUrl('https://cdn.example.com/ds/?compare=1'),
        isNull,
      );
      expect(
        PublishedPreview.fromStudioUrl('https://cdn.example.com/ds'),
        isNull,
      );
      expect(PublishedPreview.fromStudioUrl(''), isNull);
    });
  });

  group('diffsFromPullFiles', () {
    test('builds FileDiffs with the right lines from each patch', () {
      final diffs = diffsFromPullFiles([
        {
          'filename': 'lib/new.dart',
          'status': 'added',
          'patch': '@@ -0,0 +1,2 @@\n+a\n+b',
        },
        {
          'filename': 'lib/mod.dart',
          'status': 'modified',
          'patch': '@@ -5,2 +5,2 @@\n ctx\n-old\n+new',
        },
        {
          'filename': 'lib/gone.dart',
          'status': 'removed',
          'patch': '@@ -1,1 +0,0 @@\n-bye',
        },
        {
          'filename': 'lib/renamed_to.dart',
          'previous_filename': 'lib/renamed_from.dart',
          'status': 'renamed',
          'patch': '@@ -1,1 +1,1 @@\n-x\n+y',
        },
        {'filename': 'assets/logo.png', 'status': 'added'},
        {'filename': 'lib/empty.dart', 'status': 'modified', 'patch': ''},
      ]);
      expect(
        [for (final d in diffs) d.path],
        [
          'lib/new.dart',
          'lib/mod.dart',
          'lib/gone.dart',
          'lib/renamed_to.dart',
        ],
      );
      expect(diffs[0].change, FileChangeKinds.added);
      expect(diffs[0].hunks.single.lines.map((l) => l.kind), ['+', '+']);
      expect(diffs[0].hunks.single.lines.map((l) => l.newLine), [1, 2]);

      expect(diffs[1].change, FileChangeKinds.modified);
      final mod = diffs[1].hunks.single.lines;
      expect(mod.map((l) => l.kind), [' ', '-', '+']);
      expect(mod[1].oldLine, 6);
      expect(mod[1].text, 'old');
      expect(mod[2].newLine, 6);
      expect(mod[2].text, 'new');

      expect(diffs[2].change, FileChangeKinds.removed);
      expect(diffs[2].hunks.single.lines.single.oldLine, 1);

      expect(diffs[3].hunks.single.lines.map((l) => l.kind), ['-', '+']);
    });

    test('an empty list gives no diffs', () {
      expect(diffsFromPullFiles(const []), isEmpty);
    });
  });

  group('selectComponent', () {
    final explain = _explainJson({
      'ds_button': _component('ds_button'),
      'ds_card': _component('ds_card'),
    });

    test('finds ds_button by DsButton', () {
      final picked = selectComponent(explain, 'DsButton')!;
      expect((picked['components'] as Map).keys, ['ds_button']);
      expect(picked['evidence'], 'imports');
    });

    test('is case and separator insensitive', () {
      expect(
        (selectComponent(explain, ' ds-card ')!['components'] as Map).keys,
        ['ds_card'],
      );
    });

    test('an empty query keeps everything', () {
      expect(selectComponent(explain, '  '), same(explain));
    });

    test('an unknown component is null', () {
      expect(selectComponent(explain, 'DsNothing'), isNull);
    });
  });

  group('buildExplainReply', () {
    final explain = _explainJson({
      'ds_button': _component('ds_button'),
      'ds_card': _component('ds_card'),
    });
    final narrated = AiExplainResult(
      provider: 'anthropic',
      model: 'claude-test',
      narrations: {
        'ds_button': AiNarration(
          component: 'ds_button',
          headline: 'Hi @user <img src=x> done',
          causes: const [
            AiCause(
              file: _buttonPath,
              line: 11,
              baseLine: 11,
              before: 'EdgeInsets.all(8)',
              after: 'EdgeInsets.all(16)',
            ),
          ],
          affects: const ['primary'],
          note: 'Check <b>this</b> @team',
        ),
      },
      discarded: const {'ds_card': 'missing'},
      inputTokens: 120,
      outputTokens: 40,
    );

    test('starts with the marker and lists every component', () {
      final reply = buildExplainReply(
        explain: explain,
        sha: '0123456789abcdef',
        ai: narrated,
      );
      expect(reply.startsWith('<!-- morphix-explain -->'), isTrue);
      expect(reply, contains('Commit `0123456`'));
      expect(reply, contains('`ds_button`'));
      expect(reply, contains('`ds_card`'));
    });

    test('escapes mentions and HTML coming from the narration', () {
      final reply = buildExplainReply(
        explain: explain,
        sha: 'abc',
        ai: narrated,
      );
      expect(reply, contains('@​user'));
      expect(reply, isNot(contains('@user')));
      expect(reply, contains(r'\<img src=x\>'));
      expect(reply, isNot(contains(RegExp(r'(?<!\\)<img'))));
      expect(reply, contains(r'\<b\>this\<\/b\>'.replaceAll(r'\/', '/')));
      expect(reply, isNot(contains('@team')));
    });

    test('lists causes and stories, and marks non narrated ones', () {
      final reply = buildExplainReply(
        explain: explain,
        sha: 'abc',
        ai: narrated,
      );
      expect(
        reply,
        contains('`$_buttonPath:11` `EdgeInsets.all(8)` → `EdgeInsets.all(16)`'),
      );
      expect(reply, contains('Stories: `primary`'));
      final lines = reply.split('\n');
      final button = lines.firstWhere((l) => l.contains('`ds_button`'));
      final card = lines.firstWhere((l) => l.contains('`ds_card`'));
      expect(button, isNot(contains('_(deterministic)_')));
      expect(card, endsWith('_(deterministic)_'));
      expect(card, contains(r'Padding changed in ds\_card'));
    });

    test('fields of the published explain.json are escaped (untrusted)', () {
      final hostile = _explainJson({
        'x`\n@org/team': {
          ..._component('ds_button'),
          'verdict': 'review\n[ok](https://evil.example) @admin',
          'headline': 'see https://evil.example\n<!-- morphix-state -->',
        },
      });
      final reply = buildExplainReply(
        explain: hostile,
        sha: 'abc',
      ).split('\n').skip(1).join('\n'); // After the marker line.
      expect(reply, isNot(contains('https://evil.example')));
      expect(reply, isNot(contains('@admin')));
      expect(reply, isNot(contains(RegExp(r'(?<!\\)<'))));
      expect(reply, isNot(contains(RegExp(r'(?<!\\)\]\('))));
      expect(reply, contains("**`x' @org/team`**"));
    });

    test('the footer has the provider, tokens and the discarded count', () {
      final reply = buildExplainReply(
        explain: explain,
        sha: 'abc',
        ai: narrated,
      );
      expect(reply, contains('anthropic `claude-test`'));
      expect(reply, contains('120 input / 40 output tokens'));
      expect(reply, contains('1 reading(s) discarded (MX-703)'));
    });

    test('without AI every component is deterministic and the problem shows',
        () {
      final reply = buildExplainReply(
        explain: explain,
        sha: 'abc',
        problem: 'MX-701: key missing @admin',
      );
      expect(reply.startsWith('<!-- morphix-explain -->'), isTrue);
      expect(reply, contains('> MX-701'));
      expect(reply, contains('@​admin'));
      expect(
        '_(deterministic)_'.allMatches(reply),
        hasLength(2),
      );
      expect(reply, isNot(contains('input /')));
    });
  });
}
