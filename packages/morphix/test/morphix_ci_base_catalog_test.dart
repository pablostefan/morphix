import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_build.dart';
import 'package:morphix/src/ci/ci_config.dart';

const _baseWidget = '''
import 'package:flutter/material.dart';
import 'package:morphix_annotations/morphix_annotations.dart';

@Morphix(args: {'label': 'Base'})
class BaseButton extends StatelessWidget {
  const BaseButton({required this.label, super.key});

  final String label;

  @override
  Widget build(BuildContext context) => const SizedBox();
}
''';

void main() {
  test('builds the Base catalog with the Base checkout configuration', () {
    final head = Directory.systemTemp.createTempSync('morphix_head_');
    final base = Directory.systemTemp.createTempSync('morphix_base_');
    addTearDown(() {
      head.deleteSync(recursive: true);
      base.deleteSync(recursive: true);
    });

    File('${base.path}/morphix.yaml').writeAsStringSync('''
title: Historical Base Catalog
package_dir: morphix_design_system
widgets_dirs:
  - morphix_design_system/lib
''');
    Directory('${base.path}/morphix_design_system').createSync();
    File('${base.path}/morphix_design_system/pubspec.yaml').writeAsStringSync(
      'name: morphix_design_system\n'
      'environment:\n  sdk: ^3.0.0\n'
      'dependencies:\n  flutter:\n    sdk: flutter\n',
    );
    final widgets = Directory(
      '${base.path}/morphix_design_system/lib',
    )..createSync(recursive: true);
    File('${widgets.path}/base_button.dart').writeAsStringSync(_baseWidget);
    final morphixPackage = Directory(
      '${base.path}/packages/morphix',
    )..createSync(recursive: true);
    File('${morphixPackage.path}/pubspec.yaml').writeAsStringSync(
      'name: morphix\nenvironment:\n  sdk: ^3.0.0\n',
    );

    final headConfig = MorphixCiConfig.fromYaml(
      'title: Head Catalog\n'
      'package_dir: playground\n'
      'widgets_dirs:\n  - playground/lib\n',
      rootDir: head.path,
    );

    final baseConfig = catalogConfigForRoot(headConfig, base.path);
    expect(baseConfig.title, 'Historical Base Catalog');
    expect(baseConfig.packageDir, 'morphix_design_system');
    expect(baseConfig.widgetsDirs, ['morphix_design_system/lib']);

    final catalogPath = prepareCatalog(headConfig, rootDir: base.path);
    final main = File('$catalogPath/lib/main.dart').readAsStringSync();
    expect(main, contains('Historical Base Catalog'));
    final catalog = File(
      '$catalogPath/lib/morphix_catalog.g.dart',
    ).readAsStringSync();
    expect(catalog, contains('BaseButton'));
  });
}
