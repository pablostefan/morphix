import 'dart:io';

import '../ci/ci_config.dart';
import '../ci/ci_context.dart';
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

String _joinPath(String a, String b) {
  final sep = Platform.pathSeparator;
  final left = a.endsWith(sep) ? a.substring(0, a.length - 1) : a;
  final right = b.startsWith('/') ? b.substring(1) : b;
  return '$left$sep${right.replaceAll('/', sep)}';
}

/// Runs diagnostics across configuration, Flutter catalog setup, codegen sync,
/// and CI workflows inside [rootDir].
///
/// [morphixPackageRoot] overrides where the `morphix` package is (tests).
/// [environment] replaces the process environment in tests. Secret values
/// must never appear in the report.
MorphixDoctorReport runMorphixDoctor({
  required Directory rootDir,
  String configPath = 'morphix.yaml',
  String? morphixPackageRoot,
  Map<String, String>? environment,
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

  final MorphixCiConfig config;
  try {
    config = MorphixCiConfig.fromYaml(
      configFile.readAsStringSync(),
      rootDir: rootDir.path,
    );
  } on MorphixCiError catch (e) {
    checks.add(
      MorphixDoctorCheck(
        id: 'config',
        title: 'Arquivo de configuracao ($configPath)',
        severity: MorphixCheckSeverity.error,
        detail: e.message,
        hint: e.code.fix,
      ),
    );
    return MorphixDoctorReport(rootDir: rootDir.path, checks: checks);
  }

  final diff = config.diff;
  checks.add(
    MorphixDoctorCheck(
      id: 'config',
      title: 'Arquivo de configuracao ($configPath)',
      severity: MorphixCheckSeverity.ok,
      detail:
          '${config.restrictedEnvironment ? 'restricted_environment, ' : ''}'
          'default_branch=${config.defaultBranch}, diff '
          '${diff.enabled ? '[${diff.themes.join('+')} · ${diff.width}x${diff.height} · scale ${diff.textScale} · fail_on_changes=${diff.failOnChanges} · label=${diff.approvalLabel}]' : 'desligado'}.',
    ),
  );

  final previews = config.previews;
  final previewsTarget = switch (previews.target) {
    PreviewTargetKind.ghPages => 'gh-pages',
    PreviewTargetKind.bucket => 'bucket',
    PreviewTargetKind.artifact => 'artifact',
  };
  final bucket = previews.bucket;
  checks.add(
    MorphixDoctorCheck(
      id: 'previews',
      title: 'Destino dos previews',
      severity: MorphixCheckSeverity.ok,
      detail: bucket == null
          ? previewsTarget
          : 'bucket ${bucket.provider.name}://${bucket.name} -> '
                '${previews.publicUrl}',
      hint: previews.target == PreviewTargetKind.artifact
          ? 'Sem link publico na PR: os previews ficam no artifact '
                'morphix-site da execucao.'
          : null,
    ),
  );

  final env = environment ?? Platform.environment;
  if (config.restrictedEnvironment &&
      env['TF_BUILD']?.toLowerCase() == 'true' &&
      env['BUILD_REASON'] == 'PullRequest') {
    final context = CiContext.detect(env: env);
    final missing = context.token.isEmpty;
    checks.add(MorphixDoctorCheck(
      id: 'review_token',
      title: 'Token de revisão da PR',
      severity: missing ? MorphixCheckSeverity.error : MorphixCheckSeverity.ok,
      detail: missing
          ? 'Token ausente ou não expandido. Configure MORPHIX_TOKEN ou '
              '${context.provider == CiProvider.github ? 'GITHUB_TOKEN' : 'SYSTEM_ACCESSTOKEN'}.'
          : 'Token configurado. Permissões não testadas.',
    ));
  }

  final impact = config.impactCenter;
  if (impact.teams.enabled) {
    checks.add(MorphixDoctorCheck(
      id: 'teams',
      title: 'Notificações do Teams',
      severity: impact.enabled
          ? MorphixCheckSeverity.ok
          : MorphixCheckSeverity.warning,
      detail: !impact.enabled
          ? 'Central de Impacto desativada.'
          : impact.notificationsDryRun
              ? 'Simulação na CI, sem envio.'
              : 'Envio configurado. A entrega não foi testada.',
      hint: impact.enabled
          ? null
          : 'Ative impact_center.enabled para processar os avisos.',
    ));
  }

  if (config.graph.enabled || config.ai.enabled || config.figma.enabled) {
    String axis(bool on) => on ? 'ligado' : 'desligado';
    checks.add(
      MorphixDoctorCheck(
        id: 'axes',
        title: 'Eixos opcionais (graph, ai, figma)',
        severity: MorphixCheckSeverity.warning,
        detail:
            'graph: ${axis(config.graph.enabled)}, ai: ${axis(config.ai.enabled)}, '
            'figma: ${axis(config.figma.enabled)}'
            '${diff.scope == 'affected' && config.graph.enabled ? ', affected_on_global: ${diff.affectedOnGlobal}' : ''}',
        hint:
            'O graph ja roda; ai liga a explicacao deterministica do '
            'codigo (sem ai.model nada sai da CI; com ai.model a IA so '
            'reescreve o texto, veja o check ai); figma ainda e apenas lido. '
            'Os eixos restantes seguem os planos em docs/plans.'
            '${config.ai.enabled ? ' A explicacao inclui a triagem '
                      '(intencional/revisar, nunca bloqueia); checagem de '
                      'tokens ${config.ai.tokenCheck.enabled ? 'ligada' : 'desligada'} '
                      '(so notas, nunca bloqueia).' : ''}',
      ),
    );
  }

  if (config.ai.enabled) {
    checks.add(_aiCheck(config, env));
  }

  if (config.fuzz.enabled) {
    checks.add(_fuzzCheck(config.fuzz, diff));
  }

  if (config.impactCenter.enabled) {
    checks.add(
      _impactCenterCheck(config, env),
    );
  }

  if (diff.scope == 'affected' && !config.graph.enabled) {
    checks.add(
      const MorphixDoctorCheck(
        id: 'diff_scope',
        title: 'Escopo do diff (diff.scope)',
        severity: MorphixCheckSeverity.warning,
        detail: 'scope affected sem grafo: o CI usa auto (MX-803)',
        hint: 'ligue graph.enabled: true',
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

  // 3. package with the Morphix dependency and the generated catalog
  checks.addAll(_checkCatalog(rootDir, config, morphixPackageRoot));

  // 6. CI pipeline (GitHub Actions, Azure Pipelines or GitLab CI)
  checks.add(_checkCiPipeline(rootDir, previewsTarget));

  return MorphixDoctorReport(rootDir: rootDir.path, checks: checks);
}

List<MorphixDoctorCheck> _checkCatalog(
  Directory rootDir,
  MorphixCiConfig config,
  String? morphixPackageRoot,
) {
  final checks = <MorphixDoctorCheck>[];
  final pkgPath = config.commandDir;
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
          : 'Declare morphix em dev_dependencies e morphix_annotations em dependencies. Rode "flutter pub get".',
    ),
  );
  try {
    final catalog = materializeHiddenCatalog(
      rootDir: rootDir.path,
      widgetsDirs: config.widgetsDirs,
      title: config.title,
      morphixPackageRoot: morphixPackageRoot,
      generateMocks: false,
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
  if (usesAction) {
    final warnings = <String>[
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
      if (!gh.contains('fetch-depth: 0'))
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

/// The knob fuzz (docs/plans/knob-fuzz.md): limits, gate and cost warnings.
MorphixDoctorCheck _fuzzCheck(FuzzConfig fuzz, DiffConfig diff) {
  final warnings = [
    if (fuzz.scope == FuzzScopes.all)
      'scope all testa todos os componentes em toda PR; o custo cresce com o '
          'DS (prefira changed)',
    if (fuzz.narrowWidth >= diff.width)
      'narrow_width (${fuzz.narrowWidth}) nao e menor que a largura do '
          'diff.viewport (${diff.width}): os casos estreitos nao estreitam',
    if (fuzz.maxStories * fuzz.maxCases > 2000)
      'max_stories x max_cases passa de 2000 casos; o limite de '
          '${fuzz.timeoutSeconds} s deve cortar o resultado (MX-253)',
  ];
  return MorphixDoctorCheck(
    id: 'fuzz',
    title: 'Fuzz de knobs (fuzz)',
    severity: warnings.isEmpty
        ? MorphixCheckSeverity.ok
        : MorphixCheckSeverity.warning,
    detail:
        'gate ${fuzz.gate}, scope ${fuzz.scope}, ate ${fuzz.maxStories} '
        'stories e ${fuzz.maxCases} casos por story em '
        '${fuzz.timeoutSeconds} s; larguras ${diff.width} e '
        '${fuzz.narrowWidth} px, fonte ${fuzz.textScale}x, texto longo de '
        '${fuzz.longTextLength} caracteres; tipos ${fuzz.kinds.join(', ')}.',
    hint: [
      ...warnings,
      fuzz.blocks
          ? 'gate block: achados bloqueiam a PR (MX-252) ate a aprovacao.'
          : 'gate warn: achados so viram nota e bloco no comentario, o status '
                'nao muda.',
      'Roda um flutter test em debug no catalogo escondido, sem rede e sem IA.',
    ].join('; '),
  );
}

/// The AI narration (A1): model, mode and whether the key variable exists.
MorphixDoctorCheck _aiCheck(MorphixCiConfig config, Map<String, String> env) {
  final ai = config.ai;
  if (!ai.narrates) {
    return const MorphixDoctorCheck(
      id: 'ai',
      title: 'Explicacao com IA (ai.model)',
      severity: MorphixCheckSeverity.ok,
      detail: 'sem ai.model: so a explicacao deterministica, nada sai da CI.',
      hint:
          'Para a IA reescrever o texto (BYOK), preencha ai.model e guarde a '
          'chave no secret nomeado em ai.api_key_env.',
    );
  }
  final hasKey = resolvedSecret(env[ai.apiKeyEnv]).isNotEmpty;
  final mode = ai.mode == AiModes.auto
      ? 'auto (toda PR)'
      : 'on_demand (/morphix explain, so GitHub)';
  final warnings = [
    if (!hasKey)
      'MX-701: a variavel ${ai.apiKeyEnv} nao esta neste ambiente (na CI, '
          'passe o secret para o passo do Morphix)',
    if (ai.images) 'ai.images ainda nao e usado (A1 envia so texto)',
  ];
  return MorphixDoctorCheck(
    id: 'ai',
    title: 'Explicacao com IA (ai.model)',
    severity: !hasKey && config.restrictedEnvironment
        ? MorphixCheckSeverity.error
        : warnings.isEmpty
            ? MorphixCheckSeverity.ok
            : MorphixCheckSeverity.warning,
    detail:
        '${ai.provider} ${ai.model}, modo $mode, idioma ${ai.language}, ate '
        '${ai.maxComponents} componentes e ${ai.maxInputTokens} tokens de '
        'entrada por PR, chave em ${ai.apiKeyEnv} '
        '(${hasKey ? 'presente' : 'ausente'}).',
    hint: [
      ...warnings,
      'A IA so narra os fatos do Morphix (citacoes validadas) e nunca aprova '
          'nem bloqueia; o diff enviado passa por ai.redact e pela redacao de '
          'segredos.',
    ].join('; '),
  );
}

bool _looksLikeRawSecret(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return false;
  if (trimmed.toLowerCase().startsWith('http')) return true;
  if (!RegExp(r'^[A-Za-z_][A-Za-z0-9_]{0,127}$').hasMatch(trimmed)) {
    return true;
  }
  return RegExp(
    r'^(ghp|gho|ghu|ghs|ghr|glpat|xoxb|xoxp|sk|pk|rk)_',
    caseSensitive: false,
  ).hasMatch(trimmed);
}

/// Impact Center (docs/plans/impact-center.md): graph link, secrets and Teams.
MorphixDoctorCheck _impactCenterCheck(
  MorphixCiConfig config,
  Map<String, String> env,
) {
  final ic = config.impactCenter;
  final secretIssues = <String>[
    if (ic.storage == ImpactCenterStorage.api) ...[
      if (_looksLikeRawSecret(ic.apiTokenEnv))
        'impact_center.api_token_env deve ser o nome de uma variavel de '
            'ambiente, nao um segredo'
      else if (resolvedSecret(env[ic.apiTokenEnv]).isEmpty)
        'a variavel de ambiente ${ic.apiTokenEnv} nao esta definida neste '
            'ambiente',
    ],
    for (final provider in {...ic.prDestinations, ...ic.releaseDestinations}.entries) ...[
      if (provider.value.isEmpty)
        'MX-853: ${provider.key} sem destinos configurados',
      for (final name in provider.value)
        if (!RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(name))
          'impact_center.notifications.${provider.key} deve usar o nome de '
              'uma variavel de ambiente, nunca a URL do webhook'
        else if (!ic.notificationsDryRun && resolvedSecret(env[name]).isEmpty)
          'MX-853: a variavel de ambiente $name nao esta definida neste ambiente',
    ],
  ];

  final warnings = [
    if (!config.graph.enabled)
      'graph.enabled esta false (Impact Center rodara em modo degradado sem '
          'cadeias de dependencia nem tokens)',
    ...secretIssues,
  ];
  final summary = 'storage ${ic.storage}, retencao ${ic.retentionDays} dias, '
      'cuts ${ic.cuts.enabled ? 'ligado' : 'desligado'}, '
      'Teams ${ic.teams.enabled ? 'ligado' : 'desligado'}.';

  if (warnings.isNotEmpty) {
    return MorphixDoctorCheck(
      id: 'impact_center',
      title: 'Impact Center',
      severity: config.restrictedEnvironment && secretIssues.isNotEmpty
          ? MorphixCheckSeverity.error
          : MorphixCheckSeverity.warning,
      detail: warnings.join('; '),
      hint: summary,
    );
  }

  return MorphixDoctorCheck(
    id: 'impact_center',
    title: 'Impact Center',
    severity: MorphixCheckSeverity.ok,
    detail: summary,
  );
}
