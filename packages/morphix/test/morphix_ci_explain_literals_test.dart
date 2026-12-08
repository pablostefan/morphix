import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_errors.dart';
import 'package:morphix/src/ci/ci_explain.dart';

FileExplanation one(String minus, String plus) => explainFileDiff(
  FileDiff.fromPatch('lib/x.dart', '@@ -1,1 +1,1 @@\n-$minus\n+$plus\n'),
);

/// A GitHub-style patch (hunks only) explained as `lib/x.dart`.
FileExplanation patch(String hunks) =>
    explainFileDiff(FileDiff.fromPatch('lib/x.dart', hunks));

void expectLiteral(
  CodeLiteral l, {
  required String kind,
  required String before,
  required String after,
  String? name,
}) {
  expect(l.kind, kind);
  expect(l.before, before);
  expect(l.after, after);
  if (name != null) expect(l.name, name);
}

void main() {
  group('multi-line values', () {
    const wrapped = '''
@@ -10,3 +10,6 @@
 Container(
-  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
+  padding: EdgeInsets.symmetric(
+    horizontal: 16,
+    vertical: 4,
+  ),
 )
''';

    test('a rewrap without value change is cosmetic', () {
      final f = patch(wrapped);
      expect(f.cosmetic, isTrue);
      expect(f.literals, isEmpty);
      expect(f.otherChanges, isFalse);
    });

    test('a block unwrapped by the formatter is cosmetic too', () {
      final f = patch('''
@@ -10,6 +10,3 @@
 Container(
-  padding: EdgeInsets.symmetric(
-    horizontal: 16,
-    vertical: 4,
-  ),
+  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
 )
''');
      expect(f.cosmetic, isTrue);
      expect(f.literals, isEmpty);
    });

    test('a changed value in a rewrapped block is one literal, one line', () {
      final f = patch('''
@@ -10,3 +10,6 @@
 Container(
-  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
+  padding: EdgeInsets.symmetric(
+    horizontal: 16,
+    vertical: 8,
+  ),
 )
''');
      expect(f.cosmetic, isFalse);
      expect(f.otherChanges, isFalse);
      final l = f.literals.single;
      expectLiteral(
        l,
        kind: LiteralKinds.code,
        name: 'padding',
        before: 'EdgeInsets.symmetric(horizontal: 16, vertical: 4)',
        after: 'EdgeInsets.symmetric(horizontal: 16, vertical: 8)',
      );
      expect(l.baseLine, 11);
      expect(l.line, 11);
    });

    test('the value is shown on one line, without a trailing comma', () {
      final f = patch('''
@@ -10,6 +10,3 @@
 Container(
-  padding: EdgeInsets.symmetric(
-    horizontal: 16,
-    vertical: 4,
-  ),
+  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 28),
 )
''');
      final l = f.literals.single;
      expect(l.before, 'EdgeInsets.symmetric(horizontal: 16, vertical: 4)');
      expect(l.after, 'EdgeInsets.symmetric(horizontal: 16, vertical: 28)');
      expect(l.before, isNot(contains(',)')));
      expect(l.line, 11);
      expect(l.baseLine, 11);
    });

    test(
      'line is the Head line where the changed value is',
      () {
        final f = patch('''
@@ -10,3 +10,6 @@
 Container(
-  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
+  padding: EdgeInsets.symmetric(
+    horizontal: 16,
+    vertical: 8,
+  ),
 )
''');
        expect(f.literals.single.line, 13);
      },
      skip:
          'A0 defect: the literal widens to the whole EdgeInsets call and '
          '`line` is the line of the call (11), not of `vertical: 8` (13)',
    );
  });

  group('comments', () {
    test('a trailing // comment is ignored', () {
      final f = one('  a: 1, // keep', '  a: 1, // keep it');
      expect(f.cosmetic, isTrue);
      expect(f.literals, isEmpty);
    });

    test('/// doc comments are ignored', () {
      final f = one('  /// Old doc.', '  /// New doc.');
      expect(f.cosmetic, isTrue);
      expect(f.literals, isEmpty);
    });

    test('a one-line /* */ comment is ignored', () {
      final f = one('  a: /* old */ 1,', '  a: /* new */ 1,');
      expect(f.cosmetic, isTrue);
      expect(f.literals, isEmpty);
    });

    test('a /* */ comment across lines (opened in the hunk) is ignored', () {
      final f = patch('''
@@ -1,3 +1,3 @@
-/* old
-   text */
+/* new
+   text */
 a: 1,
''');
      expect(f.cosmetic, isTrue);
      expect(f.literals, isEmpty);
    });

    test('a number changing inside a comment is cosmetic', () {
      final f = one('  a: 1, // 12', '  a: 1, // 28');
      expect(f.cosmetic, isTrue);
      expect(f.literals, isEmpty);
      expect(f.otherChanges, isFalse);
    });

    test('a number changing inside a /* */ comment is cosmetic', () {
      final f = one('  a: /* 12 */ 1,', '  a: /* 28 */ 1,');
      expect(f.cosmetic, isTrue);
      expect(f.literals, isEmpty);
    });

    test('a real change next to a comment change keeps only the real one', () {
      final f = one('  a: 1, // x', '  a: 2, // y');
      expect(f.cosmetic, isFalse);
      expectLiteral(
        f.literals.single,
        kind: LiteralKinds.number,
        name: 'a',
        before: '1',
        after: '2',
      );
    });

    test('// inside a string is not a comment', () {
      final f = one("  url: 'http://x',", "  url: 'http://y',");
      expect(f.cosmetic, isFalse);
      expectLiteral(
        f.literals.single,
        kind: LiteralKinds.string,
        name: 'url',
        before: "'http://x'",
        after: "'http://y'",
      );
    });

    test('a string with // followed by a comment change stays cosmetic', () {
      final f = one("  url: 'http://x', // a", "  url: 'http://x', // b");
      expect(f.cosmetic, isTrue);
      expect(f.literals, isEmpty);
    });

    test(
      'a hunk that starts inside an open /* */ ignores its text',
      () {
        final f = patch('''
@@ -5,4 +5,4 @@
   still comment 12
-  a: 1,
+  a: 2,
   end */
''');
        expect(f.cosmetic, isTrue);
        expect(f.literals, isEmpty);
      },
      skip:
          'A0 defect: a hunk starting inside a /* */ opened before the hunk '
          'is tokenized as code; `a: 1` -> `a: 2` is reported as a number '
          'literal instead of being cosmetic',
    );
  });

  group('formatting only', () {
    void cosmetic(String name, String minus, String plus) {
      test(name, () {
        final f = one(minus, plus);
        expect(f.cosmetic, isTrue);
        expect(f.literals, isEmpty);
        expect(f.otherChanges, isFalse);
      });
    }

    cosmetic('spaces', '  a:   1,', '  a: 1,');
    cosmetic('const added', '  child: Text(x),', '  child: const Text(x),');
    cosmetic('const removed', '  child: const Text(x),', '  child: Text(x),');
    cosmetic('new removed', '  child: new Text(x),', '  child: Text(x),');
    cosmetic('trailing comma before )', '  a: foo(1, 2)', '  a: foo(1, 2,)');
    cosmetic(
      'trailing comma removed before )',
      '  a: foo(1, 2,)',
      '  a: foo(1, 2)',
    );

    test('trailing comma added at the end of the block', () {
      final f = patch('''
@@ -1,4 +1,4 @@
 Foo(
-  a: 1,
-  b: 2
+  a: 1,
+  b: 2,
 )
''');
      expect(f.cosmetic, isTrue);
      expect(f.literals, isEmpty);
    });

    test('trailing comma removed at the end of the block', () {
      final f = patch('''
@@ -1,4 +1,4 @@
 Foo(
-  a: 1,
-  b: 2,
+  a: 1,
+  b: 2
 )
''');
      expect(f.cosmetic, isTrue);
      expect(f.literals, isEmpty);
    });

    test('a line break between arguments is cosmetic', () {
      final f = patch('''
@@ -1 +1,4 @@
-Foo(a: 1, b: 2)
+Foo(
+  a: 1,
+  b: 2,
+)
''');
      expect(f.cosmetic, isTrue);
      expect(f.literals, isEmpty);
    });

    test('an import-only diff changes the file without literals', () {
      final f = patch('''
@@ -1,2 +1,2 @@
-import 'a.dart';
+import 'b.dart';
 class A {}
''');
      expect(f.cosmetic, isFalse);
      expect(f.literals, isEmpty);
      expect(f.otherChanges, isTrue);
    });
  });

  group('tokens and enums', () {
    test('design token to another token', () {
      final f = one(
        '  borderRadius: DsRadius.md,',
        '  borderRadius: DsRadius.pill,',
      );
      final l = f.literals.single;
      expectLiteral(
        l,
        kind: LiteralKinds.token,
        name: 'borderRadius',
        before: 'DsRadius.md',
        after: 'DsRadius.pill',
      );
      expect(l.line, 1);
      expect(l.baseLine, 1);
    });

    test('dot shorthand', () {
      final f = one('  borderRadius: .md,', '  borderRadius: .pill,');
      expectLiteral(
        f.literals.single,
        kind: LiteralKinds.token,
        name: 'borderRadius',
        before: '.md',
        after: '.pill',
      );
    });

    test('enum value', () {
      final f = one(
        '  variant: DsVariant.primary,',
        '  variant: DsVariant.danger,',
      );
      expectLiteral(
        f.literals.single,
        kind: LiteralKinds.token,
        name: 'variant',
        before: 'DsVariant.primary',
        after: 'DsVariant.danger',
      );
    });

    test('font weight', () {
      final f = one(
        '  fontWeight: FontWeight.w400,',
        '  fontWeight: FontWeight.w600,',
      );
      expectLiteral(
        f.literals.single,
        kind: LiteralKinds.token,
        name: 'fontWeight',
        before: 'FontWeight.w400',
        after: 'FontWeight.w600',
      );
    });

    test('the token class renamed', () {
      final f = one(
        '  borderRadius: DsRadius.md,',
        '  borderRadius: DsRadii.md,',
      );
      expectLiteral(
        f.literals.single,
        kind: LiteralKinds.token,
        name: 'borderRadius',
        before: 'DsRadius.md',
        after: 'DsRadii.md',
      );
    });

    test('a token inside a call is shown alone', () {
      final f = one(
        '  radius: BorderRadius.circular(DsRadius.md),',
        '  radius: BorderRadius.circular(DsRadius.pill),',
      );
      expectLiteral(
        f.literals.single,
        kind: LiteralKinds.token,
        name: 'radius',
        before: 'DsRadius.md',
        after: 'DsRadius.pill',
      );
    });

    test('a token declaration is a number named after the token', () {
      final f = one(
        '  static const double md = 12;',
        '  static const double md = 28;',
      );
      expectLiteral(
        f.literals.single,
        kind: LiteralKinds.number,
        name: 'md',
        before: '12',
        after: '28',
      );
    });
  });

  group('colors and durations', () {
    void color(
      String name,
      String minus,
      String plus,
      String before,
      String after,
    ) {
      test(name, () {
        final f = one(minus, plus);
        expect(f.otherChanges, isFalse);
        expectLiteral(
          f.literals.single,
          kind: LiteralKinds.color,
          before: before,
          after: after,
        );
      });
    }

    color(
      'Color hex',
      '  color: Color(0xFF2196F3),',
      '  color: Color(0xFF4CAF50),',
      'Color(0xFF2196F3)',
      'Color(0xFF4CAF50)',
    );
    color(
      'Color.fromARGB',
      '  color: Color.fromARGB(255, 33, 150, 243),',
      '  color: Color.fromARGB(255, 76, 175, 80),',
      'Color.fromARGB(255, 33, 150, 243)',
      'Color.fromARGB(255, 76, 175, 80)',
    );
    color(
      'Color.fromRGBO',
      '  color: Color.fromRGBO(33, 150, 243, 1),',
      '  color: Color.fromRGBO(76, 175, 80, 1),',
      'Color.fromRGBO(33, 150, 243, 1)',
      'Color.fromRGBO(76, 175, 80, 1)',
    );
    color(
      'Colors constant',
      '  color: Colors.blue,',
      '  color: Colors.red,',
      'Colors.blue',
      'Colors.red',
    );
    color(
      'Colors shade',
      '  color: Colors.blue.shade200,',
      '  color: Colors.blue.shade400,',
      'Colors.blue.shade200',
      'Colors.blue.shade400',
    );
    color(
      'CupertinoColors',
      '  color: CupertinoColors.systemBlue,',
      '  color: CupertinoColors.systemRed,',
      'CupertinoColors.systemBlue',
      'CupertinoColors.systemRed',
    );
    color(
      'a loose hex constant',
      '  0xFF112233,',
      '  0xFF445566,',
      '0xFF112233',
      '0xFF445566',
    );

    test('a hex constant keeps the declaration name', () {
      final f = one(
        '  static const c = 0xFF112233;',
        '  static const c = 0xFF445566;',
      );
      expectLiteral(
        f.literals.single,
        kind: LiteralKinds.color,
        name: 'c',
        before: '0xFF112233',
        after: '0xFF445566',
      );
    });

    test('the color name is the argument name', () {
      final f = one(
        '  color: Color(0xFF2196F3),',
        '  color: Color(0xFF4CAF50),',
      );
      expect(f.literals.single.name, 'color');
    });

    test('Duration shows the whole call', () {
      final f = one(
        '  duration: Duration(milliseconds: 200),',
        '  duration: Duration(milliseconds: 300),',
      );
      expectLiteral(
        f.literals.single,
        kind: LiteralKinds.duration,
        name: 'duration',
        before: 'Duration(milliseconds: 200)',
        after: 'Duration(milliseconds: 300)',
      );
    });

    test('Duration with const', () {
      final f = one(
        '  duration: const Duration(milliseconds: 200),',
        '  duration: const Duration(milliseconds: 300),',
      );
      expectLiteral(
        f.literals.single,
        kind: LiteralKinds.duration,
        before: 'Duration(milliseconds: 200)',
        after: 'Duration(milliseconds: 300)',
      );
    });

    test('const added while the Duration changes', () {
      final f = one(
        '  duration: Duration(milliseconds: 200),',
        '  duration: const Duration(milliseconds: 300),',
      );
      expectLiteral(
        f.literals.single,
        kind: LiteralKinds.duration,
        before: 'Duration(milliseconds: 200)',
        after: 'Duration(milliseconds: 300)',
      );
    });
  });

  group('props and numbers', () {
    test('a removed prop has a Base line and no Head line', () {
      final f = patch('''
@@ -1,3 +1,2 @@
 Foo(
-  shadow: true,
   child: c,
''');
      final l = f.literals.single;
      expectLiteral(
        l,
        kind: LiteralKinds.propRemoved,
        name: 'shadow',
        before: 'true',
        after: '',
      );
      expect(l.line, isNull);
      expect(l.baseLine, 2);
    });

    test('an added prop has a Head line and no Base line', () {
      final f = patch('''
@@ -1,2 +1,3 @@
 Foo(
+  elevation: 2,
   child: c,
''');
      final l = f.literals.single;
      expectLiteral(
        l,
        kind: LiteralKinds.propAdded,
        name: 'elevation',
        before: '',
        after: '2',
      );
      expect(l.line, 2);
      expect(l.baseLine, isNull);
    });

    test('several removed props are one entry each', () {
      final f = patch('''
@@ -1,5 +1,2 @@
 Foo(
-  shadow: true,
-  elevation: 2,
-  clip: Clip.hardEdge,
   child: c,
''');
      expect(
        [
          for (final l in f.literals)
            '${l.kind}|${l.name}|${l.before}|${l.baseLine}',
        ],
        [
          'prop_removed|shadow|true|2',
          'prop_removed|elevation|2|3',
          'prop_removed|clip|Clip.hardEdge|4',
        ],
      );
      expect(f.literals.every((l) => l.line == null), isTrue);
      expect(f.otherChanges, isFalse);
    });

    test('a negative number is one value', () {
      final f = one('  letterSpacing: -0.5,', '  letterSpacing: 0.5,');
      expectLiteral(
        f.literals.single,
        kind: LiteralKinds.number,
        name: 'letterSpacing',
        before: '-0.5',
        after: '0.5',
      );
    });

    test('a binary minus stays an operator', () {
      final f = one('  width: size - 4,', '  width: size - 8,');
      expectLiteral(
        f.literals.single,
        kind: LiteralKinds.number,
        name: 'width',
        before: '4',
        after: '8',
      );
    });

    test('Offset shows the whole call', () {
      final f = one('  offset: Offset(0, -2),', '  offset: Offset(0, 2),');
      expectLiteral(
        f.literals.single,
        kind: LiteralKinds.code,
        name: 'offset',
        before: 'Offset(0, -2)',
        after: 'Offset(0, 2)',
      );
    });
  });

  group('limits and files', () {
    test('more than maxLiteralsPerFile changes keep only that many', () {
      final b = StringBuffer('@@ -1,25 +1,25 @@\n');
      for (var i = 0; i < maxLiteralsPerFile + 5; i++) {
        b.writeln('-  a$i: ${i + 100},');
        b.writeln('+  a$i: ${i + 200},');
      }
      final f = patch(b.toString());
      expect(f.literals, hasLength(maxLiteralsPerFile));
      expect(f.otherChanges, isTrue);
      expect(f.literals.first.name, 'a0');
      expect(f.literals.last.name, 'a${maxLiteralsPerFile - 1}');
    });

    test('exactly maxLiteralsPerFile changes are not otherChanges', () {
      final b = StringBuffer('@@ -1,20 +1,20 @@\n');
      for (var i = 0; i < maxLiteralsPerFile; i++) {
        b.writeln('-  a$i: ${i + 100},');
        b.writeln('+  a$i: ${i + 200},');
      }
      final f = patch(b.toString());
      expect(f.literals, hasLength(maxLiteralsPerFile));
      expect(f.otherChanges, isFalse);
    });

    test('a new file has no literals', () {
      final f = explainFileDiff(
        FileDiff.fromPatch(
          'lib/x.dart',
          '@@ -0,0 +1,2 @@\n+class A {}\n+class B {}\n',
          change: FileChangeKinds.added,
        ),
      );
      expect(f.change, FileChangeKinds.added);
      expect(f.literals, isEmpty);
      expect(f.cosmetic, isFalse);
      expect(f.otherChanges, isTrue);
    });

    test('a removed file has no literals', () {
      final f = explainFileDiff(
        FileDiff.fromPatch(
          'lib/x.dart',
          '@@ -1,2 +0,0 @@\n-class A {}\n-class B {}\n',
          change: FileChangeKinds.removed,
        ),
      );
      expect(f.change, FileChangeKinds.removed);
      expect(f.literals, isEmpty);
      expect(f.otherChanges, isTrue);
    });

    test('a binary file', () {
      final files = parseUnifiedDiff('''
diff --git a/assets/a.png b/assets/a.png
index 1111111..2222222 100644
Binary files a/assets/a.png and b/assets/a.png differ
''');
      expect(files.single.binary, isTrue);
      final f = explainFileDiff(files.single);
      expect(f.binary, isTrue);
      expect(f.literals, isEmpty);
      expect(f.otherChanges, isTrue);
      expect(f.toJson()['binary'], isTrue);
    });

    test('"No newline at end of file" keeps the line numbers', () {
      final files = parseUnifiedDiff(r'''
diff --git a/lib/x.dart b/lib/x.dart
--- a/lib/x.dart
+++ b/lib/x.dart
@@ -1,2 +1,2 @@
 a
-  w: 1,
\ No newline at end of file
+  w: 2,
\ No newline at end of file
''');
      final lines = files.single.hunks.single.lines;
      expect([for (final l in lines) l.kind], [' ', '-', '+']);
      expect(lines[1].oldLine, 2);
      expect(lines[2].newLine, 2);
      final l = explainFileDiff(files.single).literals.single;
      expectLiteral(
        l,
        kind: LiteralKinds.number,
        name: 'w',
        before: '1',
        after: '2',
      );
      expect(l.line, 2);
      expect(l.baseLine, 2);
    });

    test('a GitHub patch gives the same literals as git diff', () {
      const hunks = '''
@@ -5,3 +5,3 @@
 Foo(
-  a: 1,
+  a: 2,
 )
''';
      final git = explainFileDiff(
        parseUnifiedDiff(
          'diff --git a/lib/x.dart b/lib/x.dart\n'
          'index 1111111..2222222 100644\n'
          '--- a/lib/x.dart\n'
          '+++ b/lib/x.dart\n'
          '$hunks',
        ).single,
      );
      final gh = patch(hunks);
      expect(gh.literals, hasLength(1));
      expect(git.literals, hasLength(1));
      for (final f in [git, gh]) {
        final l = f.literals.single;
        expectLiteral(
          l,
          kind: LiteralKinds.number,
          name: 'a',
          before: '1',
          after: '2',
        );
        expect(l.line, 6);
        expect(l.baseLine, 6);
      }
    });

    test('a rename with similarity and hunks keeps the literals', () {
      final files = parseUnifiedDiff('''
diff --git a/lib/c.dart b/lib/d.dart
similarity index 90%
rename from lib/c.dart
rename to lib/d.dart
--- a/lib/c.dart
+++ b/lib/d.dart
@@ -1,3 +1,3 @@
 Foo(
-  a: 1,
+  a: 2,
 )
''');
      final diff = files.single;
      expect(diff.change, FileChangeKinds.renamed);
      expect(diff.path, 'lib/d.dart');
      expect(diff.oldPath, 'lib/c.dart');
      final f = explainFileDiff(diff);
      expect(f.change, FileChangeKinds.renamed);
      expect(f.path, 'lib/d.dart');
      expectLiteral(
        f.literals.single,
        kind: LiteralKinds.number,
        name: 'a',
        before: '1',
        after: '2',
      );
    });

    test('a pure rename has no literals and is cosmetic', () {
      final files = parseUnifiedDiff('''
diff --git a/lib/c.dart b/lib/d.dart
similarity index 100%
rename from lib/c.dart
rename to lib/d.dart
''');
      final f = explainFileDiff(files.single);
      expect(f.change, FileChangeKinds.renamed);
      expect(f.literals, isEmpty);
      expect(f.cosmetic, isTrue);
    });

    test(
      'a multi-line string literal is read as a string',
      () {
        final f = patch("""
@@ -1,4 +1,4 @@
 a(
-  text: '''hello
-  12 px''',
+  text: '''hello
+  28 px''',
 )
""");
        expect(f.literals.single.kind, LiteralKinds.string);
      },
      skip:
          "A0 defect: a ''' string across lines is tokenized line by line; "
          'the body line `12 px` -> `28 px` is reported as a number literal '
          '(name text, 12 -> 28) instead of one string change',
    );
  });

  group('redaction', () {
    void redacted(String name, String secret) {
      test(name, () {
        final f = one("  k: '$secret',", "  k: 'x',");
        final l = f.literals.single;
        expect(l.kind, LiteralKinds.string);
        expect(l.before, redactedValue);
        expect(l.after, "'x'");
        expect(redactSecrets("'$secret'"), redactedValue);
      });
    }

    redacted('GitHub token', 'ghp_${'a' * 36}');
    redacted('sk- key', 'sk-abcdefghijklmnopqrstuv');
    redacted('AWS access key', 'AKIAABCDEFGHIJKLMNOP');
    redacted('JWT', 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.abc');
    redacted('private key', '-----BEGIN PRIVATE KEY-----');
    redacted('Stripe live key', 'sk_live_${'a' * 24}');
    redacted('Stripe restricted key', 'rk_live_${'a' * 24}');
    redacted('GitLab token', 'glpat-${'a' * 20}');
    redacted('AWS temporary key', 'ASIAABCDEFGHIJKLMNOP');
    redacted('npm token', 'npm_${'a' * 36}');
    redacted('Google OAuth token', 'ya29.${'a' * 40}');
    redacted('long JWT', 'eyJ${'a' * 80}.${'b' * 60}.${'c' * 40}');
    redacted('token starting at column 70', '${'x' * 62}ghp_${'a' * 36}');

    test('a long secret is redacted before the text is cut', () {
      final f = one(
        "  k: 'eyJ${'a' * 80}.${'b' * 60}.${'c' * 40}',",
        "  k: 'x',",
      );
      expect(f.literals.single.before, redactedValue);
      expect(f.literals.single.before, isNot(contains('eyJ')));
    });

    test('URL with user and password', () {
      final f = one("  u: 'https://u:p@host/x',", "  u: 'https://host/x',");
      expect(f.literals.single.before, redactedValue);
      expect(f.literals.single.after, "'https://host/x'");
    });

    test('strings held by secret-looking names', () {
      for (final name in [
        'password',
        'apiKey',
        'clientSecret',
        'accessToken',
        'refresh_token',
        'idToken',
        'sessionToken',
        'apiToken',
        'authToken',
      ]) {
        final f = one("  $name: 'a',", "  $name: 'b',");
        final l = f.literals.single;
        expect(l.name, name);
        expect(l.before, redactedValue, reason: name);
        expect(l.after, redactedValue, reason: name);
      }
    });

    test('token: DsRadius.md is not redacted', () {
      final f = one('  token: DsRadius.md,', '  token: DsRadius.pill,');
      expectLiteral(
        f.literals.single,
        kind: LiteralKinds.token,
        name: 'token',
        before: 'DsRadius.md',
        after: 'DsRadius.pill',
      );
    });

    test("colorToken: 'primary' is not redacted", () {
      final f = one("  colorToken: 'primary',", "  colorToken: 'accent',");
      expectLiteral(
        f.literals.single,
        kind: LiteralKinds.string,
        name: 'colorToken',
        before: "'primary'",
        after: "'accent'",
      );
    });

    test('names that only start with a secret word are not secrets', () {
      for (final name in ['passwordLabel', 'passwordHint', 'secretary']) {
        final f = one("  $name: 'a',", "  $name: 'b',");
        final l = f.literals.single;
        expect(l.before, "'a'", reason: name);
        expect(l.after, "'b'", reason: name);
      }
    });

    test('redactSecrets leaves plain values alone', () {
      expect(redactSecrets('12'), '12');
      expect(redactSecrets("'primary'", name: 'colorToken'), "'primary'");
      expect(redactSecrets('DsRadius.md', name: 'password'), 'DsRadius.md');
      expect(redactSecrets("'x'", name: 'passwordLabel'), "'x'");
      expect(redactSecrets("'x'", name: 'token'), "'x'");
      expect(redactSecrets("'x'", name: 'refreshToken'), redactedValue);
      expect(redactSecrets(''), '');
    });
  });

  group('error code', () {
    test('explain failures are MX-704', () {
      expect(MorphixCiCode.explainFailed.code, 'MX-704');
    });
  });
}
