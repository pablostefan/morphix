import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/generator/morphix_doctor.dart';

void main() {
  MorphixDoctorReport doctor(String yaml,
      [Map<String, String> env = const {}]) {
    final root = Directory.systemTemp.createTempSync('restricted_');
    addTearDown(() => root.deleteSync(recursive: true));
    File('${root.path}/morphix.yaml').writeAsStringSync(yaml);
    return runMorphixDoctor(rootDir: root, environment: env);
  }

  const artifact = '''
restricted_environment: true
previews:
  target: artifact
''';
  const azure = r'''
restricted_environment: true
previews:
  target: bucket
  public_url: https://example.test/site
  bucket:
    provider: azure
    account: example123
    name: '$web'
''';

  test('restricted preview requires artifact or Azure with clean HTTPS', () {
    for (final yaml in [artifact, azure, 'restricted_environment: false']) {
      expect(doctor(yaml).checks.first.severity, MorphixCheckSeverity.ok);
    }
    for (final yaml in [
      'restricted_environment: true',
      'restricted_environment: typo',
      azure.replaceFirst('azure', 's3'),
      azure.replaceFirst(r'$web', r'$(CONTAINER)'),
      azure.replaceFirst('example123', r'$(ACCOUNT)'),
      azure.replaceFirst('https:', 'http:'),
      azure.replaceFirst('example.test', 'user:private@example.test'),
      azure.replaceFirst('/site', '/site?sig=private'),
    ]) {
      final report = doctor(yaml);
      expect(report.checks.first.severity, MorphixCheckSeverity.error);
      expect(report.toJson().toString(), isNot(contains('private')));
    }
  });

  test('Azure PR uses provider token fallback without leaking values', () {
    const env = {
      'TF_BUILD': 'True',
      'BUILD_REASON': 'PullRequest',
      'BUILD_REPOSITORY_PROVIDER': 'GitHub',
      'MORPHIX_TOKEN': r'$(MORPHIX_TOKEN)',
      'SYSTEM_ACCESSTOKEN': 'private',
    };
    MorphixCheckSeverity check(Map<String, String> values) {
      final report = doctor(artifact, values);
      expect(report.toJson().toString(), isNot(contains('private')));
      return report.checks.singleWhere((c) => c.id == 'review_token').severity;
    }

    expect(check(env), MorphixCheckSeverity.error);
    expect(check({...env, 'GITHUB_TOKEN': 'private'}), MorphixCheckSeverity.ok);
    expect(check({...env, 'BUILD_REPOSITORY_PROVIDER': 'TfsGit'}),
        MorphixCheckSeverity.ok);
  });

  test('missing secrets fail in restricted mode, dry run skips Teams', () {
    const yaml = '''${artifact}graph:
  enabled: true
ai:
  enabled: true
  model: example
impact_center:
  enabled: true
  notifications:
    dry_run: false
    teams:
      enabled: true
''';
    const env = {
      'MORPHIX_AI_KEY': r'$(KEY)',
      'MORPHIX_TEAMS_WEBHOOK': r'$(HOOK)',
    };
    for (final id in ['ai', 'impact_center']) {
      MorphixCheckSeverity check(String config) =>
          doctor(config, env).checks.singleWhere((c) => c.id == id).severity;
      expect(check(yaml), MorphixCheckSeverity.error);
      expect(check(yaml.replaceFirst('true', 'false')),
          MorphixCheckSeverity.warning);
      if (id == 'impact_center') {
        expect(check(yaml.replaceFirst('dry_run: false', 'dry_run: true')),
            MorphixCheckSeverity.ok);
      }
    }
  });
}
