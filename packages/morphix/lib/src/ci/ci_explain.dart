/// Explain axis of the PR review, deterministic part (phase A0 of
/// `docs/plans/ai-pr-context.md`).
///
/// For each changed or affected component it builds the evidence package
/// (visual facts of `morphix-diff/report.json`, the impact path of the graph
/// when it ran, the unified diff of the files that explain the change) and a
/// deterministic explanation: the literal values that went from Base to Head
/// (numbers, colors, durations, token names, added and removed props).
///
/// No model is called here. The AI phase (A1) only rewrites what this file
/// computed; CI, the `/morphix explain` command and the MCP share this core.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'ai/narrate.dart';
import 'ci_diff.dart';
import 'ci_errors.dart';
import 'ci_cross.dart';
import 'ci_impact.dart';
import 'ci_report.dart';
import 'ci_review.dart';
import 'ci_tokens.dart';
import 'ci_triage.dart';

/// Folder of the explain axis in the Head preview, next to the manifest.
const explainDirName = 'morphix-explain';

/// File written in [explainDirName].
const explainFileName = 'explain.json';

/// Stays 1: fields added by the AI phases are optional.
const explainSchemaVersion = 1;

// ---------------------------------------------------------------------------
// Unified diff
// ---------------------------------------------------------------------------

/// One line of a diff hunk. [kind] is `' '` (context), `'-'` or `'+'`.
class DiffLine {
  const DiffLine(this.kind, this.text, {this.oldLine, this.newLine});

  final String kind;
  final String text;

  /// Line number in the Base file (context and `-` lines).
  final int? oldLine;

  /// Line number in the Head file (context and `+` lines).
  final int? newLine;
}

class DiffHunk {
  const DiffHunk({
    required this.oldStart,
    required this.newStart,
    required this.lines,
  });

  final int oldStart;
  final int newStart;
  final List<DiffLine> lines;
}

/// How a file changed in the diff.
abstract final class FileChangeKinds {
  static const added = 'added';
  static const modified = 'modified';
  static const removed = 'removed';
  static const renamed = 'renamed';
}

/// The diff of one file. [path] is the Head path (the Base path for a
/// removed file), relative to the repository root.
class FileDiff {
  const FileDiff({
    required this.path,
    this.oldPath,
    this.change = FileChangeKinds.modified,
    this.hunks = const [],
    this.binary = false,
  });

  /// A file from a GitHub `pulls/{n}/files` entry, whose `patch` has only
  /// the hunks (no `diff --git` header). Used by the modes without checkout.
  factory FileDiff.fromPatch(
    String path,
    String patch, {
    String change = FileChangeKinds.modified,
    String? oldPath,
  }) =>
      FileDiff(
        path: path,
        oldPath: oldPath,
        change: change,
        hunks: _parseHunks(const LineSplitter().convert(patch), 0).hunks,
      );

  final String path;
  final String? oldPath;

  /// One of [FileChangeKinds].
  final String change;
  final List<DiffHunk> hunks;
  final bool binary;
}

final _hunkHeader = RegExp(r'^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@');

/// Parses the output of `git diff` (several files, `diff --git` headers).
/// Unknown lines are skipped, so a partial or truncated diff still parses.
List<FileDiff> parseUnifiedDiff(String text) {
  final lines = const LineSplitter().convert(text);
  final files = <FileDiff>[];
  var i = 0;
  while (i < lines.length) {
    final line = lines[i];
    if (!line.startsWith('diff --git ') && !line.startsWith('--- ')) {
      i++;
      continue;
    }
    String? oldPath;
    String? newPath;
    var change = FileChangeKinds.modified;
    var binary = false;
    if (line.startsWith('diff --git ')) {
      final paths = _gitHeaderPaths(line.substring('diff --git '.length));
      oldPath = paths.$1;
      newPath = paths.$2;
      i++;
    }
    // Extended header lines until the first hunk or the next file.
    while (i < lines.length &&
        !lines[i].startsWith('@@') &&
        !lines[i].startsWith('diff --git ')) {
      final h = lines[i];
      if (h.startsWith('new file mode')) {
        change = FileChangeKinds.added;
      } else if (h.startsWith('deleted file mode')) {
        change = FileChangeKinds.removed;
      } else if (h.startsWith('rename from ')) {
        oldPath = _unquote(h.substring('rename from '.length));
        change = FileChangeKinds.renamed;
      } else if (h.startsWith('rename to ')) {
        newPath = _unquote(h.substring('rename to '.length));
        change = FileChangeKinds.renamed;
      } else if (h.startsWith('Binary files ') || h == 'GIT binary patch') {
        binary = true;
      } else if (h.startsWith('--- ')) {
        final p = _stripPrefix(h.substring(4));
        if (p == null) {
          change = FileChangeKinds.added;
        } else {
          oldPath = p;
        }
      } else if (h.startsWith('+++ ')) {
        final p = _stripPrefix(h.substring(4));
        if (p == null) {
          change = FileChangeKinds.removed;
        } else {
          newPath = p;
        }
      }
      i++;
    }
    final parsed = _parseHunks(lines, i);
    i = parsed.next;
    final path = change == FileChangeKinds.removed
        ? (oldPath ?? newPath)
        : (newPath ?? oldPath);
    if (path == null) continue;
    files.add(
      FileDiff(
        path: path,
        oldPath: change == FileChangeKinds.renamed ? oldPath : null,
        change: change,
        hunks: parsed.hunks,
        binary: binary,
      ),
    );
  }
  return files;
}

/// Hunks from [start] until a line that is not part of a hunk.
({List<DiffHunk> hunks, int next}) _parseHunks(List<String> lines, int start) {
  final hunks = <DiffHunk>[];
  var i = start;
  while (i < lines.length) {
    final m = _hunkHeader.firstMatch(lines[i]);
    if (m == null) {
      // A blank line between hunks of a patch is harmless; anything else
      // (the next file's header) ends the file and is left for the caller.
      if (lines[i].trim().isNotEmpty) break;
      i++;
      continue;
    }
    var oldNo = int.parse(m.group(1)!);
    var newNo = int.parse(m.group(3)!);
    var oldLeft = int.parse(m.group(2) ?? '1');
    var newLeft = int.parse(m.group(4) ?? '1');
    final hunk = DiffHunk(oldStart: oldNo, newStart: newNo, lines: []);
    i++;
    while (i < lines.length && (oldLeft > 0 || newLeft > 0)) {
      final l = lines[i];
      if (l.startsWith(r'\')) {
        i++; // "\ No newline at end of file"
        continue;
      }
      final kind = l.isEmpty ? ' ' : l[0];
      final text = l.isEmpty ? '' : l.substring(1);
      if (kind == '-' && oldLeft > 0) {
        hunk.lines.add(DiffLine('-', text, oldLine: oldNo++));
        oldLeft--;
      } else if (kind == '+' && newLeft > 0) {
        hunk.lines.add(DiffLine('+', text, newLine: newNo++));
        newLeft--;
      } else if (kind == ' ' && oldLeft > 0 && newLeft > 0) {
        hunk.lines.add(DiffLine(' ', text, oldLine: oldNo++, newLine: newNo++));
        oldLeft--;
        newLeft--;
      } else {
        break; // Malformed or truncated hunk.
      }
      i++;
    }
    while (i < lines.length && lines[i].startsWith(r'\')) {
      i++;
    }
    hunks.add(hunk);
  }
  return (hunks: hunks, next: i);
}

(String?, String?) _gitHeaderPaths(String rest) {
  // `a/x b/y`, possibly quoted. Paths with " b/" inside are ambiguous; the
  // `---`/`+++` lines that follow fix them.
  final quoted = RegExp(r'^"(a/(?:[^"\\]|\\.)*)" "(b/(?:[^"\\]|\\.)*)"$');
  final q = quoted.firstMatch(rest);
  if (q != null) {
    return (_stripPrefix('"${q.group(1)}"'), _stripPrefix('"${q.group(2)}"'));
  }
  final split = rest.indexOf(' b/');
  if (!rest.startsWith('a/') || split < 0) return (null, null);
  return (rest.substring(2, split), rest.substring(split + 3));
}

String _unquote(String p) {
  final t = p.trim();
  if (t.length >= 2 && t.startsWith('"') && t.endsWith('"')) {
    return t
        .substring(1, t.length - 1)
        .replaceAll(r'\"', '"')
        .replaceAll(r'\\', r'\');
  }
  return t;
}

/// `a/x` or `b/x` to `x`; null for `/dev/null`.
String? _stripPrefix(String p) {
  var t = _unquote(p.split('\t').first);
  if (t == '/dev/null') return null;
  if (t.startsWith('a/') || t.startsWith('b/')) t = t.substring(2);
  return t;
}

// ---------------------------------------------------------------------------
// Literal extraction
// ---------------------------------------------------------------------------

/// Kinds of [CodeLiteral].
abstract final class LiteralKinds {
  static const number = 'number';
  static const color = 'color';
  static const duration = 'duration';

  /// A design token or enum value (`DsRadius.md`, `Colors.blue`).
  static const token = 'token';
  static const string = 'string';
  static const propAdded = 'prop_added';
  static const propRemoved = 'prop_removed';

  /// Any other code that changed, shown as is (short).
  static const code = 'code';
}

/// A value that went from [before] (Base) to [after] (Head).
class CodeLiteral {
  const CodeLiteral({
    required this.file,
    required this.kind,
    required this.before,
    required this.after,
    this.line,
    this.baseLine,
    this.name,
    this.call,
  });

  final String file;

  /// Head text of the short `SizedBox(…)` or `Gap(…)` call that holds the
  /// value, when only an argument of it changed (`SizedBox(height: 12)` for
  /// `DsSpacing.md → 12`): the bare number does not say it is a gap. Read
  /// by the token check (A0.6); not written to `explain.json`.
  final String? call;

  /// Head line; null when the value was only removed.
  final int? line;

  /// Base line; null when the value was only added.
  final int? baseLine;

  /// One of [LiteralKinds].
  final String kind;

  /// Named argument or declaration the value belongs to (`borderRadius`,
  /// `md`), when one is found right before it.
  final String? name;
  final String before;
  final String after;

  Map<String, Object?> toJson() => {
        'file': file,
        if (line != null) 'line': line,
        if (baseLine != null) 'baseLine': baseLine,
        'kind': kind,
        if (name != null) 'name': name,
        'before': before,
        'after': after,
      };
}

/// What the diff of one file says.
class FileExplanation {
  const FileExplanation({
    required this.path,
    required this.change,
    this.cosmetic = false,
    this.literals = const [],
    this.otherChanges = false,
    this.binary = false,
  });

  final String path;

  /// One of [FileChangeKinds].
  final String change;

  /// Only comments, whitespace or formatting changed.
  final bool cosmetic;
  final List<CodeLiteral> literals;

  /// Code changed in a way no literal describes (large or structural edit).
  final bool otherChanges;
  final bool binary;

  Map<String, Object?> toJson() => {
        'path': path,
        'change': change,
        'cosmetic': cosmetic,
        if (otherChanges) 'otherChanges': true,
        if (binary) 'binary': true,
      };
}

/// Literals kept per file (the rest is summarized as [FileExplanation.otherChanges]).
const maxLiteralsPerFile = 20;

/// Change blocks with more tokens than this on one side are not aligned
/// token by token (cost); they count as [FileExplanation.otherChanges].
const _maxBlockTokens = 800;

/// Longest text of one side of a literal.
const _maxLiteralLength = 80;

/// Shown instead of a value that looks like a secret.
const redactedValue = '[redacted]';

/// Values that look like credentials: provider key prefixes, private keys,
/// JWTs and URLs with a user and password.
final _secretPattern = RegExp(
  r'(gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}'
  r'|sk-[A-Za-z0-9_-]{16,}|[sr]k_live_[A-Za-z0-9]{16,}'
  r'|glpat-[A-Za-z0-9_-]{16,}|(?:AKIA|ASIA)[0-9A-Z]{16}'
  r'|AIza[0-9A-Za-z_-]{30,}|npm_[A-Za-z0-9]{20,}|ya29\.[A-Za-z0-9_-]{16,}'
  r'|xox[abposr]-[A-Za-z0-9-]{10,}|-----BEGIN [A-Z ]*PRIVATE KEY'
  r'|eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}'
  r'|[a-z][a-z0-9+.-]*://[^/\s:@]+:[^/\s@]+@)',
);

/// Names whose string values are never shown. Anchored at the end, so
/// `passwordLabel` and `colorToken` are not secrets but `clientSecret` and
/// `refreshToken` are.
final _secretName = RegExp(
  r'(secret(_?key)?|passw(or)?d|api_?key|access_?key|private_?key'
  r'|credential|(auth|access|refresh|id|session|api)_?token|bearer(_?token)?)'
  r's?$',
  caseSensitive: false,
);

/// [value] or [redactedValue] when it looks like a secret, or is a string
/// held by a secret-looking [name]. The literals go to the PR comment and
/// to the published `explain.json`, so nothing secret-shaped leaves as is.
String redactSecrets(String value, {String? name}) {
  if (value.isEmpty) return value;
  if (_secretPattern.hasMatch(value)) return redactedValue;
  final quoted = RegExp('^r?[\'"]').hasMatch(value);
  if (quoted && name != null && _secretName.hasMatch(name)) {
    return redactedValue;
  }
  return value;
}

/// String literal assigned to a secret-looking name on one line:
/// `apiKey = 'x'`, `password: "x"`, `"clientSecret": "x"`.
final _secretAssignment = RegExp(
  r'''([A-Za-z_][A-Za-z0-9_]*)(["']?\s*[:=]\s*r?)(['"])((?:\\.|(?!\3).)*)\3''',
);

/// [text] (a source line, a log message) with every secret-shaped value of
/// [redactSecrets] replaced by [redactedValue]: credential patterns anywhere
/// in the text, and string literals assigned to secret-looking names. Used
/// on every diff line before it is sent to an AI provider.
String redactSecretsInText(String text) {
  if (text.isEmpty) return text;
  var out = text.replaceAll(_secretPattern, redactedValue);
  out = out.replaceAllMapped(_secretAssignment, (m) {
    final name = m.group(1)!;
    if (!_secretName.hasMatch(name)) return m.group(0)!;
    return '$name${m.group(2)}${m.group(3)}$redactedValue${m.group(3)}';
  });
  return out;
}

/// Reads the literal Base → Head values from the diff of one file.
FileExplanation explainFileDiff(FileDiff diff) {
  if (diff.binary) {
    return FileExplanation(
      path: diff.path,
      change: diff.change,
      binary: true,
      otherChanges: true,
    );
  }
  if (diff.change == FileChangeKinds.added ||
      diff.change == FileChangeKinds.removed) {
    // A whole new or deleted file has no "before → after" values.
    return FileExplanation(
      path: diff.path,
      change: diff.change,
      otherChanges: diff.hunks.isNotEmpty,
    );
  }
  final literals = <CodeLiteral>[];
  final seen = <String>{};
  var anyReal = false;
  var other = false;
  for (final hunk in diff.hunks) {
    final oldSide = _Tokenizer();
    final newSide = _Tokenizer();
    final removed = <_Tok>[];
    final added = <_Tok>[];
    var inBlock = false;

    void flush() {
      if (!inBlock) return;
      inBlock = false;
      final a = List<_Tok>.of(removed);
      final b = List<_Tok>.of(added);
      removed.clear();
      added.clear();
      // Comments, whitespace, formatting, `const`, trailing commas.
      if (_sameTexts(a, b) ||
          _sameTexts(_withoutFormatNoise(a), _withoutFormatNoise(b))) {
        return;
      }
      anyReal = true;
      if (a.length > _maxBlockTokens || b.length > _maxBlockTokens) {
        other = true;
        return;
      }
      final found = _literalsOf(diff.path, a, b);
      if (found.isEmpty) other = true;
      for (final l in found) {
        if (seen.add('${l.kind}|${l.name}|${l.before}|${l.after}')) {
          if (literals.length < maxLiteralsPerFile) {
            literals.add(l);
          } else {
            other = true;
          }
        }
      }
    }

    for (final line in hunk.lines) {
      switch (line.kind) {
        case '-':
          inBlock = true;
          removed.addAll(oldSide.tokenize(line.text, line.oldLine ?? 0));
        case '+':
          inBlock = true;
          added.addAll(newSide.tokenize(line.text, line.newLine ?? 0));
        default:
          flush();
          oldSide.tokenize(line.text, line.oldLine ?? 0);
          newSide.tokenize(line.text, line.newLine ?? 0);
      }
    }
    flush();
  }
  return FileExplanation(
    path: diff.path,
    change: diff.change,
    cosmetic: !anyReal,
    literals: literals,
    otherChanges: other,
  );
}

/// Token of a Dart line. [text] of identifiers keeps the dots
/// (`DsRadius.md`, `EdgeInsets.all`, `.pill`).
class _Tok {
  const _Tok(this.text, this.type, this.line, {this.spaceBefore = false});

  final String text;

  /// `i` identifier, `n` number, `s` string, `p` punctuation.
  final String type;
  final int line;
  final bool spaceBefore;

  bool get isIdent => type == 'i';
  bool get isNumber => type == 'n';
}

/// Splits Dart lines into tokens, skipping comments (also `/* */` across
/// lines) and whitespace. Strings across lines are rare in widget code and
/// are taken line by line.
class _Tokenizer {
  var _inBlockComment = false;

  static final _ident = RegExp(
    r'\.?[A-Za-z_$][A-Za-z0-9_$]*(?:\??\.[A-Za-z_$][A-Za-z0-9_$]*)*',
  );
  static final _number = RegExp(
    r'0[xX][0-9a-fA-F]+|\d+(?:\.\d+)?(?:[eE][+-]?\d+)?',
  );
  static final _digit = RegExp(r'\d');

  /// Whether `-` after [prev] starts a negative number: at the start of a
  /// line, after punctuation other than a closing bracket, or after
  /// `return`.
  static bool _unaryAfter(_Tok? prev) =>
      prev == null ||
      (prev.type == 'p' && prev.text != ')' && prev.text != ']') ||
      prev.text == 'return';

  List<_Tok> tokenize(String text, int line) {
    final out = <_Tok>[];
    var i = 0;
    var space = true;
    while (i < text.length) {
      if (_inBlockComment) {
        final end = text.indexOf('*/', i);
        if (end < 0) return out;
        _inBlockComment = false;
        i = end + 2;
        space = true;
        continue;
      }
      final c = text[i];
      if (c == ' ' || c == '\t' || c == '\r') {
        i++;
        space = true;
        continue;
      }
      if (text.startsWith('//', i)) return out;
      if (text.startsWith('/*', i)) {
        _inBlockComment = true;
        i += 2;
        continue;
      }
      // Strings, including r'' and the closing quote; a string not closed on
      // this line runs to its end.
      final raw = (c == 'r' || c == 'R') &&
          i + 1 < text.length &&
          (text[i + 1] == "'" || text[i + 1] == '"');
      if (c == "'" || c == '"' || raw) {
        final q = raw ? text[i + 1] : c;
        final triple = text.startsWith('$q$q$q', raw ? i + 1 : i);
        final open = (raw ? i + 1 : i) + (triple ? 3 : 1);
        var j = open;
        final close = triple ? '$q$q$q' : q;
        while (j < text.length && !text.startsWith(close, j)) {
          if (!raw && text[j] == r'\') j++;
          j++;
        }
        j = math.min(text.length, j + close.length);
        out.add(_Tok(text.substring(i, j), 's', line, spaceBefore: space));
        i = j;
        space = false;
        continue;
      }
      // A unary minus belongs to its number (`-0.5 → 0.5` is a value, not a
      // lone operator); after an operand it stays a binary operator.
      final unary = c == '-' &&
          i + 1 < text.length &&
          _digit.hasMatch(text[i + 1]) &&
          _unaryAfter(out.isEmpty ? null : out.last);
      final num = _number.matchAsPrefix(text, unary ? i + 1 : i);
      if (num != null && (unary || _digit.hasMatch(c))) {
        out.add(
          _Tok(
            '${unary ? '-' : ''}${num.group(0)!}',
            'n',
            line,
            spaceBefore: space,
          ),
        );
        i = num.end;
        space = false;
        continue;
      }
      final id = _ident.matchAsPrefix(text, i);
      if (id != null) {
        out.add(_Tok(id.group(0)!, 'i', line, spaceBefore: space));
        i = id.end;
        space = false;
        continue;
      }
      out.add(_Tok(c, 'p', line, spaceBefore: space));
      i++;
      space = false;
    }
    return out;
  }
}

/// [toks] (one side of a change block) without what never changes pixels:
/// `const`/`new` and trailing commas, the ones added or removed by
/// `dart format` (before a closing bracket or at the end of the block).
List<_Tok> _withoutFormatNoise(List<_Tok> toks) => [
      for (var i = 0; i < toks.length; i++)
        if (!(toks[i].type == 'i' &&
                (toks[i].text == 'const' || toks[i].text == 'new')) &&
            !(toks[i].type == 'p' &&
                toks[i].text == ',' &&
                (i + 1 == toks.length ||
                    (toks[i + 1].type == 'p' &&
                        ')]}'.contains(toks[i + 1].text)))))
          toks[i],
    ];

bool _sameTexts(List<_Tok> a, List<_Tok> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i].text != b[i].text) return false;
  }
  return true;
}

/// A run of tokens that differ: `a[aStart, aEnd)` became `b[bStart, bEnd)`.
class _Region {
  _Region(this.aStart, this.aEnd, this.bStart, this.bEnd);

  int aStart;
  int aEnd;
  int bStart;
  int bEnd;
}

/// Regions where [a] and [b] differ, from their longest common subsequence.
List<_Region> _diffRegions(List<_Tok> a, List<_Tok> b) {
  final n = a.length;
  final m = b.length;
  final w = m + 1;
  // lcs[i][j] = LCS length of a[i..] and b[j..].
  final lcs = List<int>.filled((n + 1) * w, 0);
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      lcs[i * w + j] = a[i].text == b[j].text
          ? lcs[(i + 1) * w + j + 1] + 1
          : math.max(lcs[(i + 1) * w + j], lcs[i * w + j + 1]);
    }
  }
  final regions = <_Region>[];
  var i = 0;
  var j = 0;
  _Region? open;
  void close() {
    if (open != null) regions.add(open!);
    open = null;
  }

  while (i < n || j < m) {
    if (i < n && j < m && a[i].text == b[j].text) {
      close();
      i++;
      j++;
    } else if (j < m &&
        (i >= n || lcs[i * w + j + 1] >= lcs[(i + 1) * w + j])) {
      open ??= _Region(i, i, j, j);
      open!.bEnd = ++j;
      open!.aEnd = i;
    } else {
      open ??= _Region(i, i, j, j);
      open!.aEnd = ++i;
      open!.bEnd = j;
    }
  }
  close();
  return regions;
}

/// Value types whose whole constructor call is shown (`Color(0xFF…)`,
/// `EdgeInsets.all(8)`), as the call says more than the bare number.
const _valueTypes = {
  'Color',
  'EdgeInsets',
  'EdgeInsetsDirectional',
  'BorderRadius',
  'BorderRadiusDirectional',
  'Radius',
  'Duration',
  'Offset',
  'Size',
  'BoxConstraints',
  'Alignment',
  'AlignmentDirectional',
  'FontWeight',
};

/// Tokens that never change pixels alone.
const _noise = {'const', 'final', 'var', 'late', 'new', 'required'};

const _directives = {'import', 'export', 'part', 'library'};

List<CodeLiteral> _literalsOf(String file, List<_Tok> a, List<_Tok> b) {
  final regions = _diffRegions(a, b);
  // Widen regions to whole value calls, then merge the ones that overlap.
  for (final r in regions) {
    _expandToValueCall(r, a, b);
  }
  regions.sort((x, y) => x.bStart.compareTo(y.bStart));
  final merged = <_Region>[];
  for (final r in regions) {
    final last = merged.isEmpty ? null : merged.last;
    if (last != null &&
        (r.aStart < last.aEnd ||
            r.bStart < last.bEnd ||
            (r.aStart == r.aEnd && r.bStart < last.bEnd) ||
            (r.bStart == r.bEnd && r.aStart < last.aEnd))) {
      last
        ..aStart = math.min(last.aStart, r.aStart)
        ..aEnd = math.max(last.aEnd, r.aEnd)
        ..bStart = math.min(last.bStart, r.bStart)
        ..bEnd = math.max(last.bEnd, r.bEnd);
    } else {
      merged.add(r);
    }
  }

  final out = <CodeLiteral>[];
  for (final r in merged) {
    final before = a.sublist(r.aStart, r.aEnd);
    final after = b.sublist(r.bStart, r.bEnd);
    if (_isNoise(before) && _isNoise(after)) continue;
    if ((before.isNotEmpty && _inDirective(a, r.aStart)) ||
        (after.isNotEmpty && _inDirective(b, r.bStart))) {
      continue;
    }
    if (before.isEmpty || after.isEmpty) {
      final added = before.isEmpty;
      final toks = added ? after : before;
      final ctx = added ? b : a;
      final start = added ? r.bStart : r.aStart;
      for (final part in _splitTopLevel(toks)) {
        if (_isNoise(part)) continue;
        final name = _propName(part);
        final value = name == null ? part : _trimEdges(part.sublist(2));
        final label = name ?? _nameBefore(ctx, start);
        final text = _clip(redactSecrets(_render(value), name: label));
        if (text.isEmpty && name == null) continue;
        out.add(
          CodeLiteral(
            file: file,
            line: added ? part.first.line : null,
            baseLine: added ? null : part.first.line,
            kind: name == null
                ? LiteralKinds.code
                : (added ? LiteralKinds.propAdded : LiteralKinds.propRemoved),
            name: label,
            before: added ? '' : text,
            after: added ? text : '',
          ),
        );
      }
      continue;
    }
    final bt = _render(_trimEdges(before));
    final at = _render(_trimEdges(after));
    if (bt == at) continue;
    final name = _nameBefore(b, r.bStart);
    final call = _gapCall(b, r.bStart, r.bEnd);
    out.add(
      CodeLiteral(
        file: file,
        line: after.first.line,
        baseLine: before.first.line,
        kind: _kindOf(before, after, b, r.bStart),
        name: name,
        before: _clip(redactSecrets(bt, name: name)),
        after: _clip(redactSecrets(at, name: name)),
        call: call == null ? null : redactSecrets(call),
      ),
    );
  }
  return out;
}

/// Whether `toks[index]` belongs to an `import`, `export`, `part` or
/// `library` statement: its first token follows the previous `;`, `{` or `}`.
bool _inDirective(List<_Tok> toks, int index) {
  var k = index;
  while (
      k > 0 && !(toks[k - 1].type == 'p' && ';{}'.contains(toks[k - 1].text))) {
    k--;
  }
  return k < toks.length && _directives.contains(toks[k].text);
}

bool _isNoise(List<_Tok> toks) =>
    toks.every((t) => t.type == 'p' || _noise.contains(t.text));

/// Drops leading and trailing `,` and `;` of a side.
List<_Tok> _trimEdges(List<_Tok> toks) {
  var s = 0;
  var e = toks.length;
  bool edge(_Tok t) => t.text == ',' || t.text == ';';
  while (s < e && edge(toks[s])) {
    s++;
  }
  while (e > s && edge(toks[e - 1])) {
    e--;
  }
  return toks.sublist(s, e);
}

/// Splits on `,` and `;` outside brackets.
List<List<_Tok>> _splitTopLevel(List<_Tok> toks) {
  final parts = <List<_Tok>>[];
  var cur = <_Tok>[];
  var depth = 0;
  for (final t in toks) {
    if ('([{'.contains(t.text) && t.type == 'p') depth++;
    if (')]}'.contains(t.text) && t.type == 'p') depth = math.max(0, depth - 1);
    if (depth == 0 && t.type == 'p' && (t.text == ',' || t.text == ';')) {
      if (cur.isNotEmpty) parts.add(cur);
      cur = <_Tok>[];
      continue;
    }
    cur.add(t);
  }
  if (cur.isNotEmpty) parts.add(cur);
  return parts;
}

/// `name: value` → `name`.
String? _propName(List<_Tok> part) => part.length >= 2 &&
        part[0].isIdent &&
        !part[0].text.contains('.') &&
        part[1].text == ':'
    ? part[0].text
    : null;

/// Name of the named argument or declaration that holds `toks[index]`:
/// the nearest `name:` or `name =` before it, in the same argument.
String? _nameBefore(List<_Tok> toks, int index) {
  var depth = 0;
  for (var k = index - 1; k >= 0 && k >= index - 12; k--) {
    final t = toks[k];
    if (t.type == 'p') {
      if (t.text == ')' || t.text == ']') depth++;
      if (t.text == '(' || t.text == '[') depth = math.max(0, depth - 1);
      if (t.text == ';' || t.text == '{' || t.text == '}') return null;
      if (t.text == ',' && depth == 0) return null;
      if ((t.text == ':' || t.text == '=') &&
          k > 0 &&
          toks[k - 1].isIdent &&
          (k + 1 >= toks.length || toks[k + 1].text != '=') &&
          toks[k - 1].text != 'case') {
        final id = toks[k - 1].text;
        return id.contains('.') ? id.split('.').last : id;
      }
    }
  }
  return null;
}

/// When the region sits in a call of a value type (`Color(…)`,
/// `EdgeInsets.all(…)`) or changes the callee of a call, widens it to the
/// whole call on both sides, if the call is short.
void _expandToValueCall(_Region r, List<_Tok> a, List<_Tok> b) {
  final ac = _enclosingCall(a, r.aStart, r.aEnd);
  final bc = _enclosingCall(b, r.bStart, r.bEnd);
  if (ac == null || bc == null) return;
  // A lone token reference (`DsRadius.md`) reads better alone.
  final singleToken = r.aEnd - r.aStart == 1 &&
      r.bEnd - r.bStart == 1 &&
      a[r.aStart].isIdent &&
      b[r.bStart].isIdent &&
      a[r.aStart].text.contains('.') &&
      ac.$1 != r.aStart;
  if (singleToken) return;
  String text(List<_Tok> t, (int, int) c) => _render(t.sublist(c.$1, c.$2));
  if (text(a, ac).length > _maxLiteralLength ||
      text(b, bc).length > _maxLiteralLength) {
    return;
  }
  r
    ..aStart = math.min(r.aStart, ac.$1)
    ..aEnd = math.max(r.aEnd, ac.$2)
    ..bStart = math.min(r.bStart, bc.$1)
    ..bEnd = math.max(r.bEnd, bc.$2);
}

/// Calls whose number argument is a gap between widgets (token check).
const _gapCallees = {'SizedBox', 'Gap'};

/// Text of the short `SizedBox(…)`/`Gap(…)` call whose parentheses directly
/// hold `toks[s, e)`; null otherwise.
String? _gapCall(List<_Tok> toks, int s, int e) {
  var depth = 0;
  for (var k = s - 1; k >= 0; k--) {
    final t = toks[k];
    if (t.type != 'p') continue;
    if (t.text == ';' || t.text == '{' || t.text == '}') return null;
    if (t.text == ')') depth++;
    if (t.text != '(') continue;
    if (depth > 0) {
      depth--;
      continue;
    }
    if (k == 0 || !_gapCallees.contains(toks[k - 1].text)) return null;
    var d = 0;
    for (var j = k; j < toks.length; j++) {
      if (toks[j].type != 'p') continue;
      if (toks[j].text == '(') d++;
      if (toks[j].text == ')' && --d == 0) {
        if (j < e) return null;
        final text = _render(toks.sublist(k - 1, j + 1));
        return text.length > _maxLiteralLength ? null : text;
      }
    }
    return null;
  }
  return null;
}

/// `[start, end)` of the call `Callee(…)` that contains `toks[s, e)`, or
/// whose callee is `toks[s]`, when the callee is a value type or is part of
/// the change. Null otherwise.
(int, int)? _enclosingCall(List<_Tok> toks, int s, int e) {
  int? calleeAt;
  if (s < e &&
      s + 1 < toks.length &&
      toks[s].isIdent &&
      toks[s + 1].text == '(') {
    calleeAt = s; // The callee itself changed.
  } else {
    var depth = 0;
    for (var k = s - 1; k >= 0; k--) {
      final t = toks[k];
      if (t.type != 'p') continue;
      if (t.text == ')') depth++;
      if (t.text == '(') {
        if (depth == 0) {
          if (k > 0 && toks[k - 1].isIdent) calleeAt = k - 1;
          break;
        }
        depth--;
      }
      if (t.text == ';' || t.text == '{' || t.text == '}') return null;
    }
  }
  if (calleeAt == null) return null;
  final callee = toks[calleeAt].text;
  final type = callee.startsWith('.') ? '' : callee.split('.').first;
  if (calleeAt != s && !_valueTypes.contains(type)) return null;
  // Matching ')'.
  var depth = 0;
  for (var k = calleeAt + 1; k < toks.length; k++) {
    if (toks[k].type != 'p') continue;
    if (toks[k].text == '(') depth++;
    if (toks[k].text == ')') {
      depth--;
      if (depth == 0) {
        return k + 1 >= e ? (calleeAt, k + 1) : null;
      }
    }
  }
  return null;
}

String _kindOf(List<_Tok> before, List<_Tok> after, List<_Tok> ctx, int at) {
  final bt = before.map((t) => t.text).join();
  final at_ = after.map((t) => t.text).join();
  bool isColor(String s) =>
      s.startsWith('Color(') ||
      s.startsWith('Color.') ||
      s.startsWith('Colors.') ||
      s.startsWith('CupertinoColors.') ||
      RegExp(r'^0[xX][0-9a-fA-F]{6,8}$').hasMatch(s);
  if (isColor(bt) || isColor(at_)) return LiteralKinds.color;
  if (bt.startsWith('Duration(') ||
      at_.startsWith('Duration(') ||
      _insideCall(ctx, at, 'Duration')) {
    return LiteralKinds.duration;
  }
  if (before.length == 1 && after.length == 1) {
    final x = before.single;
    final y = after.single;
    if (x.isNumber && y.isNumber) return LiteralKinds.number;
    if (x.type == 's' && y.type == 's') return LiteralKinds.string;
    if (x.isIdent &&
        y.isIdent &&
        (x.text.contains('.') || y.text.contains('.'))) {
      return LiteralKinds.token;
    }
  }
  return LiteralKinds.code;
}

bool _insideCall(List<_Tok> toks, int index, String type) {
  var depth = 0;
  for (var k = index - 1; k >= 0 && k >= index - 12; k--) {
    final t = toks[k];
    if (t.type != 'p') continue;
    if (t.text == ')') depth++;
    if (t.text == '(') {
      if (depth == 0) {
        return k > 0 && toks[k - 1].text.split('.').first == type;
      }
      depth--;
    }
  }
  return false;
}

/// Source-like text of tokens, not cut: a space only where the source had one.
/// A value split over lines (`dart format` style) reads as one line: no
/// space after an opening or before a closing bracket, and no trailing
/// comma before a closing bracket.
String _render(List<_Tok> toks) {
  bool isP(_Tok t, String chars) => t.type == 'p' && chars.contains(t.text);
  final out = StringBuffer();
  _Tok? prev;
  for (var i = 0; i < toks.length; i++) {
    final t = toks[i];
    final next = i + 1 < toks.length ? toks[i + 1] : null;
    if (isP(t, ',') && next != null && isP(next, ')]}')) continue;
    if (prev != null) {
      final newLine = t.line != prev.line;
      final space =
          newLine ? !isP(prev, '([{') && !isP(t, ')]},.;') : t.spaceBefore;
      if (space) out.write(' ');
    }
    out.write(t.text);
    prev = t;
  }
  return out.toString();
}

/// [s] cut to [_maxLiteralLength]. Always after [redactSecrets]: a token
/// cut in the middle would no longer match its pattern.
String _clip(String s) => s.length <= _maxLiteralLength
    ? s
    : '${s.substring(0, _maxLiteralLength - 1)}…';

// ---------------------------------------------------------------------------
// Evidence
// ---------------------------------------------------------------------------

/// Where the files of a component's evidence came from.
abstract final class EvidenceSources {
  /// Files of the changed symbols on the impact path (graph G1).
  static const graph = 'graph';

  /// The component files and what they import directly (no graph): partial.
  static const imports = 'imports';
}

/// Outcome of the deterministic explanation of one component.
abstract final class ExplainOutcomes {
  /// Literal values or other code changes explain the change.
  static const explained = 'explained';

  /// Only comments, whitespace or formatting changed, and no pixel did.
  static const noVisualChange = 'no_visual_change';

  /// Code changed, but no pixel changed in the captured stories.
  static const codeOnly = 'code_only';

  /// Pixels changed but no file of the evidence explains it.
  static const noCause = 'no_cause';

  /// The code diff could not be read (no Base commit, git failed).
  static const noDiff = 'no_diff';
  static const added = 'added';
  static const removed = 'removed';
}

/// A story whose pixels changed, with the themes where they did.
class StoryFact {
  const StoryFact({
    required this.id,
    required this.name,
    required this.percent,
    this.themes = const [],
  });

  final String id;
  final String name;
  final double percent;
  final List<String> themes;

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'percent': percent,
        'themes': themes,
      };
}

/// Deterministic explanation of one component.
class ComponentExplanation {
  const ComponentExplanation({
    required this.id,
    required this.title,
    required this.outcome,
    required this.evidence,
    required this.partial,
    this.change,
    this.visualStatus,
    this.maxPercent,
    this.stories = const [],
    this.path = const [],
    this.files = const [],
    this.triage,
  });

  final String id;
  final String title;

  /// One of [ExplainOutcomes].
  final String outcome;

  /// One of [EvidenceSources].
  final String evidence;

  /// The evidence may miss files (no graph: only direct imports were read).
  final bool partial;

  /// `added`, `modified`, `removed`, or null (only in the visual diff).
  final String? change;

  /// `changed`, `unchanged`, `added`, `removed`, or null when there was no
  /// visual comparison.
  final String? visualStatus;
  final double? maxPercent;
  final List<StoryFact> stories;

  /// Names on the graph path from the changed symbol to the component, when
  /// dependent (impact.json `via` holds ids, this holds names).
  final List<String> path;

  /// Evidence files that changed (cosmetic ones included).
  final List<FileExplanation> files;

  List<CodeLiteral> get literals => [for (final f in files) ...f.literals];

  /// Deterministic triage (A0.5): signals from the code diff, the graph and
  /// the pixel diff. Null when not computed (then [verdict] is `unknown`).
  final Triage? triage;

  /// `intentional`, `review` or `unknown`: a hint, never a gate.
  String get verdict => triage?.verdict ?? TriageVerdicts.unknown;

  String get confidence {
    switch (outcome) {
      case ExplainOutcomes.noVisualChange:
      case ExplainOutcomes.added:
      case ExplainOutcomes.removed:
        return 'high';
      case ExplainOutcomes.explained:
      case ExplainOutcomes.codeOnly:
        return literals.isNotEmpty && !partial ? 'high' : 'medium';
      default:
        return 'low';
    }
  }

  /// One plain-text line for `morphix-review.json` and the Studio sidebar.
  String get headline {
    switch (outcome) {
      case ExplainOutcomes.added:
        return 'New component';
      case ExplainOutcomes.removed:
        return 'Component removed';
      case ExplainOutcomes.noVisualChange:
        return 'No visual change: only comments or formatting changed';
      case ExplainOutcomes.noCause:
        return 'No cause found in the code';
      case ExplainOutcomes.noDiff:
        return 'Code diff not available';
    }
    final all = literals;
    final prefix =
        outcome == ExplainOutcomes.codeOnly ? 'No visual change; code: ' : '';
    if (all.isEmpty) {
      final changed = [
        for (final f in files)
          if (!f.cosmetic) _base(f.path),
      ];
      return '${prefix}Code changed in ${changed.take(2).join(', ')}'
          '${changed.length > 2 ? ' and ${changed.length - 2} more' : ''}';
    }
    // Values (numbers, colors, tokens) say more than raw code.
    final l = all.firstWhere(
      (x) => x.kind != LiteralKinds.code,
      orElse: () => all.first,
    );
    final more = all.length > 1 ? ' (+${all.length - 1} more)' : '';
    return '$prefix${_plainLiteral(l)} in ${_base(l.file)}'
        '${l.line != null ? ':${l.line}' : ''}$more';
  }

  /// The `explain` sub-object of `morphix-review.json`. `reasons` holds
  /// only the signal codes; the full reasons are in `explain.json`.
  Map<String, Object?> toReviewJson() => {
        'verdict': verdict,
        'confidence': confidence,
        'headline': headline,
        if (triage != null)
          'reasons': [for (final r in triage!.reasons) r.code],
      };

  /// The component entry of `explain.json`.
  Map<String, Object?> toJson() => {
        ...toReviewJson(),
        'causes': [
          for (final l in literals)
            {
              'file': l.file,
              // Head line; a value that was only removed cites its Base line
              // (the "LEFT" side of a review comment), never as `line`.
              if (l.line != null) 'line': l.line,
              if (l.line == null && l.baseLine != null) 'baseLine': l.baseLine,
              'before': l.before,
              'after': l.after,
            },
        ],
        'affects': [for (final s in stories) s.id],
        'note': '',
        if (triage != null)
          'reasons': [for (final r in triage!.reasons) r.toJson()],
        'deterministic': {
          'outcome': outcome,
          'evidence': evidence,
          'partial': partial,
          if (change != null) 'change': change,
          if (visualStatus != null)
            'visual': {
              'status': visualStatus,
              if (maxPercent != null) 'maxContentDiffPercent': maxPercent,
            },
          'stories': [for (final s in stories) s.toJson()],
          'path': path,
          'files': [for (final f in files) f.toJson()],
          'literals': [for (final l in literals) l.toJson()],
        },
      };
}

String _base(String path) => path.split('/').last;

String _plainLiteral(CodeLiteral l) => switch (l.kind) {
      LiteralKinds.propAdded =>
        '${l.name} added${l.after.isEmpty ? '' : ': ${l.after}'}',
      LiteralKinds.propRemoved =>
        '${l.name} removed${l.before.isEmpty ? '' : ' (was ${l.before})'}',
      _ when l.before.isEmpty => 'added ${l.after}',
      _ when l.after.isEmpty => 'removed ${l.before}',
      _ => '${l.name == null ? '' : '${l.name} '}${l.before} → ${l.after}',
    };

/// Result of the explain step: one entry per explained component.
class ExplainResult {
  const ExplainResult({
    required this.sha,
    required this.baseSha,
    required this.evidence,
    required this.components,
    this.tokenCheck,
    this.ai,
  });

  final String sha;
  final String baseSha;

  /// One of [EvidenceSources], for the whole PR.
  final String evidence;
  final List<ComponentExplanation> components;

  /// Hardcoded values checked against the design-system tokens (A0.6).
  /// Null when the token check did not run.
  final TokenCheckResult? tokenCheck;

  /// AI narration (A1). Null when no provider ran: then every output is
  /// exactly the deterministic one.
  final AiExplainResult? ai;

  /// Same result with the AI narration merged in.
  ExplainResult withAi(AiExplainResult? ai) => ExplainResult(
        sha: sha,
        baseSha: baseSha,
        evidence: evidence,
        components: components,
        tokenCheck: tokenCheck,
        ai: ai,
      );

  bool get narrated => ai?.hasNarrations ?? false;

  /// Validated narration of [id], or null (deterministic text).
  AiNarration? narrationOf(String id) => ai?.narrations[id];

  String get _mode => narrated ? 'ai' : 'deterministic';

  /// `axes.explain` of `morphix-review.json`.
  ReviewAxis reviewAxis() => ReviewAxis(
        enabled: true,
        data: {'mode': _mode, 'components': components.length},
      );

  /// `components.<id>.explain` of `morphix-review.json`. The verdict and the
  /// confidence stay deterministic; a narration only replaces the headline.
  Map<String, Map<String, Object?>> reviewComponents() => {
        for (final c in components)
          c.id: {
            ...c.toReviewJson(),
            if (narrationOf(c.id) case final n?) 'headline': n.headline,
          },
      };

  /// Contents of `morphix-explain/explain.json`.
  Map<String, Object?> toJson() {
    final a = ai;
    return {
      'schemaVersion': explainSchemaVersion,
      'sha': sha,
      'baseSha': baseSha,
      'mode': _mode,
      if (a != null) ...{
        'provider': a.provider,
        'model': a.model,
        'usage': {
          'inputTokens': a.inputTokens,
          'outputTokens': a.outputTokens,
        },
        'ai': {
          'narrated': a.narrations.length,
          if (a.discarded.isNotEmpty) 'discarded': a.discarded,
          if (a.cut.isNotEmpty) 'cut': a.cut,
          if (a.hash != null) 'hash': a.hash,
          if (a.cached) 'cached': true,
        },
      },
      'evidence': evidence,
      'components': {
        for (final c in components) c.id: _componentJson(c, narrationOf(c.id)),
      },
      if (tokenCheck != null) 'tokenCheck': tokenCheck!.toJson(),
    };
  }
}

/// The component entry of `explain.json`; a narration replaces `headline`,
/// `causes`, `affects` and `note`, and the deterministic headline moves to
/// `deterministic.headline`.
Map<String, Object?> _componentJson(ComponentExplanation c, AiNarration? n) {
  final json = c.toJson();
  if (n == null) return json;
  return {
    ...json,
    'headline': n.headline,
    'causes': [for (final cause in n.causes) cause.toJson()],
    'affects': n.affects,
    'note': n.note,
    'narration': 'ai',
    'deterministic': {
      ...(json['deterministic'] as Map<String, Object?>),
      'headline': c.headline,
    },
  };
}

/// Result of the token check (A0.6): `tokenCheck` of `explain.json`.
class TokenCheckResult {
  const TokenCheckResult({required this.table, this.findings = const []});

  final TokenTable table;
  final List<TokenFinding> findings;

  Map<String, Object?> toJson() => {
        'tokens': table.tokens.length,
        'owners': {
          for (final c in TokenCategories.all)
            if (table.ownersOf(c).isNotEmpty) c: table.ownersOf(c),
        },
        'findings': [for (final f in findings) f.toJson()],
      };
}

/// Builds the deterministic explanation of the PR.
///
/// Explains the components of [changes], the ones whose pixels changed in
/// [report] and, when [impact] is given, the changed and dependent ones of
/// the graph. Paths are relative to the repository root; [graphPrefix] is the
/// folder of the package the graph analyzed (its paths are relative to it).
///
/// [loadDiffs] returns the diff of the given files, or null when the diff
/// cannot be read. [readFile] reads a Head file (to follow imports when there
/// is no graph); null when it does not exist.
ExplainResult explainChanges({
  required String sha,
  required String baseSha,
  required Map<String, ComponentChange> changes,
  required List<Map<String, Object?>> head,
  required List<Map<String, Object?>> base,
  required Map<String, Object?>? report,
  required List<String> changedFiles,
  required List<FileDiff>? Function(List<String> paths) loadDiffs,
  String? Function(String path)? readFile,
  GraphImpact? impact,
  String graphPrefix = '',
  TriageOptions triageOptions = const TriageOptions(),
  TokenTable? tokens,
  TokenCheckOptions tokenOptions = const TokenCheckOptions(),
}) {
  final headById = {for (final c in head) '${c['id']}': c};
  final baseById = {for (final c in base) '${c['id']}': c};
  final diffComps = (report?['components'] as Map?) ?? const {};
  final changed = {for (final f in changedFiles) _norm(f)};

  // Which components to explain, in a stable order.
  final ids = <String>{
    ...changes.keys,
    for (final e in diffComps.entries)
      if (e.value is Map && (e.value as Map)['status'] != 'unchanged')
        '${e.key}',
    if (impact != null)
      for (final e in impact.components.entries)
        if (e.value.role != ImpactRoles.global) e.key,
  };

  // Evidence files per component.
  final evidence = <String, Set<String>>{};
  for (final id in ids) {
    final comp = headById[id] ?? baseById[id] ?? const {};
    final own = _componentFiles(comp);
    final files = <String>{...own};
    if (impact != null) {
      files.addAll(_graphFiles(id, impact, graphPrefix));
    } else if (readFile != null) {
      files.addAll(_importedFiles(own, changed, readFile));
    }
    evidence[id] = {
      for (final f in files)
        if (changed.contains(f)) f,
    };
  }

  final all = {for (final s in evidence.values) ...s}.toList()..sort();
  final diffs = all.isEmpty ? <FileDiff>[] : loadDiffs(all);
  final byPath = <String, FileExplanation>{
    for (final d in diffs ?? const <FileDiff>[])
      _norm(d.path): explainFileDiff(d),
  };

  final explanations = <ComponentExplanation>[];
  for (final id in ids) {
    final comp = headById[id] ?? baseById[id] ?? const {};
    final visual = diffComps[id];
    final status = visual is Map ? '${visual['status'] ?? 'unchanged'}' : null;
    final pct = visual is Map
        ? visual['maxContentDiffPercent'] ?? visual['maxDiffPercent']
        : null;
    final files = [
      for (final f in evidence[id]!.toList()..sort())
        if (byPath[f] != null) byPath[f]!,
    ];
    final change = changes[id]?.name;
    final real = files.any((f) => !f.cosmetic);
    final pixels = status == 'changed';
    final String outcome;
    if (change == ComponentChange.added.name || status == 'added') {
      outcome = ExplainOutcomes.added;
    } else if (change == ComponentChange.removed.name || status == 'removed') {
      outcome = ExplainOutcomes.removed;
    } else if (diffs == null || (baseSha.isEmpty && !real)) {
      outcome = ExplainOutcomes.noDiff;
    } else if (real) {
      outcome = pixels || status == null
          ? ExplainOutcomes.explained
          : ExplainOutcomes.codeOnly;
    } else if (pixels) {
      outcome = ExplainOutcomes.noCause;
    } else if (files.isNotEmpty) {
      outcome = ExplainOutcomes.noVisualChange;
    } else {
      outcome = status == null
          ? ExplainOutcomes.noCause
          : ExplainOutcomes.noVisualChange;
    }
    final ic = impact?.components[id];
    final path = ic != null && ic.role == ImpactRoles.dependent
        ? ic.path
        : const <String>[];
    final stories = _storyFacts(visual, comp);
    // Same membership rule as the G2 cross-check (`visual: unexpected`).
    final role = impact == null ? null : impactRoleOf(impact, id);
    final triage = triageComponent(
      outcome: outcome,
      visualStatus: status,
      files: files,
      stories: stories,
      graph: impact != null,
      role: role,
      uncertain: ic?.uncertain ?? false,
      path: path,
      ownFiles: _componentFiles(comp),
      options: triageOptions,
    );
    explanations.add(
      ComponentExplanation(
        id: id,
        title: '${comp['title'] ?? id}',
        outcome: outcome,
        evidence:
            impact != null ? EvidenceSources.graph : EvidenceSources.imports,
        partial: impact == null,
        change: change,
        visualStatus: status,
        maxPercent: pct is num ? pct.toDouble() : null,
        stories: stories,
        path: path,
        files: files,
        triage: triage,
      ),
    );
  }
  // Biggest visual diff first, then by title (same order as the table).
  explanations.sort((x, y) {
    final byPct = (y.maxPercent ?? -1).compareTo(x.maxPercent ?? -1);
    return byPct != 0 ? byPct : x.title.compareTo(y.title);
  });
  return ExplainResult(
    sha: sha,
    baseSha: baseSha,
    evidence: impact != null ? EvidenceSources.graph : EvidenceSources.imports,
    components: explanations,
    tokenCheck: tokens == null
        ? null
        : _tokenCheck(
            tokens,
            tokenOptions,
            byPath.values,
            evidence,
            {
              for (final id in ids)
                id: _componentFiles(headById[id] ?? baseById[id] ?? const {}),
            },
            {
              for (final c in [...head, ...base])
                if (c['previewFiles'] case final List list)
                  for (final p in list) _norm('$p'),
            },
          ),
  );
}

/// Checks the Head values of the evidence files against [table]. Story files
/// ([previews]) and tests hold demo values and are skipped.
TokenCheckResult _tokenCheck(
  TokenTable table,
  TokenCheckOptions options,
  Iterable<FileExplanation> files,
  Map<String, Set<String>> evidence,
  Map<String, Set<String>> own,
  Set<String> previews,
) {
  final skip = {
    ...previews,
    for (final f in files)
      if (f.path.contains('/test/') ||
          f.path.startsWith('test/') ||
          f.path.endsWith('_test.dart'))
        f.path,
  };
  final findings = checkTokens(
    [for (final f in files) ...f.literals],
    table,
    options: options,
    skipFiles: skip,
  );
  List<String> owners(String file) {
    final direct = [
      for (final e in own.entries)
        if (e.value.contains(file)) e.key,
    ];
    if (direct.isNotEmpty) return direct..sort();
    return [
      for (final e in evidence.entries)
        if (e.value.contains(file)) e.key,
    ]..sort();
  }

  return TokenCheckResult(
    table: table,
    findings: [for (final f in findings) f.withComponents(owners(f.file))],
  );
}

String _norm(String p) =>
    p.replaceAll(r'\', '/').replaceFirst(RegExp(r'^\./'), '').trim();

Set<String> _componentFiles(Map<Object?, Object?> comp) => {
      for (final key in ['sourcePaths', 'previewFiles'])
        if (comp[key] case final List list)
          for (final p in list) _norm('$p'),
    };

/// Files of the changed symbols that reach component [id] in the graph:
/// its own changed symbols, the ones in `via`, and the feeders of the
/// global changes it reads.
Set<String> _graphFiles(String id, GraphImpact impact, String prefix) {
  final byId = {for (final s in impact.changed) s.id: s};
  final byName = {for (final s in impact.changed) s.name: s};
  final symbols = <ImpactChangedSymbol>[
    for (final s in impact.changed)
      if (s.component == id) s,
    for (final v in impact.components[id]?.via ?? const <String>[])
      if ((byId[v] ?? byName[v]) case final symbol?) symbol,
    for (final g in impact.globals)
      if (g.components.contains(id)) ...[
        if ((byId[g.id] ?? byName[g.name]) case final symbol?) symbol,
        for (final f in g.feeders)
          if (byName[f] case final symbol?) symbol,
      ],
  ];
  final p = prefix.isEmpty || prefix.endsWith('/') ? prefix : '$prefix/';
  return {
    for (final s in symbols)
      if (s.file != null && s.file!.isNotEmpty) _norm('$p${s.file}'),
  };
}

final _directive = RegExp(
  r'''^\s*(import|export|part)\s+(?:r?)['"]([^'"]+)['"]''',
  multiLine: true,
);

/// Files the component files import directly, following `export` chains
/// (barrels). Only files in [changed] matter, so `package:` URIs are matched
/// by their `lib/` suffix against them.
Set<String> _importedFiles(
  Set<String> own,
  Set<String> changed,
  String? Function(String path) readFile,
) {
  final out = <String>{};
  final queue = <(String, bool)>[for (final f in own) (f, true)];
  final visited = <String>{};
  while (queue.isNotEmpty && visited.length < 200) {
    final (path, isOwn) = queue.removeAt(0);
    if (!visited.add(path)) continue;
    final text = readFile(path);
    if (text == null) continue;
    for (final m in _directive.allMatches(text)) {
      final kind = m.group(1)!;
      // Own files: every import; imported files: only their exports.
      if (!isOwn && kind != 'export') continue;
      for (final target in _resolveUri(path, m.group(2)!, changed)) {
        out.add(target);
        queue.add((target, false));
      }
    }
  }
  return out;
}

/// Repo-relative paths an import URI may point to.
List<String> _resolveUri(String from, String uri, Set<String> changed) {
  if (uri.startsWith('dart:')) return const [];
  if (uri.startsWith('package:')) {
    final slash = uri.indexOf('/');
    if (slash < 0) return const [];
    final rest = 'lib/${uri.substring(slash + 1)}';
    // Unchanged barrels are not in [changed]; try the package of [from] so
    // their exports are still followed.
    final local = from.contains('/lib/')
        ? '${from.substring(0, from.indexOf('/lib/'))}/$rest'
        : from.startsWith('lib/')
            ? rest
            : null;
    return {
      for (final c in changed)
        if (c == rest || c.endsWith('/$rest')) c,
      if (local != null) local,
    }.toList();
  }
  final dir =
      from.contains('/') ? from.substring(0, from.lastIndexOf('/')) : '';
  final parts = <String>[if (dir.isNotEmpty) ...dir.split('/')];
  for (final seg in uri.split('/')) {
    if (seg == '..') {
      if (parts.isNotEmpty) parts.removeLast();
    } else if (seg != '.' && seg.isNotEmpty) {
      parts.add(seg);
    }
  }
  return [parts.join('/')];
}

List<StoryFact> _storyFacts(Object? visual, Map<Object?, Object?> comp) {
  if (visual is! Map) return const [];
  final names = {
    for (final s in (comp['stories'] as List?) ?? const [])
      if (s is Map) '${s['id']}': '${s['name'] ?? s['id']}',
  };
  final stories = (visual['stories'] as Map?) ?? const {};
  final out = <StoryFact>[];
  for (final e in stories.entries) {
    final s = e.value;
    if (s is! Map || s['status'] != 'changed') continue;
    final pct = s['contentDiffPercent'] ?? s['diffPercent'] ?? 0;
    final variants = (s['variants'] as Map?) ?? const {};
    out.add(
      StoryFact(
        id: '${e.key}',
        name: names['${e.key}'] ?? '${e.key}',
        percent: pct is num ? pct.toDouble() : 0,
        themes: [
          for (final v in variants.entries)
            if (v.value is Map && (v.value as Map)['status'] == 'changed')
              '${v.key}',
        ],
      ),
    );
  }
  out.sort((x, y) => y.percent.compareTo(x.percent));
  return out;
}

// ---------------------------------------------------------------------------
// PR comment block and files
// ---------------------------------------------------------------------------

/// Literal lines shown per component in the comment; the rest is in
/// `explain.json`.
const _maxCommentLiterals = 6;
const _maxCommentStories = 4;

/// The "What changed in the code" `<details>` block (slot
/// [CommentBlock.explain] of `buildPrComment`). Null when no component was
/// explained.
CommentDetails? buildExplainDetails(ExplainResult? result) {
  if (result == null || result.components.isEmpty) return null;
  final comps = result.components;
  final quiet = comps.every((c) => c.outcome == ExplainOutcomes.noVisualChange);
  final n = comps.length;
  final toReview =
      comps.where((c) => c.verdict == TriageVerdicts.review).length;
  final notes = result.tokenCheck?.findings ?? const <TokenFinding>[];
  final extra = [
    if (toReview > 0) '$toReview para revisar',
    if (notes.isNotEmpty) '${notes.length} observação(ões) de token',
  ];
  final tail = extra.isEmpty ? '' : ', ${extra.join(', ')}';
  final summary = quiet
      ? 'O que mudou no código (sem alteração visual$tail)'
      : 'O que mudou no código ($n componente${n == 1 ? '' : 's'}$tail)';
  final entries = [for (final c in comps) _entry(c, result.narrationOf(c.id))];
  final tokens = notes.isEmpty ? null : _tokenSection(notes);
  final partialNote = comps.any((c) => c.partial)
      ? '_Evidências parciais: sem o grafo de impacto, foram lidos apenas os '
          'arquivos importados diretamente por cada componente. Ative `graph` '
          'para ver o caminho completo._'
      : null;
  final aiNote = _aiFooter(result.ai);
  final partial = partialNote == null && aiNote == null
      ? null
      : [
          if (partialNote != null) partialNote,
          if (aiNote != null) aiNote,
        ].join('\n\n');
  return CommentDetails(
    block: CommentBlock.explain,
    summary: summary,
    items: n,
    render: (budget) => _renderExplain(entries, partial, budget, tokens),
  );
}

/// Footer of the block when a provider ran: model, usage, discarded.
String? _aiFooter(AiExplainResult? ai) {
  if (ai == null) return null;
  final parts = [
    '_Análise de IA por ${ai.provider} `${ai.model.replaceAll('`', "'")}`: '
        'sugestão baseada nos fatos acima; nunca aprova nem bloqueia. '
        '${ai.inputTokens} tokens de entrada / ${ai.outputTokens} de saída'
        '${ai.cached ? ' (em cache)' : ''}._',
    if (ai.discarded.isNotEmpty)
      '_${ai.discarded.length} análise(s) de IA descartada(s) '
          '(${MorphixCiCode.aiOutputInvalid.code}); o texto determinístico é exibido._',
  ];
  return parts.join(' ');
}

/// One line above the table when a provider narrated (slot `aiSummary` of
/// `buildPrComment`); empty otherwise, which leaves the comment unchanged.
String buildAiSummary(ExplainResult? result) {
  if (result == null || !result.narrated) return '';
  final narrated = [
    for (final c in result.components)
      if (result.narrationOf(c.id) case final n?) (c, n),
  ];
  final (c, n) = narrated.first;
  final more = narrated.length > 1
      ? ' (+${narrated.length - 1} em "O que mudou no código")'
      : '';
  return '**Análise de IA** (sugestão, nunca aprova nem bloqueia): '
      '**${mdAiText(c.title)}**: ${mdAiText(n.headline)}$more';
}

/// The `Reading` column (slot `readingColumn` of `buildPrComment`): the
/// narrated headline per component. Null (no column) without narrations.
Map<String, String>? buildReadingColumn(ExplainResult? result) {
  if (result == null || !result.narrated) return null;
  return {
    for (final c in result.components)
      if (result.narrationOf(c.id) case final n?)
        c.id: mdAiText(
          n.headline.length > 60
              ? '${n.headline.substring(0, 59)}…'
              : n.headline,
        ),
  };
}

String _entry(ComponentExplanation c, [AiNarration? narration]) {
  final head = StringBuffer('**${c.title}** (`${c.id}`)');
  final facts = <String>[];
  if (c.visualStatus == null &&
      c.outcome != ExplainOutcomes.added &&
      c.outcome != ExplainOutcomes.removed) {
    facts.add('sem comparação visual');
  } else if (c.visualStatus == 'changed') {
    final stories = [
      for (final s in c.stories.take(_maxCommentStories))
        '${s.name}${s.themes.isEmpty ? '' : ' (${s.themes.join(', ')})'}',
    ];
    final more = c.stories.length > _maxCommentStories
        ? ', +${c.stories.length - _maxCommentStories} variações'
        : '';
    facts.add(
      '${c.maxPercent == null ? 'alterado' : _pctText(c.maxPercent!)}'
      '${stories.isEmpty ? '' : ' em ${stories.join(', ')}$more'}',
    );
  }
  switch (c.outcome) {
    case ExplainOutcomes.added:
      facts.add('novo componente');
    case ExplainOutcomes.removed:
      facts.add('componente removido');
    case ExplainOutcomes.noVisualChange:
      final names = [for (final f in c.files) '`${_base(f.path)}`'];
      facts.add(
        names.isEmpty
            ? 'sem alteração visual'
            : 'sem alteração visual; apenas comentários ou formatação mudaram em '
                '${names.join(', ')}',
      );
    case ExplainOutcomes.codeOnly:
      facts.add('nenhum pixel mudou nas variações capturadas');
    case ExplainOutcomes.noCause:
      facts.add(
        c.files.isEmpty
            ? 'nenhuma causa encontrada no código (fontes, recursos, pacote '
                'externo ou arquivo fora das evidências)'
            : 'nenhuma causa encontrada no código: os arquivos abaixo tiveram '
                'apenas mudanças em comentários ou formatação',
      );
    case ExplainOutcomes.noDiff:
      facts.add(
          'o diff do código não está disponível (commit Base desconhecido)');
  }
  head.write(': ${facts.join('; ')}');

  final lines = <String>[head.toString()];
  final triage = _triageLine(c);
  if (triage != null) lines.add(triage);
  if (narration != null) {
    lines.add(
      '- Análise de IA: ${mdAiText(narration.headline)}'
      '${narration.note.isEmpty ? '' : '. ${mdAiText(narration.note)}'}',
    );
  }
  if (c.path.isNotEmpty) {
    lines.add(
        '- Caminho da alteração: ${c.path.map((v) => '`$v`').join(' → ')}');
  }
  final literals = c.literals;
  for (final l in literals.take(_maxCommentLiterals)) {
    final where = l.line != null ? '${l.line}' : '${l.baseLine} (Base)';
    lines.add('- `${l.file}:$where` ${_mdLiteral(l)}');
  }
  if (literals.length > _maxCommentLiterals) {
    lines.add(
      '- +${literals.length - _maxCommentLiterals} valores adicionais em '
      '`$explainDirName/$explainFileName`',
    );
  }
  if (c.outcome != ExplainOutcomes.noVisualChange) {
    for (final f in c.files) {
      if (f.cosmetic || (f.literals.isNotEmpty && !f.otherChanges)) continue;
      final what = switch (f.change) {
        FileChangeKinds.added => 'novo arquivo',
        FileChangeKinds.removed => 'arquivo removido',
        _ when f.binary => 'arquivo binário alterado',
        _ when f.literals.isEmpty =>
          'código alterado, sem valor literal para exibir',
        _ => 'mais código alterado',
      };
      lines.add('- `${f.path}`: $what');
    }
  }
  return lines.join('\n');
}

/// `- Triage: …` line of an entry, or null when it would only repeat the
/// head line (no visual comparison, comment-only change, new component).
String? _triageLine(ComponentExplanation c) {
  final t = c.triage;
  if (t == null) return null;
  final shown = t.shown;
  if (shown.isEmpty) return null;
  final label = switch (t.verdict) {
    TriageVerdicts.review => '**revisar**',
    TriageVerdicts.intentional => 'provavelmente intencional',
    _ => 'desconhecido',
  };
  // The reasons that decided the verdict first, then context.
  final ordered = [
    for (final r in shown)
      if (r.effect == t.verdict) r,
    for (final r in shown)
      if (r.effect != t.verdict) r,
  ];
  return '- Triagem: $label: ${ordered.take(2).map((r) => r.text).join('; ')}';
}

/// Token notes shown in the comment; the rest is in `explain.json`.
const _maxCommentTokenNotes = 8;

String _tokenSection(List<TokenFinding> notes) {
  final lines = [
    '**Verificação de tokens** (apenas observações, nunca bloqueia)',
    for (final f in notes.take(_maxCommentTokenNotes))
      '- `${f.file}:${f.line}` ${f.message}',
    if (notes.length > _maxCommentTokenNotes)
      '- +${notes.length - _maxCommentTokenNotes} observações adicionais em '
          '`$explainDirName/$explainFileName`',
  ];
  return lines.join('\n');
}

String _md(String s) => '`${s.replaceAll('`', "'")}`';

String _mdLiteral(CodeLiteral l) {
  final name = l.name == null ? '' : '${l.name}: ';
  return switch (l.kind) {
    LiteralKinds.propAdded =>
      '`${l.name}` adicionado${l.after.isEmpty ? '' : ' (${_md(l.after)})'}',
    LiteralKinds.propRemoved =>
      '`${l.name}` removido${l.before.isEmpty ? '' : ' (antes: ${_md(l.before)})'}',
    _ when l.before.isEmpty => '${name}adicionado ${_md(l.after)}',
    _ when l.after.isEmpty => '${name}removido ${_md(l.before)}',
    _ => '$name${_md(l.before)} → ${_md(l.after)}',
  };
}

String _pctText(double v) =>
    v >= 10 ? '${v.toStringAsFixed(1)}%' : '${v.toStringAsFixed(2)}%';

/// Keeps the longest prefix of [entries] that fits [budget] with the
/// "…and K more" line; when none fits, returns a string longer than
/// [budget] so the caller uses its stub.
String _renderExplain(
  List<String> entries,
  String? partial,
  int budget, [
  String? tokens,
]) {
  String compose(int n, String? tokens) => [
        ...entries.take(n),
        if (n < entries.length)
          '…e mais ${entries.length - n}; veja '
              '`$explainDirName/$explainFileName` na prévia.',
        if (tokens != null) tokens,
        if (partial != null) partial,
      ].join('\n\n');
  // Components first: the token notes are dropped before any entry.
  for (var n = entries.length; n > 0; n--) {
    if (tokens != null) {
      final text = compose(n, tokens);
      if (text.length <= budget) return text;
    }
    final text = compose(n, null);
    if (text.length <= budget) return text;
  }
  return ' ' * (budget + 1);
}

/// Writes `<dir>/morphix-explain/explain.json` and returns the file.
File writeExplain(String dir, ExplainResult result) {
  final folder = Directory('$dir/$explainDirName')..createSync(recursive: true);
  return File('${folder.path}/$explainFileName')
    ..writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(result.toJson()),
    );
}
