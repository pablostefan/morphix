/// Cache of the AI narration (A1), keyed by the hash of the whole request.
///
/// The request already holds the evidence (diffs and facts), the model and
/// the rules, so the same hash always asks the same question. The cache
/// keeps the raw provider answer and its usage, never the validated
/// narration: [narrateExplain] validates it again against the current facts.
library;

import 'dart:convert';
import 'dart:io';

import 'provider.dart';

/// Where raw provider answers are kept between runs.
abstract class AiCache {
  /// The stored answer of [hash], or null when there is none.
  Map<String, Object?>? read(String hash);

  /// Stores [json] under [hash]. Never throws: a cache that cannot write is
  /// just a cache that never hits.
  void write(String hash, Map<String, Object?> json);
}

/// [AiCache] in `<dir>/<hash>.json` (`<root>/.morphix/ai-cache`).
class FileAiCache implements AiCache {
  const FileAiCache(this.dir);

  final String dir;

  File _file(String hash) => File('$dir/$hash.json');

  @override
  Map<String, Object?>? read(String hash) {
    try {
      final decoded = jsonDecode(_file(hash).readAsStringSync());
      return decoded is Map ? decoded.cast<String, Object?>() : null;
    } on Object {
      return null;
    }
  }

  @override
  void write(String hash, Map<String, Object?> json) {
    try {
      Directory(dir).createSync(recursive: true);
      _file(hash).writeAsStringSync(jsonEncode(json));
    } on FileSystemException {
      // Nothing to do: the next run asks the provider again.
    }
  }
}

/// FNV-1a 64 bits, in hex, of the whole request: provider, model, rules,
/// facts and answer schema.
String aiRequestHash(String provider, String model, AiRequest request) {
  final bytes = utf8.encode(
    [
      provider,
      model,
      request.system,
      request.user,
      jsonEncode(request.schema),
    ].join('\n'),
  );
  var h = 0xcbf29ce484222325;
  for (final b in bytes) {
    h = (h ^ b) * 0x100000001b3;
  }
  String half(int v) => (v & 0xffffffff).toRadixString(16).padLeft(8, '0');
  return '${half(h >>> 32)}${half(h)}';
}
