import 'package:flutter/material.dart';
import 'package:morphix_annotations/morphix_annotations.dart';

import '../tokens/ds_spacing.dart';

abstract final class DsTheme {
  static ThemeData light() => ThemeData(spacing: DsSpacing.md);
}

@MorphixTheme()
ThemeData buildDsTheme() => DsTheme.light();
