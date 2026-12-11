import 'dart:convert';
import 'dart:io';

import 'package:morphix_catalog/morphix_catalog.dart';
import 'package:morphix_catalog/catalog_support.dart'
    show maxCatalogEntryBytes, maxCatalogIndexBytes;
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'support/catalog_fixture.dart';

void main() {
  late CatalogFixture fixture;
  AgentCatalog open() =>
      AgentCatalog.open(fixture.snapshot, localRoot: fixture.root.path);

  List ids(AgentJson result) =>
      (result['results'] as List).map((entry) => entry['id']).toList();

  setUp(() => fixture = CatalogFixture());
  tearDown(() => fixture.dispose());

  test('read-only discovery, deterministic lexical search and pagination', () {
    final catalog = open();
    expect(catalog.freshness, 'verified');
    expect(
      catalog.entryIds,
      unorderedEquals(['checkout', 'ds_badge', 'ds_button']),
    );
    expect(ids(catalog.search('DsButton')), ['ds_button']);
    expect(ids(catalog.search('primary action')), ['ds_button']);
    expect(ids(catalog.search('', kind: 'preview')), ['checkout']);
    final first = catalog.search('button', kind: 'component', limit: 1);
    expect(ids(first), ['ds_button']);
    expect(first['nextCursor'], 1);
    final second = catalog.search(
      'button',
      kind: 'component',
      limit: 1,
      cursor: 1,
    );
    expect(ids(second), ['ds_badge']);
    expect(second['nextCursor'], isNull);
    expect(first['status'], 'ok');
    expect(first.containsKey('diagnostics'), isFalse);
    final detail = catalog.show('ds_button');
    expect(detail['status'], 'partial');
    expect(detail['import'], 'package:ds/ds.dart');
    expect(detail['diagnostics'], ['API partial.']);
  });

  test('missing metadata is unverified, changed inputs mark stale', () {
    fixture.write('lib/ds.dart', '// changed\n');
    final stale = open();
    expect(stale.freshness, 'stale');
    expect(stale.search('')['status'], 'partial');
    expect(stale.show('ds_button')['diagnostics'], hasLength(2));
    File(p.join(fixture.snapshot, 'inputs.json')).deleteSync();
    expect(open().freshness, 'unverified');
    expect(AgentCatalog.open(fixture.snapshot).freshness, 'unverified');
  });

  test(
    'invalid id, missing detail, tamper and index traversal are rejected',
    () {
      final catalog = open();
      expect(
        () => catalog.show('../lib/ds.dart'),
        throwsA(isA<AgentCatalogException>()),
      );
      final detail = File(p.join(fixture.snapshot, 'entries/ds_button.json'));
      detail.writeAsStringSync('{}');
      expect(
        () => catalog.show('ds_button'),
        throwsA(isA<AgentCatalogException>()),
      );
      detail.deleteSync();
      expect(
        () => catalog.show('ds_button'),
        throwsA(
          isA<AgentCatalogException>().having(
            (e) => e.status,
            'status',
            'unavailable',
          ),
        ),
      );
      final index = File(p.join(fixture.snapshot, 'catalog.json'));
      final data = jsonDecode(index.readAsStringSync()) as Map;
      data['entries'][0]['detail'] = '../lib/ds.dart';
      index.writeAsStringSync(jsonEncode(data));
      expect(open, throwsA(isA<AgentCatalogException>()));
    },
  );

  test('size bounds are checked before reading large artifacts', () {
    final detail = File(p.join(fixture.snapshot, 'entries/ds_button.json'));
    final handle = detail.openSync(mode: FileMode.append);
    handle.truncateSync(maxCatalogEntryBytes + 1);
    handle.closeSync();
    expect(
      () => open().show('ds_button'),
      throwsA(isA<AgentCatalogException>()),
    );
    final index = File(p.join(fixture.snapshot, 'catalog.json'));
    final indexHandle = index.openSync(mode: FileMode.append);
    indexHandle.truncateSync(maxCatalogIndexBytes + 1);
    indexHandle.closeSync();
    expect(open, throwsA(isA<AgentCatalogException>()));
  });

  test(
    'trusted workspace rejects links and outside-root requests',
    () {
      final outside = Directory.systemTemp.createTempSync('catalog-outside_');
      addTearDown(() => outside.deleteSync(recursive: true));
      expect(
        () => AgentCatalog.open(outside.path, localRoot: fixture.root.path),
        throwsA(isA<AgentCatalogException>()),
      );
      final detail = File(p.join(fixture.snapshot, 'entries/ds_button.json'));
      detail.deleteSync();
      final target = File(p.join(outside.path, 'detail.json'))
        ..writeAsStringSync('{}');
      Link(detail.path).createSync(target.path);
      expect(
        () => open().show('ds_button'),
        throwsA(isA<AgentCatalogException>()),
      );
      final catalog = Directory(fixture.snapshot);
      catalog.deleteSync(recursive: true);
      Link(catalog.path).createSync(outside.path);
      expect(open, throwsA(isA<AgentCatalogException>()));
    },
    skip: Platform.isWindows
        ? 'Symlink creation requires Windows Developer Mode.'
        : false,
  );
}
