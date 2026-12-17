import 'dart:convert';
import 'dart:io';

/// Azure leaves unresolved pipeline variables as literal placeholders.
String resolvedSecret(String? raw) {
  final value = raw?.trim() ?? '';
  return value.startsWith(r'$(') && value.endsWith(')') ? '' : value;
}

/// The CI platform running `morphix ci`.
enum CiProvider { github, azure, gitlab, local }

/// What triggered the run.
enum CiEvent {
  /// A pull / merge request was opened or updated.
  pullRequest,

  /// A pull / merge request was closed or merged.
  pullRequestClosed,

  /// A push to a branch (usually the default branch).
  push,

  /// A comment on a pull request (GitHub `/morphix approve`).
  comment,

  /// A label was added to or removed from a pull request. Only the review
  /// status is re-evaluated; nothing is rebuilt.
  label,
}

/// Everything Morphix needs to know about the current run, read from the
/// environment variables each CI sets.
class CiContext {
  const CiContext({
    required this.provider,
    required this.event,
    required this.branch,
    required this.sha,
    this.baseBranch = '',
    this.baseSha = '',
    this.prNumber = '',
    this.prUrl = '',
    this.isFork = false,
    this.repoSlug = '',
    this.runUrl = '',
    this.token = '',
    this.apiUrl = '',
    this.projectId = '',
    this.prTitle = '',
    this.prAuthor = '',
    this.prMerged = false,
    this.refType = '',
  });

  final CiProvider provider;
  final CiEvent event;
  final String branch;
  final String sha;
  final String baseBranch;
  final String baseSha;

  /// PR number (GitHub), pull request id (Azure) or MR iid (GitLab).
  final String prNumber;
  final String prUrl;
  final bool isFork;

  /// `owner/repo` on GitHub, `path/to/project` on GitLab, repository name
  /// on Azure DevOps.
  final String repoSlug;
  final String runUrl;

  /// Token used for PR feedback. Never printed.
  final String token;

  /// REST base URL for the provider API.
  final String apiUrl;

  /// GitLab project id, Azure repository id.
  final String projectId;
  final String prTitle;
  final String prAuthor;
  final bool prMerged;

  /// `'branch'`, `'tag'`, or `''`.
  final String refType;

  bool get isPullRequest =>
      event == CiEvent.pullRequest ||
      event == CiEvent.pullRequestClosed ||
      event == CiEvent.label ||
      event == CiEvent.comment;

  String get branchSlug => slugify(branch);
  String get baseSlug => slugify(baseBranch);
  String get shortSha => sha.length > 12 ? sha.substring(0, 12) : sha;
  String get baseShortSha =>
      baseSha.length > 12 ? baseSha.substring(0, 12) : baseSha;

  /// Detects the provider from [env] (defaults to the process environment).
  static CiContext detect({
    Map<String, String>? env,
    String defaultBranch = 'main',
  }) {
    final e = env ?? Platform.environment;
    if (e['GITHUB_ACTIONS'] == 'true') return _github(e, defaultBranch);
    if (e['TF_BUILD'] == 'True' || e['TF_BUILD'] == 'true') {
      return _azure(e, defaultBranch);
    }
    if (e['GITLAB_CI'] == 'true') return _gitlab(e, defaultBranch);
    return _local(e, defaultBranch);
  }

  static CiContext _github(Map<String, String> e, String defaultBranch) {
    final eventName = e['GITHUB_EVENT_NAME'] ?? '';
    Map<String, Object?> payload = const {};
    final eventPath = e['GITHUB_EVENT_PATH'];
    if (eventPath != null && File(eventPath).existsSync()) {
      try {
        payload =
            jsonDecode(File(eventPath).readAsStringSync())
                as Map<String, Object?>;
      } on FormatException {
        payload = const {};
      }
    }
    final repo = e['GITHUB_REPOSITORY'] ?? '';
    final server = e['GITHUB_SERVER_URL'] ?? 'https://github.com';
    final runUrl = '$server/$repo/actions/runs/${e['GITHUB_RUN_ID'] ?? ''}';
    final token = _envToken(e, ['MORPHIX_TOKEN', 'GITHUB_TOKEN']);
    final api = e['GITHUB_API_URL'] ?? 'https://api.github.com';

    final pr = _obj(payload['pull_request']);
    if (eventName.startsWith('pull_request') && pr.isNotEmpty) {
      final head = _obj(pr['head']);
      final base = _obj(pr['base']);
      final headRepo = _obj(head['repo']);
      final action = payload['action'];
      final event = switch (action) {
        'closed' => CiEvent.pullRequestClosed,
        'labeled' || 'unlabeled' => CiEvent.label,
        _ => CiEvent.pullRequest,
      };
      return CiContext(
        provider: CiProvider.github,
        event: event,
        branch: '${head['ref'] ?? e['GITHUB_HEAD_REF'] ?? ''}',
        sha: '${head['sha'] ?? e['GITHUB_SHA'] ?? ''}',
        baseBranch: '${base['ref'] ?? e['GITHUB_BASE_REF'] ?? defaultBranch}',
        baseSha: '${base['sha'] ?? ''}',
        prNumber: '${pr['number'] ?? ''}',
        prUrl: '${pr['html_url'] ?? ''}',
        isFork: headRepo.isNotEmpty && headRepo['full_name'] != repo,
        repoSlug: repo,
        runUrl: runUrl,
        token: token,
        apiUrl: api,
        prTitle: '${pr['title'] ?? ''}',
        prAuthor: '${_obj(pr['user'])['login'] ?? ''}',
        prMerged: pr['merged'] == true,
        refType: 'branch',
      );
    }

    final issue = _obj(payload['issue']);
    if (eventName == 'issue_comment' && issue['pull_request'] != null) {
      return CiContext(
        provider: CiProvider.github,
        event: CiEvent.comment,
        branch: e['GITHUB_REF_NAME'] ?? defaultBranch,
        sha: e['GITHUB_SHA'] ?? '',
        prNumber: '${issue['number'] ?? ''}',
        prUrl: '${issue['html_url'] ?? ''}',
        repoSlug: repo,
        runUrl: runUrl,
        token: token,
        apiUrl: api,
        prTitle: '${issue['title'] ?? ''}',
        prAuthor: '${_obj(issue['user'])['login'] ?? ''}',
        refType: 'branch',
      );
    }

    final ref = e['GITHUB_REF'] ?? '';
    return CiContext(
      provider: CiProvider.github,
      event: CiEvent.push,
      branch:
          e['GITHUB_REF_NAME'] ??
          (ref.startsWith('refs/tags/')
              ? ref.substring('refs/tags/'.length)
              : defaultBranch),
      sha: e['GITHUB_SHA'] ?? '',
      repoSlug: repo,
      runUrl: runUrl,
      token: token,
      apiUrl: api,
      refType: (e['GITHUB_REF_TYPE'] ?? '').isNotEmpty
          ? e['GITHUB_REF_TYPE']!
          : (ref.startsWith('refs/tags/') ? 'tag' : 'branch'),
    );
  }

  static String _envToken(Map<String, String> e, List<String> keys) {
    for (final k in keys) {
      final v = resolvedSecret(e[k]);
      if (v.isNotEmpty) return v;
    }
    return '';
  }

  static CiContext _azure(Map<String, String> e, String defaultBranch) {
    final collection = (e['SYSTEM_COLLECTIONURI'] ?? '').replaceAll(
      RegExp(r'/+$'),
      '',
    );
    final project = e['SYSTEM_TEAMPROJECT'] ?? '';
    final repoId = e['BUILD_REPOSITORY_ID'] ?? '';
    final repoName = e['BUILD_REPOSITORY_NAME'] ?? '';
    final buildId = e['BUILD_BUILDID'] ?? '';
    final runUrl =
        '$collection/${Uri.encodeComponent(project)}'
        '/_build/results?buildId=$buildId';

    final repoProvider = (e['BUILD_REPOSITORY_PROVIDER'] ?? '').toLowerCase();
    final isGitHubRepo =
        repoProvider == 'github' || repoProvider == 'githubenterprise';
    if (isGitHubRepo) {
      final repoUri = Uri.tryParse(e['BUILD_REPOSITORY_URI'] ?? '');
      final server =
          repoUri != null &&
              (repoUri.scheme == 'http' || repoUri.scheme == 'https') &&
              repoUri.host.isNotEmpty
          ? repoUri.origin
          : 'https://github.com';
      final customApi = (e['GITHUB_API_URL'] ?? '').trim();
      final ghApi = customApi.isNotEmpty
          ? customApi
          : (server == 'https://github.com'
                ? 'https://api.github.com'
                : '$server/api/v3');
      final ghToken = _envToken(e, ['MORPHIX_TOKEN', 'GITHUB_TOKEN']);

      final prNum = _envToken(e, [
        'SYSTEM_PULLREQUEST_PULLREQUESTNUMBER',
        'SYSTEM_PULLREQUEST_PULLREQUESTID',
      ]);
      if ((e['BUILD_REASON'] ?? '') == 'PullRequest' && prNum.isNotEmpty) {
        final source = _stripRefs(e['SYSTEM_PULLREQUEST_SOURCEBRANCH'] ?? '');
        final target = _stripRefs(e['SYSTEM_PULLREQUEST_TARGETBRANCH'] ?? '');
        return CiContext(
          provider: CiProvider.github,
          event: CiEvent.pullRequest,
          branch: source,
          // Azure builds a merge commit; the PR head is the source commit.
          sha:
              e['SYSTEM_PULLREQUEST_SOURCECOMMITID'] ??
              e['BUILD_SOURCEVERSION'] ??
              '',
          baseBranch: target.isEmpty ? defaultBranch : target,
          prNumber: prNum,
          prUrl: '$server/$repoName/pull/$prNum',
          isFork:
              (e['SYSTEM_PULLREQUEST_ISFORK'] ?? '').toLowerCase() == 'true',
          repoSlug: repoName,
          runUrl: runUrl,
          token: ghToken,
          apiUrl: ghApi,
          prTitle: e['BUILD_SOURCEVERSIONMESSAGE'] ?? '',
          prAuthor: e['BUILD_REQUESTEDFOR'] ?? '',
          refType: 'branch',
        );
      }

      return CiContext(
        provider: CiProvider.github,
        event: CiEvent.push,
        branch: _stripRefs(e['BUILD_SOURCEBRANCH'] ?? defaultBranch),
        sha: e['BUILD_SOURCEVERSION'] ?? '',
        repoSlug: repoName,
        runUrl: runUrl,
        token: ghToken,
        apiUrl: ghApi,
        prAuthor: e['BUILD_REQUESTEDFOR'] ?? '',
        refType: (e['BUILD_SOURCEBRANCH'] ?? '').startsWith('refs/tags/')
            ? 'tag'
            : 'branch',
      );
    }

    final token = _envToken(e, ['MORPHIX_TOKEN', 'SYSTEM_ACCESSTOKEN']);
    final api = '$collection/${Uri.encodeComponent(project)}/_apis';

    final prId = e['SYSTEM_PULLREQUEST_PULLREQUESTID'] ?? '';
    if ((e['BUILD_REASON'] ?? '') == 'PullRequest' && prId.isNotEmpty) {
      final source = _stripRefs(e['SYSTEM_PULLREQUEST_SOURCEBRANCH'] ?? '');
      final target = _stripRefs(e['SYSTEM_PULLREQUEST_TARGETBRANCH'] ?? '');
      return CiContext(
        provider: CiProvider.azure,
        event: CiEvent.pullRequest,
        branch: source,
        // Azure builds a merge commit; the PR head is the source commit.
        sha:
            e['SYSTEM_PULLREQUEST_SOURCECOMMITID'] ??
            e['BUILD_SOURCEVERSION'] ??
            '',
        baseBranch: target.isEmpty ? defaultBranch : target,
        prNumber: prId,
        prUrl:
            '$collection/${Uri.encodeComponent(project)}/_git/'
            '${Uri.encodeComponent(repoName)}/pullrequest/$prId',
        isFork: (e['SYSTEM_PULLREQUEST_ISFORK'] ?? '').toLowerCase() == 'true',
        repoSlug: repoName,
        runUrl: runUrl,
        token: token,
        apiUrl: api,
        projectId: repoId,
        prTitle: e['BUILD_SOURCEVERSIONMESSAGE'] ?? '',
        prAuthor: e['BUILD_REQUESTEDFOR'] ?? '',
        refType: 'branch',
      );
    }

    return CiContext(
      provider: CiProvider.azure,
      event: CiEvent.push,
      branch: _stripRefs(e['BUILD_SOURCEBRANCH'] ?? defaultBranch),
      sha: e['BUILD_SOURCEVERSION'] ?? '',
      repoSlug: repoName,
      runUrl: runUrl,
      token: token,
      apiUrl: api,
      projectId: repoId,
      prAuthor: e['BUILD_REQUESTEDFOR'] ?? '',
      refType: (e['BUILD_SOURCEBRANCH'] ?? '').startsWith('refs/tags/')
          ? 'tag'
          : 'branch',
    );
  }

  static CiContext _gitlab(Map<String, String> e, String defaultBranch) {
    final token = _envToken(e, ['MORPHIX_GITLAB_TOKEN', 'MORPHIX_TOKEN']);
    final common = (
      repoSlug: e['CI_PROJECT_PATH'] ?? '',
      runUrl: e['CI_PIPELINE_URL'] ?? '',
      api: e['CI_API_V4_URL'] ?? 'https://gitlab.com/api/v4',
      projectId: e['CI_PROJECT_ID'] ?? '',
    );
    final iid = e['CI_MERGE_REQUEST_IID'] ?? '';
    if (iid.isNotEmpty) {
      final projectUrl = e['CI_PROJECT_URL'] ?? '';
      return CiContext(
        provider: CiProvider.gitlab,
        event: CiEvent.pullRequest,
        branch: e['CI_MERGE_REQUEST_SOURCE_BRANCH_NAME'] ?? '',
        sha: e['CI_COMMIT_SHA'] ?? '',
        baseBranch: e['CI_MERGE_REQUEST_TARGET_BRANCH_NAME'] ?? defaultBranch,
        baseSha: e['CI_MERGE_REQUEST_DIFF_BASE_SHA'] ?? '',
        prNumber: iid,
        prUrl: '$projectUrl/-/merge_requests/$iid',
        isFork:
            (e['CI_MERGE_REQUEST_SOURCE_PROJECT_ID'] ?? '').isNotEmpty &&
            e['CI_MERGE_REQUEST_SOURCE_PROJECT_ID'] != e['CI_PROJECT_ID'],
        repoSlug: common.repoSlug,
        runUrl: common.runUrl,
        token: token,
        apiUrl: common.api,
        projectId: common.projectId,
        prTitle: e['CI_MERGE_REQUEST_TITLE'] ?? '',
        prAuthor: e['GITLAB_USER_LOGIN'] ?? '',
        refType: 'branch',
      );
    }
    return CiContext(
      provider: CiProvider.gitlab,
      event: CiEvent.push,
      branch: e['CI_COMMIT_BRANCH'] ?? e['CI_COMMIT_REF_NAME'] ?? defaultBranch,
      sha: e['CI_COMMIT_SHA'] ?? '',
      repoSlug: common.repoSlug,
      runUrl: common.runUrl,
      token: token,
      apiUrl: common.api,
      projectId: common.projectId,
      prAuthor: e['GITLAB_USER_LOGIN'] ?? '',
      refType: (e['CI_COMMIT_TAG'] ?? '').isNotEmpty ? 'tag' : 'branch',
    );
  }

  static CiContext _local(Map<String, String> e, String defaultBranch) {
    String git(List<String> args) {
      try {
        final r = Process.runSync('git', args);
        return r.exitCode == 0 ? (r.stdout as String).trim() : '';
      } on ProcessException {
        return '';
      }
    }

    final branch =
        e['MORPHIX_BRANCH'] ?? git(['rev-parse', '--abbrev-ref', 'HEAD']);
    final base = e['MORPHIX_BASE_BRANCH'] ?? '';
    return CiContext(
      provider: CiProvider.local,
      event: base.isNotEmpty ? CiEvent.pullRequest : CiEvent.push,
      branch: branch.isEmpty ? defaultBranch : branch,
      sha: e['MORPHIX_SHA'] ?? git(['rev-parse', 'HEAD']),
      baseBranch: base,
      baseSha: e['MORPHIX_BASE_SHA'] ?? '',
      prNumber: e['MORPHIX_PR_NUMBER'] ?? '',
      prUrl: e['MORPHIX_PR_URL'] ?? '',
      token: _envToken(e, ['MORPHIX_TOKEN']),
      prTitle: e['MORPHIX_PR_TITLE'] ?? '',
      prAuthor: e['MORPHIX_PR_AUTHOR'] ?? '',
      prMerged: e['MORPHIX_PR_MERGED'] == 'true' || e['MORPHIX_PR_MERGED'] == '1',
      refType: e['MORPHIX_REF_TYPE'] ?? '',
    );
  }

  /// Returns a copy with fields replaced (used by tests and CLI flags).
  CiContext copyWith({
    String? sha,
    String? baseSha,
    CiEvent? event,
    String? prTitle,
    String? prAuthor,
    bool? prMerged,
    String? refType,
  }) => CiContext(
    provider: provider,
    event: event ?? this.event,
    branch: branch,
    sha: sha ?? this.sha,
    baseBranch: baseBranch,
    baseSha: baseSha ?? this.baseSha,
    prNumber: prNumber,
    prUrl: prUrl,
    isFork: isFork,
    repoSlug: repoSlug,
    runUrl: runUrl,
    token: token,
    apiUrl: apiUrl,
    projectId: projectId,
    prTitle: prTitle ?? this.prTitle,
    prAuthor: prAuthor ?? this.prAuthor,
    prMerged: prMerged ?? this.prMerged,
    refType: refType ?? this.refType,
  );
}

/// Folder-safe branch name, shared by every destination and the Studio.
/// A name that would collide with the site's own folders (starting with `_`
/// or `.`, or `assets`) gets the `b-` prefix.
String slugify(String name) {
  final slug = name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9._-]'), '-');
  if (slug.startsWith('_') || slug.startsWith('.') || slug == 'assets') {
    return 'b-$slug';
  }
  return slug;
}

String _stripRefs(String ref) => ref.replaceFirst(RegExp(r'^refs/heads/'), '');

Map<String, Object?> _obj(Object? value) =>
    value is Map<String, Object?> ? value : const <String, Object?>{};
