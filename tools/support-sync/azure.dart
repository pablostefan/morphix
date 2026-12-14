import 'tracker.dart';

const _apiVersion = '7.1';
const _batchSize = 200;

Future<List<TrackerItem>> azureIssues(
  TrackerRequest request,
  String organization,
  String project,
  String label,
) async {
  _validatePathSegment(organization, 'organization');
  _validatePathSegment(project, 'project');
  _validateLabel(label);

  final wiqlUri = _azureUri(organization, project, ['_apis', 'wit', 'wiql']);
  final wiqlResult = await request(
    wiqlUri,
    body: <String, Object?>{
      'query':
          "SELECT [System.Id] FROM WorkItems "
          "WHERE [System.TeamProject] = @project "
          "AND [System.Tags] CONTAINS '${_escapeWiqlLiteral(label)}' "
          'ORDER BY [System.Id]',
    },
  );
  final wiql = _asMap(wiqlResult, 'WIQL response');
  final workItems = wiql['workItems'];
  if (workItems is! List) {
    throw const FormatException('WIQL response has no workItems list');
  }

  final ids = <int>[];
  final seenIds = <int>{};
  for (final value in workItems) {
    final entry = _asMap(value, 'WIQL work item');
    final id = entry['id'];
    if (id is! int || id <= 0) {
      throw const FormatException('WIQL work item has an invalid id');
    }
    if (!seenIds.add(id)) {
      throw const FormatException('WIQL response contains a duplicate id');
    }
    ids.add(id);
  }

  final results = <TrackerItem>[];
  for (var offset = 0; offset < ids.length; offset += _batchSize) {
    final end = offset + _batchSize < ids.length
        ? offset + _batchSize
        : ids.length;
    final batchIds = ids.sublist(offset, end);
    final response = await request(
      _azureUri(organization, project, ['_apis', 'wit', 'workitemsbatch']),
      body: <String, Object?>{
        'ids': batchIds,
        'fields': <String>['System.Title', 'System.Tags'],
      },
    );
    final batch = _asMap(response, 'work items batch response');
    final values = batch['value'];
    if (values is! List || values.length != batchIds.length) {
      throw const FormatException('Incomplete work items batch response');
    }

    final batchSeen = <int>{};
    for (final value in values) {
      final entry = _asMap(value, 'work item');
      final id = entry['id'];
      final fields = _asMap(entry['fields'], 'work item fields');
      final title = fields['System.Title'];
      final rawTags = fields['System.Tags'];
      if (id is! int ||
          !batchIds.contains(id) ||
          !batchSeen.add(id) ||
          title is! String ||
          title.trim().isEmpty ||
          rawTags is! String) {
        throw const FormatException('Incomplete or invalid work item');
      }

      final tags = rawTags
          .split(';')
          .map((tag) => tag.trim())
          .where((tag) => tag.isNotEmpty)
          .toList(growable: false);
      if (tags.any((tag) => tag.toLowerCase() == label.toLowerCase())) {
        results.add(
          TrackerItem(
            number: id,
            title: title,
            tags: tags,
            url: _workItemUrl(organization, project, id),
          ),
        );
      }
    }

    if (batchSeen.length != batchIds.length) {
      throw const FormatException('Incomplete work items batch response');
    }
  }
  return results;
}

Uri _azureUri(String organization, String project, List<String> suffix) => Uri(
  scheme: 'https',
  host: 'dev.azure.com',
  pathSegments: <String>[organization, project, ...suffix],
  queryParameters: const <String, String>{'api-version': _apiVersion},
);

String _workItemUrl(String organization, String project, int id) => Uri(
  scheme: 'https',
  host: 'dev.azure.com',
  pathSegments: <String>[organization, project, '_workitems', 'edit', '$id'],
).toString();

void _validatePathSegment(String value, String name) {
  if (value.trim().isEmpty ||
      value == '.' ||
      value == '..' ||
      value.contains('/') ||
      value.contains('\\') ||
      value.contains('?') ||
      value.contains('#') ||
      value.codeUnits.any((unit) => unit < 0x20 || unit == 0x7f)) {
    throw ArgumentError.value(value, name, 'must be a safe Azure path segment');
  }
}

void _validateLabel(String label) {
  if (label.trim().isEmpty ||
      label.contains(';') ||
      label.codeUnits.any((unit) => unit < 0x20 || unit == 0x7f)) {
    throw ArgumentError.value(label, 'label', 'must be a single non-empty tag');
  }
}

String _escapeWiqlLiteral(String value) => value.replaceAll("'", "''");

Map<Object?, Object?> _asMap(Object? value, String description) {
  if (value is Map<Object?, Object?>) return value;
  throw FormatException('$description is not an object');
}
