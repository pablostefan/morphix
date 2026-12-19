import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/generator/morphix_generator.dart';

void main() {
  late Directory root;
  setUp(() {
    root = Directory.systemTemp.createTempSync('morphix_base_args_');
    File('${root.path}/pubspec.yaml').writeAsStringSync('name: sample\n');
    Directory('${root.path}/lib').createSync();
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('explicit null is passed while absent argument retains default', () {
    File('${root.path}/lib/page.dart').writeAsStringSync('''
@MorphixPage(args: {'note': null})
class NullPage extends StatelessWidget {
  const NullPage({this.note = 'demo', this.count = 1});
  final String? note;
  final int count;
}
@MorphixPage()
class DefaultPage extends StatelessWidget {
  const DefaultPage({this.note = 'demo', this.count = 1});
  final String? note;
  final int count;
}
''');
    final result =
        runMorphixGenerator(repoRoot: root.path, widgetsDirs: ['lib']);
    final page = result.components.firstWhere((c) => c.id == 'null_page');
    final story = page.stories.firstWhere((s) => s.id == 'default');
    expect(story.args, containsPair('note', null));
    expect(story.knobsBuilderExpression, contains('note: null'));
    expect(
        page.stories
            .firstWhere((s) => s.id == 'playground')
            .knobsBuilderExpression,
        contains('note: null'));
    final other = result.components.firstWhere((c) => c.id == 'default_page');
    expect(other.stories.first.args, containsPair('note', 'demo'));
    expect(other.stories.first.knobsBuilderExpression,
        contains("initial: 'demo'"));
  });

  test('provided scenarios use configured base rather than first enum variant',
      () {
    File('${root.path}/lib/page.dart').writeAsStringSync('''
enum DisplayMode { compact, full }
@MorphixPage(args: {'mode': DisplayMode.full}, provides: ['SummaryApi'])
class SummaryPage extends StatelessWidget {
  const SummaryPage({this.mode = DisplayMode.compact});
  final DisplayMode mode;
}
''');
    final result =
        runMorphixGenerator(repoRoot: root.path, widgetsDirs: ['lib']);
    final stories = result.components.single.stories;
    expect(stories.map((s) => s.id),
        containsAll(['compact', 'full', 'ok', 'empty', 'error', 'loading']));
    expect(stories.where((s) => s.id == 'default'), isEmpty);
    for (final id in ['ok', 'empty', 'error', 'loading']) {
      final story = stories.firstWhere((s) => s.id == id);
      expect(story.args, containsPair('mode', 'full'));
      expect(story.knobsBuilderExpression, contains('DisplayMode.full'));
    }
    expect(stories.firstWhere((s) => s.id == 'compact').args,
        containsPair('mode', 'compact'));
  });
}
