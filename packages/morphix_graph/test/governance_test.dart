import 'dart:io';

import 'package:morphix_graph/src/governance.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory root;
  setUp(() => root = Directory.systemTemp.createTempSync('governance_test_'));
  tearDown(() => root.deleteSync(recursive: true));

  void write(String path, String contents) {
    final file = File(p.join(root.path, path));
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(contents);
  }

  Map<String, dynamic> scan(
    List<String> paths, {
    List<String> exclude = const [],
  }) => scanGovernance(
    root: root,
    paths: paths,
    components: ['DsButton'],
    equivalents: {'ElevatedButton': 'DsButton'},
    exclude: exclude,
  );

  test('reports calls, locations, equivalents and adoption without source', () {
    write('app/main.dart', '''
void main() {
  const Color(0xff123456);
  Color.fromARGB(255, 1, 2, 3);
  const EdgeInsets.all(8);
  EdgeInsets.symmetric(horizontal: 12);
  const TextStyle(fontSize: 16);
  DsButton();
  const DsButton();
  ElevatedButton();
  ui.ElevatedButton();
  EdgeInsets.all(DsSpacing.md);
  TextStyle(fontSize: DsSizes.md);
  Color(token);
  // Color(0xff000000) and ElevatedButton() are comments.
  print('TextStyle()');
}
''');
    final report = scan(['app']);
    expect(report['schemaVersion'], 1);
    expect(report['modules'], [
      {'path': 'app', 'files': 1, 'usages': 2, 'candidates': 2},
    ]);
    final findings = (report['findings'] as List).cast<Map<String, dynamic>>();
    expect(findings.map((f) => f['rule']), [
      'color',
      'color',
      'spacing',
      'spacing',
      'style',
      'equivalent',
      'equivalent',
    ]);
    expect(findings.first, {
      'module': 'app',
      'file': 'app/main.dart',
      'line': 2,
      'column': 9,
      'rule': 'color',
      'value': 'Color',
    });
    expect(findings.last['replacement'], 'DsButton');
    expect(findings.every((f) => !f['value'].toString().contains('(')), isTrue);
  });

  test('does not recommend a component inside its own implementation', () {
    write('app/card.dart', '''
class DsCard {
  void build() {
    Card();
    const Card.outlined();
    const EdgeInsets.all(8);
    DsCard();
  }
}
class AnotherCard {
  void build() {
    Card();
    const Card.outlined();
  }
}
void outside() { Card(); }
''');
    final report = scanGovernance(
      root: root,
      paths: ['app'],
      components: ['DsCard'],
      equivalents: {'Card': 'DsCard'},
      exclude: [],
    );
    expect(report['modules'], [
      {'path': 'app', 'files': 1, 'usages': 1, 'candidates': 3},
    ]);
    final findings = (report['findings'] as List).cast<Map<String, dynamic>>();
    expect(findings.map((f) => (f['rule'], f['line'])), [
      ('spacing', 5),
      ('equivalent', 11),
      ('equivalent', 12),
      ('equivalent', 15),
    ]);
  });

  test('does not recommend a component inside its State', () {
    write('app/card.dart', '''
class DsCard extends StatefulWidget {}
class _DsCardState extends State<DsCard> {
  Widget build(context) => Card();
}
class OtherState extends State<OtherWidget> {
  Widget build(context) => Card();
}
class Consumer {
  Widget build(context) => Card();
}
''');
    final report = scanGovernance(
      root: root,
      paths: ['app'],
      components: ['DsCard'],
      equivalents: {'Card': 'DsCard'},
      exclude: [],
    );
    final findings = (report['findings'] as List).cast<Map<String, dynamic>>();
    expect(findings.map((f) => (f['rule'], f['line'])), [
      ('equivalent', 6),
      ('equivalent', 9),
    ]);
  });

  test('excludes files and directories and scans separate modules', () {
    write('app/a.dart', 'void main() { DsButton(); }');
    write('app/skip.dart', 'void main() { DsButton(); }');
    write('app/generated/b.dart', 'void main() { DsButton(); }');
    write('other/a.dart', 'void main() { DsButton(); }');
    final report = scan(
      ['app', 'other/a.dart'],
      exclude: ['app/skip.dart', 'app/generated'],
    );
    expect(report['modules'], [
      {'path': 'app', 'files': 1, 'usages': 1, 'candidates': 0},
      {'path': 'other/a.dart', 'files': 1, 'usages': 1, 'candidates': 0},
    ]);
  });

  test('rejects invalid, missing, empty or overlapping modules', () {
    write('app/a.dart', 'void main() {}');
    Directory(p.join(root.path, 'empty')).createSync();
    for (final paths in [
      <String>[],
      [''],
      ['missing'],
      ['empty'],
      ['app', 'app/a.dart'],
      ['../outside'],
    ]) {
      expect(() => scan(paths), throwsFormatException, reason: '$paths');
    }
    write('broken.dart', 'void main( {');
    expect(() => scan(['broken.dart']), throwsFormatException);
  });

  test('rejects an intermediate symlink escaping the root', () {
    final outside = Directory.systemTemp.createTempSync('governance_outside_');
    addTearDown(() => outside.deleteSync(recursive: true));
    File(p.join(outside.path, 'main.dart')).writeAsStringSync('void main() {}');
    Link(p.join(root.path, 'link')).createSync(outside.path);
    expect(() => scan(['link/main.dart']), throwsFormatException);
  });
}
