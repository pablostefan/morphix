import 'package:flutter_test/flutter_test.dart';
import 'package:morphix_capture/morphix_capture.dart';
import 'package:pix/pix.dart';

import 'support/pix_brands.dart';
import 'support/pix_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadPixCommonResources);

  testWidgets('brand sessions use their own theme and glyph, A B A', (
    tester,
  ) async {
    Future<List<int>> capture(PixBrand value) async {
      final brand = pixBrand(value);
      await tester.runAsync(() => brand.loadResources!());
      return captureScreen(
        tester,
        fixture: PixFixture(brand: value),
        screen: reviewScreen,
        profile: pixProfile,
        brand: brand,
      );
    }

    final first = await capture(PixBrand.indigo);
    final other = await capture(PixBrand.jade);
    final last = await capture(PixBrand.indigo);
    expect(last, orderedEquals(first));
    expect(other, isNot(orderedEquals(first)));
  });

  testWidgets('the theme and the registered service must match', (
    tester,
  ) async {
    final fixture = PixFixture(
      brand: PixBrand.indigo,
      themeBrand: PixBrand.jade,
    );
    await expectLater(
      captureScreen(
        tester,
        fixture: fixture,
        screen: reviewScreen,
        profile: pixProfile,
        brand: pixBrand(PixBrand.indigo),
      ),
      throwsA(isA<CaptureFailure>().having((e) => e.code, 'code', 'brand')),
    );
  });

  testWidgets('loading validates the brand as well', (tester) async {
    final fixture = PixFixture(
      brand: PixBrand.jade,
      themeBrand: PixBrand.indigo,
    );
    await expectLater(
      captureScreen(
        tester,
        fixture: fixture,
        screen: reviewLoadingScreen,
        profile: pixProfile,
        brand: pixBrand(PixBrand.jade),
        sampleAfter: const Duration(milliseconds: 400),
      ),
      throwsA(isA<CaptureFailure>().having((e) => e.code, 'code', 'brand')),
    );
  });

  test('a missing icon font rejects the resource setup', () async {
    final brand = pixBrand(PixBrand.jade, icons: 'missing/brand-font.otf');
    await expectLater(brand.loadResources!(), throwsA(anything));
  });
}
