import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/generator/morphix_doctor.dart';
import 'package:morphix/src/generator/morphix_generator.dart';
import 'package:morphix/src/generator/morphix_init.dart';

void main() {
  test(
    'runMorphixDoctor reports zero errors and zero warnings on healthy repo',
    () {
      final tempDir = Directory.systemTemp.createTempSync('morphix_doctor_ok_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      Directory('${tempDir.path}/lib/src/widgets').createSync(recursive: true);
      Directory(
        '${tempDir.path}/morphix_ds_catalog/web',
      ).createSync(recursive: true);

      File('${tempDir.path}/morphix_ds_catalog/pubspec.yaml').writeAsStringSync(
        '''
name: sample_catalog
version: 0.1.0
dependencies:
  flutter:
    sdk: flutter
  morphix: ^0.3.0
''',
      );
      File(
        '${tempDir.path}/morphix_ds_catalog/web/index.html',
      ).writeAsStringSync('<html><body></body></html>');

      runMorphixInit(
        rootDir: tempDir,
        catalogDir: 'morphix_ds_catalog',
        withExample: true,
      );
      runMorphixGenerator(
        packageDir: Directory('${tempDir.path}/morphix_ds_catalog'),
      );

      final report = runMorphixDoctor(rootDir: tempDir);
      expect(report.hasErrors, isFalse);
      expect(report.errorCount, 0);
      expect(report.warningCount, 0);
      expect(report.checks, hasLength(7));
      expect(
        report.checks.map((c) => c.id),
        containsAll(['previews', 'workflows']),
      );

      final json = report.toJson();
      expect(json['hasErrors'], isFalse);
      expect(json['errorCount'], 0);
      expect((json['checks'] as List).length, 7);
    },
  );

  test(
    'runMorphixDoctor flags missing config, missing web, and out-of-sync catalog with hints',
    () {
      final missingRoot = Directory.systemTemp.createTempSync(
        'morphix_doctor_empty_',
      );
      addTearDown(() => missingRoot.deleteSync(recursive: true));

      final missingReport = runMorphixDoctor(rootDir: missingRoot);
      expect(missingReport.hasErrors, isTrue);
      expect(missingReport.checks.first.id, 'config');
      expect(missingReport.checks.first.hint, contains('morphix init'));

      // Now initialize with example without running generate or creating web/
      runMorphixInit(
        rootDir: missingRoot,
        catalogDir: 'my_catalog',
        withExample: true,
      );
      File('${missingRoot.path}/my_catalog/pubspec.yaml').writeAsStringSync(
        'name: my_catalog\ndependencies:\n  flutter:\n    sdk: flutter\n',
      );

      final brokenReport = runMorphixDoctor(rootDir: missingRoot);
      expect(brokenReport.hasErrors, isTrue);

      final byId = {for (final c in brokenReport.checks) c.id: c};
      expect(byId['web_enabled']?.severity, MorphixCheckSeverity.error);
      expect(byId['web_enabled']?.hint, contains('flutter create'));
      expect(byId['registry_sync']?.severity, MorphixCheckSeverity.error);
      expect(byId['registry_sync']?.hint, contains('morphix generate'));
      expect(byId['catalog_pubspec']?.severity, MorphixCheckSeverity.warning);
    },
  );
}
