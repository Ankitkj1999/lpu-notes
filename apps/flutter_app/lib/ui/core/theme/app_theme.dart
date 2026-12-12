import 'package:flutter/material.dart';

class AppTheme {
  const AppTheme._();

  static const Color brandOrange = Color(0xFFE86A2B);
  static const Color brandOrangeAccessible = Color(0xFFC2410C);
  static const Color brandAmber = Color(0xFFC94E14);
  static const Color brandGold = Color(0xFFF59E0B);

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: brandOrange,
      brightness: Brightness.light,
      surface: const Color(0xFFF8F7F3),
    ).copyWith(
      primary: brandOrangeAccessible,
      onPrimary: Colors.white,
      primaryContainer: const Color(0xFFFFE6D8),
      onPrimaryContainer: const Color(0xFF541C03),
      surface: const Color(0xFFF8F7F3),
      onSurface: const Color(0xFF14181F),
      onSurfaceVariant: const Color(0xFF5A6372),
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: const Color(0xFFF3F0EA),
      surfaceContainer: const Color(0xFFEAE6DE),
      outlineVariant: const Color(0xFFE2DDD3),
    );

    return _buildTheme(scheme);
  }

  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFFF07D42),
      brightness: Brightness.dark,
      surface: const Color(0xFF0B1016),
    ).copyWith(
      primary: const Color(0xFFF38248),
      onPrimary: const Color(0xFF14181F),
      primaryContainer: const Color(0xFF4A2512),
      onPrimaryContainer: const Color(0xFFFFDCC9),
      surface: const Color(0xFF0B1016),
      onSurface: const Color(0xFFF1F4F9),
      onSurfaceVariant: const Color(0xFF9AA5B5),
      surfaceContainerLowest: const Color(0xFF131A22),
      surfaceContainerLow: const Color(0xFF18212B),
      surfaceContainer: const Color(0xFF1F2A36),
      outlineVariant: const Color(0xFF283443),
    );

    return _buildTheme(scheme);
  }

  static ThemeData _buildTheme(ColorScheme scheme) {
    final baseText = (scheme.brightness == Brightness.dark
            ? Typography.material2021().white
            : Typography.material2021().black)
        .apply(
          bodyColor: scheme.onSurface,
          displayColor: scheme.onSurface,
        );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      textTheme: baseText.copyWith(
        headlineMedium: baseText.headlineMedium?.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: -0.7,
          height: 1.15,
        ),
        headlineSmall: baseText.headlineSmall?.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
          height: 1.2,
        ),
        titleLarge: baseText.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.35,
        ),
        titleMedium: baseText.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
        titleSmall: baseText.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: scheme.onSurface,
          fontSize: 18,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
        ),
      ),
      cardTheme: CardThemeData(
        color: scheme.surfaceContainerLowest,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerLowest,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 1,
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
