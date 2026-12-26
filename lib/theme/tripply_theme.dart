import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Design tokens for Tripply's sunset-orange identity.
///
/// The palette pairs a vivid tangerine/sunset orange with warm cream neutrals
/// and deep cocoa ink. Interactive controls use a slightly deeper orange
/// ([ember]) so text and icons keep a comfortable contrast on light surfaces.
abstract final class TripplyPalette {
  static const tangerine = Color(0xFFFF8A3D);
  static const orange = Color(0xFFFF6B2C);
  static const sunset = Color(0xFFF2540B);
  static const ember = Color(0xFFC8430C);
  static const deepEmber = Color(0xFF9A2A00);
  static const mango = Color(0xFFFFB020);
  static const peach = Color(0xFFFFE0CC);
  static const cream = Color(0xFFFFF8F3);
  static const ink = Color(0xFF241711);
  static const cocoa = Color(0xFF77665C);
  static const lagoon = Color(0xFF0E7C86);

  /// Signature gradient used on hero surfaces.
  static const heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFF9A45), Color(0xFFFF6B2C), Color(0xFFE8480B)],
  );

  /// Softer warm gradient for decorative surfaces.
  static const warmGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFFE9DB), Color(0xFFFFD5BC)],
  );

  /// Warm surface for dark mode cards and headers.
  static const warmGradientDark = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF3A2114), Color(0xFF23130B)],
  );
}

abstract final class TripplyTheme {
  /// Bundled display/body typeface (see `assets/fonts`).
  static const fontFamily = 'PlusJakartaSans';

  static ThemeData get light => _build(Brightness.light);

  static ThemeData get dark => _build(Brightness.dark);

  static ColorScheme _scheme(Brightness brightness) {
    if (brightness == Brightness.light) {
      return ColorScheme.fromSeed(
        seedColor: TripplyPalette.orange,
        brightness: Brightness.light,
        primary: TripplyPalette.ember,
        onPrimary: Colors.white,
        primaryContainer: const Color(0xFFFFE0CC),
        onPrimaryContainer: const Color(0xFF4A1B00),
        primaryFixed: const Color(0xFFFFDBC8),
        primaryFixedDim: const Color(0xFFFFB68F),
        onPrimaryFixed: const Color(0xFF3A1500),
        onPrimaryFixedVariant: const Color(0xFF8A3A0A),
        secondary: const Color(0xFF8A5A00),
        onSecondary: Colors.white,
        secondaryContainer: const Color(0xFFFFE6B8),
        onSecondaryContainer: const Color(0xFF3D2500),
        secondaryFixed: const Color(0xFFFFE6B8),
        secondaryFixedDim: const Color(0xFFFFC46B),
        onSecondaryFixed: const Color(0xFF2A1800),
        onSecondaryFixedVariant: const Color(0xFF684000),
        tertiary: TripplyPalette.lagoon,
        onTertiary: Colors.white,
        tertiaryContainer: const Color(0xFFC4F0F2),
        onTertiaryContainer: const Color(0xFF002022),
        tertiaryFixed: const Color(0xFFC4F0F2),
        tertiaryFixedDim: const Color(0xFF7AD6D9),
        onTertiaryFixed: const Color(0xFF002022),
        onTertiaryFixedVariant: const Color(0xFF005052),
        error: const Color(0xFFBA1A1A),
        onError: Colors.white,
        errorContainer: const Color(0xFFFFDAD6),
        onErrorContainer: const Color(0xFF410002),
        surface: TripplyPalette.cream,
        onSurface: TripplyPalette.ink,
        onSurfaceVariant: TripplyPalette.cocoa,
        surfaceDim: const Color(0xFFF1DED2),
        surfaceBright: TripplyPalette.cream,
        surfaceContainerLowest: Colors.white,
        surfaceContainerLow: const Color(0xFFFFF1E8),
        surfaceContainer: const Color(0xFFFCEADF),
        surfaceContainerHigh: const Color(0xFFF6E2D6),
        surfaceContainerHighest: const Color(0xFFF0DBCE),
        outline: const Color(0xFFA89386),
        outlineVariant: const Color(0xFFEAD8CC),
        inverseSurface: const Color(0xFF382E29),
        onInverseSurface: const Color(0xFFFCEEE6),
        inversePrimary: const Color(0xFFFFB68F),
        shadow: Colors.black,
        scrim: Colors.black,
        surfaceTint: TripplyPalette.ember,
      );
    }

    return ColorScheme.fromSeed(
      seedColor: TripplyPalette.orange,
      brightness: Brightness.dark,
      primary: const Color(0xFFFFB088),
      onPrimary: const Color(0xFF4C1800),
      primaryContainer: const Color(0xFF7A2E00),
      onPrimaryContainer: const Color(0xFFFFDCC8),
      primaryFixed: const Color(0xFFFFDBC8),
      primaryFixedDim: const Color(0xFFFFB68F),
      onPrimaryFixed: const Color(0xFF3A1500),
      onPrimaryFixedVariant: const Color(0xFF8A3A0A),
      secondary: const Color(0xFFFFC46B),
      onSecondary: const Color(0xFF432A00),
      secondaryContainer: const Color(0xFF5C3A00),
      onSecondaryContainer: const Color(0xFFFFE2BC),
      secondaryFixed: const Color(0xFFFFE6B8),
      secondaryFixedDim: const Color(0xFFFFC46B),
      onSecondaryFixed: const Color(0xFF2A1800),
      onSecondaryFixedVariant: const Color(0xFF684000),
      tertiary: const Color(0xFF7AD6D9),
      onTertiary: const Color(0xFF003739),
      tertiaryContainer: const Color(0xFF005052),
      onTertiaryContainer: const Color(0xFFB0ECEF),
      tertiaryFixed: const Color(0xFFC4F0F2),
      tertiaryFixedDim: const Color(0xFF7AD6D9),
      onTertiaryFixed: const Color(0xFF002022),
      onTertiaryFixedVariant: const Color(0xFF005052),
      error: const Color(0xFFFFB4AB),
      onError: const Color(0xFF690005),
      errorContainer: const Color(0xFF93000A),
      onErrorContainer: const Color(0xFFFFDAD6),
      surface: const Color(0xFF17110E),
      onSurface: const Color(0xFFF8EDE6),
      onSurfaceVariant: const Color(0xFFD8C2B5),
      surfaceDim: const Color(0xFF17110E),
      surfaceBright: const Color(0xFF3E322B),
      surfaceContainerLowest: const Color(0xFF110C0A),
      surfaceContainerLow: const Color(0xFF1F1814),
      surfaceContainer: const Color(0xFF241C17),
      surfaceContainerHigh: const Color(0xFF2F2520),
      surfaceContainerHighest: const Color(0xFF3A302A),
      outline: const Color(0xFFA08C80),
      outlineVariant: const Color(0xFF4E423B),
      inverseSurface: const Color(0xFFF8EDE6),
      onInverseSurface: const Color(0xFF362E29),
      inversePrimary: TripplyPalette.ember,
      shadow: Colors.black,
      scrim: Colors.black,
      surfaceTint: const Color(0xFFFFB088),
    );
  }

  static ThemeData _build(Brightness brightness) {
    final scheme = _scheme(brightness);
    final isDark = brightness == Brightness.dark;
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: brightness,
      fontFamily: fontFamily,
    );

    final textTheme = base.textTheme
        .apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface)
        .copyWith(
          headlineLarge: base.textTheme.headlineLarge?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -1.0,
            height: 1.1,
          ),
          headlineMedium: base.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -0.8,
            height: 1.15,
          ),
          headlineSmall: base.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
            height: 1.2,
          ),
          titleLarge: base.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
          titleMedium: base.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
          titleSmall: base.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
          bodyLarge: base.textTheme.bodyLarge?.copyWith(height: 1.45),
          bodyMedium: base.textTheme.bodyMedium?.copyWith(height: 1.4),
          labelLarge: base.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
          ),
        )
        .apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface);

    final cardColor = isDark
        ? scheme.surfaceContainerLow
        : scheme.surfaceContainerLowest;
    final cardBorder = scheme.outlineVariant.withValues(
      alpha: isDark ? 0.55 : 0.75,
    );

    OutlineInputBorder inputBorder(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: color, width: width),
        );

    return base.copyWith(
      scaffoldBackgroundColor: scheme.surface,
      canvasColor: scheme.surface,
      splashFactory: InkSparkle.splashFactory,
      textTheme: textTheme,
      primaryTextTheme: base.primaryTextTheme.apply(
        bodyColor: Colors.white,
        displayColor: Colors.white,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.fuchsia: FadeForwardsPageTransitionsBuilder(),
        },
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: scheme.primary,
        selectionColor: scheme.primary.withValues(alpha: 0.24),
        selectionHandleColor: scheme.primary,
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.outline,
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.onPrimary
              : scheme.outline,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.surfaceContainerHighest,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(6)),
        ),
        side: BorderSide(color: scheme.outline, width: 1.6),
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.primary
              : Colors.transparent,
        ),
        checkColor: WidgetStatePropertyAll(scheme.onPrimary),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: scheme.outlineVariant,
        modalBackgroundColor: scheme.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: scheme.inverseSurface,
          borderRadius: BorderRadius.circular(10),
        ),
        textStyle: TextStyle(
          fontFamily: fontFamily,
          color: scheme.onInverseSurface,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 20,
        systemOverlayStyle: isDark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w800,
          fontSize: 22,
          letterSpacing: -0.6,
          color: scheme.onSurface,
        ),
        iconTheme: IconThemeData(color: scheme.onSurface),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: cardColor,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.black.withValues(alpha: isDark ? 0.4 : 0.12),
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: cardBorder),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 52),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: textTheme.labelLarge?.copyWith(
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 52),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          foregroundColor: scheme.onSurface,
          side: BorderSide(color: scheme.outlineVariant, width: 1.2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: textTheme.labelLarge?.copyWith(
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: scheme.primary,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: textTheme.labelLarge?.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: cardColor,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 18,
        ),
        hintStyle: TextStyle(
          color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
        ),
        labelStyle: TextStyle(
          color: scheme.onSurfaceVariant,
          fontWeight: FontWeight.w500,
        ),
        floatingLabelStyle: TextStyle(
          color: scheme.primary,
          fontWeight: FontWeight.w600,
        ),
        prefixIconColor: scheme.onSurfaceVariant,
        border: inputBorder(scheme.outlineVariant),
        enabledBorder: inputBorder(scheme.outlineVariant),
        focusedBorder: inputBorder(scheme.primary, 1.8),
        errorBorder: inputBorder(scheme.error),
        focusedErrorBorder: inputBorder(scheme.error, 1.8),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: scheme.outlineVariant),
        ),
        side: BorderSide(color: scheme.outlineVariant),
        labelStyle: textTheme.labelLarge?.copyWith(
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        titleTextStyle: textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
        ),
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onSurfaceVariant,
          height: 1.5,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark
            ? scheme.surfaceContainerHighest
            : scheme.onSurface,
        contentTextStyle: TextStyle(
          fontFamily: fontFamily,
          color: isDark ? scheme.onSurface : Colors.white,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.primaryContainer.withValues(alpha: 0.55),
        circularTrackColor: scheme.surfaceContainerHigh,
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: scheme.onSurfaceVariant,
        textColor: scheme.onSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        headerBackgroundColor: scheme.primary,
        headerForegroundColor: scheme.onPrimary,
        dayShape: const WidgetStatePropertyAll(CircleBorder()),
      ),
    );
  }
}
