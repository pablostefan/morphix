// Flutter 3.24 requires APIs deprecated by newer Flutter versions.
// ignore_for_file: deprecated_member_use

import 'dart:convert';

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

enum _SampleTone { info, alert }

List<MorphixComponent> _sampleComponents() {
  return <MorphixComponent>[
    MorphixComponent(
      id: 'ds_button',
      title: 'DS Button',
      description: 'Action button',
      category: 'Actions',
      figmaUrl: 'https://www.figma.com/design/demo',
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
        MorphixStory(
          id: 'playground',
          name: 'Playground',
          knobsBuilder: (_, knobs) {
            final label = knobs.text(
              'label',
              initial: 'Continuar',
              label: 'Label',
            );
            final disabled = knobs.boolean('disabled', initial: false);
            final count = knobs.number('count', initial: 1, min: 0, max: 10);
            final tone = knobs.options<_SampleTone>(
              'tone',
              initial: _SampleTone.info,
              options: _SampleTone.values,
            );
            return Text(
              '$label|disabled=$disabled|n=${count.toInt()}|${tone.name}',
            );
          },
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
          builder: (context) =>
              Text('Badge Neutral ${Theme.of(context).brightness.name}'),
        ),
      ],
    ),
  ];
}

void main() {
  testWidgets('gallery can pause Flutter tickers without hiding the story',
      (tester) async {
    for (final paused in [true, false]) {
      await tester.pumpWidget(MorphixApp(
        components: _sampleComponents(),
        initialUri: Uri.parse(
            'http://localhost/?embed=1&component=ds_button&story=primary&thumbnail=1&pauseMotion=${paused ? 1 : 0}'),
        bridge: _FakeBridge(),
      ));
      await tester.pump();
      expect(
          TickerMode.of(tester.element(find.text('Button Primary'))), !paused);
    }
  });

  testWidgets(
    'local catalog supports navigation, story switching, gallery (__all__), figma chip, and live knobs',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MorphixApp(
          title: 'Test Catalog',
          components: _sampleComponents(),
          // Navigation/knob assertions do not depend on platform GPU shaders.
          lightTheme: ThemeData(splashFactory: InkRipple.splashFactory),
          darkTheme: ThemeData.dark().copyWith(
            splashFactory: InkRipple.splashFactory,
          ),
          initialUri: Uri.parse('http://localhost:8080/'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Button Primary'), findsOneWidget);
      expect(find.text('Figma'), findsOneWidget);

      await tester.tap(find.byKey(const Key('morphix-story-disabled')));
      await tester.pumpAndSettle();
      expect(find.text('Button Disabled'), findsOneWidget);

      // Switch to Todas (__all__) story gallery
      await tester.tap(find.byKey(const Key('morphix-story-__all__')));
      await tester.pumpAndSettle();
      expect(find.text('Button Primary'), findsOneWidget);
      expect(find.text('Button Disabled'), findsOneWidget);

      // Switch to Playground with knobs
      await tester.tap(find.byKey(const Key('morphix-story-playground')));
      await tester.pumpAndSettle();
      expect(find.text('Continuar|disabled=false|n=1|info'), findsOneWidget);
      expect(find.text('Knobs (4)'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('local-knob-label')),
        'Avancar',
      );
      await tester.pumpAndSettle();
      expect(find.text('Avancar|disabled=false|n=1|info'), findsOneWidget);

      await tester.tap(find.byKey(const Key('morphix-nav-ds_badge')));
      await tester.pumpAndSettle();
      expect(find.text('Badge Neutral light'), findsOneWidget);

      await tester.tap(find.byKey(const Key('morphix-toggle-theme')));
      await tester.pumpAndSettle();
      expect(find.text('Badge Neutral dark'), findsOneWidget);
    },
  );

  testWidgets(
    'embed stage discovers knobs, updates via postMessage, and supports __all__ story gallery',
    (tester) async {
      final fakeBridge = _FakeBridge();

      await tester.pumpWidget(
        MorphixApp(
          title: 'Test Catalog',
          components: _sampleComponents(),
          initialUri: Uri.parse(
            'http://localhost:8080/?embed=1&component=ds_button&story=playground&theme=light',
          ),
          bridge: fakeBridge,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AppBar), findsNothing);
      expect(find.text('Continuar|disabled=false|n=1|info'), findsOneWidget);

      final lastReady = fakeBridge.postedMessages.last;
      expect(lastReady['type'], 'ready');
      expect(lastReady['componentId'], 'ds_button');
      expect((lastReady['knobs'] as List).length, 4);

      // Update knobs via Studio postMessage without reloading
      fakeBridge.simulateStudioSync(<String, dynamic>{
        'source': 'morphix-studio',
        'type': 'sync',
        'componentId': 'ds_button',
        'storyId': 'playground',
        'theme': 'light',
        'knobs': <String, dynamic>{
          'label': 'Enviar',
          'disabled': true,
          'count': 5,
          'tone': 'alert',
        },
      });
      await tester.pumpAndSettle();
      expect(find.text('Enviar|disabled=true|n=5|alert'), findsOneWidget);

      // Switch to __all__ gallery mode via postMessage
      fakeBridge.simulateStudioSync(<String, dynamic>{
        'source': 'morphix-studio',
        'type': 'sync',
        'componentId': 'ds_button',
        'storyId': morphixAllStoriesId,
        'theme': 'light',
      });
      await tester.pumpAndSettle();
      expect(find.text('Button Primary'), findsOneWidget);
      expect(find.text('Button Disabled'), findsOneWidget);
      expect(fakeBridge.postedMessages.last['storyId'], morphixAllStoriesId);
      expect((fakeBridge.postedMessages.last['knobs'] as List), isEmpty);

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
    },
  );

  testWidgets(
      'capture embed reports generic Flutter errors and restores handler', (
    tester,
  ) async {
    final previousHandler = FlutterError.onError;
    var originalHandlerCalled = false;
    void originalHandler(FlutterErrorDetails _) {
      originalHandlerCalled = true;
    }

    FlutterError.onError = originalHandler;
    addTearDown(() => FlutterError.onError = previousHandler);
    final fakeBridge = _FakeBridge();

    await tester.pumpWidget(
      MorphixApp(
        components: _sampleComponents(),
        initialUri: Uri.parse(
          'http://localhost:8080/?embed=1&morphixCapture=1',
        ),
        bridge: fakeBridge,
      ),
    );

    final details = FlutterErrorDetails(
      exception: StateError('sensitive widget details'),
      library: 'test widget',
    );
    FlutterError.onError!(details);
    FlutterError.onError!(details);

    fakeBridge.simulateStudioSync(<String, dynamic>{
      'source': 'morphix-studio',
      'type': 'sync',
      'componentId': 'ds_button',
      'storyId': 'disabled',
      'theme': 'dark',
    });
    await tester.pump();
    FlutterError.onError!(details);

    final renderErrors = fakeBridge.postedMessages
        .where((message) => message['type'] == 'renderError')
        .toList();
    expect(renderErrors, <Map<String, dynamic>>[
      <String, dynamic>{
        'type': 'renderError',
        'code': 'flutter_render_error',
        'componentId': 'ds_button',
        'storyId': 'primary',
        'theme': 'light',
      },
      <String, dynamic>{
        'type': 'renderError',
        'code': 'flutter_render_error',
        'componentId': 'ds_button',
        'storyId': 'disabled',
        'theme': 'dark',
      },
    ]);
    expect(originalHandlerCalled, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    expect(FlutterError.onError, same(originalHandler));
  });

  testWidgets('regular embed leaves Flutter error handler untouched', (
    tester,
  ) async {
    final previousHandler = FlutterError.onError;
    void originalHandler(FlutterErrorDetails _) {}
    FlutterError.onError = originalHandler;
    addTearDown(() => FlutterError.onError = previousHandler);

    await tester.pumpWidget(
      MorphixApp(
        components: _sampleComponents(),
        initialUri: Uri.parse('http://localhost:8080/?embed=1'),
        bridge: _FakeBridge(),
      ),
    );

    expect(FlutterError.onError, same(originalHandler));
  });

  testWidgets(
    'MorphixApp supports multi-brand themePresets in local catalog and embed bridge',
    (tester) async {
      final presets = <MorphixThemePreset>[
        MorphixThemePreset(
          id: 'core',
          name: 'Core Brand',
          lightTheme: ThemeData(
            splashFactory: InkRipple.splashFactory,
            useMaterial3: true,
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF2563EB),
            ),
          ),
        ),
        MorphixThemePreset(
          id: 'emerald',
          name: 'Emerald Brand',
          lightTheme: ThemeData(
            splashFactory: InkRipple.splashFactory,
            useMaterial3: true,
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF10B981),
            ),
          ),
        ),
      ];

      final components = <MorphixComponent>[
        MorphixComponent(
          id: 'brand_probe',
          title: 'Brand Probe',
          stories: <MorphixStory>[
            MorphixStory(
              id: 'default',
              name: 'Default',
              builder: (context) => Text(
                'primary=${Theme.of(context).colorScheme.primary.value}',
              ),
            ),
          ],
        ),
      ];

      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MorphixApp(
          title: 'Multi-Brand Catalog',
          components: components,
          themePresets: presets,
          initialUri: Uri.parse('http://localhost:8080/'),
        ),
      );
      await tester.pumpAndSettle();

      final corePrimary = presets[0].lightTheme.colorScheme.primary.value;
      final emeraldPrimary = presets[1].lightTheme.colorScheme.primary
          .value;

      expect(find.text('primary=$corePrimary'), findsOneWidget);
      await tester.tap(find.byKey(const Key('morphix-brand-selector')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('morphix-brand-emerald')));
      await tester.pumpAndSettle();
      expect(find.text('primary=$emeraldPrimary'), findsOneWidget);

      // Embed bridge reports available brands and switches via sync message
      final fakeBridge = _FakeBridge();
      await tester.pumpWidget(
        MorphixApp(
          title: 'Multi-Brand Catalog',
          components: components,
          themePresets: presets,
          initialUri: Uri.parse(
            'http://localhost:8080/?embed=1&component=brand_probe&story=default&brand=core',
          ),
          bridge: fakeBridge,
        ),
      );
      await tester.pumpAndSettle();

      expect(fakeBridge.postedMessages.last['brand'], 'core');
      expect((fakeBridge.postedMessages.last['brands'] as List).length, 2);
      expect(find.text('primary=$corePrimary'), findsOneWidget);

      fakeBridge.simulateStudioSync(<String, dynamic>{
        'source': 'morphix-studio',
        'type': 'sync',
        'componentId': 'brand_probe',
        'storyId': 'default',
        'theme': 'light',
        'brand': 'emerald',
      });
      await tester.pumpAndSettle();
      expect(fakeBridge.postedMessages.last['brand'], 'emerald');
      expect(find.text('primary=$emeraldPrimary'), findsOneWidget);
    },
  );

  test('MorphixKnobDescriptor.toJson sanitizes Infinity and NaN for jsonEncode', () {
    const descriptor = MorphixKnobDescriptor(
      id: 'width',
      label: 'Width',
      type: MorphixKnobType.number,
      defaultValue: double.infinity,
      value: double.nan,
      min: double.negativeInfinity,
      max: double.infinity,
      step: double.nan,
    );
    final encoded = jsonEncode(descriptor.toJson());
    final decoded = jsonDecode(encoded) as Map<String, dynamic>;
    expect(decoded['defaultValue'], isNull);
    expect(decoded['value'], isNull);
    expect(decoded.containsKey('min'), isFalse);
    expect(decoded.containsKey('max'), isFalse);
    expect(decoded.containsKey('step'), isFalse);
  });
}
