import 'dart:io';

import 'package:path/path.dart' as p;

import '../ci/ci_errors.dart';
import '../ci/ci_graph.dart';
import '../ci/ci_process.dart';
import '../ci/ci_yaml.dart';

class CaptureFactories {
  const CaptureFactories(this.sources, this.provided, this.manual);
  final List<String> sources;
  final List<String> provided;
  final List<String> manual;
}

/// Reads the opt-in factory configuration from the consumer package.
CaptureFactories? loadCaptureFactories(Directory root) {
  final file = File(p.join(root.path, 'morphix.yaml'));
  if (!file.existsSync()) return null;
  final yaml = file.readAsStringSync();
  // Existing projects without capture.factories keep their current parser behavior.
  if (!RegExp(r'''^['"]?capture['"]?\s*:''', multiLine: true).hasMatch(yaml)) {
    return null;
  }
  if (RegExp(r'''^\s*['"]?(capture|factories)['"]?\s*:\s*\{''', multiLine: true)
      .hasMatch(yaml)) {
    throw const FormatException('Use mapas em bloco para capture e factories.');
  }
  final Map<String, Object?> config;
  try {
    config = parseYamlSubset(yaml, rejectDuplicateKeys: true);
  } on FormatException {
    throw const FormatException('Chave duplicada em morphix.yaml.');
  }
  final capture = config['capture'];
  if (capture == null) return null;
  if (capture is! Map<String, Object?>) {
    throw const FormatException('capture deve ser um mapa.');
  }
  if (!capture.containsKey('factories')) return null;
  final factories = capture['factories'];
  if (factories is! Map<String, Object?> ||
      factories.keys
          .any((key) => !{'sources', 'provided', 'manual'}.contains(key))) {
    throw const FormatException('Confira as chaves em capture.factories.');
  }
  List<String> list(String key, {bool required = false}) {
    final value = factories[key];
    if (!factories.containsKey(key) && !required) return [];
    if (value is! List ||
        value.any((item) => item is! String || item.isEmpty)) {
      throw FormatException(
          'capture.factories.$key deve ser uma lista de valores.');
    }
    final result = value.cast<String>();
    if ((required && result.isEmpty) ||
        result.toSet().length != result.length) {
      throw FormatException(
          'Confira valores vazios ou duplicados em capture.factories.$key.');
    }
    return result;
  }

  final sources = list('sources', required: true);
  final provided = list('provided');
  final manual = list('manual');
  if (sources.any((source) =>
      !RegExp(r'^[A-Za-z0-9_./-]+$').hasMatch(source) ||
      p.isAbsolute(source) ||
      source.contains('\\') ||
      !source.endsWith('.dart') ||
      source
          .split('/')
          .any((part) => part.isEmpty || part == '.' || part == '..') ||
      source.startsWith('-'))) {
    throw const FormatException(
        'Use caminhos Dart relativos e seguros em sources.');
  }
  final typeName = RegExp(r'^[A-Z][A-Za-z0-9_]*$');
  if ([...provided, ...manual].any((name) => !typeName.hasMatch(name)) ||
      provided.toSet().intersection(manual.toSet()).isNotEmpty) {
    throw const FormatException(
        'Use nomes de classes simples e distintos em provided e manual.');
  }
  return CaptureFactories(sources, provided, manual);
}

/// Runs the isolated generator. A failure must stop capture before Flutter runs.
Future<void> setupCaptureFactories(
    Directory root, CaptureFactories config) async {
  for (final dir in [
    '.dart_tool',
    '.dart_tool/morphix',
    graphToolRelativePath,
    '$graphToolRelativePath/pubspec.yaml',
    '.dart_tool/morphix/capture',
  ]) {
    if (FileSystemEntity.isLinkSync(p.join(root.path, dir))) {
      throw const FormatException(
          'Use um diretório local para os artefatos de captura.');
    }
  }
  final tool = await prepareGraphTool(rootDir: root.path);
  await runStreaming(
    tool.dart.executable,
    [
      'run',
      'morphix_graph:morphix_graph',
      'capture-factories',
      '--root',
      root.path,
      for (final source in config.sources) ...['--source', source],
      for (final name in config.provided) ...['--provided', name],
      for (final name in config.manual) ...['--manual', name],
      '--out',
      p.join(root.path, '.dart_tool', 'morphix', 'capture', 'factories.g.dart'),
    ],
    workingDirectory: tool.dir,
    failCode: MorphixCiCode.graphFailed,
    timeout: const Duration(minutes: 3),
  );
}
