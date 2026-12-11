import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'config.dart';

const _limit = 5 * 1024 * 1024;
const _timeout = Duration(seconds: 12);

/// Only the service chooses API routes and artifact names. No direct URL input.
class Source {
  Source(this.config);
  final Config config;

  Future<Object?> api(String suffix, {String? fixture, int? page}) async {
    if (config.fixtureDir != null) {
      return fixture == null ? null : _file(fixture);
    }
    final parts = suffix.split('/');
    if (!parts.every((part) => safeRelativePath(part))) {
      throw const ContextError('Invalid API route.');
    }
    final uri = Uri.https(
      'api.github.com',
      '/repos/${config.repository}/$suffix',
      page == null ? null : {'per_page': '100', 'page': '$page'},
    );
    return _get(uri, authenticated: true);
  }

  Future<Object?> artifact(
    String branch,
    String sha,
    String artifact,
    String fixture,
  ) async {
    if (!const {
      'morphix-review.json',
      'morphix-diff/report.json',
      'morphix-graph/graph.json',
      'morphix_manifest.json',
    }.contains(artifact)) {
      throw const ContextError('Invalid artifact name.');
    }
    if (config.fixtureDir != null) return _file('$fixture/$artifact');
    final uri = config.preview(branch, artifact, sha);
    return uri == null ? null : _get(uri);
  }

  Future<Object?> _file(String relative) async {
    if (!safeRelativePath(relative)) {
      throw const ContextError('Invalid fixture path.');
    }
    final root = await Directory(config.fixtureDir!).resolveSymbolicLinks();
    final file = File(p.joinAll([root, ...relative.split('/')]));
    if (!await file.exists()) return null;
    final real = await file.resolveSymbolicLinks();
    if (!p.isWithin(root, real) ||
        await FileSystemEntity.type(real) != FileSystemEntityType.file) {
      throw const ContextError('Fixture escapes configured directory.');
    }
    final length = await File(real).length();
    if (length > _limit) {
      throw const ContextError('Fixture exceeds byte limit.');
    }
    return _decode(await _readBounded(File(real).openRead()).timeout(_timeout));
  }

  Future<Object?> _get(Uri uri, {bool authenticated = false}) async {
    // Exact origins, no redirects, no proxies, no token on Pages requests.
    if (uri.scheme != 'https' ||
        uri.hasPort ||
        uri.userInfo.isNotEmpty ||
        uri.host != (authenticated ? 'api.github.com' : config.site.host)) {
      throw const ContextError('Disallowed request origin.');
    }
    final client = HttpClient()..connectionTimeout = _timeout;
    client.findProxy = (_) => 'DIRECT';
    try {
      return await (() async {
        final req = await client.getUrl(uri);
        req.followRedirects = false;
        req.headers.set(HttpHeaders.acceptHeader, 'application/json');
        req.headers.set(HttpHeaders.userAgentHeader, 'morphix-mcp');
        if (authenticated && config.token?.isNotEmpty == true) {
          req.headers.set(
            HttpHeaders.authorizationHeader,
            'Bearer ${config.token}',
          );
        }
        final response = await req.close();
        if (response.statusCode == 404 || response.statusCode == 410) {
          return null;
        }
        if (response.statusCode != 200) {
          throw ContextError('Read failed (HTTP ${response.statusCode}).');
        }
        if (response.contentLength > _limit) {
          throw const ContextError('Response exceeds byte limit.');
        }
        return _decode(await _readBounded(response));
      })().timeout(_timeout);
    } on ContextError {
      rethrow;
    } on Object {
      // Never expose raw exceptions/headers/body (which may include credentials).
      throw const ContextError('HTTPS read failed or timed out.');
    } finally {
      client.close(force: true);
    }
  }

  Future<List<int>> _readBounded(Stream<List<int>> stream) async {
    final bytes = <int>[];
    await for (final chunk in stream) {
      if (bytes.length + chunk.length > _limit) {
        throw const ContextError('Response exceeds byte limit.');
      }
      bytes.addAll(chunk);
    }
    return bytes;
  }

  Object? _decode(List<int> bytes) {
    try {
      return jsonDecode(utf8.decode(bytes));
    } on FormatException {
      throw const ContextError('Invalid JSON evidence.');
    }
  }
}
