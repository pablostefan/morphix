import 'package:morphix_capture/morphix_capture.dart';

import 'support/pix_brands.dart';
import 'support/pix_fixture.dart';

void main() {
  captureTests(
    screens: PixFixture.screens,
    defaultBrand: 'indigo',
    brands: pixBrands,
    scenario: 'pix_demo_01',
    sampleAfter: const {
      'payment_ui/review/pix_loading': Duration(milliseconds: 400),
    },
    profile: pixProfile,
    simulations: const {
      'security/authorization/ready',
      'security/authorization/denied',
    },
    loadResources: loadPixCommonResources,
  );
}
