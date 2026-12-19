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

/// Reads the opt-in capture configuration from the consumer package.
Map<String, Object?> _captureConfig(Directory root) {
  final file = File(p.join(root.path, 'morphix.yaml'));
  if (!file.existsSync()) return {};
  final yaml = file.readAsStringSync();
  // Existing projects without capture settings keep their current parser behavior.
  if (!RegExp(r'''^['"]?capture['"]?\s*:''', multiLine: true).hasMatch(yaml)) {
    return {};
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
  if (capture == null) return {};
  if (capture is! Map<String, Object?>) {
    throw const FormatException('capture deve ser um mapa.');
  }
  return capture;
}

Map<String, String> loadCaptureBrandConfig(Directory root) {
  final config = _captureConfig(root);
  if (!config.containsKey('brands')) return {};
  final raw = config['brands'];
  const invalid = FormatException('Confira capture.brands em morphix.yaml.');
  if (raw is! Map<String, Object?> || raw.isEmpty) throw invalid;
  final valid = RegExp(r'^[A-Za-z0-9_-]{1,100}$');
  final result = <String, String>{};
  for (final entry in raw.entries) {
    if (!valid.hasMatch(entry.key) ||
        entry.value is! String ||
        !valid.hasMatch(entry.value as String)) {
      throw invalid;
    }
    result[entry.key] = entry.value as String;
  }
  return result;
}

Map<String, Map<String, String>> loadCaptureVariants(Directory root) {
  final config = _captureConfig(root);
  if (!config.containsKey('variants')) return {};
  final raw = config['variants'];
  final result = <String, Map<String, String>>{};
  const invalid = FormatException('Confira capture.variants em morphix.yaml.');
  if (raw is! Map<String, Object?> || raw.isEmpty) throw invalid;
  for (final entry in raw.entries) {
    final states = entry.value;
    if (!RegExp(r'^[A-Za-z0-9_-]+/[A-Za-z0-9_-]+/[A-Za-z0-9_-]+$')
            .hasMatch(entry.key) ||
        states is! Map<String, Object?> ||
        states.isEmpty) {
      throw invalid;
    }
    final page = entry.key.substring(0, entry.key.lastIndexOf('/'));
    final labels = result[entry.key] = <String, String>{};
    for (final state in states.entries) {
      final label = state.value;
      final screen = '$page/${state.key}';
      if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(state.key) ||
          screen == entry.key ||
          label is! String ||
          label.trim().isEmpty ||
          label.trim() == 'Padrão' ||
          labels.containsValue(label.trim())) {
        throw invalid;
      }
      labels[screen] = label.trim();
    }
  }
  return result;
}

CaptureFactories? loadCaptureFactories(Directory root) {
  final capture = _captureConfig(root);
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
