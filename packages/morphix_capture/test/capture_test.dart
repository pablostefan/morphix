import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:morphix_capture/morphix_capture.dart';

const profile = CaptureProfile(
  id: 'test',
  size: Size(390, 844),
  padding: EdgeInsets.only(top: 32, bottom: 24),
  locale: Locale('en', 'US'),
  brightness: Brightness.light,
  fontFamily: 'Ahem',
);

class _Fixture implements CaptureFixture {
  _Fixture(this.fault);
  final String fault;
  bool disposed = false;
  bool prepared = false;
  bool? bannerVisible;

  @override
  Future<void> prepare() async {
    await Future<void>.delayed(const Duration(milliseconds: 1));
    if (fault == 'prepare') throw StateError('Missing dependency');
    prepared = true;
  }

  @override
  Widget build(String screen) {
    expect(prepared, isTrue);
    if (fault == 'network') {
      try {
        HttpClient();
      } catch (_) {
        // A widget may swallow a client error. The capture must still fail.
      }
    }
    return MaterialApp(
      theme: ThemeData(
        brightness: fault == 'theme' ? Brightness.dark : Brightness.light,
        fontFamily: 'Ahem',
      ),
      home: Stack(children: [
        Positioned(
          top: fault == 'clipped' ? 810 : 300,
          left: 40,
          child: Opacity(
              opacity: fault == 'invisible' ? 0 : 1,
              child: const SizedBox(
                  width: 160,
                  height: 48,
                  child: ColoredBox(key: ValueKey('cta'), color: Colors.blue))),
        ),
        if (fault == 'overlay')
          const Positioned.fill(child: ColoredBox(color: Colors.white)),
      ]),
    );
  }

  @override
  String get currentScreen => fault == 'route' ? 'login' : 'review';
  @override
  bool ready(String screen) {
    bannerVisible = find.byType(CheckedModeBanner).evaluate().isNotEmpty;
    return fault != 'loading';
  }

  @override
  List<Finder> markers(String screen) => [find.byKey(const ValueKey('cta'))];

  @override
  Future<void> dispose() async {
    disposed = true;
    if (fault == 'dispose') throw StateError('Late error');
  }
}

void main() {
  test('brand configuration needs a single unambiguous factory', () {
    void register({String? defaultBrand, CaptureFixture Function()? create}) =>
        captureTests(
          screens: const ['review'],
          scenario: 'test',
          profile: profile,
          loadResources: () async {},
          create: create,
          defaultBrand: defaultBrand,
          brands: {
            'jade': CaptureBrand(
              create: () => _Fixture('none'),
              resourceId: 'jade_v1',
              matches: (_) => true,
            ),
          },
        );
    expect(() => register(), throwsArgumentError);
    expect(() => register(defaultBrand: 'unknown'), throwsArgumentError);
    expect(() => register(defaultBrand: 'jade', create: () => _Fixture('none')),
        throwsArgumentError);
  });

  testWidgets('a brand mismatch fails before export and releases the session',
      (tester) async {
    final fixture = _Fixture('none');
    await expectLater(
        captureScreen(tester,
            fixture: fixture,
            screen: 'review',
            profile: profile,
            brand: CaptureBrand(
              create: () => fixture,
              resourceId: 'jade_v1',
              matches: (_) => false,
            )),
        throwsA(isA<CaptureFailure>().having((e) => e.code, 'code', 'brand')));
    expect(fixture.disposed, isTrue);
  });

  testWidgets('capture hides debug banner and restores the previous setting',
      (tester) async {
    final original = WidgetsApp.debugAllowBannerOverride;
    addTearDown(() => WidgetsApp.debugAllowBannerOverride = original);
    WidgetsApp.debugAllowBannerOverride = true;
    final fixture = _Fixture('none');
    await captureScreen(tester,
        fixture: fixture, screen: 'review', profile: profile);
    expect(fixture.bannerVisible, isFalse);
    expect(WidgetsApp.debugAllowBannerOverride, isTrue);

    WidgetsApp.debugAllowBannerOverride = false;
    await expectLater(
      captureScreen(tester,
          fixture: _Fixture('route'), screen: 'review', profile: profile),
      throwsA(isA<CaptureFailure>()),
    );
    expect(WidgetsApp.debugAllowBannerOverride, isFalse);

    WidgetsApp.debugAllowBannerOverride = true;
    await expectLater(
      captureScreen(tester,
          fixture: _Fixture('route'), screen: 'review', profile: profile),
      throwsA(isA<CaptureFailure>()),
    );
    expect(WidgetsApp.debugAllowBannerOverride, isTrue);
  });

  for (final entry in {
    'route': 'state',
    'loading': 'state',
    'theme': 'profile',
    'clipped': 'visibility',
    'invisible': 'visibility',
    'overlay': 'visibility',
    'network': 'network',
    'prepare': 'prepare',
    'dispose': 'dispose',
  }.entries) {
    testWidgets('rejects ${entry.key} and cleans up', (tester) async {
      final fixture = _Fixture(entry.key);
      await expectLater(
        captureScreen(tester,
            fixture: fixture, screen: 'review', profile: profile),
        throwsA(
            isA<CaptureFailure>().having((e) => e.code, 'code', entry.value)),
      );
      expect(fixture.disposed, isTrue);
      expect(find.byType(MaterialApp), findsNothing);
    });
  }
}
