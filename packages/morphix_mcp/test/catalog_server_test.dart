import 'dart:convert';
import 'dart:io';

import 'package:dart_mcp/client.dart';
import 'package:dart_mcp/stdio.dart';
import 'package:morphix_catalog/morphix_catalog.dart';
import 'package:morphix_mcp/src/catalog_service.dart';
import 'package:morphix_mcp/src/service.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../../morphix_catalog/test/support/catalog_fixture.dart';

Future<void> _withMcp(
  String workspace,
  List<String> args,
  Future<void> Function(ServerConnection connection) action, {
  Map<String, String>? environment,
}) async {
  final process = await Process.start(
    Platform.resolvedExecutable,
    ['bin/morphix_mcp.dart', '--workspace', workspace, ...args],
    environment: {'GITHUB_TOKEN': '', 'GITHUB_REPOSITORY': '', ...?environment},
  );
  final stderr = process.stderr.transform(utf8.decoder).join();
  final client = MCPClient(
    Implementation(name: 'catalog-test-client', version: '1'),
  );
  final connection = client.connectServer(
    stdioChannel(input: process.stdout, output: process.stdin),
  );
  try {
    await connection.initialize(
      InitializeRequest(
        protocolVersion: ProtocolVersion.latestSupported,
        capabilities: client.capabilities,
        clientInfo: client.implementation,
      ),
    );
    connection.notifyInitialized();
    await action(connection);
  } finally {
    await client.shutdown();
    process.kill();
    await process.exitCode;
    expect(await stderr, isEmpty);
  }
}

Future<CallToolResult> _call(
  ServerConnection connection,
  String name,
  AgentJson args,
) async {
  final result = await connection.callTool(
    CallToolRequest(name: name, arguments: args),
  );
  expect(result.content.single, isA<TextContent>());
  expect(
    jsonDecode((result.content.single as TextContent).text),
    result.structuredContent,
  );
  return result;
}

void main() {
  final timeout = Timeout(Duration(seconds: 60));

  test(
    'catalog-only stdio discovers just two tools; schema and fallback text match',
    () async {
      final fixture = CatalogFixture();
      addTearDown(fixture.dispose);

      await _withMcp(fixture.root.path, ['--local-catalog'], (
        connection,
      ) async {
        expect(connection.serverCapabilities.resources, isNull);
        expect(connection.serverCapabilities.prompts, isNull);
        final tools = (await connection.listTools(ListToolsRequest())).tools;
        expect(tools.map((t) => t.name), unorderedEquals(catalogToolNames));
        for (final tool in tools) {
          expect(tool.toolAnnotations?.readOnlyHint, isTrue);
          expect(tool.toolAnnotations?.openWorldHint, isFalse);
        }
        final searchTool = tools.firstWhere(
          (t) => t.name == catalogToolNames[0],
        );
        final detailTool = tools.firstWhere(
          (t) => t.name == catalogToolNames[1],
        );
        final search = await _call(connection, searchTool.name, {
          'query': 'button',
          'kind': 'component',
          'limit': 1,
          'cursor': 1,
        });
        expect(search.isError, isFalse);
        expect(search.structuredContent?['status'], 'ok');
        expect(search.structuredContent?['freshness'], 'verified');
        expect(search.structuredContent?.containsKey('warnings'), isFalse);
        expect(search.structuredContent?.containsKey('diagnostics'), isFalse);
        expect(
          searchTool.outputSchema!.validate(search.structuredContent!),
          isEmpty,
        );
        expect(
          (search.structuredContent?['results'] as List).single['id'],
          'ds_badge',
        );

        final detail = await _call(connection, detailTool.name, {
          'id': 'ds_button',
        });
        expect(detail.structuredContent?['status'], 'partial');
        expect(detail.structuredContent?['freshness'], 'verified');
        expect(detail.isError, isFalse);
        expect(
          detailTool.outputSchema!.validate(detail.structuredContent!),
          isEmpty,
        );
        expect(detail.structuredContent?['diagnostics'], isNotEmpty);

        fixture.write('lib/ds.dart', '// changed');
        final stale = await _call(connection, searchTool.name, {
          'query': 'button',
        });
        expect(stale.isError, isFalse);
        expect(stale.structuredContent?['status'], 'partial');
        expect(stale.structuredContent?['freshness'], 'stale');
        expect(stale.structuredContent?['diagnostics'], isNotEmpty);
        expect(
          searchTool.outputSchema!.validate(stale.structuredContent!),
          isEmpty,
        );

        for (final args in <AgentJson>[
          {'query': '', 'limit': 101},
          {'query': '', 'cursor': -1},
          {'query': '', 'kind': 'token'},
          {'query': '', 'kind': null},
          {'query': 'a' * 513},
          {'query': '', 'workspace': '/etc'},
          {'query': '', 'catalog': '/etc'},
          {'query': 123},
        ]) {
          final bad = await _call(connection, searchTool.name, args);
          expect(bad.isError, isTrue);
          expect(bad.structuredContent?['status'], 'error');
          expect(
            searchTool.outputSchema!.validate(bad.structuredContent!),
            isEmpty,
          );
        }
        final badId = await _call(connection, detailTool.name, {
          'id': '../pubspec.yaml',
        });
        expect(badId.isError, isTrue);
        expect(badId.structuredContent?['status'], 'error');
        final unknown = await _call(connection, detailTool.name, {
          'id': 'unknown',
        });
        expect(unknown.isError, isTrue);
        expect(unknown.structuredContent?['status'], 'unavailable');

        final detailPath = File(
          p.join(fixture.snapshot, 'entries/ds_button.json'),
        );
        detailPath.writeAsStringSync('{}');
        final tampered = await _call(connection, detailTool.name, {
          'id': 'ds_button',
        });
        expect(tampered.isError, isTrue);
        expect(tampered.structuredContent?['status'], 'error');
        expect(
          tampered.structuredContent?['diagnostics'].toString(),
          contains('digest mismatch'),
        );
        detailPath.deleteSync();
        final missing = await _call(connection, detailTool.name, {
          'id': 'ds_button',
        });
        expect(missing.isError, isTrue);
        expect(missing.structuredContent?['status'], 'unavailable');

        Directory(fixture.snapshot).deleteSync(recursive: true);
        final noCatalog = await _call(connection, searchTool.name, {
          'query': '',
        });
        expect(noCatalog.isError, isTrue);
        expect(noCatalog.structuredContent?['status'], 'unavailable');
        expect(
          Directory(fixture.snapshot).existsSync(),
          isFalse,
          reason: 'Queries never build.',
        );
      });
    },
    timeout: timeout,
  );

  test('combined mode keeps the five M1 tools and adds local tools', () async {
    final fixture = CatalogFixture();
    addTearDown(fixture.dispose);
    await _withMcp(
      fixture.root.path,
      ['--catalog', '--repo', 'example/design', '--fixtures', 'test/fixtures'],
      (connection) async {
        final names = (await connection.listTools(
          ListToolsRequest(),
        )).tools.map((t) => t.name);
        expect(names, unorderedEquals([...toolNames, ...catalogToolNames]));
        final summary = await _call(connection, 'morphix_pr_summary', {
          'pr': 12,
        });
        expect(summary.structuredContent?['status'], 'ok');
        final detail = await _call(connection, 'morphix_catalog_get', {
          'id': 'ds_button',
        });
        expect(detail.structuredContent?['status'], 'partial');
      },
    );
  }, timeout: timeout);

  test(
    'workspace resolved once; a later symlink replacement may not redirect tools',
    () async {
      final fixture = CatalogFixture();
      final outside = CatalogFixture();
      addTearDown(fixture.dispose);
      addTearDown(outside.dispose);
      final original = fixture.root.path;
      final moved = '$original-moved';
      await _withMcp(original, ['--local-catalog'], (connection) async {
        final before = await _call(connection, catalogToolNames[0], {
          'query': '',
        });
        expect(before.structuredContent?['status'], 'ok');
        Directory(original).renameSync(moved);
        try {
          Link(original).createSync(outside.root.path);
          final after = await _call(connection, catalogToolNames[0], {
            'query': '',
          });
          expect(after.isError, isTrue);
          expect(after.structuredContent?['status'], 'unavailable');
        } finally {
          final link = Link(original);
          if (link.existsSync()) link.deleteSync();
          Directory(moved).renameSync(original);
        }
      });
    },
    timeout: timeout,
    skip: Platform.isWindows ? 'Requires symlink creation.' : false,
  );

  test(
    'freshness only invokes fixed rev-parse; never status or build',
    () async {
      final revision = 'a' * 40;
      final fixture = CatalogFixture(revision: revision);
      addTearDown(fixture.dispose);
      final bin = Directory(p.join(fixture.root.path, 'bin'))..createSync();
      final trace = File(p.join(fixture.root.path, 'git-trace'));
      fixture.write('bin/git', '''#!/bin/sh
printf '%s\\n' "\$*" >> "\$MORPHIX_TEST_GIT_TRACE"
test "\$*" = "rev-parse --verify HEAD" || exit 1
printf '%s\\n' "$revision"
''');
      final chmod = Process.runSync('chmod', ['+x', p.join(bin.path, 'git')]);
      expect(chmod.exitCode, 0);
      await _withMcp(
        fixture.root.path,
        ['--local-catalog'],
        (connection) async {
          final result = await _call(connection, catalogToolNames[0], {
            'query': '',
          });
          expect(result.structuredContent?['freshness'], 'verified');
          expect(trace.readAsLinesSync(), ['rev-parse --verify HEAD']);
        },
        environment: {
          'MORPHIX_TEST_GIT_TRACE': trace.path,
          'PATH': '${bin.path}:${Platform.environment['PATH'] ?? ''}',
        },
      );
    },
    timeout: timeout,
    skip: Platform.isWindows ? 'Requires POSIX shell.' : false,
  );

  final sdk = Directory('../morphix').absolute;
  final packageConfig = File(
    p.join(sdk.path, '.dart_tool/package_config.json'),
  );
  test(
    'actual SDK CLI builds snapshot; MCP returns identical JSON for search and show',
    () async {
      final fixture = Directory.systemTemp.createTempSync(
        'morphix_cli_mcp_parity_',
      );
      addTearDown(() => fixture.deleteSync(recursive: true));
      void write(String path, String content) =>
          File(p.join(fixture.path, path))
            ..parent.createSync(recursive: true)
            ..writeAsStringSync(content);
      write('morphix.yaml', 'widgets_dirs:\n  - lib\n');
      write('pubspec.yaml', 'name: ds\n');
      write('lib/ds.dart', '''
import 'package:flutter/material.dart';
import 'package:morphix_annotations/morphix_annotations.dart';

@Morphix(tags: ['cta'])
class DsButton extends StatelessWidget {
  const DsButton({required this.label});
  final String label;
  Widget build(BuildContext context) => Text(label);
}

@Morphix(tags: ['secondary'])
class DsBadge extends StatelessWidget {
  const DsBadge({required this.value});
  final String value;
  Widget build(BuildContext context) => Text(value);
}
''');

      Future<AgentJson> cli(List<String> args, {int exitCode = 0}) async {
        final result = await Process.run(Platform.resolvedExecutable, [
          '--packages=${packageConfig.path}',
          p.join(sdk.path, 'bin/morphix.dart'),
          'catalog',
          ...args,
          '--dir',
          fixture.path,
          '--json',
        ], workingDirectory: sdk.path);
        expect(result.exitCode, exitCode, reason: '${result.stderr}');
        expect(result.stderr, isEmpty);
        return jsonDecode(result.stdout as String) as AgentJson;
      }

      expect((await cli(['build']))['count'], 2);
      await _withMcp(fixture.path, ['--local-catalog'], (connection) async {
        Future<void> match(
          String tool,
          AgentJson args,
          List<String> cliArgs, {
          int exitCode = 0,
        }) async {
          final result = await _call(connection, tool, args);
          expect(
            result.structuredContent,
            await cli(cliArgs, exitCode: exitCode),
          );
        }

        await match(
          catalogToolNames[0],
          {'query': 'button', 'kind': 'component', 'limit': 1},
          ['search', 'button', '--kind', 'component', '--limit', '1'],
        );
        await match(
          catalogToolNames[1],
          {'id': 'ds_button'},
          ['show', 'ds_button'],
        );
        await match(
          catalogToolNames[0],
          {'query': '', 'cursor': 1},
          ['search', '', '--cursor', '1'],
        );
        await match(
          catalogToolNames[1],
          {'id': 'unknown'},
          ['show', 'unknown'],
          exitCode: 2,
        );
        await match(
          catalogToolNames[0],
          {'query': '', 'limit': 0},
          ['search', '', '--limit', '0'],
          exitCode: 64,
        );
        File(
          p.join(fixture.path, 'lib/ds.dart'),
        ).writeAsStringSync('// changed');
        await match(
          catalogToolNames[0],
          {'query': 'button'},
          ['search', 'button'],
        );
        await match(
          catalogToolNames[1],
          {'id': 'ds_button'},
          ['show', 'ds_button'],
        );
        File(
          p.join(
            fixture.path,
            agentCatalogRelativePath,
            'entries/ds_button.json',
          ),
        ).writeAsStringSync('{}');
        await match(
          catalogToolNames[1],
          {'id': 'ds_button'},
          ['show', 'ds_button'],
          exitCode: 1,
        );
      });
    },
    timeout: timeout,
    skip: !packageConfig.existsSync()
        ? 'Run flutter pub get in packages/morphix for CLI parity.'
        : false,
  );
}
