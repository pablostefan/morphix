import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// One fresh, consumer-owned session. Only [prepare] may initialize services.
abstract interface class CaptureFixture {
  Future<void> prepare();
  Widget build(String screen);
  String? get currentScreen;
  bool ready(String screen);
  List<Finder> markers(String screen);
  Future<void> dispose();
}

/// Widget-test captures use one physical pixel per logical pixel.
class CaptureProfile {
  const CaptureProfile({
    required this.id,
    required this.size,
    required this.padding,
    required this.locale,
    required this.brightness,
    required this.fontFamily,
  });

  final String id;
  final Size size;
  final EdgeInsets padding;
  final Locale locale;
  final Brightness brightness;
  final String fontFamily;

  Map<String, Object> toJson() => {
        'profile': id,
        'width': size.width.toInt(),
        'height': size.height.toInt(),
        'dpr': 1,
        'textScale': 1,
        'safeArea': [padding.left, padding.top, padding.right, padding.bottom],
        'locale': locale.toLanguageTag(),
        'theme': brightness.name,
        'font': fontFamily,
      };
}

/// An unavailable surface (e.g. protected system UI) is never a business error.
class CaptureUnsupported implements Exception {
  const CaptureUnsupported();
}

class CaptureFailure implements Exception {
  const CaptureFailure(this.code);
  final String code;

  @override
  String toString() => 'Capture failed: $code';
}

Future<Uint8List> _png(WidgetTester tester, GlobalKey key) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final bytes = await tester.runAsync(() async {
    final image = await boundary.toImage();
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      return data?.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  });
  if (bytes == null) throw const CaptureFailure('paint');
  return bytes;
}

void _checkFrame(WidgetTester tester, CaptureFixture fixture, String screen,
    CaptureProfile profile, GlobalKey key) {
  if (tester.takeException() != null) throw const CaptureFailure('flutter');
  if (fixture.currentScreen != screen || !fixture.ready(screen)) {
    throw const CaptureFailure('state');
  }
  if (tester.getRect(find.byKey(key)) != Offset.zero & profile.size) {
    throw const CaptureFailure('viewport');
  }
  final markers = fixture.markers(screen);
  if (markers.isEmpty) throw const CaptureFailure('markers');
  final safe = profile.padding.deflateRect(Offset.zero & profile.size);
  for (final marker in markers) {
    if (marker.evaluate().length != 1 ||
        marker.hitTestable().evaluate().length != 1) {
      throw const CaptureFailure('visibility');
    }
    final context = tester.element(marker);
    final rect = tester.getRect(marker);
    // Transparent widgets can still pass a hit test.
    var child = context.findRenderObject()!;
    while (child.parent != null) {
      final parent = child.parent!;
      final clip = parent.describeApproximatePaintClip(child);
      if (!parent.paintsChild(child) ||
          (clip != null &&
              MatrixUtils.transformRect(parent.getTransformTo(null), clip)
                      .intersect(rect) !=
                  rect)) {
        throw const CaptureFailure('visibility');
      }
      child = parent;
    }
    if (rect.isEmpty ||
        safe.intersect(rect) != rect ||
        ModalRoute.of(context)?.isCurrent == false) {
      throw const CaptureFailure('visibility');
    }
    if (MediaQuery.sizeOf(context) != profile.size ||
        MediaQuery.devicePixelRatioOf(context) != 1 ||
        MediaQuery.textScalerOf(context).scale(16) != 16 ||
        Localizations.localeOf(context) != profile.locale ||
        Theme.of(context).brightness != profile.brightness ||
        Theme.of(context).textTheme.bodyMedium?.fontFamily !=
            profile.fontFamily) {
      throw const CaptureFailure('profile');
    }
  }
}

/// Mounts the whole application, including its navigator, without a Studio frame.
Future<Uint8List> captureScreen(
  WidgetTester tester, {
  required CaptureFixture fixture,
  required String screen,
  required CaptureProfile profile,
}) async {
  final key = GlobalKey();
  final padding = FakeViewPadding(
      left: profile.padding.left,
      top: profile.padding.top,
      right: profile.padding.right,
      bottom: profile.padding.bottom);
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = profile.size
    ..padding = padding
    ..viewPadding = padding;

  var network = false;
  final previousBannerOverride = WidgetsApp.debugAllowBannerOverride;
  WidgetsApp.debugAllowBannerOverride = false;
  try {
    final result = await HttpOverrides.runZoned(() async {
      try {
        await tester.runAsync(
            () => fixture.prepare().timeout(const Duration(seconds: 10)));
        if (tester.takeException() != null) {
          throw const CaptureFailure('prepare');
        }
        await tester.pumpWidget(
            RepaintBoundary(key: key, child: fixture.build(screen)));
        for (var i = 0; i < 100; i++) {
          if (tester.takeException() != null) {
            throw const CaptureFailure('flutter');
          }
          if (fixture.currentScreen == screen && fixture.ready(screen)) break;
          await tester.pump(const Duration(milliseconds: 50));
        }
        Uint8List? previous;
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          _checkFrame(tester, fixture, screen, profile, key);
          final bytes = await _png(tester, key);
          if (listEquals(previous, bytes)) return bytes;
          previous = bytes;
        }
        throw const CaptureFailure('unstable');
      } finally {
        try {
          await tester.pumpWidget(const SizedBox.shrink());
        } finally {
          await tester.runAsync(
              () => fixture.dispose().timeout(const Duration(seconds: 10)));
        }
        await tester.pump();
      }
    }, createHttpClient: (_) {
      network = true;
      throw const CaptureFailure('network');
    });
    if (network) throw const CaptureFailure('network');
    if (tester.takeException() != null) throw const CaptureFailure('dispose');
    return result;
  } finally {
    WidgetsApp.debugAllowBannerOverride = previousBannerOverride;
    tester.view.reset();
  }
}

/// Register in test/morphix_capture_test.dart. Without a CLI request the same
/// tests check every declared screen and never write to disk.
void captureTests({
  required List<String> screens,
  required CaptureFixture Function() create,
  required CaptureProfile profile,
  required Future<void> Function() loadResources,
  required String scenario,
  Set<String> simulations = const {},
}) {
  TestWidgetsFlutterBinding.ensureInitialized();
  final path = Platform.environment['MORPHIX_CAPTURE_REQUEST'];
  final request =
      path == null ? null : jsonDecode(File(path).readAsStringSync()) as Map;
  final selected =
      request == null ? screens : (request['screens'] as List).cast<String>();
  if (screens.toSet().length != screens.length || screens.isEmpty) {
    throw ArgumentError('Screen IDs must be unique and non-empty');
  }
  final supported = request == null || request['profile'] == profile.id;
  var resourcesReady = false;
  setUpAll(() async {
    if (!supported || !selected.any(screens.contains)) return;
    try {
      var network = false;
      await HttpOverrides.runZoned(loadResources, createHttpClient: (_) {
        network = true;
        throw const CaptureFailure('network');
      }).timeout(const Duration(seconds: 10));
      if (network) throw const CaptureFailure('network');
      resourcesReady = true;
    } catch (_) {
      if (request == null) rethrow;
    }
  });

  for (final (index, screen) in selected.indexed) {
    testWidgets('capture $screen', (tester) async {
      final timer = Stopwatch()..start();
      final result = <String, Object>{
        ...profile.toJson(),
        'screen': screen,
        'scenario': scenario,
        'simulation': simulations.contains(screen),
      };
      void reject(String status, String code) {
        result['status'] = status;
        result['reason'] = code;
      }

      Uint8List? png;
      if (!supported) {
        reject('unsupported', 'profile');
      } else if (!screens.contains(screen)) {
        reject('blocked', 'unregistered');
      } else if (!resourcesReady) {
        reject('blocked', 'resources');
      } else {
        try {
          png = await captureScreen(tester,
              fixture: create(), screen: screen, profile: profile);
          result['status'] = 'captured';
        } on CaptureUnsupported {
          reject('unsupported', 'surface');
        } on CaptureFailure catch (error) {
          reject(error.code == 'network' ? 'blocked' : 'failed', error.code);
        } catch (_) {
          reject('failed', 'fixture');
        }
      }
      if (request == null) {
        expect(result['status'], 'captured',
            reason: result['reason'] as String?);
        return;
      }
      result['run'] = request['run'] as String;
      result['elapsedMs'] = timer.elapsedMilliseconds;
      result['peakRss'] = ProcessInfo.maxRss;
      final prefix = '${File(path!).parent.path}/$index';
      if (png != null) File('$prefix.png').writeAsBytesSync(png);
      File('$prefix.json').writeAsStringSync(jsonEncode(result));
    });
  }
}
