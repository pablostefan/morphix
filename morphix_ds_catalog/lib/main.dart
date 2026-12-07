// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:morphix/morphix.dart';

import 'morphix_catalog.g.dart';

void main() {
  runApp(
    MorphixApp(
      title: 'Morphix DS Catalog',
      components: morphixGeneratedComponents,
    ),
  );
}
