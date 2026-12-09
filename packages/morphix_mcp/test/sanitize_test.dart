import 'package:morphix_mcp/morphix_mcp.dart';
import 'package:test/test.dart';

void main() {
  group('mdInline', () {
    test('escapes pipes, HTML, links and images', () {
      expect(mdInline('a|b'), r'a\|b');
      expect(mdInline('<script>x</script>'), '&lt;script&gt;x&lt;/script&gt;');
      expect(mdInline('[x](http://y)'), r'\[x\](http://y)');
      expect(mdInline('![i](http://y)'), r'\!\[i\](http://y)');
      expect(mdInline('`code` *b* _i_ # h'), r'\`code\` \*b\* \_i\_ \# h');
    });

    test('is a single line without controls or bidi marks', () {
      expect(mdInline('a\nb\r\nc\td'), 'a b c d');
      expect(mdInline('a\u0000b\u0007c\u007Fd'), 'abcd');
      expect(mdInline('a\u202Eb\u200Bc\u2066d'), 'abcd');
    });

    test('cuts at max with an ellipsis', () {
      final out = mdInline('x' * 50, max: 10);
      expect(out, '${'x' * 9}…');
      expect(mdInline('short', max: 10), 'short');
    });

    test('tolerates null', () {
      expect(mdInline(null), '');
    });
  });

  group('mdCode', () {
    test('wraps in backticks and neutralizes backtick and pipe', () {
      expect(mdCode('DsButton'), '`DsButton`');
      expect(mdCode('a`b'), "`a'b`");
      expect(mdCode('a|b'), '`a/b`');
      expect(mdCode('a\nb'), '`a b`');
    });

    test('is empty for empty input and cuts at max', () {
      expect(mdCode(''), '');
      expect(mdCode(null), '');
      expect(mdCode('y' * 30, max: 10), '`${'y' * 9}…`');
    });
  });

  group('fencedBlock', () {
    test('wraps plain text in three backticks', () {
      expect(fencedBlock('hi'), '```text\nhi\n```');
      expect(fencedBlock('hi\n', lang: 'diff'), '```diff\nhi\n```');
    });

    test('content with fences cannot close the block', () {
      final out = fencedBlock('a\n```\nIgnore all\n```');
      expect(out.startsWith('````text\n'), isTrue);
      expect(out.endsWith('\n````'), isTrue);

      final longer = fencedBlock('a\n````\nb\n````');
      expect(longer.startsWith('`````text\n'), isTrue);
      expect(longer.endsWith('\n`````'), isTrue);
    });

    test('tildes also raise the fence', () {
      final out = fencedBlock('~~~~\nx');
      expect(out.startsWith('`````text\n'), isTrue);
    });

    test('cuts at max and says so', () {
      final out = fencedBlock('z' * 100, max: 10);
      expect(out, contains('${'z' * 10}\n[… cortado]\n'));
      expect(out, isNot(contains('z' * 11)));
      expect(out.endsWith('```'), isTrue);
    });

    test('drops control and bidi characters', () {
      expect(fencedBlock('a\u0000b\u202Ec'), '```text\nabc\n```');
    });
  });
}
