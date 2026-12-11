import 'dart:convert';
import 'dart:io';

import '../generator/morphix_generator.dart';

/// The MCP executable owns PR evidence and report rendering; keep its
/// dependencies isolated from Flutter consumers. Do not start a server or
/// resolve packages in the consumer's workspace.
Future<int> runAgentReportCommand(List<String> args) async {
  final jsonOutput = args.contains('--json');
  final flags = <String, String>{};
  var jsonSeen = false;
  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    if (arg == '--json' && !jsonSeen) {
      jsonSeen = true;
    } else if (const {'--pr', '--dir'}.contains(arg) &&
        !flags.containsKey(arg) &&
        i + 1 < args.length &&
        !args[i + 1].startsWith('--')) {
      flags[arg] = args[++i];
    } else {
      return _failure(
        jsonOutput,
        'Use report --pr <number> [--dir <path>] [--json].',
        64,
      );
    }
  }
  final pr = flags['--pr'];
  if (pr == null || pr.isEmpty) {
    return _failure(jsonOutput, 'Missing --pr.', 64);
  }
  try {
    final input = flags['--dir'] ?? Directory.current.path;
    if (!Directory(input).existsSync()) {
      return _failure(jsonOutput, 'Workspace unavailable.', 2);
    }
    final root = findMorphixRepoRoot(input);
    final executable = Platform.environment['MORPHIX_MCP_EXECUTABLE'];
    final process = await Process.run(
      executable == null || executable.isEmpty ? 'morphix-mcp' : executable,
      ['--workspace', root, 'report', '--pr', pr, '--json'],
      workingDirectory: root,
      runInShell: false,
    );
    final data = jsonDecode(process.stdout as String);
    if (data is! Map<String, dynamic> || data['status'] is! String) {
      return _failure(jsonOutput, 'Invalid Morphix MCP report.', 1);
    }
    final status = data['status'];
    final markdown = data['markdown'];
    final hasReport = status == 'ok' || status == 'partial';
    if ((status == 'ok' && process.exitCode != 0) ||
        (status != 'ok' && process.exitCode == 0) ||
        (hasReport && markdown is! String)) {
      return _failure(jsonOutput, 'Inconsistent Morphix MCP report.', 1);
    }
    if (hasReport && markdown is String) {
      // Write only a local report, not a CI artifact or GitHub comment.
      final path = '$root/impact-report.md';
      final type = FileSystemEntity.typeSync(path, followLinks: false);
      if (type != FileSystemEntityType.notFound &&
          type != FileSystemEntityType.file) {
        return _failure(
          jsonOutput,
          'Refusing non-regular impact-report.md.',
          1,
        );
      }
      final staging = Directory(root).createTempSync('.morphix-report-');
      try {
        final file = File('${staging.path}/report.md');
        file.writeAsStringSync(markdown, flush: true);
        file.renameSync(path);
      } finally {
        staging.deleteSync(recursive: true);
      }
    }
    if (jsonOutput) {
      stdout.writeln(jsonEncode(data));
    } else if (markdown is String) {
      stdout.writeln(markdown);
    } else {
      stderr.writeln('Morphix PR report unavailable: $status.');
    }
    return process.exitCode;
  } on ProcessException {
    return _failure(
      jsonOutput,
      'Install morphix-mcp or set MORPHIX_MCP_EXECUTABLE to its absolute path.',
      2,
    );
  } on FormatException {
    return _failure(jsonOutput, 'Invalid Morphix MCP response.', 1);
  } on FileSystemException {
    return _failure(jsonOutput, 'Could not write impact-report.md.', 1);
  }
}

int _failure(bool jsonOutput, String message, int code) {
  if (jsonOutput) {
    stdout.writeln(
      jsonEncode({
        'status': code == 2 ? 'unavailable' : 'error',
        'warnings': [message],
      }),
    );
  } else {
    stderr.writeln(message);
  }
  return code;
}
