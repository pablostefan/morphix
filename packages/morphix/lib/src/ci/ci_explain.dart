/// A0: offline evidence for a comparison of two exact commits. The artifact
/// is public alongside the preview: never include a patch, arbitrary source
/// text, manifest descriptions/args, command output, or inferred intent.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'ci_diff.dart';
import 'ci_explain_literals.dart';
import 'ci_explain_imports.dart';
import 'ci_impact.dart';
import 'ci_report.dart';
import 'ci_review.dart';

const explanationDirName = 'morphix-explain';
const explanationFileName = 'explain.json';
const _maxComponents = 40;
const _maxFiles = 48;
const _maxFilesPerComponent = 16;
const _maxPatchBytes = 64 * 1024;
const _maxTotalPatchBytes = 512 * 1024;
const _maxArtifactBytes = 512 * 1024;
const _maxLiterals = 12;
const _maxStories = 12;
const _maxVariants = 4;
const _maxGraphLabels = 8;
const _timeout = Duration(seconds: 15);

/// Detailed A0 evidence and its compact projections for the existing review
/// and comment contracts. No A0 result affects the gate.
class DeterministicExplanation {
  DeterministicExplanation._(this._artifact, this.components, this.details);

  final Map<String, Object?> _artifact;
  final Map<String, Map<String, Object?>> components;
  final CommentDetails details;

  ReviewAxis get axis => ReviewAxis(
    enabled: true,
    data: {
      'mode': 'deterministic',
      'components': components.length,
      if (_artifact['omittedComponents'] != 0)
        'omittedComponents': _artifact['omittedComponents'],
    },
  );

  Map<String, Object?> toJson() => _artifact;
}

/// Assemble evidence from the exact Base and Head trees, not the working
/// tree, merge-base, or a PR-supplied patch. [changedFiles] is an advisory
/// ordering hint only (the upstream file list can use a merge-base diff).
/// [packageDir] converts graph paths, which are relative to the Dart package,
/// to repo-relative paths. Without usable graph evidence we inspect only the
/// manifest's direct source/story files and supported direct local imports.
/// Imports are associations only; coverage is partial (no transitive analysis).
/// Returns null when there are no known, safe component candidates. Missing
/// or inconsistent commit identities throw a sanitized error; callers should
/// treat this optional axis as unavailable, never change the visual gate.
Future<DeterministicExplanation?> buildDeterministicExplanation({
  required String rootDir,
  required String sha,
  required String baseSha,
  required String headManifestSha,
  required String baseManifestSha,
  required List<Map<String, Object?>> head,
  required List<Map<String, Object?>> base,
  required Map<String, ComponentChange> changes,
  required Map<String, Object?>? report,
  required GraphImpact? impact,
  required List<String> changedFiles,
  String packageDir = '',
}) async {
  final headById = _byId(head);
  final baseById = _byId(base);
  final known = {...headById.keys, ...baseById.keys};
  final reportComponents = report?['components'];
  final candidateIds = <String>{
    ...changes.keys,
    ...?impact?.components.keys,
    if (reportComponents is Map)
      for (final e in reportComponents.entries)
        if (e.key is String &&
            e.value is Map &&
            const {'changed', 'added', 'removed'}.contains(e.value['status']))
          e.key as String,
  }.intersection(known).toList()..sort();
  if (candidateIds.isEmpty) return null;

  // Do not accept prefixes, symbolic refs, advertised metadata with a
  // mismatching commit, or a synthetic merge checkout stamped as the PR head.
  if (!_isSha(sha) ||
      !_isSha(baseSha) ||
      sha.length != baseSha.length ||
      headManifestSha != sha ||
      (baseManifestSha.isNotEmpty && baseManifestSha != baseSha)) {
    throw StateError('Explanation commit identity is unavailable.');
  }
  // `_emptyReport` in ci_command is a skipped runner, not a measurement. An
  // empty report with no identities gives no visual facts at all.
  final skipped =
      report == null ||
      (reportComponents is Map &&
          reportComponents.isEmpty &&
          report['headSha'] == null &&
          report['baseSha'] == null);
  if (!skipped &&
      (report['schemaVersion'] != 1 ||
          report['headSha'] != sha ||
          report['baseSha'] != baseSha ||
          baseManifestSha != baseSha ||
          reportComponents is! Map)) {
    throw StateError('Explanation visual identity is unavailable.');
  }
  final git = _EvidenceGit(rootDir);
  if (await git.read(['rev-parse', '--verify', 'HEAD'], 256) != sha ||
      await git.read(['rev-parse', '--verify', '$sha^{commit}'], 256) != sha ||
      await git.read(['rev-parse', '--verify', '$baseSha^{commit}'], 256) !=
          baseSha) {
    throw StateError('Explanation commit identity is unavailable.');
  }
  // Plumbing checks staged/working-tree changes without running content
  // conversion filters. A generated or touched tracked Dart file is a safe
  // false negative: the build may not represent the advertised commit.
  final staged = await git.read(
    [
      'diff-index',
      '--cached',
      '--name-only',
      '-z',
      '--no-ext-diff',
      '--no-textconv',
      '--ignore-submodules=all',
      sha,
      '--',
    ],
    _maxPatchBytes,
    trim: false,
  );
  final unstaged = await git.read(
    [
      'diff-files',
      '--name-only',
      '-z',
      '--no-ext-diff',
      '--no-textconv',
      '--ignore-submodules=all',
      '--',
    ],
    _maxPatchBytes,
    trim: false,
  );
  final untracked = await git.read(
    ['ls-files', '--others', '--exclude-standard', '-z'],
    _maxPatchBytes,
    trim: false,
  );
  if ([
    ...staged.split('\u0000'),
    ...unstaged.split('\u0000'),
    ...untracked.split('\u0000'),
  ].any(
    (path) =>
        path.endsWith('.dart') ||
        path.endsWith('pubspec.yaml') ||
        path.endsWith('pubspec.lock'),
  )) {
    throw StateError('Explanation source checkout is not clean.');
  }

  // Graph names/paths are associations only, even with two verified manifests.
  final graph = impact?.baseAvailable == true && baseManifestSha == baseSha
      ? impact
      : null;
  final changedPaths = changedFiles.where(_isSourcePath).toSet();
  final selection = <String, _ComponentFiles>{};
  final imports = _ImportEvidence(git, packageDir, baseSha, sha);
  for (final id in candidateIds.take(_maxComponents)) {
    selection[id] = await _componentFiles(
      id,
      headById[id],
      baseManifestSha == baseSha ? baseById[id] : null,
      graph,
      packageDir,
      changedPaths,
      imports,
    );
  }
  final allPaths = {for (final s in selection.values) ...s.paths}.toList()
    ..sort((a, b) => _comparePaths(a, b, changedPaths));
  final diffs = <String, _FileEvidence>{};
  var totalBytes = 0;
  for (final path in allPaths.take(_maxFiles)) {
    final remaining = _maxTotalPatchBytes - totalBytes;
    if (remaining <= 0 || git.remaining <= Duration.zero) break;
    try {
      final baseKind = await _blobKind(git, baseSha, path);
      final headKind = await _blobKind(git, sha, path);
      if (baseKind == _BlobKind.other ||
          headKind == _BlobKind.other ||
          (baseKind == _BlobKind.missing && headKind == _BlobKind.missing)) {
        diffs[path] = const _FileEvidence(status: 'unavailable');
        continue;
      }
      final result = await git.read(
        [
          'diff',
          '--no-ext-diff',
          '--no-textconv',
          '--no-color',
          '--no-renames',
          '--ignore-submodules=all',
          // Full lexical prefix for conservative comment/string detection.
          // Oversized files are omitted, not parsed from partial context.
          '--unified=4000',
          '--diff-algorithm=myers',
          '--no-indent-heuristic',
          baseSha,
          sha,
          '--',
          path,
        ],
        remaining < _maxPatchBytes ? remaining : _maxPatchBytes,
        trim: false,
      );
      totalBytes += utf8.encode(result).length;
      final extracted = extractCiLiterals(
        file: path,
        patch: result,
        maxLiterals: _maxLiterals,
      );
      diffs[path] = _FileEvidence(
        status: result.isEmpty ? 'unchanged' : 'changed',
        literals: [for (final l in extracted.literals) l.toJson()],
        structural: extracted.hasStructuralChanges,
        sourceChanges: extracted.hasChanges,
        truncated: extracted.truncated,
      );
    } on _GitEvidenceError catch (e) {
      // Discard a partial patch completely; it cannot prove a literal pair.
      totalBytes += e.bytes;
      diffs[path] = _FileEvidence(
        status: e.limit ? 'truncated' : 'unavailable',
      );
    }
  }

  final detailed = <String, Map<String, Object?>>{};
  final summaries = <String, Map<String, Object?>>{};
  final lines = <String>[];
  var estimatedBytes = 2048; // root metadata + bounded JSON formatting margin
  for (final e in selection.entries) {
    final id = e.key;
    final selected = e.value;
    final code = _codeEvidence(selected, diffs);
    final measured = !skipped && reportComponents is Map
        ? reportComponents[id]
        : null;
    final reportThemes = report?['themes'];
    final visual = _visualEvidence(
      measured,
      expectedThemes: reportThemes is List
          ? reportThemes.whereType<String>().toSet()
          : const {},
    );
    final hasBase = baseManifestSha == baseSha;
    final manifest = _manifestFacts(
      headById[id],
      hasBase ? baseById[id] : null,
      baseAvailable: hasBase,
    );
    final associated = _impactEvidence(graph?.components[id]);
    final headline = _headline(code, visual);
    final hypotheses = <String>[
      if (_isVisualChange(visual['status']) && code['hasChanges'] == true)
        'Code and visual changes coexist. The code may be related; causation is not established.',
    ];
    final detail = <String, Object?>{
      'headline': headline,
      if (changes[id] != null) 'change': changes[id]!.name,
      'visual': visual,
      'manifest': manifest,
      'impact': ?associated,
      'deterministic': code,
      'hypotheses': hypotheses,
    };
    // Bound the serialized artifact independently of input sizes; never cut a
    // JSON object or silently pretend that omitted components were inspected.
    final bytes = utf8.encode(jsonEncode({id: detail})).length + 16;
    if (estimatedBytes + bytes > _maxArtifactBytes) break;
    estimatedBytes += bytes;
    detailed[id] = detail;
    summaries[id] = {
      'mode': 'deterministic',
      'headline': headline,
      'status': code['status'],
      'visualStatus': visual['status'],
    };
    lines.add(_commentComponent(id, detail));
  }
  final omitted = candidateIds.length - detailed.length;
  final artifact = <String, Object?>{
    'schemaVersion': 1,
    'sha': sha,
    'baseSha': baseSha,
    'mode': 'deterministic',
    'components': detailed,
    'omittedComponents': omitted,
  };
  final details = CommentDetails(
    block: CommentBlock.explain,
    summary: 'What changed in the code (${detailed.length} component(s))',
    items: candidateIds.length,
    render: (budget) => _renderComment(lines, omitted, budget),
  );
  return DeterministicExplanation._(artifact, summaries, details);
}

enum _BlobKind { file, missing, other }

/// Distinguish no patch for a real tracked Dart file from the same response
/// for a nonexistent path, symlink, submodule, or tree. Never read a link.
Future<_BlobKind> _blobKind(
  _EvidenceGit git,
  String sha,
  String path, {
  Duration? maxTime,
}) async {
  final out = await git.read(
    ['ls-tree', '-z', sha, '--', path],
    1024,
    trim: false,
    maxTime: maxTime,
  );
  if (out.isEmpty) return _BlobKind.missing;
  final parts = out.split('\t');
  if (parts.length != 2 || parts.last != '$path\u0000') return _BlobKind.other;
  final metadata = parts.first.split(' ');
  if (metadata.length != 3 ||
      metadata[1] != 'blob' ||
      !_isSha(metadata[2]) ||
      !const {'100644', '100755'}.contains(metadata[0])) {
    return _BlobKind.other;
  }
  return _BlobKind.file;
}

/// Separate import acquisition budget: exact commit blobs only, cached across
/// components. Reserve time for the ordinary evidence diff loop.
class _ImportEvidence {
  _ImportEvidence(this.git, this.packageDir, this.base, this.head);

  final _EvidenceGit git;
  final String packageDir;
  final String base;
  final String head;
  final _watch = Stopwatch()..start();
  final _results = <String, ({Set<String> paths, bool partial})>{};
  final _names = <String, String?>{};
  final _kinds = <String, _BlobKind>{};
  var _bytes = 256 * 1024;
  var _reads = 64;

  Duration get _remaining {
    final local = const Duration(seconds: 5) - _watch.elapsed;
    final reserve = git.remaining - const Duration(seconds: 8);
    return local < reserve ? local : reserve;
  }

  bool get _budget => _reads > 0 && _bytes > 0 && _remaining > Duration.zero;

  bool _inside(String path) =>
      (packageDir.isEmpty ||
          (_isPath(packageDir) && path.startsWith('$packageDir/'))) &&
      _isPath(path);

  Future<_BlobKind> _kind(String revision, String path) async {
    final key = '$revision:$path';
    if (_kinds.containsKey(key)) return _kinds[key]!;
    if (!_budget) throw const _GitEvidenceError(limit: true);
    _reads--;
    return _kinds[key] = await _blobKind(
      git,
      revision,
      path,
      maxTime: _remaining,
    );
  }

  Future<String> _source(String revision, String path) async {
    if (!_budget) throw const _GitEvidenceError(limit: true);
    _reads--;
    try {
      final contents = await git.read(
        ['cat-file', 'blob', '$revision:$path'],
        _bytes < _maxPatchBytes ? _bytes : _maxPatchBytes,
        trim: false,
        maxTime: _remaining,
      );
      _bytes -= utf8.encode(contents).length;
      return contents;
    } on _GitEvidenceError catch (e) {
      _bytes -= e.bytes;
      rethrow;
    }
  }

  Future<String?> _packageName(String revision) async {
    if (_names.containsKey(revision)) return _names[revision];
    final path = packageDir.isEmpty
        ? 'pubspec.yaml'
        : '$packageDir/pubspec.yaml';
    if (!_inside(path) || await _kind(revision, path) != _BlobKind.file) {
      return _names[revision] = null;
    }
    // Accept only an unambiguous, simple top-level pubspec name.
    final yaml = await _source(revision, path);
    final names = RegExp(
      r'^name[ \t]*:[^\r\n]*',
      multiLine: true,
    ).allMatches(yaml).toList();
    if (names.length != 1) return _names[revision] = null;
    final match = RegExp(
      r'^name[ \t]*:[ \t]*([a-z][a-z0-9_]*)[ \t]*(?:#.*)?$',
    ).firstMatch(names.single.group(0)!);
    return _names[revision] = match?.group(1);
  }

  String? _resolve(String source, String uri, String? name) {
    final root = packageDir.isEmpty ? <String>[] : packageDir.split('/');
    final segments = source.split('/')..removeLast();
    String relative = uri;
    if (uri.startsWith('package:')) {
      if (name == null || !uri.startsWith('package:$name/')) return null;
      relative = uri.substring('package:$name/'.length);
      segments
        ..clear()
        ..addAll(root)
        ..add('lib');
    }
    if (relative.startsWith('/') || !relative.endsWith('.dart')) return null;
    var descended = false;
    for (final part in relative.split('/')) {
      if (part == '.') continue;
      if (part == '..') {
        // A package URI cannot escape its lib/ directory either.
        if (descended ||
            segments.length <=
                root.length + (uri.startsWith('package:') ? 1 : 0)) {
          return null;
        }
        segments.removeLast();
      } else {
        if (!_isPath(part)) return null;
        descended = true;
        segments.add(part);
      }
    }
    final target = segments.join('/');
    return _inside(target) && _isSourcePath(target) ? target : null;
  }

  Future<({Set<String> paths, bool partial})> read(
    String revision,
    String source,
  ) async {
    final key = '$revision:$source';
    final cached = _results[key];
    if (cached != null) return cached;
    final paths = <String>{};
    var partial = false;
    try {
      if (!_inside(source) || await _kind(revision, source) != _BlobKind.file) {
        return _results[key] = (paths: paths, partial: true);
      }
      final parsed = directImportUris(await _source(revision, source));
      partial = parsed.partial;
      for (final uri in parsed.uris) {
        if (!_budget) {
          partial = true;
          break;
        }
        String? name;
        if (uri.startsWith('package:')) {
          name = await _packageName(revision);
          if (name == null) {
            partial = true;
            continue;
          }
          if (!uri.startsWith('package:$name/')) continue;
        } else if (uri.startsWith('dart:')) {
          continue;
        }
        final target = _resolve(source, uri, name);
        if (target == null) {
          partial = true;
          continue;
        }
        // Only publish a path proven to be a regular blob in the revision
        // that imported it, and never include a symlink in either revision.
        if (await _kind(revision, target) != _BlobKind.file ||
            await _kind(revision == head ? base : head, target) ==
                _BlobKind.other) {
          partial = true;
          continue;
        }
        paths.add(target);
      }
    } on _GitEvidenceError {
      partial = true;
    }
    return _results[key] = (paths: paths, partial: partial);
  }
}

/// Atomically publish the complete, bounded JSON. A failed write does not
/// expose a half-written artifact (nor follow a preexisting output symlink).
File writeExplanation(String headDir, DeterministicExplanation explanation) {
  final json = '${jsonEncode(explanation.toJson())}\n';
  if (utf8.encode(json).length > _maxArtifactBytes) {
    throw StateError('Explanation artifact exceeds its size limit.');
  }
  final dir = Directory('$headDir/$explanationDirName');
  final type = FileSystemEntity.typeSync(dir.path, followLinks: false);
  if (type != FileSystemEntityType.notFound &&
      type != FileSystemEntityType.directory) {
    throw StateError('Explanation artifact directory is unavailable.');
  }
  dir.createSync(recursive: true);
  final output = File('${dir.path}/$explanationFileName');
  final outputType = FileSystemEntity.typeSync(output.path, followLinks: false);
  if (outputType != FileSystemEntityType.notFound &&
      outputType != FileSystemEntityType.file) {
    throw StateError('Explanation artifact path is unavailable.');
  }
  final temp = dir.createTempSync('.explain-');
  try {
    final file = File('${temp.path}/explain.json');
    file.writeAsStringSync(json, flush: true);
    return file.renameSync(output.path);
  } finally {
    temp.deleteSync(recursive: true);
  }
}

final _shaPattern = RegExp(r'^(?:[a-f0-9]{40}|[a-f0-9]{64})$');
final _idPattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9_-]{0,95}$');
final _labelPattern = RegExp(r'^[A-Za-z_$][A-Za-z0-9_.$]{0,95}$');
final _pathSegment = RegExp(r'^[A-Za-z0-9_-][A-Za-z0-9_.-]*$');
final _sensitivePath = RegExp(
  r'(^|[_.-])(secrets?|credentials?|passwords?)([_.-]|$)',
  caseSensitive: false,
);

bool _isSha(String value) => _shaPattern.stringMatch(value) == value;
bool _isId(Object? value) =>
    value is String && _idPattern.stringMatch(value) == value;
bool _isLabel(String value) => _labelPattern.stringMatch(value) == value;
bool _isPath(String value) =>
    value.isNotEmpty &&
    value.length <= 240 &&
    value
        .split('/')
        .every(
          (s) =>
              _pathSegment.stringMatch(s) == s && !_sensitivePath.hasMatch(s),
        );
bool _isSourcePath(String value) => value.endsWith('.dart') && _isPath(value);

Map<String, Map<String, Object?>> _byId(List<Map<String, Object?>> values) => {
  for (final m in values)
    if (_isId(m['id'])) m['id'] as String: m,
};

int _comparePaths(String a, String b, Set<String> changedPaths) {
  final byChanged =
      (changedPaths.contains(b) ? 1 : 0) - (changedPaths.contains(a) ? 1 : 0);
  return byChanged == 0 ? a.compareTo(b) : byChanged;
}

class _ComponentFiles {
  const _ComponentFiles(this.paths, this.graph, this.omitted, this.imports);
  final List<String> paths;
  final bool graph;
  final bool omitted;
  final bool imports;
}

Future<_ComponentFiles> _componentFiles(
  String id,
  Map<String, Object?>? head,
  Map<String, Object?>? base,
  GraphImpact? graph,
  String packageDir,
  Set<String> changedPaths,
  _ImportEvidence imports,
) async {
  final paths = <String>{};
  var omitted = false;
  void add(Object? p) {
    if (p is String && _isSourcePath(p)) {
      paths.add(p);
    } else {
      omitted = true;
    }
  }

  for (final component in [head, base]) {
    for (final key in ['sourcePaths', 'previewFiles']) {
      final values = component?[key];
      if (values is List) {
        for (final p in values) {
          add(p);
        }
      }
    }
  }
  final assoc = graph?.components[id];
  if (graph != null && assoc != null) {
    final via = <String>{
      for (final d in graph.dependents)
        if (d.component == id) ...d.via,
      for (final g in graph.globals)
        if (g.components.contains(id)) g.id,
    };
    // Global feeders store *names*, not IDs. Resolve only unambiguous names.
    for (final g in graph.globals.where((g) => g.components.contains(id))) {
      for (final feeder in g.feeders) {
        final matches = graph.changed.where((c) => c.name == feeder);
        if (matches.length == 1) {
          via.add(matches.single.id);
        } else {
          omitted = true;
        }
      }
    }
    for (final s in graph.changed) {
      if (s.component != id && !via.contains(s.id)) continue;
      final path = s.file;
      if (path == null || !_isSourcePath(path)) {
        omitted = true;
        continue;
      }
      if (packageDir.isEmpty) {
        add(path);
      } else if (_isPath(packageDir)) {
        add('$packageDir/$path');
      } else {
        omitted = true;
      }
    }
  }
  var hasImports = false;
  if (assoc == null) {
    // Keep revision-specific associations: a deleted import still matters on
    // Base, while an added import must exist as a regular file on Head.
    for (final (component, revision) in [
      (head, imports.head),
      (base, imports.base),
    ]) {
      if (component == null) continue;
      final values = component['sourcePaths'];
      if (values is! List) continue;
      final sources =
          values.whereType<String>().where(_isSourcePath).toSet().toList()
            ..sort((a, b) => _comparePaths(a, b, changedPaths));
      for (final source in sources.take(_maxFilesPerComponent)) {
        final result = await imports.read(revision, source);
        omitted |= result.partial;
        hasImports |= result.paths.isNotEmpty;
        paths.addAll(result.paths);
      }
      omitted |= sources.length > _maxFilesPerComponent;
    }
  }
  final sorted = paths.toList()
    ..sort((a, b) => _comparePaths(a, b, changedPaths));
  return _ComponentFiles(
    sorted.take(_maxFilesPerComponent).toList(),
    assoc != null,
    omitted || sorted.length > _maxFilesPerComponent,
    hasImports,
  );
}

class _FileEvidence {
  const _FileEvidence({
    required this.status,
    this.literals = const [],
    this.structural = false,
    this.sourceChanges = false,
    this.truncated = false,
  });
  final String status;
  final List<Map<String, Object?>> literals;
  final bool structural;
  final bool sourceChanges;
  final bool truncated;
}

Map<String, Object?> _codeEvidence(
  _ComponentFiles selection,
  Map<String, _FileEvidence> diffs,
) {
  final files = <Map<String, Object?>>[];
  final literals = <Map<String, Object?>>[];
  var missing = selection.omitted;
  var structural = false;
  var hasChanges = false;
  var inspected = 0;
  for (final path in selection.paths) {
    final diff = diffs[path] ?? const _FileEvidence(status: 'notInspected');
    if (diff.status == 'changed' || diff.status == 'unchanged') inspected++;
    if (diff.truncated ||
        diff.status == 'unavailable' ||
        diff.status == 'truncated' ||
        diff.status == 'notInspected') {
      missing = true;
    }
    hasChanges |= diff.sourceChanges || diff.status == 'changed';
    structural |= diff.structural;
    files.add({
      'file': path,
      'status': diff.status,
      if (diff.structural) 'hasStructuralChanges': true,
      if (diff.truncated) 'truncated': true,
    });
    final room = _maxLiterals - literals.length;
    literals.addAll(diff.literals.take(room));
    if (diff.literals.length > room) missing = true;
  }
  return {
    'status': inspected == 0
        ? 'unavailable'
        : (missing ? 'partial' : 'available'),
    'coverage': selection.graph
        ? 'graph'
        : selection.imports
        ? 'directSourcesAndImports'
        : 'directSourcesOnly',
    'files': files,
    'literals': literals,
    'hasChanges': hasChanges,
    'hasStructuralChanges': structural,
    'truncated': missing,
  };
}

const _visualStatuses = {'changed', 'unchanged', 'added', 'removed'};
bool _isVisualChange(Object? v) =>
    const {'changed', 'added', 'removed'}.contains(v);

num? _percent(Object? v) =>
    v is num && v.isFinite && v >= 0 && v <= 100 ? v : null;

Map<String, Object?>? _bbox(Object? v) {
  if (v is! Map) return null;
  const keys = ['x', 'y', 'width', 'height'];
  if (keys.any((k) => v[k] is! int || v[k] < 0 || v[k] > 10000000)) return null;
  return {for (final k in keys) k: v[k]};
}

Map<String, Object?> _visualValues(Map value) => {
  'status': value['status'],
  if (_percent(value['diffPercent']) case final num p) 'diffPercent': p,
  if (_percent(value['contentDiffPercent']) case final num p)
    'contentDiffPercent': p,
  if (_bbox(value['bbox']) case final Map<String, Object?> bbox) 'bbox': bbox,
};

List<String> _safeKeys(Map map) => [
  for (final k in map.keys)
    if (_isId(k)) k as String,
]..sort();

Map<String, Object?> _visualEvidence(
  Object? value, {
  required Set<String> expectedThemes,
}) {
  if (value is! Map || !_visualStatuses.contains(value['status'])) {
    return {'status': 'notMeasured'};
  }
  final storyValues = value['stories'];
  if (storyValues is! Map || storyValues.isEmpty) {
    return {'status': 'notMeasured'};
  }
  final stories = <String, Map<String, Object?>>{};
  final keys = _safeKeys(storyValues);
  var truncated =
      keys.length != storyValues.length ||
      keys.length > _maxStories ||
      value['totalStories'] != storyValues.length;
  for (final id in keys.take(_maxStories)) {
    final v = storyValues[id];
    if (v is! Map || !_visualStatuses.contains(v['status'])) {
      truncated = true;
      continue;
    }
    final variants = v['variants'];
    final themes = <String, Map<String, Object?>>{};
    if (variants is Map) {
      final themeKeys = _safeKeys(variants);
      if (themeKeys.length != variants.length ||
          themeKeys.length > _maxVariants) {
        truncated = true;
      }
      for (final theme in themeKeys.take(_maxVariants)) {
        final v = variants[theme];
        if (v is Map && _visualStatuses.contains(v['status'])) {
          themes[theme] = _visualValues(v);
        } else {
          truncated = true;
        }
      }
    }
    if (expectedThemes.isNotEmpty &&
        !themes.keys.toSet().containsAll(expectedThemes)) {
      truncated = true;
    }
    if (v['status'] == 'unchanged' &&
        themes.values.any((v) => _isVisualChange(v['status']))) {
      return {'status': 'notMeasured'}; // inconsistent report
    }
    stories[id] = {
      ..._visualValues(v),
      if (themes.isNotEmpty) 'variants': themes,
    };
  }
  if (stories.isEmpty) return {'status': 'notMeasured'};
  if (value['status'] == 'unchanged' &&
      stories.values.any((v) => _isVisualChange(v['status']))) {
    return {'status': 'notMeasured'};
  }
  return {
    'status': value['status'],
    if (_percent(value['maxDiffPercent']) case final num p) 'maxDiffPercent': p,
    if (_percent(value['maxContentDiffPercent']) case final num p)
      'maxContentDiffPercent': p,
    'stories': stories,
    if (truncated) 'truncated': true,
  };
}

Map<String, Object?>? _impactEvidence(ImpactComponent? impact) {
  if (impact == null ||
      !const {
        ImpactRoles.changed,
        ImpactRoles.dependent,
        ImpactRoles.global,
      }.contains(impact.role)) {
    return null;
  }
  // No arbitrary text from the graph is published. IDs and Dart labels only.
  List<String> labels(List<String> values) => values
      .where((v) => _isLabel(v) || _isId(v))
      .take(_maxGraphLabels)
      .toList();
  return {
    'role': impact.role,
    'via': labels(impact.via),
    'path': labels(impact.path),
    'uncertain': impact.uncertain,
  };
}

// Manifest text and args may contain user/secret strings. Record only which
// supported metadata fields and story argument sets changed, not their values.
Map<String, Object?> _manifestFacts(
  Map<String, Object?>? head,
  Map<String, Object?>? base, {
  required bool baseAvailable,
}) {
  if (!baseAvailable) return {'status': 'unavailable'};
  if (head == null) return {'status': 'removed'};
  if (base == null) return {'status': 'added'};
  final headStories = head['stories'];
  final baseStories = base['stories'];
  Map<String, Map> storyMap(Object? stories) => {
    if (stories is List)
      for (final s in stories)
        if (s is Map && _isId(s['id'])) s['id'] as String: s,
  };
  final h = storyMap(headStories);
  final b = storyMap(baseStories);
  var unknown = false;
  final argsChanged = <String>[];
  for (final id in h.keys) {
    if (!b.containsKey(id)) continue;
    final changed = _argsChanged(h[id]?['args'], b[id]?['args']);
    if (changed == true) argsChanged.add(id);
    if (changed == null) unknown = true;
  }
  argsChanged.sort();
  final fieldsChanged = <String>[];
  for (final field in ['title', 'category', 'description']) {
    final a = head[field];
    final b = base[field];
    if ((a is String || a == null) && (b is String || b == null)) {
      if (a != b) fieldsChanged.add(field);
    } else {
      unknown = true;
    }
  }
  return {
    'status': 'compared',
    'changedFields': fieldsChanged,
    'storyArgsChanged': argsChanged.take(_maxStories).toList(),
    if (unknown || argsChanged.length > _maxStories) 'truncated': true,
  };
}

bool? _argsChanged(Object? a, Object? b) {
  // Current manifest args are flat maps of Dart expressions. Do not infer
  // changes for unknown, nested, or oversized future shapes.
  bool valid(Object? value) =>
      value == null ||
      (value is Map &&
          value.length <= 256 &&
          value.entries.every((e) => e.key is String && e.value is String));
  if (!valid(a) || !valid(b)) return null;
  final left = a as Map? ?? const {};
  final right = b as Map? ?? const {};
  return left.length != right.length ||
      left.keys.any((k) => !right.containsKey(k) || left[k] != right[k]);
}

String _headline(Map<String, Object?> code, Map<String, Object?> visual) {
  final literalCount = (code['literals'] as List).length;
  final codeText = switch (code) {
    {'status': 'unavailable'} => 'Code evidence unavailable.',
    _ when literalCount > 0 => 'Supported literal changes found.',
    {'hasStructuralChanges': true} =>
      'Structural or unsupported code changes found.',
    {'hasChanges': true} =>
      'Changed source files; no supported literal changes found.',
    _ => 'No code explanation found in the inspected files.',
  };
  final visualText = switch (visual['status']) {
    'changed' => 'Visual change detected.',
    'unchanged' when visual['truncated'] == true =>
      'No visual change detected in measured stories; coverage partial.',
    'unchanged' => 'No visual change detected at the configured threshold.',
    'added' => 'Visual report: component added.',
    'removed' => 'Visual report: component removed.',
    _ => 'Visual change not measured.',
  };
  return '$codeText $visualText';
}

// Escape all Markdown and HTML metacharacters, including @ mentions.
String _escape(Object? value) => '${value ?? ''}'
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('@', '&#64;')
    .replaceAll('`', '&#96;')
    .replaceAll('*', '&#42;')
    .replaceAll('_', '&#95;')
    .replaceAll('[', '&#91;')
    .replaceAll(']', '&#93;')
    .replaceAll('|', '&#124;')
    .replaceAll('~', '&#126;')
    .replaceAll('\\', '&#92;')
    .replaceAll(RegExp(r'[\x00-\x1f\x7f]'), ' ');

String _commentComponent(String id, Map<String, Object?> detail) {
  final code = detail['deterministic'] as Map;
  final visual = detail['visual'] as Map;
  final impact = detail['impact'];
  final literals = code['literals'] as List;
  final files = (code['files'] as List).where((f) => f['status'] == 'changed');
  final out = StringBuffer()
    ..writeln('- **${_escape(id)}** — ${detail['headline']}')
    ..writeln(
      '  - Evidence: ${code['coverage'] == 'graph'
          ? 'manifest and graph associations'
          : code['coverage'] == 'directSourcesAndImports'
          ? 'manifest source/story files and direct local import associations (partial coverage)'
          : 'direct manifest source/story files only (partial coverage)'}.',
    );
  if (code['truncated'] == true) {
    out.writeln('  - Some code evidence was unavailable or truncated.');
  }
  if (files.isNotEmpty) {
    out.writeln(
      '  - Changed files: ${files.take(5).map((f) => _escape(f['file'])).join(', ')}${files.length > 5 ? ', …' : ''}.',
    );
  }
  for (final literal in literals.take(5)) {
    out.writeln(
      '  - ${_escape(literal['file'])}:${_escape(literal['line'])} (${literal['headLine'] == null ? 'Base' : 'Head'}): ${_escape(literal['before'])} → ${_escape(literal['after'])}.',
    );
  }
  if (literals.length > 5) {
    out.writeln(
      '  - ${literals.length - 5} more literal changes in the artifact.',
    );
  }
  if (impact is Map && (impact['via'] as List).isNotEmpty) {
    out.writeln(
      '  - Graph association${impact['uncertain'] == true ? ' (uncertain)' : ''}: via ${(impact['via'] as List).map(_escape).join(', ')}.',
    );
  }
  final stories = visual['stories'];
  if (stories is Map) {
    for (final e in stories.entries.take(5)) {
      final s = e.value as Map;
      final variants = s['variants'];
      String measure(Map v) =>
          '${_escape(v['status'])}${v['contentDiffPercent'] != null
              ? ' (${v['contentDiffPercent']}% content)'
              : v['diffPercent'] != null
              ? ' (${v['diffPercent']}% screen)'
              : ''}';
      out.writeln(
        '  - Story ${_escape(e.key)}: ${variants is Map ? variants.entries.map((v) => '${_escape(v.key)} ${measure(v.value as Map)}').join(', ') : measure(s)}.',
      );
    }
    if (stories.length > 5 || visual['truncated'] == true) {
      out.writeln('  - More visual evidence may be available in the report.');
    }
  }
  return out.toString().trimRight();
}

String _renderComment(List<String> lines, int omitted, int budget) {
  const notice =
      'Observed code and visual facts are separate; no visual cause or intent is established.';
  for (var n = lines.length; n >= 0; n--) {
    final hidden = omitted + lines.length - n;
    final body = [
      notice,
      ...lines.take(n),
      if (hidden > 0)
        '$hidden more component(s); see the explanation artifact (bounded evidence).',
    ].join('\n\n');
    if (body.length <= budget) return body;
  }
  // Signal the existing comment composer to use its reserved stub.
  return ' ' * (budget + 1);
}

class _GitEvidenceError implements Exception {
  const _GitEvidenceError({this.limit = false, this.bytes = 0});
  final bool limit;
  final int bytes;
}

/// Read only local, immutable objects. Do not use shell, fetch, diff drivers,
/// textconv, replacement objects, or pack lazy-fetch. Limit bytes while
/// streaming (not after buffering a potentially enormous ProcessResult).
class _EvidenceGit {
  _EvidenceGit(this.rootDir);
  final String rootDir;
  final _watch = Stopwatch()..start();
  Duration get remaining => _timeout - _watch.elapsed;

  Future<String> read(
    List<String> args,
    int maxBytes, {
    bool trim = true,
    Duration? maxTime,
  }) async {
    final callWatch = Stopwatch()..start();
    Duration available() {
      final global = remaining;
      if (maxTime == null) return global;
      final local = maxTime - callWatch.elapsed;
      return local < global ? local : global;
    }

    if (available() <= Duration.zero) {
      throw const _GitEvidenceError(limit: true);
    }
    const inherited = {
      'PATH',
      'HOME',
      'USERPROFILE',
      'SYSTEMROOT',
      'WINDIR',
      'TMP',
      'TEMP',
      'TMPDIR',
      'PATHEXT',
    };
    final env = {
      for (final e in Platform.environment.entries)
        if (inherited.contains(e.key.toUpperCase())) e.key: e.value,
      'GIT_NO_REPLACE_OBJECTS': '1',
      'GIT_NO_LAZY_FETCH': '1',
      'GIT_ALLOW_PROTOCOL': '',
      'GIT_CONFIG_NOSYSTEM': '1',
      'GIT_CONFIG_GLOBAL': Platform.isWindows ? 'NUL' : '/dev/null',
      'GIT_TERMINAL_PROMPT': '0',
      'LC_ALL': 'C',
    };
    final Process process;
    try {
      process = await Process.start(
        'git',
        [
          '--no-pager',
          '--literal-pathspecs',
          '-c',
          'protocol.allow=never',
          '-c',
          'submodule.recurse=false',
          '-c',
          'core.fsmonitor=false',
          ...args,
        ],
        workingDirectory: rootDir,
        environment: env,
        includeParentEnvironment: false,
      );
    } on ProcessException {
      throw const _GitEvidenceError();
    }
    final output = BytesBuilder(copy: false);
    var bytes = 0;
    var stderrBytes = 0;
    var limited = false;
    void stop() {
      limited = true;
      process.kill(ProcessSignal.sigkill);
    }

    final timer = Timer(
      available() > Duration.zero ? available() : Duration.zero,
      stop,
    );
    try {
      final stdoutDone = process.stdout.listen((chunk) {
        bytes += chunk.length;
        if (bytes > maxBytes) stop();
        if (!limited) output.add(chunk);
      }).asFuture<void>();
      final stderrDone = process.stderr.listen((chunk) {
        stderrBytes += chunk.length;
        if (stderrBytes > 8192) stop();
      }).asFuture<void>();
      final exit = await process.exitCode;
      await Future.wait([stdoutDone, stderrDone]);
      if (limited) throw _GitEvidenceError(limit: true, bytes: bytes);
      if (exit != 0) throw _GitEvidenceError(bytes: bytes);
      final result = utf8.decode(output.takeBytes());
      return trim ? result.trim() : result;
    } on FormatException {
      throw _GitEvidenceError(bytes: bytes);
    } finally {
      timer.cancel();
    }
  }
}
