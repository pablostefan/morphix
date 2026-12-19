import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/generator/morphix_generator.dart';

void main() {
  group('placeholderForType', () {
    test('fills the common Flutter and core types', () {
      expect(placeholderForType('Color', 'tint'), contains('Color(0x'));
      expect(placeholderForType('IconData', 'icon'), 'Icons.star');
      expect(
        placeholderForType('Widget', 'leadingIcon'),
        "Text('Leading Icon')",
      );
      expect(placeholderForType('Duration', 'd'), contains('Duration('));
      expect(placeholderForType('DateTime', 'd'), 'DateTime(2024, 1, 1)');
      expect(placeholderForType('Uri', 'u'), contains('Uri.parse'));
      expect(placeholderForType('EdgeInsets', 'p'), contains('EdgeInsets.all'));
      expect(placeholderForType('EdgeInsetsGeometry', 'p'), isNotNull);
      expect(placeholderForType('TextStyle', 's'), 'const TextStyle()');
      expect(placeholderForType('Alignment', 'a'), 'Alignment.center');
      expect(placeholderForType('Size', 's'), contains('Size('));
      expect(placeholderForType('Offset', 'o'), 'Offset.zero');
      expect(placeholderForType('Curve', 'c'), 'Curves.easeInOut');
      expect(placeholderForType('BorderRadius', 'r'), contains('Radius'));
    });

    test('builds empty collections keeping the type arguments', () {
      expect(placeholderForType('List<String>', 'x'), 'const <String>[]');
      expect(placeholderForType('Iterable<int>', 'x'), 'const <int>[]');
      expect(placeholderForType('Set<String>', 'x'), 'const <String>{}');
      expect(
        placeholderForType('Map<String, int>', 'x'),
        'const <String, int>{}',
      );
    });

    test('returns null for types it cannot invent', () {
      expect(placeholderForType('ImageProvider', 'x'), isNull);
      expect(placeholderForType('MyModel', 'x'), isNull);
      expect(placeholderForType('', 'x'), isNull);
    });
  });

  group('generator with richer constructors', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('morphix_types_test_');
      File('${tempDir.path}/pubspec.yaml').writeAsStringSync('name: ds\n');
      Directory('${tempDir.path}/lib/src/widgets').createSync(recursive: true);
    });

    tearDown(() => tempDir.deleteSync(recursive: true));

    test('checks supplied args before building stories and controls', () {
      final file = File('${tempDir.path}/lib/src/widgets/summary.dart');
      void generate(String annotation, String args) {
        file.writeAsStringSync('''
@$annotation(args: {$args})
class Summary extends StatelessWidget {
  const Summary({required this.cents, this.label, this.busy = false, super.key});
  final int cents;
  final String? label;
  final bool busy;
}
''');
        runMorphixGenerator(repoRoot: tempDir.path, widgetsDirs: const ['lib']);
      }

      for (final annotation in ['Morphix', 'MorphixPage']) {
        for (final (args, field, expected) in [
          ("'cent': 8000", 'cent', 'cents'),
          ("'cents': 'private-text'", 'cents', 'int'),
          ("'cents': 1.5", 'cents', 'int'),
          ("'cents': null", 'cents', 'int'),
          ("'label': 0", 'label', 'String'),
          ("'busy': 1", 'busy', 'bool'),
        ]) {
          expect(
            () => generate(annotation, args),
            throwsA(isA<MorphixGeneratorException>().having(
              (e) => e.message,
              'argument diagnostic',
              allOf(
                  contains('Summary'),
                  contains('summary.dart'),
                  contains(field),
                  contains(expected),
                  isNot(contains('private-text'))),
            )),
            reason: '$annotation $args',
          );
        }
        generate(annotation, "'cents': 0, 'label': '', 'busy': false");
        generate(annotation, "'cents': 8000, 'label': null");
        generate(annotation, "'cents': defaultCents, 'label': sampleLabel");
      }
    });

    test('rejects ignored or duplicate entries in literal args maps', () {
      for (final entry in [
        "'label': 'a', 'label': 'b'",
        '...defaults',
        "key: 'text'"
      ]) {
        File('${tempDir.path}/lib/src/widgets/summary.dart')
            .writeAsStringSync('''
@Morphix(args: {$entry})
class Summary extends StatelessWidget {
  const Summary({required this.label});
  final String label;
}
''');
        expect(
          () => runMorphixGenerator(
              repoRoot: tempDir.path, widgetsDirs: const ['lib']),
          throwsA(isA<MorphixGeneratorException>()),
          reason: entry,
        );
      }
    });

    test('required Flutter-typed params no longer need args', () {
      File('${tempDir.path}/lib/src/widgets/banner.dart').writeAsStringSync('''
@Morphix()
class InfoBanner extends StatelessWidget {
  const InfoBanner({
    required this.title,
    required this.color,
    required this.icon,
    required this.child,
    required this.padding,
    required this.tags,
    this.autoHide = const Duration(seconds: 3),
    this.onDismiss,
    super.key,
  });

  final String title;
  final Color color;
  final IconData icon;
  final Widget child;
  final EdgeInsets padding;
  final List<String> tags;
  final Duration autoHide;
  final VoidCallback? onDismiss;
}
''');

      final result = runMorphixGenerator(
        repoRoot: tempDir.path,
        widgetsDirs: const ['lib'],
      );
      final dart = result.catalogDartContent;
      final banner = result.components.single;
      expect(banner.stories.map((s) => s.id), contains('playground'));
      expect(
        dart,
        contains(
            "title: knobs.text('title', initial: 'Title', label: 'Title')"),
      );
      expect(dart, contains('color: const Color(0xFF6750A4)'));
      expect(dart, contains('icon: Icons.star'));
      expect(dart, contains("child: Text('Child')"));
      expect(dart, contains('padding: const EdgeInsets.all(16)'));
      expect(dart, contains('tags: const <String>[]'));
    });

    test('explicit args still win over the placeholder', () {
      File('${tempDir.path}/lib/src/widgets/dot.dart').writeAsStringSync('''
@Morphix(args: {'color': Colors.red})
class Dot extends StatelessWidget {
  const Dot({required this.color, super.key});
  final Color color;
}
''');
      final dart = runMorphixGenerator(
        repoRoot: tempDir.path,
        widgetsDirs: const ['lib'],
      ).catalogDartContent;
      expect(dart, contains('color: Colors.red'));
      expect(dart, isNot(contains('0xFF6750A4')));
    });

    test('nullable optional types are omitted, unknown required ones fail', () {
      final file = File('${tempDir.path}/lib/src/widgets/avatar.dart');
      file.writeAsStringSync('''
@Morphix()
class Avatar extends StatelessWidget {
  const Avatar({this.color, this.badge, super.key});
  final Color? color;
  final Widget? badge;
}
''');
      final dart = runMorphixGenerator(
        repoRoot: tempDir.path,
        widgetsDirs: const ['lib'],
      ).catalogDartContent;
      expect(dart, isNot(contains('color:')));

      file.writeAsStringSync('''
@Morphix()
class Photo extends StatelessWidget {
  const Photo({required this.provider, super.key});
  final ImageProvider provider;
}
''');
      expect(
        () => runMorphixGenerator(
          repoRoot: tempDir.path,
          widgetsDirs: const ['lib'],
        ),
        throwsA(
          isA<MorphixGeneratorException>().having(
            (e) => e.message,
            'message',
            contains("args: {'provider': ...}"),
          ),
        ),
      );
    });
  });
}
