import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_config.dart';
import 'package:morphix/src/generator/morphix_hidden_catalog.dart';
import 'package:morphix/src/generator/morphix_init.dart';

const _widget = '''
import 'package:flutter/material.dart';
import 'package:morphix_annotations/morphix_annotations.dart';

@Morphix(args: {'label': 'Ok'})
class MyButton extends StatelessWidget {
  const MyButton({required this.label, this.big = false, super.key});

  final String label;
  final bool big;

  @override
  Widget build(BuildContext context) => const SizedBox();
}
''';

const _themes = '''
import 'package:flutter/material.dart';
import 'package:morphix_annotations/morphix_annotations.dart';

@MorphixTheme()
ThemeData lightTheme() => ThemeData();

@MorphixTheme(dark: true)
ThemeData darkTheme() => ThemeData.dark();

@MorphixTheme(name: 'Brand')
ThemeData brandTheme() => ThemeData();
''';

void main() {
  late Directory root;

  setUp(() {
    root = Directory.systemTemp.createTempSync('morphix_hidden_test_');
    File('${root.path}/pubspec.yaml').writeAsStringSync(
      'name: my_ds\nenvironment:\n  sdk: ^3.0.0\ndependencies:\n  flutter:\n    sdk: flutter\n',
    );
    Directory('${root.path}/lib/src/widgets').createSync(recursive: true);
    File(
      '${root.path}/lib/src/widgets/my_button.dart',
    ).writeAsStringSync(_widget);
    File('${root.path}/lib/src/themes.dart').writeAsStringSync(_themes);
  });

  tearDown(() => root.deleteSync(recursive: true));

  group('materializeHiddenCatalog', () {
    test('builds the catalog inside .dart_tool without touching the repo', () {
      final catalog = materializeHiddenCatalog(
        rootDir: root.path,
        widgetsDirs: const ['lib/src'],
        title: 'My DS',
        morphixPackageRoot: Directory.current.path,
      );

      expect(catalog.dir.path, endsWith('.dart_tool/morphix/catalog'));
      expect(catalog.result.components.single.id, 'my_button');
      for (final f in const [
        'pubspec.yaml',
        'lib/main.dart',
        'lib/morphix_catalog.g.dart',
        'web/index.html',
        'web/manifest.json',
        'web/morphix_manifest.json',
      ]) {
        expect(File('${catalog.dir.path}/$f').existsSync(), isTrue, reason: f);
      }

      final pubspec = File(
        '${catalog.dir.path}/pubspec.yaml',
      ).readAsStringSync();
      expect(pubspec, contains('my_ds'));
      expect(pubspec, contains('morphix_annotations'));

      final main = File('${catalog.dir.path}/lib/main.dart').readAsStringSync();
      expect(main, contains('My DS'));
      expect(main, contains('lightTheme()'));
      expect(main, contains('darkTheme()'));
      expect(main, contains('Brand'));
      // unnamed themes lead the brand list so they are the default brand
      expect(
        main.indexOf("id: 'default'"),
        lessThan(main.indexOf("id: 'brand'")),
      );

      // Nothing generated in the team's own tree.
      expect(
        File('${root.path}/lib/morphix_catalog.g.dart').existsSync(),
        isFalse,
      );
      expect(Directory('${root.path}/web').existsSync(), isFalse);
    });

    test('is rebuilt from scratch on every run', () {
      materializeHiddenCatalog(
        rootDir: root.path,
        widgetsDirs: const ['lib/src'],
        morphixPackageRoot: Directory.current.path,
      );
      File(
        '${hiddenCatalogPath(root.path)}/lib/stale.dart',
      ).writeAsStringSync('// stale');
      materializeHiddenCatalog(
        rootDir: root.path,
        widgetsDirs: const ['lib/src'],
        morphixPackageRoot: Directory.current.path,
      );
      expect(
        File('${hiddenCatalogPath(root.path)}/lib/stale.dart').existsSync(),
        isFalse,
      );
    });

    test('fails clearly when no widget is annotated', () {
      File(
        '${root.path}/lib/src/widgets/my_button.dart',
      ).writeAsStringSync('class Plain {}');
      expect(
        () => materializeHiddenCatalog(
          rootDir: root.path,
          widgetsDirs: const ['lib/src/widgets'],
          morphixPackageRoot: Directory.current.path,
        ),
        throwsA(predicate((e) => e.toString().contains('Nenhum componente'))),
      );
    });
  });

  group('config', () {
    test('without catalog_dir the catalog is hidden', () {
      final config = MorphixCiConfig.fromYaml(
        'package_dir: packages/ds\nwidgets_dirs:\n  - packages/ds/lib\n',
        rootDir: root.path,
      );
      expect(config.hiddenCatalog, isTrue);
      expect(config.catalogPath, endsWith('.dart_tool/morphix/catalog'));
      expect(config.commandDir, endsWith('packages/ds'));
    });

    test('catalog_dir keeps the legacy committed catalog', () {
      final config = MorphixCiConfig.fromYaml(
        'catalog_dir: app\n',
        rootDir: root.path,
      );
      expect(config.hiddenCatalog, isFalse);
      expect(config.catalogPath, endsWith('/app'));
    });
  });

  group('init', () {
    test('defaults to hidden catalog with the package detected', () {
      Directory('${root.path}/lib').deleteSync(recursive: true);
      Directory(
        '${root.path}/packages/ds/lib/src/widgets',
      ).createSync(recursive: true);
      final result = runMorphixInit(
        rootDir: root,
        ci: MorphixInitCi.none,
        withExample: true,
      );
      final yaml = File('${root.path}/morphix.yaml').readAsStringSync();
      expect(yaml, isNot(contains('catalog_dir')));
      expect(result.catalogDir, isEmpty);
      expect(yaml, contains('package_dir: packages/ds'));
      expect(
        File(
          '${root.path}/packages/ds/lib/src/widgets/sample_button.dart',
        ).existsSync(),
        isTrue,
      );
    });

    test('--catalog-dir opts into the legacy catalog', () {
      runMorphixInit(
        rootDir: root,
        catalogDir: 'catalog_app',
        ci: MorphixInitCi.none,
      );
      expect(
        File('${root.path}/morphix.yaml').readAsStringSync(),
        contains('catalog_dir: catalog_app'),
      );
    });
  });
}
