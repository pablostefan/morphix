import 'dart:convert';
import 'dart:io';

import 'package:morphix_graph/morphix_graph.dart';
import 'package:morphix_graph/src/capture_factories.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

String _fixture(String source) {
  final tmp = Directory.systemTemp.createTempSync('capture_factories_');
  addTearDown(() => tmp.deleteSync(recursive: true));
  final root = p.join(tmp.path, 'app');
  void write(String path, String content) {
    final file = File(p.join(tmp.path, path));
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(content);
  }

  write('app/pubspec.yaml', 'name: app\nenvironment:\n  sdk: ^3.11.0\n');
  write('app/lib/page.dart', source);
  write('get_it/lib/get_it.dart', '''
class GetIt {
  static final I = GetIt();
  T get<T>({dynamic param1, String? instanceName}) => throw UnimplementedError();
  Future<T> getAsync<T>() => throw UnimplementedError();
  T call<T>({dynamic param1}) => throw UnimplementedError();
  void registerFactory<T extends Object>(T Function() factory) {}
  void registerFactoryParam<T extends Object, P1, P2>(
      T Function(P1, P2) factory) {}
}
''');
  write('bloc/lib/bloc.dart', 'class BlocBase<State> {}');
  write(
    'app/.dart_tool/package_config.json',
    jsonEncode({
      'configVersion': 2,
      'packages': [
        for (final (name, uri) in const [
          ('app', '../'),
          ('get_it', '../../get_it/'),
          ('bloc', '../../bloc/'),
        ])
          {
            'name': name,
            'rootUri': uri,
            'packageUri': 'lib/',
            'languageVersion': '3.11',
          },
      ],
    }),
  );
  return root;
}

const _imports = '''
import 'package:get_it/get_it.dart';
import 'package:bloc/bloc.dart';
''';

const _page =
    '''
$_imports
class DemoRepository {}
class ListCubit extends BlocBase<int> {
  ListCubit(this.repository);
  final DemoRepository repository;
}
class ReviewCubit extends BlocBase<int> {
  ReviewCubit(this.repository, this.id);
  final DemoRepository repository;
  final String id;
}
void page(String id) {
  GetIt.I.get<ListCubit>();
  GetIt.I.get<ListCubit>();
  GetIt.I<ReviewCubit>(param1: id);
  GetIt.I<ReviewCubit>(param1: id);
}
''';

Future<String> _generate(
  String root, {
  List<String> provided = const [],
  List<String> manual = const [],
}) => generateCaptureFactories(
  rootDir: root,
  sources: ['lib/page.dart'],
  provided: provided,
  manual: manual,
);

void main() {
  test(
    'generates deduplicated factories with provided dependency and parameter',
    () async {
      final result = await _generate(
        _fixture(_page),
        provided: ['DemoRepository'],
      );
      expect(result, contains('registerCaptureFactories'));
      expect(result, contains('registerFactory<'));
      expect(result, contains('registerFactoryParam<'));
      expect(result, contains('ListCubit'));
      expect(result, contains('ReviewCubit'));
      expect(result, contains('DemoRepository'));
      expect(
        RegExp(r'registerFactory<[^>]*ListCubit>').allMatches(result),
        hasLength(1),
      );
      expect(
        RegExp(r'registerFactoryParam<[^>]*ReviewCubit\s*,').allMatches(result),
        hasLength(1),
      );
      expect(result, matches(RegExp(r'\w+\.ListCubit')));
      expect(result, matches(RegExp(r'\w+\.ReviewCubit')));
    },
  );

  test('manual types are not generated', () async {
    final result = await _generate(
      _fixture(_page),
      provided: ['DemoRepository'],
      manual: ['ReviewCubit'],
    );
    expect(result, contains('ListCubit'));
    expect(
      result,
      isNot(matches(RegExp(r'registerFactoryParam<[^>]*ReviewCubit'))),
    );
  });

  test('resolves required named dependencies recursively', () async {
    final root = _fixture('''
$_imports
class Repository {}
class Child extends BlocBase<int> { Child(Repository repository); }
class Parent extends BlocBase<int> { Parent({required Child child}); }
void page() { GetIt.I<Parent>(); }
''');
    final source = await _generate(root, provided: ['Repository']);
    expect(source, contains('.Parent(child: di<'));
    expect(source, contains('.Child(di<'));
    expect(source, contains('providedRepository'));
    expect(source, isNot(contains('.Repository(')));
  });

  test('rejects a parameter matching two constructor arguments', () async {
    final root = _fixture('''
$_imports
class ReviewCubit extends BlocBase<int> { ReviewCubit(String id, String name); }
void page(String id) { GetIt.I<ReviewCubit>(param1: id); }
''');
    await expectLater(
      _generate(root),
      throwsA(
        isA<GraphInputException>().having(
          (e) => e.message,
          'cause',
          contains('exactly one'),
        ),
      ),
    );
  });

  test(
    'an override must refer to a dependency in the selected source',
    () async {
      await expectLater(
        _generate(_fixture(_page), provided: ['DemoRepository', 'Unused']),
        throwsA(
          isA<GraphInputException>().having(
            (e) => e.message,
            'cause',
            contains('Unused'),
          ),
        ),
      );
    },
  );

  test('rejects unsupported lookups even alongside valid ones', () async {
    for (final lookup in [
      "GetIt.I.get<ListCubit>(instanceName: 'demo')",
      'GetIt.I.getAsync<ListCubit>()',
    ]) {
      final root = _fixture('$_page\nvoid other() { $lookup; }');
      await expectLater(
        _generate(root, provided: ['DemoRepository']),
        throwsA(
          isA<GraphInputException>().having(
            (e) => e.message,
            'cause',
            contains('dedicated fixture'),
          ),
        ),
      );
    }
  });

  test('rejects a missing dependency', () async {
    await expectLater(
      _generate(_fixture(_page)),
      throwsA(isA<GraphInputException>()),
    );
  });

  test('rejects cyclic dependencies', () async {
    final root = _fixture('''
$_imports
class A extends BlocBase<int> { A(B b); }
class B extends BlocBase<int> { B(A a); }
void page() { GetIt.I.get<A>(); GetIt.I.get<B>(); }
''');
    await expectLater(_generate(root), throwsA(isA<GraphInputException>()));
  });

  test('rejects ambiguous parameter types at call sites', () async {
    final root = _fixture('''
$_imports
class ReviewCubit extends BlocBase<int> { ReviewCubit(dynamic id); }
void page(String id, int number) {
  GetIt.I<ReviewCubit>(param1: id);
  GetIt.I<ReviewCubit>(param1: number);
}
''');
    await expectLater(_generate(root), throwsA(isA<GraphInputException>()));
  });

  test('rejects homonymous types from distinct libraries', () async {
    final root = _fixture('''
import 'package:get_it/get_it.dart';
import 'one.dart' as one;
import 'two.dart' as two;
void page() { GetIt.I.get<one.SameCubit>(); GetIt.I.get<two.SameCubit>(); }
''');
    for (final name in ['one', 'two']) {
      File(p.join(root, 'lib', '$name.dart')).writeAsStringSync('''
import 'package:bloc/bloc.dart';
class SameCubit extends BlocBase<int> { SameCubit(); }
''');
    }
    await expectLater(_generate(root), throwsA(isA<GraphInputException>()));
  });

  test(
    'CLI writes generated output and rejects manual overwrite and external source',
    () async {
      final root = _fixture(_page);
      final out = p.join(
        root,
        '.dart_tool',
        'morphix',
        'capture',
        'factories.g.dart',
      );
      Future<int> run(String source, String output) => runCli([
        'capture-factories',
        '--root',
        root,
        '--source',
        source,
        '--provided',
        'DemoRepository',
        '--out',
        output,
      ]);
      expect(await run('lib/page.dart', out), exitOk);
      expect(
        File(out).readAsStringSync(),
        contains('registerCaptureFactories'),
      );
      File(out).writeAsStringSync('// manual setup');
      expect(await run('lib/page.dart', out), exitInput);
      expect(File(out).readAsStringSync(), '// manual setup');
      final manual = File(p.join(root, 'manual.dart'))
        ..writeAsStringSync('// handwritten');
      expect(await run('lib/page.dart', manual.path), exitInput);
      expect(manual.readAsStringSync(), '// handwritten');
      final outside = File(p.join(p.dirname(root), 'outside.dart'))
        ..writeAsStringSync(_page);
      expect(await run(outside.path, out), exitInput);
      if (!Platform.isWindows) {
        final link = Link(p.join(root, 'lib', 'linked.dart'))
          ..createSync(outside.path);
        await expectLater(
          generateCaptureFactories(
            rootDir: root,
            sources: [p.relative(link.path, from: root)],
            provided: ['DemoRepository'],
          ),
          throwsA(isA<GraphInputException>()),
        );
        File(out).deleteSync();
        Link(out).createSync(manual.path);
        expect(await run('lib/page.dart', out), exitInput);
        expect(manual.readAsStringSync(), '// handwritten');
      }
    },
  );
}
