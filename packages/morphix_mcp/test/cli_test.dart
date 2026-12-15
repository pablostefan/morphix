import 'dart:io';

import 'package:morphix_mcp/morphix_mcp.dart';
import 'package:test/test.dart';

import 'support/fake_http.dart';

void main() {
  late Directory root;

  setUp(() {
    root = Directory.systemTemp.createTempSync('morphix_mcp_cli_');
    addTearDown(() => root.deleteSync(recursive: true));
  });

  List<String> reportArgs({String pr = '12', String? out}) => [
    'report',
    '--pr',
    pr,
    '--repo',
    'acme/ds',
    '--previews-url',
    'https://acme.github.io/ds',
    '--root',
    root.path,
    if (out != null) ...['--out', out],
  ];

  group('question commands', () {
    List<String> base(String command, List<String> extra) => [
      command,
      ...extra,
      '--repo',
      'acme/ds',
      '--previews-url',
      'https://acme.github.io/ds',
      '--root',
      root.path,
    ];

    test('todo and what-changed need --pr, risk needs --symbol', () async {
      for (final c in ['todo', 'what-changed', 'risk']) {
        expect(
          await runCli(
            base(c, []),
            env: const {},
            client: FixtureHttp().client,
          ),
          64,
          reason: c,
        );
      }
    });

    test('todo answers with exit 0', () async {
      final code = await runCli(
        base('todo', ['--pr', '12']),
        env: const {},
        client: FixtureHttp().client,
      );
      expect(code, 0);
    });

    test('an unknown profile is a usage error', () async {
      final code = await runCli(
        ['--profile', 'nope', '--root', root.path],
        env: const {},
        client: FixtureHttp().client,
      );
      expect(code, 64);
    });
  });

  group('report', () {
    test('writes the impact report to --out and returns 0', () async {
      final out = '${root.path}/report.md';
      final code = await runCli(
        reportArgs(out: out),
        env: {'GITHUB_TOKEN': 'secret-cli-token'},
        client: FixtureHttp().client,
      );
      expect(code, 0);
      final text = File(out).readAsStringSync();
      expect(text, startsWith('# Relatório de impacto · PR #12'));
      expect(text, contains('`ds_card`'));
      expect(text, contains('_Grafo do commit'));
      expect(text, isNot(contains('secret-cli-token')));
    });

    test('an empty GITHUB_TOKEN does not hide GH_TOKEN', () async {
      final http = FixtureHttp();
      final code = await runCli(
        reportArgs(out: '${root.path}/report.md'),
        env: {'GITHUB_TOKEN': '', 'GH_TOKEN': 'gh-token'},
        client: http.client,
      );
      expect(code, 0);
      final github = http.requests.where((r) => r.url.host == 'api.github.com');
      expect(github, isNotEmpty);
      for (final r in github) {
        expect(r.headers['Authorization'], 'Bearer gh-token');
      }
    });

    test('an unwritable --out returns 1', () async {
      final code = await runCli(
        reportArgs(out: '${root.path}/missing/report.md'),
        env: const {},
        client: FixtureHttp().client,
      );
      expect(code, 1);
    });

    test('a PR that does not exist returns 1 and writes nothing', () async {
      final out = '${root.path}/report.md';
      final code = await runCli(
        reportArgs(pr: '99', out: out),
        env: const {},
        client: FixtureHttp().client,
      );
      expect(code, 1);
      expect(File(out).existsSync(), isFalse);
    });

    test('without --pr returns 64', () async {
      final code = await runCli(
        [
          'report',
          '--repo',
          'acme/ds',
          '--previews-url',
          'https://acme.github.io/ds',
          '--root',
          root.path,
        ],
        env: const {},
        client: FixtureHttp().client,
      );
      expect(code, 64);
    });
  });

  test('unknown command and unknown option return 64', () async {
    final client = FixtureHttp().client;
    expect(
      await runCli(
        ['deploy', '--root', root.path],
        env: const {},
        client: client,
      ),
      64,
    );
    expect(await runCli(['--nope'], env: const {}, client: client), 64);
  });

  test('no repository found returns 65', () async {
    final code = await runCli(
      ['report', '--pr', '12', '--root', root.path],
      env: const {},
      client: FixtureHttp().client,
    );
    expect(code, 65);
  });

  test(
    'graph-only server project can start without inventing a repository',
    () {
      final project = MorphixProject.load(
        root: root.path,
        env: const {},
        allowMissingRepo: true,
      );
      expect(project.repo, isEmpty);
      expect(project.previewsUrl, isEmpty);
    },
  );

  test('redactUrl drops user info, query and fragment', () {
    expect(
      redactUrl('https://user:pass@acme.github.io:8443/ds?x=1#frag'),
      'https://acme.github.io:8443/ds',
    );
    expect(
      redactUrl('https://acme.github.io/ds?token=abc'),
      'https://acme.github.io/ds',
    );
    expect(redactUrl('https://acme.github.io/ds'), 'https://acme.github.io/ds');
    expect(redactUrl('not a url'), '(URL inválida)');
  });
}
