import 'dart:io';

import 'package:morphix_mcp/morphix_mcp.dart';
import 'package:test/test.dart';

import 'support/fake_http.dart';

void main() {
  late Directory root;

  setUp(() {
    root = Directory.systemTemp.createTempSync('morphix_mcp_project_');
    addTearDown(() => root.deleteSync(recursive: true));
  });

  MorphixProject load({
    String? yaml,
    Map<String, String> env = const {},
    String? repo = 'Acme/Ds',
    String? previewsUrl,
    String gitRemote = '',
  }) {
    if (yaml != null) File('${root.path}/morphix.yaml').writeAsStringSync(yaml);
    return MorphixProject.load(
      root: root.path,
      env: env,
      repoOverride: repo,
      previewsUrlOverride: previewsUrl,
      gitRemote: gitRemote,
    );
  }

  group('previews URL', () {
    test('user info or query is refused without echoing the URL', () {
      for (final url in [
        'https://user:pw-secret@acme.github.io/ds',
        'https://acme.github.io/ds?token=pw-secret',
      ]) {
        expect(
          () => load(previewsUrl: url),
          throwsA(
            isA<MorphixMcpException>().having(
              (e) => e.message,
              'message',
              isNot(contains('pw-secret')),
            ),
          ),
          reason: url,
        );
      }
      expect(
        () => load(env: {'MORPHIX_PREVIEWS_URL': 'https://h/ds?x=1'}),
        throwsA(isA<MorphixMcpException>()),
      );
    });

    test('gh-pages without public_url is derived from the repo', () {
      final p = load(yaml: 'previews:\n  target: gh-pages\n');
      expect(p.previewsUrl, 'https://acme.github.io/Ds');
      expect(p.target, PreviewKind.ghPages);
    });

    test('no morphix.yaml behaves like gh-pages', () {
      final p = load();
      expect(p.previewsUrl, 'https://acme.github.io/Ds');
      expect(p.defaultBranch, 'main');
    });

    test('public_url wins and loses its trailing slash', () {
      final p = load(
        yaml: 'previews:\n  public_url: https://cdn.example.com/p/\n',
      );
      expect(p.previewsUrl, 'https://cdn.example.com/p');
    });

    test('bucket appends the prefix to public_url', () {
      final p = load(
        yaml:
            'previews:\n'
            '  target: bucket\n'
            '  public_url: https://b.example.com\n'
            '  bucket:\n'
            '    prefix: /morphix/\n',
      );
      expect(p.target, PreviewKind.bucket);
      expect(p.previewsUrl, 'https://b.example.com/morphix');
    });

    test('bucket without prefix uses public_url as is', () {
      final p = load(
        yaml:
            'previews:\n'
            '  target: bucket\n'
            '  public_url: https://b.example.com\n',
      );
      expect(p.previewsUrl, 'https://b.example.com');
    });

    test('artifact without public_url has no URL and warns', () async {
      final p = load(yaml: 'previews:\n  target: artifact\n');
      expect(p.target, PreviewKind.artifact);
      expect(p.previewsUrl, isEmpty);
      final s = await FixtureHttp()
          .loader(previewsUrl: p.previewsUrl)
          .load('12');
      expect(s.gaps, contains(Gap.noPreviewsUrl));
    });

    test('override beats MORPHIX_PREVIEWS_URL beats morphix.yaml', () {
      const yaml = 'previews:\n  public_url: https://yaml.example.com\n';
      const env = {'MORPHIX_PREVIEWS_URL': 'https://env.example.com/'};
      expect(
        load(
          yaml: yaml,
          env: env,
          previewsUrl: 'https://flag.example.com',
        ).previewsUrl,
        'https://flag.example.com',
      );
      expect(load(yaml: yaml, env: env).previewsUrl, 'https://env.example.com');
      expect(load(yaml: yaml).previewsUrl, 'https://yaml.example.com');
    });

    test('reads default_branch and GITHUB_API_URL', () {
      final p = load(
        yaml: 'default_branch: develop\n',
        env: {'GITHUB_API_URL': 'https://ghe.example.com/api/v3/'},
      );
      expect(p.defaultBranch, 'develop');
      expect(p.apiUrl, 'https://ghe.example.com/api/v3');
    });
  });

  group('repository precedence', () {
    const env = {'MORPHIX_REPO': 'env/morphix', 'GITHUB_REPOSITORY': 'env/gh'};
    const remote = 'git@github.com:remote/ds.git';

    test('--repo, MORPHIX_REPO, GITHUB_REPOSITORY, then the remote', () {
      expect(
        load(repo: 'flag/ds', env: env, gitRemote: remote).repo,
        'flag/ds',
      );
      expect(load(repo: null, env: env, gitRemote: remote).repo, 'env/morphix');
      expect(
        load(
          repo: null,
          env: {'GITHUB_REPOSITORY': 'env/gh'},
          gitRemote: remote,
        ).repo,
        'env/gh',
      );
      expect(load(repo: null, gitRemote: remote).repo, 'remote/ds');
    });

    test('an invalid repository throws', () {
      expect(
        () => load(repo: 'not a repo'),
        throwsA(isA<MorphixMcpException>()),
      );
      expect(() => load(repo: null), throwsA(isA<MorphixMcpException>()));
      expect(
        () => load(repo: null, gitRemote: 'https://gitlab.com/a/b'),
        throwsA(isA<MorphixMcpException>()),
      );
    });
  });

  test('repoFromRemote reads https, ssh and .git remotes', () {
    expect(repoFromRemote('https://github.com/acme/ds.git'), 'acme/ds');
    expect(repoFromRemote('https://github.com/acme/ds'), 'acme/ds');
    expect(repoFromRemote('https://github.com/acme/ds/'), 'acme/ds');
    expect(repoFromRemote('git@github.com:acme/ds.git'), 'acme/ds');
    expect(repoFromRemote('ssh://git@github.com/acme/ds.git'), 'acme/ds');
    expect(repoFromRemote('https://x:tok@github.com/acme/ds.git'), 'acme/ds');
    expect(
      repoFromRemote('https://github.com/acme/ds.core.git'),
      'acme/ds.core',
    );
    expect(repoFromRemote('https://gitlab.com/acme/ds.git'), isEmpty);
    expect(repoFromRemote(null), isEmpty);
    expect(repoFromRemote(''), isEmpty);
  });

  test('slugify matches the branch slug of morphix ci', () {
    expect(slugify('feat/Button-Radius'), 'feat-button-radius');
    expect(slugify('release_1.2'), 'release_1.2');
  });
}
