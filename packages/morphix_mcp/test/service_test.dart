import 'dart:io';

import 'package:morphix_mcp/src/config.dart';
import 'package:morphix_mcp/src/context.dart';
import 'package:morphix_mcp/src/service.dart';
import 'package:morphix_mcp/src/source.dart';
import 'package:test/test.dart';

void main() {
  final config = Config(
    repository: 'example/design',
    fixtureDir: 'test/fixtures',
    token: 'REDACT_ME',
  );
  final service = ReviewService(config);

  test(
    'summary returns trusted gate, current SHA and published visual/impact facts',
    () async {
      final result = await service.call('morphix_pr_summary', {
        'pr': 'https://github.com/example/design/pull/12',
      });
      expect(result['status'], 'ok');
      expect(object(result['gate'])['conclusion'], 'failure');
      expect(object(result['visualSummary'])['maxContentDiffPercent'], 8.1);
      expect(object(result['impactSummary'])['dependents'], 1);
      expect(
        result['studioUrl'],
        startsWith('https://example.github.io/design/'),
      );
    },
  );

  test(
    'component paths and themes are real evidence; patches are redacted',
    () async {
      final result = await service.call('morphix_component', {
        'pr': 12,
        'component': 'DsButton',
      });
      expect(result['component'], 'ds_button');
      expect(object(result['stories'])['primary'], isNotNull);
      expect(
        object(object(object(result['stories'])['primary'])['themes']).keys,
        containsAll(['light', 'dark']),
      );
      expect(result['sourcePaths'], contains('lib/widgets/button.dart'));
      final patch = objects(result['codeDiff']).single['patch'];
      expect(patch, contains('+ radius: 24'));
      expect(patch, isNot(contains('REDACT_ME')));
    },
  );

  test(
    'impact report uses shared graph engine and preserves measured visual status',
    () async {
      final result = await service.call('morphix_impact_report', {'pr': 12});
      final report = result['markdown'] as String;
      expect(report, contains('DsButton'));
      expect(report, contains('DsCard → DsButton'));
      expect(report, contains('| ds_card | dependent | unchanged | 0% |'));
      expect(objects(result['changedSymbols']).single['name'], 'DsButton');
    },
  );

  test('dependents uses PR or default branch graph', () async {
    for (final pr in [12, null]) {
      final result = await service.call('morphix_dependents', {
        'symbol': 'DsButton',
        'pr': ?pr,
      });
      expect(objects(result['dependents']).single['component'], 'ds_card');
      expect(objects(result['dependents']).single['path'], [
        'DsCard',
        'DsButton',
      ]);
    }
  });

  test('images are resolved only to validated report paths', () async {
    final result = await service.call('morphix_get_images', {
      'pr': 12,
      'component': 'ds_button',
      'story': 'primary',
      'theme': 'dark',
    });
    expect(
      object(result['images'])['diff'],
      contains('/morphix-diff/ds_button/primary/dark/diff.png'),
    );
    expect(object(result['images']).length, 3);
    final missing = await service.call('morphix_get_images', {
      'pr': 12,
      'component': 'ds_button',
      'story': 'primary',
      'theme': 'unknown',
    });
    expect(missing['status'], 'partial');
    expect(object(missing['images']), isEmpty);
  });

  test(
    'unavailable preview is explicit, not zero diff or passed gate',
    () async {
      final result = await service.call('morphix_pr_summary', {'pr': 14});
      expect(result['status'], 'partial');
      expect(object(result['visualSummary']), isEmpty);
      expect(result['gate'], isNull);
      expect(result['warnings'], contains('No verified visual comparison.'));
    },
  );

  test(
    'rejects unrelated PR, malicious identifiers and unsupported writes',
    () async {
      for (final pr in [
        'https://github.com/other/repo/pull/12',
        'https://attacker.test/pull/12',
        'https://github.com@attacker.test/example/design/pull/12',
        'file:///etc/passwd',
        -1,
        0,
      ]) {
        await expectLater(
          service.call('morphix_pr_summary', {'pr': pr}),
          throwsA(isA<ContextError>()),
        );
      }
      await expectLater(
        service.call('morphix_component', {'pr': 12, 'component': '../secret'}),
        throwsA(isA<ContextError>()),
      );
      await expectLater(
        service.call('morphix_request_changes', {'pr': 12}),
        throwsA(isA<ContextError>()),
      );
      await expectLater(
        service.call('morphix_pr_summary', {
          'pr': 12,
          'url': 'https://example.org',
        }),
        throwsA(isA<ContextError>()),
      );
    },
  );

  test('fixture symbolic links may not escape root', () async {
    final dir = await Directory.systemTemp.createTemp('morphix-mcp-test-');
    try {
      await Directory('${dir.path}/pr/12').create(recursive: true);
      await Link(
        '${dir.path}/pr/12/pr.json',
      ).create(File('test/fixtures/pr/12/pr.json').absolute.path);
      final escaped = ReviewService(
        Config(repository: 'example/design', fixtureDir: dir.path),
      );
      await expectLater(
        escaped.call('morphix_pr_summary', {'pr': 12}),
        throwsA(isA<ContextError>()),
      );
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test(
    'conflicting full manifest SHA is never rescued by a matching short SHA',
    () async {
      final source = _EditedSource(
        config,
        editArtifact: (name, value) {
          if (name != 'morphix_manifest.json') return value;
          return {
            ...object(value),
            'build': {'sha': 'c' * 40, 'shortSha': 'b' * 12},
            'components': [
              {
                'id': 'ds_button',
                'sourcePaths': ['lib/wrong.dart'],
              },
            ],
          };
        },
      );
      final result = await ReviewService(
        config,
        reader: ContextReader(config, source: source),
      ).call('morphix_component', {'pr': 12, 'component': 'ds_button'});
      expect(result['status'], 'partial');
      expect(result['sourcePaths'], isNot(contains('lib/wrong.dart')));
      expect(
        result['warnings'],
        contains('Head manifest unavailable or stale.'),
      );
    },
  );

  test(
    'a moved PR head prevents code evidence from mixing revisions',
    () async {
      var reads = 0;
      final source = _EditedSource(
        config,
        editApi: (suffix, value) {
          if (suffix != 'pulls/12' || ++reads == 1) return value;
          return {
            ...object(value),
            'head': {...object(object(value)['head']), 'sha': 'c' * 40},
          };
        },
      );
      await expectLater(
        ReviewService(
          config,
          reader: ContextReader(config, source: source),
        ).call('morphix_component', {'pr': 12, 'component': 'ds_button'}),
        throwsA(isA<ContextError>()),
      );
    },
  );

  test(
    'stale graphs and stale reports are not represented as measured facts',
    () async {
      final source = _EditedSource(
        config,
        editArtifact: (name, value) {
          if (name == 'morphix-diff/report.json') {
            return {...object(value), 'headSha': 'c' * 40};
          }
          if (name == 'morphix-graph/graph.json') {
            return {...object(value), 'sha': 'c' * 40};
          }
          return value;
        },
      );
      final custom = ReviewService(
        config,
        reader: ContextReader(config, source: source),
      );
      final result = await custom.call('morphix_impact_report', {'pr': 12});
      expect(result['status'], 'partial');
      expect(object(result['sources'])['visualReport'], false);
      expect(object(result['sources'])['graph'], false);
      expect(result['changedSymbols'], isNull);
      expect(result['markdown'], contains('No verified visual comparison.'));
      expect(result['markdown'], contains('Status: partial'));
      final images = await custom.call('morphix_get_images', {
        'pr': 12,
        'component': 'ds_button',
        'story': 'primary',
        'theme': 'dark',
      });
      expect(object(images['images']), isEmpty);
    },
  );

  test(
    'published Base mismatch does not recompute impact from current PR files',
    () async {
      final source = _EditedSource(
        config,
        editApi: (suffix, value) {
          if (suffix != 'pulls/12') return value;
          return {
            ...object(value),
            'base': {...object(object(value)['base']), 'sha': 'c' * 40},
          };
        },
      );
      final result = await ReviewService(
        config,
        reader: ContextReader(config, source: source),
      ).call('morphix_impact_report', {'pr': 12});
      expect(result['baseSha'], 'a' * 40);
      expect(result['prBaseSha'], 'c' * 40);
      expect(result['changedSymbols'], isNull);
      expect(result['status'], 'partial');
    },
  );

  test(
    'mismatched or malicious image paths cannot escape the requested theme',
    () async {
      final source = _EditedSource(
        config,
        editArtifact: (name, value) {
          if (name != 'morphix-diff/report.json') return value;
          final component = object(
            object(object(value)['components'])['ds_button'],
          );
          final story = object(object(component['stories'])['primary']);
          final dark = object(object(story['variants'])['dark']);
          dark['diffImage'] = 'https://evil.test/diff.png';
          dark['headImage'] = 'morphix-diff/ds_button/primary/head.png';
          return value;
        },
      );
      final result =
          await ReviewService(
            config,
            reader: ContextReader(config, source: source),
          ).call('morphix_get_images', {
            'pr': 12,
            'component': 'ds_button',
            'story': 'primary',
            'theme': 'dark',
          });
      expect(object(result['images']).keys, ['base']);
      expect(result['status'], 'partial');
    },
  );

  test(
    'a secret in a previous rename path cannot leak via a new filename',
    () async {
      final source = _EditedSource(
        config,
        editApi: (suffix, value) {
          if (suffix != 'pulls/12/files') return value;
          return [
            {
              'filename': 'lib/widgets/button.dart',
              'previous_filename': 'lib/secrets.dart',
              'patch': '+ confidential',
              'status': 'renamed',
            },
          ];
        },
      );
      final result = await ReviewService(
        config,
        reader: ContextReader(config, source: source),
      ).call('morphix_component', {'pr': 12, 'component': 'ds_button'});
      expect(result['codeDiff'], isEmpty);
      expect(result['codeDiffComplete'], false);
    },
  );

  test(
    'package_dir dot is the repository root and MCP dependencies stay isolated',
    () async {
      final dir = await Directory.systemTemp.createTemp('morphix-mcp-config-');
      try {
        await File(
          '${dir.path}/morphix.yaml',
        ).writeAsString('package_dir: .\n');
        final loaded = await Config.load(
          workspace: dir.path,
          repository: config.repository,
        );
        expect(loaded.packageDir, isEmpty);
      } finally {
        await dir.delete(recursive: true);
      }
      final sdk = await File('../morphix/pubspec.yaml').readAsString();
      expect(sdk, isNot(contains(RegExp(r'^\s+dart_mcp:', multiLine: true))));
      expect(
        sdk,
        isNot(contains(RegExp(r'^\s+morphix_mcp:', multiLine: true))),
      );
    },
  );

  test(
    'Head graph remains useful for PRs with no published comparison',
    () async {
      final source = _EditedSource(
        config,
        editApi: (suffix, value) {
          if (suffix == 'issues/12/comments') return [];
          return value;
        },
        editArtifact: (name, value) {
          if (name == 'morphix-review.json' ||
              name == 'morphix-diff/report.json') {
            return null;
          }
          return value;
        },
      );
      final result = await ReviewService(
        config,
        reader: ContextReader(config, source: source),
      ).call('morphix_dependents', {'pr': 12, 'symbol': 'DsButton'});
      expect(result['status'], 'partial');
      expect(objects(result['dependents']).single['component'], 'ds_card');
      expect(object(result['sources'])['visualReport'], false);
    },
  );

  test(
    'prefer a certain dependency path over a shorter uncertain one',
    () async {
      final source = _EditedSource(
        config,
        editArtifact: (name, value) {
          if (name != 'morphix-graph/graph.json') return value;
          final graph = object(value);
          final nodes = objects(graph['nodes']);
          final button = nodes.firstWhere((n) => n['name'] == 'DsButton')['id'];
          final card = nodes.firstWhere((n) => n['name'] == 'DsCard')['id'];
          return {
            ...graph,
            'nodes': [
              ...nodes,
              {
                'id': 'helper',
                'name': 'Helper',
                'kind': 'symbol',
                'file': 'lib/helper.dart',
              },
            ],
            'edges': [
              {'from': card, 'to': button, 'kind': 'uses', 'uncertain': true},
              {'from': card, 'to': 'helper', 'kind': 'uses'},
              {'from': 'helper', 'to': button, 'kind': 'uses'},
            ],
          };
        },
      );
      final result = await ReviewService(
        config,
        reader: ContextReader(config, source: source),
      ).call('morphix_dependents', {'symbol': 'DsButton'});
      final card = objects(
        result['dependents'],
      ).firstWhere((n) => n['component'] == 'ds_card');
      expect(card['uncertain'], false);
      expect(card['path'], ['DsCard', 'Helper', 'DsButton']);
    },
  );

  test('member query reports conservative token owner dependencies', () async {
    final source = _EditedSource(
      config,
      editArtifact: (name, value) {
        if (name != 'morphix-graph/graph.json') return value;
        final nodes = objects(object(value)['nodes']);
        final token = nodes.firstWhere((n) => n['name'] == 'DsButton');
        token['name'] = 'DsSpacing';
        token['kind'] = 'token';
        return value;
      },
    );
    final result = await ReviewService(
      config,
      reader: ContextReader(config, source: source),
    ).call('morphix_dependents', {'symbol': 'DsSpacing.lg'});
    expect(result['status'], 'partial');
    expect(result['matchScope'], 'tokenOwner');
    expect(result['resolvedSymbol'], 'DsSpacing');
    expect(objects(result['dependents']).single['component'], 'ds_card');
  });

  test(
    'untrusted graph names cannot inject Markdown image or link syntax',
    () async {
      final source = _EditedSource(
        config,
        editArtifact: (name, value) {
          if (name != 'morphix-graph/graph.json') return value;
          final nodes = objects(object(value)['nodes']);
          nodes.firstWhere((n) => n['name'] == 'DsButton')['name'] =
              '![click](https://evil.test/pixel.png)';
          return value;
        },
      );
      final result = await ReviewService(
        config,
        reader: ContextReader(config, source: source),
      ).call('morphix_impact_report', {'pr': 12});
      final markdown = result['markdown'] as String;
      expect(markdown, isNot(contains('![click](')));
      expect(markdown, isNot(contains('https://evil.test')));
      expect(markdown, contains('evil.test'));
    },
  );
}

class _EditedSource extends Source {
  _EditedSource(super.config, {this.editApi, this.editArtifact});
  final Object? Function(String, Object?)? editApi;
  final Object? Function(String, Object?)? editArtifact;

  @override
  Future<Object?> api(String suffix, {String? fixture, int? page}) async {
    final data = await super.api(suffix, fixture: fixture, page: page);
    return editApi == null ? data : editApi!(suffix, data);
  }

  @override
  Future<Object?> artifact(
    String branch,
    String sha,
    String artifact,
    String fixture,
  ) async {
    final data = await super.artifact(branch, sha, artifact, fixture);
    return editArtifact == null ? data : editArtifact!(artifact, data);
  }
}
