import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../catalog_support.dart';

/// An existing snapshot. Queries never run the generator or execute widget
/// code. Details are retrieved only by indexed, validated identifiers.
class AgentCatalog {
  AgentCatalog._(this._dir, this.source, this._entries, this.freshness);

  final String _dir;
  final AgentJson source;
  final List<AgentJson> _entries;
  final String freshness;

  /// Exact IDs owned by this index. Used for validating a snapshot before a
  /// writer replaces its contents.
  Iterable<String> get entryIds =>
      _entries.map((entry) => entry['id'] as String);

  static AgentCatalog open(String directory, {String? localRoot}) {
    var dir = p.normalize(p.absolute(directory));
    if (localRoot != null) {
      final root = Directory(localRoot).resolveSymbolicLinksSync();
      final lexicalRoot = p.normalize(p.absolute(localRoot));
      // The trusted repo root itself may be reached via a system alias; only
      // follow that root, never links inside it.
      final relative = catalogRelativePath(lexicalRoot, dir);
      dir = checkedCatalogPath(root, relative);
    }
    if (!Directory(dir).existsSync()) {
      throw const AgentCatalogException(
        'Catalog not built; run catalog build first.',
        status: 'unavailable',
      );
    }
    if (FileSystemEntity.typeSync(dir, followLinks: false) ==
        FileSystemEntityType.link) {
      throw const AgentCatalogException(
        'Symbolic catalog directories are not allowed.',
      );
    }
    final resolved = Directory(dir).resolveSymbolicLinksSync();
    final data = _readObject(
      checkedCatalogPath(resolved, 'catalog.json'),
      maxCatalogIndexBytes,
    );
    if (data['schemaVersion'] != agentCatalogSchemaVersion ||
        data['source'] is! AgentJson ||
        data['entries'] is! List) {
      throw const AgentCatalogException(
        'Unsupported or invalid catalog index.',
      );
    }
    final entries = <AgentJson>[];
    final ids = <String>{};
    final rawEntries = data['entries'] as List;
    if (rawEntries.length > maxCatalogEntries) {
      throw const AgentCatalogException('Catalog contains too many entries.');
    }
    for (final raw in rawEntries) {
      if (raw is! AgentJson ||
          raw['id'] is! String ||
          !validCatalogId(raw['id'] as String) ||
          !ids.add(raw['id'] as String) ||
          raw['detail'] != 'entries/${raw['id']}.json' ||
          raw['detailDigest'] is! String ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch(raw['detailDigest'] as String) ||
          !const {'component', 'preview'}.contains(raw['kind']) ||
          raw['name'] is! String ||
          raw['title'] is! String) {
        throw const AgentCatalogException('Invalid catalog entry in index.');
      }
      entries.add(raw);
    }
    final source = data['source'] as AgentJson;
    if (!validCatalogSource(source)) {
      throw const AgentCatalogException('Invalid catalog source provenance.');
    }
    final freshness = localRoot == null
        ? 'unverified'
        : _freshness(localRoot, resolved, source);
    return AgentCatalog._(resolved, source, entries, freshness);
  }

  static String _freshness(String localRoot, String dir, AgentJson source) {
    try {
      final root = Directory(localRoot).resolveSymbolicLinksSync();
      final metadata = _readObject(
        checkedCatalogPath(dir, 'inputs.json'),
        maxCatalogIndexBytes,
      );
      if (metadata['schemaVersion'] != agentCatalogSchemaVersion ||
          metadata['inputDigest'] != source['inputDigest']) {
        return 'unverified';
      }
      final dirs = (metadata['widgetsDirs'] as List).cast<String>();
      final scanned = (metadata['scanned'] as List).cast<String>();
      final files = (metadata['files'] as Map).cast<String, String?>();
      if (scanned.any((path) => files[path] == null) ||
          catalogInputDigest(dirs, files) != source['inputDigest']) {
        return 'unverified';
      }
      if (source['revision'] != null &&
          source['revision'] != catalogGitRevision(root)) {
        return 'stale';
      }
      if (!sameCatalogScan(root, dirs, scanned) ||
          !sameCatalogFiles(root, files)) {
        return 'stale';
      }
      return 'verified';
    } catch (_) {
      return 'unverified';
    }
  }

  AgentJson search(
    String query, {
    String? kind,
    int limit = 10,
    int cursor = 0,
  }) {
    if (limit < 1 ||
        limit > maxCatalogSearchLimit ||
        cursor < 0 ||
        (kind != null && !const {'component', 'preview'}.contains(kind))) {
      throw const AgentCatalogException(
        'Invalid search kind, limit or cursor.',
      );
    }
    if (query.length > 512) {
      throw const AgentCatalogException('Catalog search query is too long.');
    }
    final words = _words(query);
    final hits = <({AgentJson entry, int score})>[];
    for (final entry in _entries) {
      if (kind != null && entry['kind'] != kind) continue;
      final score = _score(entry, words, query);
      if (score != null) hits.add((entry: entry, score: score));
    }
    hits.sort((a, b) {
      final score = b.score.compareTo(a.score);
      return score != 0
          ? score
          : (a.entry['id'] as String).compareTo(b.entry['id'] as String);
    });
    final page = hits
        .skip(cursor)
        .take(limit)
        .map(
          (hit) => <String, Object?>{
            for (final key in [
              'id',
              'kind',
              'name',
              'title',
              'description',
              'category',
              'tags',
              'import',
              'detail',
            ])
              if (hit.entry.containsKey(key)) key: hit.entry[key],
            'score': hit.score,
          },
        )
        .toList();
    return {
      'schemaVersion': agentCatalogSchemaVersion,
      'status': freshness == 'verified' ? 'ok' : 'partial',
      'freshness': freshness,
      'source': source,
      'query': query,
      'kind': kind,
      'total': hits.length,
      'limit': limit,
      'cursor': cursor,
      'nextCursor': cursor + page.length < hits.length
          ? cursor + page.length
          : null,
      'results': page,
      if (freshness != 'verified') 'diagnostics': [_freshnessDiagnostic],
    };
  }

  AgentJson show(String id) {
    if (!validCatalogId(id)) {
      throw const AgentCatalogException('Invalid catalog id.');
    }
    final entry = _entries.where((entry) => entry['id'] == id).firstOrNull;
    if (entry == null) {
      throw const AgentCatalogException(
        'Catalog entry not found.',
        status: 'unavailable',
      );
    }
    final content = readCatalogText(
      checkedCatalogPath(_dir, 'entries/$id.json'),
      maxCatalogEntryBytes,
    );
    if (catalogDigest(content) != entry['detailDigest']) {
      throw const AgentCatalogException(
        'Catalog detail digest mismatch; rebuild the catalog.',
      );
    }
    final data = _decodeObject(content);
    final detailSource = data['source'];
    final diagnostics = data['diagnostics'];
    if (!const {
          'ok',
          'partial',
          'unavailable',
          'error',
        }.contains(data['status']) ||
        (data.containsKey('diagnostics') &&
            (diagnostics is! List || diagnostics.any((d) => d is! String))) ||
        data['schemaVersion'] != agentCatalogSchemaVersion ||
        data['id'] != id ||
        data['kind'] != entry['kind'] ||
        detailSource is! AgentJson ||
        !validCatalogSource(detailSource) ||
        detailSource['inputDigest'] != source['inputDigest'] ||
        detailSource['revision'] != source['revision'] ||
        detailSource['dirty'] != source['dirty'] ||
        !(source['packages'] as List).contains(detailSource['package'])) {
      throw const AgentCatalogException('Invalid catalog detail.');
    }
    return {
      ...data,
      if (data['status'] == 'ok' && freshness != 'verified')
        'status': 'partial',
      'freshness': freshness,
      if (freshness != 'verified')
        'diagnostics': [
          ...(data['diagnostics'] as List? ?? []),
          _freshnessDiagnostic,
        ],
    };
  }

  String get _freshnessDiagnostic => freshness == 'stale'
      ? 'Catalog inputs have changed; run catalog build before relying on them.'
      : 'Catalog freshness could not be verified against a local workspace.';
}

AgentJson _readObject(String path, int maxBytes) =>
    _decodeObject(readCatalogText(path, maxBytes));

AgentJson _decodeObject(String text) {
  final decoded = jsonDecode(text);
  if (decoded is! AgentJson) {
    throw const AgentCatalogException('Invalid catalog JSON object.');
  }
  return decoded;
}

List<String> _rawWords(String text) => text
    .toLowerCase()
    .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
    .where((word) => word.isNotEmpty)
    .toList();

List<String> _words(String text) => _rawWords(
  text.replaceAllMapped(
    RegExp(r'([a-z0-9])([A-Z])'),
    (match) => '${match[1]} ${match[2]}',
  ),
);

String _searchValues(Object? raw, List<String> fields) {
  if (raw is! List) return '';
  return [
    for (final row in raw)
      if (row is AgentJson)
        for (final field in fields)
          if (row[field] is String) row[field],
  ].join(' ');
}

int? _score(AgentJson entry, List<String> words, String query) {
  if (words.isEmpty) return 0;
  final fields = <({int weight, String value})>[
    (weight: 12, value: '${entry['id']} ${entry['name']} ${entry['title']}'),
    (weight: 7, value: '${entry['tags'] ?? ''} ${entry['category'] ?? ''}'),
    (
      weight: 5,
      value:
          '${_searchValues(entry['parameters'], const ['name', 'type'])} '
          '${_searchValues(entry['stories'], const ['id', 'name'])} '
          '${entry['import'] ?? ''}',
    ),
    (weight: 3, value: '${entry['description'] ?? ''}'),
  ];
  final tokens = [for (final field in fields) _words(field.value)];
  final unbroken = [for (final field in fields) _rawWords(field.value)];
  // An unbroken identifier such as DsButton or VoidCallback is a phrase,
  // not an AND of unrelated words spread across a component's metadata.
  if (words.length > 1 && !RegExp(r'\s').hasMatch(query.trim())) {
    final phrase = words.join(' ');
    if (!tokens.any(
      (tokens) => ' ${tokens.join(' ')} '.contains(' $phrase '),
    )) {
      return null;
    }
  }
  var score = 0;
  for (final word in words.toSet()) {
    var best = 0;
    for (var i = 0; i < fields.length; i++) {
      final value = [...tokens[i], ...unbroken[i]];
      final weight = value.contains(word)
          ? fields[i].weight
          : value.any((token) => token.startsWith(word))
          ? fields[i].weight ~/ 2
          : 0;
      if (weight > best) best = weight;
    }
    if (best == 0) return null;
    score += best;
  }
  final q = query.trim().toLowerCase();
  if (entry['id'] == q || (entry['name'] as String).toLowerCase() == q) {
    score += 100;
  }
  return score;
}
