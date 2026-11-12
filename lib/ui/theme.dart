import 'package:flutter/material.dart';

import '../data/models.dart';

class AppTheme {
  static const font = 'Poppins';
  static const arabicFont = 'Amiri';

  static ThemeData build(AppSettings s, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    var scheme = ColorScheme.fromSeed(seedColor: s.palette.seed, brightness: brightness);
    scheme = dark
        ? scheme.copyWith(
            primary: Color.lerp(scheme.primary, const Color(0xFF7DD3FC), 0.25),
            surface: s.pureBlack ? Colors.black : const Color(0xFF07111F),
            surfaceContainerLowest: s.pureBlack ? Colors.black : const Color(0xFF050C17),
            surfaceContainerLow: s.pureBlack ? const Color(0xFF0A0F17) : const Color(0xFF0C1A2E),
            surfaceContainer: s.pureBlack ? const Color(0xFF0F1622) : const Color(0xFF10213A),
            surfaceContainerHigh: s.pureBlack ? const Color(0xFF151E2D) : const Color(0xFF152945),
            surfaceContainerHighest: s.pureBlack ? const Color(0xFF1B2638) : const Color(0xFF1B3252),
            outlineVariant: const Color(0xFF223A5C),
          )
        : scheme.copyWith(
            surface: const Color(0xFFF4F9FF),
            surfaceContainerLowest: Colors.white,
            surfaceContainerLow: const Color(0xFFFFFFFF),
            surfaceContainer: const Color(0xFFEAF4FE),
            surfaceContainerHigh: const Color(0xFFE0EEFC),
            surfaceContainerHighest: const Color(0xFFD5E8FA),
            outlineVariant: const Color(0xFFD3E3F5),
          );

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: brightness,
      fontFamily: font,
      scaffoldBackgroundColor: scheme.surface,
      visualDensity: VisualDensity.standard,
      splashFactory: InkSparkle.splashFactory,
    );
    final text = base.textTheme.apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface);

    return base.copyWith(
      textTheme: text.copyWith(
        headlineLarge: text.headlineLarge?.copyWith(fontWeight: FontWeight.w600, letterSpacing: -0.5),
        headlineMedium: text.headlineMedium?.copyWith(fontWeight: FontWeight.w600, letterSpacing: -0.4),
        titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w600),
        titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(fontFamily: font, fontSize: 22, fontWeight: FontWeight.w600, color: scheme.onSurface),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: scheme.outlineVariant.withValues(alpha: dark ? 0.6 : 0.8)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: dark ? scheme.surfaceContainerLow : Colors.white,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.primaryContainer,
        height: 68,
        labelTextStyle: WidgetStatePropertyAll(TextStyle(fontFamily: font, fontSize: 12, fontWeight: FontWeight.w500)),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: dark ? scheme.surfaceContainerLowest : const Color(0xFFEAF4FE),
        indicatorColor: scheme.primaryContainer,
        selectedLabelTextStyle: TextStyle(fontFamily: font, fontWeight: FontWeight.w600, color: scheme.onSurface),
        unselectedLabelTextStyle: TextStyle(fontFamily: font, color: scheme.onSurfaceVariant),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: scheme.primary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainer,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          textStyle: const TextStyle(fontFamily: font, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      switchTheme: SwitchThemeData(
        thumbIcon: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? const Icon(Icons.check_rounded, size: 16) : null,
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
      }),
    );
  }
}

/// Sky gradients for the hero card, following the time of day.
enum SkyPhase { night, dawn, morning, noon, afternoon, dusk }

class Sky {
  static List<Color> colors(SkyPhase p, {bool dark = false}) {
    final c = switch (p) {
      SkyPhase.night => const [Color(0xFF071430), Color(0xFF0E2A6B), Color(0xFF1C3F94)],
      SkyPhase.dawn => const [Color(0xFF1A2A6C), Color(0xFF3E64C8), Color(0xFF8EC5FC)],
      SkyPhase.morning => const [Color(0xFF2E8DE6), Color(0xFF4FB3F6), Color(0xFF9BDCFF)],
      SkyPhase.noon => const [Color(0xFF0B7BD8), Color(0xFF1CA3EC), Color(0xFF62CFFF)],
      SkyPhase.afternoon => const [Color(0xFF1565C0), Color(0xFF2F8BE0), Color(0xFF7CC4F5)],
      SkyPhase.dusk => const [Color(0xFF15276B), Color(0xFF3B4FB8), Color(0xFF7E8CE0)],
    };
    if (!dark) return c;
    return c.map((x) => Color.lerp(x, const Color(0xFF020814), 0.25)!).toList();
  }

  /// The hero card while prayer is prohibited (sunrise, zawal, sunset).
  static List<Color> prohibited({bool dark = false}) {
    const c = [Color(0xFF7F1D1D), Color(0xFFB91C1C), Color(0xFFE5484D)];
    if (!dark) return c;
    return c.map((x) => Color.lerp(x, const Color(0xFF140202), 0.25)!).toList();
  }

  static List<Color> brand(AppPalette p) => switch (p) {
        AppPalette.sky => const [Color(0xFF0B7BD8), Color(0xFF1CA3EC), Color(0xFF62CFFF)],
        AppPalette.azure => const [Color(0xFF1D3FB8), Color(0xFF2563EB), Color(0xFF60A5FA)],
        AppPalette.ocean => const [Color(0xFF07385E), Color(0xFF0369A1), Color(0xFF38A3D9)],
        AppPalette.lagoon => const [Color(0xFF075A6B), Color(0xFF0891B2), Color(0xFF4CC7DE)],
        AppPalette.periwinkle => const [Color(0xFF2B3A9E), Color(0xFF4F6BED), Color(0xFF93A8FF)],
      };
}
