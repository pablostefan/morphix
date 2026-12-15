import 'dart:io';

import 'ci_config.dart';
import 'ci_errors.dart';
import 'ci_process.dart';

/// Status of a component between Base and Head.
enum ComponentChange { added, modified, removed }

/// Finds the components touched by a change, from the changed file list and
/// the Base and Head manifests.
Map<String, ComponentChange> detectChangedComponents({
  required List<Map<String, Object?>> head,
  required List<Map<String, Object?>> base,
  required List<String> changedFiles,
  bool baseAvailable = true,
}) {
  final headById = {for (final c in head) '${c['id']}': c};
  final baseById = {for (final c in base) '${c['id']}': c};
  final files = changedFiles.map(_norm).toSet();
  final result = <String, ComponentChange>{};

  for (final entry in headById.entries) {
    final id = entry.key;
    final comp = entry.value;
    if (baseAvailable && !baseById.containsKey(id)) {
      result[id] = ComponentChange.added;
      continue;
    }
    // sourcePaths and previewFiles are relative to the repository root, like
    // the paths git reports.
    final candidates = <String>{
      for (final key in ['previewFiles', 'sourcePaths'])
        if (comp[key] case final List list)
          for (final p in list) _norm('$p'),
    };
    final baseComp = baseById[id];
    final metaChanged =
        baseComp != null &&
        (baseComp['title'] != comp['title'] ||
            baseComp['description'] != comp['description'] ||
            '${baseComp['stories']}' != '${comp['stories']}');
    if (metaChanged || candidates.any(files.contains)) {
      result[id] = ComponentChange.modified;
    }
  }
  for (final id in baseById.keys) {
    if (!headById.containsKey(id)) result[id] = ComponentChange.removed;
  }
  return result;
}

String _norm(String p) =>
    p.replaceAll(r'\', '/').replaceFirst(RegExp(r'^\./'), '').trim();

/// Files changed between two commits, or empty when git cannot tell.
List<String> gitChangedFiles(String rootDir, String baseSha, String headSha) {
  if (baseSha.isEmpty || headSha.isEmpty) return const [];
  // Make sure both commits are present in shallow clones.
  runCapture('git', [
    'fetch',
    '--no-tags',
    '--depth=200',
    'origin',
    baseSha,
  ], workingDirectory: rootDir);
  final out = runCapture('git', [
    'diff',
    '--name-only',
    '--diff-filter=ACMRD',
    '$baseSha...$headSha',
  ], workingDirectory: rootDir);
  final fallback =
      out ??
      runCapture('git', [
        'diff',
        '--name-only',
        '--diff-filter=ACMRD',
        baseSha,
        headSha,
      ], workingDirectory: rootDir);
  if (fallback == null) return const [];
  return fallback
      .split('\n')
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .toList();
}

/// Unified diff of [paths] (relative to [repoRoot]) between two commits, with
/// the same `base...head` range as [gitChangedFiles] (falling back to
/// `base head`). Null when git cannot tell (missing commit, no git).
///
/// Run from the repository root so the paths match what git reports. Read
/// by the explain axis (`ci_explain.dart`, `parseUnifiedDiff`).
String? gitUnifiedDiff(
  String repoRoot,
  String baseSha,
  String headSha,
  List<String> paths,
) {
  if (baseSha.isEmpty || headSha.isEmpty || paths.isEmpty) return null;
  List<String> args(List<String> range) => [
    '-c',
    'core.quotePath=false',
    'diff',
    '--no-color',
    '--no-ext-diff',
    '--unified=3',
    '-M',
    ...range,
    '--',
    ...paths,
  ];
  return runCapture(
        'git',
        args(['$baseSha...$headSha']),
        workingDirectory: repoRoot,
      ) ??
      runCapture('git', args([baseSha, headSha]), workingDirectory: repoRoot);
}

/// Runs the Node pixel-diff runner (Playwright + pixelmatch).
///
/// [scope] overrides `diff.scope` (`scope: affected` resolved by the impact
/// graph, see `ci_cross.dart`). [directComponentIds] (impact graph) are
/// compared with `min_diff_percent` like the git-changed [componentIds] and
/// are the target list of `--scope affected`; the flag is left out when
/// empty, so the command line without the graph is unchanged.
Future<void> runVisualDiff({
  required String runnerDir,
  required String baseDir,
  required String headDir,
  required String outDir,
  required DiffConfig diff,
  required List<String> componentIds,
  required Map<String, String> meta,
  String? scope,
  List<String> directComponentIds = const [],
}) async {
  requireCommand('node', why: 'the visual diff runs on Node.js 20+');
  requireCommand('npm', why: 'installs the visual diff runner');

  logStep('Installing the visual diff runner');
  final hasLock = File('$runnerDir/package-lock.json').existsSync();
  await runStreaming(
    'npm',
    [if (hasLock) 'ci' else 'install', '--omit=dev', '--no-audit', '--no-fund'],
    workingDirectory: runnerDir,
    failCode: MorphixCiCode.diffFailed,
  );

  final hasChrome = [
    Platform.environment['CHROME_PATH'],
    '/usr/bin/google-chrome',
    '/usr/bin/google-chrome-stable',
    '/usr/bin/chromium',
    '/usr/bin/chromium-browser',
  ].whereType<String>().any((p) => p.isNotEmpty && File(p).existsSync());
  if (!hasChrome) {
    await runStreaming(
      'npx',
      ['playwright-core', 'install', 'chromium', '--with-deps'],
      workingDirectory: runnerDir,
      failCode: MorphixCiCode.diffFailed,
    );
  }

  logStep('Capturing Base and Head and comparing pixels');
  await runStreaming(
    'node',
    [
      '$runnerDir/src/run-diff.mjs',
      '--base-dir',
      baseDir,
      '--head-dir',
      headDir,
      '--out-dir',
      outDir,
      '--components',
      componentIds.join(','),
      '--scope',
      scope ?? diff.scope,
      if (directComponentIds.isNotEmpty) ...[
        '--direct-components',
        directComponentIds.join(','),
      ],
      '--themes',
      diff.themes.join(','),
      '--width',
      '${diff.width}',
      '--height',
      '${diff.height}',
      '--text-scale',
      '${diff.textScale}',
      '--scale',
      '${diff.scale}',
      '--threshold',
      '${diff.threshold}',
      '--min-diff-percent',
      '${diff.minDiffPercent}',
      for (final e in meta.entries) ...['--${e.key}', e.value],
    ],
    workingDirectory: runnerDir,
    failCode: MorphixCiCode.diffFailed,
  );
}

/// Summary numbers of `morphix-diff/report.json`.
class DiffSummary {
  const DiffSummary({
    required this.changedComponents,
    required this.changedStories,
    required this.totalStories,
    required this.maxPercent,
    this.captureFailures = 0,
    this.captureWarnings = 0,
  });

  factory DiffSummary.fromReport(Map<String, Object?> report) {
    final s = (report['summary'] as Map?) ?? const {};
    num n(Object? v) => v is num ? v : num.tryParse('$v') ?? 0;
    // Approval commands read only the compact summary saved in the PR.
    final issues = report['captureIssues'];
    var failures = n(s['captureFailures']).toInt();
    var warnings = n(s['captureWarnings']).toInt();
    if (issues is List) {
      failures = issues
          .whereType<Map>()
          .where((issue) =>
              issue['side'] == 'head' &&
              (issue['reason'] == 'renderError' ||
                  issue['reason'] == 'notReady'))
          .length;
      warnings = issues.length - failures;
    }
    return DiffSummary(
      captureFailures: failures,
      captureWarnings: warnings,
      changedComponents: n(s['changedComponents']).toInt(),
      changedStories: n(s['changedStories']).toInt(),
      totalStories: n(s['totalStories']).toInt(),
      maxPercent: n(
        s['maxContentDiffPercent'] ?? s['maxDiffPercent'],
      ).toDouble(),
    );
  }

  final int changedComponents;
  final int changedStories;
  final int totalStories;
  final double maxPercent;
  final int captureFailures;
  final int captureWarnings;

  bool exceedsLimit(num limit) => changedComponents > 0 && maxPercent > limit;
}
