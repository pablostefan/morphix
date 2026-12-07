import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/generator/morphix_generator.dart';
import 'package:morphix/src/generator/morphix_init.dart';

void main() {
  test(
    'runMorphixInit auto-detecta widgets_dirs e cria o workflow da Action',
    () {
      final tempDir = Directory.systemTemp.createTempSync('morphix_init_test_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      Directory(
        '${tempDir.path}/packages/design_system/lib/src/widgets',
      ).createSync(recursive: true);

      final result = runMorphixInit(
        rootDir: tempDir,
        catalogDir: 'catalog_app',
        defaultBranch: 'develop',
        workflowRef: 'v1',
      );

      expect(
        result.detectedWidgetsDirs,
        contains('packages/design_system/lib/src/widgets'),
      );
      expect(
        result.createdFiles,
        containsAll(['morphix.yaml', '.github/workflows/morphix.yml']),
      );

      final yaml = File('${tempDir.path}/morphix.yaml').readAsStringSync();
      expect(yaml, contains('catalog_dir: catalog_app'));
      expect(yaml, contains('default_branch: develop'));
      expect(yaml, contains('- packages/design_system/lib/src/widgets'));
      expect(yaml, contains('diff:'));
      expect(yaml, contains('- light'));
      expect(yaml, contains('- dark'));
      expect(yaml, contains('approval_label: morphix-approved'));

      final workflow = File(
        '${tempDir.path}/.github/workflows/morphix.yml',
      ).readAsStringSync();
      expect(result.ci, MorphixInitCi.github);
      expect(yaml, contains('target: gh-pages'));
      expect(workflow, contains('uses: pablostefan/morphix@v1'));
      expect(workflow, contains('fetch-depth: 0'));
      expect(workflow, contains('labeled'));
      expect(
        workflow,
        contains("startsWith(github.event.comment.body, '/morphix')"),
      );
      expect(workflow, isNot(contains('reusable-')));
      expect(workflow, contains('checks: write'));
      expect(workflow, contains('issues: write'));
      expect(workflow, contains('closed'));
    },
  );

  test(
    'runMorphixInit --with-example gera catalogo valido para runMorphixGenerator e respeita idempotencia',
    () {
      final tempDir = Directory.systemTemp.createTempSync('morphix_init_ex_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final first = runMorphixInit(
        rootDir: tempDir,
        catalogDir: 'my_catalog',
        withExample: true,
      );

      expect(
        first.createdFiles,
        containsAll([
          'morphix.yaml',
          '.github/workflows/morphix.yml',
          'my_catalog/lib/main.dart',
          'my_catalog/lib/src/widgets/sample_button.dart',
        ]),
      );

      final catalogDir = Directory('${tempDir.path}/my_catalog');
      final generated = runMorphixGenerator(packageDir: catalogDir);
      expect(generated.components, hasLength(1));
      expect(generated.components.first.id, 'sample_button');
      expect(
        generated.components.first.stories.map((s) => s.id),
        equals(['default', 'outlined', 'disabled', 'playground']),
      );

      final catalogFile = File('${catalogDir.path}/lib/morphix_catalog.g.dart');
      final mainFile = File('${catalogDir.path}/lib/main.dart');
      expect(catalogFile.existsSync(), isTrue);
      expect(
        mainFile.readAsStringSync(),
        contains('morphixGeneratedComponents'),
      );

      final second = runMorphixInit(
        rootDir: tempDir,
        catalogDir: 'my_catalog',
        withExample: true,
        force: false,
      );
      expect(second.createdFiles, isEmpty);
      expect(second.skippedFiles, hasLength(4));

      final forced = runMorphixInit(
        rootDir: tempDir,
        catalogDir: 'my_catalog',
        withExample: true,
        force: true,
      );
      expect(forced.createdFiles, hasLength(4));
    },
  );

  test('runMorphixInit escreve pipeline do Azure e include do GitLab', () {
    final azureDir = Directory.systemTemp.createTempSync('morphix_init_az_');
    addTearDown(() => azureDir.deleteSync(recursive: true));
    File('${azureDir.path}/azure-pipelines.yml').writeAsStringSync('steps: []');

    final azure = runMorphixInit(rootDir: azureDir);
    expect(azure.ci, MorphixInitCi.azure);
    expect(azure.createdFiles, contains('azure-pipelines-morphix.yml'));
    expect(
      File('${azureDir.path}/azure-pipelines-morphix.yml').readAsStringSync(),
      contains('templates/azure-pipelines/morphix.yml@morphix'),
    );
    expect(
      File('${azureDir.path}/morphix.yaml').readAsStringSync(),
      contains('target: artifact'),
    );

    final gitlabDir = Directory.systemTemp.createTempSync('morphix_init_gl_');
    addTearDown(() => gitlabDir.deleteSync(recursive: true));
    File('${gitlabDir.path}/.gitlab-ci.yml').writeAsStringSync('stages: []');

    final gitlab = runMorphixInit(rootDir: gitlabDir);
    expect(gitlab.ci, MorphixInitCi.gitlab);
    expect(gitlab.createdFiles, isNot(contains('.gitlab-ci.yml')));
    expect(gitlab.notes.first, contains('morphix.gitlab-ci.yml'));
  });
}
