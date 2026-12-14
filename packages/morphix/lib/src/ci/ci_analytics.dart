import 'dart:convert';
import 'dart:io';

import 'package:morphix/analytics_testing.dart';

import 'ci_errors.dart';

const _maxAnalyticsBytes = 1024 * 1024;
const _scenarioId = r'^[a-zA-Z0-9_.-]+$';
final _issueProblems =
    AnalyticsProblem.values.map((problem) => problem.name).toSet();

/// Validates and copies the optional test analytics report into a preview.
/// Validation failures are represented by MX-904 and never include payloads.
void publishAnalyticsReport({
  required String sourcePath,
  required Directory dest,
}) {
  try {
    final sourceType = FileSystemEntity.typeSync(
      sourcePath,
      followLinks: false,
    );
    if (sourceType != FileSystemEntityType.file) {
      throw const FormatException();
    }

    final source = File(sourcePath);
    if (source.lengthSync() > _maxAnalyticsBytes) {
      throw const FormatException();
    }
    final bytes = source.readAsBytesSync();
    if (bytes.length > _maxAnalyticsBytes) throw const FormatException();

    final decoded = jsonDecode(utf8.decode(bytes));
    if (!_validReport(decoded)) throw const FormatException();

    // Re-encoding also removes duplicate JSON object keys before publication.
    final reportBytes = utf8.encode(jsonEncode(decoded));
    if (reportBytes.length > _maxAnalyticsBytes) throw const FormatException();
    final target = File('${dest.path}/morphix-analytics/analytics.json');
    target.parent.createSync(recursive: true);
    target.writeAsBytesSync(reportBytes, flush: true);
  } on MorphixCiError {
    rethrow;
  } on Object {
    throw MorphixCiError.of(MorphixCiCode.analyticsInvalid);
  }
}

bool _validReport(Object? value) {
  if (value is! Map ||
      !_hasKeys(value, {'schemaVersion', 'passed', 'scenarios'})) {
    return false;
  }
  if (value['schemaVersion'] != 1 || value['passed'] is! bool) return false;
  final scenarios = value['scenarios'];
  if (scenarios is! List || scenarios.isEmpty) return false;

  var allPassed = true;
  final ids = <String>{};
  for (final scenario in scenarios) {
    if (scenario is! Map ||
        !_hasKeys(scenario, {
          'id',
          'expectedEvents',
          'observedEvents',
          'passed',
          'issues',
        })) {
      return false;
    }
    final id = scenario['id'];
    final expected = scenario['expectedEvents'];
    final observed = scenario['observedEvents'];
    final passed = scenario['passed'];
    final issues = scenario['issues'];
    if (id is! String || !RegExp(_scenarioId).hasMatch(id) || !ids.add(id)) {
      return false;
    }
    if (expected is! int || expected < 1 || expected > 9007199254740991)
      return false;
    if (observed is! int || observed < 0 || observed > expected) return false;
    if (passed is! bool || issues is! List) return false;
    if (passed && observed != expected) return false;
    for (final issue in issues) {
      if (!_validIssue(issue)) return false;
    }
    if (passed != issues.isEmpty) return false;
    allPassed = allPassed && passed;
  }
  return value['passed'] == allPassed;
}

bool _validIssue(Object? value) {
  if (value is! Map || value['problem'] is! String) return false;
  final problem = value['problem'] as String;
  if (!_issueProblems.contains(problem)) return false;

  final allowed = switch (problem) {
    'missingEvent' || 'duplicateEvent' || 'forbiddenProperty' => {
        'problem',
        'step',
        'event'
      },
    'missingProperty' || 'wrongValue' => {
        'problem',
        'step',
        'event',
        'property'
      },
    'unexpectedEvent' => {'problem'},
    _ => const <String>{},
  };
  if (!_hasKeys(value, allowed)) return false;
  for (final key in allowed.where((key) => key != 'problem')) {
    if (value.containsKey(key) &&
        (value[key] is! String || (value[key] as String).trim().isEmpty)) {
      return false;
    }
  }
  return true;
}

bool _hasKeys(Map value, Set<String> required) =>
    value.keys.every((key) => key is String && required.contains(key)) &&
    required.every(value.containsKey);
