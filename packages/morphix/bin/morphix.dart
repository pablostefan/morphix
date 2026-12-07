import 'dart:convert';
import 'dart:io';

import 'package:morphix/src/ci/ci_command.dart';
import 'package:morphix/src/generator/morphix_doctor.dart';
import 'package:morphix/src/generator/morphix_generator.dart';
import 'package:morphix/src/generator/morphix_init.dart';

Future<void> main(List<String> args) async {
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
      _handleInit(rest);
    case 'doctor':
      _handleDoctor(rest);
    case 'serve':
      _handleServe(rest);
    case 'ci':
      exit(await runCiCommand(rest));
    default:
      stderr.writeln('Comando desconhecido: "$command".');
      _printUsage();
      exit(64);
  }
}

void _handleGenerate(List<String> args) {
  var checkOnly = false;
  var dirPath = Directory.current.path;

  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    if (arg == '--check') {
      checkOnly = true;
    } else if (arg == '--dir' && i + 1 < args.length) {
      dirPath = args[++i];
    } else {
      stderr.writeln('Argumento desconhecido para generate: "$arg".');
      exit(64);
    }
  }

  try {
    final result = runMorphixGenerator(
      packageDir: Directory(dirPath),
      checkOnly: checkOnly,
    );

    if (checkOnly) {
      if (!result.isInSync) {
        if (result.catalogOutOfSync) {
          stderr.writeln(
            'Erro: lib/morphix_catalog.g.dart esta desatualizado ou ausente.',
          );
        }
        if (result.manifestOutOfSync) {
          stderr.writeln(
            'Erro: web/morphix_manifest.json esta desatualizado ou ausente.',
          );
        }
        stderr.writeln(
          'Execute "dart run morphix generate" para sincronizar os arquivos.',
        );
        exit(1);
      }
      stdout.writeln(
        'OK: ${result.components.length} componente(s) sincronizado(s) entre '
        'lib/morphix_catalog.g.dart e web/morphix_manifest.json.',
      );
      return;
    }

    stdout.writeln(
      'Gerado com sucesso (${result.components.length} componente(s)): '
      'lib/morphix_catalog.g.dart e web/morphix_manifest.json.',
    );
  } on MorphixGeneratorException catch (e) {
    stderr.writeln('Erro: ${e.message}');
    exit(1);
  }
}

Future<void> _handleServe(List<String> args) async {
  var dirPath = Directory.current.path;
  var device = 'chrome';
  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    if (arg == '--dir' && i + 1 < args.length) {
      dirPath = args[++i];
    } else if (arg == '--device' && i + 1 < args.length) {
      device = args[++i];
    } else {
      stderr.writeln('Argumento desconhecido para serve: "$arg".');
      exit(64);
    }
  }

  try {
    final result = runMorphixGenerator(packageDir: Directory(dirPath));
    stdout.writeln(
      'Catalogo gerado (${result.components.length} componente(s)). '
      'Abrindo com flutter run -d $device...',
    );
  } on MorphixGeneratorException catch (e) {
    stderr.writeln('Erro: ${e.message}');
    exit(1);
  }

  final process = await Process.start(
    'flutter',
    ['run', '-d', device],
    workingDirectory: dirPath,
    mode: ProcessStartMode.inheritStdio,
    runInShell: Platform.isWindows,
  );
  exit(await process.exitCode);
}

void _handleInit(List<String> args) {
  var dirPath = Directory.current.path;
  var catalogDir = 'morphix_ds_catalog';
  var defaultBranch = 'main';
  var workflowRef = 'main';
  MorphixInitCi? ci;
  var withExample = false;
  var force = false;

  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    if (arg == '--force') {
      force = true;
    } else if (arg == '--with-example') {
      withExample = true;
    } else if (arg == '--dir' && i + 1 < args.length) {
      dirPath = args[++i];
    } else if (arg == '--catalog-dir' && i + 1 < args.length) {
      catalogDir = args[++i];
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

  final result = runMorphixInit(
    rootDir: Directory(dirPath),
    catalogDir: catalogDir,
    defaultBranch: defaultBranch,
    workflowRef: workflowRef,
    ci: ci,
    withExample: withExample,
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
  stdout.writeln('');
  stdout.writeln('Proximos passos:');
  final steps = [
    'Rode "cd ${result.catalogDir} && dart run morphix generate"',
    'Rode "dart run morphix doctor" na raiz para validar a configuracao',
    ...result.notes,
    'Faca push na branch "${result.defaultBranch}" para publicar a Base e o Studio.',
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

  final report = runMorphixDoctor(
    rootDir: Directory(dirPath),
    configPath: configPath,
  );

  if (jsonOutput) {
    stdout.writeln(const JsonEncoder.withIndent('  ').convert(report.toJson()));
    exit(report.hasErrors ? 1 : 0);
  }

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

  exit(report.hasErrors ? 1 : 0);
}

void _printUsage() {
  stdout.writeln('''
Morphix CLI

Uso:
  dart run morphix generate [--check] [--dir <caminho>]
      Le as classes com @Morphix e as funcoes com @Story em lib/ e nos
      widgets_dirs do morphix.yaml, e gera:
      - lib/morphix_catalog.g.dart
      - web/morphix_manifest.json
      Com --check, valida se os arquivos estao sincronizados sem sobrescrever.

  dart run morphix init [opcoes]
      Cria morphix.yaml e o pipeline da CI do time na raiz do repositorio.
      Opcoes:
        --dir <caminho>           Raiz do repositorio (padrao: diretorio atual)
        --catalog-dir <caminho>   Diretorio do catalogo (padrao: morphix_ds_catalog)
        --default-branch <nome>   Branch base das PRs (padrao: main)
        --ref <tag|branch>        Versao do Morphix usada na CI (padrao: main)
        --ci <github|azure|gitlab|none>  CI do time (padrao: detectada pelo repo)
        --with-example            Cria lib/main.dart e um widget SampleButton com @Morphix
        --force                   Sobrescreve arquivos existentes

  dart run morphix doctor [--dir <caminho>] [--config <arquivo>] [--json]
      Diagnostica morphix.yaml, Flutter Web, sincronizacao do catalogo e GitHub Actions.

  dart run morphix serve [--dir <caminho>] [--device <id>]
      Gera o catalogo e abre com "flutter run -d chrome" (ou o device informado).

  dart run morphix ci [run|context] [--config <arquivo>] [--studio-ref <tag>]
      Pipeline de preview e revisao visual. Roda em GitHub Actions, Azure
      Pipelines, GitLab CI ou qualquer CI (veja docs/ci.md).
''');
}
