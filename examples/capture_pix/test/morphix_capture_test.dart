import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:morphix_capture/morphix_capture.dart';

import 'support/pix_fixture.dart';

void main() {
  captureTests(
    screens: PixFixture.screens,
    create: PixFixture.new,
    scenario: 'pix_demo_01',
    sampleAfter: const {
      'payment_ui/review/pix_loading': Duration(milliseconds: 400),
    },
    profile: const CaptureProfile(
      id: 'phone_pt',
      size: Size(390, 844),
      padding: EdgeInsets.only(top: 32, bottom: 24),
      locale: Locale('pt', 'BR'),
      brightness: Brightness.light,
      fontFamily: 'DemoRoboto',
    ),
    simulations: const {
      'security/authorization/ready',
      'security/authorization/denied',
    },
    loadResources: () async {
      final roboto = File('../morphix_demo_app/assets/Roboto-Regular.ttf');
      await (FontLoader('DemoRoboto')..addFont(
            roboto.readAsBytes().then((bytes) => ByteData.sublistView(bytes)),
          ))
          .load();
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    },
  );
}
