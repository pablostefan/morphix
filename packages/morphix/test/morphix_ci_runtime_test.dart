import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_context.dart';
import 'package:morphix/src/ci/ci_runtime.dart';

const _rev = 'abcdef1234';
const _baseUrl = '../_morphix/canvaskit/$_rev/';

const _bootstrap =
    '<flutter.js>\n'
    'if (!window._flutter) {\n'
    '  window._flutter = {};\n'
    '}\n'
    '_flutter.buildConfig = {"engineRevision":"$_rev","builds":[]};\n'
    '\n'
    '_flutter.loader.load();\n';

void main() {
  late Directory root;

  setUp(() {
    root = Directory.systemTemp.createTempSync('morphix_runtime_test_');
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  void write(String path, String content) {
    File('${root.path}/$path')
      ..createSync(recursive: true)
      ..writeAsStringSync(content);
  }

  void preview(String slug, {String bootstrap = _bootstrap}) {
    write('$slug/index.html', '<html></html>');
    write('$slug/flutter_bootstrap.js', bootstrap);
    write('$slug/canvaskit/canvaskit.js', 'js-$_rev');
    write('$slug/canvaskit/chromium/canvaskit.wasm', 'wasm-$_rev');
  }

  String read(String path) => File('${root.path}/$path').readAsStringSync();

  bool exists(String path) =>
      FileSystemEntity.typeSync('${root.path}/$path') !=
      FileSystemEntityType.notFound;

  List<String> filesUnder(String path) =>
      Directory('${root.path}/$path')
          .listSync(recursive: true)
          .whereType<File>()
          .map((f) => f.path.substring(root.path.length + 1))
          .toList()
        ..sort();

  group('engineRevisionOf', () {
    test('finds the engine revision', () {
      expect(engineRevisionOf(_bootstrap), _rev);
    });

    test('is null without engineRevision', () {
      expect(engineRevisionOf('_flutter.loader.load();\n'), isNull);
    });
  });

  group('pointToSharedRuntime', () {
    test('inserts the script on the line before the last load call', () {
      const twoCalls =
          '_flutter.loader.load({a: 1});\n'
          'other();\n'
          '_flutter.loader.load();\n';
      final out = pointToSharedRuntime(
        twoCalls,
        revision: _rev,
        baseUrl: _baseUrl,
      )!;
      final begin = out.indexOf('/* morphix:shared-runtime rev=$_rev */');
      final end = out.indexOf('/* /morphix:shared-runtime */');
      expect(begin, greaterThan(out.indexOf('other();')));
      expect(end, greaterThan(begin));
      expect(
        out.indexOf('\n', end),
        end + '/* /morphix:shared-runtime */'.length,
      );
      expect(
        out.substring(out.indexOf('\n', end) + 1),
        '_flutter.loader.load();\n',
      );
      expect(
        out.substring(begin, end),
        contains('canvasKitBaseUrl:"$_baseUrl"'),
      );
      expect(
        out.startsWith('_flutter.loader.load({a: 1});\nother();\n'),
        isTrue,
      );
    });

    test('is idempotent', () {
      final once = pointToSharedRuntime(
        _bootstrap,
        revision: _rev,
        baseUrl: _baseUrl,
      )!;
      final twice = pointToSharedRuntime(
        once,
        revision: _rev,
        baseUrl: _baseUrl,
      );
      expect(twice, once);
    });

    test('is null without a load call', () {
      expect(
        pointToSharedRuntime('var a = 1;\n', revision: _rev, baseUrl: _baseUrl),
        isNull,
      );
    });

    test('is null for a minified one-line bootstrap', () {
      const minified =
          'var a=1;_flutter.buildConfig={"engineRevision":"$_rev"};'
          '_flutter.loader.load();';
      expect(
        pointToSharedRuntime(minified, revision: _rev, baseUrl: _baseUrl),
        isNull,
      );
    });

    test('accepts an awaited load call', () {
      final out = pointToSharedRuntime(
        'async function f() {\n  await _flutter.loader.load();\n}\n',
        revision: _rev,
        baseUrl: _baseUrl,
      );
      expect(out, isNotNull);
      expect(sharedRevisionOf(out!), _rev);
    });

    test('adds the trailing slash to baseUrl', () {
      final out = pointToSharedRuntime(
        _bootstrap,
        revision: _rev,
        baseUrl: '../_morphix/canvaskit/$_rev',
      )!;
      expect(out, contains('canvasKitBaseUrl:"$_baseUrl"'));
    });

    test('sharedRevisionOf reads the revision from the script', () {
      final out = pointToSharedRuntime(
        _bootstrap,
        revision: _rev,
        baseUrl: _baseUrl,
      )!;
      expect(sharedRevisionOf(out), _rev);
      expect(sharedRevisionOf(_bootstrap), isNull);
    });
  });

  group('removeSharedRuntime', () {
    test('undoes pointToSharedRuntime', () {
      final out = pointToSharedRuntime(
        _bootstrap,
        revision: _rev,
        baseUrl: _baseUrl,
      )!;
      expect(removeSharedRuntime(out), _bootstrap);
    });

    test('returns text without marker unchanged', () {
      expect(removeSharedRuntime(_bootstrap), _bootstrap);
    });
  });

  group('shareRuntimes', () {
    test('moves canvaskit to one shared copy and points bootstraps', () {
      preview('main');
      preview('feat-a');

      final slugs = shareRuntimes(root);

      expect(slugs, ['feat-a', 'main']);
      expect(filesUnder(sharedRuntimeDir), [
        '$sharedRuntimeDir/$_rev/canvaskit.js',
        '$sharedRuntimeDir/$_rev/chromium/canvaskit.wasm',
      ]);
      for (final slug in ['main', 'feat-a']) {
        expect(exists('$slug/canvaskit'), isFalse);
        expect(sharedRevisionOf(read('$slug/flutter_bootstrap.js')), _rev);
      }
    });

    test('leaves untouched what is not a shareable preview', () {
      preview('no-rev', bootstrap: '_flutter.loader.load();\n');
      preview(
        'no-load',
        bootstrap: '_flutter.buildConfig = {"engineRevision":"$_rev"};\n',
      );
      write('assets/canvaskit/canvaskit.js', 'a');
      write('assets/index.html', 'a');
      write('.git/canvaskit/canvaskit.js', 'g');
      write('.git/index.html', 'g');
      write('_morphix/keep/index.html', 'k');
      write('_morphix/keep/flutter_bootstrap.js', _bootstrap);
      write('_morphix/keep/canvaskit/canvaskit.js', 'k');
      write('plain/flutter_bootstrap.js', _bootstrap);
      write('plain/canvaskit/canvaskit.js', 'p');

      final slugs = shareRuntimes(root);

      expect(slugs, isEmpty);
      expect(exists('no-rev/canvaskit/canvaskit.js'), isTrue);
      expect(read('no-rev/flutter_bootstrap.js'), '_flutter.loader.load();\n');
      expect(exists('no-load/canvaskit/canvaskit.js'), isTrue);
      expect(exists('assets/canvaskit/canvaskit.js'), isTrue);
      expect(exists('.git/canvaskit/canvaskit.js'), isTrue);
      expect(exists('plain/canvaskit/canvaskit.js'), isTrue);
      expect(read('plain/flutter_bootstrap.js'), _bootstrap);
      expect(exists('_morphix/keep/canvaskit/canvaskit.js'), isTrue);
      expect(read('_morphix/keep/flutter_bootstrap.js'), _bootstrap);
      expect(exists('$sharedRuntimeDir/$_rev'), isFalse);
    });

    test('keeps a minified bootstrap and its own canvaskit', () {
      const minified =
          '_flutter.buildConfig={"engineRevision":"$_rev"};'
          '_flutter.loader.load();';
      preview('min', bootstrap: minified);

      expect(shareRuntimes(root), isEmpty);
      expect(read('min/flutter_bootstrap.js'), minified);
      expect(exists('min/canvaskit/canvaskit.js'), isTrue);
    });

    test('drops the script when the shared revision folder is missing', () {
      preview('main');
      shareRuntimes(root);
      Directory(
        '${root.path}/$sharedRuntimeDir/$_rev',
      ).deleteSync(recursive: true);

      final slugs = shareRuntimes(root);

      expect(slugs, isEmpty);
      expect(read('main/flutter_bootstrap.js'), _bootstrap);
    });

    test('collects unused revisions and is stable on rerun', () {
      preview('main');
      write('$sharedRuntimeDir/0000000old/canvaskit.js', 'old');

      final first = shareRuntimes(root);
      pruneSharedRuntimes(root);
      expect(exists('$sharedRuntimeDir/0000000old'), isFalse);
      expect(exists('$sharedRuntimeDir/$_rev/canvaskit.js'), isTrue);
      final before = {for (final f in filesUnder('.')) f: read(f)};

      final second = shareRuntimes(root);
      pruneSharedRuntimes(root);

      expect(second, first);
      expect({for (final f in filesUnder('.')) f: read(f)}, before);
    });
  });

  group('pruneSharedRuntimes', () {
    test('removes orphan revisions without sharing anything', () {
      preview('main');
      write('$sharedRuntimeDir/0000000old/canvaskit.js', 'old');
      write('$sharedRuntimeDir/$_rev/canvaskit.js', 'js');
      File('${root.path}/main/flutter_bootstrap.js').writeAsStringSync(
        pointToSharedRuntime(_bootstrap, revision: _rev, baseUrl: _baseUrl)!,
      );

      pruneSharedRuntimes(root);

      expect(exists('$sharedRuntimeDir/0000000old'), isFalse);
      expect(exists('$sharedRuntimeDir/$_rev/canvaskit.js'), isTrue);
      expect(exists('main/canvaskit/canvaskit.js'), isTrue);
    });

    test('removes every revision when no preview uses one', () {
      preview('main');
      write('$sharedRuntimeDir/0000000old/canvaskit.js', 'old');

      pruneSharedRuntimes(root);

      expect(exists('$sharedRuntimeDir/0000000old'), isFalse);
    });
  });

  group('slugify', () {
    test('prefixes names that collide with site folders', () {
      expect(slugify('_morphix'), 'b-_morphix');
      expect(slugify('.git'), 'b-.git');
      expect(slugify('assets'), 'b-assets');
      expect(slugify('Assets'), 'b-assets');
      expect(slugify('feat/a'), 'feat-a');
      expect(slugify('assets-v2'), 'assets-v2');
    });
  });

  group('restoreRuntime', () {
    test('brings canvaskit back and restores the bootstrap', () {
      preview('main');
      shareRuntimes(root);
      final copy = Directory('${root.path}/copy')..createSync();
      File(
        '${root.path}/main/flutter_bootstrap.js',
      ).copySync('${copy.path}/flutter_bootstrap.js');
      File('${root.path}/main/index.html').copySync('${copy.path}/index.html');

      restoreRuntime(copy, root);

      expect(
        File('${copy.path}/canvaskit/canvaskit.js').readAsStringSync(),
        'js-$_rev',
      );
      expect(
        File(
          '${copy.path}/canvaskit/chromium/canvaskit.wasm',
        ).readAsStringSync(),
        'wasm-$_rev',
      );
      expect(
        File('${copy.path}/flutter_bootstrap.js').readAsStringSync(),
        _bootstrap,
      );
    });

    test('only removes the script when the shared folder is missing', () {
      final copy = Directory('${root.path}/copy')..createSync();
      File('${copy.path}/flutter_bootstrap.js').writeAsStringSync(
        pointToSharedRuntime(_bootstrap, revision: _rev, baseUrl: _baseUrl)!,
      );

      restoreRuntime(copy, root);

      expect(Directory('${copy.path}/canvaskit').existsSync(), isFalse);
      expect(
        File('${copy.path}/flutter_bootstrap.js').readAsStringSync(),
        _bootstrap,
      );
    });
  });

  group('siteSizeBytes', () {
    test('sums files and ignores .git', () {
      write('index.html', '12345');
      write('main/a.js', '123');
      write('main/deep/b.js', '12');
      write('.git/objects/x', 'ignored-ignored');

      expect(siteSizeBytes(root), 10);
    });

    test('is zero for a missing directory', () {
      expect(siteSizeBytes(Directory('${root.path}/missing')), 0);
    });
  });
}
