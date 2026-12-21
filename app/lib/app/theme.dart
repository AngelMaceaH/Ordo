import 'package:flutter/material.dart';

/// Brand palette, from the Ordo logo.
abstract final class OrdoColors {
  static const indigo = Color(0xFF4338CA);
  static const indigoLight = Color(0xFF818CF8);
  static const mint = Color(0xFF5EEAD4);
  static const ink = Color(0xFF1E1B4B);

  /// App background, a deeper ink so glass cards stand out.
  static const night = Color(0xFF0C0A24);
  static const sheet = Color(0xFF17143D);

  static const text = Color(0xFFF5F3FF);
  static const textMuted = Color(0xB3E0E7FF);
  static const textFaint = Color(0x80E0E7FF);

  static const glass = Color(0x14FFFFFF);
  static const glassStrong = Color(0x24FFFFFF);
  static const glassBorder = Color(0x26FFFFFF);

  static const Color income = mint;
  static const expense = Color(0xFFFDA4AF);
  static const warning = Color(0xFFFCD34D);
}

/// Sora with the weight applied to its variable axis.
TextStyle sora(double size, FontWeight weight, {double? height, double? ls}) =>
    TextStyle(
      fontFamily: 'Sora',
      fontSize: size,
      fontWeight: weight,
      fontVariations: [FontVariation.weight(weight.value.toDouble())],
      height: height,
      letterSpacing: ls,
      color: OrdoColors.text,
    );

abstract final class OrdoTheme {
  static const double radius = 24;

  static ThemeData dark() {
    const scheme = ColorScheme(
      brightness: Brightness.dark,
      primary: OrdoColors.indigoLight,
      onPrimary: OrdoColors.night,
      primaryContainer: OrdoColors.indigo,
      onPrimaryContainer: Colors.white,
      secondary: OrdoColors.mint,
      onSecondary: OrdoColors.ink,
      secondaryContainer: Color(0x335EEAD4),
      onSecondaryContainer: OrdoColors.mint,
      tertiary: OrdoColors.warning,
      onTertiary: OrdoColors.ink,
      error: OrdoColors.expense,
      onError: OrdoColors.ink,
      errorContainer: Color(0x40FB7185),
      onErrorContainer: OrdoColors.expense,
      surface: OrdoColors.sheet,
      onSurface: OrdoColors.text,
      onSurfaceVariant: OrdoColors.textMuted,
      surfaceContainerLowest: OrdoColors.night,
      surfaceContainerLow: Color(0xFF131036),
      surfaceContainer: OrdoColors.sheet,
      surfaceContainerHigh: Color(0xFF1E1A4A),
      surfaceContainerHighest: Color(0xFF262158),
      outline: OrdoColors.glassBorder,
      outlineVariant: Color(0x1AFFFFFF),
      inverseSurface: OrdoColors.text,
      onInverseSurface: OrdoColors.ink,
      shadow: Colors.black,
    );

    final text = TextTheme(
      displayLarge: sora(56, FontWeight.w700, height: 1.05, ls: -1.5),
      displayMedium: sora(44, FontWeight.w700, height: 1.08, ls: -1.2),
      displaySmall: sora(34, FontWeight.w700, height: 1.1, ls: -0.8),
      headlineLarge: sora(30, FontWeight.w700, ls: -0.6),
      headlineMedium: sora(26, FontWeight.w600, ls: -0.4),
      headlineSmall: sora(22, FontWeight.w600, ls: -0.3),
      titleLarge: sora(19, FontWeight.w600, ls: -0.2),
      titleMedium: sora(16, FontWeight.w600),
      titleSmall: sora(14, FontWeight.w600),
      bodyLarge: sora(15, FontWeight.w400, height: 1.45),
      bodyMedium: sora(14, FontWeight.w400, height: 1.45),
      bodySmall: sora(
        12,
        FontWeight.w400,
        height: 1.4,
      ).copyWith(color: OrdoColors.textMuted),
      labelLarge: sora(14, FontWeight.w600),
      labelMedium: sora(12, FontWeight.w500),
      labelSmall: sora(11, FontWeight.w600, ls: 0.6),
    );

    final pill = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(99),
    );
    const buttonPadding = EdgeInsets.symmetric(horizontal: 22, vertical: 16);
    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: OrdoColors.glassBorder),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: 'Sora',
      textTheme: text,
      scaffoldBackgroundColor: Colors.transparent,
      canvasColor: OrdoColors.sheet,
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: OrdoColors.glass,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: const BorderSide(color: OrdoColors.glassBorder),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: OrdoColors.textMuted,
        titleTextStyle: text.titleSmall,
        subtitleTextStyle: text.bodySmall,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: OrdoColors.indigo,
          foregroundColor: Colors.white,
          disabledBackgroundColor: OrdoColors.glassStrong,
          padding: buttonPadding,
          shape: pill,
          textStyle: text.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: OrdoColors.text,
          side: const BorderSide(color: OrdoColors.glassBorder),
          padding: buttonPadding,
          shape: pill,
          textStyle: text.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: OrdoColors.mint,
          shape: pill,
          textStyle: text.labelLarge,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: OrdoColors.textMuted),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: OrdoColors.mint,
        foregroundColor: OrdoColors.ink,
        elevation: 0,
        highlightElevation: 0,
        shape: pill,
        extendedTextStyle: text.labelLarge,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: OrdoColors.glass,
        selectedColor: OrdoColors.mint,
        side: const BorderSide(color: OrdoColors.glassBorder),
        shape: pill,
        labelStyle: text.labelMedium,
        secondaryLabelStyle: text.labelMedium?.copyWith(color: OrdoColors.ink),
        checkmarkColor: OrdoColors.ink,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStatePropertyAll(pill),
          side: const WidgetStatePropertyAll(
            BorderSide(color: OrdoColors.glassBorder),
          ),
          backgroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected)
                ? OrdoColors.mint
                : Colors.transparent,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected)
                ? OrdoColors.ink
                : OrdoColors.text,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: OrdoColors.glass,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 16,
        ),
        labelStyle: text.bodyMedium?.copyWith(color: OrdoColors.textMuted),
        floatingLabelStyle: text.bodySmall?.copyWith(color: OrdoColors.mint),
        hintStyle: text.bodyMedium?.copyWith(color: OrdoColors.textFaint),
        helperStyle: text.bodySmall,
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: inputBorder.copyWith(
          borderSide: const BorderSide(color: OrdoColors.mint, width: 1.5),
        ),
        errorBorder: inputBorder.copyWith(
          borderSide: const BorderSide(color: OrdoColors.expense),
        ),
        focusedErrorBorder: inputBorder.copyWith(
          borderSide: const BorderSide(color: OrdoColors.expense, width: 1.5),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: OrdoColors.sheet,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: OrdoColors.glassBorder,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: OrdoColors.sheet,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: const BorderSide(color: OrdoColors.glassBorder),
        ),
        titleTextStyle: text.titleLarge,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: OrdoColors.ink,
        contentTextStyle: text.bodyMedium,
        actionTextColor: OrdoColors.mint,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: OrdoColors.glassBorder),
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: OrdoColors.mint,
        linearTrackColor: OrdoColors.glass,
        circularTrackColor: Colors.transparent,
      ),
      dividerTheme: const DividerThemeData(
        color: OrdoColors.glassBorder,
        thickness: 1,
        space: 1,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: OrdoColors.ink,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: OrdoColors.glassBorder),
        ),
        textStyle: text.bodySmall?.copyWith(color: OrdoColors.text),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        indicatorColor: OrdoColors.glassStrong,
        labelTextStyle: WidgetStatePropertyAll(text.labelMedium),
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(
            color: s.contains(WidgetState.selected)
                ? OrdoColors.mint
                : OrdoColors.textMuted,
          ),
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
        },
      ),
    );
  }
}
