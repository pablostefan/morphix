import 'dart:io';

/// Summary of files generated or preserved by [runMorphixInit].
class MorphixInitResult {
  const MorphixInitResult({
    required this.createdFiles,
    required this.skippedFiles,
    required this.detectedWidgetsDirs,
    required this.catalogDir,
    required this.defaultBranch,
    required this.workflowRef,
  });

  final List<String> createdFiles;
  final List<String> skippedFiles;
  final List<String> detectedWidgetsDirs;
  final String catalogDir;
  final String defaultBranch;
  final String workflowRef;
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
      final name = pkg.uri.pathSegments
          .where((s) => s.isNotEmpty)
          .lastOrNull;
      if (name == null || name.startsWith('.')) continue;
      addIfDirExists('packages/$name/lib/src/widgets');
      addIfDirExists('packages/$name/lib/widgets');
    }
  }

  if (rootDir.existsSync()) {
    final topEntries = rootDir.listSync().whereType<Directory>().toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final entry in topEntries) {
      final name = entry.uri.pathSegments
          .where((s) => s.isNotEmpty)
          .lastOrNull;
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

/// Scaffolds `morphix.yaml`, `.github/workflows/morphix.yml`, and optionally a starter preview catalog.
MorphixInitResult runMorphixInit({
  required Directory rootDir,
  String catalogDir = 'morphix_ds_catalog',
  String defaultBranch = 'main',
  String workflowRef = 'v0.3.0',
  bool withExample = false,
  bool force = false,
}) {
  final normalizedCatalogDir = catalogDir.replaceAll('\\', '/').replaceAll(RegExp(r'^/+|/+$'), '');
  final effectiveCatalogDir =
      normalizedCatalogDir.isEmpty ? 'morphix_ds_catalog' : normalizedCatalogDir;
  final effectiveBranch =
      defaultBranch.trim().isEmpty ? 'main' : defaultBranch.trim();
  final effectiveRef =
      workflowRef.trim().isEmpty ? 'v0.3.0' : workflowRef.trim();

  final detectedWidgetsDirs = detectWidgetsDirs(
    rootDir,
    excludeCatalogDir: effectiveCatalogDir,
  );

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

  writeManagedFile('morphix.yaml', '''
# Configuracao do Morphix Preview & Visual Diff
catalog_dir: $effectiveCatalogDir
default_branch: $effectiveBranch
flutter_channel: stable
widgets_dirs:
$widgetsYamlLines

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

  writeManagedFile('.github/workflows/morphix.yml', '''
name: Morphix

on:
  push:
    branches:
      - $effectiveBranch
  pull_request:
    types: [opened, synchronize, reopened, closed]
  issue_comment:
    types: [created]

permissions:
  contents: write
  pull-requests: write
  checks: write
  issues: write

concurrency:
  group: morphix-\${{ github.workflow }}-\${{ github.event_name }}-\${{ github.event.pull_request.number || github.event.issue.number || github.ref }}
  cancel-in-progress: true

jobs:
  morphix:
    if: github.event_name == 'push' || (github.event_name == 'pull_request' && github.event.action != 'closed')
    uses: pablostefan/morphix/.github/workflows/reusable-preview.yml@$effectiveRef
    with:
      config_path: morphix.yaml
      studio_ref: $effectiveRef

  morphix-cleanup:
    if: github.event_name == 'pull_request' && github.event.action == 'closed'
    uses: pablostefan/morphix/.github/workflows/reusable-cleanup.yml@$effectiveRef
    with:
      config_path: morphix.yaml

  morphix-approve:
    if: github.event_name == 'issue_comment' && github.event.issue.pull_request != null
    uses: pablostefan/morphix/.github/workflows/reusable-approve.yml@$effectiveRef
    with:
      config_path: morphix.yaml
''');

  if (withExample) {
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
      '$effectiveCatalogDir/lib/src/components/sample_button_preview.dart',
      '''
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:morphix/morphix.dart';

@MorphixPreview(
  id: 'sample_button',
  title: 'Sample Button',
  description: 'Componente inicial gerado pelo dart run morphix init.',
  category: 'Actions',
  tags: ['button', 'starter'],
  story: 'Primary',
)
Widget sampleButtonPrimary(BuildContext context) {
  return FilledButton(
    onPressed: () {},
    child: const Text('Continuar'),
  );
}

@MorphixPreview(id: 'sample_button', story: 'Secondary')
Widget sampleButtonSecondary(BuildContext context) {
  return OutlinedButton(
    onPressed: () {},
    child: const Text('Cancelar'),
  );
}

@MorphixPreview(id: 'sample_button', story: 'Playground')
Widget sampleButtonPlayground(BuildContext context, MorphixKnobs knobs) {
  final label = knobs.text('label', initial: 'Continuar', label: 'Label');
  final disabled = knobs.boolean(
    'disabled',
    initial: false,
    label: 'Disabled',
  );
  return FilledButton(
    onPressed: disabled ? null : () {},
    child: Text(label),
  );
}
''',
    );
  }

  return MorphixInitResult(
    createdFiles: createdFiles,
    skippedFiles: skippedFiles,
    detectedWidgetsDirs: detectedWidgetsDirs,
    catalogDir: effectiveCatalogDir,
    defaultBranch: effectiveBranch,
    workflowRef: effectiveRef,
  );
}
