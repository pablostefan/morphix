import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:dart_mcp/stdio.dart';
import 'package:morphix_mcp/src/catalog_service.dart';
import 'package:morphix_mcp/src/config.dart';
import 'package:morphix_mcp/src/server.dart';
import 'package:morphix_mcp/src/service.dart';

Future<void> main(List<String> args) async {
  final jsonReport = args.contains('report') && args.contains('--json');
  void failure(String message) {
    if (jsonReport) {
      stdout.writeln(
        jsonEncode({
          'status': 'error',
          'warnings': [message],
        }),
      );
    } else {
      stderr.writeln(message);
    }
    exitCode = 1;
  }

  final parser = ArgParser()
    ..addOption('workspace', help: 'Consumer repository root.', defaultsTo: '.')
    ..addOption('repo', help: 'Explicit GitHub owner/name.')
    ..addFlag(
      'catalog',
      help: 'Also enable local catalog tools.',
      negatable: false,
    )
    ..addFlag(
      'local-catalog',
      help: 'Only enable local catalog tools (no GitHub configuration).',
      negatable: false,
    )
    ..addOption('fixtures', help: 'Use only local fixture evidence (no HTTPS).')
    ..addOption(
      'bot-login',
      help: 'Trusted PR-comment author, if CI uses a custom bot.',
    )
    ..addFlag('help', abbr: 'h', negatable: false);
  parser.addCommand(
    'report',
    ArgParser()
      ..addOption('pr', mandatory: true)
      ..addFlag('json', negatable: false),
  );
  try {
    final options = parser.parse(args);
    if (options.flag('help')) {
      stdout.writeln(
        'Read-only Morphix MCP (stdio) or report --pr N [--json].\n${parser.usage}',
      );
      return;
    }
    if (options.rest.isNotEmpty || options.command?.rest.isNotEmpty == true) {
      throw const ContextError('Unexpected arguments.');
    }
    final localCatalog = options.flag('local-catalog');
    final enableCatalog = options.flag('catalog');
    if (localCatalog &&
            (enableCatalog ||
                options.option('repo') != null ||
                options.option('fixtures') != null ||
                options.option('bot-login') != null) ||
        (localCatalog || enableCatalog) && options.command != null) {
      throw const ContextError(
        'Catalog flags are only for MCP; local-only mode cannot be combined with PR options.',
      );
    }
    final workspace = options.option('workspace')!;
    final catalog = localCatalog || enableCatalog
        ? CatalogService(workspace)
        : null;
    if (localCatalog) {
      MorphixCatalogServer(
        stdioChannel(input: _boundedInput(), output: stdout),
        catalog!,
      );
      return;
    }
    final config = await Config.load(
      workspace: workspace,
      repository: options.option('repo'),
      fixtureDir: options.option('fixtures'),
      botLogin: options.option('bot-login'),
    );
    final service = ReviewService(config);
    if (options.command?.name == 'report') {
      final data = await service.call('morphix_impact_report', {
        'pr': options.command!.option('pr'),
      });
      stdout.writeln(
        options.command!.flag('json')
            ? jsonEncode(data)
            : data['markdown'] ?? jsonEncode(data),
      );
      // A partial report is still useful, but must not be mistaken for
      // complete evidence by shell scripts or callers of this command.
      exitCode = switch (data['status']) {
        'ok' => 0,
        'partial' || 'unavailable' => 2,
        _ => 1,
      };
      return;
    }
    MorphixMcpServer(
      stdioChannel(input: _boundedInput(), output: stdout),
      service,
      catalog: catalog,
    );
  } on ContextError catch (error) {
    failure(error.message);
  } on Object {
    // Never put untrusted error details (paths, configuration, tokens) in logs.
    failure('Invalid configuration or unavailable Morphix evidence.');
  }
}

/// MCP uses newline-delimited frames. Limit the incoming frame before the
/// stdio transport buffers an arbitrarily large line.
Stream<List<int>> _boundedInput() async* {
  var lineBytes = 0;
  await for (final chunk in stdin) {
    for (final byte in chunk) {
      if (byte == 10) {
        lineBytes = 0;
      } else if (++lineBytes > 128 * 1024) {
        stderr.writeln('MCP input exceeds frame limit.');
        return;
      }
    }
    yield chunk;
  }
}
