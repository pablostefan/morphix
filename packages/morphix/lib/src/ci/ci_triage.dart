/// Triage of the explain axis (phase A0.5 of `docs/plans/ai-pr-context.md`):
/// "intentional or regression?" per explained component.
///
/// Crosses three facts the CI already has, without a model: the literal
/// values of the code diff ([FileExplanation]), the role in the impact graph
/// (changed, dependent, global) and the pixel diff (`report.json`). The
/// result is a hint for the reviewer (`intentional`, `review`, `unknown`)
/// with the signals that led to it. It never blocks nor approves the PR:
/// the gate does not read it.
library;

import 'ci_explain.dart';

/// Values of `verdict` (same enum as the AI output of phase A1).
abstract final class TriageVerdicts {
  static const intentional = 'intentional';
  static const review = 'review';
  static const unknown = 'unknown';
}

/// What a signal says about the verdict.
abstract final class TriageEffects {
  static const intentional = 'intentional';
  static const review = 'review';

  /// Context only; does not move the verdict.
  static const info = 'info';
}

/// Signal codes of `reasons[].code`. Stable: the MCP and the Studio read them.
abstract final class TriageSignals {
  /// Pixels changed, but neither the component's code nor anything it
  /// depends on changed (graph), or nothing it imports directly (no graph).
  static const unexpectedPixels = 'unexpected_pixels';

  /// Pixels changed and the graph links the component to the change, but
  /// the changed files read have no code change (only comments, or the
  /// cause is outside the analyzed package).
  static const causeOutsideEvidence = 'cause_outside_evidence';

  /// Literal values in the component's own files explain the pixel change.
  static const literalExplains = 'literal_explains';

  /// Literal values in a dependency (token, theme, inner widget on the graph
  /// path) explain the pixel change of a dependent.
  static const dependencyExplains = 'dependency_explains';

  /// Only small numeric changes, yet a story changed a large share of its
  /// pixels.
  static const diffExceedsLiterals = 'diff_exceeds_literals';

  /// Code changed in a way no literal describes; intent cannot be told.
  static const structuralChange = 'structural_change';

  /// The component's own code changed; no captured story changed.
  static const codeNoPixels = 'code_no_pixels';

  /// Something the component depends on changed; no captured story changed.
  static const dependentNoPixels = 'dependent_no_pixels';

  /// The graph path goes through a widget chosen at runtime.
  static const uncertainPath = 'uncertain_path';

  static const componentAdded = 'component_added';
  static const componentRemoved = 'component_removed';
  static const cosmeticOnly = 'cosmetic_only';
  static const noCodeDiff = 'no_code_diff';
  static const noVisualComparison = 'no_visual_comparison';
}

/// Signals already said by the head line of the comment entry.
const _silentSignals = {
  TriageSignals.componentAdded,
  TriageSignals.cosmeticOnly,
  TriageSignals.noCodeDiff,
  TriageSignals.noVisualComparison,
};

class TriageReason {
  const TriageReason({
    required this.code,
    required this.effect,
    required this.text,
    this.story,
    this.file,
    this.line,
  });

  /// One of [TriageSignals].
  final String code;

  /// One of [TriageEffects].
  final String effect;

  /// One English sentence, Markdown (code in backticks).
  final String text;
  final String? story;
  final String? file;
  final int? line;

  Map<String, Object?> toJson() => {
    'code': code,
    'effect': effect,
    'text': text,
    if (story != null) 'story': story,
    if (file != null) 'file': file,
    if (line != null) 'line': line,
  };
}

class Triage {
  const Triage({required this.verdict, this.reasons = const []});

  /// One of [TriageVerdicts].
  final String verdict;
  final List<TriageReason> reasons;

  /// Reasons worth a line in the comment (the head line already says the
  /// others).
  List<TriageReason> get shown => [
    for (final r in reasons)
      if (!_silentSignals.contains(r.code)) r,
  ];
}

/// Thresholds of [triageComponent].
class TriageOptions {
  const TriageOptions({
    this.largeStoryPercent = 50,
    this.smallNumberDelta = 2,
    this.smallRelativeDelta = 0.1,
  });

  /// A story whose content diff reaches this % is "large".
  final double largeStoryPercent;

  /// A numeric change up to this absolute delta is "small".
  final double smallNumberDelta;

  /// …or up to this fraction of the Base value.
  final double smallRelativeDelta;
}

/// Kinds that describe a value (not raw code).
const _valueKinds = {
  LiteralKinds.number,
  LiteralKinds.color,
  LiteralKinds.duration,
  LiteralKinds.token,
  LiteralKinds.string,
  LiteralKinds.propAdded,
  LiteralKinds.propRemoved,
};

/// Whole value calls (`EdgeInsets.all(DsSpacing.sm)` → `EdgeInsets.all(17)`)
/// are `code` literals but still describe a value.
final _valueCall = RegExp(
  r'^(?:Color|EdgeInsets|EdgeInsetsDirectional|BorderRadius'
  r'|BorderRadiusDirectional|Radius|Duration|Offset|Size|BoxConstraints'
  r'|Alignment|AlignmentDirectional|FontWeight|TextStyle)\b',
);

/// A lone number or token reference (`DsSpacing.md → 12` is a `code`
/// literal, as the two sides have different kinds).
final _plainValue = RegExp(
  r'^(?:-?\d+(?:\.\d+)?|[A-Za-z_]\w*(?:\.[A-Za-z_]\w*)+)$',
);

bool _isValue(CodeLiteral l) =>
    _valueKinds.contains(l.kind) ||
    (l.kind == LiteralKinds.code &&
        (_valueCall.hasMatch(l.after) ||
            _valueCall.hasMatch(l.before) ||
            (_plainValue.hasMatch(l.before) && _plainValue.hasMatch(l.after))));

/// Classifies one component.
///
/// [outcome] and [files] come from the deterministic explanation;
/// [visualStatus] and [stories] from `report.json` (null status: no visual
/// comparison). [graph] says whether the evidence came from the impact
/// graph; then [role] is the component's role in it (null: the graph does
/// not link it to any changed symbol). Without graph, the role is derived
/// from [ownFiles] (the component's own files).
Triage triageComponent({
  required String outcome,
  required String? visualStatus,
  required List<FileExplanation> files,
  required List<StoryFact> stories,
  required bool graph,
  String? role,
  bool uncertain = false,
  List<String> path = const [],
  Set<String> ownFiles = const {},
  TriageOptions options = const TriageOptions(),
}) {
  final reasons = <TriageReason>[];
  final real = [
    for (final f in files)
      if (!f.cosmetic) f,
  ];
  final effectiveRole =
      role ??
      (graph
          ? null
          : real.any((f) => ownFiles.contains(f.path))
          ? 'changed'
          : real.isNotEmpty
          ? 'dependent'
          : null);
  final viaDependency =
      effectiveRole != null &&
      effectiveRole != 'changed' &&
      !real.any((f) => ownFiles.contains(f.path));

  switch (outcome) {
    case ExplainOutcomes.added:
      reasons.add(
        const TriageReason(
          code: TriageSignals.componentAdded,
          effect: TriageEffects.intentional,
          text: 'new component',
        ),
      );
      return _verdict(reasons);
    case ExplainOutcomes.removed:
      reasons.add(
        const TriageReason(
          code: TriageSignals.componentRemoved,
          effect: TriageEffects.review,
          text: 'component removed: check the apps that still use it',
        ),
      );
      return _verdict(reasons);
    case ExplainOutcomes.noDiff:
      reasons.add(
        const TriageReason(
          code: TriageSignals.noCodeDiff,
          effect: TriageEffects.info,
          text: 'the code diff is not available',
        ),
      );
      return _verdict(reasons);
  }

  if (visualStatus == null) {
    reasons.add(
      const TriageReason(
        code: TriageSignals.noVisualComparison,
        effect: TriageEffects.info,
        text: 'no visual comparison',
      ),
    );
    return _verdict(reasons);
  }

  if (visualStatus != 'changed') {
    if (real.isEmpty) {
      reasons.add(
        const TriageReason(
          code: TriageSignals.cosmeticOnly,
          effect: TriageEffects.info,
          text: 'only comments or formatting changed',
        ),
      );
    } else if (viaDependency) {
      final via = path.length > 1 ? ' (`${path.last}`)' : '';
      reasons.add(
        TriageReason(
          code: TriageSignals.dependentNoPixels,
          effect: TriageEffects.info,
          text:
              'a dependency$via changed but no captured story changed: '
              'the stories may not exercise it',
        ),
      );
    } else {
      reasons.add(
        const TriageReason(
          code: TriageSignals.codeNoPixels,
          effect: TriageEffects.info,
          text:
              'its code changed but no captured story changed: a story '
              'for the new behavior may be missing',
        ),
      );
    }
    return _verdict(reasons);
  }

  // Pixels changed.
  if (real.isEmpty) {
    if (effectiveRole == null) {
      reasons.add(
        TriageReason(
          code: TriageSignals.unexpectedPixels,
          effect: TriageEffects.review,
          text: graph
              ? 'pixels changed but neither its code nor any dependency '
                    'changed: possible regression (font, asset, external '
                    'package or rendering)'
              : 'pixels changed but neither its code nor what it imports '
                    'directly changed: possible regression (enable `graph` '
                    'to check deeper dependencies)',
        ),
      );
    } else {
      reasons.add(
        const TriageReason(
          code: TriageSignals.causeOutsideEvidence,
          effect: TriageEffects.review,
          text:
              'pixels changed and the graph links it to the change, but no '
              'code change was found in the files read',
        ),
      );
    }
    return _verdict(reasons, uncertain: uncertain);
  }

  final values = [
    for (final f in real)
      for (final l in f.literals)
        if (_isValue(l)) l,
  ];
  final full =
      values.isNotEmpty &&
      real.every(
        (f) =>
            f.literals.isNotEmpty &&
            !f.otherChanges &&
            !f.binary &&
            f.change != FileChangeKinds.added &&
            f.change != FileChangeKinds.removed,
      );
  if (!full) {
    reasons.add(
      const TriageReason(
        code: TriageSignals.structuralChange,
        effect: TriageEffects.info,
        text:
            'the code changed in ways no single value describes; '
            'compare Base and Head',
      ),
    );
    return _verdict(reasons, uncertain: uncertain);
  }

  // Same choice as the headline: a plain value before a whole call.
  final first = values.firstWhere(
    (l) => l.kind != LiteralKinds.code,
    orElse: () => values.first,
  );
  final where = '`${_base(first.file)}:${first.line ?? first.baseLine}`';
  if (viaDependency) {
    final via = path.length > 1 ? ' via `${path.last}`' : '';
    reasons.add(
      TriageReason(
        code: TriageSignals.dependencyExplains,
        effect: TriageEffects.intentional,
        text: '${_valueText(first)} in $where$via explains the change',
        file: first.file,
        line: first.line ?? first.baseLine,
      ),
    );
  } else {
    reasons.add(
      TriageReason(
        code: TriageSignals.literalExplains,
        effect: TriageEffects.intentional,
        text: '${_valueText(first)} in $where explains the change',
        file: first.file,
        line: first.line ?? first.baseLine,
      ),
    );
  }

  // Small numeric tweaks should not repaint most of a story. A value call
  // counts when only its numbers changed (`EdgeInsets.all(12)` → `(13)`).
  final small = values.every((l) {
    final pairs = _numberChanges(l);
    return pairs != null && pairs.every((p) => _isSmall(p.$1, p.$2, options));
  });
  if (small) {
    final big = [
      for (final s in stories)
        if (s.percent >= options.largeStoryPercent) s,
    ];
    if (big.isNotEmpty) {
      final s = big.first;
      reasons.add(
        TriageReason(
          code: TriageSignals.diffExceedsLiterals,
          effect: TriageEffects.review,
          text:
              '`${s.name}` changed ${_pct(s.percent)} for small value '
              'changes only: check for a side effect',
          story: s.id,
        ),
      );
    }
  }
  return _verdict(reasons, uncertain: uncertain);
}

/// Tokens of a rendered value: hex literals and identifiers stay whole, so
/// only decimal numbers are compared.
final _valueToken = RegExp(
  r'0[xX][0-9a-fA-F]+|[A-Za-z_$][\w$]*|\d+(?:\.\d+)?|\S',
);
final _decimal = RegExp(r'^\d+(?:\.\d+)?$');

/// The Base → Head pairs of decimal numbers of [l] when nothing else
/// changed (`const` ignored); null when anything else changed or no number
/// did.
List<(num, num)>? _numberChanges(CodeLiteral l) {
  if (l.kind != LiteralKinds.number && l.kind != LiteralKinds.code) {
    return null;
  }
  List<String> tokens(String s) => [
    for (final m in _valueToken.allMatches(s))
      if (m.group(0) != 'const') m.group(0)!,
  ];
  final a = tokens(l.before);
  final b = tokens(l.after);
  if (a.isEmpty || a.length != b.length) return null;
  final pairs = <(num, num)>[];
  for (var i = 0; i < a.length; i++) {
    if (a[i] == b[i]) continue;
    if (!_decimal.hasMatch(a[i]) || !_decimal.hasMatch(b[i])) return null;
    pairs.add((num.parse(a[i]), num.parse(b[i])));
  }
  return pairs.isEmpty ? null : pairs;
}

bool _isSmall(num a, num b, TriageOptions options) {
  final delta = (b - a).abs();
  return delta <= options.smallNumberDelta ||
      (a != 0 && delta / a.abs() <= options.smallRelativeDelta);
}

Triage _verdict(List<TriageReason> reasons, {bool uncertain = false}) {
  if (uncertain) {
    reasons.add(
      const TriageReason(
        code: TriageSignals.uncertainPath,
        effect: TriageEffects.info,
        text: 'the graph path goes through a widget picked at runtime',
      ),
    );
  }
  final effects = {for (final r in reasons) r.effect};
  final verdict = effects.contains(TriageEffects.review)
      ? TriageVerdicts.review
      : effects.contains(TriageEffects.intentional)
      ? TriageVerdicts.intentional
      : TriageVerdicts.unknown;
  return Triage(verdict: verdict, reasons: List.unmodifiable(reasons));
}

String _base(String path) => path.split('/').last;

String _pct(double v) =>
    v >= 10 ? '${v.toStringAsFixed(1)}%' : '${v.toStringAsFixed(2)}%';

String _code(String s) => '`${s.replaceAll('`', "'")}`';

String _valueText(CodeLiteral l) {
  final name = l.name == null ? '' : '${l.name} ';
  return switch (l.kind) {
    LiteralKinds.propAdded => '${_code(l.name ?? '')} added',
    LiteralKinds.propRemoved => '${_code(l.name ?? '')} removed',
    _ when l.before.isEmpty => '${name}added ${_code(l.after)}',
    _ when l.after.isEmpty => '${name}removed ${_code(l.before)}',
    _ => '$name${_code(l.before)} → ${_code(l.after)}',
  };
}
