import 'dart:io';

import 'ci_errors.dart';

/// Logs a step header the way each CI groups output.
void logStep(String title) {
  stdout.writeln('\n==> $title');
}

void logInfo(String message) => stdout.writeln('    $message');

void logWarn(String message) => stderr.writeln('warning: $message');

final _hiddenFromChildren = <String>{};

/// Environment variables (like the AI provider key) that child processes
/// (`flutter build`, `git`, the diff runner) must not see: they run code of
/// the pull request. They are passed to children as empty strings.
void hideFromChildProcesses(String name) {
  if (name.isNotEmpty) _hiddenFromChildren.add(name);
}

/// [environment] with the variables of [hideFromChildProcesses] blanked.
Map<String, String>? childProcessEnvironment(Map<String, String>? environment) {
  if (_hiddenFromChildren.isEmpty) return environment;
  return {...?environment, for (final n in _hiddenFromChildren) n: ''};
}

/// Runs [executable] streaming its output. Throws [MorphixCiError] with
/// [failCode] when it exits with a non-zero code, or when it runs longer
/// than [timeout] (the process is killed).
Future<void> runStreaming(
  String executable,
  List<String> args, {
  String? workingDirectory,
  Map<String, String>? environment,
  MorphixCiCode failCode = MorphixCiCode.buildFailed,
  String? redact,
  Duration? timeout,
}) async {
  final shown = [executable, ...args].join(' ');
  logInfo(
    redact == null ? '\$ $shown' : '\$ ${shown.replaceAll(redact, '***')}',
  );
  final Process process;
  try {
    process = await Process.start(
      executable,
      args,
      workingDirectory: workingDirectory,
      environment: childProcessEnvironment(environment),
      mode: ProcessStartMode.inheritStdio,
      runInShell: Platform.isWindows,
    );
  } on ProcessException {
    throw MorphixCiError.of(
      MorphixCiCode.toolMissing,
      detail: '"$executable" is not installed or not on PATH.',
    );
  }
  final int code;
  if (timeout == null) {
    code = await process.exitCode;
  } else {
    final exited = await process.exitCode
        .then<int?>((c) => c)
        .timeout(timeout, onTimeout: () => null);
    if (exited == null) {
      process.kill(ProcessSignal.sigkill);
      throw MorphixCiError.of(
        failCode,
        detail:
            '"$executable ${args.isEmpty ? '' : args.first}" timed out after '
            '${timeout.inSeconds} s.',
      );
    }
    code = exited;
  }
  if (code != 0) {
    throw MorphixCiError.of(
      failCode,
      detail:
          '"$executable ${args.isEmpty ? '' : args.first}" exited with $code.',
    );
  }
}

/// Runs [executable] and returns trimmed stdout, or null on failure.
String? runCapture(
  String executable,
  List<String> args, {
  String? workingDirectory,
  Map<String, String>? environment,
}) {
  try {
    final r = Process.runSync(
      executable,
      args,
      workingDirectory: workingDirectory,
      environment: childProcessEnvironment(environment),
      runInShell: Platform.isWindows,
    );
    if (r.exitCode != 0) return null;
    return (r.stdout as String).trim();
  } on ProcessException {
    return null;
  }
}

/// Runs [executable] and returns trimmed stdout, throwing instead of treating
/// a failed query as an empty result.
String runCaptureRequired(
  String executable,
  List<String> args, {
  MorphixCiCode failCode = MorphixCiCode.buildFailed,
  String? workingDirectory,
  Map<String, String>? environment,
}) {
  final ProcessResult result;
  try {
    result = Process.runSync(
      executable,
      args,
      workingDirectory: workingDirectory,
      environment: childProcessEnvironment(environment),
      runInShell: Platform.isWindows,
    );
  } on ProcessException {
    throw MorphixCiError.of(
      MorphixCiCode.toolMissing,
      detail: '"$executable" is not installed or not on PATH.',
    );
  }
  if (result.exitCode != 0) {
    throw MorphixCiError.of(
      failCode,
      detail:
          '"$executable ${args.isEmpty ? '' : args.first}" exited with '
          '${result.exitCode}.',
    );
  }
  return (result.stdout as String).trim();
}

bool commandExists(String executable) {
  final probe = Platform.isWindows ? 'where' : 'which';
  return runCapture(probe, [executable]) != null;
}

void requireCommand(String executable, {String why = ''}) {
  if (!commandExists(executable)) {
    throw MorphixCiError.of(
      MorphixCiCode.toolMissing,
      detail: '"$executable" is not installed${why.isEmpty ? '' : ' ($why)'}.',
    );
  }
}

/// Copies the contents of [from] into [to], creating [to].
void copyDirectory(Directory from, Directory to) {
  to.createSync(recursive: true);
  for (final entity in from.listSync(recursive: false, followLinks: false)) {
    final name = entity.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
    if (entity is Directory) {
      copyDirectory(entity, Directory('${to.path}/$name'));
    } else if (entity is File) {
      entity.copySync('${to.path}/$name');
    }
  }
}

void deleteIfExists(String path) {
  final dir = Directory(path);
  if (dir.existsSync()) dir.deleteSync(recursive: true);
  final file = File(path);
  if (file.existsSync()) file.deleteSync();
}
