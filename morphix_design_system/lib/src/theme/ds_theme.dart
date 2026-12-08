// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import '../tokens/ds_radius.dart';
import '../tokens/ds_spacing.dart';

/// Tema base do design system.
abstract final class DsTheme {
  static ThemeData light() => ThemeData(
        brightness: Brightness.light,
        cardTheme: const CardThemeData(
          margin: EdgeInsets.all(DsSpacing.sm),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(DsRadius.md)),
          ),
        ),
      );

  static ThemeData dark() => ThemeData(
        brightness: Brightness.dark,
        cardTheme: const CardThemeData(
          margin: EdgeInsets.all(DsSpacing.sm),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(DsRadius.md)),
          ),
        ),
      );
}
