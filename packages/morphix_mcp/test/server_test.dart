import 'dart:convert';
import 'dart:io';

import 'package:dart_mcp/client.dart';
import 'package:dart_mcp/stdio.dart';
import 'package:morphix_mcp/src/config.dart';

import 'package:morphix_mcp/src/service.dart';
import 'package:test/test.dart';

void main() {
  test('stdio protocol discovery, five tools, resource and prompt', () async {
    final process = await Process.start(Platform.resolvedExecutable, [
      'bin/morphix_mcp.dart',
      '--repo',
      'example/design',
      '--fixtures',
      'test/fixtures',
    ]);
    final stderr = process.stderr.transform(utf8.decoder).join();
    final client = MCPClient(
      Implementation(name: 'fixture-client', version: '1'),
    );
    final connection = client.connectServer(
      stdioChannel(input: process.stdout, output: process.stdin),
    );
    try {
      final init = await connection.initialize(
        InitializeRequest(
          protocolVersion: ProtocolVersion.latestSupported,
          capabilities: client.capabilities,
          clientInfo: client.implementation,
        ),
      );
      expect(init.capabilities.tools, isNotNull);
      expect(init.capabilities.resources, isNotNull);
      expect(init.capabilities.prompts, isNotNull);
      connection.notifyInitialized();
      final tools = await connection.listTools(ListToolsRequest());
      expect(tools.tools.map((t) => t.name), unorderedEquals(toolNames));
      expect(
        tools.tools.every((t) => t.toolAnnotations?.readOnlyHint == true),
        isTrue,
      );
      final summary = await connection.callTool(
        CallToolRequest(name: toolNames[0], arguments: {'pr': 12}),
      );
      expect(summary.isError, isFalse);
      expect(summary.structuredContent?['status'], 'ok');
      expect(summary.structuredContent?['pr'], 12);
      final component = await connection.callTool(
        CallToolRequest(
          name: 'morphix_component',
          arguments: {'pr': 12, 'component': 'ds_button'},
        ),
      );
      expect(component.isError, isFalse);
      expect(component.structuredContent?['codeDiff'], isNotEmpty);
      final dependents = await connection.callTool(
        CallToolRequest(
          name: 'morphix_dependents',
          arguments: {'symbol': 'DsButton'},
        ),
      );
      expect(dependents.isError, isFalse);
      expect(dependents.structuredContent?['dependentCount'], 1);
      final images = await connection.callTool(
        CallToolRequest(
          name: 'morphix_get_images',
          arguments: {
            'pr': 12,
            'component': 'ds_button',
            'story': 'primary',
            'theme': 'dark',
          },
        ),
      );
      expect(images.isError, isFalse);
      expect(object(images.structuredContent?['images']).length, 3);
      final report = await connection.callTool(
        CallToolRequest(name: toolNames[2], arguments: {'pr': '12'}),
      );
      expect(report.isError, isFalse);
      expect(
        report.structuredContent?['markdown'],
        contains('DsCard → DsButton'),
      );
      final read = await connection.readResource(
        ReadResourceRequest(uri: 'morphix://pr/12/impact-report'),
      );
      expect(read.contents.single, isA<TextResourceContents>());
      expect(
        (read.contents.single as TextResourceContents).text,
        report.structuredContent?['markdown'],
      );
      final prompts = await connection.listPrompts(ListPromptsRequest());
      expect(prompts.prompts.single.name, 'review_pr');
      final prompt = await connection.getPrompt(
        GetPromptRequest(name: 'review_pr', arguments: {'pr': '12'}),
      );
      expect(prompt.messages.single.content, isA<TextContent>());
      expect(
        (prompt.messages.single.content as TextContent).text,
        contains('morphix_pr_summary'),
      );
      final invalid = await connection.callTool(
        CallToolRequest(
          name: toolNames[0],
          arguments: {'pr': 'https://evil.test/'},
        ),
      );
      expect(invalid.isError, isTrue);
    } finally {
      await client.shutdown();
      process.kill();
      await process.exitCode;
      expect(await stderr, isEmpty);
    }
  }, timeout: const Timeout(Duration(seconds: 30)));

  test(
    'report CLI matches MCP service data and signals partial evidence',
    () async {
      final service = ReviewService(
        Config(repository: 'example/design', fixtureDir: 'test/fixtures'),
      );
      for (final pr in [12, 14]) {
        final result = await Process.run(Platform.resolvedExecutable, [
          'bin/morphix_mcp.dart',
          '--repo',
          'example/design',
          '--fixtures',
          'test/fixtures',
          'report',
          '--pr',
          '$pr',
          '--json',
        ]);
        expect(result.exitCode, pr == 12 ? 0 : 2);
        expect(result.stderr, isEmpty);
        expect(
          jsonDecode(result.stdout as String),
          await service.call('morphix_impact_report', {'pr': pr}),
        );
      }
      final invalid = await Process.run(Platform.resolvedExecutable, [
        'bin/morphix_mcp.dart',
        '--repo',
        'example/design',
        '--fixtures',
        'test/fixtures',
        'report',
        '--pr',
        '0',
      ]);
      expect(invalid.exitCode, 1);
      expect(invalid.stdout, isEmpty);
      final invalidJson = await Process.run(Platform.resolvedExecutable, [
        'bin/morphix_mcp.dart',
        '--repo',
        'example/design',
        '--fixtures',
        'test/fixtures',
        'report',
        '--pr',
        '0',
        '--json',
      ]);
      expect(invalidJson.exitCode, 1);
      expect(invalidJson.stderr, isEmpty);
      final error = jsonDecode(invalidJson.stdout as String) as Map;
      expect(error['status'], 'error');
      expect(error['warnings'], isNotEmpty);
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );
}
