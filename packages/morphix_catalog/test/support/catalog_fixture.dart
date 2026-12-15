import 'dart:convert';
import 'dart:io';

import 'package:morphix_catalog/catalog_support.dart';
import 'package:path/path.dart' as p;

/// A small portable catalog fixture with explicit local provenance. Uses the
/// format contract without depending on the Flutter SDK or executing DS code.
class CatalogFixture {
  CatalogFixture({String? revision})
      : root = Directory.systemTemp.createTempSync('morphix_catalog_') {
    write('lib/ds.dart', sourceText);
    final files = {'lib/ds.dart': catalogDigest(sourceText)};
    final digest = catalogInputDigest(['lib'], files);
    final source = <String, Object?>{
      'origin': 'workspace',
      'package': 'ds',
      'packages': ['ds'],
      'revision': revision,
      'dirty': revision == null ? null : false,
      'inputDigest': digest,
      'digestAlgorithm': 'sha256',
    };
    final entries = <AgentJson>[];
    for (final id in ['ds_badge', 'ds_button', 'checkout']) {
      final name = switch (id) {
        'ds_badge' => 'DsBadge',
        'ds_button' => 'DsButton',
        _ => 'checkoutPreview',
      };
      final kind = id == 'checkout' ? 'preview' : 'component';
      final description = switch (id) {
        'ds_badge' => 'Secondary button',
        'ds_button' => 'Primary action button',
        _ => 'Checkout page',
      };
      final detail = <String, Object?>{
        'schemaVersion': agentCatalogSchemaVersion,
        'status': 'partial',
        'source': source,
        'id': id,
        'name': name,
        'kind': kind,
        'title': name,
        'description': description,
        'import': 'package:ds/ds.dart',
        'diagnostics': ['API partial.'],
      };
      final encoded = jsonEncode(detail);
      final path = 'entries/$id.json';
      write('$agentCatalogRelativePath/$path', encoded);
      entries.add({
        'id': id,
        'kind': kind,
        'name': name,
        'title': name,
        'description': description,
        'import': 'package:ds/ds.dart',
        'detail': path,
        'detailDigest': catalogDigest(encoded),
      });
    }
    write(
      '$agentCatalogRelativePath/catalog.json',
      jsonEncode({
        'schemaVersion': agentCatalogSchemaVersion,
        'status': 'partial',
        'source': source,
        'entries': entries,
      }),
    );
    write(
      '$agentCatalogRelativePath/inputs.json',
      jsonEncode({
        'schemaVersion': agentCatalogSchemaVersion,
        'inputDigest': digest,
        'widgetsDirs': ['lib'],
        'scanned': ['lib/ds.dart'],
        'files': files,
      }),
    );
  }

  static const sourceText = '// No executed widget source.\n';
  final Directory root;
  String get snapshot => p.join(root.path, agentCatalogRelativePath);

  File write(String relative, String text) => File(p.join(root.path, relative))
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(text);

  void dispose() => root.deleteSync(recursive: true);
}
