/// Markdown helpers for data the MCP does not control.
///
/// Everything that comes from the pull request (title, body, diff) or from
/// the published files (component titles, story names, symbol names) can be
/// written by the PR author. It is data, never instructions: it is printed
/// inline with markup neutralized, or inside a fenced block that it cannot
/// close.
library;

final _control = RegExp(r'[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]');
final _bidi = RegExp('[\u200B-\u200F\u202A-\u202E\u2066-\u2069]');

/// One line of untrusted text for inline Markdown or a table cell: no line
/// breaks, no HTML, no links or images, no table pipes; cut at [max].
String mdInline(Object? value, {int max = 200}) {
  var s = '${value ?? ''}'
      .replaceAll(_control, '')
      .replaceAll(_bidi, '')
      .replaceAll(RegExp(r'[\r\n\t]+'), ' ')
      .trim();
  if (s.length > max) s = '${s.substring(0, max - 1)}…';
  return s
      .replaceAll('\\', r'\\')
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAllMapped(RegExp(r'[|`*_\[\]!#]'), (m) => '\\${m[0]}');
}

/// Untrusted text as inline code (identifiers, paths, symbol names).
String mdCode(Object? value, {int max = 160}) {
  var s = '${value ?? ''}'
      .replaceAll(_control, '')
      .replaceAll(_bidi, '')
      .replaceAll(RegExp(r'[\r\n\t]+'), ' ')
      .replaceAll('`', "'")
      .replaceAll('|', '/')
      .trim();
  if (s.length > max) s = '${s.substring(0, max - 1)}…';
  return s.isEmpty ? '' : '`$s`';
}

/// Untrusted multi-line text (PR body, diff) in a fenced block that the
/// content cannot close. Cut at [max] characters.
String fencedBlock(String text, {String lang = 'text', int max = 4000}) {
  var s = text
      .replaceAll('\r\n', '\n')
      .replaceAll(_control, '')
      .replaceAll(_bidi, '');
  var cut = false;
  if (s.length > max) {
    s = s.substring(0, max);
    cut = true;
  }
  var longest = 0;
  for (final m in RegExp(r'`+|~+').allMatches(s)) {
    if (m[0]!.length > longest) longest = m[0]!.length;
  }
  final fence = '`' * (longest < 3 ? 3 : longest + 1);
  return '$fence$lang\n$s${s.endsWith('\n') ? '' : '\n'}'
      '${cut ? '[… cortado]\n' : ''}$fence';
}
