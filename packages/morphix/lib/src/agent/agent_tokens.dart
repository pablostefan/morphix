/// `dart run morphix tokens`: the local design-token check, so an agent (or
/// a developer) can check its own change before opening the PR.
///
/// It reuses the CI token check (`ci_tokens.dart`, phase A0.6 of
/// `docs/plans/ai-pr-context.md`): same table, same rules, same messages.
/// The difference is the input. The CI compares Base and Head commits; this
/// command reads the working tree, so the uncommitted edit an agent just
/// made is checked too. Every added or changed line is checked on its own,
/// and files that are new (or passed with `--all`) are checked whole.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../ci/ci_config.dart';
import '../ci/ci_errors.dart';
import '../ci/ci_explain.dart';
import '../ci/ci_process.dart';
import '../ci/ci_tokens.dart';
import '../generator/morphix_generator.dart';

/// Generated Dart files are never checked.
final _generated = RegExp(r'\.(g|freezed|mocks|gr)\.dart$');

/// A file the local check reads: repository-relative [path] and, for a
/// whole-file check, its [text]. Otherwise [diff] holds its changed lines.
class LocalSource {
  const LocalSource.whole(this.path, String this.text) : diff = null;
  const LocalSource.diff(this.path, FileDiff this.diff) : text = null;

  final String path;
  final String? text;
  final FileDiff? diff;
}

/// Splits [text] into one-line blocks, so each line is explained on its own
/// (a whole file is too large to be one block of the explain step).
FileDiff wholeFileDiff(String path, String text) {
  final lines = const LineSplitter().convert(text);
  return FileDiff(
    path: path,
    hunks: [
      DiffHunk(
        oldStart: 0,
        newStart: 1,
        lines: [
          for (var i = 0; i < lines.length; i++) ...[
            DiffLine('+', lines[i], newLine: i + 1),
            DiffLine(' ', '', oldLine: 0, newLine: i + 1),
          ],
        ],
      ),
    ],
  );
}

/// Keeps only the added lines of [diff], each as its own block. What matters
/// locally is the value now in the code, not the value it replaced.
FileDiff addedLinesDiff(FileDiff diff) => FileDiff(
      path: diff.path,
      oldPath: diff.oldPath,
      hunks: [
        for (final h in diff.hunks)
          DiffHunk(
            oldStart: h.oldStart,
            newStart: h.newStart,
            lines: [
              for (final l in h.lines)
                if (l.kind == '+') ...[
                  l,
                  DiffLine(' ', '', oldLine: 0, newLine: l.newLine),
                ],
            ],
          ),
      ],
    );

/// The literals of [sources] checked against [table].
List<TokenFinding> checkLocalSources(
  Iterable<LocalSource> sources,
  TokenTable table, {
  TokenCheckOptions options = const TokenCheckOptions(),
}) {
  final literals = <CodeLiteral>[];
  for (final s in sources) {
    final diff = s.text != null
        ? wholeFileDiff(s.path, s.text!)
        : addedLinesDiff(s.diff!);
    literals.addAll(explainFileDiff(diff).literals);
  }
  return checkTokens(literals, table, options: options);
}

/// The repository root of [dir] (git), or [dir] itself.
String gitRootOf(String dir) =>
    runCapture(
        'git',
        [
          'rev-parse',
          '--show-toplevel',
        ],
        workingDirectory: dir) ??
    dir;

/// [path] relative to [root], with forward slashes; '' for the root itself.
String repoRelative(String root, String path) {
  String physical(String value) {
    final absolute = p.normalize(p.absolute(value));
    var existing = absolute;
    final suffix = <String>[];
    while (FileSystemEntity.typeSync(existing, followLinks: false) ==
        FileSystemEntityType.notFound) {
      final parent = p.dirname(existing);
      if (parent == existing) break;
      suffix.insert(0, p.basename(existing));
      existing = parent;
    }
    try {
      existing = FileSystemEntity.isDirectorySync(existing)
          ? Directory(existing).resolveSymbolicLinksSync()
          : File(existing).resolveSymbolicLinksSync();
    } on FileSystemException {
      // Keep the normalized path when it cannot be resolved.
    }
    return p.normalize(p.joinAll([existing, ...suffix]));
  }

  final r = physical(root);
  final target = physical(path);
  if (p.equals(r, target)) return '';
  if (!p.isWithin(r, target)) return target.replaceAll(r'\', '/');
  return p.relative(target, from: r).replaceAll(r'\', '/');
}

/// The commit local changes are compared with: [explicit], else the
/// merge-base with the default branch (remote first), else null.
String? resolveLocalBase(
  String repoRoot,
  MorphixCiConfig config, {
  String? explicit,
}) {
  String? sha(String ref) => runCapture(
      'git',
      [
        'rev-parse',
        '--verify',
        '--quiet',
        '$ref^{commit}',
      ],
      workingDirectory: repoRoot);
  if (explicit != null && explicit.isNotEmpty) return sha(explicit);
  for (final ref in ['origin/${config.defaultBranch}', config.defaultBranch]) {
    if (sha(ref) == null) continue;
    final mb = runCapture(
        'git',
        [
          'merge-base',
          'HEAD',
          ref,
        ],
        workingDirectory: repoRoot);
    if (mb != null && mb.isNotEmpty) return mb;
  }
  return null;
}

/// Changed Dart files under [pathspecs] (repository-relative) between [base]
/// and the working tree, plus untracked ones. Removed files are left out.
List<LocalSource> localDartChanges(
  String repoRoot,
  String? base,
  List<String> pathspecs, {
  List<String>? errors,
}) {
  final specs = pathspecs.isEmpty ? ['.'] : pathspecs;
  final out = <LocalSource>[];
  final seen = <String>{};
  if (base != null) {
    final text = runCapture(
        'git',
        [
          '-c',
          'core.quotePath=false',
          'diff',
          '--no-color',
          '--no-ext-diff',
          '--unified=0',
          '-M',
          base,
          '--',
          ...specs,
        ],
        workingDirectory: repoRoot);
    if (text == null) {
      errors?.add('Falha ao coletar alterações rastreadas com git diff.');
    }
    for (final d
        in text == null ? const <FileDiff>[] : parseUnifiedDiff(text)) {
      if (!d.path.endsWith('.dart') || _generated.hasMatch(d.path)) continue;
      if (d.change == FileChangeKinds.removed || d.binary) continue;
      if (!seen.add(d.path)) continue;
      out.add(LocalSource.diff(d.path, d));
    }
  }
  final untracked = runCapture(
      'git',
      [
        '-c',
        'core.quotePath=false',
        'ls-files',
        '-z',
        '--others',
        '--exclude-standard',
        '--',
        ...specs,
      ],
      workingDirectory: repoRoot);
  if (untracked == null) {
    errors?.add('Falha ao coletar arquivos novos com git ls-files.');
  }
  for (final path in (untracked ?? '').split('\x00')) {
    if (path.isEmpty || !path.endsWith('.dart') || _generated.hasMatch(path)) {
      continue;
    }
    if (!seen.add(path)) continue;
    final f = File('$repoRoot/$path');
    if (!f.existsSync()) continue;
    try {
      out.add(LocalSource.whole(path, f.readAsStringSync()));
    } on FileSystemException {
      errors?.add('Falha ao ler arquivo novo: $path.');
      continue;
    }
  }
  out.sort((a, b) => a.path.compareTo(b.path));
  return out;
}

/// Every Dart file of [paths] (files or folders, repository-relative), whole.
List<LocalSource> wholeDartFiles(String repoRoot, List<String> paths,
    {List<String>? errors}) {
  final out = <LocalSource>[];
  final seen = <String>{};
  void add(File f) {
    final rel = repoRelative(repoRoot, f.path);
    if (!rel.endsWith('.dart') || _generated.hasMatch(rel)) return;
    if (!seen.add(rel)) return;
    try {
      out.add(LocalSource.whole(rel, f.readAsStringSync()));
    } on FileSystemException {
      errors?.add('Falha ao ler arquivo: $rel.');
      return;
    }
  }

  for (final p in paths) {
    final abs = '$repoRoot/$p';
    if (FileSystemEntity.isDirectorySync(abs)) {
      for (final f in Directory(
        abs,
      ).listSync(recursive: true, followLinks: false).whereType<File>()) {
        add(f);
      }
    } else if (File(abs).existsSync()) {
      add(File(abs));
    }
  }
  out.sort((a, b) => a.path.compareTo(b.path));
  return out;
}

/// What `tokens check` found.
class LocalTokenReport {
  const LocalTokenReport({
    required this.base,
    required this.files,
    required this.tokenCount,
    required this.findings,
    this.notes = const [],
    this.errors = const [],
    this.hasLines = true,
  });

  /// Commit the change was compared with; null for a whole-file check.
  final String? base;

  /// Files checked (repository-relative).
  final List<String> files;
  final int tokenCount;
  final List<TokenFinding> findings;
  final List<String> notes;
  final List<String> errors;
  final bool hasLines;

  String get status => errors.isNotEmpty
      ? 'incomplete'
      : !hasLines
          ? 'no_changes'
          : tokenCount == 0
              ? 'no_tokens'
              : findings.isEmpty
                  ? 'ok'
                  : 'findings';

  Map<String, Object?> toJson() => {
        'status': status,
        if (base != null) 'base': base,
        'files': files,
        'tokens': tokenCount,
        'findings': [for (final f in findings) f.toJson()],
        if (notes.isNotEmpty) 'notes': notes,
        if (errors.isNotEmpty) 'errors': errors,
      };

  String toText() {
    final out = StringBuffer();
    if (errors.isNotEmpty) {
      out.writeln('Verificação incompleta:');
      for (final error in errors) {
        out.writeln('  $error');
      }
    } else if (!hasLines) {
      out.writeln('Nenhuma linha Dart adicionada para conferir.');
    } else if (tokenCount == 0) {
      out.writeln(
        'Nenhum token do design system encontrado; nada para comparar. '
        'Veja ai.token_check.classes no morphix.yaml.',
      );
    } else if (files.isEmpty) {
      out.writeln('Nenhum arquivo Dart alterado para conferir.');
    } else if (findings.isEmpty) {
      out.writeln(
        'Tokens OK: ${files.length} arquivo(s) conferido(s) contra '
        '$tokenCount token(s).',
      );
    } else {
      out.writeln(
        '${findings.length} valor(es) fora do design system em '
        '${files.length} arquivo(s):',
      );
      for (final f in findings) {
        out.writeln('  ${f.file}:${f.line}  ${f.message}');
      }
    }
    for (final n in notes) {
      out.writeln('Nota: $n');
    }
    return out.toString();
  }
}

/// The token table of the package Morphix runs in.
TokenTable loadLocalTokenTable(String repoRoot, MorphixCiConfig config) =>
    loadTokenTable(
      repoRoot: repoRoot,
      packageDir: repoRelative(repoRoot, config.commandDir),
      classCategories: config.ai.tokenCheck.classes,
    );

/// Runs the check. [paths] are files or folders relative to the current
/// directory; empty means the package Morphix runs in. Use [all] to check
/// whole files. A missing comparison base makes the result incomplete.
LocalTokenReport runLocalTokenCheck({
  required MorphixCiConfig config,
  List<String> paths = const [],
  String? base,
  bool all = false,
  bool withBase = true,
}) {
  final repoRoot = gitRootOf(config.rootDir);
  final table = loadLocalTokenTable(repoRoot, config);
  final notes = <String>[];
  final errors = <String>[];
  final specs = paths.isEmpty
      ? [repoRelative(repoRoot, config.commandDir)]
          .map((p) => p.isEmpty ? '.' : p)
          .toList()
      : [for (final p in paths) repoRelative(repoRoot, p)];
  for (final spec in specs) {
    if (p.isAbsolute(spec) || spec == '..' || spec.startsWith('../')) {
      errors.add('Caminho fora do repositório: $spec.');
    }
  }
  String? baseSha;
  List<LocalSource> sources;
  if (errors.isNotEmpty) {
    sources = [];
  } else if (all) {
    sources = wholeDartFiles(repoRoot, specs, errors: errors);
  } else {
    baseSha = withBase
        ? resolveLocalBase(repoRoot, config, explicit: base)
        : runCapture('git', ['rev-parse', '--verify', 'HEAD'],
            workingDirectory: repoRoot);
    if (baseSha == null) {
      if (base != null) {
        throw MorphixCiError.of(
          MorphixCiCode.configInvalid,
          detail: 'Commit base "$base" nao encontrado.',
        );
      }
      errors.add(
        'Sem commit base (branch ${config.defaultBranch} nao encontrada); '
        'conferindo apenas arquivos novos. Use --base <ref> ou --all.',
      );
    }
    sources = localDartChanges(repoRoot, baseSha, specs, errors: errors);
  }
  final findings = checkLocalSources(
    sources,
    table,
    options: TokenCheckOptions(
      colorDistance: config.ai.tokenCheck.colorDistance,
    ),
  );
  return LocalTokenReport(
    base: baseSha,
    files: [
      for (final s in sources)
        if (!table.files.contains(s.path)) s.path,
    ],
    tokenCount: table.tokens.length,
    findings: findings,
    notes: notes,
    errors: errors,
    hasLines: sources.any(
      (source) => source.text != null
          ? source.text!.isNotEmpty
          : source.diff!.hunks.any((h) => h.lines.any((l) => l.kind == '+')),
    ),
  );
}

/// The config of the repository that holds [dir].
MorphixCiConfig localConfigFor(String dir) {
  final root = findMorphixRepoRoot(dir);
  final file = File('$root/morphix.yaml');
  return file.existsSync()
      ? MorphixCiConfig.load(file.path)
      : MorphixCiConfig(rootDir: root);
}

const _tokensUsage = '''
Uso:
  dart run morphix tokens list [--dir <caminho>] [--category <nome>] [--json]
  dart run morphix tokens check [arquivos ou pastas...] [--base <ref>] [--all]
                                [--dir <caminho>] [--json] [--fail-on-findings]''';

/// Entry point of `dart run morphix tokens`.
int runAgentTokensCommand(List<String> args) {
  if (args.isEmpty || args.first == '--help' || args.first == '-h') {
    stdout.writeln(_tokensUsage);
    return args.isEmpty ? 64 : 0;
  }
  final sub = args.first;
  final rest = args.sublist(1);
  var json = false;
  var all = false;
  var failOnFindings = false;
  String? dir;
  String? base;
  String? category;
  final paths = <String>[];
  for (var i = 0; i < rest.length; i++) {
    final a = rest[i];
    String? value() =>
        i + 1 < rest.length && !rest[i + 1].startsWith('--') ? rest[++i] : null;
    switch (a) {
      case '--json':
        json = true;
      case '--all' when sub == 'check':
        all = true;
      case '--fail-on-findings' when sub == 'check':
        failOnFindings = true;
      case '--dir':
        dir = value();
        if (dir == null) return _usageError('--dir precisa de um caminho.');
      case '--base' when sub == 'check':
        base = value();
        if (base == null) return _usageError('--base precisa de uma ref.');
      case '--category' when sub == 'list':
        category = value();
        if (category == null) {
          return _usageError('--category precisa de um nome.');
        }
      default:
        if (a.startsWith('--') || sub != 'check') {
          return _usageError('Argumento desconhecido para tokens $sub: "$a".');
        }
        paths.add(a);
    }
  }
  try {
    final config = localConfigFor(dir ?? Directory.current.path);
    switch (sub) {
      case 'list':
        final repoRoot = gitRootOf(config.rootDir);
        final table = loadLocalTokenTable(repoRoot, config);
        final tokens = [
          for (final t in table.tokens)
            if (category == null || t.category == category) t,
        ];
        if (json) {
          stdout.writeln(
            const JsonEncoder.withIndent('  ').convert({
              'tokens': [
                for (final t in tokens)
                  {
                    'ref': t.ref,
                    'category': t.category,
                    'value': t.valueText,
                    'file': t.file,
                    if (t.line != null) 'line': t.line,
                  },
              ],
            }),
          );
        } else if (tokens.isEmpty) {
          stdout.writeln('Nenhum token encontrado.');
        } else {
          var last = '';
          for (final t in tokens) {
            if (t.category != last) {
              stdout.writeln('${t.category}:');
              last = t.category;
            }
            stdout.writeln(
              '  ${t.ref} = ${t.valueText}  (${t.file}'
              '${t.line == null ? '' : ':${t.line}'})',
            );
          }
        }
        return 0;
      case 'check':
        final report = runLocalTokenCheck(
          config: config,
          paths: paths,
          base: base,
          all: all,
        );
        if (json) {
          stdout.writeln(
            const JsonEncoder.withIndent('  ').convert(report.toJson()),
          );
        } else {
          stdout.write(report.toText());
        }
        return report.errors.isNotEmpty ||
                (failOnFindings && report.findings.isNotEmpty)
            ? 1
            : 0;
      default:
        return _usageError('Subcomando desconhecido: "$sub".');
    }
  } on MorphixCiError catch (e) {
    stderr.writeln('Erro: ${e.message}');
    return 1;
  } on MorphixGeneratorException catch (e) {
    stderr.writeln('Erro: ${e.message}');
    return 1;
  }
}

int _usageError(String message) {
  stderr.writeln(message);
  stderr.writeln(_tokensUsage);
  return 64;
}
