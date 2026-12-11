import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_explain_literals.dart';

void main() {
  CiLiteralExtraction extract(
    String patch, {
    String file = 'lib/ds_button.dart',
    int maxLiterals = 20,
  }) => extractCiLiterals(file: file, patch: patch, maxLiterals: maxLiterals);

  List<List<String>> values(CiLiteralExtraction result) => [
    for (final literal in result.literals) [literal.before, literal.after],
  ];

  group('bounded Dart literal evidence', () {
    test('reads validated hunk line numbers, ignores patch paths', () {
      final prefix = List.filled(39, ' // unchanged').join('\n');
      final middle = List.filled(46, ' // unchanged').join('\n');
      final result = extract('''
diff --git a/untrusted.dart b/untrusted.dart
index abc..def 100644
--- a/untrusted.dart
+++ b/untrusted.dart
@@ -1,90 +1,95 @@
+// added comment
+// added comment
+// added comment
+// added comment
+// added comment
$prefix
   BoxDecoration(
-    color: Color(0xFF123456),
-    borderRadius: BorderRadius.circular(12),
+    color: Color(0xFF112233),
+    borderRadius: BorderRadius.circular(28),
   ),
$middle
-  child: SizedBox(width: 12.5),
+  child: SizedBox(width: 28.0),
''');
      expect(result.hasChanges, isTrue);
      expect(result.hasStructuralChanges, isFalse);
      expect(result.truncated, isFalse);
      expect(values(result), [
        ['Color(0xFF123456)', 'Color(0xFF112233)'],
        ['12', '28'],
        ['12.5', '28.0'],
      ]);
      expect(result.literals[0].toJson(), {
        'file': 'lib/ds_button.dart',
        'line': 46,
        'baseLine': 41,
        'headLine': 46,
        'before': 'Color(0xFF123456)',
        'after': 'Color(0xFF112233)',
        'kind': 'literal',
      });
      expect(result.literals[2].baseLine, 90);
      expect(result.literals[2].headLine, 95);
    });

    test('extracts whole inset expressions including shape changes', () {
      final result = extract('''
@@ -1,4 +1,4 @@
-  padding: const EdgeInsets.all(12),
-  margin: EdgeInsets.symmetric(horizontal: 2, vertical: 4),
-  contentPadding: EdgeInsets.only(top: 1, bottom: 2),
-  outerPadding: EdgeInsets.fromLTRB(1, 2, 3, 4),
+  padding: const EdgeInsets.only(left: 28, right: 28),
+  margin: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
+  contentPadding: EdgeInsets.only(top: 3, bottom: 2),
+  outerPadding: EdgeInsets.fromLTRB(2, 3, 4, 5),
''');
      expect(values(result), [
        ['EdgeInsets.all(12)', 'EdgeInsets.only(left:28,right:28)'],
        [
          'EdgeInsets.symmetric(horizontal:2,vertical:4)',
          'EdgeInsets.symmetric(horizontal:8,vertical:6)',
        ],
        ['EdgeInsets.only(top:1,bottom:2)', 'EdgeInsets.only(top:3,bottom:2)'],
        ['EdgeInsets.fromLTRB(1,2,3,4)', 'EdgeInsets.fromLTRB(2,3,4,5)'],
      ]);
      expect(result.hasStructuralChanges, isFalse);
    });

    test('reports design symbolic references at the same expression', () {
      final result = extract('''
@@ -1,3 +1,3 @@
-  borderRadius: BorderRadius.circular(DsRadius.md),
-  color: DsColors.primary,
-  padding: EdgeInsets.only(top: DsSpacing.md, bottom: 2),
+  borderRadius: BorderRadius.circular(DsRadius.pill),
+  color: DsColors.secondary,
+  padding: EdgeInsets.only(top: DsSpacing.lg, bottom: 2),
''');
      expect(values(result), [
        ['DsRadius.md', 'DsRadius.pill'],
        ['DsColors.primary', 'DsColors.secondary'],
        ['DsSpacing.md', 'DsSpacing.lg'],
      ]);
      expect(result.hasStructuralChanges, isFalse);
    });

    test('allows numeric declarations in known design token files', () {
      final result = extract('''
@@ -1 +1 @@
-  static const double md = 12;
+  static const double md = 28;
''', file: 'lib/tokens/ds_radius.dart');
      expect(values(result), [
        ['12', '28'],
      ]);
      expect(result.hasStructuralChanges, isFalse);
    });

    test('different property names and repeated shapes are not paired', () {
      final result = extract('''
@@ -1,3 +1,3 @@
-  padding: EdgeInsets.all(12),
-  height: 8,
-  height: 16,
+  margin: EdgeInsets.all(28),
+  height: 30,
+  height: 40,
''');
      expect(result.literals, isEmpty);
      expect(result.hasStructuralChanges, isTrue);
    });

    test('pure addition and deletion have no invented counterpart', () {
      final result = extract('''
@@ -1,2 +1,2 @@
+  padding: EdgeInsets.all(12),
   height: 8,
-  width: 28,
''');
      expect(result.literals, isEmpty);
      expect(result.hasStructuralChanges, isTrue);
    });

    test('marks an initializing formal removed in a surviving constructor', () {
      final prefix = List.filled(10, ' // unchanged').join('\n');
      final result = extract('''
@@ -1,14 +1,13 @@
$prefix
   const DsButton({
-    required this.dense,
     this.onPressed,
   });
''');
      expect(result.hasStructuralChanges, isTrue);
      expect(result.literals.single.toJson(), {
        'file': 'lib/ds_button.dart',
        'line': 12,
        'baseLine': 12,
        'headLine': null,
        'before': 'dense',
        'after': '(removed)',
        'kind': 'removedProp',
      });
    });

    test('does not say a property was removed when moved or not proven', () {
      final moved = extract('''
@@ -1,4 +1,3 @@
   const DsButton({
-    required this.dense,
     this.onPressed,
   });
@@ -5,2 +4,3 @@
   const DsOtherWidget({
+    required this.dense,
   });
''');
      expect(moved.literals, isEmpty);
      expect(moved.hasStructuralChanges, isTrue);
      final unknown = extract('''
@@ -1 +0,0 @@
-  required this.dense,
''');
      expect(unknown.literals, isEmpty);
      expect(unknown.hasStructuralChanges, isTrue);
    });

    test('comments and formatting never supply literal values', () {
      final result = extract('''
@@ -1,7 +1,7 @@
-// color: Color(0xFF123456)
+// color: Color(0xFF112233)
   /*
-   * width: 123
+   * width: 456
   */
-  width: 12, // 28
+  width : 12, // 32
-  // DsRadius.md
+  // DsRadius.pill
   height: 14,
''');
      expect(result.hasChanges, isTrue);
      expect(result.hasStructuralChanges, isFalse);
      expect(result.literals, isEmpty);
    });

    test('multiline comments with bare Dart-looking content are ignored', () {
      final result = extract('''
@@ -1,3 +1,3 @@
   /*
-  width: 12,
+  width: 28,
   */
''');
      expect(result.hasChanges, isTrue);
      expect(result.hasStructuralChanges, isFalse);
      expect(result.literals, isEmpty);
    });

    test('literal-looking strings and sensitive values are never evidence', () {
      final result = extract("""
@@ -1,8 +1,8 @@
-  title: 'width: 12, Color(0xFF123456)',
-  final apiKey = 123456;
-  final password = 'sensitive-before';
-  final value = 1234;
-  final pin = 1234;
-  final authorization = DsColors.primary;
-  final label = 4;
-  width: 12, id: 123456,
+  title: 'width: 28, Color(0xFF112233)',
+  final apiKey = 654321;
+  final password = 'sensitive-after';
+  final value = 5678;
+  final pin = 5678;
+  final authorization = DsColors.secondary;
+  final label = 5;
+  width: 28, id: 654321,
""");
      expect(result.hasStructuralChanges, isTrue);
      expect(result.literals, isEmpty);
      expect(jsonEncode(result.literals), '[]');
    });

    test('tracks multiline string payloads across source lines', () {
      final result = extract("""
@@ -1,3 +1,3 @@
   const payload = '''
-  width: 12, color: Color(0xFF123456),
+  width: 28, color: Color(0xFF112233),
   ''';
""");
      expect(result.literals, isEmpty);
      expect(result.hasStructuralChanges, isTrue);
    });

    test('rejects a hunk without its lexical prefix or with a later gap', () {
      final missingPrefix = extract('''
@@ -41 +41 @@
-  width: 12,
+  width: 28,
''');
      expect(missingPrefix.literals, isEmpty);
      expect(missingPrefix.hasStructuralChanges, isTrue);
      expect(missingPrefix.truncated, isTrue);

      final laterGap = extract('''
@@ -1 +1 @@
-  width: 12,
+  width: 28,
@@ -11 +11 @@
-  height: 14,
+  height: 18,
''');
      expect(laterGap.literals, isEmpty);
      expect(laterGap.hasStructuralChanges, isTrue);
      expect(laterGap.truncated, isTrue);
    });

    test('excludes long string payloads and comments across full context', () {
      final filler = List.filled(80, '   payload').join('\n');
      final result = extract("""
@@ -1,86 +1,86 @@
   const documentation = '''
$filler
-  width: 12,
+  width: 28,
   ''';
   /*
-  color: Color(0xFF123456),
+  color: Color(0xFF112233),
   */
""");
      expect(result.literals, isEmpty);
      expect(result.hasStructuralChanges, isTrue);
      expect(result.truncated, isFalse);
    });

    test(
      'preserves string and comment states across contiguous hunk headers',
      () {
        final result = extract("""
@@ -1,2 +1,2 @@
   const documentation = '''
   unchanged
@@ -3,3 +3,3 @@
-  width: 12,
+  width: 28,
   ''';
   height: 4,
""");
        expect(result.literals, isEmpty);
        expect(result.hasStructuralChanges, isTrue);
        expect(result.truncated, isFalse);
      },
    );

    test('nested interpolation expressions cannot expose string contents', () {
      final result = extract(r"""
@@ -1,4 +1,4 @@
   const payload = '${foo(
   '''
-  width: 12,
+  width: 28,
   ''')}';
""");
      expect(result.literals, isEmpty);
      expect(result.hasStructuralChanges, isTrue);
      expect(result.truncated, isFalse);
    });

    test('unknown and truncated patches fail closed', () {
      final malformed = extract('''
@@ -1,2 +1,2 @@
-  width: 12,
+  width: 28,
''');
      expect(malformed.literals, isEmpty);
      expect(malformed.hasStructuralChanges, isTrue);
      expect(malformed.truncated, isTrue);

      final huge = extract('x' * (256 * 1024 + 1));
      expect(huge.literals, isEmpty);
      expect(huge.hasStructuralChanges, isTrue);
      expect(huge.truncated, isTrue);

      final notCode = extract('Binary files differ', file: 'image.png');
      expect(notCode.literals, isEmpty);
      expect(notCode.hasStructuralChanges, isTrue);

      final empty = extract('');
      expect(empty.hasChanges, isFalse);
      expect(empty.hasStructuralChanges, isFalse);
      expect(empty.truncated, isFalse);
    });

    test('does not reinterpret arbitrary hex as a number', () {
      final result = extract('''
@@ -1,2 +1,2 @@
-  width: 0xABCD,
-  padding: EdgeInsets.all(0x1234),
+  width: 0xFFFF,
+  padding: EdgeInsets.all(0xABCD),
''');
      expect(result.literals, isEmpty);
      expect(result.hasStructuralChanges, isTrue);
    });

    test('limits evidence even if all pairs are valid', () {
      final result = extract('''
@@ -1,2 +1,2 @@
-  padding: EdgeInsets.all(12),
-  width: 2,
+  padding: EdgeInsets.all(28),
+  width: 4,
''', maxLiterals: 1);
      expect(result.literals, hasLength(1));
      expect(result.truncated, isTrue);
      expect(result.hasChanges, isTrue);
    });
  });
}
