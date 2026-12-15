import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'ci_config.dart';
import 'ci_fuzz.dart';

typedef _Story = (String, String);
typedef _Coverage = ({
  int cases,
  String? coverageKey,
  Map<String, String> findings
});
typedef CutFuzzFinding = ({
  String component,
  String story,
  String kind,
  String status
});

String _digest(String value) => sha256.convert(utf8.encode(value)).toString();
bool _text(Object? value) => value is String && value.trim().isNotEmpty;

/// Retain identity and coverage without copying error messages, paths or knobs.
class CutFuzzSnapshot {
  CutFuzzSnapshot._(
      this.complete, this.settingsKey, this._stories, this.casesRun);

  final bool complete;
  final String settingsKey;
  final Map<_Story, _Coverage> _stories;
  final int casesRun;

  static CutFuzzSnapshot? capture(FuzzResult? run) {
    if (run == null || run.settings == null) {
      return null;
    }
    final stories = <_Story, _Coverage>{};
    var cases = 0;
    for (final s in run.stories) {
      final id = (s.component, s.story);
      if (stories.containsKey(id) ||
          !_text(s.component) ||
          !_text(s.story) ||
          s.cases < 0) {
        return null;
      }
      cases += s.cases;
      stories[id] = (
        cases: s.cases,
        coverageKey: s.coverageKey,
        findings: {
          for (final f in s.findings)
            _digest(fuzzFindingKey(f.kind, f.message, f.location)): f.kind,
        }
      );
    }
    if (stories.length != run.storiesRun || cases != run.casesRun) {
      return null;
    }
    return CutFuzzSnapshot._(
        !run.partial &&
            cases > 0 &&
            run.stories
                .every((s) => s.cases > s.invalid && _text(s.coverageKey)),
        _digest(jsonEncode(run.settings)),
        stories,
        cases);
  }

  static CutFuzzSnapshot? read(Object? data) {
    if (data is! Map ||
        data['complete'] is! bool ||
        !_text(data['settingsKey']) ||
        data['stories'] is! List ||
        data['storiesRun'] is! int ||
        data['casesRun'] is! int) {
      return null;
    }
    final stories = <_Story, _Coverage>{};
    var cases = 0;
    for (final s in data['stories'] as List) {
      if (s is! Map ||
          !_text(s['component']) ||
          !_text(s['story']) ||
          s['cases'] is! int ||
          s['findings'] is! List) {
        return null;
      }
      final id = (s['component'] as String, s['story'] as String);
      final count = s['cases'] as int;
      if (stories.containsKey(id) ||
          count < 0 ||
          (count == 0 && data['complete'] == true)) {
        return null;
      }
      final findings = <String, String>{};
      for (final f in s['findings'] as List) {
        if (f is! Map ||
            !_text(f['key']) ||
            !FuzzKinds.all.contains(f['kind']) ||
            findings.containsKey(f['key'])) {
          return null;
        }
        findings[f['key'] as String] = f['kind'] as String;
      }
      cases += count;
      final coverage = s['coverageKey'];
      if (data['complete'] == true && !_text(coverage)) return null;
      stories[id] = (
        cases: count,
        coverageKey: coverage is String ? coverage : null,
        findings: findings
      );
    }
    if (stories.length != data['storiesRun'] ||
        cases != data['casesRun'] ||
        (cases == 0 && data['complete'] == true)) {
      return null;
    }
    return CutFuzzSnapshot._(data['complete'] as bool,
        data['settingsKey'] as String, stories, cases);
  }

  Map<String, Object?> toJson() => {
        'complete': complete,
        'settingsKey': settingsKey,
        'storiesRun': _stories.length,
        'casesRun': casesRun,
        'stories': [
          for (final s in _stories.entries)
            {
              'component': s.key.$1,
              'story': s.key.$2,
              'cases': s.value.cases,
              if (s.value.coverageKey != null)
                'coverageKey': s.value.coverageKey,
              'findings': [
                for (final f in s.value.findings.entries)
                  {'key': f.key, 'kind': f.value}
              ],
            }
        ],
      };
}

class CutFuzzDiff {
  CutFuzzDiff._(this.comparison, this.storiesRun, this.casesRun, this.findings);
  final String comparison;
  final int storiesRun;
  final int casesRun;
  final List<CutFuzzFinding> findings;

  static CutFuzzDiff? compare(CutFuzzSnapshot? base, CutFuzzSnapshot? head) {
    if (base == null && head == null) {
      return null;
    }
    final comparison =
        base == null || head == null || base.settingsKey != head.settingsKey
            ? 'unavailable'
            : !base.complete ||
                    !head.complete ||
                    head._stories.entries.any((s) {
                      final prior = base._stories[s.key];
                      return prior != null &&
                          (prior.cases != s.value.cases ||
                              prior.coverageKey != s.value.coverageKey);
                    })
                ? 'partial'
                : 'available';
    final findings = <CutFuzzFinding>[];
    // Iterate target stories only. Removing a variation does not prove a fix.
    head?._stories.forEach((id, current) {
      final prior = base?._stories[id]?.findings ?? const <String, String>{};
      void add(String kind, String status) => findings
          .add((component: id.$1, story: id.$2, kind: kind, status: status));
      current.findings.forEach((key, kind) {
        add(
            kind,
            comparison != 'available'
                ? 'unknown'
                : prior.containsKey(key)
                    ? 'existing'
                    : 'new');
      });
      if (comparison == 'available') {
        prior.forEach((key, kind) {
          if (!current.findings.containsKey(key)) add(kind, 'resolved');
        });
      }
    });
    return CutFuzzDiff._(
        comparison, head?._stories.length ?? 0, head?.casesRun ?? 0, findings);
  }

  static CutFuzzDiff? read(Object? data) {
    if (data is! Map ||
        !const ['available', 'partial', 'unavailable']
            .contains(data['comparison']) ||
        data['storiesRun'] is! int ||
        data['casesRun'] is! int ||
        data['findings'] is! List) {
      return null;
    }
    final stories = data['storiesRun'] as int;
    final cases = data['casesRun'] as int;
    final available = data['comparison'] == 'available';
    if (stories < 0 ||
        cases < 0 ||
        (available && (stories == 0 || cases < stories))) {
      return null;
    }
    final findings = <CutFuzzFinding>[];
    for (final f in data['findings'] as List) {
      if (f is! Map ||
          !_text(f['component']) ||
          !_text(f['story']) ||
          !FuzzKinds.all.contains(f['kind']) ||
          !(available
                  ? const ['new', 'existing', 'resolved']
                  : const ['unknown'])
              .contains(f['status'])) {
        return null;
      }
      findings.add((
        component: f['component'] as String,
        story: f['story'] as String,
        kind: f['kind'] as String,
        status: f['status'] as String
      ));
    }
    return CutFuzzDiff._(
        data['comparison'] as String, stories, cases, findings);
  }

  Map<String, Object?> toJson() => {
        'comparison': comparison,
        'storiesRun': storiesRun,
        'casesRun': casesRun,
        'findings': [
          for (final f in findings)
            {
              'component': f.component,
              'story': f.story,
              'kind': f.kind,
              'status': f.status
            }
        ],
      };
}
