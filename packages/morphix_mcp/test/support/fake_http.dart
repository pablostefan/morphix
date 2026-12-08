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
/// `main` (by file name). Files listed in [missing] answer 404. Every
/// request is recorded in [requests].
class FixtureHttp {
  FixtureHttp({this.dir = 'test/fixtures/pr12', this.missing = const {}});

  final String dir;
  final Set<String> missing;
  final requests = <http.BaseRequest>[];

  late final http.Client client = MockClient((r) async {
    requests.add(r);
    final u = r.url;
    String? file;
    final p = u.path;
    if (u.host == 'api.github.com') {
      if (p.endsWith('/pulls/12')) file = 'pull.json';
      if (p.endsWith('/pulls/12/files')) file = 'files.json';
      if (p.endsWith('/check-runs')) file = 'check_runs.json';
    } else {
      final m = RegExp(
        r'/ds/(?:' + fixtureSlug + r'|main)/(.+)$',
      ).firstMatch(p);
      if (m != null) {
        if (m[1]!.endsWith('.png')) {
          return http.Response.bytes([137, 80, 78, 71], 200);
        }
        file = m[1]!.split('/').last;
      }
    }
    if (file == null || missing.contains(file)) {
      return http.Response('not found', 404);
    }
    final f = File('$dir/$file');
    if (!f.existsSync()) return http.Response('not found', 404);
    return http.Response.bytes(f.readAsBytesSync(), 200);
  });

  MorphixService service({String token = 'secret-token'}) {
    const project = MorphixProject(
      repo: fixtureRepo,
      previewsUrl: fixturePreviews,
    );
    return MorphixService(
      PrLoader(
        project: project,
        github: GitHubApi(
          client,
          apiUrl: 'https://api.github.com',
          token: token,
        ),
        store: PreviewStore(client, baseUrl: project.previewsUrl),
      ),
    );
  }
}
