import "dart:convert";

import 'package:morphix_graph/morphix_graph.dart';

import 'config.dart';
import 'source.dart';

/// Current PR metadata and verified preview evidence. Optional artifacts are
/// never substituted with stale data, and missing evidence stays explicit.
class PrContext {
  PrContext(
    this.number,
    this.headSha,
    this.baseRef,
    this.headRef,
    this.prBaseSha,
    this.pr,
    this.warnings,
  );
  final int number;
  final String headSha, baseRef, headRef;
  final String prBaseSha;
  final Json pr;
  final List<String> warnings;
  Json? state, check, review, report, manifest;
  Graph? graph, baseGraph;
  List<Json> files = [];
  bool filesComplete = false;
  String? baseSha;
  Uri? studio;

  Json get components => object(review?['components']);
}

class ContextReader {
  ContextReader(this.config, {Source? source})
    : source = source ?? Source(config);
  final Config config;
  final Source source;

  Future<PrContext> load(
    Object? input, {
    bool needGraph = false,
    bool needFiles = false,
    bool needManifest = false,
  }) async {
    final n = config.parsePr(input);
    final fixture = 'pr/$n';
    final pr = object(
      await source.api('pulls/$n', fixture: '$fixture/pr.json'),
    );
    final head = object(pr['head']);
    final base = object(pr['base']);
    final sha = head['sha'];
    final prBaseSha = base['sha'];
    final headRef = head['ref'], baseRef = base['ref'];
    if (pr['number'] != n ||
        object(base['repo'])['full_name'] is! String ||
        (object(base['repo'])['full_name'] as String).toLowerCase() !=
            config.repository.toLowerCase() ||
        !validSha(sha) ||
        !validSha(prBaseSha) ||
        headRef is! String ||
        baseRef is! String ||
        !validId(slug(headRef)) ||
        !validId(slug(baseRef))) {
      throw const ContextError(
        'PR not found or metadata does not match configured repository.',
      );
    }
    final c = PrContext(
      n,
      sha as String,
      baseRef,
      headRef,
      prBaseSha as String,
      pr,
      [],
    );
    // Fork previews are intentionally untrusted/unpublished by the current CI.
    final headRepo = object(head['repo'])['full_name'];
    final sameRepo =
        headRepo is String &&
        headRepo.toLowerCase() == config.repository.toLowerCase();
    final comments = await _optional(
      c,
      'PR comments',
      () => _pages('issues/$n/comments', '$fixture/comments.json'),
    );
    if ((comments?.length ?? 0) >= 300) {
      c.warnings.add('PR comment search limited to the first 300 comments.');
    }
    for (final comment in (comments ?? const <Json>[]).reversed) {
      if (object(comment['user'])['login'] != config.botLogin) continue;
      final body = string(comment['body']);
      if (body == null ||
          body.length > 65536 ||
          !body.contains('<!-- morphix-pr-compare -->')) {
        continue;
      }
      final marker = RegExp(r'<!-- morphix-state (.*?) -->').firstMatch(body);
      if (marker == null) continue;
      final state = _decodeState(marker.group(1)!);
      if (state == null || state['sha'] != c.headSha) continue;
      c.state = state;
      break;
    }
    if (c.state == null) {
      c.warnings.add('No current trusted Morphix comment found.');
    }
    final checks = await _optional(
      c,
      'Morphix check',
      () => source.api(
        'commits/${c.headSha}/check-runs',
        fixture: '$fixture/checks.json',
        page: 1,
      ),
    );
    for (final check in objects(object(checks)['check_runs'])) {
      final details = string(check['details_url']);
      final checkPr = details == null
          ? null
          : Uri.tryParse(details)?.queryParameters['pr'];
      if (check['name'] == 'Morphix Visual Review' &&
          check['head_sha'] == c.headSha &&
          object(check['app'])['slug'] == 'github-actions' &&
          (checkPr == null || checkPr == '$n')) {
        c.check = check;
        break;
      }
    }
    if (c.check == null) {
      c.warnings.add('No current trusted Morphix check found.');
    }
    if (needFiles) {
      final result = await _optional(
        c,
        'PR file diff',
        () => _pages('pulls/$n/files', '$fixture/files.json'),
      );
      c.files = result ?? [];
      c.filesComplete =
          result != null &&
          (pr['changed_files'] is int
              ? result.length == pr['changed_files']
              : result.length < 300);
      if (!c.filesComplete) c.warnings.add('PR file list incomplete.');
      // File pages are keyed by mutable PR number. Never mix snapshots if
      // a force push or base update happened while fetching them.
      final current = object(
        await source.api('pulls/$n', fixture: '$fixture/pr.json'),
      );
      if (object(current['head'])['sha'] != c.headSha ||
          object(current['base'])['sha'] != c.prBaseSha ||
          object(current['head'])['ref'] != c.headRef ||
          object(current['base'])['ref'] != c.baseRef) {
        throw const ContextError('PR revisions changed during read; retry.');
      }
    }
    if (!sameRepo) {
      c.warnings.add('Fork PR: no trusted visual comparison.');
      return c;
    }
    if (!config.previewEnabled && config.fixtureDir == null) {
      c.warnings.add(
        'Preview target is not the standard public GitHub Pages origin.',
      );
      return c;
    }
    // A current trusted comment can pin a published Base different from
    // the PR's current base SHA. Without one, only accept the PR's base.
    final studio = _studio(c);
    if (studio == null) {
      c.warnings.add('No validated published comparison for this PR.');
    }
    c.studio = studio;
    final raw = await _artifact(c, 'morphix-review.json', '$fixture/head');
    final review = object(raw);
    final baseSha = review['baseSha'];
    bool matchesBase(Object? candidate) =>
        validSha(candidate) &&
        (studio == null
            ? candidate == c.prBaseSha
            : shaMatches(studio.queryParameters['vbase'], candidate as String));
    if (review['schemaVersion'] == 1 &&
        review['sha'] == c.headSha &&
        (matchesBase(baseSha) ||
            (studio == null &&
                baseSha == '' &&
                object(object(review['axes'])['visual'])['changedComponents'] ==
                    null)) &&
        review['components'] is Map) {
      c.review = review;
      if (validSha(baseSha)) c.baseSha = baseSha as String;
    } else {
      c.warnings.add('Missing, invalid or stale morphix-review.json.');
    }
    final report = object(
      await _artifact(c, 'morphix-diff/report.json', '$fixture/head'),
    );
    final reportedBase = report['baseSha'];
    if (report['schemaVersion'] == 1 &&
        shaMatches(report['headSha'], c.headSha) &&
        reportedBase is String &&
        (c.baseSha != null
            ? shaMatches(reportedBase, c.baseSha!)
            : matchesBase(reportedBase)) &&
        report['headSlug'] == slug(c.headRef) &&
        report['baseSlug'] == slug(c.baseRef) &&
        report['components'] is Map) {
      c.report = report;
      c.baseSha ??= reportedBase;
    } else {
      c.warnings.add(
        'No verified visual comparison (report.json missing, invalid or stale).',
      );
    }
    if (needGraph) {
      c.graph = _graph(
        await _artifact(c, 'morphix-graph/graph.json', '$fixture/head'),
        c.headSha,
      );
      if (c.graph == null) c.warnings.add('Head graph unavailable or stale.');
      if ((c.graph?.errors ?? 0) > 0) {
        c.warnings.add(
          'Head graph has resolution errors; structural evidence is partial.',
        );
      }
      final revision = c.baseSha;
      if (revision != null) {
        c.baseGraph = _graph(
          await _optional<Object?>(
            c,
            'Base graph',
            () => source.artifact(
              c.baseRef,
              revision,
              'morphix-graph/graph.json',
              '$fixture/base',
            ),
          ),
          revision,
        );
      }
      if (c.baseGraph == null) {
        c.warnings.add(
          'Base graph unavailable or stale; structural comparison is partial.',
        );
      }
      if ((c.baseGraph?.errors ?? 0) > 0) {
        c.warnings.add(
          'Base graph has resolution errors; structural evidence is partial.',
        );
      }
    }
    if (needManifest) {
      final manifest = object(
        await _artifact(c, 'morphix_manifest.json', '$fixture/head'),
      );
      final build = object(manifest['build']);
      if (manifest['schemaVersion'] == 1 &&
          manifest['components'] is List &&
          (build.containsKey('sha')
              ? build['sha'] == c.headSha
              : shaMatches(build['shortSha'], c.headSha))) {
        c.manifest = manifest;
      } else {
        c.warnings.add('Head manifest unavailable or stale.');
      }
    }
    return c;
  }

  Future<({Graph? graph, String sha, List<String> warnings})>
  mainGraph() async {
    final revision = object(
      await source.api(
        'commits/${config.defaultBranch}',
        fixture: 'main/commit.json',
      ),
    );
    final sha = revision['sha'];
    if (!validSha(sha)) {
      throw const ContextError('Default branch revision unavailable.');
    }
    final warnings = <String>[];
    Graph? graph;
    try {
      graph = _graph(
        await source.artifact(
          config.defaultBranch,
          sha as String,
          'morphix-graph/graph.json',
          'main/head',
        ),
        sha,
      );
    } on Object {
      warnings.add('Default branch graph read failed.');
    }
    return (
      graph: graph,
      sha: sha as String,
      warnings: [
        ...warnings,
        if (graph == null) 'Default branch graph unavailable or stale.',
      ],
    );
  }

  Future<List<Json>> _pages(String endpoint, String fixture) async {
    if (config.fixtureDir != null) {
      final data = await source.api(endpoint, fixture: fixture);
      if (data is! List) throw const ContextError('Missing fixture list.');
      return objects(data);
    }
    final result = <Json>[];
    for (var page = 1; page <= 3; page++) {
      final value = await source.api(endpoint, page: page);
      if (value is! List) {
        throw const ContextError('Invalid or missing API page.');
      }
      result.addAll(objects(value));
      if (value.length < 100) break;
    }
    return result;
  }

  Future<T?> _optional<T extends Object?>(
    PrContext c,
    String label,
    Future<T> Function() read,
  ) async {
    try {
      return await read();
    } on ContextError {
      c.warnings.add('$label read failed.');
      return null;
    } on Object {
      c.warnings.add('$label read failed.');
      return null;
    }
  }

  Future<Object?> _artifact(PrContext c, String artifact, String fixture) =>
      _optional<Object?>(
        c,
        artifact,
        () => source.artifact(c.headRef, c.headSha, artifact, fixture),
      );

  Uri? _studio(PrContext c) {
    final raw = string(c.state?['studioUrl']);
    if (raw == null || raw.length > 4096) return null;
    final uri = Uri.tryParse(raw);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host != config.site.host ||
        uri.hasPort ||
        uri.userInfo.isNotEmpty ||
        uri.path != config.site.path ||
        uri.hasFragment) {
      return null;
    }
    final q = uri.queryParameters;
    if (q['compare'] != '1' ||
        q['repo']?.toLowerCase() != config.repository.toLowerCase() ||
        q['pr'] != '${c.number}' ||
        q['head'] != slug(c.headRef) ||
        q['base'] != slug(c.baseRef) ||
        !shaMatches(q['vhead'], c.headSha) ||
        q['vbase'] == null ||
        !RegExp(r'^[a-fA-F0-9]{12,40}$').hasMatch(q['vbase']!)) {
      return null;
    }
    // Construct a canonical link, not arbitrary user-provided query fields.
    return config.site.replace(
      queryParameters: {
        'compare': '1',
        'base': slug(c.baseRef),
        'head': slug(c.headRef),
        'vbase': q['vbase']!,
        'vhead': c.headSha.substring(0, 12),
        'pr': '${c.number}',
        'repo': config.repository,
        'mode': 'diff',
      },
    );
  }

  static Graph? _graph(Object? raw, String sha) {
    final data = object(raw);
    if (data['schemaVersion'] != 1 ||
        data['sha'] != sha ||
        data['nodes'] is! List ||
        data['edges'] is! List) {
      return null;
    }
    final rawNodes = data['nodes'] as List;
    final rawEdges = data['edges'] as List;
    if (rawNodes.length > 5000 ||
        rawEdges.length > 10000 ||
        rawNodes.any(
          (n) => n is! Json || n['id'] is! String || n['name'] is! String,
        ) ||
        rawEdges.any(
          (e) => e is! Json || e['from'] is! String || e['to'] is! String,
        )) {
      return null;
    }
    try {
      final graph = Graph.fromJson(data);
      final nodesById = graph.nodesById;
      if (nodesById.length != graph.nodes.length ||
          graph.errors < 0 ||
          graph.nodes.any(
            (n) =>
                n.id.isEmpty ||
                n.id.length > 1024 ||
                n.name.length > 256 ||
                !NodeKind.all.contains(n.kind) ||
                (n.component != null && !validId(n.component)) ||
                (n.file != null && !safeRelativePath(n.file!)),
          ) ||
          graph.edges.any(
            (e) =>
                !EdgeKind.all.contains(e.kind) ||
                !nodesById.containsKey(e.from) ||
                !nodesById.containsKey(e.to),
          )) {
        return null;
      }
      return graph;
    } on Object {
      return null;
    }
  }

  static Json? _decodeState(String raw) {
    try {
      return object(jsonDecode(raw));
    } on FormatException {
      return null;
    }
  }
}
