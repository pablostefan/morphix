import 'dart:convert';
import 'dart:io';

import 'ci_config.dart';
import 'ci_context.dart';
import 'ci_scopes.dart';
import 'ci_errors.dart';
import 'ci_process.dart';
import 'ci_report.dart';

/// Writes the Morphix comment, the review status and reads labels on the
/// pull request of each CI.
abstract class PrFeedback {
  /// Body of the current Morphix comment, or null.
  Future<String?> existingComment();

  /// Creates or updates the Morphix comment.
  Future<void> upsertComment(String markdown, {required bool resolved});

  /// Sets the "Morphix Visual Review" status on the head commit.
  Future<void> setStatus(GateVerdict verdict, {String targetUrl = ''});

  /// Labels (GitHub, GitLab) or tags (Azure DevOps) on the PR.
  Future<Set<String>> labels();

  /// Null when [ctx] runs on a CI without PR integration (MX-402).
  static PrFeedback? create(CiContext ctx) {
    if (!ctx.isPullRequest || ctx.prNumber.isEmpty) return null;
    return switch (ctx.provider) {
      CiProvider.github => GitHubFeedback(ctx),
      CiProvider.azure => AzureFeedback(ctx),
      CiProvider.gitlab => GitLabFeedback(ctx),
      CiProvider.local => null,
    };
  }
}

class _Response {
  _Response(this.status, this.json);

  final int status;
  final Object? json;

  bool get ok => status >= 200 && status < 300;
}

Future<_Response> _send(
  String method,
  String url, {
  required Map<String, String> headers,
  Object? body,
  bool allowForbidden = false,
}) async {
  final client = HttpClient();
  try {
    final req = await client.openUrl(method, Uri.parse(url));
    headers.forEach(req.headers.set);
    req.headers.set('User-Agent', 'morphix-ci');
    if (body != null) {
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(body));
    }
    final res = await req.close();
    final text = await res.transform(utf8.decoder).join();
    Object? json;
    if (text.isNotEmpty) {
      try {
        json = jsonDecode(text);
      } on FormatException {
        json = text;
      }
    }
    if (res.statusCode == 401 || (res.statusCode == 403 && !allowForbidden)) {
      throw MorphixCiError.of(
        MorphixCiCode.feedbackPermission,
        detail: '$method ${Uri.parse(url).path} returned ${res.statusCode}.',
      );
    }
    return _Response(res.statusCode, json);
  } on SocketException catch (e) {
    throw MorphixCiError.of(
      MorphixCiCode.feedbackPermission,
      detail: 'Could not reach ${Uri.parse(url).host}: ${e.message}',
    );
  } finally {
    client.close();
  }
}

List<Object?> _list(Object? json, [String key = 'value']) {
  if (json is List) return json;
  if (json is Map && json[key] is List) return json[key] as List;
  return const [];
}

String _clip(String s, int max) =>
    s.length <= max ? s : '${s.substring(0, max - 1)}…';

// ---------------------------------------------------------------------------

class GitHubFeedback implements PrFeedback {
  GitHubFeedback(this.ctx);

  final CiContext ctx;

  Map<String, String> get _h => {
        'Authorization': 'Bearer ${ctx.token}',
        'Accept': 'application/vnd.github+json',
        'X-GitHub-Api-Version': '2022-11-28',
      };

  String get _repo => '${ctx.apiUrl}/repos/${ctx.repoSlug}';

  /// A successful branch push does not imply that Pages is enabled.
  Future<String> previewUrl(PreviewsConfig previews, String baseUrl) async {
    if (previews.target != PreviewTargetKind.ghPages ||
        previews.publicUrl.isNotEmpty ||
        baseUrl.isEmpty) {
      return baseUrl;
    }
    // Repository metadata is readable without an extra Pages permission.
    try {
      final response = await _send('GET', _repo, headers: _h)
          .timeout(const Duration(seconds: 5));
      final data = response.json;
      if (response.ok && data is Map && data['has_pages'] is bool) {
        return data['has_pages'] == true ? baseUrl : '';
      }
    } on Exception {
      // An unavailable metadata endpoint must not change the visual verdict.
    }
    logWarn('Could not verify GitHub Pages. Omitting inferred preview links.');
    return '';
  }

  Future<Map<String, Object?>?> _findComment() async {
    for (var page = 1; page <= 10; page++) {
      final r = await _send(
        'GET',
        '$_repo/issues/${ctx.prNumber}/comments?per_page=100&page=$page',
        headers: _h,
      );
      final items = _list(r.json);
      for (final c in items) {
        if (c is Map<String, Object?> &&
            '${c['body']}'.contains(prCommentMarker)) {
          return c;
        }
      }
      if (items.length < 100) break;
    }
    return null;
  }

  @override
  Future<String?> existingComment() async =>
      (await _findComment())?['body'] as String?;

  @override
  Future<void> upsertComment(String markdown, {required bool resolved}) async {
    final existing = await _findComment();
    final r = existing == null
        ? await _send(
            'POST',
            '$_repo/issues/${ctx.prNumber}/comments',
            headers: _h,
            body: {'body': markdown},
          )
        : await _send(
            'PATCH',
            '$_repo/issues/comments/${existing['id']}',
            headers: _h,
            body: {'body': markdown},
          );
    if (!r.ok) _fail('comment', r.status);
  }

  @override
  Future<void> setStatus(GateVerdict verdict, {String targetUrl = ''}) async {
    final conclusion = switch (verdict.state) {
      GateState.passed || GateState.approved => 'success',
      GateState.blocked || GateState.failed => 'failure',
      GateState.pending || GateState.skipped => 'neutral',
    };
    final r = await _send(
      'POST',
      '$_repo/check-runs',
      headers: _h,
      allowForbidden: true,
      body: {
        'name': reviewStatusName,
        'head_sha': ctx.sha,
        'status': 'completed',
        'conclusion': conclusion,
        if (targetUrl.isNotEmpty) 'details_url': targetUrl,
        'output': {
          'title': _clip(verdict.title, 250),
          'summary': verdict.summary,
        },
      },
    );
    if (r.status == 403) {
      // PATs cannot create GitHub Check Runs (403); fall back to Commit Status.
      // Commit Status has no `neutral`: an informational verdict maps to
      // `success` (the check run uses `neutral`, which GitHub also treats as
      // passing). `pending` would never be resolved by a later run and stays
      // as "waiting" on the PR.
      final state = switch (verdict.state) {
        GateState.passed ||
        GateState.approved ||
        GateState.skipped ||
        GateState.pending =>
          'success',
        GateState.blocked || GateState.failed => 'failure',
      };
      final fallback = await _send(
        'POST',
        '$_repo/statuses/${ctx.sha}',
        headers: _h,
        body: {
          'state': state,
          'context': reviewStatusName,
          'description': _clip(verdict.title, 140),
          if (targetUrl.isNotEmpty) 'target_url': targetUrl,
        },
      );
      if (!fallback.ok) _fail('status', fallback.status);
      return;
    }
    if (!r.ok) _fail('check run', r.status);
  }

  @override
  Future<Set<String>> labels() async {
    final r = await _send(
      'GET',
      '$_repo/issues/${ctx.prNumber}/labels?per_page=100',
      headers: _h,
    );
    return {
      for (final l in _list(r.json))
        if (l is Map) '${l['name']}',
    };
  }

  Future<void> addLabel(String name) async {
    final exists = await _send(
      'GET',
      '$_repo/labels/${Uri.encodeComponent(name)}',
      headers: _h,
    );
    if (exists.status == 404) {
      await _send(
        'POST',
        '$_repo/labels',
        headers: _h,
        body: {
          'name': name,
          'color': '10b981',
          'description': 'Visual changes approved in Morphix',
        },
      );
    }
    final r = await _send(
      'POST',
      '$_repo/issues/${ctx.prNumber}/labels',
      headers: _h,
      body: {
        'labels': [name],
      },
    );
    if (!r.ok) _fail('label', r.status);
  }

  Future<void> removeLabel(String name) async {
    await _send(
      'DELETE',
      '$_repo/issues/${ctx.prNumber}/labels/${Uri.encodeComponent(name)}',
      headers: _h,
    );
  }

  /// `admin`, `maintain`, `write`, `triage`, `read` or `none`.
  Future<String> permissionOf(String user) async {
    final r = await _send(
      'GET',
      '$_repo/collaborators/${Uri.encodeComponent(user)}/permission',
      headers: _h,
    );
    final json = r.json;
    if (json is Map && json['role_name'] is String) {
      return json['role_name'] as String;
    }
    return json is Map ? '${json['permission'] ?? 'none'}' : 'none';
  }

  Future<void> react(String commentId, String content) async {
    await _send(
      'POST',
      '$_repo/issues/comments/$commentId/reactions',
      headers: _h,
      body: {'content': content},
    );
  }

  Future<void> reply(String markdown) async {
    await _send(
      'POST',
      '$_repo/issues/${ctx.prNumber}/comments',
      headers: _h,
      body: {'body': markdown},
    );
  }

  /// The pull request object of the REST API (`title`, `body`, `head`), or
  /// an empty map.
  Future<Map<String, Object?>> pullRequest() async {
    final r = await _send('GET', '$_repo/pulls/${ctx.prNumber}', headers: _h);
    final json = r.json;
    return r.ok && json is Map<String, Object?> ? json : const {};
  }

  /// Changed files of the PR with their `patch` (unified diff hunks, no
  /// header), as `GET pulls/{n}/files` returns them (at most 3000 files;
  /// GitHub omits the patch of large files). Nothing is checked out.
  Future<List<Map<String, Object?>>> pullFiles() async {
    final out = <Map<String, Object?>>[];
    for (var page = 1; page <= 30; page++) {
      final r = await _send(
        'GET',
        '$_repo/pulls/${ctx.prNumber}/files?per_page=100&page=$page',
        headers: _h,
      );
      final items = _list(r.json);
      for (final f in items) {
        if (f is Map<String, Object?>) out.add(f);
      }
      if (items.length < 100) break;
    }
    return out;
  }

  /// Creates or updates the comment that holds [marker] (a separate comment
  /// from the Morphix review comment).
  Future<void> upsertMarkedComment(String marker, String markdown) async {
    Map<String, Object?>? found;
    for (var page = 1; page <= 10 && found == null; page++) {
      final r = await _send(
        'GET',
        '$_repo/issues/${ctx.prNumber}/comments?per_page=100&page=$page',
        headers: _h,
      );
      final items = _list(r.json);
      for (final c in items) {
        if (c is Map<String, Object?> && '${c['body']}'.contains(marker)) {
          found = c;
          break;
        }
      }
      if (items.length < 100) break;
    }
    if (found == null) {
      await reply(markdown);
    } else {
      await _send(
        'PATCH',
        '$_repo/issues/comments/${found['id']}',
        headers: _h,
        body: {'body': markdown},
      );
    }
  }

  /// Head sha of the PR (comment events do not carry it).
  Future<String> headSha() async {
    final r = await _send('GET', '$_repo/pulls/${ctx.prNumber}', headers: _h);
    final json = r.json;
    if (json is Map && json['head'] is Map) {
      return '${(json['head'] as Map)['sha'] ?? ''}';
    }
    return '';
  }
}

// ---------------------------------------------------------------------------

/// Azure DevOps Repos: PR threads, PR statuses and PR labels (tags).
/// The build service needs "Contribute to pull requests".
class AzureFeedback implements PrFeedback {
  AzureFeedback(this.ctx);

  final CiContext ctx;
  static const _v = 'api-version=7.1';

  Map<String, String> get _h => {'Authorization': 'Bearer ${ctx.token}'};

  String get _pr =>
      '${ctx.apiUrl}/git/repositories/${ctx.projectId}/pullRequests/${ctx.prNumber}';

  Future<Map<String, Object?>?> _findThread() async {
    final r = await _send('GET', '$_pr/threads?$_v', headers: _h);
    for (final t in _list(r.json)) {
      if (t is! Map<String, Object?>) continue;
      final comments = _list(t['comments'], 'comments');
      if (comments.isEmpty) continue;
      final first = comments.first;
      if (first is Map && '${first['content']}'.contains(prCommentMarker)) {
        return t;
      }
    }
    return null;
  }

  @override
  Future<String?> existingComment() async {
    final t = await _findThread();
    if (t == null) return null;
    final first = _list(t['comments'], 'comments').first as Map;
    return '${first['content']}';
  }

  @override
  Future<void> upsertComment(String markdown, {required bool resolved}) async {
    final status = resolved ? 'closed' : 'active';
    final t = await _findThread();
    if (t == null) {
      final r = await _send(
        'POST',
        '$_pr/threads?$_v',
        headers: _h,
        body: {
          'comments': [
            {'parentCommentId': 0, 'content': markdown, 'commentType': 1},
          ],
          'status': status,
        },
      );
      if (!r.ok) _fail('thread', r.status);
      return;
    }
    final first = _list(t['comments'], 'comments').first as Map;
    final r = await _send(
      'PATCH',
      '$_pr/threads/${t['id']}/comments/${first['id']}?$_v',
      headers: _h,
      body: {'content': markdown},
    );
    if (!r.ok) _fail('thread comment', r.status);
    await _send(
      'PATCH',
      '$_pr/threads/${t['id']}?$_v',
      headers: _h,
      body: {'status': status},
    );
  }

  @override
  Future<void> setStatus(GateVerdict verdict, {String targetUrl = ''}) async {
    final state = switch (verdict.state) {
      GateState.passed || GateState.approved => 'succeeded',
      GateState.blocked => 'failed',
      GateState.failed => 'error',
      GateState.pending => 'pending',
      GateState.skipped => 'notApplicable',
    };
    final r = await _send(
      'POST',
      '$_pr/statuses?$_v',
      headers: _h,
      body: {
        'state': state,
        'description': _clip(verdict.title, 250),
        'context': {'name': 'visual-review$scopeSuffix', 'genre': 'morphix'},
        if (targetUrl.isNotEmpty) 'targetUrl': targetUrl,
      },
    );
    if (!r.ok) _fail('status', r.status);
  }

  @override
  Future<Set<String>> labels() async {
    final r = await _send('GET', '$_pr/labels?$_v', headers: _h);
    return {
      for (final l in _list(r.json))
        if (l is Map && l['active'] != false) '${l['name']}',
    };
  }
}

// ---------------------------------------------------------------------------

/// GitLab: MR notes, commit statuses and MR labels. Needs a token with the
/// `api` scope in MORPHIX_GITLAB_TOKEN (CI_JOB_TOKEN cannot write notes).
class GitLabFeedback implements PrFeedback {
  GitLabFeedback(this.ctx);

  final CiContext ctx;

  Map<String, String> get _h => {'PRIVATE-TOKEN': ctx.token};

  String get _project =>
      '${ctx.apiUrl}/projects/${Uri.encodeComponent(ctx.projectId)}';
  String get _mr => '$_project/merge_requests/${ctx.prNumber}';

  Future<Map<String, Object?>?> _findNote() async {
    for (var page = 1; page <= 10; page++) {
      final r = await _send(
        'GET',
        '$_mr/notes?per_page=100&page=$page&sort=asc',
        headers: _h,
      );
      final items = _list(r.json);
      for (final n in items) {
        if (n is Map<String, Object?> &&
            '${n['body']}'.contains(prCommentMarker)) {
          return n;
        }
      }
      if (items.length < 100) break;
    }
    return null;
  }

  @override
  Future<String?> existingComment() async =>
      (await _findNote())?['body'] as String?;

  @override
  Future<void> upsertComment(String markdown, {required bool resolved}) async {
    if (ctx.token.isEmpty) {
      throw MorphixCiError.of(
        MorphixCiCode.feedbackPermission,
        detail: 'MORPHIX_GITLAB_TOKEN is not set.',
      );
    }
    final note = await _findNote();
    final r = note == null
        ? await _send(
            'POST',
            '$_mr/notes',
            headers: _h,
            body: {'body': markdown},
          )
        : await _send(
            'PUT',
            '$_mr/notes/${note['id']}',
            headers: _h,
            body: {'body': markdown},
          );
    if (!r.ok) _fail('note', r.status);
  }

  @override
  Future<void> setStatus(GateVerdict verdict, {String targetUrl = ''}) async {
    final state = switch (verdict.state) {
      GateState.passed || GateState.approved || GateState.skipped => 'success',
      GateState.blocked || GateState.failed => 'failed',
      GateState.pending => 'success',
    };
    final r = await _send(
      'POST',
      '$_project/statuses/${ctx.sha}',
      headers: _h,
      body: {
        'state': state,
        'name': reviewStatusName,
        'description': _clip(verdict.title, 250),
        if (targetUrl.isNotEmpty) 'target_url': targetUrl,
      },
    );
    if (!r.ok) _fail('commit status', r.status);
  }

  @override
  Future<Set<String>> labels() async {
    final r = await _send('GET', _mr, headers: _h);
    final json = r.json;
    if (json is Map && json['labels'] is List) {
      return {for (final l in json['labels'] as List) '$l'};
    }
    return const {};
  }
}

Never _fail(String what, int status) {
  throw MorphixCiError.of(
    MorphixCiCode.feedbackPermission,
    detail: 'Writing the $what returned HTTP $status.',
  );
}

/// Runs [action] and turns a feedback failure into a warning, so a missing
/// permission never hides the build result.
Future<bool> tryFeedback(String what, Future<void> Function() action) async {
  try {
    await action();
    return true;
  } on MorphixCiError catch (e) {
    logWarn('$what: $e');
    return false;
  }
}

/// Source branches of the pull / merge requests that are still open, or null
/// when the CI has no API access (no token, local run) or a page of the list
/// failed (a partial list would prune live previews).
///
/// Used to prune previews of closed PRs on CIs that have no "closed" trigger
/// (Azure DevOps, GitLab) and as a safety net on GitHub.
Future<Set<String>?> openPullRequestBranches(CiContext ctx) async {
  if (ctx.token.isEmpty || ctx.apiUrl.isEmpty) return null;
  final branches = <String>{};
  switch (ctx.provider) {
    case CiProvider.github:
      for (var page = 1; page <= 20; page++) {
        final r = await _send(
          'GET',
          '${ctx.apiUrl}/repos/${ctx.repoSlug}/pulls?state=open&per_page=100&page=$page',
          headers: {
            'Authorization': 'Bearer ${ctx.token}',
            'Accept': 'application/vnd.github+json',
          },
        );
        // A failed page would leave live branches out of the list, and the
        // prune would remove their previews: give up instead.
        if (!r.ok || r.json is! List && r.json is! Map) return null;
        final items = _list(r.json);
        for (final pr in items) {
          if (pr is Map && pr['head'] is Map) {
            final ref = (pr['head'] as Map)['ref'];
            if (ref != null) branches.add('$ref');
          }
        }
        if (items.length < 100) return branches;
      }
      // Every page was full up to the cap: the list may be partial.
      return null;
    case CiProvider.azure:
      for (var skip = 0; skip < 2000; skip += 100) {
        final r = await _send(
          'GET',
          '${ctx.apiUrl}/git/repositories/${ctx.projectId}/pullrequests'
              '?searchCriteria.status=active&\$top=100&\$skip=$skip&api-version=7.1',
          headers: {'Authorization': 'Bearer ${ctx.token}'},
        );
        // A failed page would leave live branches out of the list, and the
        // prune would remove their previews: give up instead.
        if (!r.ok || r.json is! List && r.json is! Map) return null;
        final items = _list(r.json);
        for (final pr in items) {
          if (pr is Map && pr['sourceRefName'] != null) {
            branches.add(
              '${pr['sourceRefName']}'.replaceFirst('refs/heads/', ''),
            );
          }
        }
        if (items.length < 100) return branches;
      }
      // Every page was full up to the cap: the list may be partial.
      return null;
    case CiProvider.gitlab:
      for (var page = 1; page <= 20; page++) {
        final r = await _send(
          'GET',
          '${ctx.apiUrl}/projects/${Uri.encodeComponent(ctx.projectId)}'
              '/merge_requests?state=opened&per_page=100&page=$page',
          headers: {'PRIVATE-TOKEN': ctx.token},
        );
        // A failed page would leave live branches out of the list, and the
        // prune would remove their previews: give up instead.
        if (!r.ok || r.json is! List && r.json is! Map) return null;
        final items = _list(r.json);
        for (final mr in items) {
          if (mr is Map && mr['source_branch'] != null) {
            branches.add('${mr['source_branch']}');
          }
        }
        if (items.length < 100) return branches;
      }
      // Every page was full up to the cap: the list may be partial.
      return null;
    case CiProvider.local:
      return null;
  }
}
