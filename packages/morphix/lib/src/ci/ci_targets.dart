import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as path;

import 'ci_config.dart';
import 'ci_context.dart';
import 'ci_errors.dart';
import 'ci_impact_center.dart';
import 'ci_process.dart';
import 'ci_runtime.dart';

/// Callback that mutates `_morphix/impact/` on the published site root.
typedef ImpactStoreUpdate = Future<void> Function(StaticImpactStore store);

/// What a target could measure while removing previews.
class PreviewRemovalStats {
  const PreviewRemovalStats({
    required this.previewCount,
    this.fileCount = 0,
    this.bytes = 0,
    this.bytesKnown = false,
  });

  final int previewCount;
  final int fileCount;
  final int bytes;
  final bool bytesKnown;
}

const playgroundSnapshotSlug = 'morphix-playground-static';
const _playgroundEntry = 'playground.html';

/// Copies a completed default-branch build to the isolated Playground path.
void writePlaygroundSnapshot(Directory root, Directory site, String baseHref) {
  final index = File('${site.path}/index.html').readAsStringSync();
  final base = RegExp(r'<base\s+href="[^"]*"\s*/?>');
  if (base.allMatches(index).length != 1) {
    throw MorphixCiError.of(MorphixCiCode.publishFailed,
        detail: 'The catalog must contain exactly one base href.');
  }
  final dest = Directory('${root.path}/$playgroundSnapshotSlug');
  deleteIfExists(dest.path);
  copyDirectory(site, dest);
  File('${dest.path}/index.html').writeAsStringSync(
    index.replaceFirst(base, '<base href="$baseHref">'),
  );
}

/// Where previews are published: the Studio at the root, one folder per
/// branch slug and `morphix-branches.json` listing them.
abstract class PreviewTarget {
  /// Public URL of the site root, ending without a slash. Empty when the
  /// target has no public URL (artifact).
  String get baseUrl;

  /// `--base-href` for a branch build.
  String baseHref(String slug);

  /// Copies the published build of [slug] into [dest]. Returns false when
  /// that branch has no published build.
  Future<bool> fetchBranch(String slug, Directory dest);

  /// Publishes [site] as [slug] and [studio] at the root.
  Future<void> publish({
    required Directory site,
    required String slug,
    required Directory? studio,
    ImpactStoreUpdate? impactUpdate,
  });

  /// Removes the preview of [slug].
  Future<void> remove(String slug, {ImpactStoreUpdate? impactUpdate});

  /// Slugs of every published branch preview.
  Future<List<String>> listSlugs();

  /// Removes several previews, ideally in one publish.
  Future<PreviewRemovalStats> removeAll(
    Iterable<String> slugs, {
    ImpactStoreUpdate? impactUpdate,
  });

  /// Updates `_morphix/impact/` in static mode without publishing a branch
  /// preview (e.g. RC cut snapshots or standalone retention pruning).
  Future<void> updateImpactCenter(
    ImpactStoreUpdate update, {
    String message = 'update impact center',
  });

  /// Size in bytes of the whole published site after the last publish or
  /// removal of this run, or null when the target does not measure it
  /// (only gh-pages does: GitHub Pages refuses sites over 1 GB).
  int? get publishedBytes;

  static PreviewTarget create(
    MorphixCiConfig config,
    CiContext ctx, {
    required String workDir,
  }) {
    final p = config.previews;
    return switch (p.target) {
      PreviewTargetKind.ghPages => GhPagesTarget(
        config: config,
        ctx: ctx,
        workDir: workDir,
      ),
      PreviewTargetKind.bucket => BucketTarget(
        context: ctx,
        config: config,
        workDir: workDir,
      ),
      PreviewTargetKind.artifact => ArtifactTarget(
        config: config,
        siteDir: '${config.rootDir}/.morphix/site',
      ),
    };
  }
}

/// Rewrites `morphix-branches.json` in [siteRoot] from the manifests of every
/// branch folder.
void writeBranchesIndex(Directory siteRoot, String defaultBranch) {
  final branches = <Map<String, Object?>>[];
  if (siteRoot.existsSync()) {
    final dirs = siteRoot.listSync().whereType<Directory>().toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final dir in dirs) {
      final slug = dir.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
      if (slug.startsWith('.') ||
          slug == 'assets' ||
          slug == playgroundSnapshotSlug) {
        continue;
      }
      final file = File('${dir.path}/morphix_manifest.json');
      if (!file.existsSync()) continue;
      try {
        final m = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
        final build = (m['build'] as Map?) ?? const {};
        branches.add({
          'slug': slug,
          'branch': build['branch'] ?? slug,
          'shortSha': build['shortSha'] ?? '',
          'builtAt': build['builtAt'] ?? '',
          'componentCount': (m['components'] as List?)?.length ?? 0,
        });
      } on Object {
        continue;
      }
    }
  }
  final defaultSlug = slugify(defaultBranch);
  branches.sort((a, b) {
    final ad = a['slug'] == defaultSlug ? 0 : 1;
    final bd = b['slug'] == defaultSlug ? 0 : 1;
    if (ad != bd) return ad - bd;
    return '${a['slug']}'.compareTo('${b['slug']}');
  });
  final payload = {
    'generatedAt': DateTime.now()
        .toUtc()
        .toIso8601String()
        .split('.')
        .first
        .replaceFirst(RegExp(r'$'), 'Z'),
    'defaultBranch': defaultBranch,
    'branches': branches,
  };
  File('${siteRoot.path}/morphix-branches.json').writeAsStringSync(
    '${const JsonEncoder.withIndent('  ').convert(payload)}\n',
  );
}

void _placeSite(
  Directory root, {
  required Directory site,
  required String slug,
  required Directory? studio,
}) {
  root.createSync(recursive: true);
  if (studio != null) {
    deleteIfExists('${root.path}/assets');
    copyDirectory(studio, root);
  }
  File('${root.path}/.nojekyll').writeAsStringSync('');
  final target = '${root.path}/$slug';
  deleteIfExists(target);
  copyDirectory(site, Directory(target));
}

String _pathOf(String url) {
  final uri = Uri.tryParse(url);
  final path = uri?.path ?? '';
  return path.endsWith('/') ? path.substring(0, path.length - 1) : path;
}

// ---------------------------------------------------------------------------

class GhPagesTarget implements PreviewTarget {
  GhPagesTarget({
    required this.config,
    required this.ctx,
    required this.workDir,
  });

  final MorphixCiConfig config;
  final CiContext ctx;
  final String workDir;

  String get _branch => config.previews.ghPagesBranch;
  String get _repoName => ctx.repoSlug.split('/').last;

  @override
  String get baseUrl {
    if (config.previews.publicUrl.isNotEmpty) {
      return config.previews.publicUrl.replaceAll(RegExp(r'/+$'), '');
    }
    final parts = ctx.repoSlug.split('/');
    if (parts.length != 2) return '';
    return 'https://${parts.first.toLowerCase()}.github.io/${parts.last}';
  }

  @override
  String baseHref(String slug) {
    final root = config.previews.publicUrl.isNotEmpty
        ? _pathOf(config.previews.publicUrl)
        : '/$_repoName';
    return '$root/$slug/';
  }

  String get _remote {
    final token = ctx.token;
    final host = ctx.provider == CiProvider.github
        ? Uri.tryParse(
                Platform.environment['GITHUB_SERVER_URL'] ??
                    'https://github.com',
              )?.host ??
              'github.com'
        : 'github.com';
    return token.isEmpty
        ? 'https://$host/${ctx.repoSlug}.git'
        : 'https://x-access-token:$token@$host/${ctx.repoSlug}.git';
  }

  Future<Directory?> _clone(String dest) async {
    deleteIfExists(dest);
    final probe = Process.runSync('git', [
      'ls-remote',
      '--heads',
      _remote,
      _branch,
    ], environment: childProcessEnvironment(null), runInShell: Platform.isWindows);
    if (probe.exitCode != 0) {
      throw MorphixCiError.of(
        MorphixCiCode.publishFailed,
        detail: 'Could not query the $_branch preview branch.',
      );
    }
    if ((probe.stdout as String).trim().isEmpty) return null;
    await runStreaming(
      'git',
      ['clone', '--branch', _branch, '--depth', '1', _remote, dest],
      failCode: MorphixCiCode.publishFailed,
      redact: ctx.token.isEmpty ? null : ctx.token,
    );
    return Directory(dest);
  }

  @override
  Future<bool> fetchBranch(String slug, Directory dest) async {
    final clone = await _clone('$workDir/pages-read');
    if (clone == null) return false;
    final src = Directory('${clone.path}/$slug');
    if (!File('${src.path}/index.html').existsSync()) return false;
    deleteIfExists(dest.path);
    copyDirectory(src, dest);
    // The runner serves only this folder: bring the shared runtime back.
    restoreRuntime(dest, clone);
    return true;
  }

  @override
  int? publishedBytes;

  @override
  Future<void> publish({
    required Directory site,
    required String slug,
    required Directory? studio,
    ImpactStoreUpdate? impactUpdate,
  }) async {
    if (slug == playgroundSnapshotSlug || slug == _playgroundEntry) {
      throw MorphixCiError.of(MorphixCiCode.publishFailed,
          detail: 'The Playground snapshot slug is reserved.');
    }
    final defaultPush = ctx.event == CiEvent.push &&
        ctx.refType != 'tag' &&
        ctx.branch == config.defaultBranch &&
        slug == slugify(config.defaultBranch);
    await _commitWith('deploy $slug (${ctx.shortSha})', (root) async {
      // A first PR still needs a working Studio before the first main build.
      final keepRoot =
          !defaultPush && File('${root.path}/index.html').existsSync();
      _placeSite(root,
          site: site, slug: slug, studio: keepRoot ? null : studio);
      if (defaultPush) {
        writePlaygroundSnapshot(root, site, baseHref(playgroundSnapshotSlug));
      }
      if (impactUpdate != null) {
        await impactUpdate(StaticImpactStore(root));
      }
    }, verifyDefaultPush: defaultPush);
  }

  @override
  Future<void> remove(String slug, {ImpactStoreUpdate? impactUpdate}) async {
    if (slug == playgroundSnapshotSlug || slug == _playgroundEntry) return;
    await _commitWith('remove $slug', (root) async {
      deleteIfExists('${root.path}/$slug');
      if (impactUpdate != null) {
        await impactUpdate(StaticImpactStore(root));
      }
    }, createIfMissing: false);
  }

  @override
  Future<List<String>> listSlugs() async {
    final clone = await _clone('$workDir/pages-read');
    if (clone == null) return const [];
    return _slugsIn(clone);
  }

  @override
  Future<PreviewRemovalStats> removeAll(
    Iterable<String> slugs, {
    ImpactStoreUpdate? impactUpdate,
  }) async {
    final list = slugs
        .where((s) => s != playgroundSnapshotSlug && s != _playgroundEntry)
        .toList();
    if (list.isEmpty && impactUpdate == null) {
      return const PreviewRemovalStats(previewCount: 0, bytesKnown: true);
    }
    var stats = const PreviewRemovalStats(
      previewCount: 0,
      bytesKnown: true,
    );
    final msg = list.isEmpty
        ? 'update impact center'
        : 'remove ${list.length} closed previews';
    await _commitWith(msg, (root) async {
      var files = 0;
      var bytes = 0;
      for (final slug in list) {
        final measured = _measureDirectory(Directory('${root.path}/$slug'));
        files += measured.files;
        bytes += measured.bytes;
        deleteIfExists('${root.path}/$slug');
      }
      stats = PreviewRemovalStats(
        previewCount: list.length,
        fileCount: files,
        bytes: bytes,
        bytesKnown: true,
      );
      if (impactUpdate != null) {
        await impactUpdate(StaticImpactStore(root));
      }
    }, createIfMissing: false);
    return stats;
  }

  @override
  Future<void> updateImpactCenter(
    ImpactStoreUpdate update, {
    String message = 'update impact center',
  }) async {
    await _commitWith(message, (root) async {
      await update(StaticImpactStore(root));
    });
  }

  Future<void> _commitWith(
    String message,
    FutureOr<void> Function(Directory root) change, {
    bool createIfMissing = true,
    bool verifyDefaultPush = false,
  }) async {
    final dest = '$workDir/pages-write';
    for (var attempt = 1; attempt <= 3; attempt++) {
      var root = await _clone(dest);
      if (root == null) {
        if (!createIfMissing) return;
        root = Directory(dest)..createSync(recursive: true);
        await runStreaming('git', ['init', '-q'], workingDirectory: dest);
        await runStreaming('git', [
          'checkout',
          '-q',
          '--orphan',
          _branch,
        ], workingDirectory: dest);
      }
      if (verifyDefaultPush) {
        final ref = 'refs/heads/${config.defaultBranch}';
        final remote =
            runCapture('git', ['ls-remote', '--exit-code', _remote, ref]);
        if (ctx.sha.isEmpty || remote?.split(RegExp(r'\s+')).first != ctx.sha) {
          throw MorphixCiError.of(MorphixCiCode.publishFailed,
              detail:
                  'Cannot verify that this is the current default-branch commit.');
        }
      }
      await change(root);
      if (config.previews.shareRuntime) {
        // Every preview (also the ones published before this option) keeps
        // its build but loads canvaskit from _morphix/canvaskit/<rev>/.
        final shared = shareRuntimes(root);
        if (shared.isNotEmpty) {
          logInfo('Shared Flutter runtime: ${shared.length} preview(s).');
        }
      }
      // Also with share_runtime off: previews published while it was on keep
      // pointing at their copy, and revisions nobody uses must not pile up.
      pruneSharedRuntimes(root);
      writeBranchesIndex(root, config.defaultBranch);
      publishedBytes = siteSizeBytes(root);
      final git = [
        '-c',
        'user.name=morphix[bot]',
        '-c',
        'user.email=morphix-bot@users.noreply.github.com',
      ];
      await runStreaming('git', ['add', '-A'], workingDirectory: dest);
      if (runCapture('git', [
            'diff',
            '--cached',
            '--quiet',
          ], workingDirectory: dest) !=
          null) {
        logInfo('Nothing changed on $_branch.');
        return;
      }
      await runStreaming('git', [
        ...git,
        'commit',
        '-q',
        '-m',
        'chore(morphix): $message',
      ], workingDirectory: dest);
      final pushed = Process.runSync(
        'git',
        ['push', _remote, 'HEAD:$_branch'],
        workingDirectory: dest,
        environment: childProcessEnvironment(null),
      );
      if (pushed.exitCode == 0) {
        logInfo('Published to $_branch (attempt $attempt).');
        return;
      }
      final err = '${pushed.stderr}';
      if (err.contains('403') || err.contains('denied')) {
        throw MorphixCiError.of(
          MorphixCiCode.ghPagesPermission,
          detail: 'git push to $_branch was refused.',
        );
      }
      logWarn('Push to $_branch failed (attempt $attempt), retrying.');
      await Future<void>.delayed(Duration(seconds: 2 * attempt));
    }
    throw MorphixCiError.of(
      MorphixCiCode.publishFailed,
      detail: 'Could not push to $_branch after 3 attempts.',
    );
  }
}

// ---------------------------------------------------------------------------

typedef _AzureBlob = ({int? size, String? checksum, String? etag});

/// S3, R2, Azure Blob or GCS, through the provider's own CLI. Credentials come
/// from the environment (OIDC or keys), never from morphix.yaml.
class BucketTarget implements PreviewTarget {
  final CiContext? context;

  BucketTarget({required this.config, required this.workDir, this.context}) {
    // Azure batch commands interpret the prefix as a glob.
    if (_b.provider == BucketProvider.azure &&
        (_prefix.contains(RegExp(r'[\*?\[\]\\]')) ||
            _prefix.split('/').any((part) => part == '.' || part == '..'))) {
      throw MorphixCiError.of(MorphixCiCode.configInvalid,
          detail: 'Azure preview prefixes must be literal paths.');
    }
  }

  final MorphixCiConfig config;
  final String workDir;

  BucketConfig get _b => config.previews.bucket!;
  String get _prefix => _b.prefix.isEmpty ? '' : '${_b.prefix}/';

  @override
  String get baseUrl {
    final url = config.previews.publicUrl.replaceAll(RegExp(r'/+$'), '');
    return _b.prefix.isEmpty ? url : '$url/${_b.prefix}';
  }

  @override
  String baseHref(String slug) => '${_pathOf(baseUrl)}/$slug/';

  @override
  int? get publishedBytes => null;

  String _uri(String key) => switch (_b.provider) {
    BucketProvider.s3 || BucketProvider.r2 => 's3://${_b.name}/$_prefix$key',
    BucketProvider.gcs => 'gs://${_b.name}/$_prefix$key',
    BucketProvider.azure => '$_prefix$key',
  };

  List<String> get _awsExtra => [
    if (_b.endpoint.isNotEmpty) ...['--endpoint-url', _b.endpoint],
    if (_b.region.isNotEmpty) ...['--region', _b.region],
  ];

  String get _tool => switch (_b.provider) {
    BucketProvider.s3 || BucketProvider.r2 => 'aws',
    BucketProvider.azure => 'az',
    BucketProvider.gcs => 'gcloud',
  };

  Future<void> _run(List<String> args, {bool optional = false}) async {
    requireCommand(_tool, why: 'publishes previews to ${_b.provider.name}');
    if (optional) {
      final r = Process.runSync(
        _tool,
        args,
        environment: childProcessEnvironment(null),
        runInShell: Platform.isWindows,
      );
      if (r.exitCode != 0) logInfo('(skipped: $_tool ${args.first})');
      return;
    }
    try {
      await runStreaming(
        _tool,
        args,
        failCode: MorphixCiCode.bucketCredentials,
      );
    } on MorphixCiError catch (e) {
      if (e.code == MorphixCiCode.toolMissing) rethrow;
      throw MorphixCiError.of(
        MorphixCiCode.bucketCredentials,
        detail: '$_tool ${args.take(3).join(' ')} failed.',
      );
    }
  }

  Future<void> _download(String key, String dest) async {
    Directory(dest).createSync(recursive: true);
    switch (_b.provider) {
      case BucketProvider.s3:
      case BucketProvider.r2:
        await _run([
          's3',
          'sync',
          _uri(key),
          dest,
          ..._awsExtra,
          '--only-show-errors',
        ], optional: true);
      case BucketProvider.gcs:
        await _run([
          'storage',
          'rsync',
          '--recursive',
          _uri(key),
          dest,
        ], optional: true);
      case BucketProvider.azure:
        await _run([
          'storage',
          'blob',
          'download-batch',
          '--account-name',
          _b.account,
          '--auth-mode',
          'login',
          '--source',
          _b.name,
          '--destination',
          dest,
          '--pattern',
          key.endsWith('/') ? '${_uri(key)}*' : _uri(key),
          '--only-show-errors',
        ]);
    }
  }

  Map<String, _AzureBlob> _azureInventory(String key, {bool runtimes = false}) {
    final prefix = _uri(key);
    // Index/prune only need root markers, not every asset of every build.
    final projection = runtimes
        ? "[?ends_with(name, '/flutter_bootstrap.js') || ends_with(name, '/index.html') || ends_with(name, '/morphix_manifest.json') || contains(name, '$sharedRuntimeDir/')].{name:name,size:properties.contentLength,etag:properties.etag}"
        : key.isEmpty
        ? "[?ends_with(name, '/index.html') || ends_with(name, '/morphix_manifest.json')].{name:name}"
        : '[].{name:name,size:properties.contentLength,md5:properties.contentSettings.contentMd5,etag:properties.etag}';
    final output = runCaptureRequired(
        'az',
        [
          'storage',
          'blob',
          'list',
          '--account-name',
          _b.account,
          '--auth-mode',
          'login',
          '--container-name',
          _b.name,
          if (prefix.isNotEmpty) ...['--prefix', prefix],
          '--num-results',
          '*',
          '--query',
          projection,
          '-o',
          'json',
          '--only-show-errors',
        ],
        failCode: MorphixCiCode.bucketCredentials);
    try {
      final entries = jsonDecode(output);
      if (entries is! List) throw const FormatException();
      final blobs = <String, _AzureBlob>{};
      for (final entry in entries) {
        if (entry is! Map || entry['name'] is! String) {
          throw const FormatException();
        }
        final name = entry['name'] as String;
        if (!name.startsWith(prefix)) throw const FormatException();
        final size = entry['size'];
        final hash = entry['md5'];
        blobs[name.substring(prefix.length)] = (
          size: size is int ? size : null,
          checksum: hash is String ? hash : null,
          etag: entry['etag'] is String ? entry['etag'] as String : null,
        );
      }
      return blobs;
    } on FormatException {
      throw MorphixCiError.of(MorphixCiCode.bucketCredentials,
          detail:
              'Invalid Azure Blob inventory. No changes applied by this query.');
    }
  }

  // A custom engine can ship different files under the same engine revision.
  // Hash relative names as well as contents, independently of traversal order.
  Future<String> _runtimeDigest(Directory runtime) async {
    final hashes = <String, String>{};
    await for (final entry in runtime.list(recursive: true, followLinks: false)) {
      if (entry is! File) continue;
      final relative = path.relative(entry.path, from: runtime.path);
      hashes[path.split(relative).join('/')] =
          (await sha256.bind(entry.openRead()).single).toString();
    }
    final names = hashes.keys.toList()..sort();
    return sha256.convert(utf8.encode(jsonEncode([
      for (final name in names) [name, hashes[name]],
    ]))).toString();
  }

  Future<String?> _publishAzureRuntime(Directory site) async {
    if (!config.previews.shareRuntime) return null;
    final runtime = Directory('${site.path}/canvaskit');
    final file = File('${site.path}/flutter_bootstrap.js');
    if (!file.existsSync() ||
        !File('${runtime.path}/canvaskit.js').existsSync() ||
        !File('${runtime.path}/canvaskit.wasm').existsSync()) {
      return null;
    }
    final bootstrap = await file.readAsString();
    if (engineRevisionOf(bootstrap) == null) return null;
    final digest = await _runtimeDigest(runtime);
    final key = '$sharedRuntimeDir/$digest';
    final pointed = pointToSharedRuntime(bootstrap,
        revision: digest, baseUrl: '../$key/');
    if (pointed == null) return null;
    // Never publish a reference until all runtime uploads have succeeded.
    await _uploadAzureChanges(runtime, key);
    return pointed;
  }

  Future<void> _uploadAzureChanges(Directory site, String slug,
      {String? sharedBootstrap}) async {
    final remote = _azureInventory('$slug/');
    final assetInventory = await _previousManagedAssets(slug, remote);
    final cleanup = sharedBootstrap != null &&
        await _canPruneDuplicates(slug, remote);
    final delta = (Directory(workDir)..createSync(recursive: true))
        .createTempSync('azure-delta-');
    var sent = 0, reused = 0, bytes = 0, saved = 0;
    final currentAssets = <String, (int, String)>{};
    try {
      await for (final file in site.list(recursive: true, followLinks: false)) {
        if (file is! File) continue;
        final relative = path.relative(file.path, from: site.path);
        final name = path.split(relative).join('/');
        if (config.previews.pruneStaleAssets && name == _managedAssetFile) continue;
        if (sharedBootstrap != null && name.startsWith('canvaskit/')) continue;
        if (assetInventory != null && _safeManagedAsset(name)) {
          currentAssets[name] = (await file.length(),
              base64Encode((await md5.bind(file.openRead()).single).bytes));
        }
        final previous = remote.remove(name);
        final replacement = name == 'flutter_bootstrap.js' && sharedBootstrap != null
            ? utf8.encode(sharedBootstrap)
            : null;
        final size = replacement?.length ?? await file.length();
        // Content-MD5 is a transfer hint, never an authorization check.
        if (previous != null && previous.size == size &&
            previous.checksum != null &&
            base64Encode((replacement == null
                ? await md5.bind(file.openRead()).single
                : md5.convert(replacement)).bytes) == previous.checksum) {
          reused++;
          saved += size;
          continue;
        }
        final copy = File(path.join(delta.path, relative));
        await copy.parent.create(recursive: true);
        if (replacement == null) {
          await file.copy(copy.path);
        } else {
          await copy.writeAsBytes(replacement);
        }
        sent++;
        bytes += size;
      }
      if (sent > 0) await _upload(delta.path, '$slug/');
      if (cleanup) {
        try {
          await _pruneDuplicates(site, slug, sharedBootstrap, remote);
        } on MorphixCiError {
          logWarn('Azure CanvasKit cleanup stopped. Check permissions and blob versions.');
        } on FileSystemException {
          logWarn('Azure CanvasKit cleanup stopped. Could not verify the published files.');
        }
      }
      if (assetInventory != null) {
        try {
          await _publishManagedAssets(slug, assetInventory, currentAssets, remote);
        } on MorphixCiError {
          logWarn('Azure asset cleanup stopped. Check permissions and blob versions.');
        } on FileSystemException {
          logWarn('Azure asset cleanup stopped. Could not verify published files.');
        }
      }
      logInfo('Azure preview $slug: uploaded $sent file(s), $bytes bytes; '
          'reused $reused file(s), $saved bytes.');
      if (remote.isNotEmpty && !slug.startsWith('$sharedRuntimeDir/')) {
        final sizes = remote.values.map((blob) => blob.size);
        final size = sizes.any((length) => length == null || length < 0)
            ? 'size unavailable'
            : '${sizes.cast<int>().reduce((a, b) => a + b)} bytes';
        logInfo('Azure preview $slug: ${remote.length} remote-only blob(s), '
            '$size. Preserved.');
      }
    } finally {
      deleteIfExists(delta.path);
    }
  }

  static const _managedAssetFile = '.morphix-managed-assets.json';

  bool _safeManagedAsset(String name) {
    if (!(name.startsWith('assets/') || name.startsWith('morphix-diff/')) ||
        name.contains(RegExp(r'[\\*?\[\]%\x00-\x1f]'))) {
      return false;
    }
    return name.split('/').every((part) =>
        part.isNotEmpty && part != '.' && part != '..' && !part.startsWith('.'));
  }

  // Null means cleanup is disabled or the existing inventory is not trusted.
  Future<Map<String, (int, String)>?> _previousManagedAssets(
      String slug, Map<String, _AzureBlob> remote) async {
    final ctx = context;
    if (!config.previews.pruneStaleAssets || ctx == null ||
        ctx.event != CiEvent.pullRequest || ctx.isFork || ctx.sha.isEmpty ||
        slug != ctx.branchSlug || !_isBranchSlug(slug) ||
        slug == slugify(config.defaultBranch) || slug == playgroundSnapshotSlug) {
      return null;
    }
    if (!remote.containsKey(_managedAssetFile)) return {};
    if (!remote.containsKey('index.html') ||
        !remote.containsKey('morphix_manifest.json')) {
      return null;
    }
    final scratch = await (Directory(workDir)..createSync(recursive: true))
        .createTemp('azure-assets-');
    try {
      await _download('$slug/$_managedAssetFile', scratch.path);
      final file = File('${scratch.path}/$_prefix$slug/$_managedAssetFile');
      if (!await file.exists()) return null;
      final doc = jsonDecode(await file.readAsString());
      if (doc is! Map || doc['version'] != 1 || doc['branch'] != ctx.branch ||
          doc['sha'] is! String || (doc['sha'] as String).isEmpty ||
          doc['files'] is! Map ||
          !await _verifiedAzurePreview(slug, expectedBranch: ctx.branch,
              expectedSha: doc['sha'] as String)) {
        return null;
      }
      final result = <String, (int, String)>{};
      for (final entry in (doc['files'] as Map).entries) {
        final value = entry.value;
        if (entry.key is! String || !_safeManagedAsset(entry.key as String) ||
            value is! List || value.length != 2 || value[0] is! int ||
            (value[0] as int) < 0 || value[1] is! String ||
            !RegExp(r'^[A-Za-z0-9+/]{22}==$').hasMatch(value[1] as String)) {
          return null;
        }
        result[entry.key as String] = (value[0] as int, value[1] as String);
      }
      return result;
    } on FormatException {
      return null;
    } on MorphixCiError {
      logWarn('Azure asset cleanup skipped. Previous inventory unavailable.');
      return null;
    } on FileSystemException {
      return null;
    } finally {
      await scratch.delete(recursive: true);
    }
  }

  Future<void> _publishManagedAssets(String slug,
      Map<String, (int, String)> previous, Map<String, (int, String)> current,
      Map<String, _AzureBlob> remote) async {
    final ctx = context!;
    if (!await _verifiedAzurePreview(slug,
        expectedBranch: ctx.branch, expectedSha: ctx.sha)) {
      return;
    }
    var removed = 0;
    for (final entry in previous.entries) {
      if (current.containsKey(entry.key)) continue;
      final blob = remote[entry.key];
      if (blob == null) continue;
      final etag = blob.etag;
      if (!_validAzureEtag(etag) ||
          blob.size != entry.value.$1 || blob.checksum != entry.value.$2) {
        current[entry.key] = entry.value;
        continue;
      }
      try {
        await _deleteAzureBlob('$slug/${entry.key}', etag!);
        remote.remove(entry.key);
        removed++;
      } on MorphixCiError {
        // Keep the remaining historical files eligible for a later attempt.
        for (final item in previous.entries) {
          if (!current.containsKey(item.key) && remote.containsKey(item.key)) {
            current[item.key] = item.value;
          }
        }
        logWarn('Azure asset cleanup stopped. A conditional delete failed.');
        break;
      }
    }
    final scratch = await (Directory(workDir)..createSync(recursive: true))
        .createTemp('azure-assets-write-');
    try {
      await File('${scratch.path}/$_managedAssetFile').writeAsString(jsonEncode({
        'version': 1, 'branch': ctx.branch, 'sha': ctx.sha,
        'files': {for (final entry in current.entries)
          entry.key: [entry.value.$1, entry.value.$2]},
      }));
      await _upload(scratch.path, '$slug/');
      remote.remove(_managedAssetFile);
      logInfo('Azure assets: removed $removed stale blob(s).');
    } finally {
      await scratch.delete(recursive: true);
    }
  }

  Future<bool> _canPruneDuplicates(
      String slug, Map<String, _AzureBlob> remote) async {
    final ctx = context;
    if (!config.previews.pruneDuplicateCanvasKit ||
        ctx == null ||
        ctx.event != CiEvent.pullRequest ||
        ctx.isFork ||
        ctx.sha.isEmpty ||
        slug != ctx.branchSlug ||
        !_isBranchSlug(slug) ||
        slug == slugify(config.defaultBranch) ||
        slug == playgroundSnapshotSlug ||
        !remote.containsKey('index.html') ||
        !remote.containsKey('morphix_manifest.json') ||
        !remote.keys.any((name) => name.startsWith('canvaskit/'))) {
      return false;
    }
    // Check branch ownership before replacing the previous manifest.
    try {
      return await _verifiedAzurePreview(slug, expectedBranch: ctx.branch);
    } on MorphixCiError {
      logWarn(
          'Azure CanvasKit cleanup stopped. Previous manifest unavailable.');
      return false;
    }
  }

  bool _validAzureEtag(String? etag) =>
      etag != null && RegExp(r'^(0x[0-9a-fA-F]+|"0x[0-9a-fA-F]+")$').hasMatch(etag);

  Future<void> _deleteAzureBlob(String key, String etag) async {
    if (!_validAzureEtag(etag)) throw ArgumentError('Invalid Azure ETag');
    await _run([
      'storage', 'blob', 'delete',
      '--account-name', _b.account, '--auth-mode', 'login',
      '--container-name', _b.name, '--name', _uri(key),
      '--if-match', etag, '--only-show-errors',
    ]);
  }

  Future<void> _pruneDuplicates(Directory site, String slug, String bootstrap,
      Map<String, _AzureBlob> remote) async {
    final digest = sharedRevisionOf(bootstrap);
    final runtime = Directory('${site.path}/canvaskit');
    if (digest == null ||
        !await _verifiedAzurePreview(slug,
            expectedBranch: context!.branch, expectedSha: context!.sha) ||
        !await _canReuseAzureRuntime(runtime, digest)) {
      return;
    }
    final check = Directory('$workDir/azure-check');
    await _download('$slug/flutter_bootstrap.js', check.path);
    final published = File('${check.path}/$_prefix$slug/flutter_bootstrap.js');
    if (!published.existsSync() ||
        await published.readAsString() != bootstrap) {
      return;
    }
    var removed = 0;
    await for (final file
        in runtime.list(recursive: true, followLinks: false)) {
      if (file is! File) continue;
      final name =
          path.split(path.relative(file.path, from: site.path)).join('/');
      final blob = remote[name];
      final etag = blob?.etag;
      if (etag == null ||
          !_validAzureEtag(etag) ||
          !await _matchesAzureBlob(file, blob)) {
        continue;
      }
      await _deleteAzureBlob('$slug/$name', etag);
      remote.remove(name);
      removed++;
    }
    logInfo('Azure CanvasKit: removed $removed duplicate blob(s).');
  }

  Future<void> _upload(String src, String key, {bool delete = true}) async {
    switch (_b.provider) {
      case BucketProvider.s3:
      case BucketProvider.r2:
        await _run([
          's3',
          'sync',
          src,
          _uri(key),
          ..._awsExtra,
          if (delete) '--delete',
          '--only-show-errors',
        ]);
      case BucketProvider.gcs:
        await _run([
          'storage',
          'rsync',
          '--recursive',
          if (delete) '--delete-unmatched-destination-objects',
          src,
          _uri(key),
        ]);
      case BucketProvider.azure:
        await _run([
          'storage',
          'blob',
          'upload-batch',
          '--account-name',
          _b.account,
          '--auth-mode',
          'login',
          '--destination',
          _b.name,
          '--destination-path',
          _uri(key),
          '--source',
          src,
          '--overwrite',
          '--only-show-errors',
        ]);
    }
  }

  Future<void> _deletePrefix(String key) async {
    switch (_b.provider) {
      case BucketProvider.s3:
      case BucketProvider.r2:
        await _run([
          's3',
          'rm',
          _uri(key),
          '--recursive',
          ..._awsExtra,
          '--only-show-errors',
        ]);
      case BucketProvider.gcs:
        await _run([
          'storage',
          'rm',
          '--recursive',
          '${_uri(key)}**',
        ], optional: true);
      case BucketProvider.azure:
        await _run([
          'storage',
          'blob',
          'delete-batch',
          '--account-name',
          _b.account,
          '--auth-mode',
          'login',
          '--source',
          _b.name,
          '--pattern',
          '${_uri(key)}*',
          '--only-show-errors',
        ]);
    }
  }

  @override
  Future<bool> fetchBranch(String slug, Directory dest) async {
    deleteIfExists(dest.path);
    await _download('$slug/', dest.path);
    // Azure keeps the blob path under the destination folder.
    final nested = Directory('${dest.path}/$_prefix$slug');
    if (_b.provider == BucketProvider.azure && nested.existsSync()) {
      final tmp = Directory('${dest.path}.tmp');
      deleteIfExists(tmp.path);
      nested.renameSync(tmp.path);
      deleteIfExists(dest.path);
      tmp.renameSync(dest.path);
    }
    if (!File('${dest.path}/index.html').existsSync()) return false;
    if (_b.provider == BucketProvider.azure) await _restoreAzureRuntime(dest);
    return true;
  }

  Future<bool> _matchesAzureBlob(File file, _AzureBlob? blob) async =>
      blob != null &&
      blob.checksum != null &&
      blob.size == await file.length() &&
      blob.checksum ==
          base64Encode((await md5.bind(file.openRead()).single).bytes);

  // The SHA-256 pins local bytes. Blob metadata only avoids a second transfer.
  Future<bool> _canReuseAzureRuntime(Directory local, String digest) async {
    if (!local.existsSync() || await _runtimeDigest(local) != digest) {
      return false;
    }
    final remote = _azureInventory('$sharedRuntimeDir/$digest/');
    await for (final file in local.list(recursive: true, followLinks: false)) {
      if (file is! File) continue;
      final name = path.split(path.relative(file.path, from: local.path)).join('/');
      final blob = remote.remove(name);
      if (!await _matchesAzureBlob(file, blob)) return false;
    }
    return remote.isEmpty;
  }

  Future<void> _restoreAzureRuntime(Directory dest) async {
    final file = File('${dest.path}/flutter_bootstrap.js');
    if (!file.existsSync()) return;
    final bootstrap = await file.readAsString();
    final digest = sharedRevisionOf(bootstrap);
    if (digest == null) return;
    final local = Directory('${dest.path}/canvaskit');
    if (await _canReuseAzureRuntime(local, digest)) {
      await file.writeAsString(removeSharedRuntime(bootstrap));
      return;
    }
    final scratch = (Directory(workDir)..createSync(recursive: true))
        .createTempSync('azure-runtime-');
    try {
      final key = '$sharedRuntimeDir/$digest/';
      await _download(key, scratch.path);
      final runtime = Directory('${scratch.path}/$_prefix$key');
      if (!runtime.existsSync() || await _runtimeDigest(runtime) != digest) {
        throw MorphixCiError.of(MorphixCiCode.baseUnavailable,
            detail: 'Shared Azure CanvasKit runtime missing or inconsistent.');
      }
      // A migrated preview may still contain files from the old engine.
      deleteIfExists(local.path);
      copyDirectory(runtime, local);
      await file.writeAsString(removeSharedRuntime(bootstrap));
    } finally {
      deleteIfExists(scratch.path);
    }
  }

  @override
  Future<void> publish({
    required Directory site,
    required String slug,
    required Directory? studio,
    ImpactStoreUpdate? impactUpdate,
  }) async {
    if (_b.provider == BucketProvider.azure) {
      await _uploadAzureChanges(site, slug,
          sharedBootstrap: await _publishAzureRuntime(site));
    } else {
      await _upload(site.path, '$slug/');
    }
    if (studio != null) await _upload(studio.path, '', delete: false);
    if (impactUpdate != null) await updateImpactCenter(impactUpdate);
    await _refreshIndex();
  }

  @override
  Future<void> remove(String slug, {ImpactStoreUpdate? impactUpdate}) async {
    if (_b.provider == BucketProvider.azure) {
      await removeAll([slug], impactUpdate: impactUpdate);
      return;
    }
    await _deletePrefix('$slug/');
    if (impactUpdate != null) await updateImpactCenter(impactUpdate);
    await _refreshIndex();
  }

  @override
  Future<List<String>> listSlugs() => _listSlugs();

  Future<bool> _verifiedAzurePreview(String slug,
      {String? expectedBranch, String? expectedSha}) async {
    final dir = Directory('$workDir/azure-check');
    deleteIfExists(dir.path);
    final manifest = await _manifest(slug, dir);
    final build = manifest?['build'];
    final closing = context?.event == CiEvent.pullRequestClosed &&
        context?.branchSlug == slug;
    if (build is! Map ||
        (expectedBranch != null && build['branch'] != expectedBranch) ||
        (expectedSha != null && build['sha'] != expectedSha) ||
        (closing && (context!.branch != build['branch'] ||
            context!.sha.isEmpty || context!.sha != build['sha'])) ||
        build['branchSlug'] != slug ||
        build['branch'] is! String ||
        slugify(build['branch']) != slug) {
      logWarn('Skipping unverified Azure preview: $slug.');
      return false;
    }
    return true;
  }

  Future<({int total, Map<String, int> unused})?> _runtimeReferences(
      Map<String, _AzureBlob> blobs) async {
    final runtime = RegExp(r'^_morphix/canvaskit/([a-f0-9]{64})/.+');
    final sizes = <String, int>{};
    for (final entry in blobs.entries) {
      if (!entry.key.startsWith('$sharedRuntimeDir/')) continue;
      final digest = runtime.firstMatch(entry.key)?.group(1);
      final size = entry.value.size;
      if (digest == null || size == null || size < 0) return null;
      sizes[digest] = (sizes[digest] ?? 0) + size;
    }
    if (sizes.isEmpty) return (total: 0, unused: sizes);

    final total = sizes.length;
    final scratch = await (Directory(workDir)..createSync(recursive: true)).createTemp('runtime-audit-');
    try {
      final file = File('${scratch.path}/bootstrap.js');
      for (final key in blobs.keys) {
        if (!key.endsWith('/flutter_bootstrap.js')) continue;
        final slug = key.split('/').first;
        if (slug.isEmpty || slugify(slug) != slug ||
            key != '$slug/flutter_bootstrap.js') {
          return null;
        }
        await _run([
          'storage', 'blob', 'download',
          '--account-name', _b.account, '--auth-mode', 'login',
          '--container-name', _b.name, '--name', _uri(key),
          '--file', file.path, '--output', 'none', '--only-show-errors',
        ]);
        final script = await file.readAsString();
        await file.delete();
        final digest = sharedRevisionOf(script);
        if (digest != null) {
          if (!script.contains('../$sharedRuntimeDir/$digest/') ||
              removeSharedRuntime(script).contains(sharedRuntimeDir)) {
            return null;
          }
          sizes.remove(digest);
        } else if (script.trim().isEmpty || script.contains('morphix:shared-runtime') ||
            script.contains(sharedRuntimeDir)) {
          return null;
        }
      }
    } on FileSystemException {
      return null;
    } finally {
      await scratch.delete(recursive: true);
    }
    return (total: total, unused: sizes);
  }

  Future<String> azureRuntimeSummary() async {
    final audit = await _runtimeReferences(_azureInventory('', runtimes: true));
    if (audit == null) return 'Azure CanvasKit: incomplete inventory.';
    if (audit.total == 0) return 'Azure CanvasKit: 0 runtime(s).';
    final sizes = audit.unused;
    final bytes = sizes.values.fold<int>(0, (sum, value) => sum + value);
    return 'Azure CanvasKit: ${audit.total} runtime(s), ${sizes.length} without observed references ($bytes bytes).';
  }

  /// Run only in a serialized maintenance job on a dedicated project prefix.
  Future<int> pruneAzureRuntimes() async {
    if (_b.provider != BucketProvider.azure ||
        !config.previews.pruneUnusedRuntimes || context?.isFork == true) {
      return 0;
    }
    final blobs = _azureInventory('', runtimes: true);
    final main = slugify(config.defaultBranch);
    if (!blobs.containsKey('$main/flutter_bootstrap.js') ||
        !blobs.containsKey('$main/index.html') ||
        !blobs.containsKey('$main/morphix_manifest.json') ||
        !await _verifiedAzurePreview(main, expectedBranch: config.defaultBranch)) {
      return 0;
    }
    // An interrupted publication may have no readable reference yet.
    for (final key in blobs.keys) {
      final parts = key.split('/');
      if (parts.length == 2 &&
          !blobs.containsKey('${parts.first}/flutter_bootstrap.js')) {
        return 0;
      }
    }
    final audit = await _runtimeReferences(blobs);
    if (audit == null || audit.unused.isEmpty) return 0;
    final candidates = <String, List<String>>{};
    for (final digest in audit.unused.keys) {
      final prefix = '$sharedRuntimeDir/$digest/';
      final keys = blobs.keys.where((key) => key.startsWith(prefix)).toList();
      if (!keys.contains('${prefix}canvaskit.js') ||
          !keys.contains('${prefix}canvaskit.wasm') ||
          keys.any((key) => !_validAzureEtag(blobs[key]?.etag) ||
              !RegExp(r'^[a-zA-Z0-9_./-]+$').hasMatch(key) ||
              key.split('/').any((part) => part.isEmpty || part.startsWith('.')))) {
        continue;
      }
      final scratch = await Directory(workDir).createTemp('runtime-check-');
      try {
        await _download(prefix, scratch.path);
        final dir = Directory('${scratch.path}/$_prefix$prefix');
        if (dir.existsSync() && await _runtimeDigest(dir) == digest) {
          candidates[digest] = keys;
        }
      } finally {
        await scratch.delete(recursive: true);
      }
    }
    if (candidates.isEmpty) return 0;
    // A new reference or a replaced blob invalidates the entire snapshot.
    final latest = _azureInventory('', runtimes: true);
    if (latest.length != blobs.length ||
        blobs.entries.any((e) => !_validAzureEtag(e.value.etag) ||
            latest[e.key] != e.value)) {
      logWarn('Azure CanvasKit inventory changed or lacks ETags. Cleanup skipped.');
      return 0;
    }
    for (final keys in candidates.values) {
      for (final key in keys) {
        await _deleteAzureBlob(key, blobs[key]!.etag!);
      }
    }
    logInfo('Azure CanvasKit: removed ${candidates.length} unused runtime(s).');
    return candidates.length;
  }

  /// Read-only estimate of live blobs. Soft-deleted versions may remain billed.
  Future<PreviewRemovalStats> estimateAzureRemoval(Iterable<String> slugs) async {
    var previews = 0, files = 0, bytes = 0;
    var known = true;
    for (final slug in slugs.toSet()) {
      if (slug.isEmpty || slugify(slug) != slug ||
          slug == slugify(config.defaultBranch) || slug == playgroundSnapshotSlug) {
        continue;
      }
      final blobs = _azureInventory('$slug/');
      if (!blobs.containsKey('index.html') ||
          !blobs.containsKey('morphix_manifest.json') ||
          !await _verifiedAzurePreview(slug)) {
        continue;
      }
      var size = 0;
      var complete = true;
      for (final blob in blobs.values) {
        final length = blob.size;
        if (length == null || length < 0) {
          complete = false;
        } else {
          size += length;
        }
      }
      logInfo('Would remove $slug: ${blobs.length} blob(s), '
          '${complete ? "$size bytes" : "size unavailable"}.');
      previews++;
      files += blobs.length;
      bytes += size;
      known = known && complete;
    }
    return PreviewRemovalStats(previewCount: previews, fileCount: files,
        bytes: known ? bytes : 0, bytesKnown: known);
  }

  @override
  Future<PreviewRemovalStats> removeAll(
    Iterable<String> slugs, {
    ImpactStoreUpdate? impactUpdate,
  }) async {
    final candidates = _b.provider == BucketProvider.azure
        ? (await _listSlugs()).toSet()
        : null;
    var removed = 0;
    for (final slug in slugs.toSet()) {
      if (candidates != null &&
          (slug == slugify(config.defaultBranch) || !candidates.contains(slug) ||
              !await _verifiedAzurePreview(slug))) {
        continue;
      }
      await _deletePrefix('$slug/');
      removed++;
    }
    if (impactUpdate != null) await updateImpactCenter(impactUpdate);
    if (removed > 0) await _refreshIndex();
    return PreviewRemovalStats(previewCount: removed);
  }

  @override
  Future<void> updateImpactCenter(
    ImpactStoreUpdate update, {
    String message = 'update impact center',
  }) async {
    final scratch = Directory('$workDir/bucket-impact');
    deleteIfExists(scratch.path);
    final impactLocal = Directory('${scratch.path}/$impactCenterDir')
      ..createSync(recursive: true);
    await _download('$impactCenterDir/', impactLocal.path);
    final nested = Directory('${impactLocal.path}/$_prefix$impactCenterDir');
    if (_b.provider == BucketProvider.azure && nested.existsSync()) {
      final tmp = Directory('${impactLocal.path}.tmp');
      deleteIfExists(tmp.path);
      nested.renameSync(tmp.path);
      deleteIfExists(impactLocal.path);
      tmp.renameSync(impactLocal.path);
    }
    await update(StaticImpactStore(scratch));
    if (impactLocal.existsSync()) {
      await _upload(impactLocal.path, '$impactCenterDir/', delete: true);
    }
  }

  Future<Map<String, dynamic>?> _manifest(String slug, Directory dir) async {
    await _download('$slug/morphix_manifest.json', dir.path);
    final nested = File('${dir.path}/$_prefix$slug/morphix_manifest.json');
    final flat = File('${dir.path}/morphix_manifest.json');
    if (!flat.existsSync() && nested.existsSync()) nested.copySync(flat.path);
    if (!flat.existsSync()) return null;
    try {
      final data = jsonDecode(flat.readAsStringSync());
      return data is Map<String, dynamic> ? data : null;
    } on FormatException {
      return null;
    }
  }

  /// Rebuilds morphix-branches.json from the manifests in the bucket.
  Future<void> _refreshIndex() async {
    final scratch = Directory('$workDir/bucket-index');
    deleteIfExists(scratch.path);
    scratch.createSync(recursive: true);
    final slugs = await _listSlugs();
    for (final slug in slugs) {
      final dir = Directory('${scratch.path}/$slug')..createSync();
      await _manifest(slug, dir);
    }
    writeBranchesIndex(scratch, config.defaultBranch);
    final index = Directory('$workDir/bucket-index-out')
      ..createSync(recursive: true);
    File(
      '${scratch.path}/morphix-branches.json',
    ).copySync('${index.path}/morphix-branches.json');
    await _upload(index.path, '', delete: false);
  }

  Future<List<String>> _listSlugs() async {
    requireCommand(_tool, why: 'lists published previews');
    String out;
    final List<String> raw;
    switch (_b.provider) {
      case BucketProvider.s3:
      case BucketProvider.r2:
        out = runCaptureRequired(
          'aws',
          ['s3', 'ls', _uri(''), ..._awsExtra],
          failCode: MorphixCiCode.bucketCredentials,
        );
        raw = [
          for (final line in out.split('\n'))
            if (line.trim().startsWith('PRE '))
              line.trim().substring(4).replaceAll('/', ''),
        ];
      case BucketProvider.gcs:
        out = runCaptureRequired(
          'gcloud',
          ['storage', 'ls', _uri('')],
          failCode: MorphixCiCode.bucketCredentials,
        );
        raw = [
          for (final line in out.split('\n'))
            if (line.trim().endsWith('/'))
              line.trim().split('/').where((s) => s.isNotEmpty).last,
        ];
      case BucketProvider.azure:
        final blobs = _azureInventory('');
        raw = [];
        for (final name in blobs.keys) {
          if (!name.endsWith('/index.html')) continue;
          final slug = name.substring(0, name.length - '/index.html'.length);
          if (slug.isNotEmpty && slugify(slug) == slug &&
              slug != playgroundSnapshotSlug &&
              blobs.containsKey('$slug/morphix_manifest.json')) {
            raw.add(slug);
          }
        }
    }
    return [
      for (final s in raw)
        if (_isBranchSlug(s)) s
    ];
  }
}

// ---------------------------------------------------------------------------

/// Writes the site to `.morphix/site` so the CI uploads it as an artifact.
/// Nothing is public: the reviewer downloads it and runs `morphix serve`.
class ArtifactTarget implements PreviewTarget {
  ArtifactTarget({required this.config, required this.siteDir});

  final MorphixCiConfig config;
  final String siteDir;

  @override
  String get baseUrl =>
      config.previews.publicUrl.replaceAll(RegExp(r'/+$'), '');

  @override
  String baseHref(String slug) => '/$slug/';

  @override
  int? get publishedBytes => null;

  @override
  Future<bool> fetchBranch(String slug, Directory dest) async {
    final src = Directory('$siteDir/$slug');
    if (!File('${src.path}/index.html').existsSync()) return false;
    deleteIfExists(dest.path);
    copyDirectory(src, dest);
    return true;
  }

  @override
  Future<void> publish({
    required Directory site,
    required String slug,
    required Directory? studio,
    ImpactStoreUpdate? impactUpdate,
  }) async {
    final root = Directory(siteDir);
    _placeSite(root, site: site, slug: slug, studio: studio);
    if (impactUpdate != null) {
      await impactUpdate(StaticImpactStore(root));
    }
    writeBranchesIndex(root, config.defaultBranch);
    logInfo('Site written to $siteDir (upload it as a CI artifact).');
  }

  @override
  Future<List<String>> listSlugs() async {
    final root = Directory(siteDir);
    return root.existsSync() ? _slugsIn(root) : const [];
  }

  @override
  Future<PreviewRemovalStats> removeAll(
    Iterable<String> slugs, {
    ImpactStoreUpdate? impactUpdate,
  }) async {
    final list = slugs.toList();
    var files = 0;
    var bytes = 0;
    for (final slug in list) {
      final measured = _measureDirectory(Directory('$siteDir/$slug'));
      files += measured.files;
      bytes += measured.bytes;
      deleteIfExists('$siteDir/$slug');
    }
    if (impactUpdate != null) {
      await impactUpdate(StaticImpactStore(Directory(siteDir)));
    }
    return PreviewRemovalStats(
      previewCount: list.length,
      fileCount: files,
      bytes: bytes,
      bytesKnown: true,
    );
  }

  @override
  Future<void> remove(String slug, {ImpactStoreUpdate? impactUpdate}) async {
    deleteIfExists('$siteDir/$slug');
    if (impactUpdate != null) {
      await impactUpdate(StaticImpactStore(Directory(siteDir)));
    }
  }

  @override
  Future<void> updateImpactCenter(
    ImpactStoreUpdate update, {
    String message = 'update impact center',
  }) async {
    final root = Directory(siteDir)..createSync(recursive: true);
    await update(StaticImpactStore(root));
  }
}

bool _isBranchSlug(String slug) =>
    slug.isNotEmpty &&
    !slug.startsWith('_') &&
    !slug.startsWith('.') &&
    slug != 'assets';

({int files, int bytes}) _measureDirectory(Directory dir) {
  var files = 0;
  var bytes = 0;
  if (!dir.existsSync()) return (files: files, bytes: bytes);
  for (final entry in dir.listSync(recursive: true, followLinks: false)) {
    if (entry is File) {
      files++;
      bytes += entry.lengthSync();
    }
  }
  return (files: files, bytes: bytes);
}

/// Folders of [root] that hold a published branch build.
List<String> _slugsIn(Directory root) => [
      for (final e in root.listSync())
        if (e is Directory &&
            e.uri.pathSegments.where((s) => s.isNotEmpty).last !=
                playgroundSnapshotSlug &&
            File('${e.path}/index.html').existsSync())
          e.uri.pathSegments.where((s) => s.isNotEmpty).last,
    ]..sort();
