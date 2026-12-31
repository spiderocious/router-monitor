import 'package:flutter/material.dart';

/// MiFi Battery visual system — a precise "instrument readout", light only.
class AppColors {
  AppColors._();
  static const paper = Color(0xFFFBFBF9);
  static const surface = Color(0xFFFFFFFF);
  static const ink = Color(0xFF1A1F1D);
  static const graphite = Color(0xFF6B7772);
  static const hairline = Color(0xFFE7EAE7);

  static const teal = Color(0xFF0E7C66); // brand + "charging"
  static const green = Color(0xFF1E8E3E); // full/healthy
  static const amber = Color(0xFFE08A1E); // getting low
  static const red = Color(0xFFD0453B); // low/critical

  /// State colour for a battery level + charging flag.
  static Color level(int percent, bool charging, {required bool reachable}) {
    if (!reachable) return graphite;
    if (charging) return teal;
    if (percent <= 20) return red;
    if (percent <= 40) return amber;
    return green;
  }
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.teal,
    brightness: Brightness.light,
    surface: AppColors.paper,
  );
  const fontFamily = 'Inter';
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.paper,
    fontFamily: fontFamily,
    textTheme: const TextTheme().apply(
      bodyColor: AppColors.ink,
      displayColor: AppColors.ink,
    ),
    dividerColor: AppColors.hairline,
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.paper,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      foregroundColor: AppColors.ink,
    ),
  );
}

/// Tabular-figure number style so a live readout's digits don't jiggle.
const tabularFigures = [FontFeature.tabularFigures()];
