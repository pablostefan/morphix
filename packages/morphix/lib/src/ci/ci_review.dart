import 'dart:convert';
import 'dart:io';

import 'ci_diff.dart';
import 'ci_report.dart';

/// File written next to `morphix_manifest.json` in the Head preview.
const reviewFileName = 'morphix-review.json';

/// Stays 1: every field added by the graph, AI and Figma plans is optional.
const reviewSchemaVersion = 1;

/// Summary of one review axis (`visual`, `impact`, `explain`, `figma`).
///
/// [data] holds only the numbers and short strings the axis owns (used by
/// the comment, the Studio sidebar and the re-gate). Detailed results go in
/// the axis' own file (`morphix-graph/graph.json`, ...).
class ReviewAxis {
  const ReviewAxis({this.enabled = false, this.data = const {}});

  factory ReviewAxis.fromJson(Object? json) {
    if (json is! Map) return const ReviewAxis();
    final data = <String, Object?>{
      for (final e in json.entries)
        if (e.key != 'enabled') '${e.key}': e.value,
    };
    return ReviewAxis(enabled: json['enabled'] == true, data: data);
  }

  /// Visual axis from `morphix-diff/report.json`. [summary] is null when no
  /// diff ran (no Base yet, runner failed).
  factory ReviewAxis.visual({
    required bool enabled,
    required DiffSummary? summary,
  }) => ReviewAxis(
    enabled: enabled,
    data: summary == null
        ? const {}
        : {
            'changedComponents': summary.changedComponents,
            'changedStories': summary.changedStories,
            'totalStories': summary.totalStories,
            'maxPercent': summary.maxPercent,
            if (summary.captureFailures > 0)
              'captureFailures': summary.captureFailures,
            if (summary.captureWarnings > 0)
              'captureWarnings': summary.captureWarnings,
          },
  );

  final bool enabled;
  final Map<String, Object?> data;

  /// Integer value of [key] in [data], 0 when absent or not a number.
  int count(String key) {
    final v = data[key];
    return v is num ? v.toInt() : int.tryParse('$v') ?? 0;
  }

  Map<String, Object?> toJson() => {'enabled': enabled, ...data};
}

/// Keys of `axes.figma` read by [evaluateGate]. The Figma plan fills them
/// from its own `gate` levels; F0 only reads the counts.
abstract final class FigmaAxisKeys {
  /// Components whose Figma divergence is at a `block` level.
  static const blocking = 'blocking';

  /// Components whose Figma divergence is at a `warn` level.
  static const warnings = 'warnings';
}

/// Keys of `axes.fuzz` (docs/plans/knob-fuzz.md). [evaluateGate] reads only
/// [blocking].
abstract final class FuzzAxisKeys {
  /// Findings that block the gate (`fuzz.gate: block`); 0 with `warn`.
  static const blocking = 'blocking';

  /// Total findings, every kind counted in `fuzz.kinds`.
  static const findings = 'findings';

  /// Components with at least one finding.
  static const components = 'components';

  /// Whether a limit (stories, cases, time) cut the run short.
  static const truncated = 'truncated';
}

/// Keys of `axes.a11y` (docs/plans/pages-flows-a11y.md, VO-2).
/// [evaluateGate] reads only [blocking].
abstract final class A11yAxisKeys {
  /// New findings that block the gate (`a11y.gate: block` with a Base
  /// reading); 0 with `warn`.
  static const blocking = 'blocking';

  /// Findings of the Head reading.
  static const findings = 'findings';

  /// Findings the pull request introduces (absent from the Base).
  static const newFindings = 'newFindings';

  /// Stories whose reading script differs from the Base.
  static const readingChanges = 'readingChanges';

  /// Components with a new finding or a changed reading.
  static const components = 'components';

  /// Whether the Base reading was available to compare.
  static const baseAvailable = 'baseAvailable';
}

/// The `axes` object of `morphix-review.json` (and of the PR comment state).
///
/// [fuzz] came after F0: unlike the other four it is written only when it
/// ran, so reviews and comment states without it stay byte for byte the
/// same.
class ReviewAxes {
  const ReviewAxes({
    this.visual,
    this.impact,
    this.explain,
    this.figma,
    this.fuzz,
    this.a11y,
  });

  factory ReviewAxes.fromJson(Object? json) {
    if (json is! Map) return const ReviewAxes();
    ReviewAxis? axis(String key) =>
        json[key] is Map ? ReviewAxis.fromJson(json[key]) : null;
    return ReviewAxes(
      visual: axis('visual'),
      impact: axis('impact'),
      explain: axis('explain'),
      figma: axis('figma'),
      fuzz: axis('fuzz'),
      a11y: axis('a11y'),
    );
  }

  final ReviewAxis? visual;
  final ReviewAxis? impact;
  final ReviewAxis? explain;
  final ReviewAxis? figma;
  final ReviewAxis? fuzz;
  final ReviewAxis? a11y;

  /// Whether an axis other than `visual` ran. Only then the PR comment state
  /// carries `axes`, so comments without new axes stay as they are today.
  bool get hasExtraAxes =>
      (impact?.enabled ?? false) ||
      (explain?.enabled ?? false) ||
      (figma?.enabled ?? false) ||
      (fuzz?.enabled ?? false) ||
      (a11y?.enabled ?? false);

  ReviewAxes copyWith({
    ReviewAxis? visual,
    ReviewAxis? impact,
    ReviewAxis? explain,
    ReviewAxis? figma,
    ReviewAxis? fuzz,
    ReviewAxis? a11y,
  }) => ReviewAxes(
    visual: visual ?? this.visual,
    impact: impact ?? this.impact,
    explain: explain ?? this.explain,
    figma: figma ?? this.figma,
    fuzz: fuzz ?? this.fuzz,
    a11y: a11y ?? this.a11y,
  );

  /// Every F0 axis is written; an absent one is `{"enabled": false}`.
  /// `fuzz` only when it ran.
  Map<String, Object?> toJson() => {
    'visual': (visual ?? const ReviewAxis()).toJson(),
    'impact': (impact ?? const ReviewAxis()).toJson(),
    'figma': (figma ?? const ReviewAxis()).toJson(),
    'explain': (explain ?? const ReviewAxis()).toJson(),
    if (fuzz != null) 'fuzz': fuzz!.toJson(),
    if (a11y != null) 'a11y': a11y!.toJson(),
  };
}

/// Per-component entry of `morphix-review.json`. Each axis owns its
/// sub-object; null means the axis is off or has nothing for the component.
class ComponentReview {
  const ComponentReview({
    this.change,
    this.visual,
    this.impact,
    this.explain,
    this.figma,
    this.fuzz,
    this.a11y,
  });

  factory ComponentReview.fromJson(Object? json) {
    if (json is! Map) return const ComponentReview();
    Map<String, Object?>? sub(String key) {
      final v = json[key];
      return v is Map ? {for (final e in v.entries) '${e.key}': e.value} : null;
    }

    final change = json['change'];
    return ComponentReview(
      change: change is String ? change : null,
      visual: sub('visual'),
      impact: sub('impact'),
      explain: sub('explain'),
      figma: sub('figma'),
      fuzz: sub('fuzz'),
      a11y: sub('a11y'),
    );
  }

  /// `added`, `modified` or `removed` (from git and the manifests); null when
  /// the component only shows up in the visual diff (`diff.scope: all`).
  final String? change;
  final Map<String, Object?>? visual;
  final Map<String, Object?>? impact;
  final Map<String, Object?>? explain;
  final Map<String, Object?>? figma;

  /// Knob fuzz findings (`{findings, kinds, headline}`); omitted from the
  /// JSON when null (the axis came after F0).
  final Map<String, Object?>? fuzz;

  /// VoiceOver reading (`{findings, newFindings, readingChanges, headline}`);
  /// omitted from the JSON when null.
  final Map<String, Object?>? a11y;

  ComponentReview withAxis(String axis, Map<String, Object?>? value) =>
      ComponentReview(
        change: change,
        visual: axis == 'visual' ? value : visual,
        impact: axis == 'impact' ? value : impact,
        explain: axis == 'explain' ? value : explain,
        figma: axis == 'figma' ? value : figma,
        fuzz: axis == 'fuzz' ? value : fuzz,
        a11y: axis == 'a11y' ? value : a11y,
      );

  Map<String, Object?> toJson() => {
    if (change != null) 'change': change,
    'visual': visual,
    'impact': impact,
    'explain': explain,
    'figma': figma,
    if (fuzz != null) 'fuzz': fuzz,
    if (a11y != null) 'a11y': a11y,
  };
}

/// Contents of `morphix-review.json` (contract 2 of
/// `docs/plans/shared-foundation.md`).
class MorphixReview {
  const MorphixReview({
    required this.sha,
    required this.baseSha,
    this.axes = const ReviewAxes(),
    this.components = const {},
  });

  factory MorphixReview.fromJson(Map<String, Object?> json) {
    final comps = json['components'];
    return MorphixReview(
      sha: '${json['sha'] ?? ''}',
      baseSha: '${json['baseSha'] ?? ''}',
      axes: ReviewAxes.fromJson(json['axes']),
      components: {
        if (comps is Map)
          for (final e in comps.entries)
            '${e.key}': ComponentReview.fromJson(e.value),
      },
    );
  }

  final String sha;
  final String baseSha;
  final ReviewAxes axes;
  final Map<String, ComponentReview> components;

  /// Fills one axis: its summary in `axes` and its sub-object per component.
  /// Used by the graph, AI and Figma steps of `_review()`.
  MorphixReview withAxis(
    String axis,
    ReviewAxis summary, {
    Map<String, Map<String, Object?>> components = const {},
  }) {
    final next = {...this.components};
    for (final e in components.entries) {
      next[e.key] = (next[e.key] ?? const ComponentReview()).withAxis(
        axis,
        e.value,
      );
    }
    return MorphixReview(
      sha: sha,
      baseSha: baseSha,
      axes: switch (axis) {
        'visual' => axes.copyWith(visual: summary),
        'impact' => axes.copyWith(impact: summary),
        'explain' => axes.copyWith(explain: summary),
        'figma' => axes.copyWith(figma: summary),
        'fuzz' => axes.copyWith(fuzz: summary),
        'a11y' => axes.copyWith(a11y: summary),
        _ => throw ArgumentError.value(axis, 'axis', 'unknown review axis'),
      },
      components: next,
    );
  }

  Map<String, Object?> toJson() => {
    'schemaVersion': reviewSchemaVersion,
    'sha': sha,
    'baseSha': baseSha,
    'axes': axes.toJson(),
    'components': {for (final e in components.entries) e.key: e.value.toJson()},
  };
}

/// Builds the review with the visual axis only (what F0 has).
///
/// Components are the ones in [changes] plus the ones the visual diff
/// reported, in that order.
MorphixReview buildReview({
  required String sha,
  required String baseSha,
  required bool visualEnabled,
  required Map<String, ComponentChange> changes,
  required Map<String, Object?>? report,
}) {
  final diffComps = (report?['components'] as Map?) ?? const {};
  final ids = <String>{...changes.keys, for (final k in diffComps.keys) '$k'};
  return MorphixReview(
    sha: sha,
    baseSha: baseSha,
    axes: ReviewAxes(
      visual: ReviewAxis.visual(
        enabled: visualEnabled,
        summary: report == null ? null : DiffSummary.fromReport(report),
      ),
    ),
    components: {
      for (final id in ids)
        id: ComponentReview(
          change: changes[id]?.name,
          visual: _visualOf(diffComps[id]),
        ),
    },
  );
}

Map<String, Object?>? _visualOf(Object? diff) {
  if (diff is! Map) return null;
  final pct = diff['maxContentDiffPercent'] ?? diff['maxDiffPercent'];
  return {
    'status': '${diff['status'] ?? 'unchanged'}',
    if (pct is num) 'maxContentDiffPercent': pct,
  };
}

/// Writes `<dir>/morphix-review.json` and returns the file.
File writeReview(String dir, MorphixReview review) =>
    File('$dir/$reviewFileName')..writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(review.toJson()),
    );

/// Reads a `morphix-review.json`; null when missing or not valid JSON.
MorphixReview? readReview(String path) {
  final file = File(path);
  if (!file.existsSync()) return null;
  try {
    final json = jsonDecode(file.readAsStringSync());
    return json is Map<String, Object?> ? MorphixReview.fromJson(json) : null;
  } on FormatException {
    return null;
  }
}
