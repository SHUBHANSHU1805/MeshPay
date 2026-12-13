import 'package:flutter/material.dart';

/// NeoPOP palette matching OffPay's CRED-inspired design language:
/// pure black canvas, sharp dark surfaces, high-contrast type, and lime
/// reserved for the primary CTA.
class NeoPopColors {
  NeoPopColors._();

  // Surfaces
  static const Color black = Color(0xFF000000);
  static const Color surface = Color(0xFF0E0F12);
  static const Color surfaceHigh = Color(0xFF16181D);
  static const Color surfaceHigher = Color(0xFF1F2229);

  // Borders
  static const Color border = Color(0xFF2A2D34);
  static const Color borderStrong = Color(0xFF3A3E47);

  // Text
  static const Color textPrimary = Color(0xFFFFFFFF);
  static const Color textSecondary = Color(0xFF9BA1A8);
  static const Color textMuted = Color(0xFF5A6068);

  // Accent (NeoPOP signature lime)
  static const Color accent = Color(0xFFC5F542);
  static const Color accentDim = Color(0xFF8AAB2C);
  static const Color accentDeep = Color(0xFF5B7218);

  // Status
  static const Color danger = Color(0xFFFF4D4D);
  static const Color dangerDim = Color(0xFFB23636);
  static const Color dangerDeep = Color(0xFF6B1F1F);

  static const Color success = Color(0xFF00D26A);
  static const Color successDim = Color(0xFF008C47);
  static const Color successDeep = Color(0xFF00532B);

  static const Color warn = Color(0xFFFFB020);
  static const Color warnDim = Color(0xFFB37000);

  static const Color overlay = Color(0xCC000000);
}

class NeoPopType {
  NeoPopType._();

  static const TextStyle displayLarge = TextStyle(
    fontWeight: FontWeight.w800,
    fontSize: 32,
    letterSpacing: -1.28,
    height: 1.06,
    color: NeoPopColors.textPrimary,
  );

  static const TextStyle displayMedium = TextStyle(
    fontWeight: FontWeight.w800,
    fontSize: 28,
    letterSpacing: -1.12,
    height: 1.08,
    color: NeoPopColors.textPrimary,
  );

  static const TextStyle displaySmall = TextStyle(
    fontWeight: FontWeight.w700,
    fontSize: 22,
    letterSpacing: -0.66,
    height: 1.12,
    color: NeoPopColors.textPrimary,
  );

  static const TextStyle headlineLarge = TextStyle(
    fontWeight: FontWeight.w700,
    fontSize: 22,
    letterSpacing: -0.44,
    height: 1.18,
    color: NeoPopColors.textPrimary,
  );

  static const TextStyle titleLarge = TextStyle(
    fontWeight: FontWeight.w600,
    fontSize: 17,
    height: 1.3,
    color: NeoPopColors.textPrimary,
  );

  static const TextStyle titleMedium = TextStyle(
    fontWeight: FontWeight.w500,
    fontSize: 15,
    height: 1.33,
    color: NeoPopColors.textPrimary,
  );

  static const TextStyle bodyLarge = TextStyle(
    fontWeight: FontWeight.w400,
    fontSize: 15,
    height: 1.46,
    color: NeoPopColors.textPrimary,
  );

  static const TextStyle bodyMedium = TextStyle(
    fontWeight: FontWeight.w400,
    fontSize: 14,
    height: 1.43,
    color: NeoPopColors.textSecondary,
  );

  static const TextStyle bodySmall = TextStyle(
    fontWeight: FontWeight.w400,
    fontSize: 12,
    height: 1.42,
    color: NeoPopColors.textMuted,
  );

  static const TextStyle labelLarge = TextStyle(
    fontWeight: FontWeight.w600,
    fontSize: 14,
    letterSpacing: 0.14,
    color: NeoPopColors.textPrimary,
  );

  static const TextStyle labelMedium = TextStyle(
    fontWeight: FontWeight.w500,
    fontSize: 12,
    letterSpacing: 0.24,
    color: NeoPopColors.textSecondary,
  );

  static const TextStyle labelSmall = TextStyle(
    fontWeight: FontWeight.w500,
    fontSize: 11,
    letterSpacing: 0.22,
    color: NeoPopColors.textMuted,
  );

  static const TextStyle mono = TextStyle(
    fontFamily: 'monospace',
    fontWeight: FontWeight.w500,
    fontSize: 13,
    fontFeatures: [FontFeature.tabularFigures()],
    color: NeoPopColors.textPrimary,
  );

  static const TextStyle monoLarge = TextStyle(
    fontFamily: 'monospace',
    fontWeight: FontWeight.w700,
    fontSize: 32,
    letterSpacing: -0.64,
    fontFeatures: [FontFeature.tabularFigures()],
    color: NeoPopColors.textPrimary,
  );

  static const TextStyle monoAmount = TextStyle(
    fontFamily: 'monospace',
    fontWeight: FontWeight.w700,
    fontSize: 15,
    fontFeatures: [FontFeature.tabularFigures()],
    color: NeoPopColors.textPrimary,
  );
}

ThemeData buildNeoPopTheme() => ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: NeoPopColors.black,
      colorScheme: const ColorScheme.dark(
        primary: NeoPopColors.accent,
        surface: NeoPopColors.surfaceHigh,
        error: NeoPopColors.danger,
        onPrimary: NeoPopColors.black,
        onSurface: NeoPopColors.textPrimary,
      ),
      useMaterial3: true,
    );
