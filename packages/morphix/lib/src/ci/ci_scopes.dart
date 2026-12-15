import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'ci_config.dart';
import 'ci_errors.dart';
import 'ci_yaml.dart';

final _scopePattern = RegExp(r'^[a-z0-9][a-z0-9_-]*$');

String readCiScope(Map<String, String> environment) {
  final id = environment['MORPHIX_SCOPE'] ?? '';
  if (id.isNotEmpty && !_scopePattern.hasMatch(id)) {
    _invalid('Invalid MORPHIX_SCOPE. Use a lowercase scope id.');
  }
  return id;
}

Map<String, String> _validateSites(Map<String, Object?> sites) {
  final seen = <String>{};
  for (final entry in sites.entries) {
    final address = entry.value;
    final uri = address is String ? Uri.tryParse(address) : null;
    if (!_scopePattern.hasMatch(entry.key) ||
        address is! String ||
        RegExp(r'[\s\\\x00-\x1f\x7f]').hasMatch(address) ||
        uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        RegExp(r'^https://[^/]*@', caseSensitive: false).hasMatch(address) ||
        uri.port > 65535 ||
        uri.hasQuery ||
        uri.hasFragment) {
      _invalid(
        'Expected an HTTPS Studio URL without credentials, query or fragment.',
      );
    }
    if (!seen.add(uri.toString().replaceFirst(RegExp(r'/+$'), ''))) {
      _invalid('Teams must have distinct Studio URLs.');
    }
  }
  return sites.cast<String, String>();
}

Map<String, String> readCiTeamSites(Map<String, String> environment) {
  final raw = environment['MORPHIX_TEAM_SITES'];
  if (raw == null || raw.isEmpty) return const {};
  try {
    final sites = jsonDecode(raw);
    if (sites is! Map<String, Object?> ||
        !sites.containsKey(readCiScope(environment))) {
      _invalid('MORPHIX_TEAM_SITES must include the current team.');
    }
    return _validateSites(sites);
  } on FormatException {
    _invalid('Invalid JSON in MORPHIX_TEAM_SITES.');
  }
}

final ciScope = readCiScope(Platform.environment);
final scopeSuffix = ciScope.isEmpty ? '' : '-$ciScope';

Future<int> runScopesCommand(List<String> args) async {
  final options = <String, String>{};
  for (var i = 0; i < args.length; i += 2) {
    final key = args[i];
    if (!const {'--workspace', '--scope', '--from', '--to'}.contains(key) ||
        options.containsKey(key) ||
        i + 1 == args.length ||
        args[i + 1].startsWith('--') ||
        args[i + 1].trim().isEmpty) {
      stderr.writeln('Invalid or incomplete ci scopes option: $key');
      return 64;
    }
    options[key] = args[i + 1];
  }
  try {
    stdout.writeln(jsonEncode(await planCiScopes(
      workspace: options['--workspace'] ?? 'morphix.workspace.yaml',
      from: options['--from'],
      to: options['--to'],
      scope: options['--scope'],
    )));
    return 0;
  } on MorphixCiError catch (e) {
    stderr.writeln(e);
    return 1;
  }
}

Never _invalid(String detail) => throw MorphixCiError.of(
      MorphixCiCode.configInvalid,
      detail: 'Workspace: $detail',
    );

String _path(Object? value) {
  if (value is! String ||
      !RegExp(r'^[a-zA-Z0-9_./-]+$').hasMatch(value) ||
      value
          .split('/')
          .any((part) => part.isEmpty || part == '.' || part == '..')) {
    _invalid('Expected a relative repository path, got "$value".');
  }
  return value;
}

/// A read-only plan. The checked-out workspace owns the config paths, even
/// when the comparison includes deletions or renames.
Future<Map<String, Object>> planCiScopes({
  required String workspace,
  String? from,
  String? to,
  String? scope,
}) async {
  try {
    final file = File(workspace).absolute;
    final root = file.parent.resolveSymbolicLinksSync();
    if (to != null && from == null) _invalid('--to requires --from.');
    final yaml =
        parseYamlSubset(file.readAsStringSync(), rejectDuplicateKeys: true);
    final entries = yaml['scopes'];
    if (entries is! Map<String, Object?> || entries.isEmpty) {
      _invalid('Expected a non-empty scopes map.');
    }
    if (scope != null && !entries.containsKey(scope)) {
      _invalid(
          'Unknown scope "$scope". Available: ${entries.keys.join(', ')}.');
    }
    final changes =
        from == null ? null : await _changedFiles(root, from, to ?? 'HEAD');
    final include = <Map<String, String>>[];
    final sites = <String, Object?>{};
    final roots = <String>{};
    final destinations = <String>{};
    final bucketPrefixes = <String, List<String>>{};
    for (final entry in entries.entries) {
      final id = entry.key;
      final settings = entry.value;
      if (!_scopePattern.hasMatch(id) ||
          settings is! Map<String, Object?> ||
          settings.keys.any(
            (key) => !const {'config', 'paths', 'studio_url'}.contains(key),
          )) {
        _invalid(
          'Invalid scope "$id". Use a lowercase id, config and optional paths or studio_url.',
        );
      }
      if (settings.containsKey('studio_url')) {
        sites[id] = settings['studio_url'];
      }
      final config = _path(settings['config']);
      final dir = p.posix.dirname(config);
      if (p.posix.basename(config) != 'morphix.yaml' || !roots.add(dir)) {
        _invalid('$id needs its own directory with morphix.yaml.');
      }
      final extra = settings['paths'] ?? const [];
      if (extra is! List) _invalid('$id.paths must be a list.');
      // A root package must not implicitly claim every nested team.
      if (dir == '.' && extra.isEmpty) {
        _invalid('$id needs explicit paths for the root package.');
      }
      final paths = {if (dir == '.') config else dir, ...extra.map(_path)};
      final local = File(p.normalize(p.join(root, config)));
      if (local.resolveSymbolicLinksSync() != local.path) {
        _invalid('$config must not follow symbolic links.');
      }
      final ci = MorphixCiConfig.load(local.path);
      final package = ci.packageDir.isEmpty || ci.packageDir == '.'
          ? dir
          : p.posix.join(dir, _path(ci.packageDir));
      final folder = Directory(p.normalize(p.join(root, package)));
      if (folder.resolveSymbolicLinksSync() != folder.path) {
        _invalid('$package must not follow symbolic links.');
      }
      final previews = ci.previews;
      final bucket = previews.bucket;
      if (bucket != null) {
        final prefixes = bucketPrefixes.putIfAbsent(
            '${bucket.provider}:${bucket.name}', () => []);
        final prefix = bucket.prefix;
        if (prefix.isNotEmpty &&
            prefix
                .split('/')
                .any((part) => part.isEmpty || part == '.' || part == '..')) {
          _invalid('Invalid bucket prefix for $id.');
        }
        if (prefixes.any((other) =>
            other.isEmpty ||
            prefix.isEmpty ||
            other == prefix ||
            other.startsWith('$prefix/') ||
            prefix.startsWith('$other/'))) {
          _invalid('$id overlaps another bucket destination.');
        }
        prefixes.add(prefix);
      }
      final impact = ci.impactCenter;
      for (final destination in [
        if (previews.target == PreviewTargetKind.ghPages)
          'pages:${previews.ghPagesBranch}',
        if (impact.enabled && impact.storage == ImpactCenterStorage.api)
          'api:${impact.apiUrl.replaceFirst(RegExp(r'/+$'), '')}',
      ]) {
        if (!destinations.add(destination)) {
          _invalid(
              '$id shares a publication destination. Use separate destinations or artifact previews.');
        }
      }
      if (scope != null && scope != id) continue;
      if (changes != null &&
          !changes.contains(p.basename(file.path)) &&
          !changes.any((name) =>
              paths.any((path) => name == path || name.startsWith('$path/')))) {
        continue;
      }
      include.add({'scope': id, 'config': config, 'package': package});
    }
    final directory = _validateSites(sites);
    if (directory.length > 1) {
      final encoded = jsonEncode(directory);
      for (final job in include) {
        if (directory.containsKey(job['scope'])) job['teamSites'] = encoded;
      }
    }
    return {'include': include};
  } on IOException catch (e) {
    _invalid(e.toString());
  } on FormatException catch (e) {
    _invalid(e.message);
  }
}

Future<Set<String>> _changedFiles(String root, String from, String to) async {
  Future<String> git(List<String> args) async {
    final result = await Process.run('git', args, workingDirectory: root);
    if (result.exitCode != 0) {
      _invalid(
          'Cannot compare Git revisions. Check refs and fetch full history.');
    }
    return result.stdout as String;
  }

  if ((await git(['rev-parse', '--show-prefix'])).trim().isNotEmpty) {
    _invalid('Place the workspace at the Git repository root.');
  }
  Future<String> commit(String ref) async => (await git(
          ['rev-parse', '--verify', '--end-of-options', '$ref^{commit}']))
      .trim();
  final base = await commit(from);
  final head = await commit(to);
  // Keep both sides of a move, even across teams, and preserve newlines.
  final names = await git(
      ['diff', '--name-only', '--no-renames', '-z', '$base...$head', '--']);
  return names.split('\x00').where((name) => name.isNotEmpty).toSet();
}
