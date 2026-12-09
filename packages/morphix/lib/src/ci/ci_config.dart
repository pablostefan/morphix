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
  });

  final PreviewTargetKind target;

  /// Public base URL where the previews are served (no trailing slash).
  /// Empty for gh-pages means `https://<owner>.github.io/<repo>`.
  final String publicUrl;
  final String ghPagesBranch;
  final BucketConfig? bucket;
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
    this.commentMermaid = 'auto',
  });

  final bool enabled;

  /// How many dependency hops the impact follows (>= 1).
  final int maxDepth;

  /// Extra declaration names (or ids) treated as global nodes.
  final List<String> globals;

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
class AiConfig {
  const AiConfig({
    this.enabled = false,
    this.tokenCheck = const TokenCheckConfig(),
    this.triageLargeStoryPercent = 50.0,
  });

  final bool enabled;
  final TokenCheckConfig tokenCheck;

  /// A story whose content diff reaches this % counts as large in the triage.
  final double triageLargeStoryPercent;
}

/// Figma comparison axis. Only the on/off switch is read in this phase; the
/// remaining keys belong to `docs/plans/figma-comparison.md`.
class FigmaConfig {
  const FigmaConfig({this.enabled = false});

  final bool enabled;
}

class MorphixCiConfig {
  const MorphixCiConfig({
    required this.rootDir,
    this.packageDir = '',
    this.title = 'Design System Catalog',
    this.defaultBranch = 'main',
    this.widgetsDirs = const [],
    this.diff = const DiffConfig(),
    this.previews = const PreviewsConfig(),
    this.graph = const GraphConfig(),
    this.ai = const AiConfig(),
    this.figma = const FigmaConfig(),
  });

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
  final AiConfig ai;
  final FigmaConfig figma;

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
    final diff = _map(map['diff']);
    final previews = _map(map['previews']);

    final themes = _list(diff['themes'])
        .map((e) => e.toLowerCase())
        .where((e) => e == 'light' || e == 'dark')
        .toSet()
        .toList();
    final viewport = RegExp(
      r'^(\d+)\s*[xX×]\s*(\d+)$',
    ).firstMatch(_str(diff['viewport']));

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

    return MorphixCiConfig(
      rootDir: rootDir,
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
      ),
      graph: _graphConfig(map['graph']),
      ai: _aiConfig(map['ai']),
      figma: FigmaConfig(enabled: _axisEnabled(map['figma'], 'figma')),
    );
  }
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
    commentMermaid: mermaid,
  );
}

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
  return AiConfig(
    enabled: enabled,
    tokenCheck: _tokenCheckConfig(map['token_check']),
    triageLargeStoryPercent: percent,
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
