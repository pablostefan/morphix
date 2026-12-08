import 'dart:io';

/// Summary of files generated or preserved by [runMorphixInit].
class MorphixInitResult {
  const MorphixInitResult({
    required this.createdFiles,
    required this.skippedFiles,
    required this.detectedWidgetsDirs,
    required this.catalogDir,
    this.packageDir = '',
    required this.defaultBranch,
    required this.workflowRef,
    this.ci = MorphixInitCi.github,
    this.notes = const [],
  });

  final List<String> createdFiles;
  final List<String> skippedFiles;
  final List<String> detectedWidgetsDirs;

  /// Legacy catalog app folder; empty in hidden-catalog mode (the default).
  final String catalogDir;

  /// Package where `dart run morphix` runs (hidden mode); empty = root.
  final String packageDir;
  final String defaultBranch;
  final String workflowRef;

  /// CI the pipeline file was written for.
  final MorphixInitCi ci;

  /// Steps the user still has to do by hand (printed by the CLI).
  final List<String> notes;
}

/// CI platforms `morphix init` writes a pipeline for.
enum MorphixInitCi {
  github,
  azure,
  gitlab,
  none;

  static MorphixInitCi? parse(String value) => switch (value.toLowerCase()) {
    'github' || 'gh' => MorphixInitCi.github,
    'azure' || 'azure-devops' || 'ado' => MorphixInitCi.azure,
    'gitlab' => MorphixInitCi.gitlab,
    'none' => MorphixInitCi.none,
    _ => null,
  };

  /// Guesses the CI from files in [rootDir]. Defaults to GitHub.
  static MorphixInitCi detect(Directory rootDir) {
    bool has(String name) => File('${rootDir.path}/$name').existsSync();
    if (has('.gitlab-ci.yml')) return MorphixInitCi.gitlab;
    if (has('azure-pipelines.yml') || has('azure-pipelines.yaml')) {
      return MorphixInitCi.azure;
    }
    return MorphixInitCi.github;
  }
}

String _joinPath(String a, String b) {
  final sep = Platform.pathSeparator;
  final left = a.endsWith(sep) ? a.substring(0, a.length - 1) : a;
  final right = b.startsWith('/') ? b.substring(1) : b;
  return '$left$sep${right.replaceAll('/', sep)}';
}

/// Auto-detects Flutter widget source folders in [rootDir].
List<String> detectWidgetsDirs(
  Directory rootDir, {
  String excludeCatalogDir = 'morphix_ds_catalog',
}) {
  final detected = <String>[];
  final excludedTopDirs = <String>{
    excludeCatalogDir.split('/').first,
    '.git',
    '.dart_tool',
    'build',
    'studio',
    'tools',
    'docs',
    'scripts',
  };

  void addIfDirExists(String relativePosix) {
    final dir = Directory(_joinPath(rootDir.path, relativePosix));
    if (dir.existsSync() && !detected.contains(relativePosix)) {
      detected.add(relativePosix);
    }
  }

  addIfDirExists('lib/src/widgets');
  addIfDirExists('lib/widgets');

  final packagesDir = Directory(_joinPath(rootDir.path, 'packages'));
  if (packagesDir.existsSync()) {
    final pkgEntries = packagesDir.listSync().whereType<Directory>().toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final pkg in pkgEntries) {
      final name = pkg.uri.pathSegments.where((s) => s.isNotEmpty).lastOrNull;
      if (name == null || name.startsWith('.')) continue;
      addIfDirExists('packages/$name/lib/src/widgets');
      addIfDirExists('packages/$name/lib/widgets');
    }
  }

  if (rootDir.existsSync()) {
    final topEntries = rootDir.listSync().whereType<Directory>().toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final entry in topEntries) {
      final name = entry.uri.pathSegments.where((s) => s.isNotEmpty).lastOrNull;
      if (name == null ||
          name.startsWith('.') ||
          name == 'packages' ||
          excludedTopDirs.contains(name)) {
        continue;
      }
      addIfDirExists('$name/lib/src/widgets');
      addIfDirExists('$name/lib/widgets');
    }
  }

  if (detected.isEmpty) {
    detected.add('lib/src/widgets');
  }
  return detected;
}

/// Scaffolds `morphix.yaml`, the CI pipeline for [ci] (detected from the
/// repository when null), and optionally a starter preview catalog.
MorphixInitResult runMorphixInit({
  required Directory rootDir,
  String? catalogDir,
  String? packageDir,
  String defaultBranch = 'main',
  String workflowRef = 'main',
  MorphixInitCi? ci,
  bool withExample = false,
  bool force = false,
}) {
  final effectiveCi = ci ?? MorphixInitCi.detect(rootDir);
  final notes = <String>[];
  String clean(String v) =>
      v.replaceAll('\\', '/').replaceAll(RegExp(r'^/+|/+\$'), '');
  // Hidden catalog is the default: only an explicit catalogDir keeps the
  // legacy committed catalog app.
  final effectiveCatalogDir = catalogDir == null ? '' : clean(catalogDir);
  final hidden = effectiveCatalogDir.isEmpty;
  final effectiveBranch = defaultBranch.trim().isEmpty
      ? 'main'
      : defaultBranch.trim();
  final effectiveRef = workflowRef.trim().isEmpty ? 'main' : workflowRef.trim();

  final detectedWidgetsDirs = detectWidgetsDirs(
    rootDir,
    excludeCatalogDir: hidden ? 'morphix_ds_catalog' : effectiveCatalogDir,
  );

  // Package that holds `morphix` as dev_dependency: explicit, else the
  // package of the first widgets dir when it is not the root.
  var effectivePackageDir = packageDir == null ? '' : clean(packageDir);
  if (hidden && effectivePackageDir.isEmpty && packageDir == null) {
    final first = detectedWidgetsDirs.first;
    final idx = first.indexOf('/lib/');
    if (idx > 0) effectivePackageDir = first.substring(0, idx);
  }

  final createdFiles = <String>[];
  final skippedFiles = <String>[];

  void writeManagedFile(String relativePosix, String content) {
    final file = File(_joinPath(rootDir.path, relativePosix));
    if (!file.existsSync() || force) {
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(content);
      createdFiles.add(relativePosix);
    } else {
      skippedFiles.add(relativePosix);
    }
  }

  final widgetsYamlLines = detectedWidgetsDirs
      .map((dir) => '  - $dir')
      .join('\n');

  final previewsYaml = effectiveCi == MorphixInitCi.github
      ? '''
previews:
  # gh-pages (public GitHub Pages), bucket (S3, R2, Azure Blob, GCS) or
  # artifact (zip attached to the CI run, nothing public).
  target: gh-pages
'''
      : '''
previews:
  # artifact keeps previews in the CI run. For links on the PR, publish to a
  # bucket instead (see docs/ci.md):
  #   target: bucket
  #   public_url: https://previews.example.com/design-system
  #   bucket:
  #     provider: azure   # s3, r2, azure or gcs
  #     name: previews
  #     account: mystorageaccount
  target: artifact
''';

  writeManagedFile('morphix.yaml', '''
# Morphix: previews e revisao visual do design system
${hidden ? '' : 'catalog_dir: $effectiveCatalogDir\n'}${effectivePackageDir.isEmpty ? '' : 'package_dir: $effectivePackageDir\n'}default_branch: $effectiveBranch
flutter_channel: stable
widgets_dirs:
$widgetsYamlLines

$previewsYaml
diff:
  themes:
    - light
    - dark
  viewport: 600x380
  text_scale: 1.0
  threshold: 0.12
  max_allowed_percent: 0
  fail_on_changes: false
  approval_label: morphix-approved
''');

  switch (effectiveCi) {
    case MorphixInitCi.github:
      writeManagedFile(
        '.github/workflows/morphix.yml',
        githubWorkflowTemplate(
          defaultBranch: effectiveBranch,
          ref: effectiveRef,
        ),
      );
      notes.add(
        'Ative Settings > Pages com a branch gh-pages, pasta / (ou troque '
        'previews.target).',
      );
    case MorphixInitCi.azure:
      writeManagedFile(
        'azure-pipelines-morphix.yml',
        azurePipelineTemplate(
          defaultBranch: effectiveBranch,
          ref: effectiveRef,
        ),
      );
      notes
        ..add(
          'Crie um pipeline no Azure DevOps apontando para '
          'azure-pipelines-morphix.yml e troque <github-connection> pelo nome '
          'da sua service connection do GitHub.',
        )
        ..add(
          'Em Branch policies da $effectiveBranch, adicione esse pipeline em '
          'Build validation, e de ao Build Service a permissao "Contribute '
          'to pull requests".',
        );
    case MorphixInitCi.gitlab:
      final include = gitlabIncludeTemplate(ref: effectiveRef);
      if (File(_joinPath(rootDir.path, '.gitlab-ci.yml')).existsSync()) {
        notes.add('Adicione ao seu .gitlab-ci.yml:\n$include');
      } else {
        writeManagedFile('.gitlab-ci.yml', include);
      }
      notes.add(
        'Crie a variavel mascarada MORPHIX_GITLAB_TOKEN (project access token '
        'com escopo api).',
      );
      notes.add(
        'Para apagar previews de MRs fechados, crie um Pipeline schedule '
        '(CI/CD > Schedules, uma vez por dia): o Morphix so faz a limpeza '
        'nessa execucao.',
      );
    case MorphixInitCi.none:
      notes.add(
        'Na sua CI, rode "dart run morphix ci" dentro de '
        '${hidden ? (effectivePackageDir.isEmpty ? 'o projeto' : effectivePackageDir) : effectiveCatalogDir} '
        'com Flutter e Node.js 20+ instalados (veja docs/ci.md).',
      );
  }

  if (withExample && hidden) {
    writeManagedFile(
      '${detectedWidgetsDirs.first}/sample_button.dart',
      _sampleButtonSource,
    );
  } else if (withExample) {
    writeManagedFile('$effectiveCatalogDir/lib/main.dart', '''
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:morphix/morphix.dart';

import 'morphix_catalog.g.dart';

void main() {
  runApp(morphixStarterApp());
}

Widget morphixStarterApp() {
  return MorphixApp(
    title: 'Design System Catalog',
    components: morphixGeneratedComponents,
  );
}
''');

    writeManagedFile(
      '$effectiveCatalogDir/lib/src/widgets/sample_button.dart',
      _sampleButtonSource,
    );
  }

  return MorphixInitResult(
    createdFiles: createdFiles,
    skippedFiles: skippedFiles,
    detectedWidgetsDirs: detectedWidgetsDirs,
    catalogDir: effectiveCatalogDir,
    packageDir: effectivePackageDir,
    defaultBranch: effectiveBranch,
    workflowRef: effectiveRef,
    ci: effectiveCi,
    notes: notes,
  );
}

/// `.github/workflows/morphix.yml` written by `morphix init`.
String githubWorkflowTemplate({
  required String defaultBranch,
  required String ref,
  String approvalLabel = 'morphix-approved',
}) =>
    '''
name: Morphix

on:
  push:
    branches:
      - $defaultBranch
  pull_request:
    types: [opened, synchronize, reopened, closed, labeled, unlabeled]
  issue_comment:
    types: [created]

permissions:
  contents: write
  pull-requests: write
  checks: write
  issues: write

concurrency:
  group: morphix-\${{ github.event.pull_request.number || github.event.issue.number || github.ref }}-\${{ (github.event_name == 'issue_comment' || github.event.action == 'labeled' || github.event.action == 'unlabeled') && 'gate' || 'build' }}
  cancel-in-progress: \${{ github.event_name == 'pull_request' }}

jobs:
  morphix:
    if: >-
      (github.event_name != 'issue_comment' && github.event.action != 'labeled' && github.event.action != 'unlabeled') ||
      (github.event_name == 'issue_comment' && github.event.issue.pull_request && startsWith(github.event.comment.body, '/morphix')) ||
      github.event.label.name == '$approvalLabel'
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
        with:
          fetch-depth: 0
      - uses: pablostefan/morphix@$ref
''';

/// `azure-pipelines-morphix.yml` written by `morphix init`.
String azurePipelineTemplate({
  required String defaultBranch,
  required String ref,
}) =>
    '''
# Morphix: previews e revisao visual do design system.
# PRs: adicione este pipeline em Branch policies > Build validation.
trigger:
  branches:
    include:
      - $defaultBranch

# Azure DevOps has no "PR closed" trigger: once a day Morphix removes the
# previews of branches that no longer have an open PR.
schedules:
  - cron: '0 3 * * *'
    displayName: Remove previews of closed PRs
    branches:
      include:
        - $defaultBranch
    always: true

resources:
  repositories:
    - repository: morphix
      type: github
      name: pablostefan/morphix
      ref: refs/heads/$ref
      endpoint: <github-connection>

pool:
  vmImage: ubuntu-latest

steps:
  - template: templates/azure-pipelines/morphix.yml@morphix
''';

/// `include:` block for GitLab written by `morphix init`.
String gitlabIncludeTemplate({required String ref}) =>
    '''
include:
  - remote: https://raw.githubusercontent.com/pablostefan/morphix/$ref/templates/gitlab/morphix.gitlab-ci.yml
''';

const _sampleButtonSource = '''
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:morphix/morphix.dart';

/// Componente inicial gerado pelo dart run morphix init.
///
/// O Morphix gera as stories Default, Outlined, Disabled e Playground a partir
/// do construtor. Para uma story extra, escreva uma funcao com
/// @Story(SampleButton).
@Morphix(
  args: {'label': 'Continuar'},
  category: 'Actions',
  tags: ['button', 'starter'],
)
class SampleButton extends StatelessWidget {
  const SampleButton({
    required this.label,
    this.onPressed,
    this.outlined = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final child = Text(label);
    return outlined
        ? OutlinedButton(onPressed: onPressed, child: child)
        : FilledButton(onPressed: onPressed, child: child);
  }
}
''';
