import 'dart:convert';
import 'dart:io';

import '../ci/ci_errors.dart';
import '../ci/ci_process.dart';
import '../generator/morphix_hidden_catalog.dart';
import 'a11y_rules.dart';

/// `dart run morphix a11y` (docs/plans/pages-flows-a11y.md, P1-VO, VO-1):
/// renders every story in a generated test, reads the semantics tree in
/// VoiceOver traversal order, and reports the reading script and the
/// findings. No gate and no PR comment yet (VO-2).

/// Text scales every story is read at: normal and iOS "Larger Text".
const a11yDefaultTextScales = [1.0, 2.0];

/// Width and height of the test surface (an iPhone-sized viewport).
const a11ySurfaceWidth = 390.0;
const a11ySurfaceHeight = 844.0;

/// One story read at one text scale.
class A11yStoryResult {
  const A11yStoryResult({
    required this.component,
    required this.story,
    required this.textScale,
    required this.nodes,
    required this.findings,
    this.error,
  });

  final String component;
  final String story;
  final double textScale;
  final List<A11yNode> nodes;
  final List<A11yFinding> findings;

  /// Set when the story could not be rendered (its constructor asserted or
  /// threw); such a story has no nodes and no findings.
  final String? error;

  Map<String, Object?> toJson({String lang = 'pt'}) => {
        'component': component,
        'story': story,
        'textScale': textScale,
        if (error != null) 'error': error,
        'reading': readingScript(nodes, lang: lang),
        'nodes': [for (final n in nodes) n.toJson()],
        'findings': [for (final f in findings) f.toJson()],
      };
}

/// What the a11y run found.
class A11yResult {
  const A11yResult({required this.stories});

  /// Parses the JSON of the generated test ([a11yResultPath]) and applies
  /// the rules to each story.
  factory A11yResult.fromTestJson(Map<String, Object?> json) {
    final out = <A11yStoryResult>[];
    final stories = json['stories'];
    if (stories is List) {
      for (final s in stories.whereType<Map<String, Object?>>()) {
        final scale = (s['textScale'] as num?)?.toDouble() ?? 1.0;
        final nodes = [
          if (s['nodes'] case final List<Object?> raw)
            for (final n in raw.whereType<Map<String, Object?>>())
              A11yNode.fromJson(n),
        ];
        final error = s['error'] as String?;
        out.add(
          A11yStoryResult(
            component: '${s['component']}',
            story: '${s['story']}',
            textScale: scale,
            nodes: nodes,
            error: error,
            findings: error != null
                ? const []
                : checkA11y(
                    nodes,
                    viewport: A11yViewport(
                      width: a11ySurfaceWidth,
                      height: a11ySurfaceHeight,
                      textScale: scale,
                    ),
                  ),
          ),
        );
      }
    }
    return A11yResult(stories: out);
  }

  final List<A11yStoryResult> stories;

  int get findingCount => stories.fold(0, (sum, s) => sum + s.findings.length);

  Map<String, int> get countsByKind {
    final counts = <String, int>{};
    for (final s in stories) {
      for (final f in s.findings) {
        counts[f.kind] = (counts[f.kind] ?? 0) + 1;
      }
    }
    return counts;
  }

  Map<String, Object?> toJson({String lang = 'pt'}) => {
        'schemaVersion': 1,
        // This describes generated traits, not the language of widget labels.
        'readingLocale': lang == 'en' ? 'en-US' : 'pt-BR',
        'stories': [for (final s in stories) s.toJson(lang: lang)],
        'summary': {
          'stories': stories.length,
          'findings': findingCount,
          'byKind': countsByKind,
        },
      };
}

/// Input of the generated test, written by the CLI.
Map<String, Object?> a11yInput({
  required List<String>? components,
  required List<double> textScales,
}) =>
    {
      'schemaVersion': 1,
      if (components != null) 'components': components,
      'textScales': textScales,
      'width': a11ySurfaceWidth,
      'height': a11ySurfaceHeight,
    };

/// Runs the generated a11y test in the catalog app at [catalogPath]
/// (already resolved by `flutter pub get`) and returns what it read.
///
/// Throws `MX-901` when the test fails or does not write a result.
Future<A11yResult> runA11y({
  required String catalogPath,
  List<String>? components,
  List<double> textScales = a11yDefaultTextScales,
  Future<void> Function(String catalogPath)? runTest,
}) async {
  final input = File('$catalogPath/$a11yInputPath');
  final result = File('$catalogPath/$a11yResultPath');
  input
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(
      jsonEncode(a11yInput(components: components, textScales: textScales)),
    );
  if (result.existsSync()) result.deleteSync();

  try {
    await (runTest ?? _flutterTest)(catalogPath);
  } on MorphixCiError catch (e) {
    if (e.code == MorphixCiCode.a11yFailed) rethrow;
    throw MorphixCiError.of(MorphixCiCode.a11yFailed, detail: e.message);
  } on Object catch (e) {
    throw MorphixCiError.of(MorphixCiCode.a11yFailed, detail: '$e');
  }
  if (!result.existsSync()) {
    throw MorphixCiError.of(
      MorphixCiCode.a11yFailed,
      detail: 'The test wrote no result.',
    );
  }
  final Object? json;
  try {
    json = jsonDecode(result.readAsStringSync());
  } on FormatException {
    throw MorphixCiError.of(
      MorphixCiCode.a11yFailed,
      detail: 'The test result is not valid JSON.',
    );
  }
  if (json is! Map<String, Object?>) {
    throw MorphixCiError.of(
      MorphixCiCode.a11yFailed,
      detail: 'The test result is not a JSON object.',
    );
  }
  return A11yResult.fromTestJson(json);
}

Future<void> _flutterTest(String catalogPath) => runStreaming(
      'flutter',
      ['test', 'test/$a11yTestName', '--reporter', 'compact'],
      workingDirectory: catalogPath,
      failCode: MorphixCiCode.a11yFailed,
      timeout: const Duration(minutes: 10),
    );

/// The report printed by the CLI: per story, the reading script and the
/// findings. [lang] only changes the spoken roles (`pt` or `en`).
String formatA11yReport(A11yResult result, {String lang = 'pt'}) {
  final b = StringBuffer();
  for (final s in result.stories) {
    b.writeln(
      '${s.component} / ${s.story} · texto '
      '${s.textScale == s.textScale.roundToDouble() ? s.textScale.round() : s.textScale}x',
    );
    if (s.error != null) {
      b.writeln('  (nao renderizou: ${s.error})');
      continue;
    }
    for (final line in readingScript(s.nodes, lang: lang)) {
      b.writeln('  $line');
    }
    for (final f in s.findings) {
      final at = f.positions.isEmpty ? '' : ' [${f.positions.join(', ')}]';
      b.writeln('  ! ${f.kind}$at: ${f.message}');
    }
  }
  final counts = result.countsByKind;
  b
    ..writeln()
    ..writeln(
      '${result.stories.length} leitura(s), ${result.findingCount} achado(s)'
      '${counts.isEmpty ? '' : ': ${counts.entries.map((e) => '${e.key} ${e.value}').join(', ')}'}.',
    )
    ..writeln(
      'Simulacao a partir da arvore semantica do Flutter; nao substitui '
      'testar com o VoiceOver em um aparelho.',
    );
  return b.toString();
}
