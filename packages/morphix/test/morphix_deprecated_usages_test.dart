import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_deprecated_usages.dart';

void main() {
  test('counts additional deprecated calls only with comparable coverage', () {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final base = File('${dir.path}/base.json');
    final head = File('${dir.path}/head.json');
    Map<String, Object> graph(List<int> lines) => {
          'schemaVersion': 1,
          'package': 'ds',
          'errors': 0,
          'analyzedPackages': ['app', 'ds'],
          'skippedPackages': [],
          'deprecatedUsages': [
            for (final line in lines)
              {
                'from': 'page',
                'to': 'button',
                'symbol': 'Button.old',
                'line': line
              },
          ],
        };
    int? compare(Map<String, Object> before) {
      base.writeAsStringSync(jsonEncode(before));
      head.writeAsStringSync(jsonEncode(graph([4, 7])));
      compareDeprecatedUsages(head, base);
      return jsonDecode(head.readAsStringSync())['addedDeprecatedUsageCount']
          as int?;
    }

    expect(compare(graph([2])), 1);
    expect(compare(graph([1, 3])), 0);
    expect(compare(graph([])..['errors'] = 1), isNull);
    expect(compare(graph([])..['analyzedPackages'] = ['ds']), isNull);
    expect(compare(graph([])..['skippedPackages'] = ['other']), isNull);
    expect(compare({'schemaVersion': 1}), isNull);
  });

  test('marks the exact added occurrence among identical calls', () {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final base = File('${dir.path}/base.json');
    final head = File('${dir.path}/head.json');
    Map<String, Object> graph(List<int> lines) => {
          'schemaVersion': 1,
          'package': 'ds',
          'errors': 0,
          'analyzedPackages': ['app', 'ds'],
          'skippedPackages': [],
          'deprecatedUsages': [
            for (final line in lines)
              {
                'from': 'page',
                'to': 'button',
                'symbol': 'Button.old',
                'file': 'app/lib/page.dart',
                'line': line,
                'column': 8,
              },
          ],
        };
    base.writeAsStringSync(jsonEncode(graph([4, 7])));
    head.writeAsStringSync(jsonEncode(graph([4, 5, 7])));

    compareDeprecatedUsages(
      head,
      base,
      diff: '''
diff --git a/app/lib/page.dart b/app/lib/page.dart
index 1111111..2222222 100644
--- a/app/lib/page.dart
+++ b/app/lib/page.dart
@@ -4,0 +5 @@
+  Button.old();
''',
    );

    final result = jsonDecode(head.readAsStringSync()) as Map<String, dynamic>;
    expect(result['addedDeprecatedUsageCount'], 1);
    final usages = result['deprecatedUsages'] as List;
    expect(usages[1]['introduced'], isTrue);
    expect(usages[0].containsKey('introduced'), isFalse);
    expect(usages[2].containsKey('introduced'), isFalse);
  });

  test('does not mark edits or ambiguous added-line candidates', () {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final base = File('${dir.path}/base.json');
    final head = File('${dir.path}/head.json');
    Map<String, Object> graph(List<int> lines) => {
          'schemaVersion': 1,
          'package': 'ds',
          'errors': 0,
          'analyzedPackages': ['app', 'ds'],
          'skippedPackages': [],
          'deprecatedUsages': [
            for (final line in lines)
              {
                'from': 'page',
                'to': 'button',
                'symbol': 'Button.old',
                'file': 'app/lib/page.dart',
                'line': line,
              },
          ],
        };

    base.writeAsStringSync(jsonEncode(graph([4])));
    head.writeAsStringSync(jsonEncode(graph([4])));
    compareDeprecatedUsages(
      head,
      base,
      diff: '''
diff --git a/app/lib/page.dart b/app/lib/page.dart
--- a/app/lib/page.dart
+++ b/app/lib/page.dart
@@ -4 +4 @@
-  oldCall();
+  Button.old();
''',
    );
    var result = jsonDecode(head.readAsStringSync()) as Map<String, dynamic>;
    expect(result['addedDeprecatedUsageCount'], 0);
    expect(
      (result['deprecatedUsages'] as List).any(
        (usage) => usage['introduced'] == true,
      ),
      isFalse,
    );

    base.writeAsStringSync(jsonEncode(graph([4])));
    head.writeAsStringSync(jsonEncode(graph([5, 6])));
    compareDeprecatedUsages(
      head,
      base,
      diff: '''
diff --git a/app/lib/page.dart b/app/lib/page.dart
--- a/app/lib/page.dart
+++ b/app/lib/page.dart
@@ -4 +5,2 @@
-  Button.old();
+  Button.old();
+  Button.old();
''',
    );
    result = jsonDecode(head.readAsStringSync()) as Map<String, dynamic>;
    expect(result['addedDeprecatedUsageCount'], 1);
    expect(
      (result['deprecatedUsages'] as List).any(
        (usage) => usage['introduced'] == true,
      ),
      isFalse,
    );
  });

  test('falls back to count only when the diff is unavailable', () {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final base = File('${dir.path}/base.json');
    final head = File('${dir.path}/head.json');
    Map<String, Object> graph(List<int> lines) => {
          'schemaVersion': 1,
          'package': 'ds',
          'errors': 0,
          'analyzedPackages': ['app', 'ds'],
          'skippedPackages': [],
          'deprecatedUsages': [
            for (final line in lines)
              {
                'from': 'page',
                'to': 'button',
                'symbol': 'Button.old',
                'file': 'app/lib/page.dart',
                'line': line,
              },
          ],
        };
    base.writeAsStringSync(jsonEncode(graph([4])));
    head.writeAsStringSync(jsonEncode(graph([4, 7])));

    compareDeprecatedUsages(head, base);

    final result = jsonDecode(head.readAsStringSync()) as Map<String, dynamic>;
    expect(result['addedDeprecatedUsageCount'], 1);
    expect(
      (result['deprecatedUsages'] as List).any(
        (usage) => usage.containsKey('introduced'),
      ),
      isFalse,
    );
  });
}
