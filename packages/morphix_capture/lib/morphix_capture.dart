import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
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

/// Consumer-owned composition chosen before any session is prepared.
/// [matches] must verify the applied configuration at each marker.
class CaptureBrand {
  const CaptureBrand({
    required this.create,
    required this.resourceId,
    required this.matches,
    this.loadResources,
  });

  final CaptureFixture Function() create;
  final String resourceId;
  final bool Function(BuildContext context) matches;
  final Future<void> Function()? loadResources;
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

Future<Uint8List> _pixels(
    WidgetTester tester, GlobalKey key, ui.ImageByteFormat format) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final bytes = await tester.runAsync(() async {
    final image = await boundary.toImage();
    try {
      final data = await image.toByteData(format: format);
      return data?.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  });
  if (bytes == null) throw const CaptureFailure('paint');
  return bytes;
}

List<Rect> _checkFrame(WidgetTester tester, CaptureFixture fixture,
    String screen, CaptureProfile profile, GlobalKey key, CaptureBrand? brand) {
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
  final regions = <Rect>[];
  for (final marker in markers) {
    if (marker.evaluate().length != 1 ||
        marker.hitTestable().evaluate().length != 1) {
      throw const CaptureFailure('visibility');
    }
    final context = tester.element(marker);
    if (brand != null && !brand.matches(context)) {
      throw const CaptureFailure('brand');
    }
    final rect = tester.getRect(marker);
    regions.add(rect);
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
  return regions;
}

// IgnorePointer can leave every hit test intact under an opaque overlay.
// Include the edge so a solid button on a contrasting surface is valid.
bool _hasContrast(Uint32List pixels, int width, Rect rect) {
  final area = rect
      .inflate(1)
      .intersect(Rect.fromLTWH(0, 0, width.toDouble(), pixels.length / width));
  final left = area.left.floor();
  final right = area.right.ceil();
  final top = area.top.floor();
  final bottom = area.bottom.ceil();
  final first = pixels[top * width + left];
  for (var y = top; y < bottom; y++) {
    for (var x = left; x < right; x++) {
      if (pixels[y * width + x] != first) return true;
    }
  }
  return false;
}

void _validateSample(Duration delay) {
  if (delay.isNegative ||
      delay > const Duration(seconds: 5) ||
      delay.inMicroseconds % 1000 != 0) {
    throw ArgumentError('sampleAfter must be 0–5000 whole milliseconds');
  }
}

Future<Uint8List> _observe(
    WidgetTester tester,
    CaptureFixture fixture,
    String screen,
    CaptureProfile profile,
    GlobalKey key,
    Duration? sampleAfter,
    CaptureBrand? brand) async {
  // Unequal intervals avoid repeatedly sampling the same phase of a timer.
  const gaps = [83, 127, 149];
  const frame = Duration(milliseconds: 16);
  const deadline = Duration(seconds: 5);
  var elapsed = Duration.zero;
  Duration? target;
  Uint8List? previous;
  var matches = 0;
  var failure = const CaptureFailure('unstable');
  while (true) {
    var advance = frame;
    try {
      final regions = _checkFrame(tester, fixture, screen, profile, key, brand);
      if (sampleAfter != null) {
        target ??= elapsed + sampleAfter;
        if (elapsed == target) {
          previous = await _pixels(tester, key, ui.ImageByteFormat.png);
        } else if (target - elapsed < frame) {
          advance = target - elapsed;
        }
      } else if (!tester.binding.hasScheduledFrame) {
        final bytes = await _pixels(tester, key, ui.ImageByteFormat.png);
        matches = listEquals(previous, bytes) ? matches + 1 : 0;
        previous = bytes;
        if (matches < gaps.length) {
          advance = Duration(milliseconds: gaps[matches]);
        }
      } else {
        previous = null;
        matches = 0;
      }
      failure = const CaptureFailure('unstable');
      if (previous != null && (target != null || matches == gaps.length)) {
        final rgba = await _pixels(tester, key, ui.ImageByteFormat.rawRgba);
        final pixels = Uint32List.sublistView(rgba);
        if (regions.every(
            (r) => _hasContrast(pixels, profile.size.width.toInt(), r))) {
          return previous;
        }
        throw const CaptureFailure('visibility');
      }
    } on CaptureFailure catch (error) {
      // Once sampling has started a disappearing state invalidates the shot.
      if (matches == gaps.length ||
          target != null ||
          !{'state', 'visibility'}.contains(error.code)) {
        rethrow;
      }
      failure = error;
      previous = null;
      matches = 0;
    }
    if (elapsed + advance > (target ?? deadline)) throw failure;
    await tester.pump(advance);
    elapsed += advance;
  }
}

/// Mounts the whole application, including its navigator, without a Studio frame.
Future<Uint8List> captureScreen(
  WidgetTester tester, {
  required CaptureFixture fixture,
  required String screen,
  required CaptureProfile profile,
  Duration? sampleAfter,
  CaptureBrand? brand,
}) async {
  if (sampleAfter != null) _validateSample(sampleAfter);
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
        return await _observe(
            tester, fixture, screen, profile, key, sampleAfter, brand);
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
  CaptureFixture Function()? create,
  Map<String, CaptureBrand> brands = const {},
  String? defaultBrand,
  required CaptureProfile profile,
  required Future<void> Function() loadResources,
  required String scenario,
  Set<String> simulations = const {},
  Map<String, Duration> sampleAfter = const {},
}) {
  TestWidgetsFlutterBinding.ensureInitialized();
  final path = Platform.environment['MORPHIX_CAPTURE_REQUEST'];
  final request =
      path == null ? null : jsonDecode(File(path).readAsStringSync()) as Map;
  final validId = RegExp(r'^[a-zA-Z0-9_-]{1,100}$');
  if (brands.isEmpty
      ? create == null || defaultBrand != null
      : create != null ||
          !brands.containsKey(defaultBrand) ||
          brands.entries.any((e) =>
              !validId.hasMatch(e.key) ||
              !validId.hasMatch(e.value.resourceId))) {
    throw ArgumentError(
        'Provide create or a brand registry with a valid defaultBrand');
  }
  final brandId = request?['brand'] as String? ?? defaultBrand;
  final brand = brands[brandId];
  final makeFixture = brandId == null ? create : brand?.create;
  final selected =
      request == null ? screens : (request['screens'] as List).cast<String>();
  if (screens.toSet().length != screens.length || screens.isEmpty) {
    throw ArgumentError('Screen IDs must be unique and non-empty');
  }
  for (final entry in sampleAfter.entries) {
    if (!screens.contains(entry.key)) {
      throw ArgumentError('Unknown motion screen');
    }
    _validateSample(entry.value);
  }
  final supported = request == null || request['profile'] == profile.id;
  var resourcesReady = false;
  setUpAll(() async {
    if (!supported || makeFixture == null || !selected.any(screens.contains)) {
      return;
    }
    try {
      var network = false;
      await HttpOverrides.runZoned(() async {
        await loadResources();
        await brand?.loadResources?.call();
      }, createHttpClient: (_) {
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
        'motion': sampleAfter.containsKey(screen) ? 'sampled' : 'settled',
        if (sampleAfter.containsKey(screen))
          'sampleAfterMs': sampleAfter[screen]!.inMilliseconds,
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
      } else if (makeFixture == null) {
        reject('unsupported', 'brand');
      } else if (brand != null &&
          request?['resourceId'] is String &&
          request?['resourceId'] != brand.resourceId) {
        reject('failed', 'brand');
      } else if (!screens.contains(screen)) {
        reject('blocked', 'unregistered');
      } else if (!resourcesReady) {
        reject('blocked', 'resources');
      } else {
        try {
          png = await captureScreen(tester,
              fixture: makeFixture(),
              brand: brand,
              screen: screen,
              profile: profile,
              sampleAfter: sampleAfter[screen]);
          if (brand != null) {
            result['brand'] = brandId!;
            result['resourceId'] = brand.resourceId;
          }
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
