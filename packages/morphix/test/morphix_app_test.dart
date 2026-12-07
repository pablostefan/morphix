// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/morphix.dart';
import 'package:morphix/src/bridge/morphix_bridge.dart';

class _FakeBridge extends MorphixBridge {
  MorphixMessageCallback? _listener;
  final List<Map<String, dynamic>> postedMessages = <Map<String, dynamic>>[];

  @override
  void listen(MorphixMessageCallback onMessage) {
    _listener = onMessage;
  }

  @override
  void postReady(Map<String, dynamic> payload) {
    postedMessages.add(payload);
  }

  void simulateStudioSync(Map<String, dynamic> payload) {
    _listener?.call(payload);
  }
}

List<MorphixComponent> _sampleComponents() {
  return <MorphixComponent>[
    MorphixComponent(
      id: 'ds_button',
      title: 'DS Button',
      description: 'Action button',
      category: 'Actions',
      stories: <MorphixStory>[
        MorphixStory(
          id: 'primary',
          name: 'Primary',
          builder: (_) => const Text('Button Primary'),
        ),
        MorphixStory(
          id: 'disabled',
          name: 'Disabled',
          builder: (_) => const Text('Button Disabled'),
        ),
      ],
    ),
    MorphixComponent(
      id: 'ds_badge',
      title: 'DS Badge',
      description: 'Status pill',
      category: 'Feedback',
      stories: <MorphixStory>[
        MorphixStory(
          id: 'neutral',
          name: 'Neutral',
          builder: (context) => Text(
            'Badge Neutral ${Theme.of(context).brightness.name}',
          ),
        ),
      ],
    ),
  ];
}

void main() {
  testWidgets('local catalog supports search, component navigation, and story switching', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MorphixApp(
        title: 'Test Catalog',
        components: _sampleComponents(),
        initialUri: Uri.parse('http://localhost:8080/'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Button Primary'), findsOneWidget);

    await tester.tap(find.byKey(const Key('morphix-story-disabled')));
    await tester.pumpAndSettle();
    expect(find.text('Button Disabled'), findsOneWidget);

    await tester.tap(find.byKey(const Key('morphix-nav-ds_badge')));
    await tester.pumpAndSettle();
    expect(find.text('Badge Neutral light'), findsOneWidget);

    await tester.tap(find.byKey(const Key('morphix-toggle-theme')));
    await tester.pumpAndSettle();
    expect(find.text('Badge Neutral dark'), findsOneWidget);
  });

  testWidgets('embed stage hides catalog chrome and responds to postMessage sync', (tester) async {
    final fakeBridge = _FakeBridge();

    await tester.pumpWidget(
      MorphixApp(
        title: 'Test Catalog',
        components: _sampleComponents(),
        initialUri: Uri.parse(
          'http://localhost:8080/?embed=1&component=ds_button&story=primary&theme=light',
        ),
        bridge: fakeBridge,
      ),
    );
    await tester.pumpAndSettle();

    // No AppBar or sidebar search in embed mode.
    expect(find.byType(AppBar), findsNothing);
    expect(find.byKey(const Key('morphix-sidebar-search')), findsNothing);
    expect(find.text('Button Primary'), findsOneWidget);
    expect(fakeBridge.postedMessages, isNotEmpty);
    expect(fakeBridge.postedMessages.last['type'], 'ready');
    expect(fakeBridge.postedMessages.last['componentId'], 'ds_button');

    // Simulate Morphix Studio postMessage syncing to ds_badge in dark mode.
    fakeBridge.simulateStudioSync(<String, dynamic>{
      'source': 'morphix-studio',
      'type': 'sync',
      'componentId': 'ds_badge',
      'storyId': 'neutral',
      'theme': 'dark',
      'textScale': 1.25,
      'bg': 'grid',
      'zoom': 1.0,
    });
    await tester.pumpAndSettle();

    expect(find.text('Badge Neutral dark'), findsOneWidget);
    expect(fakeBridge.postedMessages.last['componentId'], 'ds_badge');

    // Unknown component in Base vs Head renders friendly notice without crash.
    fakeBridge.simulateStudioSync(<String, dynamic>{
      'source': 'morphix-studio',
      'type': 'sync',
      'componentId': 'new_in_pr_widget',
      'storyId': 'default',
    });
    await tester.pumpAndSettle();

    expect(
      find.text('Componente "new_in_pr_widget" não existe neste build.'),
      findsOneWidget,
    );
    expect(fakeBridge.postedMessages.last['found'], isFalse);
  });
}
