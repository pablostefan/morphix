/// `/morphix explain [component]` on a GitHub pull request (A1).
///
/// Security: this path runs on `issue_comment`, which has the repository
/// secrets even when the PR comes from a fork. It never checks out, builds
/// or runs code of the pull request. It reads only:
/// - `morphix-explain/explain.json` published with the Head preview (the
///   URL comes from the state of the Morphix comment);
/// - the PR diff from `GET pulls/{n}/files` (text, never executed);
/// - the PR title and description (data, never instructions).
library;

import 'dart:convert';
import 'dart:io';

import '../ci_explain.dart';
import 'narrate.dart';
import 'validate.dart' show cleanAiText, maxHeadlineLength;

/// Marker of the reply comment (separate from the review comment).
const explainReplyMarker = '<!-- morphix-explain -->';

/// `/morphix explain` with an optional component (id or title).
final explainCommandPattern = RegExp(
  r'^/morphix\s+explain\b[ \t]*([^\r\n]*)',
  caseSensitive: false,
);

/// The Head preview of the last Morphix run, read from the `studioUrl` of
/// the comment state (`<site>/?compare=1&...&head=<slug>&vhead=<sha>`).
class PublishedPreview {
  const PublishedPreview({required this.siteUrl, required this.headSlug});

  final String siteUrl;
  final String headSlug;

  static PublishedPreview? fromStudioUrl(String studioUrl) {
    final at = studioUrl.indexOf('/?');
    if (at <= 0) return null;
    final uri = Uri.tryParse(studioUrl);
    final head = uri?.queryParameters['head'] ?? '';
    final site = studioUrl.substring(0, at);
    final siteUri = Uri.tryParse(site);
    if (head.isEmpty ||
        siteUri == null ||
        siteUri.scheme != 'https' ||
        head.startsWith('.') ||
        !RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(head)) {
      return null;
    }
    return PublishedPreview(siteUrl: site, headSlug: head);
  }

  Uri explainUrl(String sha) => Uri.parse(
    '$siteUrl/$headSlug/$explainDirName/$explainFileName'
    '?v=${sha.length > 12 ? sha.substring(0, 12) : sha}',
  );
}

/// Largest published file read (bytes).
const _maxPublishedBytes = 8 * 1024 * 1024;

/// GETs a public JSON file of the preview. Null when it does not exist or
/// cannot be read. Never sends a token.
Future<Map<String, Object?>?> fetchPublishedJson(
  Uri url, {
  Duration timeout = const Duration(seconds: 30),
}) async {
  final client = HttpClient()..connectionTimeout = timeout;
  try {
    final req = await client.getUrl(url).timeout(timeout);
    req.headers.set('User-Agent', 'morphix-ci');
    final res = await req.close().timeout(timeout);
    if (res.statusCode != 200) {
      await res.drain<void>();
      return null;
    }
    final bytes = <int>[];
    await for (final chunk in res.timeout(timeout)) {
      bytes.addAll(chunk);
      if (bytes.length > _maxPublishedBytes) return null;
    }
    final json = jsonDecode(utf8.decode(bytes));
    return json is Map<String, Object?> ? json : null;
  } on Object {
    return null;
  } finally {
    client.close(force: true);
  }
}

/// Diffs of the files returned by `GET pulls/{n}/files`.
List<FileDiff> diffsFromPullFiles(List<Map<String, Object?>> files) {
  final out = <FileDiff>[];
  for (final f in files) {
    final name = '${f['filename'] ?? ''}';
    final patch = f['patch'];
    if (name.isEmpty || patch is! String || patch.isEmpty) continue;
    final status = '${f['status'] ?? ''}';
    final old = '${f['previous_filename'] ?? name}';
    final text = StringBuffer()
      ..writeln('--- ${status == 'added' ? '/dev/null' : 'a/$old'}')
      ..writeln('+++ ${status == 'removed' ? '/dev/null' : 'b/$name'}')
      ..writeln(patch);
    out.addAll(parseUnifiedDiff(text.toString()));
  }
  return out;
}

/// [explain] with only the component named [query] (id, case-insensitive;
/// `DsButton` also finds `ds_button`), or unchanged when [query] is empty.
/// Null when nothing matches.
Map<String, Object?>? selectComponent(
  Map<String, Object?> explain,
  String query,
) {
  final q = query.trim();
  if (q.isEmpty) return explain;
  String key(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  final comps = (explain['components'] as Map?) ?? const {};
  for (final e in comps.entries) {
    if (key('${e.key}') == key(q)) {
      return {
        ...explain,
        'components': {e.key: e.value},
      };
    }
  }
  return null;
}

/// Markdown of the reply. [ai] null with [problem] set says why the AI did
/// not run; the deterministic headlines are always listed.
String buildExplainReply({
  required Map<String, Object?> explain,
  required String sha,
  AiExplainResult? ai,
  String problem = '',
}) {
  final out = StringBuffer()
    ..writeln(explainReplyMarker)
    ..writeln('### Morphix explain')
    ..writeln()
    ..writeln(
      'Commit `${sha.length > 7 ? sha.substring(0, 7) : sha}`. AI reading '
      'is a suggestion from the facts Morphix computed; it never approves '
      'or blocks.',
    )
    ..writeln();
  if (problem.isNotEmpty) {
    out
      ..writeln('> ${mdAiText(problem)}')
      ..writeln();
  }
  final comps = (explain['components'] as Map?) ?? const {};
  for (final e in comps.entries) {
    final id = '${e.key}';
    final c = e.value is Map ? e.value as Map : const {};
    final n = ai?.narrations[id];
    // explain.json comes from the PR preview: untrusted, so every field of
    // it is cleaned and escaped like the narration.
    final verdict = mdAiText(cleanAiText('${c['verdict'] ?? 'unknown'}', 20));
    final name = _code(cleanAiText(id, 80));
    if (n == null) {
      final headline = cleanAiText('${c['headline'] ?? ''}', maxHeadlineLength);
      out.writeln(
        '- **$name** ($verdict): ${mdAiText(headline)} _(deterministic)_',
      );
      continue;
    }
    out.writeln('- **$name** ($verdict): ${mdAiText(n.headline)}');
    for (final cause in n.causes.take(6)) {
      final where = cause.line != null
          ? '${cause.line}'
          : '${cause.baseLine} (Base)';
      out.writeln(
        '  - ${_code('${cause.file}:$where')} '
        '${_code(cause.before)} → ${_code(cause.after)}',
      );
    }
    if (n.affects.isNotEmpty) {
      out.writeln('  - Stories: ${n.affects.map(_code).join(', ')}');
    }
    if (n.note.isNotEmpty) out.writeln('  - ${mdAiText(n.note)}');
  }
  if (ai != null) {
    out
      ..writeln()
      ..writeln(
        '_${ai.provider} `${ai.model.replaceAll('`', "'")}` · '
        '${ai.inputTokens} input / ${ai.outputTokens} output tokens'
        '${ai.discarded.isEmpty ? '' : ' · ${ai.discarded.length} reading(s) discarded (MX-703)'}'
        '${ai.cut.isEmpty ? '' : ' · ${ai.cut.length} left out by the limits'}._',
      );
  }
  return out.toString();
}

String _code(String s) => s.isEmpty
    ? '(none)'
    : '`${s.replaceAll('`', "'").replaceAll(RegExp(r'[\r\n]'), ' ')}`';
