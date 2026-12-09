/// What never leaves the CI machine for an AI provider: files matched by
/// `ai.redact` (plus a fixed list of secret-holding files) are left out of
/// the prompt, and every diff line that is sent goes through
/// [redactSecretsInText].
library;

import '../ci_explain.dart' show redactSecretsInText;

/// Always excluded, whatever `ai.redact` says.
const builtInRedactGlobs = [
  '**/.env',
  '**/.env.*',
  '**/*.env',
  '**/*.pem',
  '**/*.key',
  '**/*.p12',
  '**/*.pfx',
  '**/*.jks',
  '**/*.keystore',
  '**/key.properties',
  '**/google-services.json',
  '**/GoogleService-Info.plist',
  '**/secrets/**',
];

class RedactionPolicy {
  RedactionPolicy(List<String> globs)
    : _patterns = [
        for (final g in {...builtInRedactGlobs, ...globs})
          if (g.trim().isNotEmpty) globToRegExp(g.trim()),
      ];

  final List<RegExp> _patterns;

  /// [path] (repository-relative, `/` separators) must not be sent.
  bool excludes(String path) {
    final p = path.replaceAll(r'\', '/').replaceFirst(RegExp(r'^\./'), '');
    return _patterns.any((r) => r.hasMatch(p));
  }

  /// [line] safe to send: secret-shaped values replaced.
  String line(String line) => redactSecretsInText(line);
}

/// `**` crosses folders (and matches none), `*` and `?` stay inside one
/// folder. A glob without `/` matches the file name in any folder.
RegExp globToRegExp(String glob) {
  var g = glob.replaceAll(r'\', '/').replaceFirst(RegExp(r'^\./'), '');
  if (g.startsWith('/')) g = g.substring(1);
  if (!g.contains('/')) g = '**/$g';
  final out = StringBuffer('^');
  for (var i = 0; i < g.length; i++) {
    final c = g[i];
    if (c == '*') {
      final dbl = i + 1 < g.length && g[i + 1] == '*';
      if (dbl) {
        final slash = i + 2 < g.length && g[i + 2] == '/';
        // `**/` = zero or more folders; a trailing `**` = anything.
        out.write(slash ? '(?:.*/)?' : '.*');
        i += slash ? 2 : 1;
      } else {
        out.write('[^/]*');
      }
    } else if (c == '?') {
      out.write('[^/]');
    } else {
      out.write(RegExp.escape(c));
    }
  }
  out.write(r'$');
  return RegExp(out.toString());
}
