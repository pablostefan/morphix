import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_graph.dart';
import 'package:morphix/src/generator/morphix_generator.dart';

void main() {
  group('parseMorphixSource with Flutter @Preview', () {
    test('reads a top-level function with name, group and brightness', () {
      final parsed = parseMorphixSource('''
import 'package:flutter/widget_previews.dart';

@Preview(name: 'Submit', group: 'Form Controls', brightness: Brightness.dark)
Widget submitPreview() => const SubmitButton();
''');
      final t = parsed.previews.single;
      expect(t.kind, RawPreviewKind.function);
      expect(t.name, 'submitPreview');
      expect(t.previews.single.name, 'Submit');
      expect(t.previews.single.group, 'Form Controls');
      expect(t.previews.single.dark, isTrue);
    });

    test('stacked annotations become several previews', () {
      final parsed = parseMorphixSource('''
@Preview(name: 'Light', brightness: Brightness.light)
@Preview(name: 'Dark', brightness: Brightness.dark)
Widget buttonPreview() => const ButtonShowcase();
''');
      final previews = parsed.previews.single.previews;
      expect(previews.map((p) => p.name), ['Light', 'Dark']);
      expect(previews.map((p) => p.dark), [false, true]);
    });

    test('reads WidgetBuilder returns, size and custom annotations', () {
      final parsed = parseMorphixSource('''
@Preview(size: Size(300, 120))
WidgetBuilder sized() => (context) => const Placeholder();

@MyCustomPreview(name: 'Lime')
Widget custom() => const Placeholder();
''');
      expect(parsed.previews, hasLength(2));
      expect(parsed.previews.first.returnsBuilder, isTrue);
      expect(parsed.previews.first.previews.single.width, 300);
      expect(parsed.previews.first.previews.single.height, 120);
      expect(parsed.previews.last.previews.single.name, 'Lime');
    });

    test('reads constructors and static methods of a class', () {
      final parsed = parseMorphixSource('''
class Badge extends StatelessWidget {
  @Preview(name: 'Default')
  const Badge.preview({super.key});

  @Preview(name: 'Static')
  static Widget gallery() => const Placeholder();

  @Preview()
  Widget notStatic() => const Placeholder();

  @Preview()
  Badge.needsArgs(String label);
}
''');
      expect(parsed.previews.map((p) => p.kind), [
        RawPreviewKind.constructor,
        RawPreviewKind.staticMethod,
      ]);
      expect(parsed.previews.first.name, 'Badge.preview');
      expect(parsed.previews.last.owner, 'Badge');
    });

    test('skips private functions and requires no @Preview lookalikes', () {
      final parsed = parseMorphixSource('''
@Preview()
Widget _hidden() => const Placeholder();

@MorphixTheme()
ThemeData theme() => ThemeData();
''');
      expect(parsed.previews, isEmpty);
      expect(parsed.themes, hasLength(1));
    });

    test('keeps @Morphix classes working next to previews', () {
      final parsed = parseMorphixSource('''
@Morphix()
class A extends StatelessWidget {
  const A({super.key});
}

@Preview()
Widget aPreview() => const A();
''');
      expect(parsed.classes.single.className, 'A');
      expect(parsed.previews.single.name, 'aPreview');
    });
  });

  group('runMorphixGenerator with Flutter @Preview', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('morphix_preview_test_');
      File('${tempDir.path}/pubspec.yaml').writeAsStringSync('name: ds\n');
      Directory('${tempDir.path}/lib/src/widgets').createSync(recursive: true);
    });

    tearDown(() => tempDir.deleteSync(recursive: true));

    test('previews become components with one story per annotation', () {
      File('${tempDir.path}/lib/src/widgets/previews.dart').writeAsStringSync(
        '''
import 'package:flutter/widget_previews.dart';

Widget frame(Widget child) => child;

@Preview(name: 'Light', group: 'Buttons', wrapper: frame)
@Preview(name: 'Dark', brightness: Brightness.dark, size: Size(200, 80))
Widget primaryButton() => const Placeholder();

@Preview()
WidgetBuilder fromBuilder() => (context) => const Placeholder();
''',
      );
      final result = runMorphixGenerator(
        repoRoot: tempDir.path,
        widgetsDirs: const ['lib'],
      );
      final byId = {for (final c in result.components) c.id: c};
      final primary = byId['primary_button']!;
      expect(primary.category, 'Buttons');
      expect(primary.tags, contains('flutter-preview'));
      expect(primary.stories.map((s) => s.id), ['light', 'dark']);
      expect(primary.stories.last.defaultDark, isTrue);

      final dart = result.catalogDartContent;
      expect(dart, contains('_m0.frame(_m0.primaryButton())'));
      expect(
        dart,
        contains(
          'SizedBox(width: 200.0, height: 80.0, child: _m0.primaryButton())',
        ),
      );
      expect(dart, contains('_m0.fromBuilder()(context)'));
      expect(byId['from_builder']!.category, 'Flutter previews');
    });

    test('a preview id never collides with a @Morphix component', () {
      File('${tempDir.path}/lib/src/widgets/dot.dart').writeAsStringSync('''
@Morphix()
class Dot extends StatelessWidget {
  const Dot({super.key});
}

@Preview()
Widget dot() => const Dot();
''');
      final result = runMorphixGenerator(
        repoRoot: tempDir.path,
        widgetsDirs: const ['lib'],
      );
      final ids = result.components.map((c) => c.id);
      expect(ids, containsAll(['dot', 'dot_preview']));
      File('${tempDir.path}/morphix_manifest.json')
          .writeAsStringSync(result.manifestJsonContent);
      final graph = File('${tempDir.path}/$graphDirName/$graphFileName')
        ..createSync(recursive: true)
        ..writeAsStringSync(jsonEncode({
          'nodes': [
            {'id': 'package:ds/src/widgets/dot.dart#dot'},
            {'id': 'package:ds/other.dart#dot'},
          ],
        }));
      bindCatalogPreviews(graph);
      final nodes = jsonDecode(graph.readAsStringSync())['nodes'];
      expect(nodes.first['component'], 'dot_preview');
      expect(nodes.last['component'], isNull);
    });

    test('drops the Preview suffix from the component name', () {
      File('${tempDir.path}/lib/src/widgets/b.dart').writeAsStringSync('''
@Preview()
Widget bannerPreview() => const Placeholder();
''');
      final c = runMorphixGenerator(
        repoRoot: tempDir.path,
        widgetsDirs: const ['lib'],
      ).components.single;
      expect(c.id, 'banner');
      expect(c.title, 'Banner');
    });

    test('a wrapper from another file is ignored instead of breaking', () {
      File('${tempDir.path}/lib/src/widgets/p.dart').writeAsStringSync('''
@Preview(wrapper: elsewhere)
Widget p() => const Placeholder();
''');
      final dart = runMorphixGenerator(
        repoRoot: tempDir.path,
        widgetsDirs: const ['lib'],
      ).catalogDartContent;
      expect(dart, contains('_m0.p()'));
      expect(dart, isNot(contains('elsewhere')));
    });
  });
}
