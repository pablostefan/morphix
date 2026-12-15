import 'dart:convert';

import 'package:http/http.dart' as http;

import 'project.dart';

/// A pull request as returned by `GET /repos/{o}/{r}/pulls/{n}`.
class PullRequest {
  const PullRequest({
    required this.number,
    required this.title,
    required this.body,
    required this.url,
    required this.state,
    required this.headRef,
    required this.headSha,
    required this.baseRef,
    this.baseSha = '',
    this.author = '',
    this.draft = false,
    this.isFork = false,
    this.changedFiles = 0,
  });

  factory PullRequest.fromJson(Map<String, Object?> json, String repo) {
    final head = _map(json['head']);
    final base = _map(json['base']);
    final headRepo = _map(head['repo']);
    return PullRequest(
      number: _int(json['number']),
      title: '${json['title'] ?? ''}',
      body: '${json['body'] ?? ''}',
      url: '${json['html_url'] ?? ''}',
      state: json['merged_at'] != null ? 'merged' : '${json['state'] ?? ''}',
      headRef: '${head['ref'] ?? ''}',
      headSha: '${head['sha'] ?? ''}',
      baseRef: '${base['ref'] ?? ''}',
      baseSha: '${base['sha'] ?? ''}',
      author: '${_map(json['user'])['login'] ?? ''}',
      draft: json['draft'] == true,
      // A deleted fork has `head.repo: null`: treat it as a fork too.
      isFork:
          headRepo.isEmpty ||
          '${headRepo['full_name']}'.toLowerCase() != repo.toLowerCase(),
      changedFiles: _int(json['changed_files']),
    );
  }

  final int number;

  /// Untrusted (written by the PR author).
  final String title;

  /// Untrusted (written by the PR author).
  final String body;
  final String url;
  final String state;
  final String headRef;
  final String headSha;
  final String baseRef;
  final String baseSha;
  final String author;
  final bool draft;
  final bool isFork;
  final int changedFiles;

  /// Same as `CiContext.shortSha`: the `?v=` of the published files.
  String get shortSha =>
      headSha.length > 12 ? headSha.substring(0, 12) : headSha;

  String get baseShortSha =>
      baseSha.length > 12 ? baseSha.substring(0, 12) : baseSha;
}

/// One entry of `GET /repos/{o}/{r}/pulls/{n}/files`.
class PullFile {
  const PullFile({
    required this.path,
    required this.status,
    this.additions = 0,
    this.deletions = 0,
    this.patch,
  });

  factory PullFile.fromJson(Map<String, Object?> json) => PullFile(
    path: '${json['filename'] ?? ''}',
    status: '${json['status'] ?? ''}',
    additions: _int(json['additions']),
    deletions: _int(json['deletions']),
    patch: switch (json['patch']) {
      final String p => p,
      _ => null,
    },
  );

  final String path;
  final String status;
  final int additions;
  final int deletions;

  /// Unified diff of the file; absent for binary or very large files.
  /// Untrusted.
  final String? patch;
}

/// Result of the `Morphix Visual Review` check run of the head commit.
class ReviewCheck {
  const ReviewCheck({required this.conclusion, required this.title});

  final String conclusion;
  final String title;
}

/// A worker-authored review request decoded from a PR review comment marker.
/// The values originate in a comment and must always be treated as untrusted.
class ReviewRequest {
  const ReviewRequest({
    required this.id,
    required this.text,
    required this.component,
    required this.story,
    required this.side,
    required this.headSha,
    required this.baseSha,
    required this.stale,
    this.theme,
    this.region,
    this.kind = 'request',
    this.target,
    this.role,
    this.by,
    this.name,
    this.topic,
    this.evidence,
    this.createdAt,
  });

  final int id;
  final String text;
  final String component;
  final String story;
  final String side;
  final String headSha;
  final String baseSha;
  final bool stale;
  final String? theme;
  final Map<String, double>? region;

  /// `request`, or a conversation event: `reply`, `fix`, `resolve`, `reopen`.
  final String kind;

  /// Comment id of the request a conversation event refers to.
  final String? target;

  /// `reviewer` or `developer`, from the invitation. Never verified identity.
  final String? role;

  /// Short hash of the invitation that authored the event. Untrusted.
  final String? by;

  /// Name typed by the person. Untrusted and unverified.
  final String? name;

  /// `a11y` for accessibility requests.
  final String? topic;

  /// SHA-256 and size of the original capture kept by the review service.
  final Map<String, Object?>? evidence;
  final String? createdAt;

  Map<String, Object?> toJson() => {
    'id': id,
    'text': text,
    'component': component,
    'story': story,
    'side': side,
    'headSha': headSha,
    'baseSha': baseSha,
    'stale': stale,
    if (theme != null) 'theme': theme,
    if (region != null) 'region': region,
    if (kind != 'request') 'kind': kind,
    if (target != null) 'target': target,
    if (role != null) 'role': role,
    if (by != null) 'by': by,
    if (name != null) 'name': name,
    if (topic != null) 'topic': topic,
    if (evidence != null) 'evidence': evidence,
    if (createdAt != null) 'createdAt': createdAt,
  };
}

final _a11yText = RegExp(r'^(Accessibility|Acessibilidade) · VoiceOver');

/// Lifecycle of a request: open -> awaiting (fix) -> resolved. Mirrors the
/// review worker. A new commit never changes it; invalid transitions are ignored.
class ReviewThread {
  ReviewThread(this.request) : updatedAt = request.createdAt;

  final ReviewRequest request;
  final List<ReviewRequest> messages = [];
  String status = 'open';
  String? updatedAt;

  bool get a11y => request.topic == 'a11y' || _a11yText.hasMatch(request.text);

  /// Open again after a reviewer reopened it.
  bool get reopened =>
      status == 'open' && messages.any((m) => m.kind == 'reopen');

  void apply(ReviewRequest event) {
    messages.add(event);
    updatedAt = event.createdAt ?? updatedAt;
    const transitions = {
      'fix': {'open': 'awaiting'},
      'resolve': {'open': 'resolved', 'awaiting': 'resolved'},
      'reopen': {'awaiting': 'open', 'resolved': 'open'},
    };
    final next = transitions[event.kind]?[status];
    if (next != null) status = next;
  }

  Map<String, Object?> toJson() => {
    'id': request.id,
    'status': status,
    'reopened': reopened,
    'a11y': a11y,
    'component': request.component,
    'story': request.story,
    'side': request.side,
    if (request.theme != null) 'theme': request.theme,
    if (request.region != null) 'region': request.region,
    if (request.topic != null) 'topic': request.topic,
    'text': request.text,
    'headSha': request.headSha,
    'baseSha': request.baseSha,
    'stale': request.stale,
    'author': {
      if (request.role != null) 'role': request.role,
      if (request.name != null) 'name': request.name,
      if (request.by != null) 'by': request.by,
    },
    if (request.evidence != null) 'evidence': request.evidence,
    if (request.createdAt != null) 'createdAt': request.createdAt,
    if (updatedAt != null) 'updatedAt': updatedAt,
    'messages': [
      for (final m in messages)
        {
          'id': m.id,
          'kind': m.kind,
          'text': m.text,
          'headSha': m.headSha,
          'baseSha': m.baseSha,
          'author': {
            if (m.role != null) 'role': m.role,
            if (m.name != null) 'name': m.name,
            if (m.by != null) 'by': m.by,
          },
          if (m.createdAt != null) 'createdAt': m.createdAt,
        },
    ],
  };
}

/// Groups requests and conversation events (in comment order) into threads.
/// Events whose target request is unknown are dropped.
List<ReviewThread> buildReviewThreads(List<ReviewRequest> events) {
  final threads = <String, ReviewThread>{};
  for (final event in events) {
    if (event.kind == 'request') {
      threads['${event.id}'] = ReviewThread(event);
    } else {
      threads[event.target]?.apply(event);
    }
  }
  return threads.values.toList();
}

/// Read-only GitHub REST client. The token is only sent in the
/// `Authorization` header and never appears in errors or logs.
class GitHubApi {
  GitHubApi(this._client, {required this.apiUrl, String? token})
    : _token = (token ?? '').trim();

  final http.Client _client;
  final String apiUrl;
  final String _token;

  /// Pages of `pulls/{n}/files` read at most (100 files each).
  static const maxFilePages = 3;

  Map<String, String> get _headers => {
    'Accept': 'application/vnd.github+json',
    'X-GitHub-Api-Version': '2022-11-28',
    'User-Agent': 'morphix-mcp',
    if (_token.isNotEmpty) 'Authorization': 'Bearer $_token',
  };

  Future<Object?> _get(String path) async {
    final http.Response r;
    try {
      r = await _client
          .get(Uri.parse('$apiUrl$path'), headers: _headers)
          .timeout(const Duration(seconds: 20));
    } on Object catch (e) {
      throw MorphixMcpException(
        'Falha ao acessar a API do GitHub (${e.runtimeType}).',
      );
    }
    if (r.statusCode == 404) return null;
    if (r.statusCode == 401 || r.statusCode == 403) {
      throw MorphixMcpException(
        'A API do GitHub recusou o acesso (${r.statusCode}). Confira o '
        'GITHUB_TOKEN (leitura de pull requests e checks) ou o limite de '
        'requisições sem token.',
      );
    }
    if (r.statusCode >= 400) {
      throw MorphixMcpException('A API do GitHub respondeu ${r.statusCode}.');
    }
    try {
      return jsonDecode(utf8.decode(r.bodyBytes));
    } on FormatException {
      throw MorphixMcpException('Resposta inválida da API do GitHub.');
    }
  }

  Future<PullRequest> pullRequest(String repo, int number) async {
    final json = await _get('/repos/$repo/pulls/$number');
    if (json is! Map<String, Object?>) {
      throw MorphixMcpException('PR #$number não encontrada em $repo.');
    }
    return PullRequest.fromJson(json, repo);
  }

  Future<List<PullFile>> pullFiles(String repo, int number) async {
    final out = <PullFile>[];
    for (var page = 1; page <= maxFilePages; page++) {
      final json = await _get(
        '/repos/$repo/pulls/$number/files?per_page=100&page=$page',
      );
      if (json is! List) break;
      for (final f in json) {
        if (f is Map<String, Object?>) out.add(PullFile.fromJson(f));
      }
      if (json.length < 100) break;
    }
    return out;
  }

  /// Worker review requests encoded at the end of issue-comment bodies.
  /// Only comments authored by [trustedLogin] and scoped to [repo]/[number]
  /// are considered. The REST API returns the current body for edited comments.
  Future<List<ReviewRequest>> reviewRequests(
    String repo,
    int number, {
    required String trustedLogin,
    required String headSha,
    required String baseSha,
  }) async => [
    for (final event in await reviewEvents(
      repo,
      number,
      trustedLogin: trustedLogin,
      headSha: headSha,
      baseSha: baseSha,
    ))
      if (event.kind == 'request') event,
  ];

  /// Requests and conversation events (reply, fix, resolve, reopen).
  Future<List<ReviewRequest>> reviewEvents(
    String repo,
    int number, {
    required String trustedLogin,
    required String headSha,
    required String baseSha,
  }) async {
    // Same rule as the review service: a reopening starts a new cycle and
    // earlier conversations never come back.
    final cycleStart = await _lastReopenedAt(repo, number);
    final out = <ReviewRequest>[];
    for (var page = 1; ; page++) {
      final json = await _get(
        '/repos/$repo/issues/$number/comments?per_page=100&page=$page',
      );
      if (json is! List) break;
      for (final value in json) {
        if (value is! Map<String, Object?> ||
            '${_map(value['user'])['login']}'.toLowerCase() !=
                trustedLogin.toLowerCase()) {
          continue;
        }
        if (cycleStart != null) {
          final createdAt = DateTime.tryParse('${value['created_at']}');
          if (createdAt == null || !createdAt.isAfter(cycleStart)) continue;
        }
        final request = _reviewRequest(
          value,
          repo: repo,
          number: number,
          headSha: headSha,
          baseSha: baseSha,
        );
        if (request != null) out.add(request);
      }
      if (json.length < 100) break;
    }
    return out;
  }

  static const maxEventPages = 30;

  /// Time of the latest reopening, or null if the PR was never reopened.
  /// Fails closed when the history is unavailable, invalid or incomplete.
  Future<DateTime?> _lastReopenedAt(String repo, int number) async {
    DateTime? latest;
    for (var page = 1; ; page++) {
      if (page > maxEventPages) {
        throw MorphixMcpException(
          'Histórico de eventos da PR longo demais para identificar a '
          'última reabertura.',
        );
      }
      final json = await _get(
        '/repos/$repo/issues/$number/events?per_page=100&page=$page',
      );
      if (json is! List) {
        throw MorphixMcpException(
          'Histórico de eventos da PR indisponível ou inválido.',
        );
      }
      for (final value in json) {
        if (value is! Map<String, Object?> ||
            value['event'] is! String ||
            (value['event'] as String).trim().isEmpty) {
          throw MorphixMcpException('Histórico de eventos da PR inválido.');
        }
        if (value['event'] != 'reopened') continue;
        final at = DateTime.tryParse('${value['created_at']}');
        if (at == null) {
          throw MorphixMcpException('Evento de reabertura sem data.');
        }
        if (latest == null || at.isAfter(latest)) latest = at;
      }
      if (json.length < 100) break;
    }
    return latest;
  }

  ReviewRequest? _reviewRequest(
    Map<String, Object?> comment, {
    required String repo,
    required int number,
    required String headSha,
    required String baseSha,
  }) {
    final body = comment['body'];
    final id = comment['id'];
    if (body is! String || id is! int) return null;
    final marker = RegExp(
      r'<!-- morphix-review-v1:([A-Za-z0-9+/]+={0,2}) -->$',
    ).firstMatch(body);
    if (marker == null) return null;
    try {
      final decoded = jsonDecode(
        utf8.decode(base64Decode(marker[1]!), allowMalformed: false),
      );
      if (decoded is! Map<String, Object?> ||
          decoded.keys.any(
            (key) => !const {
              'repo',
              'pr',
              'headSha',
              'baseSha',
              'kind',
              'text',
              'component',
              'story',
              'side',
              'theme',
              'region',
              'target',
              'role',
              'by',
              'name',
              'topic',
              'evidence',
            }.contains(key),
          ) ||
          decoded['repo'] is! String ||
          (decoded['repo'] as String).toLowerCase() != repo.toLowerCase() ||
          decoded['pr'] != number ||
          !const {
            'request',
            'reply',
            'fix',
            'resolve',
            'reopen',
          }.contains(decoded['kind']) ||
          decoded['text'] is! String ||
          ((decoded['text'] as String).trim().isEmpty &&
              const {'request', 'reply', 'reopen'}.contains(decoded['kind'])) ||
          (decoded['kind'] != 'request' &&
              (decoded['target'] is! String ||
                  !RegExp(
                    r'^\d{1,15}$',
                  ).hasMatch(decoded['target'] as String))) ||
          (decoded['kind'] == 'request' && decoded['target'] != null) ||
          (decoded['role'] != null &&
              !const {'reviewer', 'developer'}.contains(decoded['role'])) ||
          (decoded['by'] != null &&
              (decoded['by'] is! String ||
                  !RegExp(
                    r'^[a-fA-F0-9]{8}$',
                  ).hasMatch(decoded['by'] as String))) ||
          (decoded['name'] != null &&
              (decoded['name'] is! String ||
                  (decoded['name'] as String).trim().isEmpty ||
                  (decoded['name'] as String).length > 60)) ||
          (decoded['topic'] != null && decoded['topic'] != 'a11y') ||
          (decoded['text'] as String).length > 2000 ||
          decoded['component'] is! String ||
          (decoded['component'] as String).trim().isEmpty ||
          (decoded['component'] as String).length > 200 ||
          decoded['story'] is! String ||
          (decoded['story'] as String).trim().isEmpty ||
          (decoded['story'] as String).length > 200 ||
          !const {'head', 'base'}.contains(decoded['side']) ||
          (decoded['theme'] != null &&
              !const {'light', 'dark'}.contains(decoded['theme'])) ||
          decoded['headSha'] is! String ||
          decoded['baseSha'] is! String ||
          !RegExp(
            r'^(?:[A-Fa-f0-9]{40}|[A-Fa-f0-9]{64})$',
          ).hasMatch(decoded['headSha'] as String) ||
          !RegExp(
            r'^(?:[A-Fa-f0-9]{40}|[A-Fa-f0-9]{64})$',
          ).hasMatch(decoded['baseSha'] as String)) {
        return null;
      }
      final regionValue = decoded['region'];
      Map<String, double>? region;
      if (regionValue != null) {
        if (regionValue is! Map<String, Object?> ||
            regionValue.keys.toSet().difference(const {
              'x',
              'y',
              'width',
              'height',
            }).isNotEmpty ||
            !const {
              'x',
              'y',
              'width',
              'height',
            }.every(regionValue.containsKey)) {
          return null;
        }
        final coordinates = <String, double>{};
        for (final key in const ['x', 'y', 'width', 'height']) {
          final value = regionValue[key];
          if (value is! num || !value.toDouble().isFinite) return null;
          coordinates[key] = value.toDouble();
        }
        final x = coordinates['x']!;
        final y = coordinates['y']!;
        final width = coordinates['width']!;
        final height = coordinates['height']!;
        if (x < 0 ||
            x > 1 ||
            y < 0 ||
            y > 1 ||
            width < 0 ||
            height < 0 ||
            (width == 0) != (height == 0) ||
            x + width > 1 ||
            y + height > 1) {
          return null;
        }
        region = coordinates;
      }
      Map<String, Object?>? evidence;
      final evidenceValue = decoded['evidence'];
      if (evidenceValue != null) {
        if (evidenceValue is! Map<String, Object?> ||
            decoded['kind'] != 'request' ||
            evidenceValue['sha256'] is! String ||
            !RegExp(
              r'^[a-f0-9]{64}$',
            ).hasMatch(evidenceValue['sha256'] as String) ||
            evidenceValue['bytes'] is! int) {
          return null;
        }
        evidence = {
          'sha256': evidenceValue['sha256'],
          'bytes': evidenceValue['bytes'],
        };
      }
      final requestHeadSha = decoded['headSha'] as String;
      final requestBaseSha = decoded['baseSha'] as String;
      return ReviewRequest(
        id: id,
        text: decoded['text'] as String,
        component: decoded['component'] as String,
        story: decoded['story'] as String,
        side: decoded['side'] as String,
        headSha: requestHeadSha,
        baseSha: requestBaseSha,
        stale: requestHeadSha != headSha || requestBaseSha != baseSha,
        theme: decoded['theme'] as String?,
        region: region,
        kind: decoded['kind'] as String,
        target: decoded['target'] as String?,
        role: decoded['role'] as String?,
        by: decoded['by'] as String?,
        name: decoded['name'] as String?,
        topic: decoded['topic'] as String?,
        evidence: evidence,
        createdAt: comment['created_at'] is String
            ? comment['created_at'] as String
            : null,
      );
    } on Object {
      return null;
    }
  }

  /// The check run named [name] on [sha], or null (absent or no access).
  Future<ReviewCheck?> reviewCheck(String repo, String sha, String name) async {
    try {
      final json = await _get(
        '/repos/$repo/commits/$sha/check-runs'
        '?check_name=${Uri.encodeQueryComponent(name)}&per_page=1',
      );
      final runs = json is Map ? json['check_runs'] : null;
      if (runs is! List || runs.isEmpty) return null;
      final run = _map(runs.first);
      if (run.isEmpty) return null;
      return ReviewCheck(
        conclusion: '${run['conclusion'] ?? run['status'] ?? ''}',
        title: '${_map(run['output'])['title'] ?? ''}',
      );
    } on MorphixMcpException {
      return null;
    }
  }
}

/// Reads the files published with a branch preview:
/// `<previewsUrl>/<slug>/<path>?v=<shortSha>` (same layout and cache key as
/// `StudioLinks.asset` in `packages/morphix/lib/src/ci/ci_report.dart`).
class PreviewStore {
  PreviewStore(this._client, {required this.baseUrl});

  final http.Client _client;
  final String baseUrl;

  /// Images above this size are not returned inline.
  static const maxImageBytes = 2 * 1024 * 1024;

  bool get available => baseUrl.isNotEmpty;

  String url(String slug, String path, {String version = ''}) =>
      '$baseUrl/$slug/$path${version.isEmpty ? '' : '?v=$version'}';

  /// The decoded JSON object, or null when the file does not exist.
  Future<Map<String, Object?>?> json(
    String slug,
    String path, {
    String version = '',
    int? maxBytes,
  }) async {
    final bytes = await _bytes(
      url(slug, path, version: version),
      max: maxBytes,
    );
    if (bytes == null) return null;
    try {
      final v = jsonDecode(utf8.decode(bytes));
      return v is Map<String, Object?> ? v : null;
    } on FormatException {
      return null;
    }
  }

  /// A decoded JSON object published at the site root (outside branch slugs).
  Future<Map<String, Object?>?> rootJson(String path) async {
    final bytes = await _bytes('$baseUrl/$path');
    if (bytes == null) return null;
    try {
      final value = jsonDecode(utf8.decode(bytes));
      return value is Map<String, Object?> ? value : null;
    } on FormatException {
      return null;
    }
  }

  /// Raw bytes (for images), or null when missing or too large.
  Future<List<int>?> bytes(String slug, String path, {String version = ''}) =>
      _bytes(url(slug, path, version: version), max: maxImageBytes);

  Future<List<int>?> _bytes(String url, {int? max}) async {
    if (!available) return null;
    final http.Response r;
    try {
      r = await _client
          .get(Uri.parse(url), headers: {'User-Agent': 'morphix-mcp'})
          .timeout(const Duration(seconds: 20));
    } on Object catch (e) {
      throw MorphixMcpException(
        'Falha ao baixar arquivo do preview (${e.runtimeType}).',
      );
    }
    if (r.statusCode == 404 || r.statusCode == 403) return null;
    if (r.statusCode >= 400) {
      throw MorphixMcpException('O preview respondeu ${r.statusCode}.');
    }
    if (max != null && r.bodyBytes.length > max) return null;
    return r.bodyBytes;
  }
}

int _int(Object? v) => v is num ? v.toInt() : 0;

Map<String, Object?> _map(Object? v) =>
    v is Map<String, Object?> ? v : const <String, Object?>{};
