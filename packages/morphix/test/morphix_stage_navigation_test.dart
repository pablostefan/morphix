// Flutter 3.24 requires APIs deprecated by newer Flutter versions.
// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/model/morphix_models.dart';
import 'package:morphix/src/ui/morphix_stage_canvas.dart';

void main() {
  testWidgets('page navigation stays framed and follows the stage theme',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final story = MorphixStory(
      id: 'default',
      name: 'Default',
      builder: (context) => Scaffold(
        body: Center(
            child: TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (context) => Scaffold(
              appBar: AppBar(title: const Text('Journey')),
              body: Builder(
                  builder: (context) =>
                      Text(Theme.of(context).brightness.name)),
            ),
          )),
          child: const Text('Open journey'),
        )),
      ),
    );
    final secondStory = MorphixStory(
        id: 'other', name: 'Other', builder: (_) => const Text('Other story'));
    final component = MorphixComponent(
        id: 'page',
        title: 'Page',
        kind: 'page',
        viewportWidth: 390,
        viewportHeight: 844,
        stories: [story, secondStory]);
    Widget app(bool dark, [MorphixStory? selected]) => MaterialApp(
            home: MorphixStageCanvas(
          component: component,
          story: selected ?? story,
          stageState: MorphixStageState(
              componentId: 'page',
              storyId: (selected ?? story).id,
              isDark: dark),
        ));
    await tester.pumpWidget(app(false));
    await tester.tap(find.text('Open journey'));
    await tester.pumpAndSettle();
    expect(find.text('light'), findsOneWidget);
    await tester.pumpWidget(app(true));
    await tester.pumpAndSettle();
    expect(find.text('dark'), findsOneWidget);
    expect(tester.getSize(find.byType(AppBar)), const Size(390, 56));
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Open journey'), findsOneWidget);
    await tester.tap(find.text('Open journey'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(app(true, secondStory));
    await tester.pumpAndSettle();
    expect(find.text('Other story'), findsOneWidget);
    expect(find.text('Journey'), findsNothing);
  });
}
