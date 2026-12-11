import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

const agentCatalogRelativePath = '.dart_tool/morphix/agent';
const agentCatalogSchemaVersion = 1;
const maxCatalogSearchLimit = 100;
const maxCatalogIndexBytes = 16 * 1024 * 1024;
const maxCatalogEntryBytes = 1024 * 1024;
const maxCatalogEntries = 10000;
const _maxSourceBytes = 16 * 1024 * 1024;
const _maxTotalSourceBytes = 256 * 1024 * 1024;
const _maxScannedEntities = 200000;

typedef AgentJson = Map<String, Object?>;

class AgentCatalogException implements Exception {
  const AgentCatalogException(this.message, {this.status = 'error'});

  final String message;
  final String status;

  @override
  String toString() => message;
}

String catalogDigest(String value) =>
    sha256.convert(utf8.encode(value)).toString();

String encodeCatalogJson(AgentJson value) =>
    '${const JsonEncoder.withIndent('  ').convert(value)}\n';

bool validCatalogId(String id) =>
    id.isNotEmpty && !id.contains(RegExp(r'[^a-z0-9_-]'));

bool validCatalogSource(AgentJson source) {
  final package = source['package'];
  final packages = source['packages'];
  final revision = source['revision'];
  final dirty = source['dirty'];
  final digest = source['inputDigest'];
  final validPackage = RegExp(r'^[A-Za-z0-9_]+$');
  return source['origin'] == 'workspace' &&
      packages is List &&
      packages.every((name) => name is String && validPackage.hasMatch(name)) &&
      (package == null || packages.contains(package)) &&
      (revision == null ||
          (revision is String &&
              RegExp(r'^(?:[a-f0-9]{40}|[a-f0-9]{64})$').hasMatch(revision))) &&
      (dirty == null || dirty is bool) &&
      source['digestAlgorithm'] == 'sha256' &&
      digest is String &&
      RegExp(r'^[a-f0-9]{64}$').hasMatch(digest);
}

String catalogRelativePath(String root, String path) {
  final normalized = p.normalize(p.absolute(path));
  if (normalized == root) return '.';
  if (!p.isWithin(root, normalized)) {
    throw const AgentCatalogException(
      'Catalog paths must stay within the repository.',
    );
  }
  return p.relative(normalized, from: root).replaceAll('\\', '/');
}

bool _validRelativePath(String path) =>
    path.isNotEmpty &&
    !path.contains('\\') &&
    !path.contains(':') &&
    !path.contains(RegExp(r'[\x00-\x1f\x7f]')) &&
    !path.startsWith('/') &&
    path.split('/').every((seg) => seg.isNotEmpty && seg != '.' && seg != '..');

/// Checks the entire path, without following symlinks inside the trusted root.
/// A missing suffix is allowed for new outputs.
String checkedCatalogPath(
  String root,
  String relative, {
  bool allowRoot = false,
}) {
  if (allowRoot && relative == '.') return root;
  if (!_validRelativePath(relative)) {
    throw const AgentCatalogException('Invalid relative catalog path.');
  }
  var current = root;
  for (final segment in relative.split('/')) {
    current = p.join(current, segment);
    if (FileSystemEntity.typeSync(current, followLinks: false) ==
        FileSystemEntityType.link) {
      throw const AgentCatalogException(
        'Symbolic links are not allowed in catalog paths.',
      );
    }
  }
  return current;
}

String readCatalogText(String path, int maxBytes) {
  final type = FileSystemEntity.typeSync(path, followLinks: false);
  if (type != FileSystemEntityType.file) {
    throw const AgentCatalogException(
      'Catalog artifact unavailable.',
      status: 'unavailable',
    );
  }
  final file = File(path).openSync();
  try {
    final length = file.lengthSync();
    if (length > maxBytes) {
      throw const AgentCatalogException(
        'Catalog artifact exceeds the size limit.',
      );
    }
    // Allocate for this file, not the maximum permitted size on every read.
    // An additional byte detects growth after the initial length check.
    final bytes = file.readSync(length + 1);
    if (bytes.length > maxBytes) {
      throw const AgentCatalogException(
        'Catalog artifact exceeds the size limit.',
      );
    }
    if (bytes.length != length || file.lengthSync() != length) {
      throw const AgentCatalogException(
        'Catalog input changed while reading; retry the query.',
      );
    }
    return utf8.decode(bytes);
  } finally {
    file.closeSync();
  }
}

/// Checking freshness never executes Git status, hooks or a build. The only
/// subprocess needed by the reader is this fixed revision query.
String? catalogGitRevision(String root) {
  try {
    final head = Process.runSync(
      'git',
      ['rev-parse', '--verify', 'HEAD'],
      workingDirectory: root,
      runInShell: false,
    );
    final revision = (head.stdout as String).trim();
    return head.exitCode == 0 &&
            RegExp(r'^(?:[a-f0-9]{40}|[a-f0-9]{64})$').hasMatch(revision)
        ? revision
        : null;
  } on ProcessException {
    return null;
  }
}

List<String> scanCatalogPaths(String root, List<String> dirs) {
  final paths = <String>{};
  final visited = <String>{};
  final pending = <Directory>[
    for (final dir in dirs)
      Directory(checkedCatalogPath(root, dir, allowRoot: true)),
  ];
  var scannedEntities = 0;
  while (pending.isNotEmpty) {
    final directory = pending.removeLast();
    final relative = catalogRelativePath(root, directory.path);
    if (!visited.add(relative) ||
        relative.split('/').any((s) => s == '.dart_tool' || s == 'build') ||
        !directory.existsSync()) {
      continue;
    }
    for (final entity in directory.listSync(followLinks: false)) {
      if (++scannedEntities > _maxScannedEntities) {
        throw const AgentCatalogException(
          'Catalog source scan exceeds the limit.',
        );
      }
      if (entity is Directory) {
        pending.add(entity);
      } else if (entity is File) {
        final path = catalogRelativePath(root, entity.path);
        if (path.endsWith('.dart') &&
            !path.endsWith('.g.dart') &&
            !path.endsWith('.freezed.dart')) {
          paths.add(path);
        }
      }
    }
  }
  return paths.toList()..sort();
}

String catalogInputDigest(List<String> dirs, Map<String, String?> files) {
  final sorted = files.keys.toList()..sort();
  return catalogDigest(
    jsonEncode({
      'schemaVersion': agentCatalogSchemaVersion,
      'widgetsDirs': dirs,
      'inputs': {for (final key in sorted) key: files[key]},
    }),
  );
}

bool sameCatalogScan(String root, List<String> dirs, List<String> scanned) =>
    jsonEncode(scanCatalogPaths(root, dirs)) == jsonEncode(scanned);

bool sameCatalogFiles(String root, Map<String, String?> files) {
  if (files.length > _maxScannedEntities) return false;
  var remainingBytes = _maxTotalSourceBytes;
  for (final entry in files.entries) {
    final path = checkedCatalogPath(root, entry.key);
    String? actual;
    if (File(path).existsSync()) {
      final limit = remainingBytes < _maxSourceBytes
          ? remainingBytes
          : _maxSourceBytes;
      final content = readCatalogText(path, limit);
      remainingBytes -= utf8.encode(content).length;
      actual = catalogDigest(content);
    }
    if (actual != entry.value) return false;
  }
  return true;
}
