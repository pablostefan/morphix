typedef FuzzFinding = ({
  String story,
  String kind,
  String? status,
  String message,
  String? location,
  int cases,
  String label,
  num width,
  num scale,
});

/// Published CI evidence only. Novelty requires complete coverage and a
/// matching Base. A partial run can still supply reproduction examples.
class FuzzReport {
  FuzzReport._(this.byComponent, this.stories, this.cases, this.comparable);

  final Map<String, List<FuzzFinding>> byComponent;
  final int stories;
  final int cases;
  final bool comparable;

  Iterable<FuzzFinding> get findings => byComponent.values.expand((v) => v);
  int newCount(String id) => comparable
      ? (byComponent[id]?.where((f) => f.status == 'new').length ?? 0)
      : 0;

  static FuzzReport? parse(
    Map<String, Object?> data,
    Map<String, Object?> axis, {
    required bool matchesBase,
  }) {
    final done = data['done'];
    final truncated = data['truncated'];
    final components = data['components'];
    if (done is! bool ||
        truncated is! bool ||
        components is! Map<String, Object?>) {
      return null;
    }
    final results = <String, List<FuzzFinding>>{};
    var stories = 0;
    var cases = 0;
    var complete =
        done &&
        !truncated &&
        data['comparison'] == 'available' &&
        axis['comparison'] == 'available' &&
        matchesBase;
    for (final component in components.entries) {
      final value = component.value;
      if (value is! Map<String, Object?>) return null;
      final variations = value['stories'];
      if (variations is! Map<String, Object?> || variations.isEmpty) {
        return null;
      }
      final findings = results[component.key] = <FuzzFinding>[];
      for (final entry in variations.entries) {
        final story = entry.value;
        if (story is! Map<String, Object?>) return null;
        final count = story['cases'];
        final invalid = story['invalid'];
        final skipped = story.containsKey('skippedCases')
            ? story['skippedCases']
            : 0;
        final items = story['findings'];
        if (count is! int ||
            count < 0 ||
            invalid is! int ||
            invalid < 0 ||
            invalid > count ||
            skipped is! int ||
            skipped < 0 ||
            items is! List) {
          return null;
        }
        stories++;
        cases += count;
        if (count == invalid || skipped > 0) complete = false;
        for (final item in items) {
          final finding = _parseFinding(item, entry.key, count);
          if (finding == null) return null;
          if (finding.status == null || finding.status == 'unknown') {
            complete = false;
          }
          findings.add(finding);
        }
      }
    }
    final report = FuzzReport._(results, stories, cases, complete && cases > 0);
    if (data['storiesRun'] != stories ||
        data['casesRun'] != cases ||
        axis['storiesRun'] != stories ||
        axis['casesRun'] != cases ||
        axis['truncated'] != truncated ||
        axis['findings'] != report.findings.length ||
        axis['comparison'] != data['comparison'] ||
        report.comparable &&
            axis['newFindings'] !=
                report.findings.where((f) => f.status == 'new').length) {
      return null;
    }
    return report;
  }
}

FuzzFinding? _parseFinding(Object? item, String story, int count) {
  if (item is! Map<String, Object?>) return null;
  final status = item['status'];
  final location = item['location'];
  if (location != null && location is! String ||
      !const {null, 'unknown', 'new', 'existing'}.contains(status)) {
    return null;
  }
  if (item case {
    'kind': String kind,
    'message': String message,
    'cases': int hits,
    'example': {
      'label': String label,
      'width': num width,
      'textScale': num scale,
    },
  }) {
    if (!const {'overflow', 'layout', 'exception'}.contains(kind) ||
        hits <= 0 ||
        hits > count ||
        !width.isFinite ||
        width <= 0 ||
        !scale.isFinite ||
        scale <= 0) {
      return null;
    }
    return (
      story: story,
      kind: kind,
      status: status as String?,
      message: message,
      location: location as String?,
      cases: hits,
      label: label,
      width: width,
      scale: scale,
    );
  }
  return null;
}
