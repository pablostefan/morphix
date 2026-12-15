import 'dart:io';

import 'yaml_subset.dart';

/// Error shown to the user (tool result with `isError`, or CLI stderr).
/// Never carries a token or request headers.
class MorphixMcpException implements Exception {
  MorphixMcpException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Where the previews of the project are stored (`previews.target`).
enum PreviewKind { ghPages, bucket, artifact }

/// What the MCP needs from the open project: the GitHub repository and the
/// public base URL of the published previews (`<base>/<branch-slug>/...`).
class MorphixProject {
  const MorphixProject({
    required this.repo,
    required this.previewsUrl,
    this.target = PreviewKind.ghPages,
    this.defaultBranch = 'main',
    this.apiUrl = apiUrlDefault,
    this.teamScope,
    this.studioUrl,
  });

  /// `owner/name`.
  final String repo;

  /// Base URL of the previews, without trailing slash. Empty when the
  /// previews are not reachable over HTTPS (artifact or bucket without
  /// `previews.public_url`).
  final String previewsUrl;
  final PreviewKind target;
  final String defaultBranch;
  final String apiUrl;
  final String? teamScope;
  final String? studioUrl;

  static const apiUrlDefault = 'https://api.github.com';

  /// Reads `morphix.yaml` in [root] (optional) and resolves the repository.
  ///
  /// Precedence for the repository: [repoOverride], `MORPHIX_REPO`,
  /// `GITHUB_REPOSITORY`, then the `origin` remote ([gitRemote], read with
  /// `git remote get-url origin` when null). Precedence for the previews
  /// URL: [previewsUrlOverride], `MORPHIX_PREVIEWS_URL`, then the same rules
  /// as `morphix ci` (`ci_targets.dart`, `baseUrl`).
  static MorphixProject load({
    required String root,
    Map<String, String>? env,
    String? repoOverride,
    String? previewsUrlOverride,
    String? gitRemote,
    bool allowMissingRepo = false,
    String? teamScope,
    String? studioUrl,
  }) {
    final e = env ?? Platform.environment;
    final file = File('$root/morphix.yaml');
    final yaml = file.existsSync()
        ? parseYamlSubset(file.readAsStringSync())
        : const <String, Object?>{};
    final previews = _map(yaml['previews']);
    final bucket = _map(previews['bucket']);

    final repo = _firstNonEmpty([
      repoOverride,
      e['MORPHIX_REPO'],
      e['GITHUB_REPOSITORY'],
      repoFromRemote(gitRemote ?? _originRemote(root)),
    ]);
    if (repo.isEmpty && allowMissingRepo) {
      return MorphixProject(
        repo: '',
        teamScope: teamScope,
        studioUrl: studioUrl,
        previewsUrl: '',
        target: PreviewKind.artifact,
        defaultBranch: _str(yaml['default_branch'], 'main'),
        apiUrl: _trimSlash(
          _firstNonEmpty([e['GITHUB_API_URL'], apiUrlDefault]),
        ),
      );
    }
    if (!RegExp(r'^[\w.-]+/[\w.-]+$').hasMatch(repo)) {
      throw MorphixMcpException(
        'Repositório do GitHub não encontrado. Rode na pasta do projeto '
        '(com o remote origin no GitHub), configure MORPHIX_REPO=dono/nome ou passe --repo dono/nome.',
      );
    }

    final target = switch (_str(previews['target'], 'gh-pages')) {
      'bucket' => PreviewKind.bucket,
      'artifact' => PreviewKind.artifact,
      _ => PreviewKind.ghPages,
    };
    final publicUrl = _trimSlash(_str(previews['public_url']));
    final prefix = _str(bucket['prefix']).replaceAll(RegExp(r'^/+|/+$'), '');
    final configured = switch (target) {
      PreviewKind.ghPages =>
        publicUrl.isNotEmpty
            ? publicUrl
            : 'https://${repo.split('/').first.toLowerCase()}.github.io/'
                  '${repo.split('/').last}',
      PreviewKind.bucket =>
        publicUrl.isEmpty || prefix.isEmpty ? publicUrl : '$publicUrl/$prefix',
      PreviewKind.artifact => publicUrl,
    };
    final previewsUrl = _trimSlash(
      _firstNonEmpty([
        previewsUrlOverride,
        e['MORPHIX_PREVIEWS_URL'],
        configured,
      ]),
    );
    final parsed = Uri.tryParse(previewsUrl);
    if (previewsUrl.isNotEmpty &&
        (parsed == null || parsed.userInfo.isNotEmpty || parsed.hasQuery)) {
      // The URL is not echoed: it may carry a credential.
      throw MorphixMcpException(
        'A URL dos previews não pode ter usuário, senha nem query '
        '(`?...`): use só a URL pública base.',
      );
    }
    return MorphixProject(
      repo: repo,
      teamScope: teamScope,
      studioUrl: studioUrl,
      previewsUrl: previewsUrl,
      target: target,
      defaultBranch: _str(yaml['default_branch'], 'main'),
      apiUrl: _trimSlash(_firstNonEmpty([e['GITHUB_API_URL'], apiUrlDefault])),
    );
  }
}

/// `owner/name` from a GitHub remote URL (https or ssh), or empty.
String repoFromRemote(String? url) {
  if (url == null) return '';
  final m = RegExp(
    r'github\.com[:/]+([\w.-]+)/([\w.-]+?)(?:\.git)?/?$',
  ).firstMatch(url.trim());
  return m == null ? '' : '${m[1]}/${m[2]}';
}

/// Same rule as `slugify` in `packages/morphix/lib/src/ci/ci_context.dart`.
String slugify(String name) =>
    name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9._-]'), '-');

String? _originRemote(String root) {
  try {
    final r = Process.runSync('git', [
      'remote',
      'get-url',
      'origin',
    ], workingDirectory: root);
    return r.exitCode == 0 ? '${r.stdout}'.trim() : null;
  } on ProcessException {
    return null;
  }
}

String _firstNonEmpty(List<String?> values) => values
    .firstWhere((v) => v != null && v.trim().isNotEmpty, orElse: () => '')!
    .trim();

String _trimSlash(String v) => v.replaceAll(RegExp(r'/+$'), '');

Map<String, Object?> _map(Object? v) =>
    v is Map<String, Object?> ? v : const <String, Object?>{};

String _str(Object? v, [String fallback = '']) {
  final s = v == null ? '' : '$v'.trim();
  return s.isEmpty ? fallback : s;
}
