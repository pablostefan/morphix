import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/a11y/a11y_rules.dart';
import 'package:morphix/src/a11y/a11y_runner.dart';
import 'package:morphix/src/agent/agent_verify.dart';

A11yStoryResult _story(
  List<A11yNode> nodes, {
  String story = 'Default',
  List<A11yFinding> findings = const [],
}) =>
    A11yStoryResult(
      component: 'ds_button',
      story: story,
      textScale: 1,
      nodes: nodes,
      findings: findings,
    );

const _title = A11yNode(
  label: 'Comprar',
  flags: {'button'},
  left: 10,
  top: 10,
  width: 120,
  height: 48,
);

void main() {
  test('unchanged story is ok', () {
    final report = compareVerify(
      base: A11yResult(stories: [
        _story(const [_title])
      ]),
      head: A11yResult(stories: [
        _story(const [_title])
      ]),
      components: const ['ds_button'],
    );
    expect(report.status, 'ok');
    expect(report.toText(), contains('OK'));
  });

  test('layout change is described in text', () {
    const taller = A11yNode(
      label: 'Comprar',
      flags: {'button'},
      left: 10,
      top: 10,
      width: 120,
      height: 80,
    );
    final report = compareVerify(
      base: A11yResult(stories: [
        _story(const [_title])
      ]),
      head: A11yResult(stories: [
        _story(const [taller])
      ]),
      components: const ['ds_button'],
    );
    expect(report.status, 'changed');
    final text = report.toText();
    expect(text, contains('ds_button / Default'));
    expect(text, contains('altura 48 → 80'));
    expect(text, contains('quebra'));
    final json = report.toJson();
    final story = (json['stories'] as List).single as Map;
    expect(story['layoutText'], isNotEmpty);
  });

  test('only findings Base did not have are reported', () {
    const old = A11yFinding(kind: 'missing_label', message: 'old one');
    const fresh = A11yFinding(kind: 'small_target', message: 'new one');
    final report = compareVerify(
      base: A11yResult(stories: [
        _story(const [_title], findings: [old])
      ]),
      head: A11yResult(
        stories: [
          _story(const [_title], findings: [old, fresh]),
        ],
      ),
    );
    expect(report.status, 'problems');
    expect(report.stories.single.newFindings.single.message, 'new one');
  });

  test('story missing in Base is new; no Base means no layout', () {
    final head = A11yResult(stories: [
      _story(const [_title], story: 'Big')
    ]);
    final withBase = compareVerify(
      base: const A11yResult(stories: []),
      head: head,
    );
    expect(withBase.stories.single.isNew, isTrue);
    expect(withBase.status, 'changed');

    final noBase = compareVerify(head: head);
    expect(noBase.stories.single.layout, isNull);
    expect(noBase.status, 'ok');
  });

  test('render errors are problems', () {
    final report = compareVerify(
      head: const A11yResult(
        stories: [
          A11yStoryResult(
            component: 'x',
            story: 'y',
            textScale: 1,
            nodes: [],
            findings: [],
            error: 'boom',
          ),
        ],
      ),
    );
    expect(report.status, 'problems');
    expect(report.toText(), contains('boom'));
  });

  test('usage errors exit 64', () async {
    expect(await runAgentVerifyCommand(['--nope']), 64);
    expect(await runAgentVerifyCommand(['--base']), 64);
  });
}
