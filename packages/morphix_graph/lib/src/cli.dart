/// Command line of `morphix_graph`. Interface used by
/// `packages/morphix/lib/src/ci/ci_graph.dart`:
///
/// ```text
/// morphix_graph build  --root <pkg> [--include lib]... [--global Name]...
///                      [--sha <sha>] [--sdk <dart sdk>] [--out graph.json]
/// morphix_graph impact --head <graph.json> [--base <graph.json>]
///                      [--changed <path>]... [--changed-from <file>]
///                      [--max-depth 3] [--global Name]... [--out impact.json]
/// ```
///
/// Without `--out` the JSON goes to stdout. Logs go to stderr.
library;

import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';

import 'capture_factories.dart';
import 'extract.dart';
import 'governance_report.dart';
import 'impact.dart';
import 'mocks.dart';
import 'model.dart';

/// Success.
const exitOk = 0;

/// Wrong arguments (sysexits `EX_USAGE`).
const exitUsage = 64;

/// Bad input: missing package, pubspec or `package_config.json`, invalid
/// graph JSON (sysexits `EX_DATAERR`).
const exitInput = 65;

/// Analysis crashed (sysexits `EX_SOFTWARE`).
const exitFailure = 70;

ArgParser _buildParser() => ArgParser()
  ..addOption('root', help: 'Package root (with pubspec.yaml).')
  ..addOption('workspace-root', help: 'Root containing all packages.')
  ..addMultiOption(
    'consumer',
    splitCommas: false,
    help:
        'Consumer package relative to --workspace-root. Repeat for more packages.',
  )
  ..addMultiOption(
    'include',
    defaultsTo: const ['lib'],
    help: 'Folders analyzed, relative to --root.',
  )
  ..addMultiOption(
    'global',
    help: 'Declaration names (or ids) reported as global changes.',
  )
  ..addOption('sha', defaultsTo: '', help: 'Commit stored in the graph.')
  ..addOption('sdk', help: 'Dart SDK path (default: the running SDK).')
  ..addOption('out', help: 'Output file (default: stdout).');

ArgParser _governanceParser() => ArgParser()
  ..addOption('root', mandatory: true)
  ..addOption(
    'policy',
    mandatory: true,
    help: 'JSON from morphix.yaml governance.',
  )
  ..addOption('package-root')
  ..addMultiOption('consumer', splitCommas: false)
  ..addOption('scope', defaultsTo: '')
  ..addOption('label', defaultsTo: 'HEAD')
  ..addOption('base')
  ..addOption('out');

ArgParser _impactParser() => ArgParser()
  ..addOption('head', help: 'Head graph.json.')
  ..addOption('base', help: 'Base graph.json (optional).')
  ..addMultiOption(
    'changed',
    help: 'Changed file, relative to the analyzed package root.',
  )
  ..addOption(
    'changed-from',
    help: 'File with one changed path per line (same rule as --changed).',
  )
  ..addOption('max-depth', defaultsTo: '3')
  ..addMultiOption(
    'global',
    help: 'Extra declaration names (or ids) reported as global changes.',
  )
  ..addOption('out', help: 'Output file (default: stdout).');

ArgParser _captureParser() => ArgParser()
  ..addOption('root', mandatory: true)
  ..addMultiOption('source', splitCommas: false)
  ..addMultiOption('provided')
  ..addMultiOption('manual')
  ..addOption('out');

ArgParser _mocksParser() => ArgParser()
  ..addOption('root', help: 'Package root (with pubspec.yaml).')
  ..addMultiOption('include', defaultsTo: const ['lib'])
  ..addMultiOption('type', help: 'Class to write a fake for (repeatable).')
  ..addOption('sdk', help: 'Dart SDK path (default: the running SDK).')
  ..addOption('out', help: 'Output .dart file (default: stdout).');

String get _usage =>
    'Usage:\n'
    '  morphix_graph build --root <pkg> [options]\n'
    '${_buildParser().usage}\n\n'
    '  morphix_graph governance --root <dir> --policy <json> [options]\n'
    '${_governanceParser().usage}\n\n'
    '  morphix_graph impact --head <graph.json> [options]\n'
    '${_impactParser().usage}\n\n'
    '  morphix_graph capture-factories --root <pkg> --source <file> [options]\n'
    '${_captureParser().usage}\n\n'
    '  morphix_graph mocks --root <pkg> --type <Class> [options]\n'
    '${_mocksParser().usage}';

/// Runs the CLI and returns the exit code.
Future<int> runCli(List<String> args, {IOSink? out, IOSink? err}) async {
  final stdoutSink = out ?? stdout;
  final log = err ?? stderr;
  if (args.isEmpty || args.first == '--help' || args.first == '-h') {
    log.writeln(_usage);
    return args.isEmpty ? exitUsage : exitOk;
  }
  final command = args.first;
  final rest = args.sublist(1);
  try {
    switch (command) {
      case 'build':
        final a = _buildParser().parse(rest);
        final root = a.option('root');
        if (root == null || root.isEmpty) {
          throw const _UsageError('build needs --root.');
        }
        final watch = Stopwatch()..start();
        final graph = await buildGraph(
          rootDir: root,
          workspaceRoot: a.option('workspace-root'),
          consumers: a.multiOption('consumer'),
          include: a.multiOption('include'),
          globals: a.multiOption('global'),
          sha: a.option('sha') ?? '',
          sdkPath: a.option('sdk'),
        );
        log.writeln(
          'morphix_graph: ${graph.nodes.length} nodes, '
          '${graph.edges.length} edges, ${graph.errors} file(s) with errors '
          'in ${watch.elapsedMilliseconds} ms.',
        );
        if (graph.skippedPackages.isNotEmpty) {
          log.writeln(
            'morphix_graph: skipped packages: ${graph.skippedPackages.join(", ")}',
          );
        }
        _write(graph.toJson(), a.option('out'), stdoutSink);
        return exitOk;
      case 'governance':
        final a = _governanceParser().parse(rest);
        final path = a.option('base');
        final output = a.option('out');
        if (path != null &&
            output != null &&
            File(output).existsSync() &&
            FileSystemEntity.identicalSync(path, output)) {
          throw const FormatException(
            'Use different baseline and output files.',
          );
        }
        final policy = jsonDecode(a.option('policy')!);
        final root = Directory(a.option('root')!);
        final consumers = a.multiOption('consumer').toSet().toList()..sort();
        final files = <String>{};
        Graph? graph;
        if (policy is Map && policy['deprecated'] == true) {
          graph = await buildGraph(
            rootDir: a.option('package-root') ?? root.path,
            workspaceRoot: root.path,
            consumers: consumers,
            onResolvedFile: files.add,
          );
        }
        final report = governanceReport(
          root: root,
          policy: policy,
          graph: graph,
          resolvedFiles: files,
          scope: a.option('scope')!,
          label: a.option('label')!,
          base: path == null
              ? null
              : jsonDecode(await _readInput(path)) ??
                    (throw const FormatException('Empty baseline.')),
        );
        _write(report, a.option('out'), stdoutSink);
        return exitOk;
      case 'impact':
        final a = _impactParser().parse(rest);
        final headPath = a.option('head');
        if (headPath == null || headPath.isEmpty) {
          throw const _UsageError('impact needs --head.');
        }
        final maxDepth = int.tryParse(a.option('max-depth') ?? '');
        if (maxDepth == null || maxDepth < 1) {
          throw const _UsageError('--max-depth must be 1 or more.');
        }
        final basePath = a.option('base');
        List<String>? changed;
        final changedFrom = a.option('changed-from');
        if (a.wasParsed('changed') || changedFrom != null) {
          changed = [
            ...a.multiOption('changed'),
            if (changedFrom != null)
              ...(await _readInput(
                changedFrom,
              )).split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty),
          ];
        }
        final result = computeImpact(
          head: await readGraph(headPath),
          base: basePath == null || basePath.isEmpty
              ? null
              : await readGraph(basePath),
          changedFiles: changed,
          maxDepth: maxDepth,
          globals: a.multiOption('global'),
        );
        _write(result.toJson(), a.option('out'), stdoutSink);
        return exitOk;
      case 'capture-factories':
        final a = _captureParser().parse(rest);
        final root = a.option('root')!;
        final source = await generateCaptureFactories(
          rootDir: root,
          sources: a.multiOption('source'),
          provided: a.multiOption('provided'),
          manual: a.multiOption('manual'),
        );
        final output = a.option('out');
        if (output == null) {
          stdoutSink.write(source);
        } else {
          writeCaptureFactories(root, output, source);
        }
        return exitOk;
      case 'mocks':
        final a = _mocksParser().parse(rest);
        final root = a.option('root');
        final types = a.multiOption('type');
        if (root == null || root.isEmpty || types.isEmpty) {
          throw const _UsageError(
            'mocks needs --root and at least one --type.',
          );
        }
        final result = await generateMocks(
          rootDir: root,
          types: types,
          include: a.multiOption('include'),
          sdkPath: a.option('sdk'),
        );
        for (final name in result.missing) {
          log.writeln('morphix_graph: no class named $name in $root.');
        }
        for (final entry in result.unsupported) {
          log.writeln('morphix_graph: $entry is not generated (it throws).');
        }
        final outPath = a.option('out');
        if (outPath == null || outPath.isEmpty) {
          stdoutSink.write(result.source);
        } else {
          File(outPath)
            ..parent.createSync(recursive: true)
            ..writeAsStringSync(result.source);
        }
        return result.missing.isEmpty ? exitOk : exitInput;
      default:
        log.writeln('Unknown command "$command".\n\n$_usage');
        return exitUsage;
    }
  } on ArgParserException catch (e) {
    log.writeln('${e.message}\n\n$_usage');
    return exitUsage;
  } on _UsageError catch (e) {
    log.writeln('morphix_graph: ${e.message}\n\n$_usage');
    return exitUsage;
  } on FormatException catch (e) {
    log.writeln('morphix_graph: invalid input: ${e.message}');
    return exitInput;
  } on GraphInputException catch (e) {
    log.writeln('morphix_graph: ${e.message}');
    return exitInput;
  } on FileSystemException catch (e) {
    log.writeln('morphix_graph: ${e.message} (${e.path})');
    return exitInput;
  } on Object catch (e, st) {
    log.writeln('morphix_graph: analysis failed: $e\n$st');
    return exitFailure;
  }
}

class _UsageError implements Exception {
  const _UsageError(this.message);

  final String message;
}

/// Reads a `graph.json`. Throws [FormatException] when it is not a graph.
Future<Graph> readGraph(String path) async {
  final json = jsonDecode(await _readInput(path));
  if (json is! Map<String, Object?>) {
    throw FormatException('$path is not a graph.json object.');
  }
  return Graph.fromJson(json);
}

Future<String> _readInput(String path) => File(path).readAsString();

void _write(Map<String, Object?> json, String? path, IOSink stdoutSink) {
  final text = '${const JsonEncoder.withIndent('  ').convert(json)}\n';
  if (path == null || path.isEmpty) {
    stdoutSink.write(text);
    return;
  }
  File(path)
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(text);
}
