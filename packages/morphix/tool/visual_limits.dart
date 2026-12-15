import 'dart:io';

import 'package:morphix/src/ci/ci_config.dart';
import 'package:morphix/src/ci/ci_fuzz.dart';
import 'package:morphix/src/ci/ci_report.dart';
import 'package:morphix/src/ci/ci_review.dart';
import 'package:morphix/src/generator/morphix_hidden_catalog.dart';

void check(bool ok, String message) {
  if (!ok) throw StateError(message);
}

String run(String dir, String command, List<String> args) {
  final result = Process.runSync(command, args, workingDirectory: dir);
  check(result.exitCode == 0, '$command: ${result.stderr}\n${result.stdout}');
  return result.stdout.toString().trim();
}

Future<void> main(List<String> args) async {
  check(
      args.length == 1, 'Usage: dart run tool/visual_limits.dart <playground>');
  final sha = run(args.single, 'git', ['rev-parse', 'origin/main']);
  final tmp = Directory.systemTemp.createTempSync('morphix-limits-');
  try {
    final root = tmp.path;
    run(args.single, 'git', [
      'archive',
      '-o',
      '$root/ds.tar',
      sha,
      'lib',
      'pubspec.yaml',
      'morphix.yaml'
    ]);
    run(root, 'tar', ['-xf', 'ds.tar']);
    final packages = Directory(resolveMorphixPackageRoot()!).parent.path;
    final catalog =
        materializeHiddenCatalog(rootDir: root, widgetsDirs: ['lib']).dir.path;
    File('$catalog/pubspec_overrides.yaml').writeAsStringSync('''
dependency_overrides:
  morphix_annotations:
    path: "$packages/morphix_annotations"
''');
    run(catalog, 'flutter', ['pub', 'get']);
    final diff = MorphixCiConfig.fromYaml(
            File('$root/morphix.yaml').readAsStringSync(),
            rootDir: root)
        .diff;
    const fuzz = FuzzConfig(
        enabled: true, gate: FuzzGates.block, maxStories: 100, maxCases: 100);
    final settings = fuzzSettings(fuzz, diff);
    Future<FuzzResult> capture({FuzzConfig config = fuzz}) async {
      final result = await runKnobFuzz(
          catalogPath: catalog,
          fuzz: config,
          diff: diff,
          components: null,
          rootDir: root);
      stdout.writeln(
          'Stories: ${result.storiesRun}, cases: ${result.casesRun}, findings: ${result.findings}, partial: ${result.partial}');
      check(result.casesRun > 0, 'Empty catalog');
      return result;
    }

    File baseline(String name, FuzzResult result) => writeFuzzReport(
        '$root/$name',
        FuzzResult(
            stories: result.stories,
            done: result.done,
            truncated: result.truncated,
            storiesRun: result.storiesRun,
            casesRun: result.casesRun,
            settings: settings),
        fullCoverage: true,
        sha: sha);
    GateState gate(FuzzResult result, {bool approved = false}) => evaluateGate(
            diff: diff,
            summary: null,
            approved: approved,
            axes: ReviewAxes(fuzz: fuzzReviewAxis(result, fuzz)))
        .state;

    final banner = File('$root/lib/src/widgets/feedback/ds_banner.dart');
    final original = banner.readAsStringSync();
    const flexible = 'Flexible(child: Text(message))';
    check(original.contains(flexible), 'DsBanner fixture changed');
    stdout.writeln('Playground $sha');
    final initial = await capture();
    final base = baseline('base', initial);
    banner.writeAsStringSync(original.replaceFirst(flexible, 'Text(message)'));
    final broken = await capture();
    final regression = compareFuzz(broken, settings, base, baseSha: sha);
    check(
        regression.byComponent['ds_banner']?.any((pair) =>
                pair.$2.status == 'new' && pair.$2.kind == 'overflow') ==
            true,
        'Expected a new DsBanner overflow: ${regression.byComponent.keys} ${regression.comparison}');
    check(
        gate(regression) == GateState.blocked &&
            gate(regression, approved: true) == GateState.approved,
        'Incorrect approval gate');
    stdout.writeln('New findings: ${regression.newFindings.length}');
    final existing =
        compareFuzz(broken, settings, baseline('broken', broken), baseSha: sha);
    check(
        existing.comparison == 'available' &&
            existing.newFindings.isEmpty &&
            gate(existing) == GateState.skipped,
        'Existing issues blocked the PR');
    final missing = compareFuzz(broken, settings, base, baseSha: 'different');
    check(
        missing.comparison == 'unavailable' &&
            gate(missing) == GateState.skipped,
        'Unrelated baseline was trusted');
    final limited = await capture(
        config: const FuzzConfig(
            enabled: true,
            gate: FuzzGates.block,
            maxStories: 1,
            maxCases: 100));
    final partial = compareFuzz(broken, settings, baseline('limited', limited),
        baseSha: sha);
    check(
        partial.comparison == 'partial' &&
            partial.newFindings.isEmpty &&
            gate(partial) == GateState.skipped,
        'Incomplete baseline was trusted');
    banner.writeAsStringSync(original);
    final fixed = compareFuzz(await capture(), settings, base, baseSha: sha);
    check(
        fixed.comparison == 'available' &&
            fixed.newFindings.isEmpty &&
            fixed.findings == initial.findings &&
            gate(fixed) == GateState.skipped,
        'Restored banner failed');
    stdout.writeln(
        'PASS: new overflow, approval, pre-existing findings, incompatible and partial baselines, restored banner.');
  } finally {
    tmp.deleteSync(recursive: true);
  }
}
