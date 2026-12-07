import 'dart:io';

import 'package:morphix/src/generator/morphix_generator.dart';
import 'package:morphix/src/generator/morphix_init.dart';

void main(List<String> args) {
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

void _handleInit(List<String> args) {
  var dirPath = Directory.current.path;
  var catalogDir = 'morphix_ds_catalog';
  var defaultBranch = 'main';
  var workflowRef = 'v0.2.0';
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
  stdout.writeln('');
  stdout.writeln('Proximos passos:');
  stdout.writeln(
    '  1. Rode "cd ${result.catalogDir} && dart run morphix generate"',
  );
  stdout.writeln(
    '  2. Ative Settings -> Pages (Source: Deploy from branch `gh-pages` `/`)',
  );
  stdout.writeln(
    '  3. Faca push na branch "${result.defaultBranch}" para gerar a Base e o Studio.',
  );
}

void _printUsage() {
  stdout.writeln('''
Morphix CLI

Uso:
  dart run morphix generate [--check] [--dir <caminho>]
      Escaneia anotacoes @MorphixPreview em lib/ e gera:
      - lib/morphix_catalog.g.dart
      - web/morphix_manifest.json
      Com --check, valida se os arquivos estao sincronizados sem sobrescrever.

  dart run morphix init [opcoes]
      Cria morphix.yaml e .github/workflows/morphix.yml na raiz do repositorio.
      Opcoes:
        --dir <caminho>           Raiz do repositorio (padrao: diretorio atual)
        --catalog-dir <caminho>   Diretorio do catalogo (padrao: morphix_ds_catalog)
        --default-branch <nome>   Branch base das PRs (padrao: main)
        --ref <tag|branch>        Versao dos reusable workflows (padrao: v0.2.0)
        --with-example            Cria lib/main.dart e sample_button_preview.dart iniciais
        --force                   Sobrescreve arquivos existentes
''');
}
