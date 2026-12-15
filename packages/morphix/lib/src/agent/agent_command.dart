import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../ci/ci_errors.dart';
import '../generator/morphix_generator.dart';
import 'agent_catalog.dart';

/// Machine-first, single-JSON stdout for both success and failure. Catalog
/// build is explicit; search and show never build or execute a widget.
int runAgentCatalogCommand(List<String> args) {
  final jsonOutput = args.contains('--json');
  AgentJson response;
  var code = 0;
  try {
    if (args.isEmpty ||
        !const {'build', 'search', 'show'}.contains(args.first)) {
      throw const _UsageError('Use catalog build, search or show.');
    }
    final action = args.first;
    final allowed = {
      '--dir',
      if (action == 'build') ...{'--output', '--graph-file'},
      if (action != 'build') '--catalog',
      if (action == 'search') ...{'--kind', '--limit', '--cursor'},
    };
    final flags = <String, String>{};
    final positionals = <String>[];
    var jsonSeen = false;
    for (var i = 1; i < args.length; i++) {
      final arg = args[i];
      if (arg == '--json') {
        if (jsonSeen) throw const _UsageError('Duplicate --json flag.');
        jsonSeen = true;
      } else if (allowed.contains(arg)) {
        if (flags.containsKey(arg) ||
            i + 1 >= args.length ||
            args[i + 1].startsWith('--')) {
          throw const _UsageError('Missing or duplicate catalog option.');
        }
        flags[arg] = args[++i];
      } else if (arg.startsWith('-')) {
        throw const _UsageError('Unknown catalog option.');
      } else {
        positionals.add(arg);
      }
    }
    if (positionals.length != (action == 'build' ? 0 : 1)) {
      throw const _UsageError(
        'Expected one query or entry id for search/show.',
      );
    }
    final requestedDir = flags['--dir'] ?? Directory.current.path;
    if (!Directory(requestedDir).existsSync()) {
      throw const AgentCatalogException(
        'Repository directory unavailable.',
        status: 'unavailable',
      );
    }
    final root = findMorphixRepoRoot(requestedDir);
    if (action == 'build') {
      if (flags.containsKey('--graph-file') && flags.containsKey('--output')) {
        throw const _UsageError(
          '--graph-file is local only and cannot be combined with --output.',
        );
      }
      final output = flags['--output'] ?? agentCatalogRelativePath;
      response = buildAgentCatalog(
        rootDir: root,
        output: output,
        graphFile: flags['--graph-file'],
        localMetadata: flags['--output'] == null,
      );
    } else {
      final limit = int.tryParse(flags['--limit'] ?? '10');
      final cursor = int.tryParse(flags['--cursor'] ?? '0');
      final kind = flags['--kind'];
      if (action == 'search' &&
          (limit == null ||
              limit < 1 ||
              limit > maxCatalogSearchLimit ||
              cursor == null ||
              cursor < 0 ||
              (kind != null &&
                  !const {'component', 'preview'}.contains(kind)))) {
        throw const _UsageError('Invalid --kind, --limit or --cursor.');
      }
      final requestedCatalog = flags['--catalog'];
      final directory = requestedCatalog == null
          ? p.join(root, agentCatalogRelativePath)
          : p.isAbsolute(requestedCatalog)
          ? requestedCatalog
          : p.join(root, requestedCatalog);
      final catalog = AgentCatalog.open(
        directory,
        localRoot: requestedCatalog == null ? root : null,
      );
      response = action == 'search'
          ? catalog.search(
              positionals.single,
              kind: kind,
              limit: limit!,
              cursor: cursor!,
            )
          : catalog.show(positionals.single);
    }
  } on _UsageError catch (error) {
    code = 64;
    response = _failure('error', error.message);
  } on AgentCatalogException catch (error) {
    code = error.status == 'unavailable' ? 2 : 1;
    response = _failure(error.status, error.message);
  } on MorphixCiError {
    code = 1;
    response = _failure('error', 'Invalid morphix.yaml; use morphix doctor.');
  } on MorphixGeneratorException {
    code = 1;
    response = _failure(
      'error',
      'Invalid catalog annotations; use morphix doctor.',
    );
  } on FormatException {
    code = 1;
    response = _failure('error', 'Malformed catalog JSON or source text.');
  } on FileSystemException {
    code = 1;
    response = _failure('error', 'Could not read or write catalog artifacts.');
  } catch (_) {
    code = 1;
    response = _failure('error', 'Could not process catalog data.');
  }

  if (jsonOutput) {
    stdout.writeln(const JsonEncoder.withIndent('  ').convert(response));
  } else if (code != 0) {
    stderr.writeln((response['diagnostics'] as List).join('\n'));
  } else {
    // Human-readable JSON uses exactly the same fields; no second contract.
    stdout.writeln(const JsonEncoder.withIndent('  ').convert(response));
  }
  return code;
}

AgentJson _failure(String status, String message) => {
  'schemaVersion': agentCatalogSchemaVersion,
  'status': status,
  'diagnostics': [message],
};

class _UsageError implements Exception {
  const _UsageError(this.message);
  final String message;
}
