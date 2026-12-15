import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/agent/agent_catalog.dart';
import 'package:morphix/src/generator/morphix_generator.dart';
import 'package:path/path.dart' as p;

const _component = '''
import 'package:flutter/material.dart';
import 'package:morphix_annotations/morphix_annotations.dart';

enum ButtonVariant { primary, danger }

/// The primary action.
@Morphix(tags: ['cta', 'button'], args: {'label': secret()})
class DsButton extends StatelessWidget {
  const DsButton({
    required this.label,
    required this.onPressed,
    this.variant = ButtonVariant.primary,
    this.isLoading = false,
    this.privateExample = 'DO_NOT_EXPORT_DEFAULT',
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final ButtonVariant variant;
  final bool isLoading;
  final String privateExample;

  @override
  Widget build(BuildContext context) => const SizedBox();
}
''';

const _other = '''
import 'package:flutter/material.dart';
import 'package:morphix_annotations/morphix_annotations.dart';
import 'button.dart';

/// Secondary action.
@Morphix(tags: ['button'])
class DsBadge extends StatelessWidget {
  const DsBadge({this.enabled = true});
  final bool enabled;
  Widget build(BuildContext context) => DsButton(label: 'badge', onPressed: null);
}
''';

const _preview = '''
import 'package:flutter/material.dart';
import 'package:flutter/widget_previews.dart';

@Preview(name: 'Preview step')
Widget checkoutPreview() => const SizedBox();
''';

void main() {
  group('agent catalog snapshot', () {
    late Directory root;
    late String output;
    File write(String path, String text) => File(p.join(root.path, path))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(text);

    AgentJson build({
      String output = agentCatalogRelativePath,
      bool local = true,
      String? graphFile,
    }) => buildAgentCatalog(
      rootDir: root.path,
      widgetsDirs: const ['lib/src', 'lib/src/widgets'],
      output: output,
      localMetadata: local,
      graphFile: graphFile,
    );

    AgentCatalog open() => AgentCatalog.open(output, localRoot: root.path);

    List ids(AgentJson result) =>
        (result['results'] as List).map((entry) => entry['id']).toList();

    setUp(() {
      root = Directory.systemTemp.createTempSync('morphix_agent_');
      output = p.join(root.path, agentCatalogRelativePath);
      write('pubspec.yaml', 'name: ds\n');
      write('lib/src/widgets/button.dart', _component);
      write('lib/src/widgets/badge.dart', _other);
      write('lib/src/widgets/preview.dart', _preview);
      write('lib/ds.dart', '''
library;
export 'src/widgets/button.dart';
export 'src/widgets/badge.dart';
''');
    });

    tearDown(() => root.deleteSync(recursive: true));

    test(
      'opt-in, deterministic, compact and matches existing manifest IDs',
      () {
        final result = runMorphixGenerator(
          repoRoot: root.path,
          widgetsDirs: const ['lib/src'],
        );
        expect(Directory(output).existsSync(), isFalse);
        expect(
          (jsonDecode(result.manifestJsonContent) as Map)['schemaVersion'],
          1,
        );
        final generated = build();
        expect(generated['status'], 'partial');
        expect(generated['count'], result.components.length);
        final index = File(p.join(output, 'catalog.json'));
        final before = index.readAsStringSync();
        expect(before, isNot(contains(root.path)));
        expect(before, isNot(contains('constructors')));
        build();
        expect(index.readAsStringSync(), before);
        expect(ids(open().search('')), result.components.map((c) => c.id));
        expect(open().freshness, 'verified');
        final source = generated['source'] as Map;
        expect(source['package'], 'ds');
        expect(source['revision'], isNull);
        expect(source['dirty'], isNull);
        expect(source['inputDigest'], matches(r'^[0-9a-f]{64}$'));
      },
    );

    const buttonId = 'package:ds/src/widgets/button.dart#DsButton';
    const tokenId = 'package:ds/spacing.dart#spacing';
    String graph({int consumers = 1}) => jsonEncode({
      'schemaVersion': 1,
      'sha': 'abcdef1',
      'nodes': [
        {
          'id': buttonId,
          'name': 'DsButton',
          'kind': 'widget',
          'component': 'ds_button',
        },
        {
          'id': 'package:other/badge.dart#DsBadge',
          'name': 'DsBadge',
          'kind': 'widget',
        },
        {'id': tokenId, 'name': 'spacing', 'kind': 'token', 'hash': 'PRIVATE'},
        for (var i = 0; i < consumers; i++)
          {
            'id': 'package:app/cart.dart#Cart$i',
            'name': 'Cart$i',
            'kind': 'widget',
          },
      ],
      'edges': [
        {'from': buttonId, 'to': tokenId, 'kind': 'token'},
        for (var i = 0; i < consumers; i++)
          {
            'from': 'package:app/cart.dart#Cart$i',
            'to': buttonId,
            'kind': 'uses',
            'uncertain': true,
          },
      ],
    });

    test(
      'direct graph evidence includes unannotated consumers and tracks changes',
      () {
        final file = write('graph.json', graph());
        build(graphFile: 'graph.json');
        final catalog = open();
        expect(catalog.freshness, 'verified');
        final detail = catalog.show('ds_button');
        final relations = detail['relations'] as Map;
        expect((detail['completeness'] as Map)['relations'], 'partial');
        expect(relations['status'], 'partial');
        expect(relations['sha'], 'abcdef1');
        expect(relations['truncated'], false);
        expect((relations['dependencies'] as List).single, {
          'id': tokenId,
          'kind': 'token',
          'name': 'spacing',
          'edgeKind': 'token',
          'uncertain': false,
        });
        final user = (relations['dependents'] as List).single;
        expect(user['name'], 'Cart0');
        expect(user['uncertain'], true);
        expect(catalog.show('ds_badge')['relations'], {
          'status': 'unavailable',
        });
        file.writeAsStringSync(graph(consumers: 26));
        expect(open().freshness, 'stale');
        build(graphFile: 'graph.json');
        final limited = open().show('ds_button')['relations'] as Map;
        expect(limited['truncated'], true);
        expect(limited['dependents'], hasLength(25));
      },
    );

    test('rejects invalid graph inputs and portable graph exports', () {
      final invalid = throwsA(isA<AgentCatalogException>());
      final file = write('graph.json', graph());
      expect(() => build(graphFile: 'graph.json', local: false), invalid);
      expect(() => build(graphFile: '../graph.json'), invalid);
      expect(() => build(graphFile: 'missing.json'), invalid);
      for (final content in [
        graph().replaceFirst('"schemaVersion":1', '"schemaVersion":2'),
        graph().replaceFirst(tokenId, 'missing'),
        graph().replaceFirst('"uncertain":true', '"uncertain":1'),
      ]) {
        file.writeAsStringSync(content);
        expect(() => build(graphFile: 'graph.json'), invalid);
      }
    });

    test('public import, declared parameter data, safe usage and stories', () {
      build();
      final catalog = open();
      final detail = catalog.show('ds_button');
      expect(detail['status'], 'partial');
      expect(detail['import'], 'package:ds/ds.dart');
      expect(detail['sourcePaths'], ['lib/src/widgets/button.dart']);
      final constructor = (detail['constructors'] as List).single as Map;
      final params = {
        for (final param in constructor['parameters'] as List)
          param['name']: param,
      };
      expect(params['label'], {
        'name': 'label',
        'type': 'String',
        'required': true,
        'named': true,
      });
      expect(params['onPressed']['type'], 'VoidCallback?');
      expect(params['variant']['defaultReference'], 'ButtonVariant.primary');
      expect(params['isLoading']['defaultValue'], false);
      expect(params['privateExample'], isNot(contains('defaultValue')));
      expect(params['key'], isNot(contains('type')));
      expect(
        constructor['usage'],
        "DsButton(label: 'Example', onPressed: () {})",
      );
      expect(constructor['usageStatus'], 'illustrative');
      expect(detail['stories'], isNotEmpty);
      expect(detail['relations'], {'status': 'unavailable'});
      expect(jsonEncode(detail), isNot(contains('DO_NOT_EXPORT_DEFAULT')));
      expect(jsonEncode(detail), isNot(contains('secret()')));
    });

    test(
      'search by actual values, deterministic tie ordering and pagination',
      () {
        build();
        final catalog = open();
        expect(ids(catalog.search('DsButton')), ['ds_button']);
        expect(ids(catalog.search('dsbutton')), ['ds_button']);
        expect(ids(catalog.search('primary action')), ['ds_button']);
        expect(ids(catalog.search('isLoading')), ['ds_button']);
        expect(ids(catalog.search('VoidCallback')), ['ds_button']);
        expect(ids(catalog.search('voidcallback')), ['ds_button']);
        expect(ids(catalog.search('type')), isEmpty);
        expect(ids(catalog.search('missing')), isEmpty);
        expect(ids(catalog.search('', kind: 'preview')), ['checkout']);
        final first = catalog.search('button', limit: 1, kind: 'component');
        expect(first['total'], 2);
        expect(first['nextCursor'], 1);
        final second = catalog.search(
          'button',
          limit: 1,
          cursor: 1,
          kind: 'component',
        );
        expect(ids(first), ['ds_button']);
        expect(ids(second), ['ds_badge']);
        expect(second['nextCursor'], isNull);
        expect(ids(catalog.search('', limit: 2)), ['checkout', 'ds_badge']);
        expect(
          () => catalog.search('', limit: 101),
          throwsA(isA<AgentCatalogException>()),
        );
        expect(
          () => catalog.search('', cursor: -1),
          throwsA(isA<AgentCatalogException>()),
        );
        expect(
          () => catalog.search('', kind: 'invalid'),
          throwsA(isA<AgentCatalogException>()),
        );
      },
    );

    test(
      'freshness detects changed, added and removed source, and barrel changes',
      () {
        build();
        final old = File(p.join(output, 'catalog.json')).readAsStringSync();
        write('lib/ds.dart', "export 'src/widgets/button.dart' hide DsButton;");
        expect(open().freshness, 'stale');
        expect(open().search('button')['status'], 'partial');
        expect(File(p.join(output, 'catalog.json')).readAsStringSync(), old);
        final next = build();
        expect(open().freshness, 'verified');
        expect(open().show('ds_button'), isNot(contains('import')));
        expect(
          (next['source'] as Map)['inputDigest'],
          isNot((jsonDecode(old) as Map)['source']['inputDigest']),
        );
        write('lib/src/new.dart', '// no annotations');
        expect(open().freshness, 'stale');
        build();
        File(p.join(root.path, 'lib/src/widgets/badge.dart')).deleteSync();
        expect(open().freshness, 'stale');
        build();
        expect(open().freshness, 'verified');
        expect(
          File(p.join(output, 'entries/ds_badge.json')).existsSync(),
          isFalse,
        );
        expect(
          () => open().show('ds_badge'),
          throwsA(
            isA<AgentCatalogException>().having(
              (e) => e.status,
              'status',
              'unavailable',
            ),
          ),
        );
      },
    );

    test(
      'unpublished local sidecar and explicit export with no workspace verification',
      () {
        final result = build(output: 'morphix-agent', local: false);
        expect(result['catalog'], 'morphix-agent/catalog.json');
        final shared = p.join(root.path, 'morphix-agent');
        expect(File(p.join(shared, 'inputs.json')).existsSync(), isFalse);
        final exported = AgentCatalog.open(shared);
        expect(exported.freshness, 'unverified');
        expect(exported.search('button')['status'], 'partial');
        expect(exported.show('ds_button')['description'], '');
        expect(exported.show('ds_button')['import'], 'package:ds/ds.dart');
      },
    );

    test('export includes only explicitly annotated description', () {
      write(
        'lib/src/widgets/button.dart',
        _component
            .replaceFirst(
              '/// The primary action.',
              '/// Private documentation: /Users/example/secret.dart',
            )
            .replaceFirst(
              "@Morphix(tags:",
              "@Morphix(description: 'Approved button description', tags:",
            ),
      );
      build(output: 'morphix-agent', local: false);
      final exported = AgentCatalog.open(p.join(root.path, 'morphix-agent'));
      expect(
        exported.show('ds_button')['description'],
        'Approved button description',
      );
      expect(
        jsonEncode(exported.show('ds_button')),
        isNot(contains('/Users/example')),
      );
      expect(ids(exported.search('approved button')), ['ds_button']);
    });

    test('nearer package metadata and symlinked pubspec are not ignored', () {
      build();
      final nested = write('lib/src/pubspec.yaml', 'name: different\n');
      expect(open().freshness, 'stale');
      nested.deleteSync();
      expect(open().freshness, 'verified');
      if (Platform.isWindows) return;
      Link(nested.path).createSync(p.join(root.path, 'pubspec.yaml'));
      expect(() => build(), throwsA(isA<AgentCatalogException>()));
    });

    test('empty default scan observes a subsequently added lib directory', () {
      Directory(p.join(root.path, 'lib')).deleteSync(recursive: true);
      final built = buildAgentCatalog(rootDir: root.path);
      expect(built['count'], 0);
      expect(open().freshness, 'verified');
      write('lib/src/widgets/button.dart', _component);
      expect(open().freshness, 'stale');
    });

    test('CLI emits one JSON value for search, show and errors', () async {
      final flutterRoot = Platform.environment['FLUTTER_ROOT'];
      final sdkDart = flutterRoot == null
          ? null
          : p.join(
              flutterRoot,
              'bin',
              'cache',
              'dart-sdk',
              'bin',
              Platform.isWindows ? 'dart.exe' : 'dart',
            );
      final dart = sdkDart != null && File(sdkDart).existsSync()
          ? sdkDart
          : 'dart';
      Future<ProcessResult> cli(List<String> args) => Process.run(dart, [
        '--packages=.dart_tool/package_config.json',
        'bin/morphix.dart',
        'catalog',
        ...args,
        '--dir',
        root.path,
        '--json',
      ]);
      AgentJson decode(ProcessResult result, int exitCode) {
        expect(result.exitCode, exitCode, reason: '${result.stderr}');
        expect(result.stderr, isEmpty);
        return jsonDecode(result.stdout as String) as AgentJson;
      }

      expect(
        decode(await cli(['search', 'button']), 2)['status'],
        'unavailable',
      );
      expect(decode(await cli(['build']), 0)['count'], 3);
      final search = decode(
        await cli(['search', 'Primary action', '--limit', '1']),
        0,
      );
      expect(ids(search), ['ds_button']);
      final show = decode(await cli(['show', 'ds_button']), 0);
      expect(show['import'], 'package:ds/ds.dart');
      expect(
        decode(await cli(['search', 'button', '--limit', '0']), 64)['status'],
        'error',
      );
    });

    test(
      'missing artifact and invalid ids are explicit; details integrity checked',
      () {
        expect(
          () => open(),
          throwsA(
            isA<AgentCatalogException>().having(
              (e) => e.status,
              'status',
              'unavailable',
            ),
          ),
        );
        build();
        final catalog = open();
        expect(
          () => catalog.show('../pubspec.yaml'),
          throwsA(isA<AgentCatalogException>()),
        );
        expect(
          () => catalog.show('unknown_id'),
          throwsA(
            isA<AgentCatalogException>().having(
              (e) => e.status,
              'status',
              'unavailable',
            ),
          ),
        );
        File(p.join(output, 'entries/ds_button.json')).writeAsStringSync('{}');
        expect(
          () => catalog.show('ds_button'),
          throwsA(isA<AgentCatalogException>()),
        );
        final index = File(p.join(output, 'catalog.json'));
        final data = jsonDecode(index.readAsStringSync());
        data['entries'][0]['detail'] = '../pubspec.yaml';
        index.writeAsStringSync(jsonEncode(data));
        expect(() => open(), throwsA(isA<AgentCatalogException>()));
      },
    );

    test(
      'rejects unrelated output files instead of deleting or replacing them',
      () {
        final unrelated = write(
          '$agentCatalogRelativePath/keep.txt',
          'keep me',
        );
        expect(() => build(), throwsA(isA<AgentCatalogException>()));
        expect(unrelated.readAsStringSync(), 'keep me');
        expect(File(p.join(output, 'catalog.json')).existsSync(), isFalse);
      },
    );

    test('never follows symlinked entries or local catalog ancestors', () {
      if (Platform.isWindows) return;
      build();
      final detail = File(p.join(output, 'entries/ds_button.json'));
      detail.deleteSync();
      Link(detail.path).createSync(p.join(root.path, 'pubspec.yaml'));
      expect(
        () => open().show('ds_button'),
        throwsA(isA<AgentCatalogException>()),
      );
      expect(() => build(), throwsA(isA<AgentCatalogException>()));
      expect(
        File(p.join(root.path, 'pubspec.yaml')).readAsStringSync(),
        'name: ds\n',
      );
      Directory(
        p.join(root.path, '.dart_tool'),
      ).renameSync(p.join(root.path, 'elsewhere'));
      Link(
        p.join(root.path, '.dart_tool'),
      ).createSync(p.join(root.path, 'elsewhere'));
      expect(() => open(), throwsA(isA<AgentCatalogException>()));
      expect(() => build(), throwsA(isA<AgentCatalogException>()));
    });

    test('unknown constructor or unsupported types remain partial', () {
      write('lib/src/widgets/button.dart', '''
@Morphix(auto: false, playground: false)
class DsButton {
  const DsButton.named();
}
@Story(DsButton)
Object namedStory() => const DsButton.named();
''');
      build();
      final detail = open().show('ds_button');
      expect(detail, isNot(contains('constructors')));
      expect(detail['import'], 'package:ds/ds.dart');
    });

    test(
      'safe callbacks and literal defaults; no arbitrary source expression',
      () {
        write('lib/src/widgets/button.dart', '''
enum Variant { one, two }
@Morphix(auto: false, playground: false)
class DsButton {
  const DsButton({required this.callback, this.variant = true ? Variant.one : Variant.two});
  final Future<void> Function() callback;
  final Variant variant;
}
@Story(DsButton)
Object sample() => DsButton(callback: () async {});
''');
        build();
        final constructor =
            (open().show('ds_button')['constructors'] as List).single;
        expect(constructor['usage'], 'DsButton(callback: () async {})');
        expect(
          constructor['parameters'][1],
          isNot(contains('defaultReference')),
        );
        expect(constructor['parameters'][1], isNot(contains('defaultValue')));
      },
    );
  });

  group('public export evidence', () {
    String? resolve(
      Map<String, String> files, {
      String library = 'src/button.dart',
    }) => resolveAgentPublicImport(
      packageName: 'ds',
      className: 'DsButton',
      libraryPath: library,
      readLibrary: (path) => files[path],
    );
    const declaration = 'class DsButton {}';
    test('direct/transitive export and combinators', () {
      expect(
        resolve({
          'ds.dart': "export 'widgets.dart' show DsButton;",
          'widgets.dart': "export 'package:ds/src/button.dart' hide Other;",
          'src/button.dart': declaration,
        }),
        'package:ds/ds.dart',
      );
      expect(
        resolve({
          'ds.dart': "export 'src/button.dart' hide DsButton;",
          'src/button.dart': declaration,
        }),
        isNull,
      );
      expect(
        resolve({
          'ds.dart': "export 'src/button.dart' show Other;",
          'src/button.dart': declaration,
        }),
        isNull,
      );
    });
    test(
      'conditional, competing, string and comment exports never prove public API',
      () {
        for (final barrel in [
          "export 'src/button.dart' if (dart.library.io) 'other.dart';",
          "// export 'src/button.dart';",
          "const example = \"export 'src/button.dart';\";",
          "export 'src/button.dart'; export 'package:unknown/unknown.dart';",
          "export 'src/button.dart'; export 'other.dart';",
          "export 'src/button.dart'; class DsButton {}",
        ]) {
          expect(
            resolve({
              'ds.dart': barrel,
              'src/button.dart': declaration,
              'other.dart': declaration,
            }),
            isNull,
            reason: barrel,
          );
        }
        expect(
          resolve({
            'ds.dart': "export 'src/button.dart';",
            'src/button.dart': 'part of ds; $declaration',
          }),
          isNull,
        );
        expect(
          resolve({'button.dart': declaration}, library: 'button.dart'),
          'package:ds/button.dart',
        );
      },
    );
  });
}
