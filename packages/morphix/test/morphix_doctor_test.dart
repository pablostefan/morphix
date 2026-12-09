import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/generator/morphix_doctor.dart';
import 'package:morphix/src/generator/morphix_init.dart';

void main() {
  test(
    'runMorphixDoctor reports zero errors and zero warnings on healthy repo',
    () {
      final tempDir = Directory.systemTemp.createTempSync('morphix_doctor_ok_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      Directory('${tempDir.path}/lib/src/widgets').createSync(recursive: true);
      File('${tempDir.path}/pubspec.yaml').writeAsStringSync('''
name: sample_ds
dev_dependencies:
  morphix: ^0.5.0
  morphix_annotations: ^0.5.0
''');

      runMorphixInit(
        rootDir: tempDir,
        ci: MorphixInitCi.github,
        withExample: true,
      );

      final report = runMorphixDoctor(
        rootDir: tempDir,
        morphixPackageRoot: Directory.current.path,
      );
      expect(
        report.checks.where((c) => c.severity != MorphixCheckSeverity.ok),
        isEmpty,
      );
      expect(report.hasErrors, isFalse);
      expect(report.checks.map((c) => c.id), [
        'config',
        'previews',
        'widgets_dirs',
        'catalog_package',
        'registry_sync',
        'workflows',
      ]);

      final json = report.toJson();
      expect(json['hasErrors'], isFalse);
      expect(json['errorCount'], 0);
      expect((json['checks'] as List).length, 6);
    },
  );

  test(
    'runMorphixDoctor flags missing config, dependencies and annotations',
    () {
      final root = Directory.systemTemp.createTempSync('morphix_doctor_empty_');
      addTearDown(() => root.deleteSync(recursive: true));

      final missingReport = runMorphixDoctor(rootDir: root);
      expect(missingReport.hasErrors, isTrue);
      expect(missingReport.checks.first.id, 'config');
      expect(missingReport.checks.first.hint, contains('morphix init'));

      Directory('${root.path}/lib/src/widgets').createSync(recursive: true);
      File('${root.path}/pubspec.yaml').writeAsStringSync(
        'name: broken_ds\ndev_dependencies:\n  morphix: any\n',
      );
      runMorphixInit(rootDir: root, ci: MorphixInitCi.none);

      final report = runMorphixDoctor(rootDir: root);
      expect(report.hasErrors, isTrue);
      final byId = {for (final c in report.checks) c.id: c};
      expect(byId['catalog_package']?.severity, MorphixCheckSeverity.error);
      expect(byId['catalog_package']?.detail, contains('morphix_annotations'));
      expect(byId['registry_sync']?.severity, MorphixCheckSeverity.error);
      expect(byId['registry_sync']?.detail, contains('@Morphix'));
    },
  );

  test('runMorphixDoctor reports an invalid morphix.yaml value', () {
    final root = Directory.systemTemp.createTempSync('morphix_doctor_bad_');
    addTearDown(() => root.deleteSync(recursive: true));
    File(
      '${root.path}/morphix.yaml',
    ).writeAsStringSync('previews:\n  target: s3\n');

    final report = runMorphixDoctor(rootDir: root);
    expect(report.checks.single.id, 'config');
    expect(report.checks.single.severity, MorphixCheckSeverity.error);
    expect(report.checks.single.detail, contains('MX-102'));
  });

  group('axes check', () {
    MorphixDoctorReport doctorFor(String yaml) {
      final root = Directory.systemTemp.createTempSync('morphix_doctor_axes_');
      addTearDown(() => root.deleteSync(recursive: true));
      File('${root.path}/morphix.yaml').writeAsStringSync(yaml);
      return runMorphixDoctor(rootDir: root);
    }

    test('is ok when no axis block is present', () {
      final report = doctorFor('title: X\n');
      expect(report.checks.map((c) => c.id), isNot(contains('axes')));
    });

    test('warns when an axis is enabled', () {
      final report = doctorFor('figma:\n  enabled: true\n');
      final axes = report.checks.firstWhere((c) => c.id == 'axes');
      expect(axes.severity, MorphixCheckSeverity.warning);
      expect(axes.detail, 'graph: desligado, ai: desligado, figma: ligado');
    });

    test('reports MX-102 for an invalid enabled value', () {
      final report = doctorFor('graph:\n  enabled: maybe\n');
      expect(report.checks.single.id, 'config');
      expect(report.checks.single.severity, MorphixCheckSeverity.error);
      expect(report.checks.single.detail, contains('MX-102'));
    });
  });

  group('diff_scope check', () {
    MorphixDoctorReport doctorFor(String yaml) {
      final root = Directory.systemTemp.createTempSync('morphix_doctor_scope_');
      addTearDown(() => root.deleteSync(recursive: true));
      File('${root.path}/morphix.yaml').writeAsStringSync(yaml);
      return runMorphixDoctor(rootDir: root);
    }

    test('warns when scope is affected and the graph is off', () {
      final report = doctorFor('diff:\n  scope: affected\n');
      final check = report.checks.firstWhere((c) => c.id == 'diff_scope');
      expect(check.severity, MorphixCheckSeverity.warning);
      expect(check.detail, contains('scope affected sem grafo'));
      expect(check.detail, contains('MX-803'));
      expect(check.hint, contains('graph.enabled: true'));
    });

    test(
      'does not warn when the graph is on, and names affected_on_global',
      () {
        final report = doctorFor(
          'diff:\n  scope: affected\n  affected_on_global: readers\n'
          'graph:\n  enabled: true\n',
        );
        expect(report.checks.map((c) => c.id), isNot(contains('diff_scope')));
        final axes = report.checks.firstWhere((c) => c.id == 'axes');
        expect(axes.detail, contains('affected_on_global: readers'));
      },
    );

    test('does not warn with scope auto', () {
      final report = doctorFor('diff:\n  scope: auto\n');
      expect(report.checks.map((c) => c.id), isNot(contains('diff_scope')));
      final withGraph = doctorFor('graph:\n  enabled: true\n');
      final axes = withGraph.checks.firstWhere((c) => c.id == 'axes');
      expect(axes.detail, isNot(contains('affected_on_global')));
    });
  });
}
