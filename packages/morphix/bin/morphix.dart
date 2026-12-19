import 'dart:convert';
import 'dart:io';

import 'package:morphix/src/a11y/a11y_runner.dart';
import 'package:morphix/src/agent/agent_command.dart';
import 'package:morphix/src/agent/agent_install.dart';
import 'package:morphix/src/agent/agent_report_command.dart';
import 'package:morphix/src/agent/agent_tokens.dart';
import 'package:morphix/src/agent/agent_verify.dart';
import 'package:morphix/src/capture/capture_command.dart';
import 'package:morphix/src/ci/ci_command.dart';
import 'package:morphix/src/ci/ci_config.dart';
import 'package:morphix/src/ci/ci_errors.dart';
import 'package:morphix/src/ci/ci_process.dart';
import 'package:morphix/src/generator/morphix_doctor.dart';
import 'package:morphix/src/generator/morphix_generator.dart';
import 'package:morphix/src/generator/morphix_hidden_catalog.dart';
import 'package:morphix/src/generator/morphix_init.dart';

Future<void> main(List<String> args) async {
  if (args.isNotEmpty && args.first == 'agents') {
    exit(await runAgentsCommand(args.sublist(1)));
  }
  if (args.isEmpty || args.contains('--help') || args.contains('-h')) {
    _printUsage();
    exit(0);
  }

  final command = args.first;
  final rest = args.sublist(1);

  switch (command) {
    case 'generate':
      _handleGenerate(rest);
    case 'init':
      await _handleInit(rest);
    case 'doctor':
      _handleDoctor(rest);
    case 'serve':
      _handleServe(rest);
    case 'a11y':
      await _handleA11y(rest);
    case 'capture':
    case 'map':
      exit(await runCaptureCommand(command, rest));
    case 'ci':
      exit(await runCiCommand(rest));
    case 'catalog':
      exit(runAgentCatalogCommand(rest));
    case 'report':
      exit(await runAgentReportCommand(rest));
    case 'tokens':
      exit(runAgentTokensCommand(rest));
    case 'verify':
      exit(await runAgentVerifyCommand(rest));
    default:
      stderr.writeln('Comando desconhecido: "$command".');
      _printUsage();
      exit(64);
  }
}

/// The config of the repository that holds [dirPath]: its `morphix.yaml`,
/// or the defaults when there is none.
MorphixCiConfig _configFor(String dirPath) {
  final root = findMorphixRepoRoot(dirPath);
  final file = File('$root/morphix.yaml');
  if (!file.existsSync()) return MorphixCiConfig(rootDir: root);
  try {
    return MorphixCiConfig.load(file.path);
  } on MorphixCiError catch (e) {
    stderr.writeln('Erro: ${e.message}');
    exit(1);
  }
}

HiddenCatalog _materialize(MorphixCiConfig config) {
  try {
    return materializeHiddenCatalog(
      rootDir: config.rootDir,
      widgetsDirs: config.widgetsDirs,
      title: config.title,
    );
  } on MorphixGeneratorException catch (e) {
    stderr.writeln('Erro: ${e.message}');
    exit(1);
  }
}

/// Parses `--dir <path>` plus the options in [extra] (name -> setter).
String _parseDir(
  String command,
  List<String> args, [
  Map<String, void Function(String)> extra = const {},
]) {
  var dirPath = Directory.current.path;
  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    final setter = arg == '--dir' ? (String v) => dirPath = v : extra[arg];
    if (setter != null && i + 1 < args.length) {
      setter(args[++i]);
    } else {
      stderr.writeln('Argumento desconhecido para $command: "$arg".');
      exit(64);
    }
  }
  return dirPath;
}

void _handleGenerate(List<String> args) {
  final catalog = _materialize(_configFor(_parseDir('generate', args)));
  stdout.writeln(
    'Gerado: ${catalog.result.components.length} componente(s) em '
    '$hiddenCatalogRelativePath (catalogo gerado, nao vai para o Git).',
  );
  for (final suggestion in catalog.result.pageSuggestions) {
    stdout.writeln(
      'Aviso: ${suggestion.className} em ${suggestion.file} pode ser uma '
      'página. Considere usar @MorphixPage.',
    );
  }
}

Future<void> _handleServe(List<String> args) async {
  var device = 'chrome';
  final dirPath = _parseDir('serve', args, {'--device': (v) => device = v});
  final catalog = _materialize(_configFor(dirPath));
  stdout.writeln(
    'Catalogo gerado (${catalog.result.components.length} componente(s)). '
    'Abrindo com flutter run -d $device...',
  );
  final process = await Process.start(
    'flutter',
    ['run', '-d', device],
    workingDirectory: catalog.dir.path,
    mode: ProcessStartMode.inheritStdio,
    runInShell: Platform.isWindows,
  );
  exit(await process.exitCode);
}

/// `dart run morphix a11y`: reads every story the way VoiceOver would
/// (docs/plans/pages-flows-a11y.md, P1-VO) and prints the reading script and
/// the findings. Writes `.morphix/a11y.json`. Never fails because of
/// findings; `--fail-on-findings` makes it exit 1.
Future<void> _handleA11y(List<String> args) async {
  var lang = 'pt';
  final components = <String>[];
  final scales = <double>[];
  final failOnFindings = args.contains('--fail-on-findings');
  final dirPath =
      _parseDir('a11y', args.where((a) => a != '--fail-on-findings').toList(), {
    '--lang': (v) => lang = v == 'en' ? 'en' : 'pt',
    '--component': components.add,
    '--text-scale': (v) {
      final n = double.tryParse(v);
      if (n == null || n < 0.5 || n > 3) {
        stderr.writeln('--text-scale deve ser um numero entre 0.5 e 3.');
        exit(64);
      }
      scales.add(n);
    },
  });

  final config = _configFor(dirPath);
  final catalog = _materialize(config);
  stdout.writeln(
    'Catalogo gerado (${catalog.result.components.length} componente(s)). '
    'Lendo as stories como o VoiceOver...',
  );
  try {
    await runStreaming(
      'flutter',
      ['pub', 'get'],
      workingDirectory: catalog.dir.path,
      failCode: MorphixCiCode.a11yFailed,
    );
    final result = await runA11y(
      catalogPath: catalog.dir.path,
      components: components.isEmpty ? null : components,
      textScales: scales.isEmpty ? a11yDefaultTextScales : scales,
    );
    stdout.write(formatA11yReport(result, lang: lang));
    final out = File('${config.rootDir}/.morphix/a11y.json');
    out.parent.createSync(recursive: true);
    out.writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(result.toJson(lang: lang)),
    );
    stdout.writeln('Relatorio completo em ${out.path}');
    if (failOnFindings && result.findingCount > 0) exit(1);
  } on MorphixCiError catch (e) {
    stderr.writeln('Erro: ${e.message}');
    exit(1);
  }
}

Future<void> _handleInit(List<String> args) async {
  var dirPath = Directory.current.path;
  String? packageDir;
  var defaultBranch = 'main';
  var workflowRef = 'main';
  MorphixInitCi? ci;
  var withExample = false;
  var guided = false;
  var teams = false;
  String? agentsClient;
  var force = false;

  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    if (arg == '--force') {
      force = true;
    } else if (arg == '--guided') {
      guided = true;
    } else if (arg == '--teams') {
      teams = true;
    } else if (arg == '--with-example') {
      withExample = true;
    } else if (arg == '--agents' && i + 1 < args.length) {
      agentsClient = args[++i];
      if (!['agents', 'opencode', 'copilot', 'codex'].contains(agentsClient)) {
        stderr.writeln('--agents aceita agents, opencode, copilot ou codex.');
        exit(64);
      }
    } else if (arg == '--dir' && i + 1 < args.length) {
      dirPath = args[++i];
    } else if (arg == '--package-dir' && i + 1 < args.length) {
      packageDir = args[++i];
    } else if (arg == '--default-branch' && i + 1 < args.length) {
      defaultBranch = args[++i];
    } else if (arg == '--ref' && i + 1 < args.length) {
      workflowRef = args[++i];
    } else if (arg == '--ci' && i + 1 < args.length) {
      ci = MorphixInitCi.parse(args[++i]);
      if (ci == null) {
        stderr.writeln('--ci aceita github, azure, gitlab ou none.');
        exit(64);
      }
    } else {
      stderr.writeln('Argumento desconhecido para init: "$arg".');
      exit(64);
    }
  }

  if (guided && force) {
    stderr.writeln('--guided preserva os arquivos existentes. Remova --force.');
    exit(64);
  }
  if (guided && File('$dirPath/morphix.yaml').existsSync()) {
    stdout.writeln(
        'Projeto já configurado. Apenas diagnóstico, sem aplicar opções de instalação.');
    _guidedDoctor(dirPath);
    return;
  }
  final result = runMorphixInit(
    rootDir: Directory(dirPath),
    packageDir: packageDir,
    defaultBranch: defaultBranch,
    workflowRef: workflowRef,
    ci: ci,
    withExample: withExample || guided,
    teams: teams,
    force: force,
  );

  for (final path in result.createdFiles) {
    stdout.writeln('Criado: $path');
  }
  for (final path in result.skippedFiles) {
    stdout.writeln('Ja existe (mantido): $path');
  }

  stdout.writeln(
    'widgets_dirs detectado(s): ${result.detectedWidgetsDirs.join(', ')}',
  );
  stdout.writeln('CI: ${result.ci.name}');
  if (agentsClient != null) {
    final code = await runAgentsCommand([
      'install',
      '--client',
      agentsClient,
      '--project',
      dirPath,
    ]);
    if (code != 0) exit(code);
  }
  for (final client in ['agents', 'opencode']) {
    if (client == agentsClient) continue;
    final folder = client == 'agents' ? '.agents' : '.opencode';
    final marker = '$dirPath/$folder/.morphix-baseline';
    if (FileSystemEntity.typeSync(marker, followLinks: false) !=
        FileSystemEntityType.notFound) {
      final code = await runAgentsCommand([
        'install',
        '--client',
        client,
        '--project',
        dirPath,
        '--skills-only',
      ]);
      if (code != 0) exit(code);
    }
  }
  stdout.writeln('');
  if (guided) {
    _guidedDoctor(dirPath);
    if (exitCode != 0) return;
  }
  stdout.writeln('Próximos passos:');
  final steps = [
    if (!guided)
      'Declare morphix_annotations em dependencies e morphix em dev_dependencies. Anote os widgets com @Morphix e rode "dart run morphix doctor".',
    'Rode "dart run morphix serve" no pacote para abrir o catálogo local.',
    ...result.notes,
    if (result.ci != MorphixInitCi.none)
      'Integre os arquivos na branch "${result.defaultBranch}" para gerar a Base. Abra uma PR com uma alteração para comparar.',
  ];
  for (var i = 0; i < steps.length; i++) {
    stdout.writeln('  ${i + 1}. ${steps[i]}');
  }
}

void _handleDoctor(List<String> args) {
  var dirPath = Directory.current.path;
  var configPath = 'morphix.yaml';
  var jsonOutput = false;

  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    if (arg == '--json') {
      jsonOutput = true;
    } else if (arg == '--dir' && i + 1 < args.length) {
      dirPath = args[++i];
    } else if (arg == '--config' && i + 1 < args.length) {
      configPath = args[++i];
    } else {
      stderr.writeln('Argumento desconhecido para doctor: "$arg".');
      exit(64);
    }
  }

  // Like generate and serve, run from any folder of the repository.
  final rootDir = File('$dirPath/$configPath').existsSync()
      ? dirPath
      : findMorphixRepoRoot(dirPath);
  final report = runMorphixDoctor(
    rootDir: Directory(rootDir),
    configPath: configPath,
  );

  if (jsonOutput) {
    stdout.writeln(const JsonEncoder.withIndent('  ').convert(report.toJson()));
    exit(report.hasErrors ? 1 : 0);
  }

  _printDoctor(report);
  exit(report.hasErrors ? 1 : 0);
}

void _guidedDoctor(String dirPath) {
  final report = runMorphixDoctor(rootDir: Directory(dirPath));
  _printDoctor(report);
  if (report.hasErrors) {
    stderr.writeln(
        'Corrija os erros e repita o diagnóstico com dart run morphix doctor.');
    exitCode = 1;
    return;
  }
  stdout.writeln(
      'Guia da primeira prévia: https://github.com/pablostefan/morphix/blob/main/docs/adocao.md');
}

void _printDoctor(MorphixDoctorReport report) {
  stdout.writeln('Morphix Doctor (${report.rootDir})');
  stdout.writeln('');

  for (final check in report.checks) {
    final badge = switch (check.severity) {
      MorphixCheckSeverity.ok => '[OK]',
      MorphixCheckSeverity.warning => '[AVISO]',
      MorphixCheckSeverity.error => '[ERRO]',
    };
    stdout.writeln('$badge ${check.title}: ${check.detail}');
    if (check.hint != null && check.hint!.isNotEmpty) {
      stdout.writeln('       -> ${check.hint}');
    }
  }

  stdout.writeln('');
  stdout.writeln(
    'Resumo: ${report.checks.length} verificacao(oes), '
    '${report.errorCount} erro(s), ${report.warningCount} aviso(s).',
  );
}

void _printUsage() {
  stdout.writeln('''
Morphix CLI

Uso:
  dart run morphix capture setup [--dir <pacote>]
      Gera as fábricas configuradas em capture.factories no morphix.yaml.
  dart run morphix capture --flow <id> --profile <id> [--brand <id>] [--step <id>] [--dir <pacote>]
      Captura telas via flutter_test e exporta HTML, JSON e PNGs em .morphix/captures/.
  dart run morphix map --flow <id> [--from <pasta-de-captura> [--brand <id>]] [--dir <pacote>]
      Monta o mapa offline com imagens de uma execução anterior ou como rascunho.

  dart run morphix generate [--dir <caminho>]
      Le as classes com @Morphix, as funcoes com @Story e @MorphixTheme e os
      @Preview do Flutter nos widgets_dirs do morphix.yaml (padrao: lib/) e
      gera o app de catalogo em .dart_tool/morphix/catalog, fora do Git.
      Falha se alguma anotacao for invalida.

$agentsUsage

  dart run morphix catalog build [--dir <caminho>] [--output <pasta> | --graph-file <arquivo>] [--json]
      Materializa o catalogo legivel por agentes (opt-in, sem build Flutter).
      Padrao: .dart_tool/morphix/agent. --output morphix-agent para exportar.
  dart run morphix catalog search <consulta> [--kind <component|preview>]
      [--limit <1..100>] [--cursor <offset>] [--dir <caminho>] [--catalog <pasta>] [--json]
  dart run morphix catalog show <id> [--dir <caminho>] [--catalog <pasta>] [--json]
      Consulta somente o snapshot existente; sem build implicito.

  dart run morphix report --pr <numero> [--dir <caminho>] [--json]
      Le evidencias da PR pelo executavel morphix-mcp instalado separadamente.
      Grava impact-report.md quando ha relatorio disponivel.

  dart run morphix tokens list [--category <nome>] [--dir <caminho>] [--json]
      Lista os tokens do design system (cor, espacamento, raio, duracao...).
  dart run morphix tokens check [arquivos ou pastas...] [--base <ref>] [--all]
                                [--json] [--fail-on-findings]
      Confere as linhas alteradas (working tree contra a base) contra os
      tokens: valor fora da escala, cor que nao e do DS, token copiado como
      numero. Sem rede e sem build: feito para o agente conferir o que editou.

  dart run morphix verify [componente...] [--base <ref>] [--no-base]
                          [--json] [--dir <caminho>]
      Confere a mudanca antes da PR: tokens, achados de acessibilidade novos
      e o que mudou no layout de cada story (tamanho, posicao, quebra de
      linha), descrito em texto comparando o working tree com a base.
      Sem componentes, usa os que tiveram arquivos alterados. Precisa do
      Flutter (roda um teste de widget; nao abre navegador).

  dart run morphix init [opcoes]
      Cria morphix.yaml e o pipeline da CI do time na raiz do repositorio.
      Opcoes:
        --dir <caminho>           Raiz do repositorio (padrao: diretorio atual)
        --package-dir <caminho>   Pacote onde 'dart run morphix' roda (padrao: detectado)
        --default-branch <nome>   Branch base das PRs (padrao: main)
        --ref <tag|branch>        Versao do Morphix usada na CI (padrao: main)
        --ci <github|azure|gitlab|none>  CI do time (padrao: detectada pelo repo)
        --agents <cliente>        Instala integracao opcional (agents, opencode, copilot, codex)
        --guided                  Cria exemplo e executa doctor. Com YAML existente, só diagnostica
        --teams                   Simula avisos de PR de alto risco e RC em nova configuração
        --with-example            Cria um widget SampleButton com @Morphix
        --force                   Sobrescreve arquivos existentes

  dart run morphix a11y [--dir <caminho>] [--component <id>] [--text-scale <n>]
                        [--lang pt|en] [--fail-on-findings]
      Le cada story como o VoiceOver leria (arvore semantica do Flutter, na
      ordem de leitura), imprime o roteiro e os achados (rotulo ausente, ordem,
      area de toque, texto grande...) e grava .morphix/a11y.json. E uma
      simulacao: nao substitui testar com o VoiceOver em um aparelho.

  dart run morphix doctor [--dir <caminho>] [--config <arquivo>] [--json]
      Diagnostica morphix.yaml, o pacote com o Morphix, as anotacoes e a CI.

  dart run morphix serve [--dir <caminho>] [--device <id>]
      Gera o catalogo e abre com "flutter run -d chrome" (ou o device informado).

  dart run morphix ci governance [--config <arquivo>] [--label <rc>] [--base <json>] [--out <json>]
      Mede o uso do DS por modulo e compara com um relatorio anterior.

  dart run morphix ci scopes [--workspace <arquivo>] [--scope <id>] [--from <ref> [--to <ref>]]
      Lista os escopos do monorepo em JSON para a matriz da CI.

  dart run morphix ci [run|prune|context] [--config <arquivo>] [--studio-ref <tag>]
      Pipeline de preview e revisao visual. Roda em GitHub Actions, Azure
      Pipelines, GitLab CI ou qualquer CI (veja docs/ci.md).
''');
}
