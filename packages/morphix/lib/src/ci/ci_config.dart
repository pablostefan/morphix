import 'dart:io';

import 'ci_errors.dart';
import 'ci_tokens.dart' show TokenCategories;
import 'ci_yaml.dart';

/// Where branch previews (Studio + Flutter build + diff images) are stored.
enum PreviewTargetKind { ghPages, bucket, artifact }

/// Storage service behind a `bucket` target.
enum BucketProvider { s3, r2, azure, gcs }

class BucketConfig {
  const BucketConfig({
    required this.provider,
    required this.name,
    this.prefix = '',
    this.region = '',
    this.endpoint = '',
    this.account = '',
  });

  final BucketProvider provider;

  /// Bucket name (S3, R2, GCS) or container name (Azure Blob).
  final String name;

  /// Optional folder inside the bucket, without leading or trailing slash.
  final String prefix;
  final String region;

  /// Custom S3 endpoint. Required for R2:
  /// `https://<account-id>.r2.cloudflarestorage.com`.
  final String endpoint;

  /// Azure storage account name.
  final String account;
}

class PreviewsConfig {
  const PreviewsConfig({
    this.target = PreviewTargetKind.ghPages,
    this.publicUrl = '',
    this.ghPagesBranch = 'gh-pages',
    this.bucket,
    this.shareRuntime = true,
    this.pruneDuplicateCanvasKit = false,
    this.pruneStaleAssets = false,
    this.pruneUnusedRuntimes = false,
    this.pruneOnRun = true,
    this.sizeWarnMb = 800,
  });

  final PreviewTargetKind target;

  /// Public base URL where the previews are served (no trailing slash).
  /// Empty for gh-pages means `https://<owner>.github.io/<repo>`.
  final String publicUrl;
  final String ghPagesBranch;
  final BucketConfig? bucket;

  /// Share CanvasKit between previews by engine revision on gh-pages
  /// and by content digest on Azure Blob.
  final bool shareRuntime;

  /// Azure only. Remove verified per-PR duplicates after runtime migration.
  final bool pruneDuplicateCanvasKit;
  final bool pruneStaleAssets;
  final bool pruneUnusedRuntimes;

  /// GitHub only: every `ci run` also removes the previews whose branch has
  /// no open pull request. A failure there is a note (MX-305), never an
  /// error of the run.
  final bool pruneOnRun;

  /// gh-pages only: size of the published site, in MB, above which the run
  /// adds the MX-306 note (GitHub Pages refuses sites over 1 GB). 0 turns
  /// the warning off.
  final int sizeWarnMb;
}

class DiffConfig {
  const DiffConfig({
    this.enabled = true,
    this.themes = const ['light', 'dark'],
    this.width = 600,
    this.height = 380,
    this.textScale = 1.0,
    this.scale = 4,
    this.threshold = 0.12,
    this.minDiffPercent = 0.01,
    this.maxAllowedPercent = 0,
    this.failOnChanges = false,
    this.approvalLabel = 'morphix-approved',
    this.scope = 'auto',
    this.baseBuild = 'auto',
    this.affectedOnGlobal = 'all',
  });

  final bool enabled;
  final List<String> themes;
  final int width;
  final int height;
  final double textScale;

  /// Device pixel ratio of the captures (1 to 4). 4 keeps them razor-sharp on retina.
  final int scale;
  final double threshold;
  final double minDiffPercent;
  final double maxAllowedPercent;
  final bool failOnChanges;
  final String approvalLabel;

  /// `auto`, `changed`, `all` or `affected` (needs `graph.enabled`; without
  /// the impact graph the CI falls back to `auto` with MX-803).
  final String scope;

  /// How the Base build is obtained: `published` (from the preview target),
  /// `local` (build the base commit in a git worktree) or `auto` (published,
  /// falling back to local).
  final String baseBuild;

  /// What `scope: affected` compares when a global node (theme,
  /// `graph.globals`) changed or is reached: `all` (every component, the
  /// default: the theme reaches widgets that never call `Theme.of`) or
  /// `readers` (only the components the graph links to the global).
  final String affectedOnGlobal;
}

/// Impact graph axis (docs/plans/impact-graph.md).
class GraphConfig {
  const GraphConfig({
    this.enabled = false,
    this.maxDepth = 3,
    this.globals = const [],
    this.consumers = const [],
    this.commentMermaid = 'auto',
  });

  final bool enabled;

  /// How many dependency hops the impact follows (>= 1).
  final int maxDepth;

  /// Extra declaration names (or ids) treated as global nodes.
  final List<String> globals;

  /// Package directories relative to the Git workspace root whose app code
  /// should be included as graph consumers.
  final List<String> consumers;

  /// `auto` (GitHub and GitLab), `always` or `never`: whether the Impact
  /// block of the PR comment carries a Mermaid diagram.
  final String commentMermaid;
}

/// Design-token check of the AI PR context (`ai.token_check`).
class TokenCheckConfig {
  const TokenCheckConfig({
    this.enabled = true,
    this.colorDistance = 10.0,
    this.classes = const <String, String>{},
  });

  final bool enabled;

  /// Largest color distance for which a token is suggested as the nearest.
  final double colorDistance;

  /// Extra token classes: class name -> `spacing|radius|color|duration`.
  final Map<String, String> classes;
}

/// AI PR context axis (docs/plans/ai-pr-context.md).
///
/// `enabled` turns on the deterministic explanation (A0, nothing leaves the
/// CI). A non-empty [model] lets a provider rewrite that explanation (A1,
/// BYOK): on every PR with `mode: auto`, or on `/morphix explain` with
/// `mode: on_demand` (default). The key is read only from the environment
/// variable named in [apiKeyEnv], never from the file.
class AiConfig {
  const AiConfig({
    this.enabled = false,
    this.tokenCheck = const TokenCheckConfig(),
    this.triageLargeStoryPercent = 50.0,
    this.mode = AiModes.onDemand,
    this.provider = AiProviders.anthropic,
    this.model = '',
    this.apiKeyEnv = 'MORPHIX_AI_KEY',
    this.baseUrl = '',
    this.language = 'pt-BR',
    this.images = false,
    this.maxComponents = 8,
    this.maxInputTokens = 40000,
    this.minDiffPercent = 0.5,
    this.includePrDescription = true,
    this.redact = defaultAiRedact,
    this.effort = '',
  });

  final bool enabled;
  final TokenCheckConfig tokenCheck;

  /// A story whose content diff reaches this % counts as large in the triage.
  final double triageLargeStoryPercent;

  /// One of [AiModes].
  final String mode;

  /// One of [AiProviders].
  final String provider;

  /// Model name sent to the provider. Empty: deterministic only.
  final String model;

  /// Name of the environment variable that holds the provider key.
  final String apiKeyEnv;

  /// Provider endpoint override (company proxy). Empty: provider default.
  final String baseUrl;

  /// Language of the narrated text (the comment structure stays English).
  final String language;

  /// Send Base/Head/Diff images to the model. Not used in A1.
  final bool images;

  /// Components narrated per PR (largest visual diff first).
  final int maxComponents;

  /// Estimated input tokens per PR; evidence is cut to fit.
  final int maxInputTokens;

  /// Only components whose visual diff reaches this % are narrated.
  final double minDiffPercent;

  /// Send the PR title and description (as untrusted data).
  final bool includePrDescription;

  /// Globs of files whose diff is never sent to the provider.
  final List<String> redact;

  /// Provider effort hint (`low`, `medium`, `high`...). Empty: the default.
  final String effort;

  /// A provider may rewrite the deterministic text.
  bool get narrates => enabled && model.isNotEmpty;

  /// The rewrite runs on every PR (not only on `/morphix explain`).
  bool get narratesOnEveryPr => narrates && mode == AiModes.auto;
}

/// Values of `ai.mode`.
abstract final class AiModes {
  static const onDemand = 'on_demand';
  static const auto = 'auto';
  static const all = [onDemand, auto];
}

/// Values of `ai.provider`. `compatible` (OpenAI-style API) arrives in A2.
abstract final class AiProviders {
  static const anthropic = 'anthropic';
  static const all = [anthropic];
}

/// Default `ai.redact` globs (docs/plans/ai-pr-context.md).
const defaultAiRedact = ['**/*.env', 'lib/**/secrets/**'];

/// Figma comparison axis. Only the on/off switch is read in this phase; the
/// remaining keys belong to `docs/plans/figma-comparison.md`.
class FigmaConfig {
  const FigmaConfig({this.enabled = false});

  final bool enabled;
}

/// Knob fuzz axis (docs/plans/knob-fuzz.md): renders every story with
/// boundary knob values, narrow widths and large text in a debug test and
/// reports overflows and layout errors.
class FuzzConfig {
  const FuzzConfig({
    this.enabled = false,
    this.gate = FuzzGates.warn,
    this.scope = FuzzScopes.changed,
    this.maxStories = 30,
    this.maxCases = 12,
    this.timeoutSeconds = 300,
    this.textScale = 2.0,
    this.narrowWidth = 320,
    this.longTextLength = 160,
    this.kinds = FuzzKinds.all,
  });

  final bool enabled;

  /// `warn` (default: comment only, status unchanged) or `block`.
  final String gate;

  /// `changed` (components changed in the pull request) or `all`.
  final String scope;

  /// Stories fuzzed per run (>= 1).
  final int maxStories;

  /// Cases per story (>= 1).
  final int maxCases;

  /// Time budget of the test; the process is killed 60 s later.
  final int timeoutSeconds;

  /// Text scale of the large-text cases (> 1).
  final double textScale;

  /// Width of the narrow cases, in logical pixels. The normal width is the
  /// one of `diff.viewport`.
  final int narrowWidth;

  /// Length of the long text used for text knobs.
  final int longTextLength;

  /// Kinds of problem that count as findings (see [FuzzKinds]).
  final List<String> kinds;

  bool get blocks => gate == FuzzGates.block;
}

abstract final class FuzzGates {
  static const warn = 'warn';
  static const block = 'block';
  static const all = [warn, block];
}

abstract final class FuzzScopes {
  static const changed = 'changed';
  static const all = 'all';
  static const values = [changed, all];
}

/// Kinds of problem the knob fuzz reports.
abstract final class FuzzKinds {
  /// `A RenderFlex overflowed by ...` and other overflow reports.
  static const overflow = 'overflow';

  /// Other errors of the rendering library (unbounded constraints, ...).
  static const layout = 'layout';

  /// Any other error thrown while building, laying out or painting.
  static const exception = 'exception';

  static const all = [overflow, layout, exception];
}

/// The VoiceOver reading axis (docs/plans/pages-flows-a11y.md, VO-2).
class A11yConfig {
  const A11yConfig({
    this.enabled = false,
    this.gate = A11yGates.warn,
    this.scope = A11yScopes.changed,
  });

  final bool enabled;

  /// `warn` (default: comment only, status unchanged) or `block`, which
  /// blocks only on findings the pull request **introduces** (present in
  /// the Head reading and absent from the Base).
  final String gate;

  /// `changed` (components changed in the pull request) or `all`.
  final String scope;

  bool get blocks => gate == A11yGates.block;
}

abstract final class A11yGates {
  static const warn = 'warn';
  static const block = 'block';
  static const all = [warn, block];
}

abstract final class A11yScopes {
  static const changed = 'changed';
  static const all = 'all';
  static const values = [changed, all];
}

/// Values of `impact_center.storage`.
abstract final class ImpactCenterStorage {
  static const String staticSite = 'static';
  static const String api = 'api';
  static const List<String> values = [staticSite, api];
}

/// Values of `impact_center.notifications.teams.on_pr`.
abstract final class TeamsPrNotifyMode {
  static const String always = 'always';
  static const String changedOnly = 'changed_only';
  static const String highRisk = 'high_risk';
  static const String never = 'never';
  static const List<String> values = [always, changedOnly, highRisk, never];
}

class ImpactRiskConfig {
  const ImpactRiskConfig({
    this.mediumImpacted = 5,
    this.highImpacted = 25,
  });

  final int mediumImpacted;
  final int highImpacted;
}

class ImpactCutsConfig {
  const ImpactCutsConfig({
    this.enabled = true,
    this.refPatterns = const ['v*-rc.*', 'rc/*', 'release/*'],
    this.maxCuts = 30,
  });

  final bool enabled;
  final List<String> refPatterns;
  final int maxCuts;
}

class TeamsNotificationConfig {
  const TeamsNotificationConfig({
    this.enabled = false,
    this.webhookEnv = 'MORPHIX_TEAMS_WEBHOOK',
    this.onPr = TeamsPrNotifyMode.always,
    this.onCut = true,
    this.maxItems = 8,
  });

  final bool enabled;
  final String webhookEnv;
  final String onPr;
  final bool onCut;
  final int maxItems;
}

/// Impact Center axis (docs/plans/impact-center.md).
class ImpactCenterConfig {
  const ImpactCenterConfig({
    this.enabled = false,
    this.storage = ImpactCenterStorage.staticSite,
    this.apiUrl = '',
    this.apiTokenEnv = 'MORPHIX_IMPACT_TOKEN',
    this.retentionDays = 90,
    this.risk = const ImpactRiskConfig(),
    this.cuts = const ImpactCutsConfig(),
    this.teams = const TeamsNotificationConfig(),
    this.releaseDestinations = const {},
    this.prDestinations = const {},
    this.prModes = const {},
    this.notificationsDryRun = true,
  });

  final bool enabled;
  final String storage;
  final String apiUrl;
  final String apiTokenEnv;
  final int retentionDays;
  final ImpactRiskConfig risk;
  final ImpactCutsConfig cuts;
  final TeamsNotificationConfig teams;
  final Map<String, List<String>> releaseDestinations;
  final Map<String, List<String>> prDestinations;
  final Map<String, String> prModes;
  final bool notificationsDryRun;
}

class MorphixCiConfig {
  const MorphixCiConfig({
    required this.rootDir,
    this.restrictedEnvironment = false,
    this.packageDir = '',
    this.title = 'Design System Catalog',
    this.defaultBranch = 'main',
    this.widgetsDirs = const [],
    this.diff = const DiffConfig(),
    this.previews = const PreviewsConfig(),
    this.graph = const GraphConfig(),
    this.governance = const {},
    this.governanceAlerts = const [],
    this.ai = const AiConfig(),
    this.figma = const FigmaConfig(),
    this.fuzz = const FuzzConfig(),
    this.a11y = const A11yConfig(),
    this.impactCenter = const ImpactCenterConfig(),
  });

  final bool restrictedEnvironment;

  /// Repository root (where `morphix.yaml` lives).
  final String rootDir;

  /// Package with `morphix` in its pubspec, where `dart run morphix` runs.
  /// Relative to [rootDir]; empty is the root. Read by `doctor` and by the
  /// CI templates (to find where to run the CLI).
  final String packageDir;

  /// Title of the generated catalog app.
  final String title;
  final String defaultBranch;
  final List<String> widgetsDirs;
  final DiffConfig diff;
  final PreviewsConfig previews;
  final GraphConfig graph;
  final Map<String, Object?> governance;
  final List<String> governanceAlerts;
  final AiConfig ai;
  final FigmaConfig figma;
  final FuzzConfig fuzz;
  final A11yConfig a11y;
  final ImpactCenterConfig impactCenter;

  /// Folder where the CI runs `flutter pub get` and `dart run morphix`.
  String get commandDir =>
      packageDir.isEmpty ? rootDir : _join(rootDir, packageDir);

  static MorphixCiConfig load(String configPath) {
    final file = File(configPath);
    if (!file.existsSync()) {
      throw MorphixCiError.of(
        MorphixCiCode.configMissing,
        detail: 'Not found: $configPath',
      );
    }
    final root = file.parent.absolute.path;
    return fromYaml(file.readAsStringSync(), rootDir: root);
  }

  static MorphixCiConfig fromYaml(String yaml, {required String rootDir}) {
    final map = parseYamlSubset(yaml);
    final governance = _map(map['governance']);
    // YAML scalars arrive as strings. Leave unknown values for strict
    // validation by the optional governance command.
    final deprecated = _str(governance['deprecated']).toLowerCase();
    final diff = _map(map['diff']);
    final previews = _map(map['previews']);

    final themes = _list(diff['themes'])
        .map((e) => e.toLowerCase())
        .where((e) => e == 'light' || e == 'dark')
        .toSet()
        .toList();
    final viewport = RegExp(r'^(\d+)\s*[xX×]\s*(\d+)$')
        .firstMatch(_str(diff['viewport']));

    final targetRaw = _str(previews['target'], 'gh-pages').toLowerCase();
    final target = switch (targetRaw) {
      'gh-pages' || 'pages' || 'github-pages' => PreviewTargetKind.ghPages,
      'bucket' => PreviewTargetKind.bucket,
      'artifact' || 'artifacts' => PreviewTargetKind.artifact,
      _ => throw MorphixCiError.of(
        MorphixCiCode.configInvalid,
        detail:
            'previews.target "$targetRaw" must be gh-pages, bucket or '
            'artifact.',
      ),
    };

    BucketConfig? bucket;
    final bucketMap = _map(previews['bucket']);
    if (target == PreviewTargetKind.bucket) {
      final providerRaw = _str(bucketMap['provider'], 's3').toLowerCase();
      final provider = switch (providerRaw) {
        's3' || 'aws' => BucketProvider.s3,
        'r2' || 'cloudflare-r2' || 'cloudflare' => BucketProvider.r2,
        'azure' || 'azure-blob' => BucketProvider.azure,
        'gcs' || 'google' => BucketProvider.gcs,
        _ => throw MorphixCiError.of(
          MorphixCiCode.configInvalid,
          detail:
              'previews.bucket.provider "$providerRaw" must be s3, r2, '
              'azure or gcs.',
        ),
      };
      final name = _str(bucketMap['name']);
      if (name.isEmpty) {
        throw MorphixCiError.of(
          MorphixCiCode.configInvalid,
          detail: 'previews.bucket.name is required for target bucket.',
        );
      }
      if (_str(previews['public_url']).isEmpty) {
        throw MorphixCiError.of(
          MorphixCiCode.configInvalid,
          detail:
              'previews.public_url is required for target bucket, so the '
              'PR comment can link to the previews.',
        );
      }
      bucket = BucketConfig(
        provider: provider,
        name: name,
        prefix: _trimSlashes(_str(bucketMap['prefix'])),
        region: _str(bucketMap['region']),
        endpoint: _str(bucketMap['endpoint']),
        account: _str(bucketMap['account']),
      );
    }

    final restricted = _flag(
      map.containsKey('restricted_environment')
          ? _str(map['restricted_environment'])
          : 'false',
      'restricted_environment',
    );
    if (restricted && target != PreviewTargetKind.artifact) {
      if (bucket == null || bucket.provider != BucketProvider.azure) {
        throw MorphixCiError.of(MorphixCiCode.configInvalid,
            detail: 'restricted_environment requires artifact or Azure Blob.');
      }
      final url = Uri.tryParse(_str(previews['public_url']));
      final validContainer = bucket.name == r'$web' ||
          (RegExp(r'^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$').hasMatch(bucket.name) &&
              !bucket.name.contains('--'));
      if (!validContainer ||
          !RegExp(r'^[a-z0-9]{3,24}$').hasMatch(bucket.account) ||
          url == null ||
          url.scheme != 'https' ||
          url.host.isEmpty ||
          url.userInfo.isNotEmpty ||
          url.hasQuery ||
          url.hasFragment ||
          _str(previews['public_url']).contains(r'$(')) {
        throw MorphixCiError.of(MorphixCiCode.configInvalid,
            detail: 'Check previews.bucket.name, previews.bucket.account '
                'and previews.public_url '
                '(HTTPS without credentials, query or fragment).');
      }
    }

    return MorphixCiConfig(
      restrictedEnvironment: restricted,
      rootDir: rootDir,
      governanceAlerts: _list(map['governance_alerts']),
      governance: {
        ...governance,
        if (deprecated == 'true' || deprecated == 'false')
          'deprecated': deprecated == 'true',
      },
      packageDir: _trimSlashes(_str(map['package_dir'])),
      title: _str(map['title'], 'Design System Catalog'),
      defaultBranch: _str(map['default_branch'], 'main'),
      widgetsDirs: _list(map['widgets_dirs']).map(_trimSlashes).toList(),
      diff: DiffConfig(
        enabled: _bool(diff['enabled'], true),
        themes: themes.isEmpty ? const ['light', 'dark'] : themes,
        width: int.tryParse(viewport?.group(1) ?? '') ?? 600,
        height: int.tryParse(viewport?.group(2) ?? '') ?? 380,
        textScale: _double(diff['text_scale'], 1),
        scale: _double(diff['scale'], 4).round().clamp(1, 4),
        threshold: _double(diff['threshold'], 0.12),
        minDiffPercent: _double(diff['min_diff_percent'], 0.01),
        maxAllowedPercent: _double(diff['max_allowed_percent'], 0),
        failOnChanges: _bool(diff['fail_on_changes'], false),
        approvalLabel: _str(diff['approval_label'], 'morphix-approved'),
        scope: switch (_str(diff['scope'], 'auto')) {
          'changed' => 'changed',
          'all' => 'all',
          'affected' => 'affected',
          _ => 'auto',
        },
        affectedOnGlobal: _affectedOnGlobal(diff['affected_on_global']),
        baseBuild: switch (_str(diff['base_build'], 'auto')) {
          'published' => 'published',
          'local' => 'local',
          _ => 'auto',
        },
      ),
      previews: PreviewsConfig(
        target: target,
        publicUrl: _str(previews['public_url']).replaceAll(RegExp(r'/+$'), ''),
        ghPagesBranch: _str(previews['branch'], 'gh-pages'),
        bucket: bucket,
        shareRuntime: _bool(previews['share_runtime'], true),
        pruneDuplicateCanvasKit: _bool(previews['prune_duplicate_canvaskit'], false),
        pruneStaleAssets: _bool(previews['prune_stale_assets'], false),
        pruneUnusedRuntimes: _bool(previews['prune_unused_runtimes'], false),
        pruneOnRun: _bool(previews['prune_on_run'], true),
        sizeWarnMb: _sizeWarnMb(previews['size_warn_mb']),
      ),
      graph: _graphConfig(map['graph']),
      ai: _aiConfig(map['ai']),
      figma: FigmaConfig(enabled: _axisEnabled(map['figma'], 'figma')),
      fuzz: _fuzzConfig(map['fuzz']),
      a11y: _a11yConfig(map['a11y']),
      impactCenter: _impactCenterConfig(map['impact_center']),
    );
  }
}

int _sizeWarnMb(Object? value) {
  final raw = _str(value);
  if (raw.isEmpty) return 800;
  final v = int.tryParse(raw);
  if (v == null || v < 0) {
    throw MorphixCiError.of(
      MorphixCiCode.configInvalid,
      detail: 'previews.size_warn_mb "$raw" must be an integer >= 0.',
    );
  }
  return v;
}

Map<String, Object?> _map(Object? value) =>
    value is Map<String, Object?> ? value : const <String, Object?>{};

List<String> _list(Object? value) {
  if (value is List) {
    return value
        .map((e) => e?.toString().trim() ?? '')
        .where((e) => e.isNotEmpty)
        .toList();
  }
  if (value is String && value.trim().isNotEmpty) return [value.trim()];
  return const [];
}

String _str(Object? value, [String fallback = '']) {
  if (value == null || value is Map || value is List) return fallback;
  final s = value.toString().trim();
  return s.isEmpty ? fallback : s;
}

bool _bool(Object? value, bool fallback) {
  final s = _str(value).toLowerCase();
  if (s.isEmpty) return fallback;
  return s == 'true' || s == 'yes' || s == '1' || s == 'on';
}

bool _axisEnabled(Object? block, String key) {
  if (block == null || (block is String && block.trim().isEmpty)) return false;
  if (block is! Map<String, Object?>) {
    throw MorphixCiError.of(
      MorphixCiCode.configInvalid,
      detail: '$key must be a map with an "enabled: true|false" key.',
    );
  }
  final raw = _str(block['enabled']);
  if (raw.isEmpty) return false;
  return switch (raw.toLowerCase()) {
    'true' || 'yes' || 'on' || '1' => true,
    'false' || 'no' || 'off' || '0' => false,
    _ => throw MorphixCiError.of(
      MorphixCiCode.configInvalid,
      detail: '$key.enabled "$raw" must be true or false.',
    ),
  };
}

String _affectedOnGlobal(Object? value) {
  final raw = _str(value, 'all').toLowerCase();
  if (raw != 'all' && raw != 'readers') {
    throw MorphixCiError.of(
      MorphixCiCode.configInvalid,
      detail: 'diff.affected_on_global "$raw" must be all or readers.',
    );
  }
  return raw;
}

GraphConfig _graphConfig(Object? block) {
  final enabled = _axisEnabled(block, 'graph');
  final map = _map(block);
  final depthRaw = _str(map['max_depth']);
  final maxDepth = depthRaw.isEmpty ? 3 : int.tryParse(depthRaw);
  if (maxDepth == null || maxDepth < 1) {
    throw MorphixCiError.of(
      MorphixCiCode.configInvalid,
      detail: 'graph.max_depth "$depthRaw" must be an integer >= 1.',
    );
  }
  final mermaid = _str(map['comment_mermaid'], 'auto').toLowerCase();
  if (mermaid != 'auto' && mermaid != 'always' && mermaid != 'never') {
    throw MorphixCiError.of(
      MorphixCiCode.configInvalid,
      detail:
          'graph.comment_mermaid "$mermaid" must be auto, always or '
          'never.',
    );
  }
  return GraphConfig(
    enabled: enabled,
    maxDepth: maxDepth,
    globals: _list(map['globals']),
    consumers: _consumerPaths(map['consumers']),
    commentMermaid: mermaid,
  );
}

List<String> _consumerPaths(Object? value) {
  final paths = _list(value);
  return [for (final path in paths) _consumerPath(path)];
}

String _consumerPath(String value) {
  final path = value.replaceAll('\\', '/');
  if (path.isEmpty ||
      path.startsWith('/') ||
      RegExp(r'^[A-Za-z]:').hasMatch(path)) {
    _invalidConsumerPath(value);
  }
  final parts = <String>[];
  for (final part in path.split('/')) {
    if (part.isEmpty || part == '.') continue;
    if (part == '..') {
      if (parts.isEmpty) _invalidConsumerPath(value);
      parts.removeLast();
    } else {
      parts.add(part);
    }
  }
  if (parts.isEmpty) _invalidConsumerPath(value);
  return parts.join('/');
}

Never _invalidConsumerPath(String value) => throw MorphixCiError.of(
      MorphixCiCode.configInvalid,
      detail: 'graph.consumers path "$value" must be a directory relative to '
          'the Git workspace root.',
    );

AiConfig _aiConfig(Object? block) {
  final enabled = _axisEnabled(block, 'ai');
  final map = _map(block);
  final triage = _map(map['triage']);
  final percentRaw = _str(triage['large_story_percent']);
  final percent = percentRaw.isEmpty ? 50.0 : double.tryParse(percentRaw);
  if (percent == null || percent <= 0 || percent > 100) {
    throw MorphixCiError.of(
      MorphixCiCode.configInvalid,
      detail:
          'ai.triage.large_story_percent "$percentRaw" must be a number '
          'in (0, 100].',
    );
  }
  final mode = _str(map['mode'], AiModes.onDemand).toLowerCase();
  if (!AiModes.all.contains(mode)) {
    throw MorphixCiError.of(
      MorphixCiCode.configInvalid,
      detail: 'ai.mode "$mode" must be one of ${AiModes.all.join(', ')}.',
    );
  }
  final provider = _str(map['provider'], AiProviders.anthropic).toLowerCase();
  if (!AiProviders.all.contains(provider)) {
    throw MorphixCiError.of(
      MorphixCiCode.configInvalid,
      detail:
          'ai.provider "$provider" must be one of '
          '${AiProviders.all.join(', ')} (compatible arrives later).',
    );
  }
  final keyEnv = _str(map['api_key_env'], 'MORPHIX_AI_KEY');
  if (!RegExp(r'^[A-Za-z_][A-Za-z0-9_]{0,127}$').hasMatch(keyEnv)) {
    // Never echo the value: it may be a key pasted in the wrong place.
    throw MorphixCiError.of(
      MorphixCiCode.configInvalid,
      detail:
          'ai.api_key_env must be the NAME of an environment variable '
          '(e.g. MORPHIX_AI_KEY), never the key itself.',
    );
  }
  final baseUrl = _str(map['base_url']).replaceAll(RegExp(r'/+$'), '');
  if (baseUrl.isNotEmpty) {
    final uri = Uri.tryParse(baseUrl);
    final local =
        uri != null &&
        uri.scheme == 'http' &&
        const {'localhost', '127.0.0.1', '::1'}.contains(uri.host);
    if (uri == null ||
        !(uri.scheme == 'https' || local) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      throw MorphixCiError.of(
        MorphixCiCode.configInvalid,
        detail:
            'ai.base_url must be an https URL without credentials '
            '(http only for localhost).',
      );
    }
  }
  int intIn(String key, int fallback, int min) {
    final raw = _str(map[key]);
    final v = raw.isEmpty ? fallback : int.tryParse(raw);
    if (v == null || v < min) {
      throw MorphixCiError.of(
        MorphixCiCode.configInvalid,
        detail: 'ai.$key "$raw" must be an integer >= $min.',
      );
    }
    return v;
  }

  bool boolKey(String key, bool fallback) {
    final raw = _str(map[key]);
    return raw.isEmpty ? fallback : _flag(raw, 'ai.$key');
  }

  final minRaw = _str(map['min_diff_percent']);
  final minPct = minRaw.isEmpty ? 0.5 : double.tryParse(minRaw);
  if (minPct == null || minPct < 0 || minPct > 100) {
    throw MorphixCiError.of(
      MorphixCiCode.configInvalid,
      detail: 'ai.min_diff_percent "$minRaw" must be a number in [0, 100].',
    );
  }
  final effort = _str(map['effort']).toLowerCase();
  if (effort.isNotEmpty &&
      !const {'low', 'medium', 'high', 'xhigh', 'max'}.contains(effort)) {
    throw MorphixCiError.of(
      MorphixCiCode.configInvalid,
      detail: 'ai.effort "$effort" must be low, medium, high, xhigh or max.',
    );
  }
  final redactRaw = map['redact'];
  return AiConfig(
    enabled: enabled,
    tokenCheck: _tokenCheckConfig(map['token_check']),
    triageLargeStoryPercent: percent,
    mode: mode,
    provider: provider,
    model: _str(map['model']),
    apiKeyEnv: keyEnv,
    baseUrl: baseUrl,
    language: _str(map['language'], 'pt-BR'),
    images: boolKey('images', false),
    maxComponents: intIn('max_components', 8, 1),
    maxInputTokens: intIn('max_input_tokens', 40000, 2000),
    minDiffPercent: minPct,
    includePrDescription: boolKey('include_pr_description', true),
    redact: redactRaw == null ? defaultAiRedact : _list(redactRaw),
    effort: effort,
  );
}

A11yConfig _a11yConfig(Object? block) {
  final enabled = _axisEnabled(block, 'a11y');
  final map = _map(block);
  String oneOf(String key, String fallback, List<String> values) {
    final v = _str(map[key], fallback).toLowerCase();
    if (!values.contains(v)) {
      throw MorphixCiError.of(
        MorphixCiCode.configInvalid,
        detail: 'a11y.$key "$v" must be ${values.join(' or ')}.',
      );
    }
    return v;
  }

  return A11yConfig(
    enabled: enabled,
    gate: oneOf('gate', A11yGates.warn, A11yGates.all),
    scope: oneOf('scope', A11yScopes.changed, A11yScopes.values),
  );
}

FuzzConfig _fuzzConfig(Object? block) {
  final enabled = _axisEnabled(block, 'fuzz');
  final map = _map(block);
  String oneOf(String key, String fallback, List<String> values) {
    final v = _str(map[key], fallback).toLowerCase();
    if (!values.contains(v)) {
      throw MorphixCiError.of(
        MorphixCiCode.configInvalid,
        detail: 'fuzz.$key "$v" must be ${values.join(' or ')}.',
      );
    }
    return v;
  }

  int intIn(String key, int fallback, int min, int max) {
    final raw = _str(map[key]);
    final v = raw.isEmpty ? fallback : int.tryParse(raw);
    if (v == null || v < min || v > max) {
      throw MorphixCiError.of(
        MorphixCiCode.configInvalid,
        detail: 'fuzz.$key "$raw" must be an integer in [$min, $max].',
      );
    }
    return v;
  }

  final scaleRaw = _str(map['text_scale']);
  final scale = scaleRaw.isEmpty ? 2.0 : double.tryParse(scaleRaw);
  if (scale == null || scale <= 1 || scale > 5) {
    throw MorphixCiError.of(
      MorphixCiCode.configInvalid,
      detail: 'fuzz.text_scale "$scaleRaw" must be a number in (1, 5].',
    );
  }
  final kinds = map['kinds'] == null
      ? FuzzKinds.all
      : _list(map['kinds']).map((k) => k.toLowerCase()).toList();
  for (final k in kinds) {
    if (!FuzzKinds.all.contains(k)) {
      throw MorphixCiError.of(
        MorphixCiCode.configInvalid,
        detail: 'fuzz.kinds "$k" must be one of ${FuzzKinds.all.join(', ')}.',
      );
    }
  }
  return FuzzConfig(
    enabled: enabled,
    gate: oneOf('gate', FuzzGates.warn, FuzzGates.all),
    scope: oneOf('scope', FuzzScopes.changed, FuzzScopes.values),
    maxStories: intIn('max_stories', 30, 1, 1000),
    maxCases: intIn('max_cases', 12, 1, 100),
    timeoutSeconds: intIn('timeout_seconds', 300, 10, 3600),
    textScale: scale,
    narrowWidth: intIn('narrow_width', 320, 80, 4000),
    longTextLength: intIn('long_text_length', 160, 10, 5000),
    kinds: kinds.toSet().toList(),
  );
}

TokenCheckConfig _tokenCheckConfig(Object? block) {
  if (block == null) return const TokenCheckConfig();
  if (block is! Map<String, Object?>) {
    return TokenCheckConfig(enabled: _flag(_str(block), 'ai.token_check'));
  }
  final enabledRaw = _str(block['enabled']);
  final distanceRaw = _str(block['color_distance']);
  final distance = distanceRaw.isEmpty ? 10.0 : double.tryParse(distanceRaw);
  if (distance == null || distance <= 0) {
    throw MorphixCiError.of(
      MorphixCiCode.configInvalid,
      detail:
          'ai.token_check.color_distance "$distanceRaw" must be a number '
          '> 0.',
    );
  }
  final classes = <String, String>{};
  for (final entry in _map(block['classes']).entries) {
    final category = _str(entry.value).toLowerCase();
    if (!TokenCategories.all.contains(category)) {
      throw MorphixCiError.of(
        MorphixCiCode.configInvalid,
        detail:
            'ai.token_check.classes.${entry.key} "$category" must be one '
            'of ${TokenCategories.all.join(', ')}.',
      );
    }
    classes[entry.key] = category;
  }
  return TokenCheckConfig(
    enabled: enabledRaw.isEmpty
        ? true
        : _flag(enabledRaw, 'ai.token_check.enabled'),
    colorDistance: distance,
    classes: classes,
  );
}

ImpactCenterConfig _impactCenterConfig(Object? block) {
  if (block == null) return const ImpactCenterConfig();
  final enabled = _axisEnabled(block, 'impact_center');
  final map = _map(block);

  Map<String, Object?> nestedMap(Object? value, String path) {
    if (value == null) return const <String, Object?>{};
    if (value is! Map<String, Object?>) {
      throw MorphixCiError.of(
        MorphixCiCode.configInvalid,
        detail: '$path must be a map.',
      );
    }
    return value;
  }

  int intMin(
    Map<String, Object?> source,
    String key,
    int fallback,
    int min,
    String prefix,
  ) {
    final raw = _str(source[key]);
    final v = raw.isEmpty ? fallback : int.tryParse(raw);
    if (v == null || v < min) {
      throw MorphixCiError.of(
        MorphixCiCode.configInvalid,
        detail: '$prefix.$key "$raw" must be an integer >= $min.',
      );
    }
    return v;
  }

  final storage = _str(
    map['storage'],
    ImpactCenterStorage.staticSite,
  ).toLowerCase();
  if (!ImpactCenterStorage.values.contains(storage)) {
    throw MorphixCiError.of(
      MorphixCiCode.configInvalid,
      detail: 'impact_center.storage "$storage" must be '
          '${ImpactCenterStorage.values.join(' or ')}.',
    );
  }

  final apiUrl = _str(map['api_url']).replaceAll(RegExp(r'/+$'), '');
  if (enabled && storage == ImpactCenterStorage.api && apiUrl.isEmpty) {
    throw MorphixCiError.of(
      MorphixCiCode.configInvalid,
      detail: 'impact_center.api_url is required when storage is api.',
    );
  }
  if (apiUrl.isNotEmpty &&
      !apiUrl.startsWith('https://') &&
      !apiUrl.startsWith('http://')) {
    throw MorphixCiError.of(
      MorphixCiCode.configInvalid,
      detail: 'impact_center.api_url "$apiUrl" must start with https:// or '
          'http://.',
    );
  }

  final apiTokenEnv = _str(map['api_token_env'], 'MORPHIX_IMPACT_TOKEN');
  final retentionDays = intMin(map, 'retention_days', 90, 0, 'impact_center');

  final riskMap = nestedMap(map['risk'], 'impact_center.risk');
  final mediumImpacted = intMin(
    riskMap,
    'medium_impacted',
    5,
    0,
    'impact_center.risk',
  );
  final highImpacted = intMin(
    riskMap,
    'high_impacted',
    25,
    0,
    'impact_center.risk',
  );
  if (highImpacted < mediumImpacted) {
    throw MorphixCiError.of(
      MorphixCiCode.configInvalid,
      detail: 'impact_center.risk.high_impacted ($highImpacted) must be >= '
          'medium_impacted ($mediumImpacted).',
    );
  }

  final cutsMap = nestedMap(map['cuts'], 'impact_center.cuts');
  final cutsEnabledRaw = _str(cutsMap['enabled']);
  final cutsEnabled = cutsEnabledRaw.isEmpty
      ? true
      : _flag(cutsEnabledRaw, 'impact_center.cuts.enabled');
  final cutsRefPatterns = cutsMap['ref_patterns'] == null
      ? const ['v*-rc.*', 'rc/*', 'release/*']
      : _list(cutsMap['ref_patterns']);
  final maxCuts = intMin(cutsMap, 'max_cuts', 30, 1, 'impact_center.cuts');

  final notificationsMap = nestedMap(
    map['notifications'],
    'impact_center.notifications',
  );
  final teamsMap = nestedMap(
    notificationsMap['teams'],
    'impact_center.notifications.teams',
  );
  final teamsEnabledRaw = _str(teamsMap['enabled']);
  final teamsEnabled = teamsEnabledRaw.isEmpty
      ? false
      : _flag(teamsEnabledRaw, 'impact_center.notifications.teams.enabled');
  final webhookEnv = _str(teamsMap['webhook_env'], 'MORPHIX_TEAMS_WEBHOOK');
  final onPr = _str(
    teamsMap['on_pr'],
    TeamsPrNotifyMode.always,
  ).toLowerCase();
  if (!TeamsPrNotifyMode.values.contains(onPr)) {
    throw MorphixCiError.of(
      MorphixCiCode.configInvalid,
      detail: 'impact_center.notifications.teams.on_pr "$onPr" must be '
          '${TeamsPrNotifyMode.values.join(' or ')}.',
    );
  }
  final onCutRaw = _str(teamsMap['on_cut']);
  final onCut = onCutRaw.isEmpty
      ? true
      : _flag(onCutRaw, 'impact_center.notifications.teams.on_cut');
  final maxItems = intMin(
    teamsMap,
    'max_items',
    8,
    1,
    'impact_center.notifications.teams',
  );

  final destinations = <String, List<String>>{};
  final prDestinations = <String, List<String>>{};
  final prModes = <String, String>{};
  for (final provider in ['teams', 'slack', 'webhook']) {
    final key = 'impact_center.notifications.$provider';
    final settings = nestedMap(notificationsMap[provider], key);
    if (!_flag(_str(settings['enabled'], 'false'), '$key.enabled')) {
      continue;
    }
    final names = settings.containsKey('webhook_envs')
        ? _list(settings['webhook_envs'])
        : [
            _str(
                settings['webhook_env'],
                provider == 'webhook'
                    ? 'MORPHIX_RELEASE_WEBHOOK'
                    : 'MORPHIX_${provider.toUpperCase()}_WEBHOOK')
          ];
    if (_flag(_str(settings['on_cut'], 'true'), '$key.on_cut')) {
      destinations[provider] = names.toSet().toList();
    }
    if (provider != 'webhook') {
      final mode =
          _str(settings['on_pr'], TeamsPrNotifyMode.always).toLowerCase();
      if (!TeamsPrNotifyMode.values.contains(mode)) {
        throw MorphixCiError.of(MorphixCiCode.configInvalid,
            detail:
                '$key.on_pr must be ${TeamsPrNotifyMode.values.join(' or ')}.');
      }
      if (mode != TeamsPrNotifyMode.never) {
        prDestinations[provider] = names.toSet().toList();
        prModes[provider] = mode;
      }
    }
  }

  return ImpactCenterConfig(
    enabled: enabled,
    storage: storage,
    apiUrl: apiUrl,
    apiTokenEnv: apiTokenEnv,
    retentionDays: retentionDays,
    risk: ImpactRiskConfig(
      mediumImpacted: mediumImpacted,
      highImpacted: highImpacted,
    ),
    cuts: ImpactCutsConfig(
      enabled: cutsEnabled,
      refPatterns: cutsRefPatterns,
      maxCuts: maxCuts,
    ),
    releaseDestinations: destinations,
    prDestinations: prDestinations,
    prModes: prModes,
    notificationsDryRun: _flag(
      _str(notificationsMap['dry_run'], 'true'),
      'impact_center.notifications.dry_run',
    ),
    teams: TeamsNotificationConfig(
      enabled: teamsEnabled,
      webhookEnv: webhookEnv,
      onPr: onPr,
      onCut: onCut,
      maxItems: maxItems,
    ),
  );
}

bool _flag(String raw, String key) => switch (raw.toLowerCase()) {
  'true' || 'yes' || 'on' || '1' => true,
  'false' || 'no' || 'off' || '0' => false,
  _ => throw MorphixCiError.of(
    MorphixCiCode.configInvalid,
    detail: '$key "$raw" must be true or false.',
  ),
};

double _double(Object? value, double fallback) =>
    double.tryParse(_str(value)) ?? fallback;

String _trimSlashes(String s) =>
    s.replaceAll(RegExp(r'^\./'), '').replaceAll(RegExp(r'^/+|/+$'), '');

String _join(String a, String b) {
  if (b.isEmpty) return a;
  if (b.startsWith('/')) return b;
  return a.endsWith('/') ? '$a$b' : '$a/$b';
}
