import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/generator/morphix_generator.dart';

void main() {
  group('morphix_generator', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('morphix_gen_test_');
      Directory('${tempDir.path}/lib/src').createSync(recursive: true);
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test(
      'parses multi-story functions, knobs builders, 0-arg functions, widget classes, and figmaUrl',
      () {
        File('${tempDir.path}/lib/src/button_preview.dart').writeAsStringSync('''
import 'package:flutter/material.dart';
import 'package:morphix/morphix.dart';

// @MorphixPreview(id: 'ignored_comment')

@MorphixPreview(
  id: 'ds_button',
  title: 'DS Button',
  description: 'Action button',
  category: 'Actions',
  story: 'Primary',
  figmaUrl: 'https://www.figma.com/design/abc/DS-Button',
  sourcePaths: ['ds/lib/ds_button.dart'],
  tags: ['cta', 'action'],
)
Widget dsButtonPrimary(BuildContext context) => const SizedBox();

@MorphixPreview(
  id: 'ds_button',
  story: 'Disabled',
  defaultDark: true,
)
Widget dsButtonDisabled() => const SizedBox();

@MorphixPreview(
  id: 'ds_button',
  story: 'Playground',
)
Widget dsButtonPlayground(BuildContext context, MorphixKnobs knobs) => const SizedBox();

@MorphixPreview(
  title: 'Custom Card',
  category: 'Layout',
  story: 'Default',
)
class CustomCardPreview extends StatelessWidget {
  const CustomCardPreview({super.key});
  @override
  Widget build(BuildContext context) => const SizedBox();
}
''');

        final firstRun = runMorphixGenerator(packageDir: tempDir);
        expect(firstRun.components.length, 2);
        expect(firstRun.catalogOutOfSync, isTrue);
        expect(firstRun.manifestOutOfSync, isTrue);

        final customCard = firstRun.components[0];
        expect(customCard.id, 'custom_card');
        expect(customCard.title, 'Custom Card');
        expect(
          customCard.stories.single.targetKind,
          MorphixTargetKind.widgetClass,
        );

        final dsButton = firstRun.components[1];
        expect(dsButton.id, 'ds_button');
        expect(dsButton.title, 'DS Button');
        expect(dsButton.category, 'Actions');
        expect(dsButton.figmaUrl, 'https://www.figma.com/design/abc/DS-Button');
        expect(dsButton.tags, ['action', 'cta']);
        expect(dsButton.sourcePaths, ['ds/lib/ds_button.dart']);
        expect(
          dsButton.stories.map((s) => s.id),
          ['primary', 'disabled', 'playground'],
        );
        expect(
          dsButton.stories[0].targetKind,
          MorphixTargetKind.functionWithContext,
        );
        expect(
          dsButton.stories[1].targetKind,
          MorphixTargetKind.functionNoArgs,
        );
        expect(dsButton.stories[1].defaultDark, isTrue);
        expect(
          dsButton.stories[2].targetKind,
          MorphixTargetKind.functionWithKnobs,
        );

        final generatedDart = File('${tempDir.path}/lib/morphix_catalog.g.dart')
            .readAsStringSync();
        expect(generatedDart, contains('morphixGeneratedComponents'));
        expect(
          generatedDart,
          contains("figmaUrl: 'https://www.figma.com/design/abc/DS-Button'"),
        );
        expect(
          generatedDart,
          contains('(context) => _m0.dsButtonPrimary(context)'),
        );
        expect(generatedDart, contains('(_) => _m0.dsButtonDisabled()'));
        expect(
          generatedDart,
          contains(
            'knobsBuilder: (context, knobs) => _m0.dsButtonPlayground(context, knobs)',
          ),
        );
        expect(generatedDart, contains('(_) => _m0.CustomCardPreview()'));

        final manifest = jsonDecode(
          File('${tempDir.path}/web/morphix_manifest.json').readAsStringSync(),
        ) as Map<String, dynamic>;
        expect(manifest['schemaVersion'], 1);
        final componentsJson = manifest['components'] as List<dynamic>;
        expect(componentsJson.length, 2);
        final buttonJson = componentsJson[1] as Map<String, dynamic>;
        expect(
          buttonJson['figmaUrl'],
          'https://www.figma.com/design/abc/DS-Button',
        );

        // Re-running with checkOnly should now report fully in sync.
        final checkRun = runMorphixGenerator(
          packageDir: tempDir,
          checkOnly: true,
        );
        expect(checkRun.isInSync, isTrue);

        // Mutating manifest triggers out-of-sync detection.
        File('${tempDir.path}/web/morphix_manifest.json').writeAsStringSync('{}');
        final staleCheck = runMorphixGenerator(
          packageDir: tempDir,
          checkOnly: true,
        );
        expect(staleCheck.isInSync, isFalse);
        expect(staleCheck.manifestOutOfSync, isTrue);
        expect(staleCheck.catalogOutOfSync, isFalse);
      },
    );

    test('throws on duplicate component + story IDs', () {
      File('${tempDir.path}/lib/src/dup.dart').writeAsStringSync('''
@MorphixPreview(id: 'ds_badge', story: 'Neutral')
Widget badgeOne() => const SizedBox();

@MorphixPreview(id: 'ds_badge', story: 'Neutral')
Widget badgeTwo() => const SizedBox();
''');

      expect(
        () => runMorphixGenerator(packageDir: tempDir),
        throwsA(isA<MorphixGeneratorException>()),
      );
    });

    test('throws on private preview target', () {
      File('${tempDir.path}/lib/src/priv.dart').writeAsStringSync('''
@MorphixPreview(id: 'priv')
Widget _hiddenPreview() => const SizedBox();
''');

      expect(
        () => runMorphixGenerator(packageDir: tempDir),
        throwsA(isA<MorphixGeneratorException>()),
      );
    });
  });
}
