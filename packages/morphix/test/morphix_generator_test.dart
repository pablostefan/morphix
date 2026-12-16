import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/generator/morphix_generator.dart';

const _buttonSource = '''
import 'package:flutter/material.dart';
import 'package:morphix/morphix.dart';

enum DsButtonVariant { primary, secondary, danger }

/// Botao de acao principal do [DsButton] design system.
@Morphix(
  args: {'label': 'Continuar'},
  tags: ['cta', 'button'],
  figmaUrl: 'https://www.figma.com/design/abc/DS-Button',
  figmaName: 'Button / Primary',
)
class DsButton extends StatelessWidget {
  const DsButton({
    required this.label,
    required this.onPressed,
    this.variant = DsButtonVariant.primary,
    this.isLoading = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final DsButtonVariant variant;
  final bool isLoading;

  @override
  Widget build(BuildContext context) => const SizedBox();
}
''';

void main() {
  group('runMorphixGenerator', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('morphix_gen_test_');
      File('${tempDir.path}/pubspec.yaml').writeAsStringSync('name: ds\n');
      Directory(
        '${tempDir.path}/lib/src/widgets/actions',
      ).createSync(recursive: true);
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    for (final partOf in ["'ds_button.dart'", 'button_library']) {
      test('imports enum through its owning library: $partOf', () {
        final dir = '${tempDir.path}/lib/src/widgets/actions';
        File('$dir/ds_button.dart').writeAsStringSync('''
library button_library;
part 'ds_button_variant.dart';
@Morphix()
class DsButton extends StatelessWidget {
  const DsButton({this.variant = DsButtonVariant.primary});
  final DsButtonVariant variant;
}
''');
        File('$dir/ds_button_variant.dart').writeAsStringSync('''
part of $partOf;
enum DsButtonVariant { primary, secondary }
''');
        final result = runMorphixGenerator(
          repoRoot: tempDir.path,
          widgetsDirs: const ['lib'],
        );
        expect(
            result.catalogDartContent,
            isNot(contains(
                "import 'package:ds/src/widgets/actions/ds_button_variant.dart'")));
        expect(result.catalogDartContent,
            contains("knobs.options<_m0.DsButtonVariant>"));
        final manifest = jsonDecode(result.manifestJsonContent) as Map;
        final component = (manifest['components'] as List).single as Map;
        expect(component['className'], 'DsButton');
        expect(component.containsKey('figmaName'), isFalse);
        expect(result.components.single.stories.map((s) => s.id),
            containsAll(['primary', 'secondary', 'playground']));
      });
    }

    test('reports an unresolved named part rather than importing it', () {
      final dir = '${tempDir.path}/lib/src/widgets/actions';
      File('$dir/ds_button.dart').writeAsStringSync('''
@Morphix()
class DsButton extends StatelessWidget {
  const DsButton({this.variant = DsButtonVariant.primary});
  final DsButtonVariant variant;
}
''');
      File('$dir/variant.dart').writeAsStringSync('''
part of unknown_library;
enum DsButtonVariant { primary, secondary }
''');
      expect(
        () => runMorphixGenerator(repoRoot: tempDir.path, widgetsDirs: ['lib']),
        throwsA(isA<MorphixGeneratorException>().having(
          (e) => e.message,
          'message',
          contains('biblioteca proprietaria'),
        )),
      );
    });

    test('generates stories and playground from the constructor', () {
      File(
        '${tempDir.path}/lib/src/widgets/actions/ds_button.dart',
      ).writeAsStringSync(_buttonSource);

      final result = runMorphixGenerator(
        repoRoot: tempDir.path,
        widgetsDirs: const ['lib'],
      );
      expect(result.components, hasLength(1));

      final button = result.components.single;
      expect(button.id, 'ds_button');
      expect(button.title, 'Ds Button');
      expect(
        button.description,
        'Botao de acao principal do DsButton design system.',
      );
      expect(button.category, 'Actions');
      expect(button.tags, ['button', 'cta']);
      expect(button.figmaUrl, 'https://www.figma.com/design/abc/DS-Button');
      expect(button.sourcePaths, ['lib/src/widgets/actions/ds_button.dart']);
      expect(button.stories.map((s) => s.id), [
        'primary',
        'secondary',
        'danger',
        'loading',
        'disabled',
        'playground',
      ]);

      final dart = result.catalogDartContent;
      expect(
        dart,
        contains(
          "import 'package:ds/src/widgets/actions/ds_button.dart' as _m0;",
        ),
      );
      expect(
        dart,
        contains(
          "knobs.options<_m0.DsButtonVariant>('variant', initial: "
          "_m0.DsButtonVariant.secondary, options: _m0.DsButtonVariant.values",
        ),
      );
      expect(dart, contains("knobs.text('label', initial: 'Continuar'"));
      expect(dart, contains('knobs.options<_m0.DsButtonVariant>'));
      expect(dart, contains("knobs.boolean('onPressed', initial: true"));
      expect(dart, contains("knobs.boolean('isLoading', initial: true"));
      expect(dart, isNot(contains('key:')));

      final manifest =
          jsonDecode(result.manifestJsonContent) as Map<String, dynamic>;
      final component =
          (manifest['components'] as List).single as Map<String, dynamic>;
      expect(component['previewFiles'], isEmpty);
      expect(component['className'], 'DsButton');
      expect(component['figmaName'], 'Button / Primary');
      expect(component['importUri'],
          'package:ds/src/widgets/actions/ds_button.dart');
      expect((component['stories'] as List), hasLength(6));

      final second = runMorphixGenerator(
        repoRoot: tempDir.path,
        widgetsDirs: const ['lib'],
      );
      expect(second.catalogDartContent, dart);
      expect(second.manifestJsonContent, result.manifestJsonContent);
    });

    test('publishes public tokens from token sources only', () {
      final tokenDir = Directory('${tempDir.path}/lib/src/tokens')
        ..createSync(recursive: true);
      File('${tokenDir.path}/spacing.dart').writeAsStringSync("""
abstract final class DsSpacing {
  static const double md = 16;
  static const double _hidden = 42;
}
""");
      File('${tempDir.path}/lib/private.dart').writeAsStringSync("""
abstract final class OtherSpacing {
  static const double secret = 999;
}
""");
      final result =
          runMorphixGenerator(repoRoot: tempDir.path, widgetsDirs: ['lib']);
      final manifest = jsonDecode(result.manifestJsonContent) as Map;
      expect(manifest['tokens'], [
        {'ref': 'DsSpacing.md', 'category': 'spacing', 'value': '16'},
      ]);
    });

    test('suggests page annotations for page-like widgets without viewport',
        () {
      File('${tempDir.path}/lib/order_history_page.dart').writeAsStringSync('''
@Morphix()
class OrderHistoryPage extends StatelessWidget {
  const OrderHistoryPage({super.key});
  Widget build(BuildContext context) => const Scaffold();
}
''');
      File('${tempDir.path}/lib/signup_flow.dart').writeAsStringSync('''
@Morphix()
class SignupFlow extends StatefulWidget {
  const SignupFlow({super.key});
  State<SignupFlow> createState() => _SignupFlowState();
}

class _SignupFlowState extends State<SignupFlow> {
  Widget build(BuildContext context) {
    return Scaffold(body: const SizedBox());
  }
}
''');
      File('${tempDir.path}/lib/checkout_screen.dart').writeAsStringSync('''
@Morphix()
class CheckoutScreen extends StatelessWidget {
  const CheckoutScreen({super.key});
  Widget build(BuildContext context) => Scaffold(body: const SizedBox());
}
''');
      File('${tempDir.path}/lib/not_a_page.dart').writeAsStringSync('''
@Morphix()
class NotARealPage extends StatelessWidget {
  const NotARealPage({super.key});
  Widget build(BuildContext context) => const SizedBox();
}
''');
      File('${tempDir.path}/lib/explicit_page.dart').writeAsStringSync('''
@MorphixPage()
class ExplicitPage extends StatelessWidget {
  const ExplicitPage({super.key});
}
''');
      File('${tempDir.path}/lib/viewport_page.dart').writeAsStringSync('''
@Morphix(viewport: 'phone')
class ViewportPage extends StatelessWidget {
  const ViewportPage({super.key});
}
''');

      final result = runMorphixGenerator(
        repoRoot: tempDir.path,
        widgetsDirs: const ['lib'],
      );

      expect(
        result.pageSuggestions.map((suggestion) => suggestion.className),
        ['CheckoutScreen', 'OrderHistoryPage', 'SignupFlow'],
      );
      expect(
        result.pageSuggestions.map((suggestion) => suggestion.file),
        [
          'lib/checkout_screen.dart',
          'lib/order_history_page.dart',
          'lib/signup_flow.dart',
        ],
      );
    });

    test('adds @Story functions and records their files', () {
      File(
        '${tempDir.path}/lib/src/widgets/actions/ds_button.dart',
      ).writeAsStringSync(_buttonSource);
      Directory('${tempDir.path}/lib/src/stories').createSync();
      File(
        '${tempDir.path}/lib/src/stories/ds_button_stories.dart',
      ).writeAsStringSync('''
import 'package:flutter/material.dart';
import 'package:morphix/morphix.dart';

// @Story(DsButton) inside a comment is ignored.

@Story(DsButton, name: 'Texto longo')
Widget dsButtonLongLabel(BuildContext context) => const SizedBox();

@Story(DsButton, defaultDark: true)
Widget dsButtonOnCard() => const SizedBox();

@Story(DsButton)
Widget dsButtonCustomKnobs(BuildContext context, MorphixKnobs knobs) =>
    const SizedBox();
''');

      final result = runMorphixGenerator(
        repoRoot: tempDir.path,
        widgetsDirs: const ['lib'],
      );
      final button = result.components.single;
      expect(button.stories.map((s) => s.name), [
        'Primary',
        'Secondary',
        'Danger',
        'Loading',
        'Disabled',
        'Texto longo',
        'On Card',
        'Custom Knobs',
        'Playground',
      ]);
      expect(button.stories[6].defaultDark, isTrue);
      expect(button.previewFiles, ['lib/src/stories/ds_button_stories.dart']);
      expect(
        result.catalogDartContent,
        contains('builder: (context) => _m0.dsButtonLongLabel(context)'),
      );
      expect(
        result.catalogDartContent,
        contains('builder: (context) => _m0.dsButtonOnCard()'),
      );
      expect(
        result.catalogDartContent,
        contains(
          'knobsBuilder: (context, knobs) => _m0.dsButtonCustomKnobs(context, knobs)',
        ),
      );
      expect(button.stories[6].kind, 'example');
      expect(button.stories.first.kind, 'variant');
      expect(button.stories.last.kind, 'playground');
    });

    test('keeps configured callbacks as the initial generated variant value',
        () {
      File('${tempDir.path}/lib/src/widgets/callback_button.dart')
          .writeAsStringSync('''
@Morphix()
class CallbackButton extends StatelessWidget {
  const CallbackButton({this.onPressed = configuredCallback});
  final VoidCallback? onPressed;
}

void configuredCallback() {}
''');

      final result = runMorphixGenerator(
        repoRoot: tempDir.path,
        widgetsDirs: const ['lib'],
      );
      expect(
        result.catalogDartContent,
        contains("knobs.boolean('onPressed', initial: true"),
      );
      expect(
        result.catalogDartContent,
        contains('? configuredCallback : null'),
      );
      expect(
        result.catalogDartContent,
        contains("knobs.boolean('onPressed', initial: false"),
      );
      expect(result.catalogDartContent, contains('? () {} : null'));
    });

    test('respects auto: false, playground: false and overrides', () {
      File('${tempDir.path}/lib/src/widgets/card.dart').writeAsStringSync('''
@Morphix(
  id: 'info_card',
  title: 'Info Card',
  description: 'Card de informacao.',
  category: 'Layout',
  auto: false,
  playground: false,
)
class InfoCard extends StatelessWidget {
  const InfoCard({super.key});
}

@Story(InfoCard)
Widget infoCardDefault() => const SizedBox();
''');

      final card = runMorphixGenerator(
        repoRoot: tempDir.path,
        widgetsDirs: const ['lib'],
      ).components.single;
      expect(card.id, 'info_card');
      expect(card.title, 'Info Card');
      expect(card.description, 'Card de informacao.');
      expect(card.category, 'Layout');
      expect(card.stories.map((s) => s.id), ['default']);
    });

    test('skipStories drops the named generated stories', () {
      File(
        '${tempDir.path}/lib/src/widgets/actions/ds_button.dart',
      ).writeAsStringSync(
        _buttonSource.replaceFirst(
          "args: {'label': 'Continuar'},",
          "args: {'label': 'Continuar'}, skipStories: ['Disabled', 'Danger'],",
        ),
      );
      final ids = runMorphixGenerator(
        repoRoot: tempDir.path,
        widgetsDirs: const ['lib'],
      ).components.single.stories.map((s) => s.id);
      expect(ids, isNot(contains('disabled')));
      expect(ids, isNot(contains('danger')));
      expect(ids, contains('primary'));
    });

    test('fills required params it understands and limits bool stories', () {
      File('${tempDir.path}/lib/src/widgets/chip.dart').writeAsStringSync('''
enum Size { small, large }

@Morphix(maxBoolStories: 2)
class Chip2 extends StatelessWidget {
  const Chip2(this.text, {
    required this.count,
    required this.size,
    required this.onChanged,
    this.dense = false,
    this.selected = false,
    this.outlined = false,
    this.opacity = 0.5,
    this.tooltip,
    super.key,

  });

  final String text;
  final int count;
  final Size size;
  final ValueChanged<bool> onChanged;
  final bool dense;
  final bool selected;
  final bool outlined;
  final double opacity;
  final String? tooltip;
}
''');

      final result = runMorphixGenerator(
        repoRoot: tempDir.path,
        widgetsDirs: const ['lib'],
      );
      final chip = result.components.single;
      expect(chip.category, 'General');
      expect(chip.stories.map((s) => s.id), [
        'small',
        'large',
        'dense',
        'selected',
        'playground',
      ]);
      final dart = result.catalogDartContent;
      expect(
        dart,
        contains(
          "knobs.options<_m0.Size>('size', initial: _m0.Size.large",
        ),
      );
      expect(dart, contains("knobs.number('count', initial: (0).toDouble()"));
      expect(dart, contains(').round()'));
      expect(
        dart,
        contains("knobs.number('opacity', initial: (0.5).toDouble()"),
      );
      expect(dart, isNot(contains("knobs.text('tooltip'")));
    });

    test('imports widgets_dirs from other packages with package: URIs', () {
      final root = tempDir;
      Directory('${root.path}/ds/lib/src/feedback').createSync(recursive: true);
      File('${root.path}/ds/pubspec.yaml').writeAsStringSync('name: my_ds\n');
      File('${root.path}/ds/lib/src/feedback/badge.dart').writeAsStringSync('''
/// Badge.
@Morphix(args: {'label': 'Novo'})
class DsBadge extends StatelessWidget {
  const DsBadge({required this.label, super.key});
  final String label;
}
''');

      final result = runMorphixGenerator(
        repoRoot: root.path,
        widgetsDirs: const ['ds/lib/src'],
      );
      final badge = result.components.single;
      expect(badge.sourcePaths, ['ds/lib/src/feedback/badge.dart']);
      expect(badge.category, 'Feedback');
      expect(result.packages.map((p) => p.name), ['my_ds']);
      expect(
        result.catalogDartContent,
        contains("import 'package:my_ds/src/feedback/badge.dart' as _m0;"),
      );
    });

    test('a file outside lib/ of a package is reported', () {
      Directory('${tempDir.path}/tool').createSync();
      File('${tempDir.path}/tool/x.dart').writeAsStringSync('''
@Morphix()
class X extends StatelessWidget {
  const X({super.key});
}
''');
      expect(
        () => runMorphixGenerator(
          repoRoot: tempDir.path,
          widgetsDirs: const ['tool'],
        ),
        throwsA(
          isA<MorphixGeneratorException>().having(
            (e) => e.message,
            'message',
            contains('tool/x.dart'),
          ),
        ),
      );
    });

    test('reports clear errors', () {
      final file = File('${tempDir.path}/lib/src/widgets/bad.dart');

      file.writeAsStringSync('''
@Story(Missing)
Widget missingStory() => const SizedBox();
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
            contains('sem @Morphix'),
          ),
        ),
      );

      file.writeAsStringSync('''
@Morphix()
class Avatar extends StatelessWidget {
  const Avatar({required this.image, super.key});
  final ImageProvider image;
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
            contains("args: {'image': ...}"),
          ),
        ),
      );

      file.writeAsStringSync('''
@Morphix()
class Tag extends StatelessWidget {
  const Tag({this.label = 'x', super.key});
  final String label;
}

@Story(Tag, name: 'Playground')
Widget tagPlayground() => const SizedBox();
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
            contains('Story duplicada'),
          ),
        ),
      );
    });

    test('writes literal scalar args of automatic stories to the manifest', () {
      File(
        '${tempDir.path}/lib/src/widgets/actions/ds_chip.dart',
      ).writeAsStringSync(r'''
import 'package:flutter/material.dart';
import 'package:morphix/morphix.dart';

enum DsChipVariant { primary, secondary }

@Morphix(args: {'label': 'Pay'})
class DsChip extends StatelessWidget {
  const DsChip({
    required this.label,
    this.count = 3,
    this.ratio = 1.5,
    this.note = 'Hi $name',
    this.variant = DsChipVariant.primary,
    this.isLoading = false,
    this.onPressed,
    super.key,
  });

  final String label;
  final int count;
  final double ratio;
  final String note;
  final DsChipVariant variant;
  final bool isLoading;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => const SizedBox();
}
''');

      final result = runMorphixGenerator(
        repoRoot: tempDir.path,
        widgetsDirs: const ['lib'],
      );
      final manifest =
          jsonDecode(result.manifestJsonContent) as Map<String, dynamic>;
      final component =
          (manifest['components'] as List).single as Map<String, dynamic>;
      final stories = <String, Map<String, dynamic>>{
        for (final s in component['stories'] as List)
          (s as Map<String, dynamic>)['id'] as String: s,
      };

      expect(stories['primary']!['args'], {
        'label': 'Pay',
        'count': 3,
        'ratio': 1.5,
        'variant': 'primary',
        'isLoading': false,
      });
      expect(stories['secondary']!['args']['variant'], 'secondary');
      expect(stories['loading']!['args']['isLoading'], isTrue);
      expect(stories['disabled']!['args'], containsPair('onPressed', null));
      expect(stories['disabled']!['args'], isNot(contains('note')));
      expect(stories['playground']!, isNot(contains('args')));
      expect(stories['disabled']!.keys, [
        'id',
        'name',
        'defaultDark',
        'kind',
        'args',
      ]);
      expect(stories['secondary']!['kind'], 'variant');
      expect(stories['playground']!['kind'], 'playground');
    });

    test(
        'exposes safe initial constructor examples without generator internals',
        () {
      File('${tempDir.path}/lib/src/widgets/actions/ds_chip.dart')
          .writeAsStringSync(r'''
import 'package:flutter/material.dart';
import 'package:morphix/morphix.dart';
enum Tone { primary, secondary }
@Morphix(args: {'label': 'Pay'})
class DsChip extends StatelessWidget {
  const DsChip({required this.label, this.tone = Tone.primary, this.onTap});
  final String label;
  final Tone tone;
  final VoidCallback? onTap;
  Widget build(BuildContext context) => const SizedBox();
}
@Story(DsChip)
Widget custom(BuildContext context) => const SizedBox();
''');
      final result = runMorphixGenerator(
        repoRoot: tempDir.path,
        widgetsDirs: const ['lib'],
      );
      final manifest = jsonDecode(result.manifestJsonContent) as Map;
      final entries =
          ((manifest['components'] as List).single as Map)['stories'] as List;
      final stories = {
        for (final entry in entries) (entry as Map)['id']: entry
      };
      expect(stories['primary']!['code'],
          "DsChip(\n  label: 'Pay',\n  tone: Tone.primary,\n  onTap: () {},\n)");
      expect(stories['secondary']!['code'], contains('tone: Tone.secondary'));
      expect(stories['disabled']!['code'], contains('onTap: null'));
      expect(stories['playground']!['code'], contains('DsChip('));
      expect(stories['custom'], isNot(contains('code')));
      expect(stories['playground']!['code'], isNot(contains('knobs.')));
      for (final id in ['primary', 'secondary', 'disabled', 'playground']) {
        final story = stories[id]!;
        final code = story['code'] as String;
        final bindings = {
          for (final binding in story['codeBindings'] as List)
            binding['id']: binding
        };
        String literal(String name) {
          final binding = bindings[name] as Map;
          return code.substring(binding['start'] as int, binding['end'] as int);
        }

        expect(literal('label'), "'Pay'");
        expect(literal('tone'), id == 'secondary' ? 'secondary' : 'primary');
        expect(literal('onTap'), id == 'disabled' ? 'null' : '() {}');
        expect(bindings['tone']['kind'], 'enumeration');
        expect(bindings['onTap']['kind'], 'callback0');
      }
    });

    test('binds positional literals using UTF-16 offsets', () {
      File('${tempDir.path}/lib/src/widgets/actions/ds_chip.dart')
          .writeAsStringSync('''
import 'package:flutter/material.dart';
import 'package:morphix/morphix.dart';
@Morphix(args: {'label': '😀'})
class DsChip extends StatelessWidget {
  const DsChip(this.label, {this.count = 3, this.ratio = 1.5, this.enabled = true, this.onChange});
  final String label;
  final int count;
  final double ratio;
  final bool enabled;
  final ValueChanged<String>? onChange;
  Widget build(BuildContext context) => const SizedBox();
}
''');
      final result =
          runMorphixGenerator(repoRoot: tempDir.path, widgetsDirs: ['lib']);
      final manifest = jsonDecode(result.manifestJsonContent) as Map;
      final stories =
          ((manifest['components'] as List).single as Map)['stories'] as List;
      final story = stories.firstWhere((s) => s['id'] == 'playground') as Map;
      final code = story['code'] as String;
      final literals = {
        for (final b in story['codeBindings'] as List)
          b['id']: [
            b['kind'],
            code.substring(b['start'] as int, b['end'] as int)
          ]
      };
      expect(literals, {
        'label': ['string', "'😀'"],
        'count': ['integer', '3'],
        'ratio': ['decimal', '1.5'],
        'enabled': ['boolean', 'true'],
        'onChange': ['callback1', '(_) {}'],
      });
    });

    test('omits examples containing arbitrary expressions', () {
      File('${tempDir.path}/lib/src/widgets/actions/ds_chip.dart')
          .writeAsStringSync(r'''
import 'package:flutter/material.dart';
import 'package:morphix/morphix.dart';
@Morphix(args: {'label': privateValue})
class DsChip extends StatelessWidget {
  const DsChip({required this.label});
  final String label;
  Widget build(BuildContext context) => const SizedBox();
}
''');
      final result = runMorphixGenerator(
        repoRoot: tempDir.path,
        widgetsDirs: const ['lib'],
      );
      final manifest = jsonDecode(result.manifestJsonContent) as Map;
      final entries =
          ((manifest['components'] as List).single as Map)['stories'] as List;
      for (final entry in entries) {
        expect(entry, isNot(contains('code')));
      }
    });

    test('omits args from @Story stories', () {
      File(
        '${tempDir.path}/lib/src/widgets/actions/ds_button.dart',
      ).writeAsStringSync(_buttonSource);
      Directory('${tempDir.path}/lib/src/stories').createSync(recursive: true);
      File(
        '${tempDir.path}/lib/src/stories/ds_button_stories.dart',
      ).writeAsStringSync('''
import 'package:flutter/material.dart';
import 'package:morphix/morphix.dart';

@Story(DsButton, name: 'Texto longo')
Widget dsButtonLongLabel(BuildContext context) => const SizedBox();
''');

      final result = runMorphixGenerator(
        repoRoot: tempDir.path,
        widgetsDirs: const ['lib'],
      );
      final manifest =
          jsonDecode(result.manifestJsonContent) as Map<String, dynamic>;
      final stories =
          ((manifest['components'] as List).single as Map)['stories'] as List;
      final custom = stories.firstWhere(
        (s) => (s as Map)['id'] == 'texto_longo',
      );
      expect(custom, isNot(contains('args')));
    });
  });

  group('parseMorphixSource', () {
    test('reads enhanced enums, positional params and field types', () {
      final parsed = parseMorphixSource('''
enum Tone {
  neutral('n'),
  @Deprecated('x') success('s');

  const Tone(this.code);
  final String code;
}

/// Doc before annotation.
@Morphix()
@immutable
class Thing<T> extends StatelessWidget {
  const Thing(this.title, [this.subtitle], {Key? key, this.onTap})
      : super(key: key);

  final String title;
  final String? subtitle;
  final void Function()? onTap;

  String get upper => title.toUpperCase();

  @override
  Widget build(BuildContext context) {
    return const SizedBox();
  }
}
''');
      expect(parsed.enums['Tone'], ['neutral', 'success']);
      final thing = parsed.classes.single;
      expect(thing.className, 'Thing');
      expect(thing.docComment, 'Doc before annotation.');
      expect(thing.rawParams.map((p) => p.name), [
        'title',
        'subtitle',
        'key',
        'onTap',
      ]);
      expect(thing.rawParams[0].isRequired, isTrue);
      expect(thing.rawParams[1].isRequired, isFalse);
      expect(thing.rawParams[2].declaredType, 'Key?');
      expect(thing.fieldTypes['onTap'], 'void Function()?');
      expect(thing.fieldTypes.containsKey('upper'), isFalse);
    });
  });

  test('humanizes identifiers and bool story names', () {
    expect(componentIdFromClassName('DsButton'), 'ds_button');
    expect(humanizeIdentifier('ds_button'), 'Ds Button');
    expect(storyNameForBoolParam('isLoading'), 'Loading');
    expect(storyNameForBoolParam('dense'), 'Dense');
  });
}
