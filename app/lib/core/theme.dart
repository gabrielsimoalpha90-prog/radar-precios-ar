// La app usa package:flutter/material.dart (deprecado a favor de material_ui en
// Flutter 3.47+) porque fl_chart, flutter_map y mobile_scanner todavía lo usan:
// mezclar las dos copias de Material rompe temas y efectos táctiles.
import 'package:flutter/material.dart';

/// Identidad: azul marino, blanco y verde lima.
class RadarColors {
  const RadarColors._();

  static const navy = Color(0xFF0B1F3A);
  static const navyDeep = Color(0xFF06142A);
  static const navySoft = Color(0xFF16325C);
  static const lime = Color(0xFFB8F02E);
  static const limeDark = Color(0xFF8DBF12);
  static const white = Color(0xFFFFFFFF);
  static const fondoClaro = Color(0xFFF3F6FA);
  static const fondoOscuro = Color(0xFF07111F);
  static const superficieOscura = Color(0xFF0F1D33);
  static const ahorro = Color(0xFF1E9E5A);
  static const alerta = Color(0xFFE5484D);
  static const advertencia = Color(0xFFF5A524);
}

class RadarTheme {
  const RadarTheme._();

  static ThemeData claro() {
    final scheme = ColorScheme.fromSeed(
      seedColor: RadarColors.navy,
      brightness: Brightness.light,
    ).copyWith(
      primary: RadarColors.navy,
      onPrimary: RadarColors.white,
      primaryContainer: const Color(0xFFD9E4F5),
      onPrimaryContainer: RadarColors.navy,
      secondary: RadarColors.limeDark,
      onSecondary: RadarColors.navy,
      secondaryContainer: const Color(0xFFE9FBC4),
      onSecondaryContainer: RadarColors.navy,
      tertiary: RadarColors.ahorro,
      surface: RadarColors.white,
      onSurface: const Color(0xFF0E1726),
      surfaceContainerLowest: RadarColors.white,
      surfaceContainerLow: const Color(0xFFF7F9FC),
      surfaceContainer: const Color(0xFFF0F3F8),
      surfaceContainerHigh: const Color(0xFFE9EEF5),
      error: RadarColors.alerta,
    );
    return _base(scheme, RadarColors.fondoClaro);
  }

  static ThemeData oscuro() {
    final scheme = ColorScheme.fromSeed(
      seedColor: RadarColors.navy,
      brightness: Brightness.dark,
    ).copyWith(
      primary: RadarColors.lime,
      onPrimary: RadarColors.navyDeep,
      primaryContainer: RadarColors.navySoft,
      onPrimaryContainer: RadarColors.white,
      secondary: RadarColors.lime,
      onSecondary: RadarColors.navyDeep,
      secondaryContainer: const Color(0xFF2A3F14),
      onSecondaryContainer: const Color(0xFFE4FFB0),
      tertiary: const Color(0xFF4CD08A),
      surface: RadarColors.superficieOscura,
      onSurface: const Color(0xFFE8EEF7),
      surfaceContainerLowest: RadarColors.fondoOscuro,
      surfaceContainerLow: const Color(0xFF0C1A2E),
      surfaceContainer: const Color(0xFF13243D),
      surfaceContainerHigh: const Color(0xFF1A2E4B),
      error: const Color(0xFFFF6B6F),
    );
    return _base(scheme, RadarColors.fondoOscuro);
  }

  static ThemeData _base(ColorScheme scheme, Color fondo) {
    final oscuro = scheme.brightness == Brightness.dark;
    final radio = BorderRadius.circular(18);
    return ThemeData(
      colorScheme: scheme,
      scaffoldBackgroundColor: fondo,
      visualDensity: VisualDensity.standard,
      appBarTheme: AppBarThemeData(
        backgroundColor: fondo,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 1,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w800,
          color: scheme.onSurface,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: CardThemeData(
        color: scheme.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: radio,
          side: BorderSide(color: oscuro ? const Color(0xFF1F3456) : const Color(0xFFE3E9F2)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: oscuro ? RadarColors.navyDeep : RadarColors.white,
        indicatorColor: oscuro ? RadarColors.navySoft : const Color(0xFFE9FBC4),
        elevation: 3,
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontSize: 12,
            fontWeight: states.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: oscuro ? const Color(0xFF13243D) : RadarColors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(borderRadius: radio, borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(
          borderRadius: radio,
          borderSide: BorderSide(color: oscuro ? const Color(0xFF1F3456) : const Color(0xFFE3E9F2)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radio,
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        side: BorderSide(color: oscuro ? const Color(0xFF1F3456) : const Color(0xFFDCE3EE)),
        labelStyle: TextStyle(fontWeight: FontWeight.w600, color: scheme.onSurface),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      ),
      dividerTheme: DividerThemeData(color: oscuro ? const Color(0xFF1F3456) : const Color(0xFFE3E9F2)),
    );
  }
}
