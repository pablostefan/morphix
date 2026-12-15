import 'dart:convert';
import 'dart:io';

import 'package:morphix_catalog/catalog_support.dart';
import 'package:morphix_catalog/morphix_catalog.dart' show AgentCatalog;
import 'package:path/path.dart' as p;

import '../ci/ci_config.dart';
import '../generator/morphix_generator.dart';
import 'catalog_relations.dart';

export 'package:morphix_catalog/morphix_catalog.dart';

void _writeText(String path, String content, int maxBytes) {
  if (utf8.encode(content).length > maxBytes) {
    throw const AgentCatalogException(
      'Catalog artifact exceeds the size limit.',
    );
  }
  final file = File(path);
  file.parent.createSync(recursive: true);
  // Stage adjacent to the destination, then rename. Never truncate a link or
  // expose a partially written JSON document.
  final temp = file.parent.createTempSync('.catalog-write-');
  try {
    final staged = File(p.join(temp.path, 'data.json'));
    staged.writeAsStringSync(content, flush: true);
    staged.renameSync(path);
  } finally {
    temp.deleteSync(recursive: true);
  }
}

Map<String, Object?> _gitSource(
  String root, {
  Iterable<String> inputs = const [],
}) {
  try {
    final head = Process.runSync('git', [
      'rev-parse',
      '--verify',
      'HEAD',
    ], workingDirectory: root);
    final revision = (head.stdout as String).trim();
    final status = Process.runSync('git', [
      '-c',
      'core.fsmonitor=false',
      'status',
      '--porcelain',
      '--untracked-files=normal',
      '--ignore-submodules=none',
    ], workingDirectory: root);
    bool? dirty = status.exitCode == 0
        ? (status.stdout as String).isNotEmpty
        : null;
    if (dirty == false && inputs.isNotEmpty) {
      final tracked = Process.runSync('git', [
        'ls-files',
        '-z',
      ], workingDirectory: root);
      if (tracked.exitCode != 0) {
        dirty = null;
      } else {
        final paths = (tracked.stdout as String).split('\x00').toSet();
        if (!inputs.every(paths.contains)) dirty = true;
      }
    }
    return {
      'revision':
          head.exitCode == 0 && RegExp(r'^[a-f0-9]{40,64}$').hasMatch(revision)
          ? revision
          : null,
      'dirty': dirty,
    };
  } on ProcessException {
    return {'revision': null, 'dirty': null};
  }
}

/// Materializes the opt-in snapshot without generating or building Flutter.
/// Metadata is textual evidence only; unresolved API/types and relations remain
/// partial rather than being filled with guessed imports or token values.
AgentJson buildAgentCatalog({
  required String rootDir,
  List<String>? widgetsDirs,
  String output = agentCatalogRelativePath,
  bool localMetadata = true,
  String? graphFile,
}) {
  final root = Directory(rootDir).resolveSymbolicLinksSync();
  final outputRelative = catalogRelativePath(
    root,
    p.isAbsolute(output) ? output : p.join(root, output),
  );
  final out = checkedCatalogPath(root, outputRelative);
  final gitBefore = _gitSource(root);
  final files = <String, String?>{};
  // Read other evidence by repository-relative paths, including missing barrels.
  String? readInput(String relative) {
    final path = checkedCatalogPath(root, relative);
    if (!File(path).existsSync()) {
      files[relative] = null;
      return null;
    }
    final content = File(path).readAsStringSync();
    final digest = catalogDigest(content);
    if (files.containsKey(relative) && files[relative] != digest) {
      throw const AgentCatalogException(
        'Source changed during catalog generation.',
      );
    }
    files[relative] = digest;
    return content;
  }

  // Use the same configuration snapshot that is included in the fingerprint.
  final configText = readInput('morphix.yaml');
  final configuredDirs =
      widgetsDirs ??
      (configText == null
          ? const <String>[]
          : MorphixCiConfig.fromYaml(configText, rootDir: root).widgetsDirs);
  final dirs =
      (configuredDirs.isEmpty ? const ['lib'] : configuredDirs)
          .map(
            (dir) => catalogRelativePath(
              root,
              p.isAbsolute(dir) ? dir : p.join(root, dir),
            ),
          )
          .toSet()
          .toList()
        ..sort();
  // Include absence of nearer pubspecs: adding one later may change a
  // component's import/package without modifying its Dart source. Check paths
  // before the generator reads any package metadata, rejecting symlinks.
  final scanned = scanCatalogPaths(root, dirs);
  final checkedPubspecs = <String>{};
  for (final path in scanned) {
    var parent = p.posix.dirname(path);
    while (true) {
      final pubspec = p.posix.normalize(p.posix.join(parent, 'pubspec.yaml'));
      if (!checkedPubspecs.add(pubspec)) break;
      if (readInput(pubspec) != null || parent == '.') break;
      parent = p.posix.dirname(parent);
    }
  }
  final result = runMorphixGenerator(
    repoRoot: root,
    widgetsDirs: dirs,
    includeSourceDigests: true,
  );
  if (result.components.length > maxCatalogEntries) {
    throw const AgentCatalogException('Catalog contains too many entries.');
  }
  final actualScan =
      result.sourceDigests.keys
          .map((path) => catalogRelativePath(root, path))
          .toList()
        ..sort();
  if (jsonEncode(actualScan) != jsonEncode(scanned)) {
    throw const AgentCatalogException(
      'Source changed during catalog generation.',
    );
  }
  for (final input in result.sourceDigests.entries) {
    files[catalogRelativePath(root, input.key)] = input.value;
  }
  final packages = <String, MorphixSourcePackage>{
    for (final package in result.packages) package.name: package,
  };
  for (final package in packages.values) {
    readInput(catalogRelativePath(root, p.join(package.root, 'pubspec.yaml')));
  }

  var relations = <String, AgentJson>{};
  if (graphFile != null) {
    if (!localMetadata || output != agentCatalogRelativePath) {
      throw const AgentCatalogException('Graph relations are local only.');
    }
    final relative = catalogRelativePath(
      root,
      p.isAbsolute(graphFile) ? graphFile : p.join(root, graphFile),
    );
    if (relative == outputRelative ||
        p.posix.isWithin(outputRelative, relative)) {
      throw const AgentCatalogException(
        'Keep the graph outside the catalog output.',
      );
    }
    final content = readCatalogText(
      checkedCatalogPath(root, relative),
      maxCatalogIndexBytes,
    );
    files[relative] = catalogDigest(content);
    relations = catalogRelations(content, gitBefore['revision'] as String?, {
      for (final component in result.components)
        if (component.declaration case final declaration?)
          '${declaration.file.importUri}#${declaration.className}',
    });
  }

  final drafts = <AgentJson>[];
  for (final component in result.components) {
    if (!validCatalogId(component.id)) {
      throw const AgentCatalogException('Invalid generated catalog id.');
    }
    for (final source in [
      ...component.sourcePaths,
      ...component.previewFiles,
    ]) {
      checkedCatalogPath(root, source);
    }
    final declaration = component.declaration;
    final preview = component.previewTarget;
    final file = declaration?.file ?? preview?.file;
    final uri = Uri.parse(file!.importUri);
    final segments = uri.pathSegments;
    final packageName = segments.first;
    final package = packages[packageName]!;
    final libraryPath = segments.skip(1).join('/');
    final import = declaration == null
        ? null
        : resolveAgentPublicImport(
            packageName: packageName,
            libraryPath: libraryPath,
            className: declaration.className,
            readLibrary: (path) {
              final libRoot = p.join(package.root, 'lib');
              final fullPath = p.normalize(p.join(libRoot, path));
              if (!p.isWithin(libRoot, fullPath)) return null;
              return readInput(catalogRelativePath(root, fullPath));
            },
          );
    final relation = declaration == null
        ? null
        : relations['${file.importUri}#${declaration.className}'];
    final diagnostics = <String>[
      if (graphFile != null && relation == null)
        'No matching declaration in the supplied graph.',
      if (relation != null)
        'Direct graph evidence only. Regenerate the graph after source changes.',
      if (declaration == null)
        'Preview target; no component constructor was resolved.',
      if (declaration != null && import == null)
        'Public import could not be validated.',
      if (declaration != null && !declaration.hasExplicitUnnamedConstructor)
        'Explicit unnamed constructor was not found.',
      'Named constructors, inherited types and constraints are not resolved by this scanner.',
    ];
    final constructor =
        declaration != null && declaration.hasExplicitUnnamedConstructor
        ? _constructor(declaration, import != null)
        : null;
    drafts.add({
      'id': component.id,
      'kind': declaration != null ? 'component' : 'preview',
      'name':
          declaration?.className ??
          [
            if (preview!.raw.owner != null &&
                preview.raw.kind == RawPreviewKind.staticMethod)
              preview.raw.owner,
            preview.raw.name,
          ].join('.'),
      'title': component.title,
      // Doc comments can contain arbitrary snippets, local paths or internal
      // details. Export only metadata deliberately declared in annotations;
      // retain doc comment fallback for private workspace discovery.
      'description': localMetadata
          ? component.description
          : declaration?.annotation.description?.trim() ?? '',
      'category': component.category,
      'tags': component.tags,
      'sourcePaths': component.sourcePaths,
      'previewFiles': component.previewFiles,
      if (import != null) 'import': import,
      if (constructor != null) 'constructors': [constructor],
      'stories': [
        for (final story in component.stories)
          {
            'id': story.id,
            'name': story.name,
            'defaultDark': story.defaultDark,
          },
      ],
      'completeness': {
        'api': declaration == null ? 'unavailable' : 'partial',
        'relations': relation?['status'] ?? 'unavailable',
      },
      'constraints': {'source': 'unavailable', 'notes': <String>[]},
      'relations': relation ?? {'status': 'unavailable'},
      'diagnostics': diagnostics,
      '_package': packageName,
    });
  }

  // Re-check that the snapshot matches content read (new, deleted or changed
  // files included) before advertising it, rather than treating a mid-build edit
  // as evidence from a different revision.
  if (!sameCatalogScan(root, dirs, scanned) || !sameCatalogFiles(root, files)) {
    throw const AgentCatalogException(
      'Source changed during catalog generation.',
    );
  }
  final gitAfter = _gitSource(
    root,
    inputs: files.entries.where((e) => e.value != null).map((e) => e.key),
  );
  final packageNames = packages.keys.toList()..sort();
  final source = <String, Object?>{
    'origin': 'workspace',
    'package': packageNames.length == 1 ? packageNames.single : null,
    'packages': packageNames,
    'revision': gitAfter['revision'] == gitBefore['revision']
        ? gitAfter['revision']
        : null,
    'dirty': gitBefore['dirty'] == true || gitAfter['dirty'] == true
        ? true
        : gitBefore['dirty'] == false && gitAfter['dirty'] == false
        ? false
        : null,
    'inputDigest': catalogInputDigest(dirs, files),
    'digestAlgorithm': 'sha256',
  };

  final entries = <AgentJson>[];
  final details = <String, String>{};
  for (final draft in drafts) {
    final package = draft.remove('_package');
    final id = draft['id'] as String;
    final detail = <String, Object?>{
      'schemaVersion': agentCatalogSchemaVersion,
      'status': 'partial',
      'source': {...source, 'package': package},
      ...draft,
    };
    final content = encodeCatalogJson(detail);
    final detailPath = 'entries/$id.json';
    final constructors = detail['constructors'] as List<AgentJson>?;
    final parameters = constructors?.single['parameters'] as List<AgentJson>?;
    entries.add({
      for (final key in [
        'id',
        'kind',
        'name',
        'title',
        'description',
        'category',
        'tags',
        'import',
      ])
        if (draft.containsKey(key)) key: draft[key],
      'parameters': [
        if (parameters != null)
          for (final param in parameters)
            {
              'name': param['name'],
              if (param.containsKey('type')) 'type': param['type'],
            },
      ],
      'stories': [
        for (final story in detail['stories'] as List<Map<String, Object?>>)
          {'id': story['id'], 'name': story['name']},
      ],
      'detail': detailPath,
      'detailDigest': catalogDigest(content),
    });
    details[detailPath] = content;
  }

  final index = <String, Object?>{
    'schemaVersion': agentCatalogSchemaVersion,
    'status': 'partial',
    'source': source,
    'entries': entries,
  };
  final indexText = encodeCatalogJson(index);
  final metadata = localMetadata
      ? encodeCatalogJson({
          'schemaVersion': agentCatalogSchemaVersion,
          'inputDigest': source['inputDigest'],
          'widgetsDirs': dirs,
          'scanned': scanned,
          'files': files,
        })
      : null;
  _publishSnapshot(root, outputRelative, details, indexText, metadata);
  return {
    'schemaVersion': agentCatalogSchemaVersion,
    'status': index['status'],
    'source': source,
    'count': entries.length,
    'catalog': p
        .relative(p.join(out, 'catalog.json'), from: root)
        .replaceAll('\\', '/'),
    'diagnostics': [
      'API and relationships are partial; verify missing evidence from source.',
    ],
  };
}

/// Serialize writers and replace the whole owned snapshot, leaving no stale
/// entry files to be accidentally shared. Refuse to replace a directory with
/// unrelated user files, even when --output was explicitly supplied.
void _publishSnapshot(
  String root,
  String output,
  Map<String, String> details,
  String index,
  String? metadata,
) {
  final lockRelative =
      '.dart_tool/morphix/agent-locks/${catalogDigest(output)}.lock';
  final lockFile = File(checkedCatalogPath(root, lockRelative));
  lockFile.parent.createSync(recursive: true);
  final lock = lockFile.openSync(mode: FileMode.append);
  try {
    lock.lockSync();
    final destination = Directory(checkedCatalogPath(root, output));
    destination.parent.createSync(recursive: true);
    if (destination.existsSync()) {
      _validateOwnedSnapshot(destination);
    } else if (FileSystemEntity.typeSync(
          destination.path,
          followLinks: false,
        ) !=
        FileSystemEntityType.notFound) {
      throw const AgentCatalogException('Catalog output is not a directory.');
    }
    final container = destination.parent.createTempSync('.catalog-stage-');
    final staged = Directory(p.join(container.path, 'snapshot'))..createSync();
    final backup = Directory(p.join(container.path, 'previous'));
    var keepBackup = false;
    try {
      Directory(p.join(staged.path, 'entries')).createSync();
      for (final detail in details.entries) {
        _writeText(
          checkedCatalogPath(staged.path, detail.key),
          detail.value,
          maxCatalogEntryBytes,
        );
      }
      if (metadata != null) {
        _writeText(
          p.join(staged.path, 'inputs.json'),
          metadata,
          maxCatalogIndexBytes,
        );
      }
      _writeText(
        p.join(staged.path, 'catalog.json'),
        index,
        maxCatalogIndexBytes,
      );
      if (destination.existsSync()) {
        destination.renameSync(backup.path);
        keepBackup = true;
      }
      try {
        staged.renameSync(destination.path);
      } catch (_) {
        if (keepBackup) {
          backup.renameSync(destination.path);
          keepBackup = false;
        }
        rethrow;
      }
      keepBackup = false;
    } finally {
      // If rollback itself failed, preserve the old snapshot for recovery.
      if (!keepBackup) container.deleteSync(recursive: true);
    }
  } finally {
    lock.closeSync();
  }
}

void _validateOwnedSnapshot(Directory directory) {
  final children = directory.listSync(followLinks: false);
  if (children.isEmpty) return;
  final catalog = AgentCatalog.open(directory.path);
  final expectedDetails = {for (final id in catalog.entryIds) '$id.json'};
  for (final child in children) {
    final name = p.basename(child.path);
    if (name == 'entries' && child is Directory) {
      final entries = child.listSync(followLinks: false);
      if (entries.every(
        (entry) =>
            entry is File && expectedDetails.contains(p.basename(entry.path)),
      )) {
        continue;
      }
    } else if ((name == 'catalog.json' || name == 'inputs.json') &&
        child is File) {
      continue;
    }
    throw const AgentCatalogException(
      'Catalog output contains files not owned by its index; choose another directory.',
    );
  }
}

AgentJson _constructor(DiscoveredMorphixClass declaration, bool hasImport) {
  final valid = RegExp(r'^[A-Za-z_$][A-Za-z0-9_$]*$');
  final params = <AgentJson>[];
  final example = <String>[];
  var canExample = hasImport && declaration.canConstruct;
  var optionalPositionalSeen = false;
  for (final param in declaration.params) {
    if (!valid.hasMatch(param.name)) {
      canExample = false;
      continue;
    }
    final type = '${param.type}${param.isNullable ? '?' : ''}';
    // No inferred/inherited or unrecognized type is reported as a declared one.
    final typeKnown =
        param.typeDeclared &&
        type.length <= 256 &&
        RegExp(r'^[\w.$?,<>()\[\]{} *]+$').hasMatch(type);
    params.add({
      'name': param.name,
      if (typeKnown) 'type': type,
      'required': param.isRequired,
      'named': param.isNamed,
      ...agentLiteralDefault(param),
    });
    if (!param.isRequired) {
      if (!param.isNamed) optionalPositionalSeen = true;
      continue;
    }
    if (!typeKnown || (!param.isNamed && optionalPositionalSeen)) {
      canExample = false;
      continue;
    }
    // Use synthetic, simple values only, not arbitrary @Morphix(args)
    // expressions, generated aliases, or snippets from complete source files.
    final value = switch (param.kind) {
      MorphixParamKind.string => "'Example'",
      MorphixParamKind.callback0
          when param.type == 'AsyncCallback' ||
              RegExp(
                r'^Future<void>\s+Function\(\s*\)$',
              ).hasMatch(param.type) =>
        '() async {}',
      MorphixParamKind.callback0 => '() {}',
      MorphixParamKind.callback1
          when !param.type.contains('{') && !param.type.contains('[') =>
        '(_) {}',
      MorphixParamKind.boolean => 'false',
      _ => null,
    };
    if (value == null && !param.isNullable) {
      canExample = false;
      continue;
    }
    final argument = value ?? 'null';
    example.add(param.isNamed ? '${param.name}: $argument' : argument);
  }
  return {
    'name': declaration.className,
    'source': 'declared',
    'parameters': params,
    if (canExample) 'usage': '${declaration.className}(${example.join(', ')})',
    if (canExample) 'usageStatus': 'illustrative',
  };
}
