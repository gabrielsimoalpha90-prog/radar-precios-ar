// La app usa package:flutter/material.dart (deprecado a favor de material_ui en
// Flutter 3.47+) porque fl_chart, flutter_map y mobile_scanner todavía lo usan:
// mezclar las dos copias de Material rompe temas y efectos táctiles.
import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';

/// Colores. La interfaz sigue el estilo de iOS: grises sobrios del sistema y un solo color de acento.
/// La marca (azul marino y verde lima) queda para el logo y la pantalla de bienvenida.
class RadarColors {
  const RadarColors._();

  // Marca
  static const navy = Color(0xFF0B1F3A);
  static const navyDeep = Color(0xFF06142A);
  static const navySoft = Color(0xFF16325C);
  static const lime = Color(0xFFB8F02E);
  static const limeDark = Color(0xFF8DBF12);
  static const white = Color(0xFFFFFFFF);

  // Interfaz (estilo iOS)
  static const acento = Color(0xFF007AFF);
  static const acentoOscuro = Color(0xFF0A84FF);
  static const verde = Color(0xFF138A43);
  static const rojo = Color(0xFFD92D20);
  static const fondoClaro = Color(0xFFF2F2F7);
  static const fondoOscuro = Color(0xFF000000);
  static const superficieOscura = Color(0xFF1C1C1E);
  static const superficieOscura2 = Color(0xFF2C2C2E);
  static const ahorro = verde;
  static const alerta = rojo;
  static const advertencia = Color(0xFFE08A00);
}

class RadarTheme {
  const RadarTheme._();

  /// San Francisco en iPhone (letra del sistema); Inter en Android.
  static String? get _fuente =>
      defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.macOS ? null : 'Inter';

  static ThemeData claro() {
    final scheme = ColorScheme.fromSeed(seedColor: RadarColors.acento, brightness: Brightness.light).copyWith(
      primary: RadarColors.acento,
      onPrimary: Colors.white,
      primaryContainer: const Color(0xFFE5F0FF),
      onPrimaryContainer: const Color(0xFF003A7A),
      secondary: RadarColors.verde,
      onSecondary: Colors.white,
      secondaryContainer: const Color(0xFFE3F5EA),
      onSecondaryContainer: const Color(0xFF0B4F27),
      tertiary: RadarColors.verde,
      surface: Colors.white,
      onSurface: const Color(0xFF111114),
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: const Color(0xFFF7F7FA),
      surfaceContainer: const Color(0xFFF2F2F7),
      surfaceContainerHigh: const Color(0xFFE9E9EE),
      surfaceContainerHighest: const Color(0xFFE3E3E8),
      outline: const Color(0xFFC6C6CC),
      outlineVariant: const Color(0xFFE3E3E8),
      error: RadarColors.rojo,
    );
    return _base(scheme, RadarColors.fondoClaro);
  }

  static ThemeData oscuro() {
    final scheme = ColorScheme.fromSeed(seedColor: RadarColors.acento, brightness: Brightness.dark).copyWith(
      primary: RadarColors.acentoOscuro,
      onPrimary: Colors.white,
      primaryContainer: const Color(0xFF0B2C55),
      onPrimaryContainer: const Color(0xFFD6E7FF),
      secondary: const Color(0xFF30D158),
      onSecondary: Colors.black,
      secondaryContainer: const Color(0xFF0F3A1F),
      onSecondaryContainer: const Color(0xFFBDF2CF),
      tertiary: const Color(0xFF30D158),
      surface: RadarColors.superficieOscura,
      onSurface: const Color(0xFFF2F2F7),
      surfaceContainerLowest: Colors.black,
      surfaceContainerLow: const Color(0xFF151517),
      surfaceContainer: RadarColors.superficieOscura,
      surfaceContainerHigh: RadarColors.superficieOscura2,
      surfaceContainerHighest: const Color(0xFF3A3A3C),
      outline: const Color(0xFF545458),
      outlineVariant: const Color(0xFF38383A),
      error: const Color(0xFFFF6961),
    );
    return _base(scheme, RadarColors.fondoOscuro);
  }

  static ThemeData _base(ColorScheme scheme, Color fondo) {
    final oscuro = scheme.brightness == Brightness.dark;
    final radio = BorderRadius.circular(14);
    final linea = oscuro ? const Color(0xFF38383A) : const Color(0xFFE3E3E8);
    final base = ThemeData(colorScheme: scheme, fontFamily: _fuente, useMaterial3: true);
    final textos = base.textTheme.copyWith(
      displaySmall: base.textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.8),
      headlineMedium: base.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.6),
      headlineSmall: base.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.4),
      titleLarge: base.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.3),
      titleMedium: base.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600, letterSpacing: -0.2),
      titleSmall: base.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      bodyLarge: base.textTheme.bodyLarge?.copyWith(letterSpacing: -0.2),
      bodyMedium: base.textTheme.bodyMedium?.copyWith(letterSpacing: -0.1),
      bodySmall: base.textTheme.bodySmall?.copyWith(color: scheme.onSurface.withValues(alpha: 0.6)),
      labelLarge: base.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
    );
    return base.copyWith(
      scaffoldBackgroundColor: fondo,
      textTheme: textos,
      visualDensity: VisualDensity.standard,
      splashFactory: NoSplash.splashFactory,
      highlightColor: scheme.onSurface.withValues(alpha: 0.04),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarThemeData(
        backgroundColor: fondo,
        surfaceTintColor: Colors.transparent,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          fontFamily: _fuente,
          fontSize: 17,
          fontWeight: FontWeight.w600,
          color: scheme.onSurface,
          letterSpacing: -0.3,
        ),
        iconTheme: IconThemeData(color: scheme.primary),
        actionsIconTheme: IconThemeData(color: scheme.primary),
      ),
      cardTheme: CardThemeData(
        color: scheme.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: oscuro ? BorderSide(color: Colors.white.withValues(alpha: 0.06)) : BorderSide.none,
        ),
      ),
      listTileTheme: ListTileThemeData(iconColor: scheme.primary, titleTextStyle: textos.bodyLarge),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.transparent,
        indicatorColor: Colors.transparent,
        elevation: 0,
        height: 58,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: states.contains(WidgetState.selected) ? scheme.primary : scheme.onSurface.withValues(alpha: 0.5),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: oscuro ? const Color(0xFF1C1C1E) : const Color(0xFFE9E9EE),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        hintStyle: TextStyle(color: scheme.onSurface.withValues(alpha: 0.45)),
        border: OutlineInputBorder(borderRadius: radio, borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: radio, borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(
          borderRadius: radio,
          borderSide: BorderSide(color: scheme.primary, width: 1.2),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        side: BorderSide.none,
        backgroundColor: oscuro ? const Color(0xFF1C1C1E) : Colors.white,
        selectedColor: scheme.primary,
        checkmarkColor: Colors.white,
        labelStyle: TextStyle(fontFamily: _fuente, fontWeight: FontWeight.w600, fontSize: 13, color: scheme.onSurface),
        secondaryLabelStyle: TextStyle(
          fontFamily: _fuente,
          fontWeight: FontWeight.w600,
          fontSize: 13,
          color: Colors.white,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: TextStyle(fontFamily: _fuente, fontWeight: FontWeight.w600, fontSize: 16, letterSpacing: -0.2),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          side: BorderSide(color: linea),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          textStyle: TextStyle(fontFamily: _fuente, fontWeight: FontWeight.w600),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          side: BorderSide(color: linea),
          selectedBackgroundColor: scheme.primary.withValues(alpha: 0.12),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: oscuro ? RadarColors.superficieOscura : Colors.white,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      ),
      dialogTheme: DialogThemeData(
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      dividerTheme: DividerThemeData(color: linea, thickness: 0.5, space: 0.5),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: scheme.primary),
    );
  }
}
