import 'dart:convert';
import 'dart:io';

/// Builds the exact request and review text before any network access.
class SupportDraft {
  SupportDraft._(
    this.provider,
    this.destination,
    this.visibility,
    this.uri,
    this.contentType,
    this.payload,
  );

  final String provider;
  final String destination;
  final String visibility;
  final Uri uri;
  final String contentType;
  final Object payload;

  factory SupportDraft.fromJson(Object? input) {
    if (input is! Map) throw const FormatException('Expected a JSON object');
    String requiredText(String key) {
      final value = input[key];
      if (value is! String || value.trim().isEmpty) {
        throw FormatException('Missing or invalid $key');
      }
      return value;
    }

    String segment(String key) {
      final value = requiredText(key);
      if (value != value.trim() ||
          value == '.' ||
          value == '..' ||
          value.contains(RegExp(r'[/\\?#\x00-\x1f\x7f]'))) {
        throw FormatException('Invalid $key');
      }
      return value;
    }

    final provider = requiredText('provider');
    final visibility = requiredText('visibility');
    if (!const {'public', 'private', 'unknown'}.contains(visibility)) {
      throw const FormatException('Invalid visibility');
    }
    final title = requiredText('title');
    final body = requiredText('body');
    if (title.contains(RegExp(r'[\r\n\x00-\x1f\x7f]'))) {
      throw const FormatException('Invalid title');
    }
    final rawLabels = input['labels'] ?? <Object>[];
    if (rawLabels is! List ||
        rawLabels.any(
          (value) =>
              value is! String ||
              value.trim().isEmpty ||
              value != value.trim() ||
              value.contains(RegExp(r'[;\x00-\x1f\x7f]')),
        )) {
      throw const FormatException('Invalid labels');
    }
    final labels = rawLabels.cast<String>();
    if (provider == 'github') {
      final repository = requiredText('repository');
      if (!RegExp(
            r'^[A-Za-z0-9](?:[A-Za-z0-9-]{0,37}[A-Za-z0-9])?/[A-Za-z0-9._-]+$',
          ).hasMatch(repository) ||
          repository.endsWith('/.') ||
          repository.endsWith('/..')) {
        throw const FormatException('Invalid repository');
      }
      return SupportDraft._(
        provider,
        repository,
        visibility,
        Uri.https('api.github.com', '/repos/$repository/issues'),
        'application/json',
        {'title': title, 'body': body, 'labels': labels},
      );
    }
    if (provider == 'azure') {
      final org = segment('organization');
      final project = segment('project');
      final type = segment('workItemType');
      final uri = Uri(
        scheme: 'https',
        host: 'dev.azure.com',
        pathSegments: [org, project, '_apis', 'wit', 'workitems', '\$$type'],
        queryParameters: {'api-version': '7.1'},
      );
      return SupportDraft._(
        provider,
        '$org / $project / $type',
        visibility,
        uri,
        'application/json-patch+json',
        [
          {'op': 'add', 'path': '/fields/System.Title', 'value': title},
          {
            'op': 'add',
            'path': '/fields/System.Description',
            'value': '<pre>${const HtmlEscape().convert(body)}</pre>',
          },
          if (labels.isNotEmpty)
            {
              'op': 'add',
              'path': '/fields/System.Tags',
              'value': labels.join('; '),
            },
        ],
      );
    }
    throw const FormatException('Unknown provider');
  }

  String preview() => const JsonEncoder.withIndent('  ').convert({
    'provider': provider,
    'destination': destination,
    'visibility': visibility,
    'method': 'POST',
    'url': uri.toString(),
    'contentType': contentType,
    'payload': payload,
  });
}

/// A failed or malformed response after POST has an unknown creation outcome.
Future<String> createSupport(
  HttpClient client,
  SupportDraft draft,
  String token,
) async {
  if (token.trim().isEmpty)
    throw const FormatException('Missing creation token');
  final request = await client.postUrl(draft.uri);
  request.followRedirects = false;
  request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
  request.headers.set(HttpHeaders.userAgentHeader, 'Morphix-support-create');
  request.headers.set(HttpHeaders.acceptHeader, 'application/json');
  request.headers.set(HttpHeaders.contentTypeHeader, draft.contentType);
  if (draft.provider == 'github') {
    request.headers.set('X-GitHub-Api-Version', '2022-11-28');
  }
  request.add(utf8.encode(jsonEncode(draft.payload)));
  final response = await request.close();
  if (response.statusCode != (draft.provider == 'github' ? 201 : 200)) {
    throw const HttpException('Creation outcome not confirmed');
  }
  final bytes = <int>[];
  await for (final chunk in response) {
    if (bytes.length + chunk.length > 1024 * 1024) {
      throw const FormatException('Creation outcome not confirmed');
    }
    bytes.addAll(chunk);
  }
  final result = jsonDecode(utf8.decode(bytes));
  final id = result is Map
      ? result[draft.provider == 'github' ? 'number' : 'id']
      : null;
  if (id is! int || id <= 0) {
    throw const FormatException('Creation outcome not confirmed');
  }
  if (draft.provider == 'github') {
    return 'https://github.com/${draft.destination}/issues/$id';
  }
  final segments = draft.uri.pathSegments;
  return Uri(
    scheme: 'https',
    host: 'dev.azure.com',
    pathSegments: [segments[0], segments[1], '_workitems', 'edit', '$id'],
  ).toString();
}

Future<void> main(List<String> args) async {
  try {
    if (args.isEmpty ||
        args.length > 2 ||
        (args.length == 2 && args[1] != '--create')) {
      throw const FormatException(
        'Usage: dart create.dart <draft.json> [--create]',
      );
    }
    final draft = SupportDraft.fromJson(
      jsonDecode(await File(args[0]).readAsString()),
    );
    stdout.writeln(draft.preview());
    if (args.length == 1) return;
    if (!stdin.hasTerminal) {
      throw const FormatException('Creation requires interactive confirmation');
    }
    stdout.write(
      '\nReview destination, visibility and full payload above. Type CREATE to confirm: ',
    );
    if (stdin.readLineSync() != 'CREATE') {
      throw const FormatException('Creation cancelled');
    }
    final token = Platform.environment['MORPHIX_SUPPORT_CREATE_TOKEN'] ?? '';
    if (token.trim().isEmpty)
      throw const FormatException('Missing MORPHIX_SUPPORT_CREATE_TOKEN');
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final url = await createSupport(
        client,
        draft,
        token,
      ).timeout(const Duration(seconds: 45));
      stdout.writeln('Created: $url');
    } finally {
      client.close(force: true);
    }
  } catch (_) {
    stderr.writeln(
      'Not confirmed. If a request was sent, its outcome is uncertain; check the tracker before retrying.',
    );
    exitCode = 1;
  }
}
