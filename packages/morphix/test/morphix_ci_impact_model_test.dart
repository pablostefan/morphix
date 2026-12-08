import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_impact.dart';

/// Output of `morphix_graph impact` for a PR that changes `DsButton` in
/// `morphix_design_system` (docs/plans/impact-graph.md).
const _json = <String, Object?>{
  'schemaVersion': 1,
  'baseAvailable': true,
  'maxDepth': 3,
  'changed': [
    {
      'id': 'package:ds/src/widgets/actions/ds_button.dart#DsButton',
      'name': 'DsButton',
      'kind': 'widget',
      'change': 'modified',
      'file': 'lib/src/widgets/actions/ds_button.dart',
      'component': 'ds_button',
    },
  ],
  'dependents': [
    {
      'id': 'package:ds/src/widgets/surfaces/ds_card.dart#DsCard',
      'name': 'DsCard',
      'kind': 'widget',
      'component': 'ds_card',
      'depth': 1,
      'path': ['DsCard', 'DsButton'],
      'via': ['package:ds/src/widgets/actions/ds_button.dart#DsButton'],
      'uncertain': false,
    },
  ],
  'globals': [
    {
      'id': 'package:ds/src/theme/ds_theme.dart#DsTheme',
      'name': 'DsTheme',
      'reason': 'dependent',
      'path': ['DsTheme', 'DsSpacing'],
      'components': ['ds_badge', 'ds_helper', 'ds_card'],
    },
  ],
  'components': {
    'ds_button': {
      'role': 'changed',
      'via': <String>[],
      'path': ['DsButton'],
      'depth': 0,
    },
    'ds_card': {
      'role': 'dependent',
      'via': ['ds_button'],
      'path': ['DsCard', 'DsButton'],
      'depth': 1,
    },
    'ds_helper': {
      'role': 'dependent',
      'via': ['ds_button'],
      'path': ['DsHelper', 'DsButton'],
      'depth': 1,
      'uncertain': true,
    },
  },
};

void main() {
  test('GraphImpact.fromJson reads the morphix_graph output', () {
    final impact = GraphImpact.fromJson(_json);
    expect(impact.baseAvailable, isTrue);
    expect(impact.maxDepth, 3);
    expect(impact.changed.single.name, 'DsButton');
    expect(impact.changed.single.change, 'modified');
    expect(impact.dependents.single.path, ['DsCard', 'DsButton']);
    expect(impact.globals.single.reason, 'dependent');
    expect(impact.hasGlobal, isTrue);
    expect(impact.components.keys, ['ds_button', 'ds_card', 'ds_helper']);
    expect(impact.dependentComponents, ['ds_card', 'ds_helper']);
    expect(impact.components['ds_helper']!.uncertain, isTrue);
  });

  test('toReviewJson is the impact sub-object of morphix-review.json', () {
    final impact = GraphImpact.fromJson(_json);
    expect(impact.components['ds_card']!.toReviewJson(), {
      'role': 'dependent',
      'via': ['ds_button'],
      'path': ['DsCard', 'DsButton'],
      'depth': 1,
    });
    expect(impact.components['ds_helper']!.toReviewJson()['uncertain'], isTrue);
  });

  test('onlyComponents keeps the manifest components', () {
    final impact = GraphImpact.fromJson(
      _json,
    ).onlyComponents({'ds_button', 'ds_card', 'ds_badge'});
    expect(impact.components.keys, ['ds_button', 'ds_card']);
    expect(impact.globals.single.components, ['ds_badge', 'ds_card']);
    expect(impact.dependents, hasLength(1));
  });

  test('invalid input throws FormatException', () {
    expect(() => GraphImpact.fromJson([1]), throwsFormatException);
    expect(
      () => GraphImpact.fromJson({'schemaVersion': 2}),
      throwsFormatException,
    );
    final empty = GraphImpact.fromJson({'schemaVersion': 1});
    expect(empty.components, isEmpty);
    expect(empty.hasGlobal, isFalse);
  });
}
