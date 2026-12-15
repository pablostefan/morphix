import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:morphix_mcp/morphix_mcp.dart';

/// Repository, previews URL and branch slug of the `pr12` fixture.
const fixtureRepo = 'acme/ds';
const fixturePreviews = 'https://acme.github.io/ds';
const fixtureSlug = 'feat-button-radius';

/// Serves `test/fixtures/<dir>`: the GitHub API (`pull.json`, `files.json`,
/// `check_runs.json`) and the published preview files of [fixtureSlug] and
/// `main` (by file name). Files listed in [missing] answer 404. A file in
/// [overlay] (a second fixture folder) wins over [dir], and an entry of
/// [overrides] (file name to content) wins over both. A file in [failing]
/// answers its status code (e.g. 503). Every request is recorded in
/// [requests].
class FixtureHttp {
  FixtureHttp({
    this.dir = 'test/fixtures/pr12',
    this.overlay,
    this.overrides = const {},
    this.missing = const {},
    this.failing = const {},
  });

  final String dir;
  final String? overlay;
  final Map<String, String> overrides;
  final Set<String> missing;
  final Map<String, int> failing;
  final requests = <http.BaseRequest>[];

  late final http.Client client = MockClient((r) async {
    requests.add(r);
    final u = r.url;
    String? file;
    final p = u.path;
    if (u.host == 'api.github.com') {
      if (p.endsWith('/issues/12/events') ||
          p.endsWith('/issues/12/comments')) {
        final status = failing[p.split('/').last];
        if (status != null) return http.Response('server error', status);
        return http.Response('[]', 200);
      }
      if (p.endsWith('/pulls/12')) file = 'pull.json';
      if (p.endsWith('/pulls/12/files')) file = 'files.json';
      if (p.endsWith('/check-runs')) file = 'check_runs.json';
    } else {
      final m = RegExp(
        r'/ds/(?:(?:' + fixtureSlug + r'|main)/)?(.+)$',
      ).firstMatch(p);
      if (m != null) {
        if (m[1]!.endsWith('.png')) {
          return http.Response.bytes([137, 80, 78, 71], 200);
        }
        file = m[1]!.split('/').last;
        if (m[1] == 'morphix-a11y/a11y.json') {
          file = p.contains('/main/') ? 'a11y-base.json' : 'a11y.json';
        }
      }
    }
    final status = failing[file];
    if (status != null) return http.Response('server error', status);
    if (file == null || missing.contains(file)) {
      return http.Response('not found', 404);
    }
    final inline = overrides[file];
    if (inline != null) return http.Response.bytes(utf8.encode(inline), 200);
    final layered = overlay == null ? null : File('$overlay/$file');
    final f = layered != null && layered.existsSync()
        ? layered
        : File('$dir/$file');
    if (!f.existsSync()) return http.Response('not found', 404);
    return http.Response.bytes(f.readAsBytesSync(), 200);
  });

  /// A loader over this fixture; [previewsUrl] empty means no public URL.
  PrLoader loader({
    String token = 'secret-token',
    String previewsUrl = fixturePreviews,
    DateTime Function()? now,
    Duration ttl = const Duration(seconds: 60),
  }) => PrLoader(
    project: MorphixProject(repo: fixtureRepo, previewsUrl: previewsUrl),
    github: GitHubApi(client, apiUrl: 'https://api.github.com', token: token),
    store: PreviewStore(client, baseUrl: previewsUrl),
    now: now,
    ttl: ttl,
  );

  MorphixService service({String token = 'secret-token'}) =>
      MorphixService(loader(token: token));

  /// The snapshot of PR 12.
  Future<PrSnapshot> snapshot({String token = 'secret-token'}) =>
      loader(token: token).load('12');
}

/// A fixture file of `pr12` decoded, for tests that tweak it.
Map<String, Object?> fixtureJson(
  String name, {
  String dir = 'test/fixtures/pr12',
}) => jsonDecode(File('$dir/$name').readAsStringSync()) as Map<String, Object?>;
