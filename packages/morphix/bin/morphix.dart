import 'dart:io';

import 'package:morphix/src/generator/morphix_generator.dart';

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
  var force = false;

  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    if (arg == '--force') {
      force = true;
    } else if (arg == '--dir' && i + 1 < args.length) {
      dirPath = args[++i];
    }
  }

  final rootDir = Directory(dirPath);
  final morphixYaml = File('${rootDir.path}/morphix.yaml');
  final workflowFile = File('${rootDir.path}/.github/workflows/morphix.yml');

  if (!morphixYaml.existsSync() || force) {
    morphixYaml.writeAsStringSync('''
catalog_dir: morphix_ds_catalog
default_branch: main
flutter_channel: stable
widgets_dirs:
  - lib/src/widgets
''');
    stdout.writeln('Criado: morphix.yaml');
  } else {
    stdout.writeln('Ja existe (mantido): morphix.yaml');
  }

  if (!workflowFile.existsSync() || force) {
    workflowFile.parent.createSync(recursive: true);
    workflowFile.writeAsStringSync('''
name: Morphix

on:
  push:
  pull_request:
    types: [opened, synchronize, reopened]

permissions:
  contents: write
  pull-requests: write

jobs:
  morphix:
    uses: pablostefan/morphix/.github/workflows/reusable-preview.yml@main
''');
    stdout.writeln('Criado: .github/workflows/morphix.yml');
  } else {
    stdout.writeln('Ja existe (mantido): .github/workflows/morphix.yml');
  }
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

  dart run morphix init [--force] [--dir <caminho>]
      Cria morphix.yaml e .github/workflows/morphix.yml na raiz do repositorio.
''');
}
