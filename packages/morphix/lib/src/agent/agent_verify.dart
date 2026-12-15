/// `dart run morphix verify`: checks a change before the PR exists, so an
/// agent can confirm its own work (docs/plans/ai-plugin.md, item 1).
///
/// Three checks, all local and without AI:
/// - tokens: the values the change wrote, against the design system
///   (`agent_tokens.dart`);
/// - accessibility: findings of the Head stories that Base did not have;
/// - layout in text: each story's semantics tree in Base and Head compared
///   by `package:morphix_catalog/layout_diff.dart` ("altura 48 → 56,
///   provável quebra em mais linhas").
///
/// Head is the working tree (uncommitted edits included); Base is the
/// merge-base with the default branch, built in a temporary git worktree.
library;

import 'dart:convert';
import 'dart:io';

import 'package:morphix_catalog/layout_diff.dart';

import '../a11y/a11y_rules.dart';
import '../a11y/a11y_runner.dart';
import '../ci/ci_build.dart';
import '../ci/ci_config.dart';
import '../ci/ci_errors.dart';
import '../generator/morphix_generator.dart';
import '../generator/morphix_hidden_catalog.dart';
import 'agent_tokens.dart';

/// Text scale the layout is compared at. One scale keeps `verify` quick;
/// `dart run morphix a11y` reads the larger ones.
const verifyTextScales = [1.0];

/// One story compared.
class VerifyStory {
  const VerifyStory({
    required this.component,
    required this.story,
    required this.textScale,
    this.layout,
    this.newFindings = const [],
    this.isNew = false,
    this.isRemoved = false,
    this.findingsCompared = true,
    this.baseError,
    this.error,
  });

  final String component;
  final String story;
  final double textScale;

  /// Null when there is no Base to compare with.
  final LayoutDiff? layout;

  /// Head findings whose kind and message Base did not have.
  final List<A11yFinding> newFindings;

  /// The story does not exist in Base.
  final bool isNew;
  final bool isRemoved;
  final bool findingsCompared;
  final String? baseError;
  final String? error;

  bool get hasLayoutChange => layout != null && !layout!.isEmpty;
  bool get hasProblem => newFindings.isNotEmpty || error != null;

  Map<String, Object?> toJson() => {
        'component': component,
        'story': story,
        'textScale': textScale,
        if (isNew) 'new': true,
        if (isRemoved) 'removed': true,
        if (!findingsCompared) 'findingsCompared': false,
        if (baseError != null) 'baseError': baseError,
        if (error != null) 'error': error,
        if (layout != null) ...{
          'layout': layout!.toJson(),
          'layoutText': describeLayoutDiff(layout!),
        },
        if (findingsCompared)
          'newFindings': [for (final f in newFindings) f.toJson()]
        else
          'localFindings': [for (final f in newFindings) f.toJson()],
      };
}

/// What `verify` found.
class VerifyReport {
  const VerifyReport({
    required this.components,
    required this.stories,
    this.base,
    this.tokens,
    this.notes = const [],
    this.comparisonRequested = true,
    this.comparisonAvailable = false,
  });

  final String? base;
  final List<String> components;
  final List<VerifyStory> stories;
  final LocalTokenReport? tokens;
  final List<String> notes;
  final bool comparisonRequested;
  final bool comparisonAvailable;

  int get tokenFindings => tokens?.findings.length ?? 0;

  /// Missing evidence takes precedence over findings and layout changes.
  String get status {
    if (stories.isEmpty ||
        (comparisonRequested && !comparisonAvailable) ||
        stories.any((s) => s.baseError != null) ||
        tokens?.status == 'incomplete') {
      return 'incomplete';
    }
    if (tokenFindings > 0 || stories.any((s) => s.hasProblem)) {
      return 'problems';
    }
    if (stories.any((s) => s.hasLayoutChange || s.isNew || s.isRemoved)) {
      return 'changed';
    }
    return 'ok';
  }

  Map<String, Object?> toJson() => {
        'status': status,
        'comparisonRequested': comparisonRequested,
        if (base != null) 'base': base,
        'components': components,
        'stories': [for (final s in stories) s.toJson()],
        if (tokens != null) 'tokens': tokens!.toJson(),
        if (notes.isNotEmpty) 'notes': notes,
      };

  String toText() {
    final out = StringBuffer();
    out.writeln(switch (status) {
      'problems' => 'Verificacao: ha problemas para corrigir.',
      'incomplete' =>
        'Verificacao incompleta: comparacao ou coleta indisponivel.',
      'changed' => 'Verificacao: sem problemas; o layout mudou '
          '(confirme se era a intencao).',
      _ when !comparisonRequested =>
        'Verificacao local: sem problemas encontrados; layout nao comparado.',
      _ => 'Verificacao: OK, nada mudou no layout e nenhum problema novo.',
    });
    if (components.isNotEmpty) {
      out.writeln('Componentes: ${components.join(', ')}');
    }
    final t = tokens;
    if (t != null && (t.errors.isNotEmpty || t.status == 'no_tokens')) {
      out.writeln(t.toText());
    }
    if (t != null && t.findings.isNotEmpty) {
      out.writeln('');
      out.writeln('Tokens (${t.findings.length}):');
      for (final f in t.findings) {
        out.writeln('  ${f.file}:${f.line}  ${f.message}');
      }
    }
    for (final s in stories) {
      final lines = <String>[
        if (s.error != null) 'Erro ao renderizar: ${s.error}',
        if (s.isNew) 'Story nova (nao existe na base).',
        if (s.isRemoved) 'Story removida do working tree.',
        if (s.baseError != null) 'Erro ao renderizar a base: ${s.baseError}',
        if (s.layout != null) ...describeLayoutDiff(s.layout!),
        for (final f in s.newFindings)
          'Acessibilidade (${s.findingsCompared ? 'novo' : 'local'}): ${f.message}',
      ];
      if (lines.isEmpty) continue;
      out.writeln('');
      out.writeln('${s.component} / ${s.story}:');
      for (final l in lines) {
        out.writeln('  - $l');
      }
    }
    if (notes.isNotEmpty) out.writeln('');
    for (final n in notes) {
      out.writeln('Nota: $n');
    }
    return out.toString();
  }
}

String _key(A11yStoryResult s) => '${s.component}|${s.story}|${s.textScale}';

List<LayoutNode> _layout(A11yStoryResult s) => [
      for (final n in s.nodes) LayoutNode.fromJson(n.toJson()),
    ];

/// Compares the stories of [head] with those of [base] (null: no Base).
VerifyReport compareVerify({
  required A11yResult head,
  A11yResult? base,
  String? baseSha,
  List<String> components = const [],
  LocalTokenReport? tokens,
  List<String> notes = const [],
  bool comparisonRequested = true,
}) {
  final baseByKey = {
    if (base != null)
      for (final s in base.stories) _key(s): s,
  };
  final headByKey = {for (final s in head.stories) _key(s): s};
  final stories = <VerifyStory>[];
  for (final key in {...headByKey.keys, ...baseByKey.keys}) {
    final h = headByKey[key];
    final b = baseByKey[key];
    if (h == null) {
      stories.add(
        VerifyStory(
          component: b!.component,
          story: b.story,
          textScale: b.textScale,
          isRemoved: true,
          baseError: b.error,
        ),
      );
      continue;
    }
    final comparable = base != null && b?.error == null;
    final counts = <String, int>{};
    if (comparable && b != null) {
      for (final f in b.findings) {
        final key = '${f.kind}|${f.message}';
        counts[key] = (counts[key] ?? 0) + 1;
      }
    }
    final findings = <A11yFinding>[];
    for (final f in h.findings) {
      final key = '${f.kind}|${f.message}';
      final count = counts[key] ?? 0;
      if (count > 0) {
        counts[key] = count - 1;
      } else {
        findings.add(f);
      }
    }
    stories.add(
      VerifyStory(
        component: h.component,
        story: h.story,
        textScale: h.textScale,
        error: h.error,
        baseError: b?.error,
        findingsCompared: comparable,
        isNew: base != null && b == null,
        layout: b == null || b.error != null || h.error != null
            ? null
            : diffLayout(_layout(b), _layout(h)),
        newFindings: findings,
      ),
    );
  }
  return VerifyReport(
    base: baseSha,
    components: {...components, for (final s in stories) s.component}.toList(),
    stories: stories,
    tokens: tokens,
    notes: [
      ...notes,
      if (stories.isEmpty) 'Nenhuma story encontrada no escopo.'
    ],
    comparisonRequested: comparisonRequested,
    comparisonAvailable: base != null,
  );
}

/// Reads the stories of the catalog at `catalogPath`.
typedef VerifyA11yRunner = Future<A11yResult> Function(
  String catalogPath,
  List<String>? components,
);

/// Runs [executable] capturing its output (stdout stays clean for `--json`).
Future<void> _quiet(String executable, List<String> args, String cwd) async {
  final ProcessResult r;
  try {
    r = await Process.run(
      executable,
      args,
      workingDirectory: cwd,
      runInShell: Platform.isWindows,
    );
  } on ProcessException {
    throw MorphixCiError.of(
      MorphixCiCode.toolMissing,
      detail: '"$executable" is not installed or not on PATH.',
    );
  }
  if (r.exitCode != 0) {
    final text = '${r.stdout}\n${r.stderr}'.trim();
    final tail = text.length > 1500 ? text.substring(text.length - 1500) : text;
    throw MorphixCiError.of(
      MorphixCiCode.a11yFailed,
      detail: '${[executable, ...args].join(' ')} failed:\n$tail',
    );
  }
}

/// The default runner: `flutter pub get`, then the a11y widget test.
Future<A11yResult> defaultVerifyRunner(
  String catalogPath,
  List<String>? components,
) async {
  await _quiet('flutter', ['pub', 'get'], catalogPath);
  return runA11y(
    catalogPath: catalogPath,
    components: components,
    textScales: verifyTextScales,
    runTest: (path) => _quiet(
        'flutter',
        [
          'test',
          'test/$a11yTestName',
          '--reporter',
          'compact',
        ],
        path),
  );
}

HiddenCatalog? _materializeAt(MorphixCiConfig config, String root) {
  final c = catalogConfigForRoot(config, root);
  final local = '$root/packages/morphix';
  try {
    return materializeHiddenCatalog(
      rootDir: root,
      widgetsDirs: c.widgetsDirs,
      title: c.title,
      morphixPackageRoot:
          File('$local/pubspec.yaml').existsSync() ? local : null,
    );
  } on MorphixGeneratorException catch (e) {
    if (e.message.startsWith('Nenhum componente com @Morphix foi encontrado') &&
        c.widgetsDirs.every((dir) => Directory('$root/$dir').existsSync())) {
      return null;
    }
    rethrow;
  }
}

/// Runs the whole check. [log] gets progress lines (stderr in the CLI).
Future<VerifyReport> runVerify({
  required MorphixCiConfig config,
  List<String> components = const [],
  String? base,
  bool withBase = true,
  VerifyA11yRunner runner = defaultVerifyRunner,
  void Function(String line) log = _noLog,
}) async {
  final notes = <String>[];
  final repoRoot = gitRootOf(config.rootDir);
  final rootRel = repoRelative(repoRoot, config.rootDir);

  log('Conferindo tokens...');
  final tokens =
      runLocalTokenCheck(config: config, base: base, withBase: withBase);
  notes.addAll(tokens.notes);
  final baseSha = tokens.base;

  log('Gerando o catalogo do working tree...');
  final head = _materializeAt(config, config.rootDir);
  var ids = components;
  if (ids.isEmpty) {
    // A full inventory on both sides is required to detect removals.
    ids = [
      if (head != null)
        for (final c in head.result.components) c.id
    ];
  }

  log('Lendo as stories do working tree (${ids.length} componente(s))...');
  final headResult = head == null || ids.isEmpty
      ? const A11yResult(stories: [])
      : await runner(head.dir.path, ids);

  A11yResult? baseResult;
  if (!withBase) {
    notes.add(
      'Sem comparacao com a base (--no-base): o layout nao foi '
      'comparado.',
    );
  } else if (baseSha == null) {
    notes.add('Sem commit base: o layout nao foi comparado.');
  } else {
    baseResult = await _readBase(
      config: config,
      repoRoot: repoRoot,
      rootRel: rootRel,
      sha: baseSha,
      ids: components.isEmpty ? null : components,
      runner: runner,
      notes: notes,
      log: log,
    );
  }
  return compareVerify(
    head: headResult,
    base: baseResult,
    baseSha: withBase ? baseSha : null,
    components: ids,
    tokens: tokens,
    notes: notes,
    comparisonRequested: withBase,
  );
}

Future<A11yResult?> _readBase({
  required MorphixCiConfig config,
  required String repoRoot,
  required String rootRel,
  required String sha,
  required List<String>? ids,
  required VerifyA11yRunner runner,
  required List<String> notes,
  required void Function(String) log,
}) async {
  final tmp = Directory.systemTemp.createTempSync('morphix-verify-');
  final tree = '${tmp.path}/base';
  var added = false;
  try {
    log(
      'Montando a base (${sha.substring(0, sha.length.clamp(0, 12))}) '
      'em uma worktree temporaria...',
    );
    await _quiet('git', ['worktree', 'add', '--detach', tree, sha], repoRoot);
    added = true;
    final baseRoot = rootRel.isEmpty ? tree : '$tree/$rootRel';
    if (!Directory(baseRoot).existsSync()) {
      notes.add('A pasta do Morphix nao existe na base; sem comparacao.');
      return null;
    }
    final catalog = _materializeAt(config, baseRoot);
    if (catalog == null) return const A11yResult(stories: []);
    final known = {for (final c in catalog.result.components) c.id};
    final present = [
      for (final id in ids ?? known)
        if (known.contains(id)) id,
    ];
    if (present.isEmpty) {
      notes.add('Nenhum dos componentes existe na base: todos sao novos.');
      return const A11yResult(stories: []);
    }
    log('Lendo as stories da base...');
    return await runner(catalog.dir.path, present);
  } on MorphixCiError catch (e) {
    notes.add('Nao foi possivel ler a base: ${e.message}');
    return null;
  } on MorphixGeneratorException catch (e) {
    notes.add('Nao foi possivel gerar o catalogo da base: ${e.message}');
    return null;
  } catch (e) {
    notes.add('Nao foi possivel ler a base: $e');
    return null;
  } finally {
    if (added) {
      await Process.run(
          'git',
          [
            'worktree',
            'remove',
            '--force',
            tree,
          ],
          workingDirectory: repoRoot);
    }
    try {
      tmp.deleteSync(recursive: true);
    } on FileSystemException {
      // Best effort: the system cleans its temp folder.
    }
  }
}

void _noLog(String _) {}

const _verifyUsage = '''
Uso:
  dart run morphix verify [componente...] [--base <ref>] [--no-base]
                          [--dir <caminho>] [--json]''';

/// Entry point of `dart run morphix verify`. Exit 0 when there is nothing to
/// fix (layout changes are information), 1 with problems, 64 on usage.
Future<int> runAgentVerifyCommand(
  List<String> args, {
  VerifyA11yRunner runner = defaultVerifyRunner,
}) async {
  var json = false;
  var withBase = true;
  String? dir;
  String? base;
  final components = <String>[];
  for (var i = 0; i < args.length; i++) {
    final a = args[i];
    String? value() =>
        i + 1 < args.length && !args[i + 1].startsWith('--') ? args[++i] : null;
    switch (a) {
      case '--help' || '-h':
        stdout.writeln(_verifyUsage);
        return 0;
      case '--json':
        json = true;
      case '--no-base':
        withBase = false;
      case '--dir':
        dir = value();
        if (dir == null) return _usage('--dir precisa de um caminho.');
      case '--base':
        base = value();
        if (base == null) return _usage('--base precisa de uma ref.');
      default:
        if (a.startsWith('-')) {
          return _usage('Argumento desconhecido para verify: "$a".');
        }
        components.add(a);
    }
  }
  try {
    final report = await runVerify(
      config: localConfigFor(dir ?? Directory.current.path),
      components: components,
      base: base,
      withBase: withBase,
      runner: runner,
      log: stderr.writeln,
    );
    if (json) {
      stdout.writeln(
        const JsonEncoder.withIndent('  ').convert(report.toJson()),
      );
    } else {
      stdout.write(report.toText());
    }
    return report.status == 'problems' || report.status == 'incomplete' ? 1 : 0;
  } on MorphixCiError catch (e) {
    stderr.writeln('Erro: ${e.message}');
    return 1;
  } on MorphixGeneratorException catch (e) {
    stderr.writeln('Erro: ${e.message}');
    return 1;
  }
}

int _usage(String message) {
  stderr.writeln(message);
  stderr.writeln(_verifyUsage);
  return 64;
}
