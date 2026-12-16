import 'dart:convert';
import 'dart:io';

import 'azure.dart';
import 'github.dart';
import 'tracker.dart';

String requiredSetting(Map<String, String> env, String key) {
  final value = env[key]?.trim() ?? '';
  if (value.isEmpty) throw FormatException('Missing $key');
  return value;
}

TrackerRequest authenticatedRequest(
  HttpClient client,
  String host,
  String token,
) {
  return (uri, {body}) async {
    if (uri.scheme != 'https' ||
        uri.host != host ||
        uri.port != 443 ||
        uri.userInfo.isNotEmpty) {
      throw const FormatException('Unexpected tracker origin');
    }
    final request = await client.openUrl(body == null ? 'GET' : 'POST', uri);
    request.followRedirects = false;
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    request.headers.set(HttpHeaders.userAgentHeader, 'Morphix-support-sync');
    if (host == 'api.github.com') {
      request.headers.set('X-GitHub-Api-Version', '2022-11-28');
    }
    if (body != null) {
      request.headers.contentType = ContentType.json;
      request.add(utf8.encode(jsonEncode(body)));
    }
    final response = await request.close();
    if (response.statusCode != 200) {
      throw HttpException('Tracker HTTP ${response.statusCode}');
    }
    // Bound memory use even when the server does not provide Content-Length.
    const maxBytes = 10 * 1024 * 1024;
    final bytes = <int>[];
    await for (final chunk in response) {
      if (bytes.length + chunk.length > maxBytes) {
        throw const FormatException('Tracker response too large');
      }
      bytes.addAll(chunk);
    }
    return jsonDecode(utf8.decode(bytes));
  };
}

Map<String, Object> toIssue(TrackerItem item, String label) {
  final tags = item.tags.map((tag) => tag.trim()).toList();
  if (!tags.any((tag) => tag.toLowerCase() == label) ||
      item.number <= 0 ||
      item.title.trim().isEmpty) {
    throw const FormatException('Invalid tracker item');
  }
  String? field(String key) {
    final prefix = 'mx-$key:';
    final matches = tags.where((tag) => tag.toLowerCase().startsWith(prefix));
    if (matches.isEmpty) return null;
    if (matches.length != 1 || matches.single.length == prefix.length) {
      throw FormatException('Check $prefix on item #${item.number}');
    }
    return matches.single.substring(prefix.length);
  }

  final component = field('component');
  final status = field('status') ?? 'pending';
  final fix = field('pr');
  final cut = field('cut');
  if (component == null ||
      component.trim() != component ||
      !const {'pending', 'confirmed', 'excluded'}.contains(status) ||
      (fix != null &&
          (status != 'confirmed' || !RegExp(r'^[1-9][0-9]*$').hasMatch(fix))) ||
      (cut != null && (fix == null || cut.trim() != cut))) {
    throw FormatException('Check support tags on item #${item.number}');
  }
  return {
    'id': '#${item.number}',
    'componentId': component,
    'scenario': item.title.trim(),
    'status': status,
    'url': item.url,
    if (fix != null) 'fixPr': fix,
    if (cut != null) 'cutId': cut,
  };
}

Future<void> syncSupport(
  Directory root,
  Map<String, String> env,
  TrackerRequest request,
) async {
  final provider = requiredSetting(env, 'MORPHIX_SUPPORT_PROVIDER');
  final scope = env['MORPHIX_SCOPE'] ?? '';
  if (scope.isNotEmpty && !RegExp(r'^[a-z0-9][a-z0-9_-]*$').hasMatch(scope)) {
    throw const FormatException('Invalid MORPHIX_SCOPE');
  }
  final label = scope.isEmpty ? 'morphix-support' : 'morphix-support-$scope';
  final impact = Directory('${root.path}/_morphix/impact');
  final index = File('${impact.path}/index.json');
  final output = File('${impact.path}/support.json');
  for (final path in [root, impact.parent, impact, index, output]) {
    if (FileSystemEntity.isLinkSync(path.path)) {
      throw const FormatException('Symlink in publication path');
    }
  }
  bool matchesScope(Map value) => scope.isEmpty
      ? !value.containsKey('teamScope')
      : value['teamScope'] == scope;
  final data = jsonDecode(await index.readAsString());
  if (data is! Map ||
      data['schemaVersion'] != 1 ||
      !matchesScope(data) ||
      data['prs'] is! List ||
      data['cuts'] is! List) {
    throw const FormatException('Invalid impact index or team mismatch');
  }
  final azure = provider == 'azure';
  if (!azure && provider != 'github')
    throw const FormatException('Unknown provider');
  final repository = azure ? '' : requiredSetting(env, 'GITHUB_REPOSITORY');
  final org = azure ? requiredSetting(env, 'MORPHIX_AZURE_ORG') : '';
  final project = azure ? requiredSetting(env, 'MORPHIX_AZURE_PROJECT') : '';
  final source = azure ? 'azure:$org/$project' : 'github:$repository';
  if (await output.exists()) {
    final previous = jsonDecode(await output.readAsString());
    if (previous is! Map ||
        previous['syncSource'] != source ||
        previous['schemaVersion'] != 1 ||
        !matchesScope(previous)) {
      throw const FormatException(
        'Existing list is manual or belongs to another source',
      );
    }
  }

  final items = azure
      ? await azureIssues(request, org, project, label)
      : await githubIssues(request, repository, label);
  if (items.map((item) => item.number).toSet().length != items.length) {
    throw const FormatException('Duplicate tracker item');
  }
  items.sort((a, b) => b.number.compareTo(a.number));
  final snapshot = const JsonEncoder.withIndent('  ').convert({
    'schemaVersion': 1,
    'syncSource': source,
    if (scope.isNotEmpty) 'teamScope': scope,
    'issues': [for (final item in items) toIssue(item, label)],
  });
  final staging = await impact.createTemp('.support-');
  try {
    final file = await File('${staging.path}/support.json')
        .writeAsString('$snapshot\n', flush: true);
    await file.rename(output.path);
  } finally {
    await staging.delete(recursive: true);
  }
  stdout.writeln('Support snapshot ready (${items.length} items).');
}

Future<void> main(List<String> args) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    if (args.length != 1) {
      throw const FormatException('Usage: dart sync.dart <site-root>');
    }
    final env = Platform.environment;
    final host = env['MORPHIX_SUPPORT_PROVIDER'] == 'azure'
        ? 'dev.azure.com'
        : 'api.github.com';
    final send = authenticatedRequest(
      client,
      host,
      requiredSetting(env, 'MORPHIX_SUPPORT_TOKEN'),
    );
    await syncSupport(
      Directory(args.single),
      env,
      (uri, {body}) =>
          send(uri, body: body).timeout(const Duration(seconds: 45)),
    );
  } on FormatException catch (error) {
    stderr.writeln(
      error.source == null
          ? error.message
          : 'Invalid JSON from site or tracker.',
    );
    exitCode = 1;
  } on HttpException catch (error) {
    stderr.writeln(
      error.message.startsWith('Tracker HTTP ')
          ? error.message
          : 'Tracker request failed.',
    );
    exitCode = 1;
  } catch (_) {
    stderr.writeln(
      'Support sync failed. Check site, permissions and tracker availability.',
    );
    exitCode = 1;
  } finally {
    client.close(force: true);
  }
}
