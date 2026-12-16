import 'package:flutter/material.dart';

const kEmerald = Color(0xFF10B981);
const kEmeraldLight = Color(0xFF059669);
const kAmber = Color(0xFFD97706);
const kCrimson = Color(0xFFDC2626);

const kGlassRadius = 24.0;

const kSlateTitle = Color(0xFF0F172A);
const kSlateTimestamp = Color(0xFF475569);

const kEmeraldInk = Color(0xFF047857);
const kAmberInk = Color(0xFFB45309);
const kCrimsonInk = Color(0xFFB91C1C);

const kPillEmerald = Color(0xFFD1FAE5);
const kPillAmber = Color(0xFFFEF3C7);
const kPillCrimson = Color(0xFFFEE2E2);

/// High-contrast label palette for text rendered on light glass surfaces.
class AppColors {
  static const Color textPrimary = Color(0xFF0F172A);
}

ThemeData buildTheme([Brightness brightness = Brightness.light]) {
  final light = brightness == Brightness.light;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: kEmerald,
    onPrimary: Colors.white,
    primaryContainer: light ? const Color(0xFFD1FAE5) : const Color(0xFF064E3B),
    onPrimaryContainer: light ? const Color(0xFF064E3B) : const Color(0xFFD1FAE5),
    secondary: kAmber,
    onSecondary: Colors.white,
    error: kCrimson,
    onError: Colors.white,
    surface: light ? const Color(0xFFEFF5FB) : const Color(0xFF0F1B2E),
    onSurface: light ? const Color(0xFF16232F) : const Color(0xFFE6EDF3),
    surfaceContainerHighest: light ? const Color(0xFFE2EAF3) : const Color(0xFF1B2A45),
    onSurfaceVariant: light ? const Color(0xFF5B6B7F) : const Color(0xFF9FB2C8),
    outline: light ? const Color(0xFFB7C4D4) : const Color(0xFF33415A),
    outlineVariant: light ? const Color(0xFFD9E2EC) : const Color(0xFF22314D),
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: Colors.transparent,
  );

  final text = base.textTheme
      .apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface)
      .copyWith(
        displaySmall: const TextStyle(
          fontSize: 34,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        ),
        headlineMedium: const TextStyle(
          fontSize: 26,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
        ),
        headlineSmall: const TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
        ),
        titleLarge: const TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
        ),
        titleMedium: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
        titleSmall: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
        ),
        bodyLarge: const TextStyle(
          fontSize: 15.5,
          fontWeight: FontWeight.w400,
          height: 1.4,
        ),
        bodyMedium: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w400,
          height: 1.4,
        ),
        bodySmall: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w400,
          height: 1.35,
        ),
        labelLarge: const TextStyle(
          fontSize: 14.5,
          fontWeight: FontWeight.w700,
        ),
        labelSmall: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
        ),
      );

  return base.copyWith(
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      foregroundColor: scheme.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: light
          ? Colors.white.withValues(alpha: 0.60)
          : const Color(0xFF152238).withValues(alpha: 0.60),
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(kGlassRadius),
        side: BorderSide(
          color: light
              ? Colors.white.withValues(alpha: 0.9)
              : Colors.white.withValues(alpha: 0.12),
        ),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: light
          ? Colors.white.withValues(alpha: 0.65)
          : const Color(0xFF1B2A45),
      selectedColor: kEmerald.withValues(alpha: 0.18),
      labelStyle: TextStyle(
        color: scheme.onSurface,
        fontWeight: FontWeight.w600,
        fontSize: 13,
      ),
      side: BorderSide(
        color: light
            ? Colors.white.withValues(alpha: 0.85)
            : const Color(0xFF33415A),
      ),
      shape: const StadiumBorder(),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: light
          ? Colors.white.withValues(alpha: 0.65)
          : const Color(0xFF152238),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: scheme.outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: scheme.outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: kEmerald, width: 1.6),
      ),
      hintStyle: TextStyle(color: scheme.onSurfaceVariant),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: kEmerald,
        foregroundColor: Colors.white,
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: const StadiumBorder(),
        elevation: 0,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: scheme.onSurface,
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: const StadiumBorder(),
        side: BorderSide(color: scheme.outline),
      ),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: kEmeraldLight,
      unselectedLabelColor: scheme.onSurfaceVariant,
      indicatorColor: kEmerald,
      dividerColor: Colors.transparent,
      labelStyle: const TextStyle(fontWeight: FontWeight.w700),
      unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, thickness: 1),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: kEmerald),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.transparent,
      modalBackgroundColor: Colors.transparent,
      elevation: 0,
      modalElevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
  );
}
