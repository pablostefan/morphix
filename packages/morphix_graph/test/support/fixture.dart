import 'dart:convert';
import 'dart:io';

import 'package:morphix_graph/morphix_graph.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// Copies `test/fixtures/` to a temporary directory, writes the
/// `package_config.json` of `ds/` by hand (no `pub get`) and returns the
/// path of the copy of `ds/`. The copy is deleted when the test ends.
String copyFixture() {
  final source = Directory(p.join('test', 'fixtures')).absolute;
  final tmp = Directory.systemTemp.createTempSync('morphix_graph_fixture_');
  addTearDown(() => tmp.deleteSync(recursive: true));
  _copy(source, tmp);
  final root = p.join(tmp.path, 'ds');
  Directory(p.join(root, '.dart_tool')).createSync(recursive: true);
  File(p.join(root, '.dart_tool', 'package_config.json')).writeAsStringSync(
    jsonEncode({
      'configVersion': 2,
      'packages': [
        for (final (name, uri) in const [
          ('ds', '../'),
          ('flutter', '../../flutter_stub/'),
          ('morphix_annotations', '../../annotations_stub/'),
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

void _copy(Directory from, Directory to) {
  for (final entity in from.listSync()) {
    final target = p.join(to.path, p.basename(entity.path));
    if (entity is Directory) {
      Directory(target).createSync();
      _copy(entity, Directory(target));
    } else if (entity is File) {
      entity.copySync(target);
    }
  }
}

/// Replaces [from] by [to] in [relative] (under the fixture [root]); fails
/// when [from] is not there, so a stale edit never passes silently.
void editFixture(String root, String relative, String from, String to) {
  final file = File(p.join(root, relative));
  final source = file.readAsStringSync();
  expect(source, contains(from), reason: 'edit target missing in $relative');
  file.writeAsStringSync(source.replaceFirst(from, to));
}

Future<Graph> buildFixture(String root) => buildGraph(rootDir: root);
