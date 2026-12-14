/// In-memory analytics contracts for tests. Use synthetic expectations only.
library;

import 'package:morphix_catalog/analytics_report.dart';

export 'package:morphix_catalog/analytics_report.dart' show AnalyticsProblem;

/// One event per step, with an exact allowlist of required scalar properties.
class ExpectedEvent {
  ExpectedEvent(this.step, this.name,
      {Map<String, Object?> properties = const {}})
      : properties = Map.unmodifiable(properties) {
    if (step.trim().isEmpty || name.trim().isEmpty) {
      throw ArgumentError('Step and event name are required.');
    }
    for (final entry in properties.entries) {
      final value = entry.value;
      if (entry.key.trim().isEmpty ||
          !(value == null ||
              value is String ||
              value is bool ||
              (value is num && value.isFinite))) {
        throw ArgumentError(
            'Use named properties with finite scalar values or null.');
      }
    }
  }

  final String step;
  final String name;
  final Map<String, Object?> properties;
}

/// Only identifiers from the expected contract appear in diagnostics.
typedef AnalyticsIssue = ({
  AnalyticsProblem problem,
  String? step,
  String? event,
  String? property,
});

typedef _EventKey = (String, String);

/// Use a fresh collector for each flag configuration. No payloads are logged
/// or retained. Events may arrive in any order.
class AnalyticsCollector {
  AnalyticsCollector(Iterable<ExpectedEvent> events) {
    for (final event in events) {
      final key = (event.step, event.name);
      if (_expected.containsKey(key)) {
        throw ArgumentError('Declare each step/event pair once.');
      }
      _expected[key] = event;
    }
    if (_expected.isEmpty) {
      throw ArgumentError('At least one expected event is required.');
    }
  }

  final _expected = <_EventKey, ExpectedEvent>{};
  final _seen = <_EventKey>{};
  final _issues = <AnalyticsIssue>{};

  /// A snapshot including events still missing at the time of the check.
  List<AnalyticsIssue> get issues => List.unmodifiable([
        ..._issues,
        for (final entry in _expected.entries)
          if (!_seen.contains(entry.key))
            _issue(AnalyticsProblem.missingEvent, entry.value),
      ]);

  void record(String step, String name,
      {Map<String, Object?> properties = const {}}) {
    final key = (step, name);
    final event = _expected[key];
    if (event == null) {
      _issues.add(_issue(AnalyticsProblem.unexpectedEvent));
      return;
    }
    if (!_seen.add(key)) {
      _issues.add(_issue(AnalyticsProblem.duplicateEvent, event));
    }
    for (final entry in event.properties.entries) {
      if (!properties.containsKey(entry.key)) {
        _issues.add(_issue(AnalyticsProblem.missingProperty, event, entry.key));
      } else if (entry.value != properties[entry.key]) {
        _issues.add(_issue(AnalyticsProblem.wrongValue, event, entry.key));
      }
    }
    if (properties.keys.any((key) => !event.properties.containsKey(key))) {
      _issues.add(_issue(AnalyticsProblem.forbiddenProperty, event));
    }
  }

  AnalyticsIssue _issue(AnalyticsProblem problem,
          [ExpectedEvent? event, String? property]) =>
      (
        problem: problem,
        step: event?.step,
        event: event?.name,
        property: property
      );
}

/// Builds a JSON-ready snapshot for CI. Use only public, synthetic scenario
/// IDs and contract identifiers. No property values or unknown names leave
/// the collector. Observed counts refer to distinct expected events seen.
Map<String, Object> buildAnalyticsReport(
    Map<String, AnalyticsCollector> scenarios) {
  final validId = RegExp(r'^[a-zA-Z0-9_.-]+$');
  if (scenarios.isEmpty || scenarios.keys.any((id) => !validId.hasMatch(id))) {
    throw ArgumentError('Provide scenarios with simple non-empty IDs.');
  }

  final results = <Map<String, Object>>[];
  for (final entry in scenarios.entries) {
    final collector = entry.value;
    final issues = collector.issues;
    results.add({
      'id': entry.key,
      'expectedEvents': collector._expected.length,
      'observedEvents': collector._seen.length,
      'passed': issues.isEmpty,
      'issues': [
        for (final issue in issues)
          {
            'problem': issue.problem.name,
            if (issue.step != null) 'step': issue.step,
            if (issue.event != null) 'event': issue.event,
            if (issue.property != null) 'property': issue.property,
          },
      ],
    });
  }
  return {
    'schemaVersion': 1,
    'passed': results.every((result) => result['passed'] == true),
    'scenarios': results,
  };
}
