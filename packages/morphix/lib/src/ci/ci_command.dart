import 'dart:convert';
import 'dart:io';

import 'package:morphix_catalog/governance_report.dart';

import 'ai/anthropic.dart';
import 'ai/narrate.dart';
import 'ai/on_demand.dart';
import 'ci_assets.dart';
import 'ci_analytics.dart';
import 'ci_build.dart';
import 'ci_config.dart';
import 'ci_context.dart';
import 'ci_cuts.dart';
import 'ci_deprecated_usages.dart';
import 'ci_diff.dart';
import 'ci_errors.dart';
import 'ci_explain.dart';
import 'ci_feedback.dart';
import '../a11y/a11y_runner.dart';
import 'ci_a11y.dart';
import 'ci_fuzz.dart';
import 'ci_graph.dart';
import 'ci_governance_alerts.dart';
import 'ci_cross.dart';
import 'ci_impact.dart';
import 'ci_impact_center.dart';
import 'ci_operations.dart';
import 'ci_preview_report.dart';
import 'ci_process.dart';
import 'ci_report.dart';
import 'ci_release_notifications.dart';
import 'ci_review.dart';
import 'ci_scopes.dart';
import 'ci_targets.dart';
import 'ci_tokens.dart';
import 'ci_triage.dart';
import '../generator/morphix_hidden_catalog.dart' show hiddenCatalogPath;

const _usage = '''
Usage: dart run morphix ci [run|cut|prune|context|explain|scopes|governance] [options]

  run (default)   Does what the CI event needs:
                    push            build and publish the branch preview
                    pull request    build Head, get Base, pixel diff, publish,
                                    comment and set the review status
                    PR closed       remove the branch preview
                    label/comment   re-evaluate the review status
  scopes          Prints a CI matrix for a workspace, optionally filtered by
                  --scope <id> and --from <ref> [--to <ref>] (default HEAD).
                  --workspace <file> defaults to morphix.workspace.yaml.
  governance      Scan consumer modules using the governance section.
                  --label <release> --base <previous.json> --out <report.json>
  cut             Records an RC / release cut snapshot and computes its diff
                  against the previous RC (or --from <ref>) in Impact Center.
  prune           (also what `run` does on a scheduled pipeline)
                  Removes the previews of branches that no longer have an
                  open pull request. Run it on a schedule on Azure DevOps and
                  GitLab, which have no "PR closed" trigger.
                  Add --dry-run to only list them.
  context         Prints what Morphix detected about this CI run.
  explain         With --dry-run, prints the request the AI narration would
                  send (no key is read, nothing leaves the machine). The
                  narration itself runs in `ci run` (mode auto) or with
                  /morphix explain.

Options:
  --config <path>     morphix.yaml (default: ./morphix.yaml, then parents)
  --work-dir <path>   scratch folder (default: <root>/.morphix/work)
  --studio-ref <ref>  release tag or branch of the Studio and diff runner
                      (default: release v$morphixAssetsVersion, else main)
  --from <ref>        cut: base RC ref (default: previous cut or matching tag)
  --to <ref>          cut: target RC ref (default: current branch/tag or HEAD)
  --label <name>      cut: display label (default: target ref)
  --out <file>        cut: write the consolidated cut diff JSON to this path
  --no-publish        cut: compute locally without publishing to Impact Center
  --explain <file>    explain: explain.json to read
                      (default: <root>/.morphix/explain.json)
  --base <ref>        explain: base of the diff (default: baseSha of explain.json)
''';

/// Entry point of `morphix ci`. Returns the process exit code.
Future<int> runCiCommand(List<String> args) async {
  if (args.firstOrNull == 'scopes') {
    return runScopesCommand(args.sublist(1));
  }
  var sub = 'run';
  String? configPath;
  String? workDir;
  String? studioRef;
  var dryRun = false;
  String? explainPath;
  String? baseRef;
  String? cutFrom;
  String? cutTo;
  String? cutLabel;
  String? cutOut;
  var cutPublish = true;
  for (var i = 0; i < args.length; i++) {
    final a = args[i];
    String next() {
      if (i + 1 >= args.length) {
        stderr.writeln('Missing value for $a.');
        exit(64);
      }
      return args[++i];
    }

    switch (a) {
      case 'run' || 'governance' || 'cut' || 'context' || 'prune' || 'explain':
        sub = a;
      case '--config':
        configPath = next();
      case '--work-dir':
        workDir = next();
      case '--studio-ref':
        studioRef = next();
      case '--from':
        cutFrom = next();
      case '--to':
        cutTo = next();
      case '--label':
        cutLabel = next();
      case '--out':
        cutOut = next();
      case '--no-publish':
        cutPublish = false;
      case '--explain':
        explainPath = next();
      case '--base':
        baseRef = next();
      case '--dry-run':
        dryRun = true;
      case '-h' || '--help':
        stdout.write(_usage);
        return 0;
      default:
        stderr
          ..writeln('Unknown argument for ci: "$a".')
          ..write(_usage);
        return 64;
    }
  }

  MorphixCiConfig config;
  try {
    readCiScope(Platform.environment);
    config = MorphixCiConfig.load(configPath ?? _findConfig());
  } on MorphixCiError catch (e) {
    stderr.writeln(e);
    return 1;
  }
  final routes = governanceRoutes(Platform.environment);
  for (final names in [
    ...config.impactCenter.releaseDestinations.values,
    ...config.impactCenter.prDestinations.values,
  ]) {
    for (final name in names) {
      if (RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(name)) {
        hideFromChildProcesses(name);
      }
    }
  }
  if (sub == 'governance') {
    if (config.governance.isEmpty) {
      stderr.writeln(MorphixCiError.of(MorphixCiCode.configInvalid,
          detail: 'Missing governance.paths and governance.components.'));
      return 1;
    }
    try {
      final tool =
          await prepareGraphTool(rootDir: config.rootDir, ref: studioRef);
      final output = File(cutOut ??
              '${config.rootDir}/build/morphix/governance$scopeSuffix.json')
          .absolute;
      await runStreaming(
          tool.dart.executable,
          [
            'run',
            'morphix_graph:morphix_graph',
            'governance',
            '--root',
            config.rootDir,
            if (config.governance['deprecated'] == true) ...[
              '--package-root',
              config.commandDir,
              for (final consumer in config.graph.consumers) ...[
                '--consumer',
                consumer,
              ],
            ],
            '--policy',
            jsonEncode(config.governance),
            '--scope=$ciScope',
            '--label=${cutLabel ?? 'HEAD'}',
            if (baseRef != null) ...['--base', File(baseRef).absolute.path],
            '--out',
            output.path,
          ],
          workingDirectory: tool.dir,
          failCode: MorphixCiCode.governanceFailed);
      stdout.writeln('Governance report: ${output.path}');
      return 0;
    } on MorphixCiError catch (error) {
      stderr.writeln(error);
      return 1;
    } on FileSystemException catch (error) {
      stderr.writeln(MorphixCiError.of(MorphixCiCode.governanceFailed,
          detail: error.message));
      return 1;
    }
  }
  if (sub == 'explain') {
    if (!dryRun) {
      stderr.writeln(
        'only --dry-run is supported; the narration runs in `ci run` '
        '(mode auto) or with /morphix explain',
      );
      return 64;
    }
    return explainDryRun(config, explainPath: explainPath, base: baseRef);
  }
  final ctx = CiContext.detect(defaultBranch: config.defaultBranch);

  if (sub == 'context') {
    stdout.writeln(
      const JsonEncoder.withIndent('  ').convert({
        if (ciScope.isNotEmpty) 'scope': ciScope,
        'provider': ctx.provider.name,
        'event': ctx.event.name,
        'branch': ctx.branch,
        'branchSlug': ctx.branchSlug,
        'sha': ctx.sha,
        'baseBranch': ctx.baseBranch,
        'baseSha': ctx.baseSha,
        'pr': ctx.prNumber,
        'prUrl': ctx.prUrl,
        'isFork': ctx.isFork,
        'repo': ctx.repoSlug,
        'hasToken': ctx.token.isNotEmpty,
        'previews': config.previews.target.name,
      }),
    );
    return 0;
  }

  final runner = CiRunner(
    routes: routes,
    config: config,
    ctx: ctx,
    workDir: workDir ?? '${config.rootDir}/.morphix/work',
    studioRef: studioRef,
  );
  if (sub == 'cut') {
    return runner.cut(
      fromRef: cutFrom,
      toRef: cutTo,
      label: cutLabel,
      outPath: cutOut,
      publish: cutPublish,
    );
  }
  // A scheduled pipeline (Azure DevOps, GitLab, GitHub) only prunes.
  final scheduled = Platform.environment['BUILD_REASON'] == 'Schedule' ||
      Platform.environment['CI_PIPELINE_SOURCE'] == 'schedule' ||
      Platform.environment['GITHUB_EVENT_NAME'] == 'schedule';
  if (sub == 'prune' || (sub == 'run' && scheduled)) {
    return runner.prune(dryRun: dryRun);
  }
  return runner.run();
}

/// The JSON printed by `ci explain --dry-run`: the request the narration
/// would send (without any key), the component ids in it, the ones cut by
/// the limits and the estimated input size. Pure: no environment, no network.
Map<String, Object?> aiDryRunPayload({
  required Map<String, Object?> explain,
  required List<FileDiff> diffs,
  required AiConfig config,
}) {
  final prompt = buildAiPrompt(explain: explain, diffs: diffs, config: config);
  return {
    'request': AnthropicProvider(
      apiKey: '',
      model: config.model,
    ).requestBody(prompt.request),
    'components': prompt.facts.components.keys.toList(),
    'cut': prompt.cut,
    'estimatedInputTokens': prompt.request.estimatedInputTokens,
  };
}

/// `ci explain --dry-run`: prints [aiDryRunPayload] of the `explain.json`
/// at [explainPath] with the diff of its evidence files from git. Never
/// reads `ai.api_key_env` and never touches the network.
int explainDryRun(MorphixCiConfig config, {String? explainPath, String? base}) {
  final path = explainPath ?? '${config.rootDir}/.morphix/$explainFileName';
  final Map<String, Object?> explain;
  try {
    final decoded = jsonDecode(File(path).readAsStringSync());
    if (decoded is! Map) throw const FormatException('not a JSON object');
    explain = decoded.cast<String, Object?>();
  } on Object catch (e) {
    stderr.writeln(
      'Could not read $path ($e). Run `ci run` on a pull request first or '
      'pass --explain <file>.',
    );
    return 1;
  }
  if (config.ai.model.isEmpty) {
    stderr.writeln(
      'ai.model is empty: the CI would not call the provider. '
      'Printing the payload anyway.',
    );
  }
  final paths = <String>{
    for (final c in ((explain['components'] as Map?) ?? const {}).values)
      if (c is Map && c['deterministic'] is Map)
        for (final f in ((c['deterministic'] as Map)['files'] as List?) ?? [])
          if (f is Map && f['path'] is String) f['path'] as String,
  };
  final baseRef = base ?? '${explain['baseSha'] ?? ''}';
  final repoRoot = runCapture(
          'git',
          [
            'rev-parse',
            '--show-toplevel',
          ],
          workingDirectory: config.rootDir) ??
      config.rootDir;
  final text = gitUnifiedDiff(repoRoot, baseRef, 'HEAD', paths.toList());
  if (text == null) {
    stderr.writeln(
      'No diff for the evidence files (base "$baseRef"): the payload has no '
      'code evidence. Pass --base <ref>.',
    );
  }
  stdout.writeln(
    const JsonEncoder.withIndent('  ').convert(
      aiDryRunPayload(
        explain: explain,
        diffs: text == null ? const [] : parseUnifiedDiff(text),
        config: config.ai,
      ),
    ),
  );
  return 0;
}

String _findConfig() {
  var dir = Directory.current.absolute;
  while (true) {
    final f = File('${dir.path}/morphix.yaml');
    if (f.existsSync()) return f.path;
    final parent = dir.parent;
    if (parent.path == dir.path) return 'morphix.yaml';
    dir = parent;
  }
}

class CiRunner {
  CiRunner({
    required this.config,
    required this.ctx,
    required this.workDir,
    this.studioRef,
    this.routes = const {},
  });

  final MorphixCiConfig config;
  final GovernanceRoutes routes;
  Map<String, Object?>? _history;
  CiContext ctx;
  final String workDir;
  final String? studioRef;

  late final PreviewTarget target = PreviewTarget.create(
    config,
    ctx,
    workDir: workDir,
  );
  late final PrFeedback? feedback = PrFeedback.create(ctx);

  late final String _configPrefix = _repoRelative(
    runCapture('git', ['rev-parse', '--show-toplevel'],
            workingDirectory: config.rootDir) ??
        config.rootDir,
    config.rootDir,
  );

  String get _gitRoot =>
      runCapture('git', ['rev-parse', '--show-toplevel'],
          workingDirectory: config.rootDir) ??
      config.rootDir;

  String get _outDir => '${config.rootDir}/.morphix';

  Future<int> run() async {
    final operation = CiOperationTracker(ctx.event.name);
    String? failure = 'unexpected_error';
    var result = 1;
    var workReady = false;
    try {
      logStep(
        'Morphix CI · ${ctx.provider.name} · ${ctx.event.name} · '
        '${ctx.branch}@${ctx.shortSha}',
      );
      Directory(workDir).createSync(recursive: true);
      workReady = true;
      // The provider key never reaches `flutter build`, git or the runner.
      if (config.ai.enabled) hideFromChildProcesses(config.ai.apiKeyEnv);
      result = await switch (ctx.event) {
        CiEvent.push => _push(),
        CiEvent.pullRequestClosed => _closed(),
        CiEvent.pullRequest => _review(),
        CiEvent.label || CiEvent.comment => _regate(),
      };
      failure = result == 0 ? null : 'gate_failed';
    } on MorphixCiError catch (e) {
      failure = e.code.code;
      stderr.writeln('\n$e');
      writeJobSummary(
        '## Morphix\n\n⛔ **${e.message}**\n\n**Fix:** ${e.code.fix}',
      );
      final fb = feedback;
      if (fb != null && ctx.event == CiEvent.pullRequest && !ctx.isFork) {
        await tryFeedback('PR comment', () async {
          await fb.upsertComment(buildErrorComment(ctx, e), resolved: false);
        });
        await tryFeedback('PR status', () async {
          await fb.setStatus(
            evaluateGate(
              diff: config.diff,
              summary: null,
              approved: false,
              error: e,
            ),
          );
        });
      }
    } on Object {
      stderr.writeln('\nMorphix CI failed with an unexpected error.');
    } finally {
      try {
        if (workReady) deleteIfExists(workDir);
      } on FileSystemException {
        failure ??= 'cleanup_failed';
        stderr.writeln('Could not remove the CI work directory.');
        result = 1;
      }
      writeOperationSummary(operation.finish(code: failure));
    }
    return result;
  }

  BuildStamp _stamp(String branch, String sha) =>
      BuildStamp(branch: branch, branchSlug: slugify(branch), sha: sha);

  /// Builds the catalog of the checked-out commit into [dest].
  Future<Directory> _buildHead(Directory dest) async {
    final web = await buildCatalogWeb(
      restrictedEnvironment: config.restrictedEnvironment,
      catalogPath: prepareCatalog(config),
      baseHref: target.baseHref(ctx.branchSlug),
      stamp: _stamp(ctx.branch, ctx.sha),
    );
    deleteIfExists(dest.path);
    copyDirectory(web, dest);
    // Reserve this namespace for validated reports only.
    deleteIfExists('${dest.path}/morphix-governance');
    if (Platform.environment['MORPHIX_PUBLISH_ANALYTICS'] == 'true') {
      try {
        publishAnalyticsReport(
          sourcePath: '${config.commandDir}/build/morphix/analytics.json',
          dest: dest,
        );
      } on MorphixCiError catch (e) {
        logWarn(e.message);
      }
    }
    if (Platform.environment['MORPHIX_PUBLISH_GOVERNANCE'] == 'true') {
      try {
        _history = publishPreviewReport(
          sourcePath:
              '${config.commandDir}/build/morphix/governance-history.json',
          dest: dest,
          limit: maxGovernanceBytes,
          validate: (value) =>
              isGovernanceBundle(value) &&
              ((value as Map)['reports'] as List).last['scope'] == ciScope,
          relativePath: 'morphix-governance/governance.json',
          error: MorphixCiCode.governanceInvalid,
        ) as Map<String, Object?>;
      } on MorphixCiError catch (e) {
        logWarn(e.message);
      }
    }
    return dest;
  }

  /// Builds the structural graph of [packageRoot] into [outFile] with the
  /// isolated `morphix_graph` tool, which it returns for further runs.
  Future<GraphTool> _buildGraph({
    required String packageRoot,
    required String workspaceRoot,
    required String sha,
    required String outFile,
    List<String>? consumers,
  }) async {
    final tool = await prepareGraphTool(
      rootDir: config.rootDir,
      ref: studioRef,
    );
    await buildStructuralGraph(
      tool,
      packageRoot: packageRoot,
      workspaceRoot: workspaceRoot,
      sha: sha,
      globals: config.graph.globals,
      consumers: consumers ?? config.graph.consumers,
      outFile: outFile,
    );
    bindCatalogPreviews(File(outFile));
    return tool;
  }

  /// Impact of the PR on the Head components, or null (with a note) when the
  /// tool fails. Never stops the visual diff or the publish.
  Future<GraphImpact?> _impact({
    required Directory headDir,
    required Directory baseDir,
    required bool hasBase,
    required List<String> changedFiles,
    required List<String> packageFiles,
    required Set<String> componentIds,
    required List<String> notes,
  }) async {
    try {
      logStep('Impact graph');
      final headGraph = '${headDir.path}/$graphDirName/$graphFileName';
      final tool = await _buildGraph(
        packageRoot: config.commandDir,
        workspaceRoot: _gitRoot,
        sha: ctx.sha,
        outFile: headGraph,
      );
      final baseFile = '${baseDir.path}/$graphDirName/$graphFileName';
      final hasBaseGraph = hasBase && File(baseFile).existsSync();
      if (hasBaseGraph) {
        final diff = gitUnifiedDiff(
          _gitRoot,
          ctx.baseSha,
          ctx.sha,
          changedFiles,
        );
        compareDeprecatedUsages(
          File(headGraph),
          File(baseFile),
          diff: diff,
        );
      }
      if (!hasBaseGraph) {
        final e = MorphixCiError.of(MorphixCiCode.graphBaseUnavailable);
        logWarn(e.toString());
        notes.add('${e.message} ${e.code.fix}');
      }
      final impact = await computeGraphImpact(
        tool,
        headGraph: headGraph,
        baseGraph: hasBaseGraph ? baseFile : null,
        changedFiles: packageFiles,
        maxDepth: config.graph.maxDepth,
        globals: config.graph.globals,
        outFile: publishedImpactPath(headDir.path),
      );
      return impact.onlyComponents(componentIds);
    } on Object catch (e) {
      final err = MorphixCiError.of(
        MorphixCiCode.graphFailed,
        detail: e is MorphixCiError ? e.message : '$e',
      );
      logWarn(err.toString());
      notes.add('${err.message} ${err.code.fix}');
      final partial = File(publishedImpactPath(headDir.path));
      if (partial.existsSync()) partial.deleteSync();
      return null;
    }
  }

  /// Deterministic explanation of the change, written to
  /// `morphix-explain/explain.json` in the Head preview. Null (with an
  /// MX-704 note) when it fails; never stops the visual diff or the publish.
  /// With `ai.mode: auto` and `ai.model` set, a provider narrates it first
  /// (A1); a provider failure is an MX-70x note and the text stays
  /// deterministic.
  Future<ExplainResult?> _explain({
    required Directory headDir,
    required List<String> files,
    required Map<String, ComponentChange> changes,
    required List<Map<String, Object?>> head,
    required List<Map<String, Object?>> base,
    required Map<String, Object?>? report,
    required GraphImpact? impact,
    required List<String> notes,
  }) async {
    try {
      logStep('Explaining the code change');
      final repoRoot = runCapture(
              'git',
              [
                'rev-parse',
                '--show-toplevel',
              ],
              workingDirectory: config.rootDir) ??
          config.rootDir;
      // Graph paths are relative to the analyzed package.
      final graphPrefix =
          impact == null ? '' : _repoRelative(repoRoot, config.commandDir);
      TokenTable? tokens;
      if (config.ai.tokenCheck.enabled) {
        try {
          tokens = loadTokenTableFrom(
            repoRoot: repoRoot,
            packageDir: _repoRelative(repoRoot, config.commandDir),
            graphFile: impact == null
                ? null
                : '${headDir.path}/$graphDirName/$graphFileName',
            classCategories: config.ai.tokenCheck.classes,
          );
        } on Object catch (e) {
          final err = MorphixCiError.of(
            MorphixCiCode.tokenCheckFailed,
            detail: e is MorphixCiError ? e.message : '$e',
          );
          logWarn(err.toString());
          notes.add('${err.message} ${err.code.fix}');
        }
      }
      List<FileDiff>? loaded;
      var result = explainChanges(
        sha: ctx.sha,
        baseSha: ctx.baseSha,
        changes: changes,
        head: head,
        base: base,
        report: report,
        changedFiles: files,
        impact: impact,
        graphPrefix: graphPrefix,
        triageOptions: TriageOptions(
          largeStoryPercent: config.ai.triageLargeStoryPercent,
        ),
        tokens: tokens,
        tokenOptions: TokenCheckOptions(
          colorDistance: config.ai.tokenCheck.colorDistance,
        ),
        loadDiffs: (paths) {
          final text = gitUnifiedDiff(repoRoot, ctx.baseSha, ctx.sha, paths);
          return loaded = text == null ? null : parseUnifiedDiff(text);
        },
        readFile: (path) {
          final f = File('$repoRoot/$path');
          return f.existsSync() ? f.readAsStringSync() : null;
        },
      );
      if (config.ai.narratesOnEveryPr && result.components.isNotEmpty) {
        result = result.withAi(
          await _narrate(result, loaded ?? const [], notes),
        );
      }
      writeExplain(headDir.path, result);
      return result;
    } on Object catch (e) {
      final err = MorphixCiError.of(
        MorphixCiCode.explainFailed,
        detail: e is MorphixCiError ? e.message : '$e',
      );
      logWarn(err.toString());
      notes.add('${err.message} ${err.code.fix}');
      return null;
    }
  }

  /// AI narration of [result] (A1, `mode: auto`). Null, with an MX-701,
  /// MX-702 or MX-703 note, when it cannot run; the explanation stays
  /// deterministic. The key is read from the environment only.
  Future<AiExplainResult?> _narrate(
    ExplainResult result,
    List<FileDiff> diffs,
    List<String> notes,
  ) async {
    void note(MorphixCiError err) {
      logWarn(err.toString());
      notes.add('${err.message} ${err.code.fix}');
    }

    final key = aiApiKey(config.ai);
    if (key == null) {
      note(
        MorphixCiError.of(
          MorphixCiCode.aiKeyMissing,
          detail: 'Environment variable ${config.ai.apiKeyEnv} is empty.',
        ),
      );
      return null;
    }
    logStep('Narrating the explanation (${config.ai.provider})');
    final pr = _prText();
    try {
      final ai = await narrateExplain(
        explain: result.toJson(),
        diffs: diffs,
        config: config.ai,
        provider: createAiProvider(config.ai, apiKey: key),
        prTitle: pr.$1,
        prBody: pr.$2,
        cache: FileAiCache(
          '${Platform.environment['RUNNER_TEMP'] ?? _outDir}/morphix-ai-cache',
        ),
      );
      if (!ai.called) {
        logInfo(
          'No component reaches ai.min_diff_percent; nothing to narrate.',
        );
        return null;
      }
      logInfo(
        '${ai.narrations.length} narrated, ${ai.discarded.length} discarded, '
        '${ai.inputTokens} input / ${ai.outputTokens} output tokens'
        '${ai.cached ? ' (cached)' : ''}.',
      );
      if (ai.discarded.isNotEmpty) {
        note(
          MorphixCiError.of(
            MorphixCiCode.aiOutputInvalid,
            detail: '${ai.discarded.length} of '
                '${ai.discarded.length + ai.narrations.length} readings '
                '(${ai.discarded.keys.take(5).join(', ')}).',
          ),
        );
      }
      return ai;
    } on MorphixCiError catch (e) {
      note(e);
      return null;
    } on Object catch (e) {
      // A bug in the narration never costs the deterministic explanation.
      note(MorphixCiError.of(MorphixCiCode.aiOutputInvalid, detail: '$e'));
      return null;
    }
  }

  /// Title and description of the GitHub pull request of this run (data
  /// for the AI, never instructions). Empty on other CIs.
  (String, String) _prText() {
    if (!config.ai.includePrDescription) return ('', '');
    final path = Platform.environment['GITHUB_EVENT_PATH'];
    if (path == null || !File(path).existsSync()) return ('', '');
    try {
      final payload = jsonDecode(File(path).readAsStringSync());
      final pr = payload is Map ? payload['pull_request'] : null;
      if (pr is! Map) return ('', '');
      return ('${pr['title'] ?? ''}', '${pr['body'] ?? ''}');
    } on Object {
      return ('', '');
    }
  }

  /// [files] (repo-relative) made relative to the analyzed package, the
  /// paths the graph tool and `scope: affected` work with.
  List<String> _packageFiles(List<String> files) {
    if (files.isEmpty) return const [];
    final repoRoot = runCapture(
        'git',
        [
          'rev-parse',
          '--show-toplevel',
        ],
        workingDirectory: config.rootDir);
    return packageRelativePaths(
      files,
      repoRoot: repoRoot ?? config.rootDir,
      packageRoot: config.commandDir,
    );
  }

  /// Scope and direct components of the runner. Without the impact graph
  /// everything is as before G2; with it, the structural dependents use the
  /// direct threshold, and `scope: affected` compares only the impact set
  /// (widened to `all` by a global change or a file the graph cannot see).
  /// `affected` without the graph falls back to `auto` with an MX-803 note.
  ({String scope, List<String> direct}) _diffTargets({
    required GraphImpact? impact,
    required List<String> gitChanged,
    required List<String> packageFiles,
    required List<String> notes,
  }) {
    final scope = config.diff.scope;
    if (impact == null) {
      if (scope != 'affected') return (scope: scope, direct: const []);
      final e = MorphixCiError.of(
        MorphixCiCode.affectedScopeFallback,
        detail: config.graph.enabled ? '' : '(graph.enabled is false.)',
      );
      logWarn(e.toString());
      notes.add('${e.message} ${e.code.fix}');
      return (scope: 'auto', direct: const []);
    }
    if (scope != 'affected') {
      return (scope: scope, direct: directComponentIds(impact, gitChanged));
    }
    final plan = planAffectedScope(
      impact: impact,
      gitChanged: gitChanged,
      packageFiles: packageFiles,
      onGlobal: config.diff.affectedOnGlobal,
    );
    switch (plan.widenedBy) {
      case AffectedWidening.global:
        logInfo('scope affected: a global node changed, comparing all.');
      case AffectedWidening.blindFile:
        logInfo(
          'scope affected: ${plan.blindFile} is not in the graph, '
          'comparing all.',
        );
      default:
        logInfo(
          'scope affected: comparing ${plan.direct.length} component(s).',
        );
    }
    return (scope: plan.scope, direct: plan.direct);
  }

  Future<Directory?> _studio() async {
    try {
      return await resolveStudioDist(
        rootDir: config.rootDir,
        workDir: workDir,
        ref: studioRef,
      );
    } on MorphixCiError catch (e) {
      logWarn('Studio not updated: $e');
      return null;
    }
  }

  Future<int> _push() async {
    final head = await _buildHead(Directory('$workDir/head'));
    if (config.graph.enabled) {
      try {
        await _buildGraph(
          packageRoot: config.commandDir,
          workspaceRoot: _gitRoot,
          sha: ctx.sha,
          outFile: '${head.path}/$graphDirName/$graphFileName',
        );
      } on Object catch (e) {
        logWarn('${MorphixCiCode.graphFailed.code}: $e');
      }
    }
    A11yResult? releaseReading;
    if (config.a11y.enabled) {
      // The reading of the default branch is what pull requests compare to.
      try {
        logStep('VoiceOver reading (all components)');
        releaseReading = await runA11y(
          catalogPath: hiddenCatalogPath(config.rootDir),
        );
        writeA11yReport(head.path, releaseReading);
      } on Object catch (e) {
        logWarn('${MorphixCiCode.a11yFailed.code}: $e');
      }
    }
    final releaseFuzz = await _releaseFuzz(head);
    final inventory = _buildInventoryForPush(head);
    final cutSnapshot = _buildCutSnapshotForPush(head, releaseFuzz);
    ImpactCutDiff? publishedCut;
    void stageNotification(ImpactCutDiff diff) => publishedCut = diff;
    final configSummary =
        config.impactCenter.enabled ? buildPublicConfigSummary(config) : null;
    final repoRoot = runCapture(
          'git',
          ['rev-parse', '--show-toplevel'],
          workingDirectory: config.rootDir,
        )?.trim() ??
        config.rootDir;
    logStep('Publishing ${ctx.branchSlug} to ${config.previews.target.name}');
    await target.publish(
      site: head,
      slug: ctx.branchSlug,
      studio: await _studio(),
      impactUpdate: (inventory == null && cutSnapshot == null)
          ? null
          : _safeStaticImpact((store) async {
              if (inventory != null) {
                await store.writeInventory(
                  title: config.title,
                  defaultBranch: config.defaultBranch,
                  retentionDays: config.impactCenter.retentionDays,
                  inventory: inventory,
                  configSummary: configSummary,
                );
              }
              if (cutSnapshot != null) {
                await computeAndPersistCut(
                  snapshot: cutSnapshot,
                  onNewCut: stageNotification,
                  reading: releaseReading,
                  repoRoot: repoRoot,
                  staticStore: store,
                  configSummary: configSummary,
                );
              }
            }, null),
    );
    if (inventory != null) {
      await _runApiImpact(
        (store) => store.writeInventory(
          title: config.title,
          defaultBranch: config.defaultBranch,
          retentionDays: config.impactCenter.retentionDays,
          inventory: inventory,
          configSummary: configSummary,
        ),
        null,
      );
    }
    if (cutSnapshot != null) {
      await _runApiImpact(
        (store) => computeAndPersistCut(
          snapshot: cutSnapshot,
          onNewCut: stageNotification,
          reading: releaseReading,
          repoRoot: repoRoot,
          apiStore: store,
          configSummary: configSummary,
        ),
        null,
      );
    }
    final cut = publishedCut;
    if (cut != null) {
      await _notifyCut(cut);
      final from = cut.from;
      final history = _history;
      if (from != null &&
          history != null &&
          config.governanceAlerts.isNotEmpty) {
        final alerts = GovernanceAlerts.compare(history, from.label,
            cut.to.label, ciScope, config.governanceAlerts);
        if (alerts == null) {
          logWarn(
              'MX-905: Governance history does not match the published cuts.');
        } else {
          final url = target.baseUrl;
          await alerts.notify(
              'RC ${from.label} → ${cut.to.label}',
              url.isEmpty
                  ? null
                  : '$url/?view=impact&section=governance&head=${ctx.branchSlug}',
              routes);
          if (alerts.note != null) writeJobSummary('> ${alerts.note}');
        }
      }
    }
    await _autoPrune(null);
    _checkSiteSize(null);
    final url = target.baseUrl;
    writeJobSummary(
      '## Morphix preview published\n\n'
      '${url.isEmpty ? 'Saved as the `morphix-site$scopeSuffix` artifact.' : '- Studio: $url/?compare=0&head=${ctx.branchSlug}&vhead=${ctx.shortSha}'}',
    );
    return 0;
  }

  Future<void> _notifyCut(ImpactCutDiff diff) async {
    final ic = config.impactCenter;
    if (ic.releaseDestinations.isEmpty) return;
    try {
      final base = target.baseUrl;
      final url = base.isEmpty
          ? null
          : Uri.parse('$base/').replace(
              queryParameters: {
                'view': 'impact',
                'section': 'cuts',
                'to': diff.to.id,
                if (diff.from != null) 'from': diff.from!.id,
              },
            ).toString();
      await sendImpactCutDiffReleaseNotifications(
        diff: diff,
        destinations: ic.releaseDestinations,
        studioUrl: url,
        dryRun: ic.notificationsDryRun,
        retryAttempts: 3,
        log: logInfo,
      );
    } on Object {
      // HTTP errors may contain the secret URL.
      logWarn('MX-853: Release notification failed after publication.');
    }
  }

  /// Records an RC / release cut snapshot and computes the consolidated diff
  /// against the previous RC (or [fromRef] when explicitly passed).
  Future<int> cut({
    String? fromRef,
    String? toRef,
    String? label,
    String? outPath,
    bool publish = true,
  }) async {
    try {
      Directory(workDir).createSync(recursive: true);
      final repoRoot = runCapture(
            'git',
            ['rev-parse', '--show-toplevel'],
            workingDirectory: config.rootDir,
          )?.trim() ??
          config.rootDir;
      final resolvedTo = (toRef != null && toRef.trim().isNotEmpty)
          ? toRef.trim()
          : (ctx.branch.isNotEmpty ? ctx.branch : 'HEAD');
      final resolvedLabel = (label != null && label.trim().isNotEmpty)
          ? label.trim()
          : resolvedTo;
      String? commit(String ref) => runCapture(
            'git',
            ['rev-parse', '--verify', '--end-of-options', '$ref^{commit}'],
            workingDirectory: repoRoot,
          );
      final resolvedSha = commit(toRef == null ? 'HEAD' : resolvedTo);
      if (resolvedSha == null || resolvedSha != commit('HEAD')) {
        throw MorphixCiError.of(
          MorphixCiCode.cutRefUnavailable,
          detail: 'Check out the requested target before generating a cut.',
        );
      }
      final isTag = ctx.refType == 'tag' ||
          runCapture(
                'git',
                ['tag', '-l', resolvedTo],
                workingDirectory: repoRoot,
              )?.trim() ==
              resolvedTo;
      final refKind = isTag ? 'tag' : 'branch';

      final head = await _buildHead(Directory('$workDir/cut-head'));
      if (config.graph.enabled) {
        try {
          await _buildGraph(
            packageRoot: config.commandDir,
            workspaceRoot: _gitRoot,
            sha: resolvedSha,
            outFile: '${head.path}/$graphDirName/$graphFileName',
          );
        } on Object catch (e) {
          logWarn('${MorphixCiCode.graphFailed.code}: $e');
        }
      }
      final manifest = _readJsonObject('${head.path}/morphix_manifest.json');
      if (manifest == null) {
        throw MorphixCiError.of(
          MorphixCiCode.impactCenterFailed,
          detail: 'Missing morphix_manifest.json in built cut catalog.',
        );
      }
      final graph = _readJsonObject(
        '${head.path}/$graphDirName/$graphFileName',
      );
      final snapshot = buildCutSnapshot(
        label: resolvedLabel,
        fuzz: await _releaseFuzz(),
        ref: resolvedTo,
        refKind: refKind,
        sha: resolvedSha,
        manifestJson: manifest,
        graphJson: graph,
      );
      final configSummary = buildPublicConfigSummary(config);
      ImpactCutDiff? diff;

      if (publish &&
          config.impactCenter.enabled &&
          config.impactCenter.storage == ImpactCenterStorage.staticSite) {
        await target.updateImpactCenter(
          (store) async {
            diff = await computeAndPersistCut(
              snapshot: snapshot,
              explicitFromRef: fromRef,
              repoRoot: repoRoot,
              staticStore: store,
              configSummary: configSummary,
            );
          },
          message: 'record impact center cut ${snapshot.label}',
        );
      } else if (publish &&
          config.impactCenter.enabled &&
          config.impactCenter.storage == ImpactCenterStorage.api) {
        final apiStore = _apiImpactStore();
        diff = await computeAndPersistCut(
          snapshot: snapshot,
          explicitFromRef: fromRef,
          repoRoot: repoRoot,
          apiStore: apiStore,
          configSummary: configSummary,
        );
      } else {
        diff = await computeAndPersistCut(
          snapshot: snapshot,
          explicitFromRef: fromRef,
          repoRoot: repoRoot,
          configSummary: configSummary,
        );
      }

      if (diff != null) {
        final payload =
            '${const JsonEncoder.withIndent('  ').convert(diff!.toJson())}\n';
        if (outPath != null && outPath.trim().isNotEmpty) {
          final f = File(outPath);
          f.parent.createSync(recursive: true);
          f.writeAsStringSync(payload);
          logInfo('Cut diff written to ${f.path}');
        } else {
          final fromLabel = diff!.from?.label ?? '(initial)';
          stdout.writeln(
            'RC Cut ${diff!.to.label} (from $fromLabel): '
            'risk=${diff!.risk.level}, prs=${diff!.summary.prsCount}, '
            'components=+${diff!.summary.componentsAdded}/'
            '~${diff!.summary.componentsModified}/'
            '-${diff!.summary.componentsRemoved}, '
            'tokens=${diff!.summary.tokensChanged}, '
            'impacted=${diff!.summary.internalImpacted}',
          );
        }
      }
      return 0;
    } on MorphixCiError catch (e) {
      stderr.writeln('\n$e');
      return 1;
    }
  }

  /// Removes the previews whose branch has no open PR any more.
  Future<int> prune({bool dryRun = false}) async {
    logStep('Pruning previews of closed pull requests');
    Directory(workDir).createSync(recursive: true);
    try {
      final stale = await _stalePreviews();
      if (stale.isEmpty) {
        logInfo('Nothing to prune.');
      } else {
        logInfo(
          '${stale.length} preview(s) without an open PR: ${stale.join(', ')}',
        );
      }
      if (dryRun) {
        final bucket = target;
        if (bucket is BucketTarget &&
            config.previews.bucket?.provider == BucketProvider.azure) {
          final runtime = await bucket.azureRuntimeSummary();
          final stats = await bucket.estimateAzureRemoval(stale);
          final size =
              stats.bytesKnown ? '${stats.bytes} bytes' : 'size unavailable';
          final summary =
              'Azure dry run: ${stats.previewCount} verified preview(s), '
              '${stats.fileCount} live blob(s), $size. Nothing was removed. $runtime';
          logInfo(summary);
          writeJobSummary('## Morphix\n\n$summary');
        } else {
          logInfo('Dry run: nothing was removed.');
        }
        return 0;
      }
      final bucket = target;
      if (stale.isEmpty) {
        if (config.impactCenter.enabled) {
          final retention = config.impactCenter.retentionDays;
          final staticUpdate = _safeStaticImpact(
            (store) => store.pruneExpiredPrs(retentionDays: retention),
            null,
          );
          if (staticUpdate != null) {
            await target.updateImpactCenter(
              staticUpdate,
              message: 'prune expired impact center snapshots',
            );
          }
          await _runApiImpact(
            (store) => store.pruneExpiredPrs(retentionDays: retention),
            null,
          );
        }
        if (bucket is BucketTarget) await bucket.pruneAzureRuntimes();
        return 0;
      }
      final closedSlugs = stale.toSet();
      final removed = await target.removeAll(
        stale,
        impactUpdate: _safeStaticImpact(
          (store) => store.markPrsClosedBySlugs(
            closedSlugs: closedSlugs,
            retentionDays: config.impactCenter.retentionDays,
          ),
          null,
        ),
      );
      await _runApiImpact(
        (store) => store.markPrsClosedBySlugs(
          closedSlugs: closedSlugs,
          retentionDays: config.impactCenter.retentionDays,
        ),
        null,
      );
      writeJobSummary(
        '## Morphix\n\nChecked ${stale.length} preview candidate(s).\n\n'
        '${_removalSummary(removed)}',
      );
      if (bucket is BucketTarget) await bucket.pruneAzureRuntimes();
      _checkSiteSize(null);
      return 0;
    } on MorphixCiError catch (e) {
      stderr.writeln('\n$e');
      return 1;
    }
  }

  /// Slugs of published previews whose branch has no open PR. Never the
  /// default branch, nor the branch and base of this run (a branch pushed
  /// before its PR is opened keeps its preview while it runs).
  Future<List<String>> _stalePreviews() async {
    // Slugs first: a preview published by a PR run in the meantime has its
    // PR open before it is published, so the PR list below still has it.
    final published = await target.listSlugs();
    final open = await openPullRequestBranches(ctx);
    if (open == null) {
      throw MorphixCiError.of(
        MorphixCiCode.feedbackPermission,
        detail: 'prune needs the CI token to list open pull requests '
            '(MORPHIX_TOKEN, SYSTEM_ACCESSTOKEN or MORPHIX_GITLAB_TOKEN).',
      );
    }
    final keep = {
      ...open.map(slugify),
      slugify(config.defaultBranch),
      if (ctx.branch.isNotEmpty) ctx.branchSlug,
      if (ctx.baseBranch.isNotEmpty) ctx.baseSlug,
    };
    return [
      for (final slug in published)
        if (!keep.contains(slug)) slug,
    ];
  }

  /// `previews.prune_on_run` on GitHub: removes the previews of branches
  /// without an open PR after this run published. Never fails the run: a
  /// problem becomes the MX-305 note in [notes] (when given) and the log.
  Future<void> _autoPrune(List<String>? notes) async {
    if (!config.previews.pruneOnRun ||
        ctx.provider != CiProvider.github ||
        ctx.isFork ||
        config.previews.target == PreviewTargetKind.artifact) {
      return;
    }
    logStep('Pruning previews of branches without an open pull request');
    try {
      final stale = await _stalePreviews();
      if (stale.isEmpty) {
        logInfo('Nothing to prune.');
        return;
      }
      logInfo('Removing ${stale.length} preview(s): ${stale.join(', ')}');
      final closedSlugs = stale.toSet();
      final removed = await target.removeAll(
        stale,
        impactUpdate: _safeStaticImpact(
          (store) => store.markPrsClosedBySlugs(
            closedSlugs: closedSlugs,
            retentionDays: config.impactCenter.retentionDays,
          ),
          notes,
        ),
      );
      await _runApiImpact(
        (store) => store.markPrsClosedBySlugs(
          closedSlugs: closedSlugs,
          retentionDays: config.impactCenter.retentionDays,
        ),
        notes,
      );
      logInfo(_removalSummary(removed));
    } on Object catch (e) {
      final err = MorphixCiError.of(
        MorphixCiCode.pruneFailed,
        detail: e is MorphixCiError ? e.message : '$e',
      );
      logWarn(err.toString());
      notes?.add('${err.message} ${err.code.fix}');
    }
  }

  String _removalSummary(PreviewRemovalStats stats) {
    if (!stats.bytesKnown) {
      return 'Removed ${stats.previewCount} preview(s); remote byte count unavailable.';
    }
    return 'Removed ${stats.previewCount} preview(s), ${stats.fileCount} file(s), '
        '${stats.bytes} byte(s).';
  }

  /// MX-306 when the published site passed `previews.size_warn_mb`.
  void _checkSiteSize(List<String>? notes) {
    final bytes = target.publishedBytes;
    final limit = config.previews.sizeWarnMb;
    if (bytes == null || limit <= 0) return;
    final mb = (bytes / (1024 * 1024)).round();
    logInfo('Published site: $mb MB.');
    if (mb < limit) return;
    final err = MorphixCiError.of(
      MorphixCiCode.siteSizeWarning,
      detail: '${config.previews.ghPagesBranch} has $mb MB '
          '(warning at $limit MB).',
    );
    logWarn(err.toString());
    if (notes == null) {
      writeJobSummary('## Morphix\n\n⚠️ ${err.message}\n\n${err.code.fix}');
    } else {
      notes.add('${err.message} ${err.code.fix}');
    }
  }

  Future<int> _closed() async {
    logStep('Removing preview ${ctx.branchSlug}');
    if (ctx.branchSlug == slugify(config.defaultBranch)) return 0;
    await target.remove(
      ctx.branchSlug,
      impactUpdate: _safeStaticImpact(
        (store) => store.markPrClosed(
          prNumber: ctx.prNumber,
          merged: ctx.prMerged,
          branchSlug: ctx.branchSlug,
          retentionDays: config.impactCenter.retentionDays,
        ),
        null,
      ),
    );
    await _runApiImpact(
      (store) => store.markPrClosed(
        prNumber: ctx.prNumber,
        merged: ctx.prMerged,
        branchSlug: ctx.branchSlug,
        retentionDays: config.impactCenter.retentionDays,
      ),
      null,
    );
    await _autoPrune(null);
    _checkSiteSize(null);
    return 0;
  }

  Future<int> _review() async {
    final notes = <String>[];
    final headDir = Directory('$workDir/head');

    if (ctx.isFork) {
      await _buildHead(headDir);
      final e = MorphixCiError.of(MorphixCiCode.forkPullRequest);
      logWarn(e.toString());
      writeJobSummary('## Morphix\n\nℹ️ ${e.message}\n\n${e.code.fix}');
      return 0;
    }

    await _buildHead(headDir);
    final headComps = readManifestComponentsIfValid(
          '${headDir.path}/morphix_manifest.json',
          repoPrefix: _configPrefix,
        ) ??
        const <Map<String, Object?>>[];
    final invalid = readInvalidStories('${headDir.path}/morphix_manifest.json');
    if (invalid.isNotEmpty) {
      notes.add(
        '⚠️ ${MorphixCiCode.invalidStories.code}: '
        '${MorphixCiCode.invalidStories.title} '
        '${invalid.map((i) => '`${i['component']}/${i['story']}` (${i['message']})').join('; ')}. '
        '${MorphixCiCode.invalidStories.fix}',
      );
    }

    // Base build: published by the default branch, or built here.
    final baseDir = Directory('$workDir/base');
    var hasBase = false;
    var publishBase = false;
    var hasBaseGraphSource = false;
    if (!config.diff.enabled && config.graph.enabled) {
      logStep('Fetching published Base (${ctx.baseSlug})');
      hasBaseGraphSource = await target.fetchBranch(ctx.baseSlug, baseDir);
    }
    if (config.diff.enabled) {
      final mode = config.diff.baseBuild;
      if (mode != 'local') {
        logStep('Fetching published Base (${ctx.baseSlug})');
        hasBase = await target.fetchBranch(ctx.baseSlug, baseDir);
        if (!hasBase) logInfo('No published Base for ${ctx.baseBranch}.');
      }
      if (!hasBase && mode != 'published') {
        hasBase = await _buildBaseLocally(baseDir, notes);
        publishBase = hasBase;
      } else if (!hasBase) {
        final e = MorphixCiError.of(MorphixCiCode.baseUnavailable);
        logWarn(e.toString());
        notes.add('${e.message} ${e.code.fix}');
      }
    }
    final baseManifestComponents = hasBase
        ? readManifestComponentsIfValid('${baseDir.path}/morphix_manifest.json',
            repoPrefix: _configPrefix)
        : null;
    final baseComps = baseManifestComponents ?? const <Map<String, Object?>>[];
    if (ctx.baseSha.isEmpty && hasBase) {
      ctx = ctx.copyWith(baseSha: _manifestSha(baseDir));
    }

    GovernanceAlerts? governance;
    if (Platform.environment['MORPHIX_PUBLISH_GOVERNANCE_PR'] == 'true') {
      try {
        final bundle = publishGovernancePr(
          dest: headDir,
          sourcePath: '${config.commandDir}/build/morphix/governance-pr.json',
          base: ctx.baseSha,
          head: ctx.sha,
          scope: ciScope,
        );
        governance = GovernanceAlerts.compare(
            bundle, ctx.baseSha, ctx.sha, ciScope, config.governanceAlerts);
      } on MorphixCiError catch (e) {
        logWarn(e.message);
        notes.add('MX-905 · Governança indisponível para esta comparação.');
      }
    }

    // Which components changed.
    final files = gitChangedFiles(config.rootDir, ctx.baseSha, ctx.sha);
    final changes = detectChangedComponents(
      head: headComps,
      base: baseComps,
      changedFiles: files,
      baseAvailable: baseManifestComponents != null,
    );

    // Impact graph. Runs before the visual diff, never stops it.
    final packageFiles =
        config.graph.enabled ? _packageFiles(files) : const <String>[];
    final impact = config.graph.enabled
        ? await _impact(
            headDir: headDir,
            baseDir: baseDir,
            hasBase: hasBase || hasBaseGraphSource,
            changedFiles: files,
            packageFiles: packageFiles,
            componentIds: {for (final c in headComps) '${c['id']}'},
            notes: notes,
          )
        : null;

    // Pixel diff.
    Map<String, Object?>? report;
    if (hasBase) {
      final gitChanged = [
        for (final e in changes.entries)
          if (e.value != ComponentChange.removed) e.key,
      ];
      final targets = _diffTargets(
        impact: impact,
        gitChanged: gitChanged,
        packageFiles: packageFiles,
        notes: notes,
      );
      final ids = config.diff.scope == 'all'
          ? [for (final c in headComps) '${c['id']}']
          : gitChanged;
      // auto also runs with no component in the git diff: a change to a
      // shared token or theme only shows up in the pixels. changed and
      // affected with nothing to compare skip the runner; changed ignores
      // the direct list (only git), so it never starts the runner alone.
      if (ids.isNotEmpty ||
          (targets.scope == 'affected' && targets.direct.isNotEmpty) ||
          (targets.scope != 'changed' && targets.scope != 'affected')) {
        try {
          final runner = await resolveDiffRunner(
            rootDir: config.rootDir,
            workDir: workDir,
            ref: studioRef,
          );
          await runVisualDiff(
            runnerDir: runner.path,
            baseDir: baseDir.path,
            headDir: headDir.path,
            outDir: '${headDir.path}/morphix-diff',
            diff: config.diff,
            componentIds: ids,
            scope: targets.scope,
            directComponentIds: targets.direct,
            meta: {
              'base-branch': ctx.baseBranch,
              'base-slug': ctx.baseSlug,
              'base-sha': ctx.baseSha,
              'head-branch': ctx.branch,
              'head-slug': ctx.branchSlug,
              'head-sha': ctx.sha,
            },
          );
          report = readDiffReport('${headDir.path}/morphix-diff/report.json');
        } on MorphixCiError catch (e) {
          if (e.code == MorphixCiCode.toolMissing ||
              e.code == MorphixCiCode.diffFailed) {
            logWarn(e.toString());
            notes.add('${e.message} ${e.code.fix}');
          } else {
            rethrow;
          }
        }
      } else {
        report = _emptyReport();
      }
    }
    for (final e in ((report?['components'] as Map?) ?? const {}).entries) {
      final v = e.value;
      if (v is Map && v['status'] == 'changed') {
        changes.putIfAbsent('${e.key}', () => ComponentChange.modified);
      }
    }

    // Knob fuzz (docs/plans/knob-fuzz.md): debug test of the Head catalog
    // with boundary knob values. Its own try; never stops the diff.
    final fuzz = config.fuzz.enabled
        ? await _fuzz(
            changes: changes,
            headComps: headComps,
            headDir: headDir,
            baseDir: baseDir,
            hasBase: hasBase,
            notes: notes,
          )
        : null;

    // VoiceOver reading (docs/plans/pages-flows-a11y.md, VO-2): the Head
    // stories read like VoiceOver would, against the published Base reading.
    final a11y = config.a11y.enabled
        ? await _a11y(
            changes: changes,
            headComps: headComps,
            headDir: headDir,
            baseDir: baseDir,
            hasBase: hasBase,
            notes: notes,
          )
        : null;

    // Aggregate review, published next to the manifest. Each axis step
    // (graph, Figma, explanation) adds its part before this point, in its
    // own try, and never stops the visual diff or the publish.
    var review = buildReview(
      sha: ctx.sha,
      baseSha: ctx.baseSha,
      visualEnabled: config.diff.enabled,
      changes: changes,
      report: report,
    );
    // Structural × visual cross-check (G2): null without the visual diff.
    final cross = impact == null ? null : crossImpact(impact, report);
    if (impact != null) {
      review = review.withAxis(
        'impact',
        impactReviewAxis(impact, cross: cross),
        components: impactReviewComponents(impact, cross: cross),
      );
    }
    // Explanation of the code change (deterministic, A0). On with
    // `ai.enabled: true`; nothing leaves the CI machine in this mode.
    final explain = config.ai.enabled
        ? await _explain(
            headDir: headDir,
            files: files,
            changes: changes,
            head: headComps,
            base: baseComps,
            report: report,
            impact: impact,
            notes: notes,
          )
        : null;
    if (explain != null) {
      review = review.withAxis(
        'explain',
        explain.reviewAxis(),
        components: explain.reviewComponents(),
      );
    }
    if (fuzz != null) {
      final result = fuzz.result;
      review = review.withAxis(
        'fuzz',
        fuzzReviewAxis(result, config.fuzz),
        components: result == null ? const {} : fuzzReviewComponents(result),
      );
    }
    if (a11y != null) {
      final cmp = a11y.comparison;
      review = review.withAxis(
        'a11y',
        a11yReviewAxis(cmp, config.a11y),
        components: cmp == null ? const {} : a11yReviewComponents(cmp),
      );
    }
    try {
      writeReview(headDir.path, review);
    } on FileSystemException catch (e) {
      logWarn('Could not write $reviewFileName: ${e.message}');
    }

    // Publish.
    final studio = await _studio();
    final impactPr = _buildPrForReview(
      headDir: headDir,
      headComponents: headComps,
      baseComponents: baseManifestComponents ?? const [],
      changes: changes,
      changedFiles: files,
      impact: impact,
      diffReport: report,
      review: review,
      notes: notes,
    );
    final configSummary =
        config.impactCenter.enabled ? buildPublicConfigSummary(config) : null;
    logStep('Publishing ${ctx.branchSlug} to ${config.previews.target.name}');
    if (publishBase) {
      await target.publish(site: baseDir, slug: ctx.baseSlug, studio: null);
    }
    await target.publish(
      site: headDir,
      slug: ctx.branchSlug,
      studio: studio,
      impactUpdate: impactPr == null
          ? null
          : _safeStaticImpact(
              (store) => store.upsertPr(
                title: config.title,
                defaultBranch: config.defaultBranch,
                retentionDays: config.impactCenter.retentionDays,
                pr: impactPr,
                configSummary: configSummary,
              ),
              notes,
            ),
    );
    if (impactPr != null) {
      await _runApiImpact(
        (store) => store.upsertPr(
          title: config.title,
          defaultBranch: config.defaultBranch,
          retentionDays: config.impactCenter.retentionDays,
          pr: impactPr,
          configSummary: configSummary,
        ),
        notes,
      );
    }
    await _autoPrune(notes);
    _checkSiteSize(notes);

    // Feedback.
    final fb = feedback;
    final labels = fb == null ? <String>{} : await _orEmpty(fb.labels);
    final summary = report == null ? null : DiffSummary.fromReport(report);
    final verdict = evaluateGate(
      diff: config.diff,
      summary: summary,
      approved: labels.contains(config.diff.approvalLabel),
      axes: review.axes,
    );
    final baseUrl = target.baseUrl;
    final previewUrl = fb is GitHubFeedback
        ? await fb.previewUrl(config.previews, baseUrl)
        : baseUrl;
    final links = StudioLinks(
      siteUrl: previewUrl,
      pagesUnavailable: baseUrl.isNotEmpty && previewUrl.isEmpty,
      reviewOrigin: Platform.environment['MORPHIX_REVIEW_ORIGIN'] ?? '',
      ctx: ctx,
      changedIds: changes.keys.toList()..sort(),
    );
    await sendPrNotifications(
      number: ctx.prNumber,
      changedComponents: changes.length,
      risk: impactPr?.risk.level,
      studioUrl: links.hasSite ? links.compare(diff: true) : null,
      destinations: config.impactCenter.prDestinations,
      modes: config.impactCenter.prModes,
      dryRun: config.impactCenter.notificationsDryRun ||
          Platform.environment['MORPHIX_SEND_PR_NOTIFICATIONS'] != 'true',
      log: logInfo,
      retryAttempts: 3,
    );
    final titles = {
      for (final c in headComps) '${c['id']}': '${c['title'] ?? c['id']}',
    };
    final fuzzNote = fuzz == null
        ? null
        : buildFuzzNote(fuzz.result, config.fuzz, titles: titles);
    if (fuzzNote != null) notes.add(fuzzNote);
    final a11yNote = a11y == null
        ? null
        : buildA11yNote(a11y.comparison, config.a11y, titles: titles);
    if (a11yNote != null) notes.add(a11yNote);
    if (governance != null && governance.note != null) {
      notes.add(governance.note!);
      await governance.notify('PR #${ctx.prNumber}',
          links.hasSite ? links.compare(diff: true) : null, routes);
    }
    final impactDetails = buildImpactDetails(
      impact,
      titles: titles,
      cross: cross,
      mermaid: impactMermaidEnabled(config.graph.commentMermaid, ctx.provider),
    );
    final explainDetails = buildExplainDetails(explain);
    final fuzzDetails = buildFuzzDetails(fuzz?.result, titles: titles);
    final a11yDetails = buildA11yDetails(a11y?.comparison, titles: titles);
    final comment = buildPrComment(
      ctx: ctx,
      config: config,
      head: headComps,
      base: baseComps,
      changes: changes,
      report: report,
      verdict: verdict,
      links: links,
      notes: notes,
      axes: review.axes,
      aiSummary: buildAiSummary(explain),
      readingColumn: buildReadingColumn(explain),
      details: [
        if (impactDetails != null) impactDetails,
        if (explainDetails != null) explainDetails,
        if (fuzzDetails != null) fuzzDetails,
        if (a11yDetails != null) a11yDetails,
      ],
    );
    _writeOutputs(comment, verdict, report, review, explain, previewUrl);
    writeJobSummary(comment.replaceFirst(prCommentMarker, ''));

    if (fb == null) {
      final e = MorphixCiError.of(MorphixCiCode.feedbackUnsupported);
      logWarn(e.toString());
      stdout.writeln('\n$comment');
    } else {
      final resolved = verdict.state == GateState.passed ||
          verdict.state == GateState.approved;
      await tryFeedback('PR comment', () async {
        await fb.upsertComment(comment, resolved: resolved);
      });
      await tryFeedback('PR status', () async {
        await fb.setStatus(
          verdict,
          targetUrl: links.hasSite ? links.compare(diff: true) : ctx.runUrl,
        );
      });
    }
    logStep(verdict.title);
    logInfo(verdict.summary);
    return verdict.ok ? 0 : 1;
  }

  /// Runs the knob fuzz on the Head catalog (still resolved from the Head
  /// build) and writes `morphix-fuzz/fuzz.json` into [headDir]. A failure
  /// becomes an MX-251 note and a `failed` axis.
  Future<_FuzzRun> _fuzz({
    required Map<String, ComponentChange> changes,
    required List<Map<String, Object?>> headComps,
    required Directory headDir,
    required Directory baseDir,
    required bool hasBase,
    required List<String> notes,
  }) async {
    final targets = fuzzTargets(
      fuzz: config.fuzz,
      changed: [
        for (final e in changes.entries)
          if (e.value != ComponentChange.removed) e.key,
      ],
      headIds: {for (final c in headComps) '${c['id']}'},
    );
    if (targets != null && targets.isEmpty) {
      logInfo('Knob fuzz: no changed component to fuzz.');
      final result = compareFuzz(
          const FuzzResult(stories: []),
          fuzzSettings(config.fuzz, config.diff),
          hasBase ? File('${baseDir.path}/$fuzzDirName/$fuzzFileName') : null,
          baseSha: ctx.baseSha);
      try {
        writeFuzzReport(headDir.path, result);
      } on FileSystemException catch (e) {
        logWarn('Could not write $fuzzDirName/$fuzzFileName: ${e.message}');
      }
      return _FuzzRun(result);
    }
    logStep(
      'Knob fuzz (${targets == null ? 'all components' : '${targets.length} component(s)'})',
    );
    try {
      final run = await runKnobFuzz(
        catalogPath: hiddenCatalogPath(config.rootDir),
        fuzz: config.fuzz,
        diff: config.diff,
        components: targets,
        rootDir: config.rootDir,
      );
      final result = compareFuzz(run, fuzzSettings(config.fuzz, config.diff),
          hasBase ? File('${baseDir.path}/$fuzzDirName/$fuzzFileName') : null,
          baseSha: ctx.baseSha);
      logInfo(
        '${result.findings} problem(s) in ${result.storiesRun} stories, '
        '${result.casesRun} cases.',
      );
      try {
        writeFuzzReport(headDir.path, result);
      } on FileSystemException catch (e) {
        logWarn('Could not write $fuzzDirName/$fuzzFileName: ${e.message}');
      }
      return _FuzzRun(result);
    } on MorphixCiError catch (e) {
      final err = e.code == MorphixCiCode.fuzzFailed
          ? e
          : MorphixCiError.of(MorphixCiCode.fuzzFailed, detail: e.message);
      logWarn(err.toString());
      notes.add('${err.message} ${err.code.fix}');
      return const _FuzzRun(null);
    } on Object catch (e) {
      final err = MorphixCiError.of(MorphixCiCode.fuzzFailed, detail: '$e');
      logWarn(err.toString());
      notes.add('${err.message} ${err.code.fix}');
      return const _FuzzRun(null);
    }
  }

  /// Reads the Head stories like VoiceOver (still resolved from the Head
  /// build), writes `morphix-a11y/a11y.json` into [headDir] and compares it
  /// with the Base reading published next to the Base preview. A failure
  /// becomes an MX-901 note and a `failed` axis.
  Future<_A11yRun> _a11y({
    required Map<String, ComponentChange> changes,
    required List<Map<String, Object?>> headComps,
    required Directory headDir,
    required Directory baseDir,
    required bool hasBase,
    required List<String> notes,
  }) async {
    final targets = a11yTargets(
      a11y: config.a11y,
      changed: [
        for (final e in changes.entries)
          if (e.value != ComponentChange.removed) e.key,
      ],
      headIds: {for (final c in headComps) '${c['id']}'},
    );
    if (targets != null && targets.isEmpty) {
      logInfo('VoiceOver reading: no changed component to read.');
      return _A11yRun(const A11yComparison(stories: [], baseAvailable: true));
    }
    logStep(
      'VoiceOver reading (${targets == null ? 'all components' : '${targets.length} component(s)'})',
    );
    try {
      final result = await runA11y(
        catalogPath: hiddenCatalogPath(config.rootDir),
        components: targets,
      );
      try {
        writeA11yReport(headDir.path, result);
      } on FileSystemException catch (e) {
        logWarn('Could not write $a11yDirName/$a11yFileName: ${e.message}');
      }
      final base = hasBase
          ? readA11yReport('${baseDir.path}/$a11yDirName/$a11yFileName')
          : null;
      final comparison = compareA11y(result, base);
      logInfo(
        '${comparison.findings} problem(s), ${comparison.newFindings} new, '
        '${comparison.readingChanges} reading change(s) in '
        '${result.stories.length} reading(s).',
      );
      return _A11yRun(comparison);
    } on MorphixCiError catch (e) {
      final err = e.code == MorphixCiCode.a11yFailed
          ? e
          : MorphixCiError.of(MorphixCiCode.a11yFailed, detail: e.message);
      logWarn(err.toString());
      notes.add('${err.message} ${err.code.fix}');
      return const _A11yRun(null);
    } on Object catch (e) {
      final err = MorphixCiError.of(MorphixCiCode.a11yFailed, detail: '$e');
      logWarn(err.toString());
      notes.add('${err.message} ${err.code.fix}');
      return const _A11yRun(null);
    }
  }

  Future<bool> _buildBaseLocally(Directory dest, List<String> notes) async {
    logStep('Building Base locally (${ctx.baseBranch})');
    var sha = ctx.baseSha;
    if (sha.isEmpty && ctx.baseBranch.isNotEmpty) {
      runCapture(
          'git',
          [
            'fetch',
            '--no-tags',
            '--depth',
            '200',
            'origin',
            ctx.baseBranch,
          ],
          workingDirectory: config.rootDir);
      sha = runCapture(
              'git',
              [
                'merge-base',
                'FETCH_HEAD',
                'HEAD',
              ],
              workingDirectory: config.rootDir) ??
          runCapture(
              'git',
              [
                'rev-parse',
                'FETCH_HEAD',
              ],
              workingDirectory: config.rootDir) ??
          '';
      if (sha.isNotEmpty) ctx = ctx.copyWith(baseSha: sha);
    } else if (sha.isNotEmpty) {
      runCapture(
          'git',
          [
            'fetch',
            '--no-tags',
            '--depth',
            '200',
            'origin',
            sha,
          ],
          workingDirectory: config.rootDir);
    }
    if (sha.isEmpty) {
      final e = MorphixCiError.of(
        MorphixCiCode.baseUnavailable,
        detail: 'Could not find the ${ctx.baseBranch} commit.',
      );
      logWarn(e.toString());
      notes.add('${e.message} ${e.code.fix}');
      return false;
    }
    final tree = '$workDir/base-src';
    try {
      deleteIfExists(tree);
      await runStreaming(
        'git',
        ['worktree', 'add', '--detach', tree, sha],
        workingDirectory: config.rootDir,
        failCode: MorphixCiCode.baseBuildFailed,
      );
      final baseRoot = _configPrefix.isEmpty ? tree : '$tree/$_configPrefix';
      if (!Directory(baseRoot).existsSync()) {
        throw MorphixCiError.of(MorphixCiCode.baseUnavailable,
            detail: 'Missing scope directory in Base: $_configPrefix');
      }
      final baseConfig = catalogConfigForRoot(config, baseRoot);
      final web = await buildCatalogWeb(
        restrictedEnvironment: config.restrictedEnvironment,
        catalogPath: prepareCatalog(config, rootDir: baseRoot),
        baseHref: target.baseHref(ctx.baseSlug),
        stamp: _stamp(ctx.baseBranch, sha),
      );
      deleteIfExists(dest.path);
      copyDirectory(web, dest);
      if (config.graph.enabled) {
        try {
          await resolveBaseConsumers(tree, baseConfig.graph.consumers);
          await _buildGraph(
            packageRoot: baseConfig.packageDir.isEmpty
                ? baseRoot
                : '$baseRoot/${baseConfig.packageDir}',
            workspaceRoot: tree,
            sha: sha,
            outFile: '${dest.path}/$graphDirName/$graphFileName',
            consumers: baseConfig.graph.consumers,
          );
        } on Object catch (e) {
          logWarn('${MorphixCiCode.graphFailed.code}: $e');
        }
      }
      return true;
    } on MorphixCiError catch (e) {
      final err = MorphixCiError.of(
        MorphixCiCode.baseBuildFailed,
        detail: e.message,
      );
      logWarn(err.toString());
      notes.add('${err.message} ${err.code.fix}');
      return false;
    } finally {
      runCapture(
          'git',
          [
            'worktree',
            'remove',
            '--force',
            tree,
          ],
          workingDirectory: config.rootDir);
    }
  }

  /// Label added or removed, or `/morphix approve|reset`: re-evaluates the
  /// status from the result stored in the PR comment.
  Future<int> _regate() async {
    final fb = feedback;
    if (fb == null) return 0;
    if (ctx.event == CiEvent.comment) {
      if (fb is! GitHubFeedback) return 0;
      if (await _explainCommand(fb)) return 0;
      final handled = await _approveCommand(fb);
      if (!handled) return 0;
    }
    if (ctx.provider == CiProvider.github && fb is GitHubFeedback) {
      final sha = await fb.headSha();
      if (sha.isNotEmpty) ctx = ctx.copyWith(sha: sha);
    }
    final body = await fb.existingComment();
    final state = body == null ? null : CommentState.parse(body);
    if (body == null || state == null || state.sha != ctx.sha) {
      logInfo('No Morphix result for ${ctx.shortSha} yet; nothing to update.');
      return 0;
    }
    final labels = await fb.labels();
    final verdict = evaluateGate(
      diff: config.diff,
      summary: state.summary,
      approved: labels.contains(config.diff.approvalLabel),
      axes: state.axes,
    );
    final resolved = verdict.state == GateState.passed ||
        verdict.state == GateState.approved;
    await fb.upsertComment(
      replaceVerdictLine(body, verdict),
      resolved: resolved,
    );
    await fb.setStatus(
      verdict,
      targetUrl: state.studioUrl.isEmpty ? ctx.runUrl : state.studioUrl,
    );
    logStep(verdict.title);
    return 0;
  }

  /// Handles `/morphix explain [component]` on GitHub. Returns whether the
  /// comment was that command (handled, allowed or not).
  ///
  /// Never checks out, builds or runs code of the pull request: this event
  /// has the repository secrets even for forks. It reads the explanation
  /// published with the Head preview and the PR diff from the API, and
  /// answers in a separate comment ([explainReplyMarker]).
  Future<bool> _explainCommand(GitHubFeedback fb) async {
    final payloadPath = Platform.environment['GITHUB_EVENT_PATH'];
    if (payloadPath == null || !File(payloadPath).existsSync()) return false;
    final payload = jsonDecode(File(payloadPath).readAsStringSync()) as Map;
    final comment = (payload['comment'] as Map?) ?? const {};
    final match = explainCommandPattern.firstMatch(
      '${comment['body'] ?? ''}'.trim(),
    );
    if (match == null) return false;
    final user = '${(comment['user'] as Map?)?['login'] ?? ''}';
    final commentId = '${comment['id'] ?? ''}';

    final permission = await fb.permissionOf(user);
    if (!const {'admin', 'maintain', 'write'}.contains(permission)) {
      await fb.react(commentId, 'confused');
      await fb.reply(
        '@$user, only collaborators with write access can run '
        '`/morphix explain`.',
      );
      return true;
    }
    await fb.react(commentId, 'eyes');
    if (!config.ai.enabled) {
      await fb.reply(
        'The code explanation is off for this repository '
        '(`ai.enabled: false` in morphix.yaml).',
      );
      return true;
    }

    final sha = await fb.headSha();
    Future<void> answer(
      Map<String, Object?> explain,
      String problem, [
      AiExplainResult? ai,
    ]) =>
        fb.upsertMarkedComment(
          explainReplyMarker,
          buildExplainReply(
              explain: explain, sha: sha, ai: ai, problem: problem),
        );
    const empty = <String, Object?>{'components': <String, Object?>{}};

    final body = await fb.existingComment();
    final state = body == null ? null : CommentState.parse(body);
    if (state == null || sha.isEmpty || state.sha != sha) {
      await answer(
        empty,
        'Morphix has not finished the review of the latest commit yet; '
        'run /morphix explain again after it comments.',
      );
      return true;
    }
    final preview = PublishedPreview.fromStudioUrl(state.studioUrl);
    final published = preview == null
        ? null
        : await fetchPublishedJson(preview.explainUrl(sha));
    if (published == null || '${published['sha'] ?? ''}' != sha) {
      await answer(
        empty,
        'The explanation of this commit was not found in the published '
        'preview (a preview without a public URL, such as previews.target '
        'artifact, cannot be read).',
      );
      return true;
    }
    final query = match.group(1)?.trim() ?? '';
    final explain = selectComponent(published, query);
    if (explain == null) {
      await answer(
        published,
        'No explained component matches "$query"; these are the ones in '
        'this pull request.',
      );
      return true;
    }
    if (!config.ai.narrates) {
      await answer(
        explain,
        'ai.model is empty in morphix.yaml: only the deterministic '
        'explanation is available.',
      );
      return true;
    }
    final key = aiApiKey(config.ai);
    if (key == null) {
      final e = MorphixCiError.of(MorphixCiCode.aiKeyMissing);
      await answer(explain, '${e.message} ${e.code.fix}');
      return true;
    }
    try {
      final pr = config.ai.includePrDescription
          ? await fb.pullRequest()
          : const <String, Object?>{};
      final ai = await narrateExplain(
        explain: explain,
        diffs: diffsFromPullFiles(await fb.pullFiles()),
        config: config.ai,
        provider: createAiProvider(config.ai, apiKey: key),
        prTitle: '${pr['title'] ?? ''}',
        prBody: '${pr['body'] ?? ''}',
      );
      await answer(
        explain,
        ai.called
            ? ''
            : 'No component has a visual change above ai.min_diff_percent; '
                'only the deterministic explanation applies.',
        ai.called ? ai : null,
      );
    } on MorphixCiError catch (e) {
      logWarn(e.toString());
      await answer(explain, '${e.message} ${e.code.fix}');
    } on Object catch (e) {
      final err = MorphixCiError.of(
        MorphixCiCode.aiOutputInvalid,
        detail: '$e',
      );
      logWarn(err.toString());
      await answer(explain, '${err.message} ${err.code.fix}');
    }
    return true;
  }

  /// Handles `/morphix approve` and `/morphix reset` on GitHub. Returns
  /// whether the comment was a Morphix command run by someone allowed.
  Future<bool> _approveCommand(GitHubFeedback fb) async {
    final payloadPath = Platform.environment['GITHUB_EVENT_PATH'];
    if (payloadPath == null || !File(payloadPath).existsSync()) return false;
    final payload = jsonDecode(File(payloadPath).readAsStringSync()) as Map;
    final comment = (payload['comment'] as Map?) ?? const {};
    final body = '${comment['body'] ?? ''}'.trim();
    final match = RegExp(
      r'^/morphix\s+(approve|reset)\b',
      caseSensitive: false,
    ).firstMatch(body);
    if (match == null) return false;
    final action = match.group(1)!.toLowerCase();
    final user = '${(comment['user'] as Map?)?['login'] ?? ''}';
    final commentId = '${comment['id'] ?? ''}';

    final permission = await fb.permissionOf(user);
    if (!const {'admin', 'maintain', 'write'}.contains(permission)) {
      await fb.react(commentId, 'confused');
      await fb.reply(
        '@$user, only collaborators with write access can run '
        '`/morphix $action`.',
      );
      return false;
    }
    if (action == 'approve') {
      await fb.addLabel(config.diff.approvalLabel);
      await fb.react(commentId, '+1');
    } else {
      await fb.removeLabel(config.diff.approvalLabel);
      await fb.react(commentId, 'eyes');
    }
    return true;
  }

  void _writeOutputs(
    String comment,
    GateVerdict verdict,
    Map<String, Object?>? report,
    MorphixReview review,
    ExplainResult? explain,
    String previewUrl,
  ) {
    Directory(_outDir).createSync(recursive: true);
    File('$_outDir/comment.md').writeAsStringSync(comment);
    if (explain != null) {
      File('$_outDir/$explainFileName').writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(explain.toJson()),
      );
    }
    File('$_outDir/report.json').writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert({
        'verdict': verdict.state.name,
        'title': verdict.title,
        'summary': verdict.summary,
        'previewUrl': previewUrl,
        'branch': ctx.branchSlug,
        'sha': ctx.sha,
        'diff': report,
        'review': review.toJson(),
      }),
    );
  }

  ImpactInventory? _buildInventoryForPush(Directory headDir) {
    if (!config.impactCenter.enabled) return null;
    if (ctx.branchSlug != slugify(config.defaultBranch)) return null;
    try {
      final manifest = _readJsonObject(
        '${headDir.path}/morphix_manifest.json',
      );
      if (manifest == null) return null;
      final graph = _readJsonObject(
        '${headDir.path}/$graphDirName/$graphFileName',
      );
      return buildImpactInventory(
        manifestJson: manifest,
        graphJson: graph,
        branch: ctx.branch,
        sha: ctx.shortSha,
      );
    } on Object catch (e) {
      final err = MorphixCiError.of(
        MorphixCiCode.impactCenterFailed,
        detail: '$e',
      );
      logWarn(err.toString());
      return null;
    }
  }

  Future<FuzzResult?> _releaseFuzz([Directory? head]) async {
    if (config.fuzz.enabled) {
      try {
        logStep('Knob fuzz (all components)');
        final run = await runKnobFuzz(
          catalogPath: hiddenCatalogPath(config.rootDir),
          fuzz: config.fuzz,
          diff: config.diff,
          components: null,
          rootDir: config.rootDir,
        );
        final result = FuzzResult(
          stories: run.stories,
          done: run.done,
          truncated: run.truncated,
          storiesRun: run.storiesRun,
          casesRun: run.casesRun,
          elapsedMs: run.elapsedMs,
          settings: fuzzSettings(config.fuzz, config.diff),
        );
        if (head != null) {
          writeFuzzReport(head.path, result, fullCoverage: true, sha: ctx.sha);
        }
        return result;
      } on Object catch (e) {
        logWarn('${MorphixCiCode.fuzzFailed.code}: $e');
      }
    }
    return null;
  }

  ImpactCutSnapshot? _buildCutSnapshotForPush(
      Directory headDir, FuzzResult? fuzz) {
    if (!config.impactCenter.enabled || !config.impactCenter.cuts.enabled) {
      return null;
    }
    if (!matchesCutRefPattern(
      ctx.branch,
      config.impactCenter.cuts.refPatterns,
    )) {
      return null;
    }
    try {
      final manifest = _readJsonObject(
        '${headDir.path}/morphix_manifest.json',
      );
      if (manifest == null) return null;
      final graph = _readJsonObject(
        '${headDir.path}/$graphDirName/$graphFileName',
      );
      return buildCutSnapshot(
        fuzz: fuzz,
        label: ctx.branch,
        ref: ctx.branch,
        refKind: ctx.refType == 'tag' ? 'tag' : 'branch',
        sha: ctx.sha,
        manifestJson: manifest,
        graphJson: graph,
      );
    } on Object catch (e) {
      final err = MorphixCiError.of(
        MorphixCiCode.impactCenterFailed,
        detail: '$e',
      );
      logWarn(err.toString());
      return null;
    }
  }

  Future<ImpactCutDiff> computeAndPersistCut({
    required ImpactCutSnapshot snapshot,
    void Function(ImpactCutDiff)? onNewCut,
    A11yResult? reading,
    String? explicitFromRef,
    required String repoRoot,
    StaticImpactStore? staticStore,
    ApiImpactStore? apiStore,
    Map<String, Object?>? configSummary,
  }) async {
    final existingIndex = staticStore != null
        ? staticStore.readIndexSync()
        : (apiStore != null ? await apiStore.readIndex() : null);

    final previousRun = existingIndex?.cuts.where((entry) {
      if (entry['id'] != snapshot.id) return false;
      final sha = entry['sha'];
      if (sha == snapshot.sha) return true;
      // Older indexes stored abbreviated SHAs. Require an unambiguous commit.
      return sha is String &&
          RegExp(r'^[a-f0-9]{7,39}$').hasMatch(sha) &&
          snapshot.sha.startsWith(sha) &&
          runCapture(
                'git',
                ['rev-parse', '--verify', '--end-of-options', '$sha^{commit}'],
                workingDirectory: repoRoot,
              ) ==
              snapshot.sha;
    }).firstOrNull;
    final replay = previousRun != null && explicitFromRef == null;
    if (replay) {
      // Keep links from later reports valid and preserve chronological order.
      snapshot = ImpactCutSnapshot.fromJson({
        ...snapshot.toJson(),
        'sha': previousRun['sha'],
        'createdAt': previousRun['createdAt'] ?? snapshot.createdAt,
      });
    }
    Map<String, Object?>? prevEntry;
    if (existingIndex != null && existingIndex.cuts.isNotEmpty) {
      if (explicitFromRef != null && explicitFromRef.trim().isNotEmpty) {
        final targetSlug = cutSlugify(explicitFromRef);
        for (final c in existingIndex.cuts) {
          if ('${c['ref'] ?? ''}' == explicitFromRef.trim() ||
              '${c['id'] ?? ''}' == targetSlug ||
              '${c['label'] ?? ''}' == explicitFromRef.trim()) {
            prevEntry = c;
            break;
          }
        }
      } else {
        for (final c in existingIndex.cuts) {
          if (replay
              ? c['id'] == previousRun['previousCutId']
              : c['id'] != snapshot.id) {
            prevEntry = c;
            break;
          }
        }
      }
    }

    final fromRef =
        (explicitFromRef != null && explicitFromRef.trim().isNotEmpty)
            ? explicitFromRef.trim()
            : ('${prevEntry?['ref'] ?? ''}'.isNotEmpty
                ? '${prevEntry!['ref']}'
                : replay
                    ? null
                    : findPreviousMatchingGitTag(
                        repoRoot: repoRoot,
                        currentRef: snapshot.ref,
                        patterns: config.impactCenter.cuts.refPatterns,
                      ));

    ImpactCutSnapshot? fromSnapshot;
    final prevId = '${prevEntry?['id'] ?? ''}';
    if (prevId.isNotEmpty) {
      final raw = staticStore != null
          ? staticStore.readCutSnapshotJsonSync(prevId)
          : (apiStore != null
              ? await apiStore.readCutSnapshotJson(prevId)
              : null);
      if (raw != null) {
        try {
          fromSnapshot = ImpactCutSnapshot.fromJson(raw);
        } on Object catch (e) {
          logWarn(
            MorphixCiError.of(
              MorphixCiCode.cutRefUnavailable,
              detail: 'Could not parse saved cut "$prevId": $e',
            ).toString(),
          );
        }
      }
    } else if (fromRef != null && fromRef.isNotEmpty) {
      logWarn(
        MorphixCiError.of(
          MorphixCiCode.cutRefUnavailable,
          detail: 'Previous ref "$fromRef" has no saved cut snapshot yet; '
              'PRs and changed files are extracted from Git history.',
        ).toString(),
      );
    }

    final knownPrs = staticStore?.readAllPrDetailsSync() ?? const {};
    final range = extractCutGitRange(
      repoRoot: repoRoot,
      fromRef: fromSnapshot?.sha ?? fromRef,
      toRef: snapshot.sha.isNotEmpty ? snapshot.sha : snapshot.ref,
      knownPrs: knownPrs,
    );

    final prsByComponent = <String, List<String>>{};
    for (final pr in range.prs) {
      final detail = knownPrs[pr.number];
      if (detail == null) continue;
      for (final comp in detail.changedComponents) {
        final list = prsByComponent[comp.id] ??= <String>[];
        if (!list.contains(pr.number)) list.add(pr.number);
      }
    }

    final diff = buildCutDiff(
      from: fromSnapshot,
      to: snapshot,
      riskConfig: config.impactCenter.risk,
      historyAvailable: range.available,
      prs: range.prs,
      commitsCount: range.commitsCount,
      authorsCount: range.authors.length,
      changedFiles: range.changedFiles,
      prsByComponent: prsByComponent,
    );

    // A retried push must not reorder the release history or notify again.
    if (replay && onNewCut != null && previousRun['historyAvailable'] != null) {
      return diff;
    }
    final stem = fromSnapshot == null
        ? snapshot.id
        : '${fromSnapshot.id}__${snapshot.id}';
    final diffFile = '$stem.json';
    final reportFile = '$stem.md';
    final indexEntry = diff.toIndexEntry(
      refKind: snapshot.refKind,
      createdAt: snapshot.createdAt,
      diffFile: diffFile,
    );

    final ImpactStore? store = staticStore ?? apiStore;
    if (store != null) {
      final payload = diff.toJson();
      final markdown = StringBuffer(buildCutMarkdownReport(diff));
      if (reading != null) {
        final failed = reading.stories.where((s) => s.error != null).length;
        payload['a11y'] = {
          'scope': 'target',
          'stories': reading.stories.length,
          'failedStories': failed,
          'findings': reading.findingCount,
          'byKind': reading.countsByKind,
          'details': [
            for (final story in reading.stories)
              if (story.findings.isNotEmpty || story.error != null)
                {
                  'component': story.component,
                  'story': story.story,
                  'textScale': story.textScale,
                  'failed': story.error != null,
                  'findings': [for (final f in story.findings) f.toJson()],
                },
          ],
        };
        markdown
          ..writeln('\n## Acessibilidade da versão alvo\n')
          ..writeln('Cenários avaliados: ${reading.stories.length - failed}. '
              'Falhas de execução: $failed. Achados: ${reading.findingCount}.')
          ..writeln('Sem comparação de acessibilidade com a versão anterior.');
        for (final entry in reading.countsByKind.entries) {
          markdown.writeln('- ${entry.key}: ${entry.value}');
        }
      }
      await store.writeCut(
        title: config.title,
        defaultBranch: config.defaultBranch,
        retentionDays: config.impactCenter.retentionDays,
        maxCuts: config.impactCenter.cuts.maxCuts,
        cutId: snapshot.id,
        snapshotJson: snapshot.toJson(),
        indexEntry: {...indexEntry, 'reportFile': reportFile},
        diffJson: payload,
        reportMarkdown: markdown.toString(),
        reportFile: reportFile,
        diffFile: diffFile,
        configSummary: configSummary,
      );
      if (previousRun == null) onNewCut?.call(diff);
    }
    return diff;
  }

  ImpactPrDetail? _buildPrForReview({
    required Directory headDir,
    required List<Map<String, Object?>> headComponents,
    required List<Map<String, Object?>> baseComponents,
    required Map<String, ComponentChange> changes,
    required List<String> changedFiles,
    required GraphImpact? impact,
    required Map<String, Object?>? diffReport,
    required MorphixReview review,
    required List<String> notes,
  }) {
    if (!config.impactCenter.enabled) return null;
    try {
      final graph = _readJsonObject(
        '${headDir.path}/$graphDirName/$graphFileName',
      );
      return buildImpactPrDetail(
        ctx: ctx,
        riskConfig: config.impactCenter.risk,
        headComponents: headComponents,
        baseComponents: baseComponents,
        changes: changes,
        changedFiles: changedFiles,
        impact: impact,
        graphJson: graph,
        diffReport: diffReport,
        review: review,
        previewAvailable: true,
      );
    } on Object catch (e) {
      final err = MorphixCiError.of(
        MorphixCiCode.impactCenterFailed,
        detail: '$e',
      );
      logWarn(err.toString());
      notes.add('${err.message} ${err.code.fix}');
      return null;
    }
  }

  ImpactStoreUpdate? _safeStaticImpact(
    Future<void> Function(StaticImpactStore store) fn,
    List<String>? notes,
  ) {
    if (!config.impactCenter.enabled ||
        config.impactCenter.storage != ImpactCenterStorage.staticSite) {
      return null;
    }
    return (store) async {
      try {
        await fn(store);
      } on Object catch (e) {
        final err = MorphixCiError.of(
          MorphixCiCode.impactCenterFailed,
          detail: e is MorphixCiError ? e.message : '$e',
        );
        logWarn(err.toString());
        notes?.add('${err.message} ${err.code.fix}');
      }
    };
  }

  ApiImpactStore? _apiImpactStore() {
    if (!config.impactCenter.enabled ||
        config.impactCenter.storage != ImpactCenterStorage.api) {
      return null;
    }
    final token = resolvedSecret(
      Platform.environment[config.impactCenter.apiTokenEnv],
    );
    return ApiImpactStore(apiUrl: config.impactCenter.apiUrl, token: token);
  }

  Future<void> _runApiImpact(
    Future<void> Function(ApiImpactStore store) fn,
    List<String>? notes,
  ) async {
    final store = _apiImpactStore();
    if (store == null) return;
    try {
      await fn(store);
    } on Object catch (e) {
      final err = MorphixCiError.of(
        MorphixCiCode.impactCenterFailed,
        detail: e is MorphixCiError ? e.message : '$e',
      );
      logWarn(err.toString());
      notes?.add('${err.message} ${err.code.fix}');
    }
  }

  Map<String, Object?>? _readJsonObject(String path) {
    final file = File(path);
    if (!file.existsSync()) return null;
    try {
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! Map) return null;
      return {for (final e in decoded.entries) '${e.key}': e.value};
    } on Object {
      return null;
    }
  }
}

Future<Set<String>> _orEmpty(Future<Set<String>> Function() read) async {
  try {
    return await read();
  } on MorphixCiError catch (e) {
    logWarn('Could not read PR labels: $e');
    return <String>{};
  }
}

/// [dir] relative to [repoRoot] (`packages/ds`), or empty when it is the
/// root or outside it.
String _repoRelative(String repoRoot, String dir) {
  String norm(String p) {
    final d = Directory(p);
    final real = d.existsSync() ? d.resolveSymbolicLinksSync() : p;
    return real.replaceAll(r'\', '/').replaceAll(RegExp(r'/+$'), '');
  }

  final root = norm(repoRoot);
  final path = norm(dir);
  return path.startsWith('$root/') ? path.substring(root.length + 1) : '';
}

String _manifestSha(Directory dir) {
  final f = File('${dir.path}/morphix_manifest.json');
  if (!f.existsSync()) return '';
  try {
    final m = jsonDecode(f.readAsStringSync()) as Map;
    return '${(m['build'] as Map?)?['sha'] ?? ''}';
  } on Object {
    return '';
  }
}

Map<String, Object?> _emptyReport() => {
      'summary': {
        'changedComponents': 0,
        'changedStories': 0,
        'totalStories': 0,
        'maxContentDiffPercent': 0,
      },
      'components': <String, Object?>{},
    };

/// Outcome of the VoiceOver reading step; [comparison] is null when it
/// failed.
class _A11yRun {
  const _A11yRun(this.comparison);

  final A11yComparison? comparison;
}

/// Outcome of the knob fuzz step; [result] is null when it failed.
class _FuzzRun {
  const _FuzzRun(this.result);

  final FuzzResult? result;
}
