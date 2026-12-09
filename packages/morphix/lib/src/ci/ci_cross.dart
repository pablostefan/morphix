/// Structural × visual cross-check of the impact axis and the target list of
/// `diff.scope: affected` (phase G2 of docs/plans/impact-graph.md).
///
/// The graph says which components *should* change; the pixel diff says
/// which ones *did*. Crossing both gives one `visual` value per component
/// (`components.<id>.impact.visual` in `morphix-review.json`).
library;

import 'ci_impact.dart';

/// Values of `components.<id>.impact.visual` in `morphix-review.json`.
abstract final class ImpactVisuals {
  /// In the impact set and its pixels changed (structurally expected).
  static const changed = 'changed';

  /// In the impact set, compared, and no story changed.
  static const same = 'same';

  /// In the impact set but not compared (no story, outside the diff scope,
  /// or the visual diff did not run for it).
  static const unverified = 'unverified';

  /// Pixels changed but the graph links the component to no change of the
  /// PR ("change without an edge"): a false negative of the graph or a
  /// regression from outside the analyzed code (font, asset, package).
  static const unexpected = 'unexpected';
}

/// Role of [id] in [impact]: its `components` entry, else `global` when a
/// global node lists it (impact files written before the tool rolled global
/// readers into `components`), else null (outside the impact set).
///
/// The single membership rule of the impact set: the cross-check
/// ([crossImpact]) and the triage of the explain axis (`unexpected_pixels`)
/// both use it, so they never disagree on whether a component is linked.
String? impactRoleOf(GraphImpact impact, String id) {
  final role = impact.components[id]?.role;
  if (role != null && role != ImpactRoles.none) return role;
  for (final g in impact.globals) {
    if (g.components.contains(id)) return ImpactRoles.global;
  }
  return null;
}

/// Component ids of the impact set (changed, dependent, global), sorted.
List<String> impactSetIds(GraphImpact impact) => {
  for (final e in impact.components.entries)
    if (e.value.role != ImpactRoles.none) e.key,
  for (final g in impact.globals) ...g.components,
}.toList()..sort();

/// Result of [crossImpact].
class ImpactCross {
  const ImpactCross(this.visual);

  /// Component id to one of [ImpactVisuals], sorted by id: every component
  /// of the impact set, plus the [ImpactVisuals.unexpected] ones.
  final Map<String, String> visual;

  /// Ids with [value], sorted.
  List<String> idsWith(String value) => [
    for (final e in visual.entries)
      if (e.value == value) e.key,
  ];

  int count(String value) => visual.values.where((v) => v == value).length;

  /// Components whose pixels changed without a graph edge, sorted.
  List<String> get unexpected => idsWith(ImpactVisuals.unexpected);
}

/// Crosses the structural [impact] with the pixel diff [report]
/// (`morphix-diff/report.json`). Null when the visual diff did not run
/// ([report] null): nothing was verified, so no `visual` is written.
///
/// Rules, per component of the impact set:
/// - status `changed`, `added` or `removed` in the report: `changed`;
/// - status `unchanged` with at least one story: `same`;
/// - absent from the report, or with no story: `unverified`.
///
/// And per component of the report outside the impact set: status
/// `changed` gives `unexpected`. Added or removed components are never
/// `unexpected`: the add or remove itself explains the pixels.
ImpactCross? crossImpact(GraphImpact impact, Map<String, Object?>? report) {
  if (report == null) return null;
  final comps = report['components'];
  final byId = <String, Map>{
    if (comps is Map)
      for (final e in comps.entries)
        if (e.value is Map) '${e.key}': e.value as Map,
  };
  final visual = <String, String>{};
  for (final id in impactSetIds(impact)) {
    visual[id] = _visualOf(byId[id]);
  }
  for (final e in byId.entries) {
    if (visual.containsKey(e.key)) continue;
    if (e.value['status'] == 'changed' && impactRoleOf(impact, e.key) == null) {
      visual[e.key] = ImpactVisuals.unexpected;
    }
  }
  final sorted = visual.keys.toList()..sort();
  return ImpactCross({for (final id in sorted) id: visual[id]!});
}

String _visualOf(Map? entry) {
  if (entry == null) return ImpactVisuals.unverified;
  switch (entry['status']) {
    case 'changed' || 'added' || 'removed':
      return ImpactVisuals.changed;
    case 'unchanged':
      final stories = entry['totalStories'];
      return stories is num && stories <= 0
          ? ImpactVisuals.unverified
          : ImpactVisuals.same;
    default:
      return ImpactVisuals.unverified;
  }
}

/// Components compared with the direct threshold (`--direct-components` of
/// the runner): the git-changed ones and the whole impact set, sorted.
List<String> directComponentIds(
  GraphImpact impact,
  Iterable<String> gitChanged,
) => {...gitChanged, ...impactSetIds(impact)}.toList()..sort();

/// Why `scope: affected` compared every component.
abstract final class AffectedWidening {
  /// A global node changed or is reached and `diff.affected_on_global` is
  /// `all`.
  static const global = 'global';

  /// A changed file the graph cannot see (pubspec, asset, font).
  static const blindFile = 'blind_file';
}

/// What the runner compares for `diff.scope: affected`.
class AffectedScope {
  const AffectedScope({
    required this.scope,
    required this.direct,
    this.widenedBy,
    this.blindFile,
  });

  /// Scope passed to the runner: `affected`, or `all` when widened.
  final String scope;

  /// `--direct-components`: with `affected`, exactly what is compared
  /// (plus the git-changed and the added or removed components).
  final List<String> direct;

  /// One of [AffectedWidening] when [scope] is `all`; null otherwise.
  final String? widenedBy;

  /// The first graph-blind file, for [AffectedWidening.blindFile].
  final String? blindFile;
}

/// Plans `diff.scope: affected` from the impact of the PR.
///
/// - Compares exactly the git-changed components plus the impact set
///   (changed, structural dependents, global readers), with the direct
///   threshold and no story cap.
/// - Widens to `all` when a global node changed or is reached and
///   [onGlobal] is `all` (default: the theme reaches every widget through
///   `MaterialApp`, even those that never call `Theme.of`), or when a
///   changed file of the package is invisible to the graph
///   ([isGraphBlindFile]). Like Nx and TurboSnap with lockfiles and global
///   files.
///
/// [packageFiles] are the changed files relative to the analyzed package.
AffectedScope planAffectedScope({
  required GraphImpact impact,
  required Iterable<String> gitChanged,
  required List<String> packageFiles,
  String onGlobal = 'all',
}) {
  final direct = directComponentIds(impact, gitChanged);
  if (impact.hasGlobal && onGlobal == 'all') {
    return AffectedScope(
      scope: 'all',
      direct: direct,
      widenedBy: AffectedWidening.global,
    );
  }
  for (final f in packageFiles) {
    if (isGraphBlindFile(f)) {
      return AffectedScope(
        scope: 'all',
        direct: direct,
        widenedBy: AffectedWidening.blindFile,
        blindFile: f,
      );
    }
  }
  return AffectedScope(scope: 'affected', direct: direct);
}

const _ignoredDirs = [
  'test/',
  'integration_test/',
  'test_driver/',
  'doc/',
  'docs/',
  '.github/',
  '.dart_tool/',
  'build/',
];

/// Whether a changed file (relative to the analyzed package) can change the
/// pixels without the graph seeing it: `pubspec.yaml`/`pubspec.lock`
/// (dependencies, fonts, assets), and any non-Dart file that is not
/// documentation, a dotfile, `analysis_options.yaml` or under a test, docs
/// or build folder (images, fonts, JSON read at runtime, `morphix.yaml`).
/// Dart files are seen by the graph.
bool isGraphBlindFile(String packagePath) {
  final path = packagePath.replaceAll('\\', '/');
  final name = path.split('/').last;
  if (name == 'pubspec.yaml' || name == 'pubspec.lock') return true;
  if (path.endsWith('.dart')) return false;
  if (name.startsWith('.') || name == 'analysis_options.yaml') return false;
  final lower = name.toLowerCase();
  if (lower.endsWith('.md') || lower == 'license' || lower.endsWith('.txt')) {
    return false;
  }
  for (final d in _ignoredDirs) {
    if (path.startsWith(d)) return false;
  }
  return true;
}
