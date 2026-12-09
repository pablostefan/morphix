import 'dart:io';

import 'ci_process.dart';

/// Folder, at the root of a preview site, that holds the Flutter web runtime
/// (`canvaskit/`) shared by every branch preview built with the same engine.
/// One copy per engine revision: `_morphix/canvaskit/<engineRevision>/`.
const sharedRuntimeDir = '_morphix/canvaskit';

const _beginMarker = '/* morphix:shared-runtime ';
const _endMarker = '/* /morphix:shared-runtime */';

final _engineRevision = RegExp(r'"engineRevision"\s*:\s*"([0-9a-fA-F]{7,64})"');
final _sharedRevision = RegExp(
  r'/\* morphix:shared-runtime rev=([0-9a-fA-F]{7,64}) \*/',
);
const _loadCall = '_flutter.loader.load(';

/// Engine revision written by `flutter build web` in the build config of
/// `flutter_bootstrap.js`, or null when the bootstrap has none.
String? engineRevisionOf(String bootstrap) =>
    _engineRevision.firstMatch(bootstrap)?.group(1);

/// Revision of the shared runtime [bootstrap] points to, or null when it
/// still loads its own runtime.
String? sharedRevisionOf(String bootstrap) =>
    _sharedRevision.firstMatch(bootstrap)?.group(1);

/// Points [bootstrap] at the shared runtime of [revision], reached at
/// [baseUrl] (relative to the `<base href>` of the preview). The script
/// wraps `_flutter.loader.load` so `config.canvasKitBaseUrl` defaults to
/// [baseUrl]; a `canvasKitBaseUrl` set by the page itself still wins.
/// Returns null when the bootstrap has no `_flutter.loader.load(` call, or
/// the last one shares its line with other code (custom, minified or older
/// template): the preview then keeps its own runtime.
String? pointToSharedRuntime(
  String bootstrap, {
  required String revision,
  required String baseUrl,
}) {
  final clean = removeSharedRuntime(bootstrap);
  final call = clean.lastIndexOf(_loadCall);
  if (call < 0) return null;
  final lineStart = clean.lastIndexOf('\n', call) + 1;
  // Only a call that starts its own line (or follows `await`) can be
  // preceded by the script; a minified one-liner would be broken by it.
  if (!RegExp(r'^\s*(await\s+)?$').hasMatch(clean.substring(lineStart, call))) {
    return null;
  }
  final url = baseUrl.endsWith('/') ? baseUrl : '$baseUrl/';
  final script =
      '$_beginMarker'
      'rev=$revision */'
      '(function(){var l=_flutter.loader,load=l.load;'
      'l.load=function(o){o=o||{};'
      'o.config=Object.assign({canvasKitBaseUrl:"$url"},o.config||{});'
      'return load.call(l,o);};})();'
      '$_endMarker\n';
  return clean.replaceRange(lineStart, lineStart, script);
}

/// [bootstrap] without the script added by [pointToSharedRuntime].
String removeSharedRuntime(String bootstrap) {
  final start = bootstrap.indexOf(_beginMarker);
  if (start < 0) return bootstrap;
  final end = bootstrap.indexOf(_endMarker, start);
  if (end < 0) return bootstrap;
  var stop = end + _endMarker.length;
  if (stop < bootstrap.length && bootstrap[stop] == '\n') stop++;
  return bootstrap.replaceRange(start, stop, '');
}

/// Moves `<root>/<slug>/canvaskit/` to `<root>/_morphix/canvaskit/<rev>/`
/// (or drops it when that revision is already there) and points the
/// preview's bootstrap at the shared copy. Returns true when the preview now
/// uses the shared runtime. Leaves the preview untouched when its bootstrap
/// has no engine revision or no `_flutter.loader.load(` call.
bool shareRuntime(Directory root, String slug) {
  final dir = '${root.path}/$slug';
  final bootstrapFile = File('$dir/flutter_bootstrap.js');
  final local = Directory('$dir/canvaskit');
  if (!bootstrapFile.existsSync()) return false;
  final text = bootstrapFile.readAsStringSync();
  final already = sharedRevisionOf(text);
  if (already != null && !local.existsSync()) {
    if (File(
      '${root.path}/$sharedRuntimeDir/$already/canvaskit.js',
    ).existsSync()) {
      return true;
    }
    // The shared copy is gone: let the loader fall back to its default.
    bootstrapFile.writeAsStringSync(removeSharedRuntime(text));
    return false;
  }
  if (!local.existsSync()) return false;
  final revision = engineRevisionOf(text);
  if (revision == null) return false;
  final pointed = pointToSharedRuntime(
    text,
    revision: revision,
    baseUrl: '../$sharedRuntimeDir/$revision/',
  );
  if (pointed == null) return false;
  final shared = Directory('${root.path}/$sharedRuntimeDir/$revision');
  if (!File('${shared.path}/canvaskit.js').existsSync()) {
    deleteIfExists(shared.path);
    shared.parent.createSync(recursive: true);
    local.renameSync(shared.path);
  } else {
    local.deleteSync(recursive: true);
  }
  bootstrapFile.writeAsStringSync(pointed);
  return true;
}

/// Directory names under [root] that hold a branch preview.
Iterable<Directory> _previewDirs(Directory root) sync* {
  for (final entry in root.listSync()) {
    if (entry is! Directory) continue;
    final slug = entry.uri.pathSegments.where((s) => s.isNotEmpty).last;
    if (slug.startsWith('.') || slug.startsWith('_') || slug == 'assets') {
      continue;
    }
    if (File('${entry.path}/index.html').existsSync()) yield entry;
  }
}

/// Shares the runtime of every branch preview in [root]. Returns the slugs
/// that use the shared runtime.
List<String> shareRuntimes(Directory root) {
  final shared = <String>[];
  if (!root.existsSync()) return shared;
  for (final entry in _previewDirs(root)) {
    final slug = entry.uri.pathSegments.where((s) => s.isNotEmpty).last;
    if (shareRuntime(root, slug)) shared.add(slug);
  }
  shared.sort();
  return shared;
}

/// Removes the shared revisions in [root] that no preview points to.
void pruneSharedRuntimes(Directory root) {
  final sharedRoot = Directory('${root.path}/$sharedRuntimeDir');
  if (!root.existsSync() || !sharedRoot.existsSync()) return;
  final used = <String>{};
  for (final entry in _previewDirs(root)) {
    final bootstrap = File('${entry.path}/flutter_bootstrap.js');
    if (!bootstrap.existsSync()) continue;
    final rev = sharedRevisionOf(bootstrap.readAsStringSync());
    if (rev != null) used.add(rev);
  }
  for (final entry in sharedRoot.listSync()) {
    final name = entry.uri.pathSegments.where((s) => s.isNotEmpty).last;
    if (!used.contains(name)) entry.deleteSync(recursive: true);
  }
}

/// Turns a preview copied from a published site ([preview], fetched from
/// [root]) back into a self-contained build: copies the shared runtime into
/// `canvaskit/` and removes the bootstrap script, so the visual diff runner
/// (which serves only that folder) loads it as the build left it.
void restoreRuntime(Directory preview, Directory root) {
  final bootstrapFile = File('${preview.path}/flutter_bootstrap.js');
  if (!bootstrapFile.existsSync()) return;
  final text = bootstrapFile.readAsStringSync();
  final revision = sharedRevisionOf(text);
  if (revision == null) return;
  final shared = Directory('${root.path}/$sharedRuntimeDir/$revision');
  final local = Directory('${preview.path}/canvaskit');
  if (shared.existsSync() && !local.existsSync()) {
    copyDirectory(shared, local);
  }
  bootstrapFile.writeAsStringSync(removeSharedRuntime(text));
}

/// Size in bytes of the files under [dir], skipping `.git`.
int siteSizeBytes(Directory dir) {
  if (!dir.existsSync()) return 0;
  var total = 0;
  for (final entry in dir.listSync(recursive: false, followLinks: false)) {
    final name = entry.uri.pathSegments.where((s) => s.isNotEmpty).last;
    if (name == '.git') continue;
    if (entry is File) {
      total += entry.lengthSync();
    } else if (entry is Directory) {
      for (final f in entry.listSync(recursive: true, followLinks: false)) {
        if (f is File) total += f.lengthSync();
      }
    }
  }
  return total;
}
