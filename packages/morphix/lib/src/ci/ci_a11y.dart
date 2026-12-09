import 'dart:convert';
import 'dart:io';

import '../a11y/a11y_rules.dart';
import '../a11y/a11y_runner.dart';
import 'ci_config.dart';
import 'ci_errors.dart';
import 'ci_report.dart';
import 'ci_review.dart';

/// VoiceOver axis of the pull request review (docs/plans/pages-flows-a11y.md,
/// VO-2): the reading of the Head against the reading of the Base, the
/// findings the pull request introduces, and the gate on those.

/// Folder of the reading in the preview.
const a11yDirName = 'morphix-a11y';

/// File of the reading, inside [a11yDirName].
const a11yFileName = 'a11y.json';

/// Components to read: null reads every component (`a11y.scope: all`).
List<String>? a11yTargets({
  required A11yConfig a11y,
  required List<String> changed,
  required Set<String> headIds,
}) {
  if (a11y.scope == A11yScopes.all) return null;
  return [
    for (final id in changed)
      if (headIds.contains(id)) id,
  ]..sort();
}

/// Writes `<headDir>/morphix-a11y/a11y.json`, published with the preview so
/// the next pull request can compare against it.
File writeA11yReport(String headDir, A11yResult result) {
  final file = File('$headDir/$a11yDirName/$a11yFileName');
  file.parent.createSync(recursive: true);
  return file..writeAsStringSync(
    const JsonEncoder.withIndent('  ').convert(result.toJson()),
  );
}

/// The published reading at [path]; null when it is missing or unreadable
/// (the Base never ran with `a11y` enabled).
A11yResult? readA11yReport(String path) {
  final file = File(path);
  if (!file.existsSync()) return null;
  try {
    final json = jsonDecode(file.readAsStringSync());
    if (json is! Map<String, Object?>) return null;
    return A11yResult.fromTestJson(json);
  } on FormatException {
    return null;
  }
}

/// A finding with the identity that survives a change of position: its kind
/// and the label and role of the elements it names.
String _identity(A11yFinding f, List<A11yNode> nodes) {
  final names = [
    for (final p in f.positions)
      if (p >= 1 && p <= nodes.length)
        '${nodes[p - 1].label}/${(nodes[p - 1].flags.toList()..sort()).join('+')}',
  ];
  return '${f.kind}|${names.join('~')}';
}

/// One story read in both builds.
class A11yStoryDiff {
  const A11yStoryDiff({
    required this.head,
    required this.newFindings,
    required this.fixedFindings,
    required this.removedLines,
    required this.addedLines,
  });

  final A11yStoryResult head;

  /// Findings of the Head that the Base did not have.
  final List<A11yFinding> newFindings;

  /// Findings of the Base that the Head no longer has.
  final int fixedFindings;

  /// Reading lines (without the position number) only in the Base.
  final List<String> removedLines;

  /// Reading lines only in the Head.
  final List<String> addedLines;

  bool get readingChanged => removedLines.isNotEmpty || addedLines.isNotEmpty;
}

/// The Head reading set against the Base one.
class A11yComparison {
  const A11yComparison({required this.stories, required this.baseAvailable});

  final List<A11yStoryDiff> stories;

  /// False when the Base reading was not published: nothing is compared, so
  /// nothing is new and nothing blocks.
  final bool baseAvailable;

  int get findings => stories.fold(0, (sum, s) => sum + s.head.findings.length);

  int get newFindings =>
      stories.fold(0, (sum, s) => sum + s.newFindings.length);

  int get readingChanges => stories.where((s) => s.readingChanged).length;

  /// Components with something to say: new findings or a changed reading
  /// (every finding, when there is no Base to compare).
  Map<String, List<A11yStoryDiff>> get byComponent {
    final out = <String, List<A11yStoryDiff>>{};
    for (final s in stories) {
      final relevant = baseAvailable
          ? s.newFindings.isNotEmpty || s.readingChanged
          : s.head.findings.isNotEmpty;
      if (relevant) out.putIfAbsent(s.head.component, () => []).add(s);
    }
    return out;
  }
}

/// Compares [head] with [base] (null when the Base has no reading).
///
/// A story the Base does not have (a new component or story) counts every
/// finding as new, and its reading as unchanged: there is nothing to diff.
A11yComparison compareA11y(A11yResult head, A11yResult? base) {
  final baseByKey = {
    if (base != null)
      for (final s in base.stories) _key(s): s,
  };
  final out = <A11yStoryDiff>[];
  for (final s in head.stories) {
    if (s.error != null) continue;
    final b = baseByKey[_key(s)];
    final headIds = {for (final f in s.findings) _identity(f, s.nodes)};
    final baseIds = b == null
        ? <String>{}
        : {for (final f in b.findings) _identity(f, b.nodes)};
    final headLines = _lines(s);
    final baseLines = b == null ? headLines : _lines(b);
    out.add(
      A11yStoryDiff(
        head: s,
        newFindings: base == null
            ? const []
            : [
                for (final f in s.findings)
                  if (!baseIds.contains(_identity(f, s.nodes))) f,
              ],
        fixedFindings: b == null
            ? 0
            : baseIds.where((id) => !headIds.contains(id)).length,
        removedLines: _minus(baseLines, headLines),
        addedLines: _minus(headLines, baseLines),
      ),
    );
  }
  return A11yComparison(stories: out, baseAvailable: base != null);
}

String _key(A11yStoryResult s) => '${s.component}/${s.story}@${s.textScale}';

/// Spoken lines of a story without the position number, so moving an
/// element does not look like a change of its text.
List<String> _lines(A11yStoryResult s) => [
  for (final n in s.nodes) readingLine(n),
];

/// [a] minus [b], counting repeated lines.
List<String> _minus(List<String> a, List<String> b) {
  final left = <String, int>{};
  for (final l in b) {
    left[l] = (left[l] ?? 0) + 1;
  }
  final out = <String>[];
  for (final l in a) {
    final n = left[l] ?? 0;
    if (n > 0) {
      left[l] = n - 1;
    } else {
      out.add(l);
    }
  }
  return out;
}

/// `axes.a11y` of `morphix-review.json`. [comparison] is null when the
/// reading failed (`failed: true`, no counts).
ReviewAxis a11yReviewAxis(A11yComparison? comparison, A11yConfig a11y) {
  if (comparison == null) {
    return const ReviewAxis(enabled: true, data: {'failed': true});
  }
  final newFindings = comparison.newFindings;
  return ReviewAxis(
    enabled: true,
    data: {
      A11yAxisKeys.findings: comparison.findings,
      A11yAxisKeys.newFindings: newFindings,
      A11yAxisKeys.readingChanges: comparison.readingChanges,
      A11yAxisKeys.components: comparison.byComponent.length,
      A11yAxisKeys.baseAvailable: comparison.baseAvailable,
      A11yAxisKeys.blocking: a11y.blocks && comparison.baseAvailable
          ? newFindings
          : 0,
    },
  );
}

/// `components.<id>.a11y` of `morphix-review.json`.
Map<String, Map<String, Object?>> a11yReviewComponents(
  A11yComparison comparison,
) => {
  for (final e in comparison.byComponent.entries)
    e.key: {
      'findings': e.value.fold<int>(0, (n, s) => n + s.head.findings.length),
      'newFindings': e.value.fold<int>(0, (n, s) => n + s.newFindings.length),
      'readingChanges': e.value.where((s) => s.readingChanged).length,
      'headline': _headline(e.value, comparison.baseAvailable),
    },
};

String _headline(List<A11yStoryDiff> stories, bool baseAvailable) {
  for (final s in stories) {
    final list = baseAvailable ? s.newFindings : s.head.findings;
    if (list.isNotEmpty) return _clip(list.first.message, 160);
  }
  final changed = stories.firstWhere((s) => s.readingChanged);
  final line = changed.addedLines.isNotEmpty
      ? changed.addedLines.first
      : changed.removedLines.first;
  return _clip('Reading changed: $line', 160);
}

/// One-line note for the PR comment; null when nothing needs saying.
String? buildA11yNote(
  A11yComparison? comparison,
  A11yConfig a11y, {
  Map<String, String> titles = const {},
}) {
  if (comparison == null) return null; // The MX-901 note says it.
  final parts = <String>[];
  if (!comparison.baseAvailable) {
    if (comparison.findings > 0) {
      final e = MorphixCiError.of(MorphixCiCode.a11yBaseUnavailable);
      parts.add('${e.message} ${e.code.fix}');
    }
  } else if (comparison.newFindings > 0) {
    final by = comparison.byComponent.entries
        .where((e) => e.value.any((s) => s.newFindings.isNotEmpty))
        .map((e) => '**${_md(titles[e.key] ?? e.key)}**')
        .toList();
    final shown = by.take(3).join(', ');
    final more = by.length > 3 ? ' +${by.length - 3}' : '';
    parts.add(
      '${a11y.blocks ? '⛔' : '⚠️'} VoiceOver: '
      '${comparison.newFindings} new problem(s) in ${by.length} '
      'component(s) ($shown$more). See "VoiceOver" below.',
    );
  }
  return parts.isEmpty ? null : parts.join(' ');
}

/// The "VoiceOver" `<details>` block of the PR comment; null when there is
/// nothing new and no reading changed.
CommentDetails? buildA11yDetails(
  A11yComparison? comparison, {
  Map<String, String> titles = const {},
}) {
  if (comparison == null) return null;
  final by = comparison.byComponent;
  if (by.isEmpty) return null;

  // One entry per problem and one per changed reading, in story order.
  final entries = <String>[];
  for (final e in by.entries) {
    final title = _md(titles[e.key] ?? e.key);
    for (final s in e.value) {
      final scale = s.head.textScale == 1
          ? ''
          : ' · ${s.head.textScale == s.head.textScale.roundToDouble() ? s.head.textScale.round() : s.head.textScale}x';
      final list = comparison.baseAvailable ? s.newFindings : s.head.findings;
      for (final f in list) {
        entries.add(
          '| **$title** | ${_md(s.head.story)}$scale | '
          '${f.kind}: ${_md(f.message)} |\n',
        );
      }
    }
  }
  final readings = <String>[];
  for (final e in by.entries) {
    final title = _md(titles[e.key] ?? e.key);
    for (final s in e.value.where((s) => s.readingChanged)) {
      readings.add(
        '**$title** / ${_md(s.head.story)}\n```diff\n'
        '${[for (final l in s.removedLines.take(6)) '- ${_fence(l)}', for (final l in s.addedLines.take(6)) '+ ${_fence(l)}'].join('\n')}'
        '\n```',
      );
    }
  }
  final total = entries.length + readings.length;
  final summary = comparison.baseAvailable
      ? 'VoiceOver (${comparison.newFindings} new, '
            '${comparison.readingChanges} reading change'
            '${comparison.readingChanges == 1 ? '' : 's'})'
      : 'VoiceOver (${comparison.findings} problem'
            '${comparison.findings == 1 ? '' : 's'})';
  return CommentDetails(
    block: CommentBlock.a11y,
    summary: summary,
    items: total,
    render: (budget) {
      final out = StringBuffer();
      var used = 0;
      void tooLong() => out.write(
        '\n+${total - used} more, see them with `dart run morphix a11y`.',
      );
      if (entries.isNotEmpty) {
        out
          ..writeln('| Component | Story | Problem |')
          ..writeln('| --- | --- | --- |');
        for (final line in entries) {
          if (out.length + line.length + 60 > budget) {
            tooLong();
            return out.toString();
          }
          out.write(line);
          used++;
        }
      }
      for (final block in readings) {
        if (out.length + block.length + 60 > budget) {
          tooLong();
          return out.toString();
        }
        out
          ..writeln()
          ..writeln(block);
        used++;
      }
      return out.toString().trimRight();
    },
  );
}

// Labels come from the pull request's code: no table breaks, no HTML, no
// links, one line.
String _md(String s) =>
    _clip(
          s
              .replaceAll(RegExp(r'[\r\n\t]+'), ' ')
              .replaceAll(
                RegExp(r'[\u200B-\u200F\u202A-\u202E\u2060-\u2069\uFEFF]'),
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

/// Text inside a fenced block: one line, and no way to close the fence.
String _fence(String s) =>
    _clip(s.replaceAll(RegExp(r'[\r\n\t]+'), ' ').replaceAll('`', "'"), 200);

String _clip(String s, int max) =>
    s.length <= max ? s : '${s.substring(0, max - 1)}…';
