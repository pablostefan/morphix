import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:morphix_capture/morphix_capture.dart';
import 'package:pix/pix.dart';

import 'pix_fixture.dart';

const pixProfile = CaptureProfile(
  id: 'phone_pt',
  size: Size(390, 844),
  padding: EdgeInsets.only(top: 32, bottom: 24),
  locale: Locale('pt', 'BR'),
  brightness: Brightness.light,
  fontFamily: 'DemoRoboto',
);

Future<void> loadPixCommonResources() async {
  final roboto = File('../morphix_demo_app/assets/Roboto-Regular.ttf');
  await (FontLoader('DemoRoboto')..addFont(
        roboto.readAsBytes().then((bytes) => ByteData.sublistView(bytes)),
      ))
      .load();
}

CaptureBrand pixBrand(
  PixBrand brand, {
  String icons = 'fonts/MaterialIcons-Regular.otf',
}) => CaptureBrand(
  create: () => PixFixture(brand: brand),
  resourceId: brand == PixBrand.jade
      ? 'material_icons_eco'
      : 'material_icons_default',
  matches: (context) => matchesPixBrand(context, brand),
  loadResources: () async {
    final data = await rootBundle.load(icons);
    if (data.lengthInBytes == 0) throw StateError('Empty icon font');
    await (FontLoader('MaterialIcons')..addFont(Future.value(data))).load();
  },
);

final pixBrands = {
  'indigo': pixBrand(PixBrand.indigo),
  'jade': pixBrand(PixBrand.jade),
};
