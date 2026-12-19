import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:morphix_capture/morphix_capture.dart';

import 'capture_test.dart' show profile;

class _Scene implements CaptureFixture {
  _Scene(this.kind);
  final String kind;
  final phase = ValueNotifier<bool>(false);
  Timer? timer;

  @override
  Future<void> prepare() async {}
  @override
  String get currentScreen => 'review';
  @override
  bool ready(String screen) => kind != 'expired' || !phase.value;
  @override
  List<Finder> markers(String screen) => [find.byKey(const Key('cta'))];

  @override
  Widget build(String screen) {
    if (kind == 'periodic') {
      timer = Timer.periodic(
          const Duration(milliseconds: 25), (_) => phase.value = !phase.value);
    } else if (['delayed', 'expired', 'late'].contains(kind)) {
      timer = Timer(Duration(milliseconds: kind == 'late' ? 150 : 250),
          () => phase.value = true);
    }
    return MaterialApp(
      theme: ThemeData(fontFamily: 'Ahem'),
      home: Scaffold(
        body: ValueListenableBuilder<bool>(
          valueListenable: phase,
          builder: (context, changed, _) => Stack(children: [
            if (kind != 'late' || changed)
              const Positioned(
                  left: 80,
                  top: 620,
                  width: 180,
                  height: 48,
                  child: ColoredBox(key: Key('cta'), color: Colors.blue)),
            Positioned(
                left: 20,
                top: 120,
                width: 120,
                height: 80,
                child: ColoredBox(
                    color: changed || kind == 'finished'
                        ? Colors.green
                        : Colors.orange)),
            if (kind == 'long')
              Positioned(
                  left: 0,
                  top: 100,
                  child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: const Duration(milliseconds: 900),
                      builder: (context, x, _) => Opacity(
                          opacity: 1 - x,
                          child: const ColoredBox(
                              color: Colors.red,
                              child: SizedBox.square(dimension: 32))))),
            if (kind == 'spinner')
              const Center(child: CircularProgressIndicator()),
            if (kind == 'white' || kind == 'partial')
              Positioned.fill(
                  top: kind == 'partial' ? 600 : 0,
                  child: const IgnorePointer(
                      child: ColoredBox(color: Colors.white))),
          ]),
        ),
      ),
    );
  }

  @override
  Future<void> dispose() async {
    timer?.cancel();
    phase.dispose();
  }
}

void main() {
  testWidgets('samples a moving indicator at a repeatable instant',
      (tester) async {
    Future<List<int>> sample(int ms) => captureScreen(tester,
        fixture: _Scene('spinner'),
        screen: 'review',
        profile: profile,
        sampleAfter: Duration(milliseconds: ms));
    final first = await sample(400);
    expect(await sample(400), orderedEquals(first));
    expect(await sample(200), isNot(orderedEquals(first)));
  });
  testWidgets('rejects a state ending before the sample', (tester) async {
    await expectLater(
        captureScreen(tester,
            fixture: _Scene('expired'),
            screen: 'review',
            profile: profile,
            sampleAfter: const Duration(milliseconds: 400)),
        throwsA(isA<CaptureFailure>().having((e) => e.code, 'code', 'state')));
  });

  for (final entry in {
    'long': 'static',
    'delayed': 'finished',
    'late': 'finished'
  }.entries) {
    testWidgets('waits for ${entry.key} and matches final pixels',
        (tester) async {
      final expected = await captureScreen(tester,
          fixture: _Scene(entry.value), screen: 'review', profile: profile);
      final actual = await captureScreen(tester,
          fixture: _Scene(entry.key), screen: 'review', profile: profile);
      expect(actual, orderedEquals(expected));
    });
  }
  for (final kind in ['periodic', 'spinner', 'white', 'partial']) {
    testWidgets('rejects $kind as final content', (tester) async {
      await expectLater(
          captureScreen(tester,
              fixture: _Scene(kind), screen: 'review', profile: profile),
          throwsA(isA<CaptureFailure>().having(
              (e) => e.code,
              'code',
              ['white', 'partial'].contains(kind)
                  ? 'visibility'
                  : 'unstable')));
    });
  }
}
