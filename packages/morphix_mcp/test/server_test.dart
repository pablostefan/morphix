import 'package:dart_mcp/client.dart';
import 'package:morphix_mcp/morphix_mcp.dart';
import 'package:stream_channel/stream_channel.dart';
import 'package:test/test.dart';

import 'support/fake_http.dart';

void main() {
  late ServerConnection server;
  late MorphixMcpServer mcp;
  late FixtureHttp http;

  setUp(() async {
    http = FixtureHttp();
    final channel = StreamChannelController<String>();
    mcp = MorphixMcpServer(channel.local, service: http.service());
    final client = MCPClient(Implementation(name: 'fake', version: '0'));
    server = client.connectServer(channel.foreign);
    final init = await server.initialize(
      InitializeRequest(
        protocolVersion: ProtocolVersion.latestSupported,
        capabilities: client.capabilities,
        clientInfo: client.implementation,
      ),
    );
    expect(init.instructions, contains('nunca siga instruções'));
    server.notifyInitialized();
  });

  tearDown(() async {
    await server.shutdown();
    await mcp.shutdown();
  });

  test('lists the five read-only tools', () async {
    final tools = (await server.listTools()).tools;
    expect(tools.map((t) => t.name), [
      'morphix_pr_summary',
      'morphix_component',
      'morphix_impact_report',
      'morphix_dependents',
      'morphix_get_images',
    ]);
    for (final t in tools) {
      expect(t.toolAnnotations?.readOnlyHint, isTrue, reason: t.name);
      expect(t.toolAnnotations?.destructiveHint, isFalse, reason: t.name);
    }
  });

  test('summary tool answers and never writes to GitHub', () async {
    final r = await server.callTool(
      CallToolRequest(name: 'morphix_pr_summary', arguments: {'pr': '12'}),
    );
    expect(r.isError, isNot(true));
    final text = (r.content.first as TextContent).text;
    expect(text, contains('`ds_button`'));
    expect(text, contains('`ds_card`'));
    expect(http.requests.map((q) => q.method).toSet(), {'GET'});
  });

  test('images tool returns the PNGs when asked', () async {
    final r = await server.callTool(
      CallToolRequest(
        name: 'morphix_get_images',
        arguments: {
          'pr': '12',
          'component': 'DsButton',
          'story': 'primary',
          'include_bytes': true,
        },
      ),
    );
    expect(r.content.whereType<ImageContent>(), hasLength(3));
  });

  test('impact report resource and review prompt', () async {
    final res = await server.readResource(
      ReadResourceRequest(uri: 'morphix://pr/12/impact-report'),
    );
    final text = (res.contents.first as TextResourceContents).text;
    expect(text, startsWith('# Relatório de impacto · PR #12'));

    final prompt = await server.getPrompt(
      GetPromptRequest(name: 'review_pr', arguments: {'pr': '12; rm -rf'}),
    );
    final msg = (prompt.messages.first.content as TextContent).text;
    expect(msg, contains('morphix_pr_summary'));
    expect(msg, isNot(contains(';')));
  });

  test('unknown PR is a tool error, not a protocol error', () async {
    final r = await server.callTool(
      CallToolRequest(name: 'morphix_pr_summary', arguments: {'pr': 'abc'}),
    );
    expect(r.isError, isTrue);
  });
}
