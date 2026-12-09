// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/morphix.dart';
import 'package:morphix/src/ui/morphix_stage_canvas.dart';

class _Btn extends StatelessWidget {
  _Btn({required this.loading, required this.label})
    : assert(!loading || label.isNotEmpty, 'loading needs a label');

  final bool loading;
  final String label;

  @override
  Widget build(BuildContext context) => Text('btn:$label:$loading');
}

final _story = MorphixStory(
  id: 'playground',
  name: 'Playground',
  knobsBuilder: (context, knobs) => _Btn(
    loading: knobs.boolean('loading', initial: false),
    label: knobs.text('label', initial: 'Go'),
  ),
);

Widget _host(MorphixSafeStory child) =>
    MaterialApp(home: Scaffold(body: Center(child: child)));

void main() {
  test('morphixDescribeError uses the assert message', () {
    expect(
      morphixDescribeError(AssertionError('loading needs a label')),
      'loading needs a label',
    );
  });

  testWidgets('a valid combination renders normally', (tester) async {
    await tester.pumpWidget(
      _host(MorphixSafeStory(story: _story, knobValues: const {})),
    );
    expect(find.text('btn:Go:false'), findsOneWidget);
    expect(find.text('Combinação inválida'), findsNothing);
  });

  testWidgets('a failed assert shows a notice, not an error', (tester) async {
    String? reported;
    Map<String, dynamic>? revert;
    await tester.pumpWidget(
      _host(
        MorphixSafeStory(
          story: _story,
          knobValues: const {},
          onInvalid: (m, r) {
            reported = m;
            revert = r;
          },
        ),
      ),
    );
    await tester.pumpWidget(
      _host(
        MorphixSafeStory(
          story: _story,
          knobValues: const {'loading': true, 'label': ''},
          onInvalid: (m, r) {
            reported = m;
            revert = r;
          },
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Combinação inválida'), findsOneWidget);
    expect(find.text('loading needs a label'), findsOneWidget);
    // The last valid combination keeps rendering.
    expect(find.text('btn:Go:false'), findsOneWidget);
    expect(reported, 'loading needs a label');
    expect(revert, const <String, dynamic>{});
  });

  testWidgets('without a valid state only the notice shows', (tester) async {
    await tester.pumpWidget(
      _host(
        MorphixSafeStory(
          story: _story,
          knobValues: const {'loading': true, 'label': ''},
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('loading needs a label'), findsOneWidget);
  });
}
