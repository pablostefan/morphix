import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/generator/morphix_generator.dart';
import 'package:morphix/src/generator/morphix_mocks_step.dart';

const _pageSource = '''
import 'package:flutter/material.dart';
import 'package:morphix/morphix.dart';

/// Tela de login.
@MorphixPage(viewport: 'tablet')
class LoginPage extends StatelessWidget {
  const LoginPage({this.busy = false, super.key});

  final bool busy;

  @override
  Widget build(BuildContext context) => const SizedBox();
}

@Story(LoginPage, name: 'Vazio')
Widget loginEmpty(BuildContext context) => const LoginPage();

@MorphixHarness()
Widget appHarness(BuildContext context, Widget child) => child;

@MorphixHarness(name: 'checkout')
Widget checkoutHarness(BuildContext context, Widget child) => child;
''';

const _otherSource = '''
import 'package:flutter/material.dart';
import 'package:morphix/morphix.dart';

@MorphixPage(harness: 'checkout', viewport: '320x640')
class CartPage extends StatelessWidget {
  const CartPage({super.key});
  @override
  Widget build(BuildContext context) => const SizedBox();
}

@Morphix(harness: 'checkout')
class CartBadge extends StatelessWidget {
  const CartBadge({this.count = 0, super.key});
  final int count;
  @override
  Widget build(BuildContext context) => const SizedBox();
}

@Morphix()
class PlainChip extends StatelessWidget {
  const PlainChip({this.dense = false, super.key});
  final bool dense;
  @override
  Widget build(BuildContext context) => const SizedBox();
}
''';

void main() {
  group('parseMorphixViewport', () {
    test('resolves presets and WxH', () {
      expect(parseMorphixViewport('phone'), (390.0, 844.0));
      expect(parseMorphixViewport('Tablet'), (820.0, 1180.0));
      expect(parseMorphixViewport('desktop'), (1280.0, 800.0));
      expect(parseMorphixViewport('320x640'), (320.0, 640.0));
      expect(parseMorphixViewport('320 X 640.5'), (320.0, 640.5));
    });

    test('rejects anything else', () {
      expect(parseMorphixViewport(null), isNull);
      expect(parseMorphixViewport('watch'), isNull);
      expect(parseMorphixViewport('0x10'), isNull);
    });
  });

  group('parseMorphixSource', () {
    test('reads @MorphixPage and @MorphixHarness', () {
      final parsed = parseMorphixSource(_pageSource);
      final page = parsed.classes.single;
      expect(page.className, 'LoginPage');
      expect(page.annotation.kind, 'page');
      expect(page.annotation.viewport, 'tablet');
      expect(parsed.stories.single.componentClass, 'LoginPage');
      expect(parsed.harnesses.map((h) => (h.functionName, h.name)), [
        ('appHarness', null),
        ('checkoutHarness', 'checkout'),
      ]);
    });

    test('@Morphix stays a component unless it says otherwise', () {
      final parsed = parseMorphixSource(_otherSource);
      final byName = {for (final c in parsed.classes) c.className: c};
      expect(byName['CartBadge']!.annotation.kind, 'component');
      expect(byName['CartBadge']!.annotation.harness, 'checkout');
      expect(byName['CartPage']!.annotation.viewport, '320x640');
    });

    test('a harness on a class is an error', () {
      expect(
        () => parseMorphixSource('@MorphixHarness()\nclass X {}'),
        throwsA(isA<MorphixGeneratorException>()),
      );
    });
  });

  group('runMorphixGenerator with pages', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('morphix_page_test_');
      File('${tempDir.path}/pubspec.yaml').writeAsStringSync('name: app\n');
      Directory('${tempDir.path}/lib/src').createSync(recursive: true);
    });

    tearDown(() => tempDir.deleteSync(recursive: true));

    MorphixGenerationResult run() =>
        runMorphixGenerator(repoRoot: tempDir.path, widgetsDirs: const ['lib']);

    test(
      'pages get a viewport, the unnamed harness and the manifest fields',
      () {
        File(
          '${tempDir.path}/lib/src/login.dart',
        ).writeAsStringSync(_pageSource);
        final result = run();
        final page = result.components.single;
        expect(page.kind, 'page');
        expect(page.viewport, (820.0, 1180.0));
        expect(page.harnessCall, isNotNull);
        expect(page.harnessCall, endsWith('.appHarness'));

        final dart = result.catalogDartContent;
        expect(dart, contains("kind: 'page',"));
        expect(dart, contains('viewportWidth: 820.0,'));
        expect(dart, contains('viewportHeight: 1180.0,'));
        expect(dart, contains('.appHarness(context, _m0.LoginPage('));

        final manifest = jsonDecode(result.manifestJsonContent) as Map;
        final entry = (manifest['components'] as List).single as Map;
        expect(entry['kind'], 'page');
        expect(entry['viewport'], {'width': 820.0, 'height': 1180.0});
        expect(result.harnesses, hasLength(2));
      },
    );

    test('a page can set WxH and named harnesses win', () {
      File('${tempDir.path}/lib/src/login.dart').writeAsStringSync(_pageSource);
      File('${tempDir.path}/lib/src/cart.dart').writeAsStringSync(_otherSource);
      final byId = {for (final c in run().components) c.id: c};

      expect(byId['cart_page']!.viewport, (320.0, 640.0));
      expect(byId['cart_page']!.harnessCall, endsWith('.checkoutHarness'));
      // A component only gets a harness it names.
      expect(byId['cart_badge']!.kind, 'component');
      expect(byId['cart_badge']!.viewport, isNull);
      expect(byId['cart_badge']!.harnessCall, endsWith('.checkoutHarness'));
      expect(byId['plain_chip']!.harnessCall, isNull);
    });

    test('components keep the manifest free of page fields', () {
      File('${tempDir.path}/lib/src/login.dart').writeAsStringSync(_pageSource);
      File('${tempDir.path}/lib/src/cart.dart').writeAsStringSync(_otherSource);
      final manifest = jsonDecode(run().manifestJsonContent) as Map;
      final chip = (manifest['components'] as List).cast<Map>().firstWhere(
            (c) => c['id'] == 'plain_chip',
          );
      expect(chip.containsKey('kind'), isFalse);
      expect(chip.containsKey('viewport'), isFalse);
    });

    test('an unknown harness name fails with the page name', () {
      File('${tempDir.path}/lib/src/cart.dart').writeAsStringSync(_otherSource);
      expect(
        run,
        throwsA(
          isA<MorphixGeneratorException>().having(
            (e) => e.message,
            'message',
            allOf(contains('CartPage'), contains('checkout')),
          ),
        ),
      );
    });

    test('an invalid viewport fails', () {
      File('${tempDir.path}/lib/src/bad.dart').writeAsStringSync('''
import 'package:flutter/material.dart';
import 'package:morphix/morphix.dart';

@MorphixPage(viewport: 'watch')
class BadPage extends StatelessWidget {
  const BadPage({super.key});
  @override
  Widget build(BuildContext context) => const SizedBox();
}
''');
      expect(
        run,
        throwsA(
          isA<MorphixGeneratorException>().having(
            (e) => e.message,
            'message',
            contains('viewport invalido'),
          ),
        ),
      );
    });

    test('two unnamed harnesses are ambiguous', () {
      File('${tempDir.path}/lib/src/a.dart').writeAsStringSync(_pageSource);
      File('${tempDir.path}/lib/src/b.dart').writeAsStringSync('''
import 'package:flutter/material.dart';
import 'package:morphix/morphix.dart';

@MorphixHarness()
Widget otherHarness(BuildContext context, Widget child) => child;
''');
      expect(run, throwsA(isA<MorphixGeneratorException>()));
    });
  });

  group('provides (generated fakes)', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('morphix_provides_test_');
      File('${tempDir.path}/pubspec.yaml').writeAsStringSync('name: app\n');
      Directory('${tempDir.path}/lib/src').createSync(recursive: true);
      File('${tempDir.path}/lib/src/cart.dart').writeAsStringSync('''
import 'package:flutter/material.dart';
import 'package:morphix/morphix.dart';

abstract class CartApi {
  Future<int> count();
}

/// Carrinho.
@MorphixPage(provides: ['CartApi'])
class CartPage extends StatelessWidget {
  const CartPage({required this.api, this.compact = false, super.key});
  final CartApi api;
  final bool compact;
  @override
  Widget build(BuildContext context) => const SizedBox();
}

@MorphixHarness()
Widget appHarness(BuildContext context, Widget child) => child;
''');
    });

    tearDown(() => tempDir.deleteSync(recursive: true));

    test('a page gets one story per scenario, with the fake as argument', () {
      final result = runMorphixGenerator(
        repoRoot: tempDir.path,
        widgetsDirs: const ['lib'],
      );
      final page = result.components.single;
      expect(page.provides, ['CartApi']);
      final byId = {for (final s in page.stories) s.id: s};
      expect(
        byId.keys,
        containsAll(['ok', 'empty', 'error', 'loading', 'playground']),
      );
      expect(byId.containsKey('default'), isFalse);
      expect(byId['empty']!.scenario, 'empty');
      expect(byId['empty']!.name, 'Vazio');

      final dart = result.catalogDartContent;
      expect(dart, contains("import 'morphix_mocks.g.dart' as _mocks;"));
      expect(
        dart,
        contains('api: _mocks.morphixMockCartApi(MorphixScenario.empty)'),
      );
      expect(
        dart,
        contains('api: _mocks.morphixMockCartApi(MorphixScenario.loading)'),
      );
      // The scope sits above the harness so the harness can read the fake.
      expect(
        dart,
        contains(
          'MorphixScenarioScope(scenario: MorphixScenario.error, '
          'factories: _mocks.morphixMockFactories, '
          'child: Builder(builder: (context) => _m0.appHarness(context, ',
        ),
      );
      expect(dart, isNot(contains(morphixMockMarkerStart)));
    });

    test('injects declared fakes around the harness for each scenario', () {
      final file = File('${tempDir.path}/lib/src/cart.dart');
      file.writeAsStringSync(file.readAsStringSync().replaceFirst(
            "@MorphixPage(provides: ['CartApi'])",
            "@MorphixPage(provides: ['CartApi'], inject: {'CartApi': 'provideCart'})",
          ));
      final dart = runMorphixGenerator(
        repoRoot: tempDir.path,
        widgetsDirs: const ['lib'],
      ).catalogDartContent;
      expect(
        dart,
        contains(
            '_m0.provideCart(_mocks.morphixMockCartApi(MorphixScenario.empty), '
            'Builder(builder: (context) => _m0.appHarness(context, '),
      );
      expect(
          dart,
          contains(
              '_m0.provideCart(_mocks.morphixMockCartApi(MorphixScenario.loading)'));
    });

    test('rejects undeclared types and invalid wrapper names', () {
      final file = File('${tempDir.path}/lib/src/cart.dart');
      final original = file.readAsStringSync();
      for (final injection in [
        "{'Other': 'provideCart'}",
        "{'CartApi': '_private'}",
        "{'CartApi': 'provideCart()'}",
        "{'CartApi': 42}",
      ]) {
        file.writeAsStringSync(original.replaceFirst(
          "@MorphixPage(provides: ['CartApi'])",
          "@MorphixPage(provides: ['CartApi'], inject: $injection)",
        ));
        expect(
          () => runMorphixGenerator(
              repoRoot: tempDir.path, widgetsDirs: const ['lib']),
          throwsA(isA<MorphixGeneratorException>()),
        );
      }
    });

    test('a page without provides has no scope and no mocks import', () {
      File('${tempDir.path}/lib/src/cart.dart').writeAsStringSync('''
import 'package:flutter/material.dart';
import 'package:morphix/morphix.dart';

@MorphixPage()
class PlainPage extends StatelessWidget {
  const PlainPage({super.key});
  @override
  Widget build(BuildContext context) => const SizedBox();
}
''');
      final dart = runMorphixGenerator(
        repoRoot: tempDir.path,
        widgetsDirs: const ['lib'],
      ).catalogDartContent;
      expect(dart, isNot(contains('_mocks')));
      expect(dart, isNot(contains('MorphixScenarioScope')));
    });

    test('mocksRequest names the package of the page and the types', () {
      final result = runMorphixGenerator(
        repoRoot: tempDir.path,
        widgetsDirs: const ['lib'],
      );
      final request = mocksRequest(result, tempDir.path)!;
      expect(request.types, ['CartApi']);
      expect(request.package.name, 'app');
    });

    test(
      'materializes fakes through the isolated Dart tool',
      () {
        final root = tempDir.path;
        File('$root/lib/src/cart.dart').writeAsStringSync('''
import 'package:flutter/widgets.dart';
import 'package:morphix/morphix.dart';

enum CartMode { compact, full }
abstract class CartApi { Future<int> count(); }
class CartScope extends InheritedWidget {
  const CartScope({required this.api, required super.child, super.key});
  final CartApi api;
  static CartApi of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CartScope>()!.api;
  @override
  bool updateShouldNotify(CartScope oldWidget) => api != oldWidget.api;
}
Widget provideCart(CartApi fake, Widget child) => CartScope(api: fake, child: child);
@MorphixHarness()
Widget appHarness(BuildContext context, Widget child) => Column(children: [
  Text('harness:\${CartScope.of(context).runtimeType}:'
      '\${MorphixScenarioScope.maybeOf(context)!.scenario.name}'),
  child,
]);
@MorphixPage(
  args: {'mode': CartMode.full, 'cents': 12500, 'note': null},
  provides: ['CartApi'],
  inject: {'CartApi': 'provideCart'},
)
class CartPage extends StatelessWidget {
  const CartPage({super.key, required this.cents, this.mode = CartMode.compact, this.note = 'demo'});
  final int cents;
  final CartMode mode;
  final String? note;
  @override
  Widget build(BuildContext context) => Text('page:\${CartScope.of(context).runtimeType}');
}
''');
        final morphixRoot = Directory.current.absolute.path;
        File('$root/pubspec.yaml').writeAsStringSync('''
name: app
environment:
  sdk: '>=3.5.0 <4.0.0'
dependencies:
  flutter:
    sdk: flutter
  morphix:
    path: ${jsonEncode(morphixRoot)}
''');
        final pub = Process.runSync(
          'flutter',
          ['pub', 'get', '--offline'],
          workingDirectory: root,
          runInShell: Platform.isWindows,
        );
        expect(pub.exitCode, 0, reason: '${pub.stdout}\n${pub.stderr}');

        final generate = Process.runSync(
          'dart',
          ['run', 'morphix', 'generate'],
          workingDirectory: root,
          runInShell: Platform.isWindows,
        );
        expect(
          generate.exitCode,
          0,
          reason: '${generate.stdout}\n${generate.stderr}',
        );
        final fakes = File(
          '$root/.dart_tool/morphix/catalog/lib/morphix_mocks.g.dart',
        ).readAsStringSync();
        expect(fakes, contains('class MorphixFakeCartApi implements CartApi'));
        expect(fakes, contains('Future<int> count()'));

        final catalog = '$root/.dart_tool/morphix/catalog';
        final catalogPub = Process.runSync(
          'flutter',
          ['pub', 'get', '--offline'],
          workingDirectory: catalog,
          runInShell: Platform.isWindows,
        );
        expect(catalogPub.exitCode, 0,
            reason: '${catalogPub.stdout}\n${catalogPub.stderr}');
        File('$catalog/test/inject_test.dart').writeAsStringSync('''
import 'dart:convert';
import 'dart:io';
import 'package:app/src/cart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/morphix.dart';
import 'package:morphix_catalog_app/morphix_catalog.g.dart';
void main() {
  final manifest = jsonDecode(File('web/morphix_manifest.json').readAsStringSync());
  final rows = manifest['components'].single['stories'] as List;
  for (final scenario in ['ok', 'empty', 'error', 'loading']) {
    testWidgets('injection: \$scenario', (tester) async {
      final story = morphixGeneratedComponents.single.stories.singleWhere((s) => s.id == scenario);
      final args = rows.singleWhere((row) => row['id'] == scenario)['args'] as Map;
      expect(args, {'mode': 'full', 'cents': 12500, 'note': null});
      for (final values in <Map<String, dynamic>>[{}, {'cents': 8000}, {}]) {
        await tester.pumpWidget(MaterialApp(home: Builder(
          builder: (context) => story.buildWidget(context, MorphixKnobs(values: values)),
        )));
        expect(find.text('harness:MorphixFakeCartApi:\$scenario'), findsOneWidget);
        expect(find.text('page:MorphixFakeCartApi'), findsOneWidget);
        final page = tester.widget<CartPage>(find.byType(CartPage));
        expect({'mode': page.mode.name, 'cents': page.cents, 'note': page.note},
            {...args, ...values});
      }
    });
  }
}
''');
        final widgetTest = Process.runSync(
          'flutter',
          ['test', '--no-pub', 'test/inject_test.dart'],
          workingDirectory: catalog,
          runInShell: Platform.isWindows,
        );
        expect(widgetTest.exitCode, 0,
            reason: '${widgetTest.stdout}\n${widgetTest.stderr}');
      },
      timeout: const Timeout(Duration(minutes: 2)),
    );
  });
}
