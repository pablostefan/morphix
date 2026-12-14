/// Shared contract for published test analytics.
library;

enum AnalyticsProblem {
  missingEvent,
  duplicateEvent,
  unexpectedEvent,
  missingProperty,
  wrongValue,
  forbiddenProperty,
}

const maxAnalyticsBytes = 1024 * 1024;
const _scenarioId = r'^[a-zA-Z0-9_.-]+$';
final _issueProblems =
    AnalyticsProblem.values.map((problem) => problem.name).toSet();

/// Checks the complete public schema before publication or display.
bool isAnalyticsReport(Object? value) {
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
    if (expected is! int || expected < 1 || expected > 9007199254740991) {
      return false;
    }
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
