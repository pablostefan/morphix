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
  }) async {
    final bytes = await _bytes(url(slug, path, version: version));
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
