import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

typedef Json = Map<String, Object?>;

Json object(Object? value) => value is Json ? value : const {};
List<Json> objects(Object? value) =>
    value is List ? value.whereType<Json>().toList() : const [];
String? string(Object? value) => value is String ? value : null;

class ContextError implements Exception {
  const ContextError(this.message);
  final String message;
}

final _repositoryPattern = RegExp(
  r'^[A-Za-z0-9][A-Za-z0-9-]{0,38}/[A-Za-z0-9_.-]{1,100}$',
);
final _shaPattern = RegExp(r'^[0-9a-fA-F]{40}$');
final _idPattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9_.-]{0,127}$');

bool validSha(Object? value) =>
    value is String && value.length == 40 && _shaPattern.hasMatch(value);
bool validId(Object? value) =>
    value is String &&
    !value.contains(RegExp(r'[^A-Za-z0-9_.-]')) &&
    _idPattern.hasMatch(value) &&
    value != '.' &&
    value != '..';

bool shaMatches(Object? value, String expected) =>
    value is String &&
    value.length >= 12 &&
    value.length <= 40 &&
    RegExp(r'^[0-9a-fA-F]+$').hasMatch(value) &&
    expected.toLowerCase().startsWith(value.toLowerCase());

bool safeRelativePath(String value) =>
    value.isNotEmpty &&
    value.length <= 1024 &&
    !value.contains(RegExp(r'[\\:%?#\x00-\x1f\x7f]')) &&
    value.split('/').every((s) => s.isNotEmpty && s != '.' && s != '..');

String slug(String branch) =>
    branch.toLowerCase().replaceAll(RegExp(r'[^a-z0-9._-]'), '-');

class Config {
  Config({
    required this.repository,
    this.defaultBranch = 'main',
    this.packageDir = '',
    this.previewEnabled = true,
    this.maxDepth = 3,
    this.globals = const [],
    this.token,
    this.fixtureDir,
    this.botLogin = 'github-actions[bot]',
  }) {
    if (!_repositoryPattern.hasMatch(repository) ||
        repository.contains(RegExp(r'\s')) ||
        repository.split('/').last == '.' ||
        repository.split('/').last == '..') {
      throw const ContextError('Expected a GitHub repository owner/name.');
    }
    if (!validId(slug(defaultBranch)) ||
        (packageDir.isNotEmpty && !safeRelativePath(packageDir))) {
      throw const ContextError('Invalid default_branch or package_dir.');
    }
    if (maxDepth < 1 || maxDepth > 20) {
      throw const ContextError('graph.max_depth must be between 1 and 20.');
    }
    if (!RegExp(r'^[A-Za-z0-9_-]{1,100}(\[bot\])?$').hasMatch(botLogin)) {
      throw const ContextError('Invalid trusted comment author.');
    }
  }

  final String repository;
  final String defaultBranch;
  final String packageDir;
  final bool previewEnabled;
  final int maxDepth;
  final List<String> globals;
  final String? token;
  final String? fixtureDir;
  final String botLogin;

  Uri get site {
    final parts = repository.split('/');
    return Uri.https(
      '${parts.first.toLowerCase()}.github.io',
      '/${parts.last}/',
    );
  }

  Uri? preview(String branch, String artifact, String sha) {
    if (!previewEnabled ||
        !validId(slug(branch)) ||
        !safeRelativePath(artifact) ||
        !validSha(sha)) {
      return null;
    }
    return site
        .resolve('${slug(branch)}/$artifact')
        .replace(queryParameters: {'v': sha.substring(0, 12)});
  }

  int parsePr(Object? argument) {
    final number = argument is int
        ? argument
        : argument is String
        ? int.tryParse(argument)
        : null;
    if (number != null && number > 0 && number <= 2147483647) return number;
    if (argument is String && argument.length <= 512) {
      final url = Uri.tryParse(argument);
      if (url != null &&
          url.scheme == 'https' &&
          url.host == 'github.com' &&
          !url.hasPort &&
          url.userInfo.isEmpty &&
          !url.hasQuery &&
          !url.hasFragment) {
        final parts = url.pathSegments;
        if (parts.length == 4 &&
            parts[2] == 'pull' &&
            parts.take(2).join('/').toLowerCase() == repository.toLowerCase()) {
          final n = int.tryParse(parts.last);
          if (n != null && n > 0 && n <= 2147483647) return n;
        }
      }
    }
    throw const ContextError(
      'pr must be a positive number or a GitHub PR URL for the configured repository.',
    );
  }

  String redact(String value) {
    final secret = token;
    if (secret != null && secret.isNotEmpty) {
      value = value.replaceAll(secret, '[REDACTED]');
    }
    return value
        .replaceAll(
          RegExp(
            r'github_pat_[A-Za-z0-9_]+|gh[pousr]_[A-Za-z0-9]+',
            caseSensitive: false,
          ),
          '[REDACTED]',
        )
        .replaceAll(RegExp(r'https?://[^\s/@]+:[^\s/@]+@'), '[REDACTED URL]')
        .replaceAll(
          RegExp(
            r'((?:token|password|secret|api[_-]?key)\s*[:=]\s*)[^\r\n,;]+',
            caseSensitive: false,
          ),
          '[REDACTED SECRET]',
        );
  }

  static Future<Config> load({
    required String workspace,
    String? repository,
    String? fixtureDir,
    String? botLogin,
  }) async {
    final root = Directory(workspace).absolute;
    final yamlFile = File(p.join(root.path, 'morphix.yaml'));
    YamlMap yaml = YamlMap();
    if (await yamlFile.exists()) {
      if (await yamlFile.length() > 256 * 1024) {
        throw const ContextError('morphix.yaml is too large.');
      }
      final data = loadYaml(await yamlFile.readAsString());
      if (data is! YamlMap) throw const ContextError('Invalid morphix.yaml.');
      yaml = data;
    }
    repository ??= Platform.environment['GITHUB_REPOSITORY'];
    if (repository == null) {
      final process = await Process.start(
        'git',
        ['config', '--get', 'remote.origin.url'],
        workingDirectory: root.path,
        runInShell: false,
      );
      final output = process.stdout
          .transform(const SystemEncoding().decoder)
          .join();
      final status = await process.exitCode.timeout(
        const Duration(seconds: 5),
        onTimeout: () {
          process.kill();
          return -1;
        },
      );
      if (status == 0) {
        final remote = (await output).trim();
        repository = RegExp(
          r'^(?:https://github\.com/|git@github\.com:|ssh://git@github\.com/)([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)$',
        ).firstMatch(remote)?.group(1)?.replaceFirst(RegExp(r'\.git$'), '');
      }
    }
    if (repository == null) {
      throw const ContextError(
        'Configure --repo owner/name or a GitHub origin.',
      );
    }
    final previews = yaml['previews'];
    final target = previews is Map
        ? previews['target'] ?? 'gh-pages'
        : 'gh-pages';
    final publicUrl = previews is Map ? previews['public_url'] : null;
    final graph = yaml['graph'];
    return Config(
      repository: repository,
      defaultBranch: string(yaml['default_branch']) ?? 'main',
      packageDir: (string(yaml['package_dir']) ?? '')
          .replaceFirst(RegExp(r'^\./'), '')
          .replaceFirst(RegExp(r'/$'), '')
          .replaceFirst(RegExp(r'^\.$'), ''),
      previewEnabled:
          target is String &&
          target.toLowerCase() == 'gh-pages' &&
          (publicUrl == null ||
              publicUrl == '' ||
              (publicUrl is String &&
                  publicUrl.replaceFirst(RegExp(r'/+$'), '') ==
                      'https://${repository.split('/').first.toLowerCase()}.github.io/${repository.split('/').last}')),
      globals: graph is Map && graph['globals'] is List
          ? (graph['globals'] as List).whereType<String>().toList()
          : const [],
      maxDepth: graph is Map && graph['max_depth'] is int
          ? graph['max_depth'] as int
          : 3,
      token: Platform.environment['GITHUB_TOKEN'],
      fixtureDir: fixtureDir,
      botLogin: botLogin ?? 'github-actions[bot]',
    );
  }
}
