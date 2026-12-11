/// Validation of the model answer against the facts that were sent
/// ([AiFacts]). A narration is kept only when every citation holds:
///
/// - `file` was sent for that component and `line` (Head) / `baseLine`
///   (Base) is a changed line of it that was in the prompt;
/// - `after` appears in the cited Head line and `before` in the cited Base
///   line (or, when only one side is cited, in a changed line of the other
///   side of the same hunk);
/// - every number of the headline appears in the facts of the component.
///
/// A narration that fails is discarded whole and the component keeps the
/// deterministic text (MX-703). Invalid `affects` ids are dropped; a note
/// with a number that is not in the facts is dropped.
library;

import 'dart:convert';

import 'prompt.dart';

/// One cited Base → Head value.
class AiCause {
  const AiCause({
    required this.file,
    required this.before,
    required this.after,
    this.line,
    this.baseLine,
  });

  final String file;
  final int? line;
  final int? baseLine;
  final String before;
  final String after;

  Map<String, Object?> toJson() => {
    'file': file,
    if (line != null) 'line': line,
    if (baseLine != null) 'baseLine': baseLine,
    'before': before,
    'after': after,
  };
}

/// Validated narration of one component (plain text, no Markdown).
class AiNarration {
  const AiNarration({
    required this.component,
    required this.headline,
    this.causes = const [],
    this.affects = const [],
    this.note = '',
  });

  final String component;
  final String headline;
  final List<AiCause> causes;
  final List<String> affects;
  final String note;
}

class AiValidation {
  const AiValidation({required this.narrations, required this.discarded});

  /// Valid narrations by component id.
  final Map<String, AiNarration> narrations;

  /// Discarded component ids with the reason (for the log and the note).
  final Map<String, String> discarded;
}

/// Thrown when the whole answer is unusable (not JSON, wrong shape).
class AiOutputException implements Exception {
  const AiOutputException(this.message);

  final String message;

  @override
  String toString() => message;
}

const maxHeadlineLength = 120;
const maxNoteLength = 240;
const _maxValueLength = 120;

AiValidation validateAiOutput(String text, AiFacts facts) {
  Object? json;
  try {
    json = jsonDecode(text.trim());
  } on FormatException {
    throw const AiOutputException('the answer is not JSON');
  }
  if (json is! Map || json['components'] is! List) {
    throw const AiOutputException('the answer has no "components" list');
  }
  final narrations = <String, AiNarration>{};
  final discarded = <String, String>{};
  for (final item in json['components'] as List) {
    if (item is! Map) continue;
    final id = '${item['component'] ?? ''}';
    final f = facts.components[id];
    if (f == null) continue; // Not asked: ignored.
    if (narrations.containsKey(id) || discarded.containsKey(id)) {
      discarded[id] = 'answered twice';
      narrations.remove(id);
      continue;
    }
    final reason = _check(item, f);
    if (reason is String) {
      discarded[id] = reason;
    } else {
      narrations[id] = reason as AiNarration;
    }
  }
  for (final id in facts.components.keys) {
    if (!narrations.containsKey(id)) discarded.putIfAbsent(id, () => 'missing');
  }
  return AiValidation(narrations: narrations, discarded: discarded);
}

/// The narration, or the reason (String) it was discarded.
Object _check(Map<Object?, Object?> item, AiComponentFacts f) {
  final headline = cleanAiText('${item['headline'] ?? ''}', maxHeadlineLength);
  if (headline.isEmpty) return 'empty headline';
  final factNumbers = _numbers(f.text.toString());
  if (!factNumbers.containsAll(_numbers(headline))) {
    return 'headline has a number that is not in the facts';
  }
  var note = cleanAiText('${item['note'] ?? ''}', maxNoteLength);
  if (!factNumbers.containsAll(_numbers(note))) note = '';

  final causes = <AiCause>[];
  final rawCauses = item['causes'];
  if (rawCauses is! List) return 'causes is not a list';
  for (final raw in rawCauses) {
    if (raw is! Map) return 'invalid cause';
    final cause = _cause(raw, f);
    if (cause == null) return 'invalid citation';
    causes.add(cause);
  }
  final affects = <String>[];
  final rawAffects = item['affects'];
  if (rawAffects is List) {
    for (final a in rawAffects) {
      final s = '$a';
      if (f.storyIds.contains(s) && !affects.contains(s)) affects.add(s);
    }
  }
  return AiNarration(
    component: f.id,
    headline: headline,
    causes: causes,
    affects: affects,
    note: note,
  );
}

AiCause? _cause(Map<Object?, Object?> raw, AiComponentFacts f) {
  final file = '${raw['file'] ?? ''}'
      .replaceAll(r'\', '/')
      .replaceFirst(RegExp(r'^\./'), '');
  final hunks = f.files[file];
  if (hunks == null) return null;
  final line = _positive(raw['line']);
  final baseLine = _positive(raw['baseLine']);
  final before = '${raw['before'] ?? ''}'.trim();
  final after = '${raw['after'] ?? ''}'.trim();
  if (line == null && baseLine == null) return null;
  if (before.isEmpty && after.isEmpty) return null;
  if (before.length > _maxValueLength || after.length > _maxValueLength) {
    return null;
  }
  SentHunk? hunk;
  if (line != null) {
    hunk = _hunkWith(hunks, (h) => h.added.containsKey(line));
    if (hunk == null) return null;
    if (after.isNotEmpty && !_contains(hunk.added[line]!, after)) return null;
  }
  if (baseLine != null) {
    final other = _hunkWith(hunks, (h) => h.removed.containsKey(baseLine));
    if (other == null) return null;
    // Both sides cited: they must belong to the same change.
    if (hunk != null && !identical(hunk, other)) return null;
    hunk = other;
    if (before.isNotEmpty && !_contains(hunk.removed[baseLine]!, before)) {
      return null;
    }
  }
  // The side that was not cited must still be in the same hunk.
  if (line == null && after.isNotEmpty) {
    if (!hunk!.added.values.any((t) => _contains(t, after))) return null;
  }
  if (baseLine == null && before.isNotEmpty) {
    if (!hunk!.removed.values.any((t) => _contains(t, before))) return null;
  }
  return AiCause(
    file: file,
    line: line,
    baseLine: baseLine,
    before: before,
    after: after,
  );
}

SentHunk? _hunkWith(List<SentHunk> hunks, bool Function(SentHunk) test) {
  for (final h in hunks) {
    if (test(h)) return h;
  }
  return null;
}

int? _positive(Object? v) {
  final n = v is num ? v.toInt() : int.tryParse('${v ?? ''}');
  return n != null && n > 0 ? n : null;
}

/// [needle] in [line], ignoring whitespace (the model may reformat it).
bool _contains(String line, String needle) {
  String squash(String s) => s.replaceAll(RegExp(r'\s+'), '');
  final n = squash(needle);
  return n.isNotEmpty && squash(line).contains(n);
}

final _number = RegExp(r'\d+(?:[.,]\d+)?');

Set<String> _numbers(String s) => {
  for (final m in _number.allMatches(s)) m.group(0)!.replaceAll(',', '.'),
};

/// One line of plain text: no control characters, no links, collapsed
/// whitespace, at most [max] characters. Markdown is escaped at render
/// time, not here (the JSON files keep the plain text).
String cleanAiText(String s, int max) {
  var t = s
      .replaceAll(
        RegExp(
          r'[\u0000-\u001f\u007f-\u009f\u200b-\u200f\u2028-\u202e'
          r'\u2060-\u2069\ufeff]',
        ),
        ' ',
      )
      .replaceAll(RegExp(r'(?:https?|ftp)://\S+', caseSensitive: false), '')
      .replaceAll(RegExp(r'\bwww\.\S+', caseSensitive: false), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (t.length > max) t = '${t.substring(0, max - 1).trimRight()}…';
  return t;
}
