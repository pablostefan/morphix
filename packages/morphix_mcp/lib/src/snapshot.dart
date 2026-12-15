import 'a11y.dart';
import 'fuzz.dart';
import 'project.dart';
import 'sources.dart';

/// Name of the check run written by `morphix ci` (`reviewStatusName` in
/// `packages/morphix/lib/src/ci/ci_report.dart`).
const reviewCheckName = 'Morphix Visual Review';

final _teamScopePattern = RegExp(r'^[a-z0-9][a-z0-9_-]*$');

/// Returns a team scope only when it is a safe, canonical identifier.
String? validatedTeamScope(Object? value) =>
    value is String && _teamScopePattern.hasMatch(value) ? value : null;

/// Name of the review check for the requested team scope, if any.
String reviewCheckNameForScope(String? teamScope) =>
    teamScope == null ? reviewCheckName : '$reviewCheckName ($teamScope)';

/// Published files read by the MCP (paths inside the branch preview).
abstract final class PublishedFiles {
  static const manifest = 'morphix_manifest.json';
  static const review = 'morphix-review.json';
  static const report = 'morphix-diff/report.json';
  static const graph = 'morphix-graph/graph.json';
  static const impact = 'morphix-graph/impact.json';
  static const explain = 'morphix-explain/explain.json';
  static const analytics = 'morphix-analytics/analytics.json';
  static const governance = 'morphix-governance/governance.json';
  static const governancePr = 'morphix-governance/pr.json';
  static const fuzz = 'morphix-fuzz/fuzz.json';
  static const a11y = 'morphix-a11y/a11y.json';
}

/// Why some data is missing. Rendered as notices, never as errors.
enum Gap {
  /// PR from a fork: `morphix ci` does not diff or publish it (MX-304).
  fork,

  /// No HTTPS URL for the previews (artifact, or bucket without
  /// `previews.public_url`).
  noPreviewsUrl,

  /// Nothing published for the branch.
  noPreview,

  /// Preview published, but no `morphix-review.json` and no
  /// `report.json`: no visual comparison.
  noVisual,

  /// No impact data (graph off or failed).
  noImpact,

  /// Preview published, but no `morphix-explain/explain.json`: no code
  /// explanation, triage or token check (A0 off, or an older preview).
  noExplain,

  /// The published files are from another commit than the PR head.
  stale,

  /// Some published file could not be read (preview error) or has an
  /// unsupported `schemaVersion`; see [PrSnapshot.problems].
  previewError,
}

/// Everything the tools know about one pull request. Missing files are
/// null; [gaps] says why.
class PrSnapshot {
  PrSnapshot({
    required this.project,
    required this.pr,
    required this.files,
    required this.manifest,
    required this.review,
    required this.report,
    required this.impact,
    required this.explain,
    required this.check,
    required this.a11y,
    required this.baseA11y,
    this.fuzz,
    required this.store,
    required this.problems,
  });

  final MorphixProject project;
  final PullRequest pr;
  final List<PullFile> files;
  final Map<String, Object?>? manifest;
  final Map<String, Object?>? review;
  final Map<String, Object?>? report;
  final Map<String, Object?>? impact;
  final Map<String, Object?>? explain;
  final ReviewCheck? check;
  final A11yReport? a11y;
  final A11yReport? baseA11y;
  final FuzzReport? fuzz;
  final PreviewStore store;

  /// Published file (path) to why it was left out: the preview answered an
  /// error, or the file has an unsupported `schemaVersion`. Filled while
  /// loading, and by [graph].
  final Map<String, String> problems;

  /// Head accessibility results compared with the Base when available.
  late final A11yComparison? a11yComparison = _buildA11yComparison();

  A11yComparison? _buildA11yComparison() {
    final head = a11y;
    if (head == null) return null;
    final summary = axis('a11y');
    final baseAvailable = summary['baseAvailable'];
    return compareA11y(
      head,
      baseA11y,
      baseAvailable: baseAvailable is bool ? baseAvailable : null,
    );
  }

  int? get a11yFindingCount {
    final count = axis('a11y')['findings'];
    return count is num ? count.toInt() : a11yComparison?.findings;
  }

  bool? get a11yBaseAvailable {
    final available = axis('a11y')['baseAvailable'];
    return available is bool ? available : a11yComparison?.baseAvailable;
  }

  int? get a11yRegressionCount {
    if (a11yBaseAvailable == false) return null;
    final count = axis('a11y')['newFindings'];
    return count is num ? count.toInt() : a11yComparison?.newFindings;
  }

  int? get a11yReadingChanges {
    if (a11yBaseAvailable == false) return null;
    final count = axis('a11y')['readingChanges'];
    return count is num ? count.toInt() : a11yComparison?.readingChanges;
  }

  Map<String, Object?>? _graph;
  bool _graphLoaded = false;

  String get slug => slugify(pr.headRef);
  String get version => pr.shortSha;

  /// `sha` of the published review (or report), when present.
  String get publishedSha =>
      '${review?['sha'] ?? report?['headSha'] ?? _map(manifest?['build'])['sha'] ?? ''}';

  /// Team scope from the published manifest, when it has a valid identifier.
  String? get teamScope {
    final value = _map(manifest?['build'])['teamScope'];
    return validatedTeamScope(value) ?? project.teamScope;
  }

  String get expectedCheckName => reviewCheckNameForScope(teamScope);

  Set<Gap> get gaps => {
    if (pr.isFork) Gap.fork,
    if (!store.available) Gap.noPreviewsUrl,
    if (store.available &&
        manifest == null &&
        review == null &&
        !problems.containsKey(PublishedFiles.manifest) &&
        !problems.containsKey(PublishedFiles.review))
      Gap.noPreview,
    if (review == null && report == null) Gap.noVisual,
    if (impact == null && axis('impact')['enabled'] != true) Gap.noImpact,
    if (store.available &&
        !pr.isFork &&
        explain == null &&
        (manifest != null || review != null) &&
        !problems.containsKey(PublishedFiles.explain))
      Gap.noExplain,
    if (publishedSha.isNotEmpty &&
        !pr.headSha.startsWith(publishedSha) &&
        !publishedSha.startsWith(pr.headSha))
      Gap.stale,
    if (problems.isNotEmpty) Gap.previewError,
  };

  /// Whether the diff runner compared pixels for this PR.
  bool get hasVisual =>
      report != null || axis('visual')['enabled'] == true && review != null;

  /// `axes.<name>` of the review, empty when absent.
  Map<String, Object?> axis(String name) => _map(_map(review?['axes'])[name]);

  /// Component ids of the Head manifest, in manifest order.
  List<String> get manifestIds => [
    for (final c in _list(manifest?['components']))
      if (c is Map && c['id'] != null) '${c['id']}',
  ];

  /// The manifest entry of [id], or empty.
  Map<String, Object?> component(String id) {
    for (final c in _list(manifest?['components'])) {
      if (c is Map<String, Object?> && c['id'] == id) return c;
    }
    return const {};
  }

  String title(String id) => '${component(id)['title'] ?? id}';

  /// `components.<id>` of the review, empty when absent.
  Map<String, Object?> reviewOf(String id) =>
      _map(_map(review?['components'])[id]);

  /// `components.<id>` of the visual report, empty when absent.
  Map<String, Object?> visualOf(String id) =>
      _map(_map(report?['components'])[id]);

  /// `components.<id>` of the impact (impact.json, falling back to the
  /// `impact` sub-object of the review).
  Map<String, Object?> impactOf(String id) {
    final fromImpact = _map(_map(impact?['components'])[id]);
    return fromImpact.isNotEmpty ? fromImpact : _map(reviewOf(id)['impact']);
  }

  /// `components.<id>` of the code explanation: `explain.json`, falling back
  /// to the `explain` sub-object of the review (verdict, confidence,
  /// headline and reason codes only).
  Map<String, Object?> explainOf(String id) {
    final full = _map(_map(explain?['components'])[id]);
    return full.isNotEmpty ? full : _map(reviewOf(id)['explain']);
  }

  /// Ids with an explanation, in published order.
  List<String> get explainedIds {
    final e = explain;
    final source = e != null
        ? _map(e['components'])
        : _map(review?['components']);
    return [
      for (final id in source.keys)
        if (explainOf(id).isNotEmpty) id,
    ];
  }

  /// Whether `explain.json` carries a token check.
  bool get hasTokenCheck => explain?['tokenCheck'] is Map;

  /// `tokenCheck` of `explain.json`, empty when absent.
  Map<String, Object?> get tokenCheck => _map(explain?['tokenCheck']);

  /// Token check findings; only those that mention [component] when given.
  List<Map<String, Object?>> tokenFindings({String? component}) => [
    for (final f in _list(tokenCheck['findings']))
      if (f is Map<String, Object?> &&
          (component == null || _list(f['components']).contains(component)))
        f,
  ];

  /// Ids with any data in this PR: review components, then visual report
  /// components with a change, then impact components that are in the
  /// manifest (impact.json is unfiltered).
  List<String> get componentIds {
    final known = manifestIds.toSet();
    final ids = <String>[
      ..._map(review?['components']).keys,
      if (fuzz != null)
        for (final e in fuzz!.byComponent.entries)
          if (e.value.isNotEmpty) e.key,
      for (final e in _map(report?['components']).entries)
        if (_map(e.value)['status'] != 'unchanged') e.key,
      for (final id in _map(impact?['components']).keys)
        if (known.isEmpty || known.contains(id)) id,
    ];
    return {...ids}.toList();
  }

  /// Resolves what the user typed (id, title or class name) to an id.
  String? resolveComponent(String query) {
    final q = query.trim().toLowerCase();
    final snake = query
        .trim()
        .replaceAllMapped(RegExp(r'(?<=[a-z0-9])([A-Z])'), (m) => '_${m[1]}')
        .toLowerCase();
    final ids = {
      ...manifestIds,
      ...componentIds,
      ..._map(explain?['components']).keys,
    };
    for (final id in ids) {
      if (id.toLowerCase() == q || id == snake) return id;
    }
    for (final id in ids) {
      if (title(id).toLowerCase() == q) return id;
    }
    return null;
  }

  /// The Head `graph.json`, fetched on first use.
  Future<Map<String, Object?>?> graph() async {
    if (!_graphLoaded) {
      _graph = await readPublished(
        store,
        slug,
        PublishedFiles.graph,
        problems,
        version: version,
      );
      _graphLoaded = true;
    }
    return _graph;
  }

  /// Studio compare link, same query as `StudioLinks.compare`.
  String studioUrl({String? component, String? story}) {
    if (!store.available || (manifest == null && review == null)) return '';
    final baseSha = '${review?['baseSha'] ?? report?['baseSha'] ?? ''}';
    final baseShort = baseSha.length > 12 ? baseSha.substring(0, 12) : baseSha;
    final changed = [
      for (final id in componentIds)
        if (reviewOf(id)['change'] != null ||
            _map(reviewOf(id)['visual'])['status'] == 'changed')
          id,
    ];
    final ids = changed.isNotEmpty ? changed : componentIds;
    final id = component ?? (ids.isEmpty ? '' : ids.first);
    // Values come from published files: encode them so they cannot break the
    // URL or the Markdown link around it.
    String q(String v) => Uri.encodeQueryComponent(v);
    return '${(project.studioUrl ?? store.baseUrl).replaceAll(RegExp(r'/+$'), '')}/?compare=1&component=${q(id)}'
        '${story == null ? '' : '&story=${q(story)}'}'
        '&base=${q(slugify(pr.baseRef))}&head=${q(slug)}'
        '&vbase=${q(baseShort)}&vhead=${q(version)}'
        '&changed=${changed.map(q).join(',')}'
        '&pr=${pr.number}&repo=${q(project.repo)}'
        '${hasVisual ? '&mode=diff' : ''}';
  }

  /// Absolute URL of a published file of this preview.
  String fileUrl(String path) => store.url(slug, path, version: version);
}

/// Loads [PrSnapshot]s and keeps them for [ttl] (one conversation asks
/// several questions about the same PR).
class PrLoader {
  PrLoader({
    required this.project,
    required this.github,
    required this.store,
    this.ttl = const Duration(seconds: 60),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final MorphixProject project;
  final GitHubApi github;
  final PreviewStore store;
  final Duration ttl;
  final DateTime Function() _now;
  final _cache = <int, (DateTime, PrSnapshot)>{};

  /// [pr] is a number (`12`, `#12`) or a PR URL of [MorphixProject.repo].
  Future<PrSnapshot> load(String pr) async {
    final number = parsePrNumber(pr, project.repo);
    final hit = _cache[number];
    if (hit != null && _now().difference(hit.$1) < ttl) return hit.$2;

    final info = await github.pullRequest(project.repo, number);
    final v = info.shortSha;
    final slug = slugify(info.headRef);
    final problems = <String, String>{};
    Future<Map<String, Object?>?> json(
      String path, {
      bool checkSchema = true,
    }) => info.isFork
        ? Future.value()
        : readPublished(
            store,
            slug,
            path,
            problems,
            version: v,
            checkSchema: checkSchema,
          );
    final results = await Future.wait<Object?>([
      github.pullFiles(project.repo, number),
      json(PublishedFiles.manifest, checkSchema: false),
      json(PublishedFiles.review),
      json(PublishedFiles.report),
      json(PublishedFiles.impact),
      json(PublishedFiles.explain),
      json(PublishedFiles.a11y),
      info.isFork
          ? Future<Map<String, Object?>?>.value()
          : readPublished(
              store,
              slugify(info.baseRef),
              PublishedFiles.a11y,
              problems,
              version: info.baseShortSha,
              problemKey: 'Base ${PublishedFiles.a11y}',
            ),
    ]);
    final manifest = results[1] as Map<String, Object?>?;
    final publishedScope = _map(manifest?['build'])['teamScope'];
    if (project.teamScope != null &&
        publishedScope != null &&
        publishedScope != project.teamScope) {
      throw MorphixMcpException(
        'Manifesto publicado pertence a outro escopo de equipe.',
      );
    }
    final teamScope = validatedTeamScope(publishedScope) ?? project.teamScope;
    final check = await github.reviewCheck(
      project.repo,
      info.headSha,
      reviewCheckNameForScope(teamScope),
    );
    A11yReport? parseA11y(Object? value, String source) {
      if (value == null) return null;
      try {
        return A11yReport.fromJson(value as Map<String, Object?>);
      } on Object {
        problems[source] = 'relatório de acessibilidade inválido';
        return null;
      }
    }

    final review = results[2] as Map<String, Object?>?;
    final axis = _map(_map(review?['axes'])['fuzz']);
    FuzzReport? fuzz;
    if (axis['enabled'] == true &&
        axis['failed'] != true &&
        review?['sha'] == info.headSha) {
      final data = await json(PublishedFiles.fuzz);
      if (data != null) {
        fuzz = FuzzReport.parse(
          data,
          axis,
          matchesBase:
              info.baseSha.isNotEmpty && review?['baseSha'] == info.baseSha,
        );
        if (fuzz == null) {
          problems[PublishedFiles.fuzz] =
              'relatório de limites inválido ou divergente';
        }
      }
    }
    final snap = PrSnapshot(
      project: project,
      pr: info,
      files: results[0]! as List<PullFile>,
      manifest: manifest,
      review: review,
      fuzz: fuzz,
      report: results[3] as Map<String, Object?>?,
      impact: results[4] as Map<String, Object?>?,
      explain: results[5] as Map<String, Object?>?,
      a11y: parseA11y(results[6], PublishedFiles.a11y),
      baseA11y: parseA11y(results[7], 'Base ${PublishedFiles.a11y}'),
      check: check,
      store: store,
      problems: problems,
    );
    _cache[number] = (_now(), snap);
    return snap;
  }
}

/// Reads one published JSON file without failing the whole answer: an
/// unreadable file (preview error) or one whose `schemaVersion` is not 1 is
/// recorded in [problems] and treated as absent. Only the `manifest` skips
/// the schema check ([checkSchema] false).
Future<Map<String, Object?>?> readPublished(
  PreviewStore store,
  String slug,
  String path,
  Map<String, String> problems, {
  String version = '',
  bool checkSchema = true,
  String? problemKey,
}) async {
  final key = problemKey ?? path;
  try {
    final json = await store.json(slug, path, version: version);
    if (json != null && checkSchema && json['schemaVersion'] != 1) {
      problems[key] =
          'schemaVersion ${json['schemaVersion'] ?? 'ausente'} não suportado '
          '(esperado 1)';
      return null;
    }
    return json;
  } on MorphixMcpException catch (e) {
    problems[key] = e.message;
    return null;
  }
}

/// `12`, `#12` or `https://github.com/<repo>/pull/12`.
int parsePrNumber(String input, String repo) {
  final s = input.trim();
  final plain = RegExp(r'^#?(\d+)$').firstMatch(s);
  if (plain != null) return int.parse(plain[1]!);
  final url = RegExp(r'github\.com/([\w.-]+/[\w.-]+)/pull/(\d+)').firstMatch(s);
  if (url != null) {
    if (url[1]!.toLowerCase() != repo.toLowerCase()) {
      throw MorphixMcpException(
        'A PR é de ${url[1]}, mas o projeto aberto é $repo. Abra a pasta '
        'desse repositório ou use --repo.',
      );
    }
    return int.parse(url[2]!);
  }
  throw MorphixMcpException(
    'PR inválida: use o número (12) ou o link da PR no GitHub.',
  );
}

Map<String, Object?> _map(Object? v) =>
    v is Map<String, Object?> ? v : const <String, Object?>{};

List<Object?> _list(Object? v) => v is List ? v : const [];
