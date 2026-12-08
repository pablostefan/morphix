import 'dart:io';

import '../ci/ci_config.dart';
import '../ci/ci_errors.dart';
import 'morphix_generator.dart';
import 'morphix_hidden_catalog.dart';

/// Diagnostic check severity reported by [runMorphixDoctor].
enum MorphixCheckSeverity { ok, warning, error }

/// Single diagnostic check produced by `morphix doctor`.
class MorphixDoctorCheck {
  const MorphixDoctorCheck({
    required this.id,
    required this.title,
    required this.severity,
    required this.detail,
    this.hint,
  });

  final String id;
  final String title;
  final MorphixCheckSeverity severity;
  final String detail;
  final String? hint;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'title': title,
    'severity': severity.name,
    'detail': detail,
    if (hint != null && hint!.isNotEmpty) 'hint': hint,
  };
}

/// Full diagnostic report returned by [runMorphixDoctor].
class MorphixDoctorReport {
  const MorphixDoctorReport({required this.rootDir, required this.checks});

  final String rootDir;
  final List<MorphixDoctorCheck> checks;

  int get errorCount =>
      checks.where((c) => c.severity == MorphixCheckSeverity.error).length;

  int get warningCount =>
      checks.where((c) => c.severity == MorphixCheckSeverity.warning).length;

  bool get hasErrors => errorCount > 0;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'rootDir': rootDir,
    'hasErrors': hasErrors,
    'errorCount': errorCount,
    'warningCount': warningCount,
    'checks': checks.map((c) => c.toJson()).toList(),
  };
}

class _ParsedMorphixYaml {
  _ParsedMorphixYaml({
    this.catalogDir = '',
    this.packageDir = '',
    this.defaultBranch = 'main',
    this.flutterChannel = 'stable',
    this.widgetsDirs = const <String>[],
    this.hasDiffBlock = false,
    this.diffThemes = const <String>[],
    this.diffViewport = '600x380',
    this.diffTextScale = '1.0',
    this.diffFailOnChanges = 'false',
    this.diffApprovalLabel = 'morphix-approved',
  });

  final String catalogDir;
  final String packageDir;
  final String defaultBranch;
  final String flutterChannel;
  final List<String> widgetsDirs;
  final bool hasDiffBlock;
  final List<String> diffThemes;
  final String diffViewport;
  final String diffTextScale;
  final String diffFailOnChanges;
  final String diffApprovalLabel;
}

String _stripYamlQuotes(String raw) {
  final trimmed = raw.trim();
  if (trimmed.length >= 2) {
    if ((trimmed.startsWith('"') && trimmed.endsWith('"')) ||
        (trimmed.startsWith("'") && trimmed.endsWith("'"))) {
      return trimmed.substring(1, trimmed.length - 1).trim();
    }
  }
  return trimmed;
}

String _stripInlineComment(String line) {
  var inSingle = false;
  var inDouble = false;
  for (var i = 0; i < line.length; i++) {
    final ch = line[i];
    if (ch == "'" && !inDouble) {
      inSingle = !inSingle;
    } else if (ch == '"' && !inSingle) {
      inDouble = !inDouble;
    } else if (ch == '#' && !inSingle && !inDouble) {
      return line.substring(0, i);
    }
  }
  return line;
}

_ParsedMorphixYaml _parseMorphixYaml(String content) {
  var catalogDir = '';
  var packageDir = '';
  var defaultBranch = 'main';
  var flutterChannel = 'stable';
  final widgetsDirs = <String>[];
  var hasDiffBlock = false;
  final diffThemes = <String>[];
  var diffViewport = '600x380';
  var diffTextScale = '1.0';
  var diffFailOnChanges = 'false';
  var diffApprovalLabel = 'morphix-approved';

  String? currentTopSection;
  String? currentListKey;

  for (final rawLine in content.split('\n')) {
    final cleaned = _stripInlineComment(rawLine).replaceAll('\r', '');
    if (cleaned.trim().isEmpty) {
      continue;
    }

    final indent = cleaned.length - cleaned.trimLeft().length;
    final trimmed = cleaned.trim();

    if (indent == 0 && trimmed.contains(':')) {
      final colonIdx = trimmed.indexOf(':');
      final key = trimmed.substring(0, colonIdx).trim();
      final rawVal = trimmed.substring(colonIdx + 1).trim();
      final val = _stripYamlQuotes(rawVal);

      if (key == 'diff' && rawVal.isEmpty) {
        currentTopSection = 'diff';
        currentListKey = null;
        hasDiffBlock = true;
        continue;
      }

      currentTopSection = null;
      if (key == 'widgets_dirs') {
        currentListKey = 'widgets_dirs';
        if (val.startsWith('[') && val.endsWith(']')) {
          final inner = val.substring(1, val.length - 1);
          for (final item in inner.split(',')) {
            final norm = _stripYamlQuotes(item).replaceAll(RegExp(r'/+$'), '');
            if (norm.isNotEmpty) {
              widgetsDirs.add(norm);
            }
          }
          currentListKey = null;
        }
      } else {
        currentListKey = null;
        switch (key) {
          case 'catalog_dir':
            catalogDir = val.replaceAll(RegExp(r'/+$'), '');
          case 'package_dir':
            packageDir = val.replaceAll(RegExp(r'/+$'), '');
          case 'default_branch':
            if (val.isNotEmpty) defaultBranch = val;
          case 'flutter_channel':
            if (val.isNotEmpty) flutterChannel = val;
        }
      }
      continue;
    }

    if (trimmed.startsWith('- ')) {
      final itemVal = _stripYamlQuotes(trimmed.substring(2));
      if (currentListKey == 'widgets_dirs' && itemVal.isNotEmpty) {
        widgetsDirs.add(itemVal.replaceAll(RegExp(r'/+$'), ''));
      } else if (currentListKey == 'diff.themes' && itemVal.isNotEmpty) {
        diffThemes.add(itemVal.toLowerCase());
      }
      continue;
    }

    if (currentTopSection == 'diff' && trimmed.contains(':')) {
      final colonIdx = trimmed.indexOf(':');
      final key = trimmed.substring(0, colonIdx).trim();
      final rawVal = trimmed.substring(colonIdx + 1).trim();
      final val = _stripYamlQuotes(rawVal);

      if (key == 'themes') {
        currentListKey = 'diff.themes';
        if (val.startsWith('[') && val.endsWith(']')) {
          final inner = val.substring(1, val.length - 1);
          for (final item in inner.split(',')) {
            final clean = _stripYamlQuotes(item).toLowerCase();
            if (clean.isNotEmpty) diffThemes.add(clean);
          }
          currentListKey = null;
        }
      } else {
        currentListKey = null;
        switch (key) {
          case 'viewport':
            if (val.isNotEmpty) diffViewport = val;
          case 'text_scale':
            if (val.isNotEmpty) diffTextScale = val;
          case 'fail_on_changes':
            if (val.isNotEmpty) diffFailOnChanges = val.toLowerCase();
          case 'approval_label':
            if (val.isNotEmpty) diffApprovalLabel = val;
        }
      }
    }
  }

  return _ParsedMorphixYaml(
    catalogDir: catalogDir,
    packageDir: packageDir,
    defaultBranch: defaultBranch,
    flutterChannel: flutterChannel,
    widgetsDirs: widgetsDirs,
    hasDiffBlock: hasDiffBlock,
    diffThemes: diffThemes,
    diffViewport: diffViewport,
    diffTextScale: diffTextScale,
    diffFailOnChanges: diffFailOnChanges,
    diffApprovalLabel: diffApprovalLabel,
  );
}

String _joinPath(String a, String b) {
  final sep = Platform.pathSeparator;
  final left = a.endsWith(sep) ? a.substring(0, a.length - 1) : a;
  final right = b.startsWith('/') ? b.substring(1) : b;
  return '$left$sep${right.replaceAll('/', sep)}';
}

/// Runs diagnostics across configuration, Flutter catalog setup, codegen sync,
/// and CI workflows inside [rootDir].
MorphixDoctorReport runMorphixDoctor({
  required Directory rootDir,
  String configPath = 'morphix.yaml',
}) {
  final checks = <MorphixDoctorCheck>[];
  final resolvedConfigPath =
      configPath.startsWith('/') || configPath.contains(':')
      ? configPath
      : _joinPath(rootDir.path, configPath);
  final configFile = File(resolvedConfigPath);

  if (!configFile.existsSync()) {
    checks.add(
      MorphixDoctorCheck(
        id: 'config',
        title: 'Arquivo de configuracao ($configPath)',
        severity: MorphixCheckSeverity.error,
        detail: '$configPath nao encontrado em ${rootDir.path}.',
        hint: 'Execute "dart run morphix init" na raiz do repositorio.',
      ),
    );
    return MorphixDoctorReport(rootDir: rootDir.path, checks: checks);
  }

  final config = _parseMorphixYaml(configFile.readAsStringSync());
  final hiddenMode = config.catalogDir.isEmpty;

  final themesSummary = config.diffThemes.isNotEmpty
      ? config.diffThemes.join('+')
      : 'light (padrao)';
  final diffSummary = config.hasDiffBlock
      ? 'diff [$themesSummary · ${config.diffViewport} · scale ${config.diffTextScale} · fail_on_changes=${config.diffFailOnChanges} · label=${config.diffApprovalLabel}]'
      : 'sem bloco diff: (usando padrao light)';
  checks.add(
    MorphixDoctorCheck(
      id: 'config',
      title: 'Arquivo de configuracao ($configPath)',
      severity: MorphixCheckSeverity.ok,
      detail:
          '${hiddenMode ? 'catalogo escondido (.dart_tool)' : 'catalog_dir=${config.catalogDir}'}, default_branch=${config.defaultBranch}, channel=${config.flutterChannel}, $diffSummary.',
    ),
  );

  // 1b. previews destination (the same parser `morphix ci` uses)
  var previewsTarget = 'gh-pages';
  try {
    final ci = MorphixCiConfig.fromYaml(
      configFile.readAsStringSync(),
      rootDir: rootDir.path,
    );
    previewsTarget = switch (ci.previews.target) {
      PreviewTargetKind.ghPages => 'gh-pages',
      PreviewTargetKind.bucket => 'bucket',
      PreviewTargetKind.artifact => 'artifact',
    };
    final bucket = ci.previews.bucket;
    checks.add(
      MorphixDoctorCheck(
        id: 'previews',
        title: 'Destino dos previews',
        severity: MorphixCheckSeverity.ok,
        detail: bucket == null
            ? previewsTarget
            : 'bucket ${bucket.provider.name}://${bucket.name} -> '
                  '${ci.previews.publicUrl}',
        hint: previewsTarget == 'artifact'
            ? 'Sem link publico na PR: os previews ficam no artifact '
                  'morphix-site da execucao.'
            : null,
      ),
    );
  } on MorphixCiError catch (e) {
    checks.add(
      MorphixDoctorCheck(
        id: 'previews',
        title: 'Destino dos previews',
        severity: MorphixCheckSeverity.error,
        detail: e.message,
        hint: e.code.fix,
      ),
    );
  }

  // 2. widgets_dirs
  if (config.widgetsDirs.isEmpty) {
    checks.add(
      const MorphixDoctorCheck(
        id: 'widgets_dirs',
        title: 'Diretorios de widgets (widgets_dirs)',
        severity: MorphixCheckSeverity.warning,
        detail: 'Nenhum diretorio listado em widgets_dirs.',
        hint:
            'Adicione os caminhos dos widgets do seu DS em morphix.yaml para deteccao automatica de mudancas por PR.',
      ),
    );
  } else {
    final missing = <String>[];
    for (final dirRel in config.widgetsDirs) {
      if (!Directory(_joinPath(rootDir.path, dirRel)).existsSync()) {
        missing.add(dirRel);
      }
    }
    if (missing.isNotEmpty) {
      checks.add(
        MorphixDoctorCheck(
          id: 'widgets_dirs',
          title: 'Diretorios de widgets (widgets_dirs)',
          severity: MorphixCheckSeverity.warning,
          detail: 'Diretorio(s) ausente(s): ${missing.join(', ')}.',
          hint:
              'Ajuste widgets_dirs em $configPath para apontar para os caminhos reais.',
        ),
      );
    } else {
      checks.add(
        MorphixDoctorCheck(
          id: 'widgets_dirs',
          title: 'Diretorios de widgets (widgets_dirs)',
          severity: MorphixCheckSeverity.ok,
          detail:
              '${config.widgetsDirs.length} diretorio(s) verificado(s): ${config.widgetsDirs.join(', ')}.',
        ),
      );
    }
  }

  // 3. catalog (hidden mode generates it; legacy checks the committed app)
  if (hiddenMode) {
    checks.addAll(_checkHiddenCatalog(rootDir, config));
  } else {
    final catalogDir = Directory(_joinPath(rootDir.path, config.catalogDir));
    final pubspecFile = File(_joinPath(catalogDir.path, 'pubspec.yaml'));
    if (!catalogDir.existsSync() || !pubspecFile.existsSync()) {
      checks.add(
        MorphixDoctorCheck(
          id: 'catalog_pubspec',
          title: 'Pacote do catalogo (${config.catalogDir})',
          severity: MorphixCheckSeverity.error,
          detail: '${config.catalogDir}/pubspec.yaml nao encontrado.',
          hint:
              'Crie o app Flutter do catalogo ou ajuste catalog_dir em $configPath.',
        ),
      );
    } else {
      final pubspecContent = pubspecFile.readAsStringSync();
      final hasMorphixDep = RegExp(
        r'^\s*morphix\s*:',
        multiLine: true,
      ).hasMatch(pubspecContent);
      if (!hasMorphixDep) {
        checks.add(
          MorphixDoctorCheck(
            id: 'catalog_pubspec',
            title: 'Pacote do catalogo (${config.catalogDir})',
            severity: MorphixCheckSeverity.warning,
            detail:
                '${config.catalogDir}/pubspec.yaml encontrado, mas a dependencia "morphix:" nao foi detectada.',
            hint:
                'Adicione "morphix" nas dependencias de ${config.catalogDir}/pubspec.yaml.',
          ),
        );
      } else {
        checks.add(
          MorphixDoctorCheck(
            id: 'catalog_pubspec',
            title: 'Pacote do catalogo (${config.catalogDir})',
            severity: MorphixCheckSeverity.ok,
            detail:
                '${config.catalogDir}/pubspec.yaml configurado com dependencia morphix.',
          ),
        );
      }
    }

    // 4. web_enabled
    final webIndex = File(_joinPath(catalogDir.path, 'web/index.html'));
    if (!webIndex.existsSync()) {
      checks.add(
        MorphixDoctorCheck(
          id: 'web_enabled',
          title: 'Suporte Flutter Web',
          severity: MorphixCheckSeverity.error,
          detail: '${config.catalogDir}/web/index.html nao encontrado.',
          hint:
              'Execute "cd ${config.catalogDir} && flutter create --platforms=web ."',
        ),
      );
    } else {
      checks.add(
        MorphixDoctorCheck(
          id: 'web_enabled',
          title: 'Suporte Flutter Web',
          severity: MorphixCheckSeverity.ok,
          detail: '${config.catalogDir}/web/index.html presente.',
        ),
      );
    }

    // 5. registry_sync
    if (!Directory(_joinPath(catalogDir.path, 'lib')).existsSync()) {
      checks.add(
        MorphixDoctorCheck(
          id: 'registry_sync',
          title: 'Sincronizacao de catalogo & manifesto',
          severity: MorphixCheckSeverity.error,
          detail: 'Diretorio ${config.catalogDir}/lib nao encontrado.',
          hint:
              'Crie o app de catalogo em ${config.catalogDir} (ou use --with-example no init).',
        ),
      );
    } else {
      try {
        final gen = runMorphixGenerator(
          packageDir: catalogDir,
          checkOnly: true,
          repoRoot: rootDir.path,
          widgetsDirs: config.widgetsDirs,
        );
        final storiesTotal = gen.components.fold<int>(
          0,
          (acc, comp) => acc + comp.stories.length,
        );
        if (gen.components.isEmpty) {
          checks.add(
            MorphixDoctorCheck(
              id: 'registry_sync',
              title: 'Sincronizacao de catalogo & manifesto',
              severity: MorphixCheckSeverity.warning,
              detail:
                  'Nenhuma classe com @Morphix encontrada em ${config.catalogDir}/lib nem nos widgets_dirs.',
              hint:
                  'Adicione @Morphix() na classe do widget ou rode "dart run morphix init --with-example".',
            ),
          );
        } else if (!gen.isInSync) {
          final outOfSyncFiles = <String>[
            if (gen.catalogOutOfSync) 'lib/morphix_catalog.g.dart',
            if (gen.manifestOutOfSync) 'web/morphix_manifest.json',
          ];
          checks.add(
            MorphixDoctorCheck(
              id: 'registry_sync',
              title: 'Sincronizacao de catalogo & manifesto',
              severity: MorphixCheckSeverity.error,
              detail: 'Desatualizado ou ausente: ${outOfSyncFiles.join(', ')}.',
              hint:
                  'Execute "cd ${config.catalogDir} && dart run morphix generate".',
            ),
          );
        } else {
          checks.add(
            MorphixDoctorCheck(
              id: 'registry_sync',
              title: 'Sincronizacao de catalogo & manifesto',
              severity: MorphixCheckSeverity.ok,
              detail:
                  '${gen.components.length} componente(s) e $storiesTotal story(ies) sincronizados.',
            ),
          );
        }
      } on MorphixGeneratorException catch (e) {
        checks.add(
          MorphixDoctorCheck(
            id: 'registry_sync',
            title: 'Sincronizacao de catalogo & manifesto',
            severity: MorphixCheckSeverity.error,
            detail: e.message,
            hint:
                'Corrija as anotacoes @Morphix / @Story e rode "dart run morphix generate".',
          ),
        );
      }
    }
  }

  // 6. CI pipeline (GitHub Actions, Azure Pipelines or GitLab CI)
  checks.add(_checkCiPipeline(rootDir, previewsTarget));

  return MorphixDoctorReport(rootDir: rootDir.path, checks: checks);
}

List<MorphixDoctorCheck> _checkHiddenCatalog(
  Directory rootDir,
  _ParsedMorphixYaml config,
) {
  final checks = <MorphixDoctorCheck>[];
  final pkgPath = config.packageDir.isEmpty
      ? rootDir.path
      : _joinPath(rootDir.path, config.packageDir);
  final where = config.packageDir.isEmpty
      ? 'pubspec.yaml'
      : '${config.packageDir}/pubspec.yaml';
  final pubspec = File(_joinPath(pkgPath, 'pubspec.yaml'));
  if (!pubspec.existsSync()) {
    checks.add(
      MorphixDoctorCheck(
        id: 'catalog_package',
        title: 'Pacote com o Morphix ($where)',
        severity: MorphixCheckSeverity.error,
        detail: '$where nao encontrado.',
        hint:
            'Ajuste "package_dir" no morphix.yaml para o pacote que tem morphix como dev_dependency.',
      ),
    );
    return checks;
  }
  final text = pubspec.readAsStringSync();
  final missing = [
    if (!RegExp(r'^\s+morphix:', multiLine: true).hasMatch(text)) 'morphix',
    if (!RegExp(r'^\s+morphix_annotations:', multiLine: true).hasMatch(text))
      'morphix_annotations',
  ];
  checks.add(
    MorphixDoctorCheck(
      id: 'catalog_package',
      title: 'Pacote com o Morphix ($where)',
      severity: missing.isEmpty
          ? MorphixCheckSeverity.ok
          : MorphixCheckSeverity.error,
      detail: missing.isEmpty
          ? 'morphix e morphix_annotations declarados.'
          : 'Faltando em $where: ${missing.join(', ')}.',
      hint: missing.isEmpty
          ? null
          : 'Adicione ${missing.join(' e ')} em dev_dependencies e rode "dart pub get".',
    ),
  );
  try {
    final dirs = config.widgetsDirs;
    final catalog = materializeHiddenCatalog(
      rootDir: rootDir.path,
      widgetsDirs: dirs,
    );
    final stories = catalog.result.components.fold<int>(
      0,
      (acc, c) => acc + c.stories.length,
    );
    checks.add(
      MorphixDoctorCheck(
        id: 'registry_sync',
        title: 'Catalogo gerado a partir das anotacoes',
        severity: MorphixCheckSeverity.ok,
        detail:
            '${catalog.result.components.length} componente(s) e $stories story(ies) encontrados (catalogo em .dart_tool, fora do Git).',
      ),
    );
  } on MorphixGeneratorException catch (e) {
    checks.add(
      MorphixDoctorCheck(
        id: 'registry_sync',
        title: 'Catalogo gerado a partir das anotacoes',
        severity: MorphixCheckSeverity.error,
        detail: e.message,
        hint: 'Anote widgets com @Morphix (ou @Story) e confira widgets_dirs.',
      ),
    );
  }
  return checks;
}

String _readIfExists(String path) {
  final f = File(path);
  return f.existsSync() ? f.readAsStringSync() : '';
}

MorphixDoctorCheck _checkCiPipeline(Directory rootDir, String previewsTarget) {
  final root = rootDir.path;
  final workflowsDir = Directory(_joinPath(root, '.github/workflows'));
  final github = <String>[];
  if (workflowsDir.existsSync()) {
    for (final entity in workflowsDir.listSync(followLinks: false)) {
      if (entity is File &&
          (entity.path.endsWith('.yml') || entity.path.endsWith('.yaml'))) {
        github.add(entity.readAsStringSync());
      }
    }
  }
  final gh = github.join('\n');
  final azure = [
    for (final entity
        in rootDir.existsSync()
            ? rootDir.listSync(followLinks: false)
            : const <FileSystemEntity>[])
      if (entity is File &&
          RegExp(r'azure-pipelines.*\.ya?ml$').hasMatch(entity.path))
        entity.readAsStringSync(),
  ].join('\n');
  final gitlab = _readIfExists(_joinPath(root, '.gitlab-ci.yml'));

  const title = 'Pipeline de CI';
  final usesAction = RegExp(
    r'uses:\s*(pablostefan/morphix@|\./\s*$)',
    multiLine: true,
  ).hasMatch(gh);
  if (usesAction || gh.contains('reusable-preview.yml')) {
    final warnings = <String>[
      if (!usesAction)
        'usa os reusable workflows antigos (troque por "uses: pablostefan/morphix@main")',
      if (!RegExp(r'^\s*checks\s*:\s*write', multiLine: true).hasMatch(gh))
        'permissao "checks: write" ausente',
      if (!RegExp(
        r'^\s*pull-requests\s*:\s*write',
        multiLine: true,
      ).hasMatch(gh))
        'permissao "pull-requests: write" ausente',
      if (previewsTarget == 'gh-pages' &&
          !RegExp(r'^\s*contents\s*:\s*write', multiLine: true).hasMatch(gh))
        'permissao "contents: write" ausente (necessaria para gh-pages)',
      if (usesAction && !gh.contains('fetch-depth: 0'))
        'actions/checkout sem "fetch-depth: 0" (a deteccao de componentes alterados fica limitada)',
    ];
    return MorphixDoctorCheck(
      id: 'workflows',
      title: '$title (GitHub Actions)',
      severity: warnings.isEmpty
          ? MorphixCheckSeverity.ok
          : MorphixCheckSeverity.warning,
      detail: warnings.isEmpty
          ? 'Morphix configurado com as permissoes necessarias.'
          : warnings.join('; '),
      hint: warnings.isEmpty
          ? null
          : 'Compare com o workflow de "dart run morphix init --ci github --force".',
    );
  }
  if (azure.contains('templates/azure-pipelines/morphix.yml')) {
    return MorphixDoctorCheck(
      id: 'workflows',
      title: '$title (Azure Pipelines)',
      severity: azure.contains('<github-connection>')
          ? MorphixCheckSeverity.warning
          : MorphixCheckSeverity.ok,
      detail: azure.contains('<github-connection>')
          ? 'Troque <github-connection> pelo nome da service connection do GitHub.'
          : 'Template do Morphix configurado.',
      hint:
          'Para PRs, o pipeline precisa estar em Branch policies > Build '
          'validation e o Build Service precisa de "Contribute to pull requests".',
    );
  }
  if (gitlab.contains('morphix.gitlab-ci.yml') ||
      gitlab.contains('morphix ci')) {
    return const MorphixDoctorCheck(
      id: 'workflows',
      title: '$title (GitLab CI)',
      severity: MorphixCheckSeverity.ok,
      detail: 'Template do Morphix incluido.',
      hint:
          'Confira a variavel MORPHIX_GITLAB_TOKEN (escopo api) para o '
          'comentario e o status no MR.',
    );
  }
  return const MorphixDoctorCheck(
    id: 'workflows',
    title: title,
    severity: MorphixCheckSeverity.warning,
    detail: 'Nenhuma CI chama o Morphix.',
    hint:
        'Execute "dart run morphix init --ci github|azure|gitlab" ou rode '
        '"dart run morphix ci" na sua CI.',
  );
}
