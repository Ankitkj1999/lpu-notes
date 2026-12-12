import 'package:flutter/material.dart';

class AppTheme {
  const AppTheme._();

  static const Color brandOrange = Color(0xFFE86A2B);
  static const Color brandAmber = Color(0xFFC94E14);

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: brandOrange,
      brightness: Brightness.light,
      surface: const Color(0xFFF8F7F4),
    ).copyWith(
      primary: brandOrange,
      onPrimary: Colors.white,
      surface: const Color(0xFFF8F7F4),
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: const Color(0xFFF2F0EC),
      surfaceContainer: const Color(0xFFEBE8E2),
      outlineVariant: const Color(0xFFE2DFD7),
    );

    return _buildTheme(scheme);
  }

  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFFF07D42),
      brightness: Brightness.dark,
      surface: const Color(0xFF0F1419),
    ).copyWith(
      primary: const Color(0xFFF07D42),
      onPrimary: const Color(0xFF14181F),
      surface: const Color(0xFF0F1419),
      surfaceContainerLowest: const Color(0xFF161D24),
      surfaceContainerLow: const Color(0xFF1B242D),
      surfaceContainer: const Color(0xFF222C37),
      outlineVariant: const Color(0xFF2B3642),
    );

    return _buildTheme(scheme);
  }

  static ThemeData _buildTheme(ColorScheme scheme) {
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: scheme.onSurface,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: CardThemeData(
        color: scheme.surfaceContainerLowest,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerLowest,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.primary, width: 1.5),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    );
  }
}

class ThemeController extends ChangeNotifier {
  ThemeMode _mode = ThemeMode.system;
  ThemeMode get mode => _mode;

  void cycleMode() {
    _mode = switch (_mode) {
      ThemeMode.system => ThemeMode.light,
      ThemeMode.light => ThemeMode.dark,
      ThemeMode.dark => ThemeMode.system,
    };
    notifyListeners();
  }
}
