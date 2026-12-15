import 'dart:io';

import 'package:morphix_mcp/morphix_mcp.dart';
import 'package:morphix_mcp/src/workspace.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'support/fake_http.dart';

void main() {
  PrLoader loaderFor(FixtureHttp fixture) => PrLoader(
    project: const MorphixProject(
      repo: fixtureRepo,
      previewsUrl: fixturePreviews,
      teamScope: 'ui',
      studioUrl: 'https://studio.example/ui/',
    ),
    github: GitHubApi(
      fixture.client,
      apiUrl: 'https://api.github.com',
      token: 'test',
    ),
    store: PreviewStore(fixture.client, baseUrl: fixturePreviews),
  );

  test('rejects a PR or release index published for another team', () async {
    final loader = loaderFor(
      FixtureHttp(
        overrides: {
          'morphix_manifest.json':
              '{"schemaVersion":1,"build":{"teamScope":"other"}}',
          'index.json': '{"schemaVersion":1,"teamScope":"other","cuts":[]}',
        },
      ),
    );
    await expectLater(
      loader.load('12'),
      throwsA(
        isA<MorphixMcpException>().having(
          (e) => e.message,
          'scope',
          contains('outro escopo'),
        ),
      ),
    );
    final cuts = await MorphixService(loader).listCuts();
    expect(cuts.isError, isTrue);
    expect(cuts.text, contains('outro escopo'));
  });

  test('uses the selected check and Studio for a legacy manifest', () async {
    final snapshot = await loaderFor(FixtureHttp()).load('12');
    expect(snapshot.expectedCheckName, 'Morphix Visual Review (ui)');
    expect(
      snapshot.studioUrl(),
      startsWith('https://studio.example/ui/?compare=1'),
    );
  });

  late Directory root;
  setUp(() {
    root = Directory.systemTemp.createTempSync('morphix-scope-');
    Directory(p.join(root.path, 'ui')).createSync();
    File(
      p.join(root.path, 'ui', 'morphix.yaml'),
    ).writeAsStringSync('previews:\n  target: artifact\n');
    File(p.join(root.path, 'morphix.workspace.yaml')).writeAsStringSync('''
scopes:
  ui:
    config: ui/morphix.yaml
    paths: [shared]
    studio_url: https://studio.example/app
''');
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('selects team config and studio without changing previews', () {
    final selected = WorkspaceSelection.resolve(root.path, 'ui');
    expect(selected.root, p.join(root.resolveSymbolicLinksSync(), 'ui'));
    final project = MorphixProject.load(
      root: selected.root,
      repoOverride: 'a/b',
      env: {},
      teamScope: selected.scope,
      studioUrl: selected.studioUrl,
    );
    expect(project.previewsUrl, isEmpty);
    expect(project.studioUrl, 'https://studio.example/app');
    expect(project.teamScope, 'ui');
  });
  test('without scope keeps root unchanged', () {
    expect(WorkspaceSelection.resolve(root.path, null).root, root.path);
  });
  test('rejects unknown scope, traversal, symlink and unsafe studio URL', () {
    expect(
      () => WorkspaceSelection.resolve(root.path, 'other'),
      throwsA(isA<MorphixMcpException>()),
    );
    final workspace = File(p.join(root.path, 'morphix.workspace.yaml'));
    for (final config in ['../morphix.yaml', 'link/morphix.yaml']) {
      if (config.startsWith('link')) {
        Link(p.join(root.path, 'link')).createSync('ui');
      }
      workspace.writeAsStringSync('scopes:\n  ui:\n    config: $config\n');
      expect(
        () => WorkspaceSelection.resolve(root.path, 'ui'),
        throwsA(isA<MorphixMcpException>()),
      );
    }
    workspace.writeAsStringSync(
      'scopes:\n  ui:\n    config: ui/morphix.yaml\n    studio_url: http://example.com\n',
    );
    expect(
      () => WorkspaceSelection.resolve(root.path, 'ui'),
      throwsA(isA<MorphixMcpException>()),
    );
  });
  test('CLI scope overrides environment', () async {
    final args = ['risk', '--root', root.path, '--repo', 'a/b'];
    expect(
      await runCli(
        [...args, '--scope', 'ui'],
        env: {'MORPHIX_SCOPE': 'missing'},
      ),
      64,
    );
    expect(await runCli(args, env: {'MORPHIX_SCOPE': 'missing'}), 65);
  });
  test('rejects malformed studio URLs', () {
    final workspace = File(p.join(root.path, 'morphix.workspace.yaml'));
    for (final url in [
      'https:host',
      'https://@host',
      'https://host:65536',
      'https://host/a b',
      r'https://host\bad',
    ]) {
      workspace.writeAsStringSync(
        "scopes:\n  ui:\n    config: ui/morphix.yaml\n    studio_url: '$url'\n",
      );
      expect(
        () => WorkspaceSelection.resolve(root.path, 'ui'),
        throwsA(isA<MorphixMcpException>()),
        reason: url,
      );
    }
  });
}
