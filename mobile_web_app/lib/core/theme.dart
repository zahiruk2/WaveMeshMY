import 'package:flutter/material.dart';

const kDeepNavy = Color(0xFF0B1626);
const kSlate = Color(0xFF101D33);
const kSlateLight = Color(0xFF1B2A45);
const kEmerald = Color(0xFF10B981);
const kEmeraldLight = Color(0xFF34D399);
const kAmber = Color(0xFFF59E0B);
const kCrimson = Color(0xFFEF4444);
const kOnSurface = Color(0xFFE6EDF3);
const kEmeraldChip = Color(0xFF14432F);

ThemeData buildTheme() {
  const scheme = ColorScheme.dark(
    primary: kEmerald,
    onPrimary: Color(0xFF04231A),
    secondary: kAmber,
    onSecondary: Color(0xFF2A1B00),
    error: kCrimson,
    onError: Colors.white,
    surface: kSlate,
    onSurface: kOnSurface,
    surfaceContainerHighest: kSlateLight,
    onSurfaceVariant: Color(0xFF9FB2C8),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: kDeepNavy,
    appBarTheme: const AppBarTheme(
      backgroundColor: kDeepNavy,
      foregroundColor: kOnSurface,
      elevation: 0,
      centerTitle: false,
    ),
    cardTheme: const CardThemeData(
      color: kSlate,
      elevation: 2,
      margin: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    ),
    tabBarTheme: const TabBarThemeData(
      labelColor: kEmeraldLight,
      unselectedLabelColor: Color(0xFF9FB2C8),
      indicatorColor: kEmerald,
    ),
    dividerTheme: const DividerThemeData(color: Color(0xFF22314D)),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: kSlateLight,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFF334765)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFF334765)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: kEmerald),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: kEmerald,
        foregroundColor: const Color(0xFF04231A),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    chipTheme: const ChipThemeData(
      backgroundColor: kSlateLight,
      selectedColor: kEmeraldChip,
      labelStyle: TextStyle(color: kOnSurface),
      side: BorderSide(color: Color(0xFF334765)),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: kEmerald),
  );
}
