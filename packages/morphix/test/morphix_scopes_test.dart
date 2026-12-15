import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_build.dart';
import 'package:morphix/src/ci/ci_diff.dart';
import 'package:morphix/src/ci/ci_errors.dart';
import 'package:morphix/src/ci/ci_impact_center.dart';
import 'package:morphix/src/ci/ci_scopes.dart';

void main() {
  test('a conflicting scope cannot overwrite an existing release', () async {
    final root = Directory.systemTemp.createTempSync('morphix_history_');
    addTearDown(() => root.deleteSync(recursive: true));
    Future<void> publish(String scope, String sha) =>
        StaticImpactStore(root, teamScope: scope).writeCut(
          title: 'Catalog',
          defaultBranch: 'main',
          retentionDays: 90,
          maxCuts: 2,
          cutId: 'rc1',
          snapshotJson: {'sha': sha},
          indexEntry: {'id': 'rc1', 'sha': sha},
        );
    await publish('one', 'abc1234');
    final store = StaticImpactStore(root, teamScope: 'one');
    expect(store.readIndexSync()!.teamScope, 'one');
    for (final scope in ['two', '']) {
      await expectLater(
          publish(scope, 'bad1234'), throwsA(isA<MorphixCiError>()));
    }
    expect(store.readCutSnapshotJsonSync('rc1')!['sha'], 'abc1234');
    expect(store.readIndexSync()!.cuts.single['sha'], 'abc1234');
    await publish('one', 'def1234');
    expect(store.readCutSnapshotJsonSync('rc1')!['sha'], 'def1234');
    store.indexFile.writeAsStringSync('{');
    await expectLater(
        publish('two', 'bad1234'), throwsA(isA<MorphixCiError>()));
    expect(store.readCutSnapshotJsonSync('rc1')!['sha'], 'def1234');
  });

  test('bucket prefixes must be disjoint at directory boundaries', () async {
    final repo = await _ScopeRepo.create();
    addTearDown(repo.dispose);
    Future<void> setPrefix(String id, String prefix) async {
      await repo.write('packages/$id/morphix.yaml', '''
previews:
  target: bucket
  public_url: https://example.org
  bucket:
    name: previews
    prefix: $prefix
''');
    }

    await setPrefix('one', 'ui');
    await setPrefix('two', 'ui/cards');
    await expectLater(planCiScopes(workspace: repo.workspacePath),
        throwsA(isA<MorphixCiError>()));
    await setPrefix('two', 'ui-kit');
    expect(_entries(await planCiScopes(workspace: repo.workspacePath)),
        hasLength(2));
  });

  test('nested catalog paths match only their own package in Git', () async {
    final repo = await _ScopeRepo.create();
    addTearDown(repo.dispose);
    await repo.write('manifest.json',
        '{"components":[{"id":"button","sourcePaths":["lib/widget.dart"],"previewFiles":["lib/story.dart"]}]}');
    final components = readManifestComponentsIfValid(
        '${repo.directory.path}/manifest.json',
        repoPrefix: 'packages/one')!;
    expect(components.single['previewFiles'], ['packages/one/lib/story.dart']);
    for (final id in ['one', 'two']) {
      final changes = detectChangedComponents(
          head: components,
          base: components,
          changedFiles: ['packages/$id/lib/widget.dart']);
      expect(changes['button'], id == 'one' ? ComponentChange.modified : null);
    }
  });

  group('planCiScopes', () {
    test(
      'only opted-in jobs publish the full directory after filtering',
      () async {
        final repo = await _ScopeRepo.create();
        addTearDown(repo.dispose);
        const workspace = '''
scopes:
  one:
    config: packages/one/morphix.yaml
    studio_url: https://example.org/one
  two:
    config: packages/two/morphix.yaml
''';
        await repo.writeWorkspace(workspace);
        expect(
          _entries(
            await planCiScopes(workspace: repo.workspacePath),
          ).every((job) => !job.containsKey('teamSites')),
          isTrue,
        );
        await repo.writeWorkspace(
          '$workspace    studio_url: https://example.org/two/\n',
        );
        final job = _entries(
          await planCiScopes(workspace: repo.workspacePath, scope: 'two'),
        ).single;
        final raw = job['teamSites'] as String;
        expect(
          readCiTeamSites({'MORPHIX_SCOPE': 'two', 'MORPHIX_TEAM_SITES': raw}),
          {'one': 'https://example.org/one', 'two': 'https://example.org/two/'},
        );
        await repo.writeWorkspace(
          '$workspace    studio_url: https://EXAMPLE.org/one/\n',
        );
        await expectLater(
          planCiScopes(workspace: repo.workspacePath, scope: 'one'),
          throwsA(isA<MorphixCiError>()),
        );
      },
    );

    test('rejects unsafe or unrelated directories at the job boundary', () {
      expect(readCiTeamSites({}), isEmpty);
      for (final raw in [
        'invalid',
        '[]',
        '{}',
        '{"other":"https://example.org"}',
        for (final value in [
          null,
          42,
          'http://host',
          'https://user@host',
          'https://@host',
          'https:host',
          'https://host:70000',
          'https://host?a',
          'https://host#invite',
          'https://host/ a',
          r'https://host\path',
        ])
          jsonEncode({'one': value}),
      ]) {
        expect(
          () => readCiTeamSites({
            'MORPHIX_SCOPE': 'one',
            'MORPHIX_TEAM_SITES': raw,
          }),
          throwsA(isA<MorphixCiError>()),
          reason: raw,
        );
      }
    });

    test('root package only owns explicit paths and its config', () async {
      final repo = await _ScopeRepo.create();
      addTearDown(repo.dispose);
      await repo.write('morphix.yaml', 'previews:\n  target: artifact\n');
      const workspace = '''
scopes:
  one:
    config: packages/one/morphix.yaml
  ds:
    config: morphix.yaml
''';
      await repo.writeWorkspace(workspace);
      await expectLater(planCiScopes(workspace: repo.workspacePath),
          throwsA(isA<MorphixCiError>()));
      await repo.writeWorkspace('$workspace    paths: [lib, pubspec.yaml]\n');
      final base = await repo.commit('base');
      await repo.write('packages/one/lib/widget.dart', 'updated');
      final team = await repo.commit('team');
      Future<List<Map<String, Object>>> jobs(String from) async => _entries(
          await planCiScopes(workspace: repo.workspacePath, from: from));
      expect((await jobs(base)).single['scope'], 'one');
      await repo.write('lib/button.dart', 'button');
      final ds = await repo.commit('ds');
      expect((await jobs(team)).single['package'], '.');
      expect(await jobs(base), hasLength(2));
      await repo.write(
          'morphix.yaml', 'previews:\n  target: artifact\n# new\n');
      await repo.commit('config');
      expect((await jobs(ds)).single['scope'], 'ds');
    });

    test('an unrelated consumer does not trigger jobs', () async {
      final repo = await _ScopeRepo.create();
      addTearDown(repo.dispose);
      final base = await repo.commit('base');
      await repo.write('packages/one_more/lib/main.dart', 'changed');
      await repo.commit('other consumer');
      expect(
          _entries(
              await planCiScopes(workspace: repo.workspacePath, from: base)),
          isEmpty);
    });

    test('rejects repeated scope names instead of losing a job', () async {
      final repo = await _ScopeRepo.create();
      addTearDown(repo.dispose);
      await repo.writeWorkspace(
          'scopes:\n  one:\n    config: packages/one/morphix.yaml\n  one:\n    config: packages/two/morphix.yaml\n');
      await expectLater(planCiScopes(workspace: repo.workspacePath),
          throwsA(isA<MorphixCiError>()));
    });

    test('without a base selects every opted-in scope at HEAD', () async {
      final repo = await _ScopeRepo.create();
      addTearDown(repo.dispose);

      final plan = await planCiScopes(workspace: repo.workspacePath);

      expect(
        _entries(plan),
        [
          {
            'scope': 'one',
            'config': 'packages/one/morphix.yaml',
            'package': 'packages/one',
          },
          {
            'scope': 'two',
            'config': 'packages/two/morphix.yaml',
            'package': 'packages/two',
          },
        ],
      );
    });

    test('a shared path selects every scope that consumes it', () async {
      final repo = await _ScopeRepo.create();
      addTearDown(repo.dispose);
      final base = await repo.commit('base');

      await repo.write('shared/tokens.dart', 'changed');
      final head = await repo.commit('changes');

      final plan = await planCiScopes(
        workspace: repo.workspacePath,
        from: base,
        to: head,
      );

      expect(_entries(plan).map((entry) => entry['scope']), ['one', 'two']);
    });

    test('a package path selects only its owning scope', () async {
      final repo = await _ScopeRepo.create();
      addTearDown(repo.dispose);
      final base = await repo.commit('base');

      await repo.write('packages/one/lib/widget.dart', 'changed');
      final head = await repo.commit('package change');

      final plan = await planCiScopes(
        workspace: repo.workspacePath,
        from: base,
        to: head,
      );

      expect(_entries(plan).map((entry) => entry['scope']), ['one']);
    });

    test('a consumer path assigned to one scope selects only that scope',
        () async {
      final repo = await _ScopeRepo.create();
      addTearDown(repo.dispose);
      final base = await repo.commit('base');

      await repo.write('apps/consumer/lib/main.dart', 'changed');
      final head = await repo.commit('consumer change');

      final plan = await planCiScopes(
        workspace: repo.workspacePath,
        from: base,
        to: head,
      );

      expect(_entries(plan).map((entry) => entry['scope']), ['one']);
    });

    test('a rename out of a package still selects the old package scope',
        () async {
      final repo = await _ScopeRepo.create();
      addTearDown(repo.dispose);
      final base = await repo.commit('base');

      await repo.git([
        'mv',
        'packages/one/lib/moved.dart',
        'packages/two/lib/moved.dart',
      ]);
      final head = await repo.commit('rename');

      final plan = await planCiScopes(
        workspace: repo.workspacePath,
        from: base,
        to: head,
      );

      expect(_entries(plan).map((entry) => entry['scope']), ['one', 'two']);
    });

    test('an explicit scope filters the plan', () async {
      final repo = await _ScopeRepo.create();
      addTearDown(repo.dispose);
      final base = await repo.commit('base');
      await repo.write('packages/one/lib/widget.dart', 'changed');
      final head = await repo.commit('one changed');

      final plan = await planCiScopes(
        workspace: repo.workspacePath,
        from: base,
        to: head,
        scope: 'two',
      );

      expect(_entries(plan), isEmpty);
    });

    test('rejects duplicate gh-pages destinations', () async {
      final repo = await _ScopeRepo.create();
      addTearDown(repo.dispose);
      await repo.write(
        'packages/one/morphix.yaml',
        'previews:\n  target: gh-pages\n  branch: preview\n',
      );
      await repo.write(
        'packages/two/morphix.yaml',
        'previews:\n  target: gh-pages\n  branch: preview\n',
      );

      await expectLater(
        planCiScopes(workspace: repo.workspacePath),
        throwsA(isA<MorphixCiError>()),
      );
    });

    test('rejects paths that escape the workspace', () async {
      final repo = await _ScopeRepo.create();
      addTearDown(repo.dispose);
      await repo.writeWorkspace('''
scopes:
  one:
    config: packages/one/morphix.yaml
    paths:
      - ../outside
''');

      await expectLater(
        planCiScopes(workspace: repo.workspacePath),
        throwsA(isA<MorphixCiError>()),
      );
    });

    test('rejects an unknown explicit scope', () async {
      final repo = await _ScopeRepo.create();
      addTearDown(repo.dispose);

      await expectLater(
        planCiScopes(workspace: repo.workspacePath, scope: 'missing'),
        throwsA(isA<MorphixCiError>()),
      );
    });
  });
}

List<Map<String, Object>> _entries(Map<String, Object> plan) =>
    (plan['include']! as List).cast<Map<String, Object>>();

class _ScopeRepo {
  _ScopeRepo(this.directory);

  final Directory directory;

  String get workspacePath =>
      '${directory.path}${Platform.pathSeparator}morphix.workspace.yaml';

  static Future<_ScopeRepo> create() async {
    final directory = await Directory.systemTemp.createTemp('morphix-scopes-');
    final repo = _ScopeRepo(directory);
    await repo.git(['init', '-q']);
    await repo.git(['config', 'user.name', 'Morphix Tests']);
    await repo.git(['config', 'user.email', 'morphix-tests@example.invalid']);

    await repo.writeWorkspace('''
scopes:
  one:
    config: packages/one/morphix.yaml
    paths:
      - shared
      - apps/consumer
  two:
    config: packages/two/morphix.yaml
    paths:
      - shared
''');
    await repo.write(
      'packages/one/morphix.yaml',
      'previews:\n  target: artifact\n',
    );
    await repo.write(
      'packages/two/morphix.yaml',
      'previews:\n  target: artifact\n',
    );
    await repo.write('packages/one/lib/widget.dart', 'one');
    await repo.write('packages/one/lib/moved.dart', 'move me');
    await repo.write('packages/two/lib/widget.dart', 'two');
    await repo.write('shared/tokens.dart', 'tokens');
    return repo;
  }

  Future<void> writeWorkspace(String contents) =>
      write('morphix.workspace.yaml', contents);

  Future<void> write(String relativePath, String contents) async {
    final file = File(
      '${directory.path}${Platform.pathSeparator}${relativePath.replaceAll('/', Platform.pathSeparator)}',
    );
    await file.parent.create(recursive: true);
    await file.writeAsString(contents);
  }

  Future<String> commit(String message) async {
    await git(['add', '.']);
    await git(['commit', '-m', message, '-q']);
    return (await git(['rev-parse', 'HEAD'])).trim();
  }

  Future<String> git(List<String> arguments) async {
    final result = await Process.run(
      'git',
      ['-C', directory.path, ...arguments],
    );
    if (result.exitCode != 0) {
      throw ProcessException(
        'git',
        arguments,
        '${result.stderr}',
        result.exitCode,
      );
    }
    return '${result.stdout}';
  }

  Future<void> dispose() => directory.delete(recursive: true);
}
