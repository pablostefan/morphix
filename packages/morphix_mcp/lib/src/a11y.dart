/// Published VoiceOver reading and accessibility findings.
///
/// This parser intentionally mirrors the stable fields of the CI's
/// `morphix-a11y/a11y.json` schema without depending on the Flutter SDK.
library;

import 'package:morphix_catalog/layout_diff.dart';

class A11yReport {
  A11yReport(this.stories);

  factory A11yReport.fromJson(Map<String, Object?> json) {
    final rawStories = json['stories'];
    if (json['schemaVersion'] != 1 || rawStories is! List) {
      throw const FormatException('Invalid accessibility report');
    }
    return A11yReport([
      for (final raw in rawStories)
        if (raw is Map<String, Object?>)
          A11yStory.fromJson(raw)
        else
          throw const FormatException('Invalid accessibility story'),
    ]);
  }

  final List<A11yStory> stories;

  int get findings =>
      stories.fold(0, (sum, story) => sum + story.findings.length);
}

class A11yStory {
  A11yStory({
    required this.component,
    required this.story,
    required this.textScale,
    required this.reading,
    required this.nodes,
    required this.findings,
    this.layout = const [],
    this.error,
  });

  factory A11yStory.fromJson(Map<String, Object?> json) {
    final component = json['component'];
    final story = json['story'];
    final textScale = json['textScale'];
    if (component is! String || story is! String || textScale is! num) {
      throw const FormatException('Invalid accessibility story identity');
    }
    return A11yStory(
      component: component,
      story: story,
      textScale: textScale,
      reading: _stringList(json['reading']),
      nodes: [
        for (final raw in _objectList(json['nodes'])) A11yNode.fromJson(raw),
      ],
      findings: [
        for (final raw in _objectList(json['findings']))
          A11yFinding.fromJson(raw),
      ],
      layout: [
        for (final raw in _objectList(json['nodes'])) LayoutNode.fromJson(raw),
      ],
      error: json['error'] is String ? json['error'] as String : null,
    );
  }

  final String component;
  final String story;
  final num textScale;
  final List<String> reading;
  final List<A11yNode> nodes;
  final List<A11yFinding> findings;

  /// The same nodes with value and rectangle, for [diffLayout].
  final List<LayoutNode> layout;
  final String? error;

  String get key => '$component/$story@$textScale';
}

class A11yNode {
  const A11yNode({required this.label, required this.flags});

  factory A11yNode.fromJson(Map<String, Object?> json) => A11yNode(
    label: json['label'] is String ? json['label'] as String : '',
    flags: _stringList(json['flags']),
  );

  final String label;
  final List<String> flags;
}

class A11yFinding {
  const A11yFinding({
    required this.kind,
    required this.message,
    required this.positions,
  });

  factory A11yFinding.fromJson(Map<String, Object?> json) {
    if (json['kind'] is! String || json['message'] is! String) {
      throw const FormatException('Invalid accessibility finding');
    }
    return A11yFinding(
      kind: json['kind'] as String,
      message: json['message'] as String,
      positions: [
        for (final position
            in json['positions'] is List ? json['positions'] as List : const [])
          if (position is num) position.toInt(),
      ],
    );
  }

  final String kind;
  final String message;
  final List<int> positions;
}

class A11yStoryDiff {
  const A11yStoryDiff({
    required this.head,
    required this.newFindings,
    required this.fixedFindings,
    required this.removedLines,
    required this.addedLines,
  });

  final A11yStory head;
  final List<A11yFinding> newFindings;
  final int fixedFindings;
  final List<String> removedLines;
  final List<String> addedLines;

  bool get readingChanged => removedLines.isNotEmpty || addedLines.isNotEmpty;
}

class A11yComparison {
  const A11yComparison({
    required this.stories,
    required this.baseAvailable,
    required this.baseReportAvailable,
  });

  final List<A11yStoryDiff> stories;
  final bool baseAvailable;
  final bool baseReportAvailable;

  int get findings =>
      stories.fold(0, (sum, story) => sum + story.head.findings.length);
  int? get newFindings => baseReportAvailable
      ? stories.fold<int>(0, (sum, story) => sum + story.newFindings.length)
      : null;
  int get fixedFindings =>
      stories.fold(0, (sum, story) => sum + story.fixedFindings);
  int? get readingChanges => baseReportAvailable
      ? stories.where((story) => story.readingChanged).length
      : null;

  /// Like CI, group regressions when comparable, otherwise current findings.
  int? get groupCount {
    if (baseAvailable && !baseReportAvailable) return null;
    return {
      for (final diff in stories)
        for (final finding
            in baseAvailable ? diff.newFindings : diff.head.findings)
          (diff.head.component, finding.kind, finding.message),
    }.length;
  }
}

/// Mirrors `compareA11y` identity and story matching from the Flutter CI.
A11yComparison compareA11y(
  A11yReport head,
  A11yReport? base, {
  bool? baseAvailable,
}) {
  final hasBase = baseAvailable ?? base != null;
  final comparableBase = hasBase ? base : null;
  final baseByKey = {
    if (comparableBase != null)
      for (final story in comparableBase.stories) story.key: story,
  };
  final diffs = <A11yStoryDiff>[];
  for (final story in head.stories) {
    if (story.error != null) continue;
    final previous = baseByKey[story.key];
    final currentIds = {
      for (final finding in story.findings) _identity(finding, story.nodes),
    };
    final previousIds = previous == null
        ? <String>{}
        : {
            for (final finding in previous.findings)
              _identity(finding, previous.nodes),
          };
    final currentLines = _readingLines(story);
    final previousLines = previous == null
        ? currentLines
        : _readingLines(previous);
    diffs.add(
      A11yStoryDiff(
        head: story,
        newFindings: comparableBase == null
            ? const []
            : [
                for (final finding in story.findings)
                  if (!previousIds.contains(_identity(finding, story.nodes)))
                    finding,
              ],
        fixedFindings: previous == null
            ? 0
            : previousIds.where((id) => !currentIds.contains(id)).length,
        removedLines: _minus(previousLines, currentLines),
        addedLines: _minus(currentLines, previousLines),
      ),
    );
  }
  return A11yComparison(
    stories: diffs,
    baseAvailable: hasBase,
    baseReportAvailable: comparableBase != null,
  );
}

String _identity(A11yFinding finding, List<A11yNode> nodes) {
  final elements = [
    for (final position in finding.positions)
      if (position >= 1 && position <= nodes.length)
        '${nodes[position - 1].label}/${(nodes[position - 1].flags.toList()..sort()).join('+')}',
  ];
  return '${finding.kind}|${elements.join('~')}';
}

// CI publishes the localized readingLine including values, traits and hints.
// Exclude only the generated position so reordering alone matches CI.
List<String> _readingLines(A11yStory story) {
  return [
    for (final (i, line) in story.reading.indexed)
      line.startsWith('${i + 1}. ')
          ? line.substring('${i + 1}. '.length)
          : line,
  ];
}

List<String> _minus(List<String> source, List<String> other) {
  final counts = <String, int>{};
  for (final line in other) {
    counts[line] = (counts[line] ?? 0) + 1;
  }
  final out = <String>[];
  for (final line in source) {
    final remaining = counts[line] ?? 0;
    if (remaining > 0) {
      counts[line] = remaining - 1;
    } else {
      out.add(line);
    }
  }
  return out;
}

List<Map<String, Object?>> _objectList(Object? value) {
  if (value is! List) throw const FormatException('Expected a list');
  return [
    for (final item in value)
      if (item is Map<String, Object?>)
        item
      else
        throw const FormatException('Expected an object'),
  ];
}

List<String> _stringList(Object? value) => [
  if (value is List)
    for (final item in value)
      if (item is String) item,
];
