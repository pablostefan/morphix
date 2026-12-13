import 'dart:convert';
import 'dart:io';

import '../generator/morphix_hidden_catalog.dart';
import 'ci_config.dart';
import 'ci_errors.dart';
import 'ci_process.dart';
import 'ci_report.dart';
import 'ci_review.dart';

/// Knob fuzz (docs/plans/knob-fuzz.md): renders stories with boundary knob
/// values, a narrow width and large text in a generated debug test, and
/// reports overflows, layout errors and exceptions per component.

/// Folder of the knob fuzz result in the Head preview.
const fuzzDirName = 'morphix-fuzz';

/// File of the knob fuzz result, inside [fuzzDirName].
const fuzzFileName = 'fuzz.json';

/// Height of the test surface, in logical pixels. Tall enough that only a
/// component that cannot fit its own height overflows vertically.
const fuzzSurfaceHeight = 1200;

/// Severity order of the kinds, worst first (used for the headline).
const _kindOrder = [FuzzKinds.overflow, FuzzKinds.layout, FuzzKinds.exception];

/// One layout problem of a story: the same kind and message seen in
/// [cases] cases, with the first of them as [example].
class FuzzFinding {
  const FuzzFinding({
    required this.kind,
    required this.message,
    required this.cases,
    required this.example,
    this.location = '',
  });

  /// One of [FuzzKinds].
  final String kind;

  /// First line of the error, e.g. `A RenderFlex overflowed by 48 pixels on
  /// the right.`
  final String message;

  /// `lib/src/ds_button.dart:41` (relative to the repository when it can
  /// be), or empty.
  final String location;

  /// How many cases hit it.
  final int cases;

  /// The first case that hit it: `{label, width, textScale, knobs}`.
  final Map<String, Object?> example;

  /// The case in a few words: `label: long text · 320 px · 2x`.
  String get caseLabel {
    final width = example['width'];
    final scale = example['textScale'];
    return [
      '${example['label'] ?? 'default'}',
      if (width is num) '${width.round()} px',
      if (scale is num && scale != 1) '${_trimNum(scale)}x',
    ].join(' · ');
  }

  Map<String, Object?> toJson() => {
        'kind': kind,
        'message': message,
        if (location.isNotEmpty) 'location': location,
        'cases': cases,
        'example': example,
      };
}

/// Result of the fuzz of one story.
class FuzzStory {
  const FuzzStory({
    required this.component,
    required this.story,
    required this.cases,
    this.skippedCases = 0,
    this.invalid = 0,
    this.findings = const [],
  });

  final String component;
  final String story;
  final int cases;

  /// Cases left out by `fuzz.max_cases`.
  final int skippedCases;

  /// Cases whose knob values the constructor refused with an `assert`.
  final int invalid;
  final List<FuzzFinding> findings;

  Map<String, Object?> toJson() => {
        'cases': cases,
        if (skippedCases > 0) 'skippedCases': skippedCases,
        'invalid': invalid,
        'findings': [for (final f in findings) f.toJson()],
      };
}

/// What the knob fuzz found in one run.
class FuzzResult {
  const FuzzResult({
    required this.stories,
    this.done = true,
    this.truncated = false,
    this.storiesRun = 0,
    this.casesRun = 0,
    this.elapsedMs = 0,
  });

  /// Reads the JSON written by the generated test ([knobFuzzResultPath]).
  ///
  /// Only the [kinds] that count are kept. Problems with the same kind,
  /// message (numbers ignored) and location in a story become one finding.
  /// `file://` locations under [rootDir] become relative paths.
  factory FuzzResult.fromTestJson(
    Map<String, Object?> json, {
    List<String> kinds = FuzzKinds.all,
    String rootDir = '',
  }) {
    final stories = <FuzzStory>[];
    for (final raw in (json['stories'] as List?) ?? const []) {
      if (raw is! Map) continue;
      final groups = <String, List<Map<String, Object?>>>{};
      for (final p in (raw['problems'] as List?) ?? const []) {
        if (p is! Map) continue;
        final kind = '${p['kind']}';
        if (!kinds.contains(kind)) continue;
        final message = '${p['message'] ?? ''}';
        final location = _relative('${p['location'] ?? ''}', rootDir);
        final key = '$kind|${message.replaceAll(RegExp(r'\d+(\.\d+)?'), 'N')}'
            '|$location';
        groups.putIfAbsent(key, () => []).add({
          'kind': kind,
          'message': message,
          'location': location,
          'case': p['case'],
        });
      }
      stories.add(
        FuzzStory(
          component: '${raw['component']}',
          story: '${raw['story']}',
          cases: _int(raw['cases']),
          skippedCases: _int(raw['skippedCases']),
          invalid: _int(raw['invalid']),
          findings: [
            for (final g in groups.values)
              FuzzFinding(
                kind: '${g.first['kind']}',
                message: '${g.first['message']}',
                location: '${g.first['location']}',
                cases: g.length,
                example: g.first['case'] is Map
                    ? {
                        for (final e in (g.first['case'] as Map).entries)
                          '${e.key}': e.value,
                      }
                    : const {},
              ),
          ],
        ),
      );
    }
    return FuzzResult(
      stories: stories,
      done: json['done'] == true,
      truncated: json['truncated'] == true || json['done'] != true,
      storiesRun: _int(json['storiesRun']),
      casesRun: _int(json['casesRun']),
      elapsedMs: _int(json['elapsedMs']),
    );
  }

  final List<FuzzStory> stories;

  /// Whether the test got to the end (false: killed by the time limit).
  final bool done;

  /// Whether a limit (stories, time) left stories out.
  final bool truncated;
  final int storiesRun;
  final int casesRun;
  final int elapsedMs;

  /// Findings per component, in the order the stories ran.
  Map<String, List<(FuzzStory, FuzzFinding)>> get byComponent {
    final out = <String, List<(FuzzStory, FuzzFinding)>>{};
    for (final s in stories) {
      for (final f in s.findings) {
        out.putIfAbsent(s.component, () => []).add((s, f));
      }
    }
    return out;
  }

  int get findings => stories.fold(0, (sum, s) => sum + s.findings.length);

  int count(String kind) => stories.fold(
        0,
        (sum, s) => sum + s.findings.where((f) => f.kind == kind).length,
      );

  /// Contents of `morphix-fuzz/fuzz.json`.
  Map<String, Object?> toJson() {
    final components = <String, Map<String, Object?>>{};
    for (final s in stories) {
      final c = components.putIfAbsent(
        s.component,
        () => {'stories': <String, Object?>{}},
      );
      (c['stories']! as Map<String, Object?>)[s.story] = s.toJson();
    }
    return {
      'schemaVersion': 1,
      'done': done,
      'truncated': truncated,
      'storiesRun': storiesRun,
      'casesRun': casesRun,
      'elapsedMs': elapsedMs,
      'components': components,
    };
  }
}

/// Input of the generated test ([knobFuzzInputPath]).
Map<String, Object?> fuzzInput({
  required FuzzConfig fuzz,
  required DiffConfig diff,
  required List<String>? components,
}) =>
    {
      'schemaVersion': 1,
      'components': components,
      'maxStories': fuzz.maxStories,
      'maxCases': fuzz.maxCases,
      'deadlineMs': fuzz.timeoutSeconds * 1000,
      'width': diff.width,
      'height': fuzzSurfaceHeight,
      'narrowWidth': fuzz.narrowWidth,
      'textScale': fuzz.textScale,
      'longTextLength': fuzz.longTextLength,
    };

/// The components the fuzz covers: with `scope: changed`, the ones of
/// [changed] that exist in the Head ([headIds]), in that order; with `all`,
/// null (every component of the catalog).
List<String>? fuzzTargets({
  required FuzzConfig fuzz,
  required Iterable<String> changed,
  required Set<String> headIds,
}) {
  if (fuzz.scope == FuzzScopes.all) return null;
  return [
    for (final id in changed)
      if (headIds.contains(id)) id,
  ];
}

/// Runs the generated knob fuzz test in the catalog app at [catalogPath]
/// (already resolved by `flutter pub get`) and returns what it found.
///
/// A test that fails or is killed by the time limit still returns the
/// partial result when it wrote one (`done: false`); without any result it
/// throws `MX-251`.
Future<FuzzResult> runKnobFuzz({
  required String catalogPath,
  required FuzzConfig fuzz,
  required DiffConfig diff,
  required List<String>? components,
  required String rootDir,
  Future<void> Function(String catalogPath, Duration timeout)? runTest,
}) async {
  final input = File('$catalogPath/$knobFuzzInputPath');
  final result = File('$catalogPath/$knobFuzzResultPath');
  input
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(
      jsonEncode(fuzzInput(fuzz: fuzz, diff: diff, components: components)),
    );
  if (result.existsSync()) result.deleteSync();

  final timeout = Duration(seconds: fuzz.timeoutSeconds + 60);
  MorphixCiError? failure;
  try {
    await (runTest ?? _flutterTest)(catalogPath, timeout);
  } on MorphixCiError catch (e) {
    failure = e;
  }
  if (!result.existsSync()) {
    throw MorphixCiError.of(
      MorphixCiCode.fuzzFailed,
      detail: failure?.detail ?? 'The test wrote no result.',
    );
  }
  final Object? json;
  try {
    json = jsonDecode(result.readAsStringSync());
  } on FormatException {
    throw MorphixCiError.of(
      MorphixCiCode.fuzzFailed,
      detail: 'The test result is not valid JSON.',
    );
  }
  if (json is! Map<String, Object?>) {
    throw MorphixCiError.of(
      MorphixCiCode.fuzzFailed,
      detail: 'The test result is not a JSON object.',
    );
  }
  return FuzzResult.fromTestJson(json, kinds: fuzz.kinds, rootDir: rootDir);
}

Future<void> _flutterTest(String catalogPath, Duration timeout) => runStreaming(
      'flutter',
      ['test', 'test/$knobFuzzTestName', '--reporter', 'compact'],
      workingDirectory: catalogPath,
      failCode: MorphixCiCode.fuzzFailed,
      timeout: timeout,
    );

/// Writes `<headDir>/morphix-fuzz/fuzz.json`, published with the preview.
File writeFuzzReport(String headDir, FuzzResult result) {
  final file = File('$headDir/$fuzzDirName/$fuzzFileName');
  file.parent.createSync(recursive: true);
  return file
    ..writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(result.toJson()),
    );
}

/// `axes.fuzz` of `morphix-review.json`. [result] is null when the fuzz
/// failed (`failed: true`, no counts).
ReviewAxis fuzzReviewAxis(FuzzResult? result, FuzzConfig fuzz) {
  if (result == null) {
    return const ReviewAxis(enabled: true, data: {'failed': true});
  }
  final findings = result.findings;
  return ReviewAxis(
    enabled: true,
    data: {
      FuzzAxisKeys.components: result.byComponent.length,
      FuzzAxisKeys.findings: findings,
      FuzzKinds.overflow: result.count(FuzzKinds.overflow),
      FuzzKinds.layout: result.count(FuzzKinds.layout),
      FuzzKinds.exception: result.count(FuzzKinds.exception),
      'storiesRun': result.storiesRun,
      'casesRun': result.casesRun,
      FuzzAxisKeys.truncated: result.truncated,
      FuzzAxisKeys.blocking: fuzz.blocks ? findings : 0,
    },
  );
}

/// `components.<id>.fuzz` of `morphix-review.json`, only for components
/// with findings.
Map<String, Map<String, Object?>> fuzzReviewComponents(FuzzResult result) => {
      for (final e in result.byComponent.entries)
        e.key: {
          'findings': e.value.length,
          'kinds': [
            for (final k in _kindOrder)
              if (e.value.any((x) => x.$2.kind == k)) k,
          ],
          'headline': _headline(e.value),
        },
    };

String _headline(List<(FuzzStory, FuzzFinding)> items) {
  final sorted = [...items]..sort(
      (a, b) => _kindOrder.indexOf(a.$2.kind) - _kindOrder.indexOf(b.$2.kind),
    );
  final (story, f) = sorted.first;
  final where = f.location.isEmpty ? '' : ' (${_base(f.location)})';
  return _clip('${f.message}$where · ${story.story} · ${f.caseLabel}', 160);
}

/// One-line note for the PR comment; null when nothing needs saying.
/// [titles] maps component ids to their titles.
String? buildFuzzNote(
  FuzzResult? result,
  FuzzConfig fuzz, {
  Map<String, String> titles = const {},
}) {
  if (result == null) return null; // The MX-251 note says it.
  final parts = <String>[];
  final by = result.byComponent;
  if (by.isNotEmpty) {
    final names = by.keys.map((id) => '**${_md(titles[id] ?? id)}**').toList();
    final shown = names.take(3).join(', ');
    final more = names.length > 3 ? ' +${names.length - 3}' : '';
    parts.add(
      '${fuzz.blocks ? '⛔' : '⚠️'} Teste de combinações: '
      '${result.findings} problema${result.findings == 1 ? '' : 's'} de layout '
      'em ${by.length} componente${by.length == 1 ? '' : 's'} ($shown$more). '
      'Veja "Teste de combinações" abaixo.',
    );
  }
  if (result.truncated) {
    final e = MorphixCiError.of(
      MorphixCiCode.fuzzTruncated,
      detail: '${result.storiesRun} stories, ${result.casesRun} cases in '
          '${(result.elapsedMs / 1000).round()} s.',
    );
    parts.add('${e.message} ${e.code.fix}');
  }
  return parts.isEmpty ? null : parts.join(' ');
}

/// The "Knob fuzz" `<details>` block of the PR comment; null without
/// findings.
CommentDetails? buildFuzzDetails(
  FuzzResult? result, {
  Map<String, String> titles = const {},
}) {
  if (result == null) return null;
  final by = result.byComponent;
  if (by.isEmpty) return null;
  final total = result.findings;
  return CommentDetails(
    block: CommentBlock.fuzz,
    summary: 'Teste de combinações ($total problema${total == 1 ? '' : 's'})',
    items: total,
    render: (budget) {
      final out = StringBuffer()
        ..writeln('| Componente | Variação | Problema | Caso | Casos |')
        ..writeln('| --- | --- | --- | --- | :---: |');
      var shown = 0;
      for (final e in by.entries) {
        for (final (story, f) in e.value) {
          final where = f.location.isEmpty ? '' : ' `${_code(f.location)}`';
          final knobs = (f.example['knobs'] as Map?) ?? const {};
          final knobText = knobs.isEmpty
              ? ''
              : ' (${knobs.entries.map((k) => '${k.key}=${_short('${k.value}')}').join(', ')})';
          final line =
              '| **${_md(titles[e.key] ?? e.key)}** | ${_md(story.story)} | '
              '${f.kind}: ${_md(f.message)}$where | '
              '${_md(f.caseLabel)}${_md(knobText)} | ${f.cases} |\n';
          final rest = total - shown - 1;
          final tail = rest > 0 ? '\n+mais $rest; veja no Morphix Studio.' : '';
          if (out.length + line.length + tail.length > budget) {
            out.write('\n+mais ${total - shown}; veja no Morphix Studio.');
            return out.toString();
          }
          out.write(line);
          shown++;
        }
      }
      return out.toString().trimRight();
    },
  );
}

// Text from the pull request's code (error messages, knob values) goes into
// Markdown: no table breaks, no HTML, no links, one line. Clipped before
// escaping, so the cut never splits an escape (`\|`, `&lt;`).
String _md(String s) => _clip(
      s.replaceAll(RegExp(r'[\r\n\t]+'), ' ').replaceAll(
            RegExp('[\u200B-\u200F\u202A-\u202E\u2060-\u2069\uFEFF]'),
            '',
          ),
      200,
    )
        .replaceAll('|', r'\|')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('[', r'\[')
        .replaceAll(']', r'\]')
        .replaceAll('`', "'");

String _code(String s) => _md(s).replaceAll(r'\|', '/');

String _short(String s) =>
    s.length <= 24 ? s : '${s.substring(0, 21)}… (${s.length})';

String _clip(String s, int max) =>
    s.length <= max ? s : '${s.substring(0, max - 1)}…';

String _base(String path) => path.split('/').last;

String _relative(String location, String rootDir) {
  if (location.isEmpty) return '';
  var l = location.replaceFirst(RegExp('^file://'), '');
  final root = rootDir.replaceAll('\\', '/').replaceAll(RegExp(r'/+$'), '');
  if (root.isNotEmpty && l.startsWith('$root/')) {
    l = l.substring(root.length + 1);
  }
  return l;
}

String _trimNum(num v) =>
    v == v.roundToDouble() ? '${v.toInt()}' : v.toStringAsFixed(1);

int _int(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
