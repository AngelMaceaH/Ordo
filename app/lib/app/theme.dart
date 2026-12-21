import 'package:flutter/material.dart';

/// Colors of one appearance (dark or light).
final class OrdoPalette {
  const OrdoPalette({
    required this.brightness,
    required this.indigo,
    required this.indigoLight,
    required this.mint,
    required this.ink,
    required this.night,
    required this.sheet,
    required this.text,
    required this.textMuted,
    required this.textFaint,
    required this.glass,
    required this.card,
    required this.glassStrong,
    required this.glassBorder,
    required this.expense,
    required this.warning,
    required this.lavender,
    required this.peach,
    required this.sky,
    required this.heroStart,
    required this.heroEnd,
  });

  final Brightness brightness;

  /// Primary: buttons, selected states.
  final Color indigo;

  /// Accent for icons and highlights on the background.
  final Color indigoLight;
  final Color mint;

  /// Content on top of [mint] or [indigo] fills.
  final Color ink;

  /// App background.
  final Color night;

  /// Dialogs and sheets.
  final Color sheet;
  final Color text;
  final Color textMuted;
  final Color textFaint;

  /// Card fill, a stronger one and their edge.
  final Color glass;

  /// Surface of cards and panels.
  final Color card;
  final Color glassStrong;
  final Color glassBorder;
  final Color expense;
  final Color warning;

  /// Secondary chart and account colors.
  final Color lavender;
  final Color peach;
  final Color sky;

  /// Deep gradient of highlighted cards (same in both modes).
  final Color heroStart;
  final Color heroEnd;

  bool get isLight => brightness == Brightness.light;

  /// Night: the logo's ink with glass panels.
  static const dark = OrdoPalette(
    brightness: Brightness.dark,
    indigo: Color(0xFF4338CA),
    indigoLight: Color(0xFF818CF8),
    mint: Color(0xFF5EEAD4),
    ink: Color(0xFF1E1B4B),
    night: Color(0xFF0C0A24),
    sheet: Color(0xFF17143D),
    text: Color(0xFFF5F3FF),
    textMuted: Color(0xB3E0E7FF),
    textFaint: Color(0x80E0E7FF),
    glass: Color(0x14FFFFFF),
    card: Color(0x14FFFFFF),
    glassStrong: Color(0x24FFFFFF),
    glassBorder: Color(0x26FFFFFF),
    expense: Color(0xFFFDA4AF),
    warning: Color(0xFFFCD34D),
    lavender: Color(0xFFC4B5FD),
    peach: Color(0xFFFDBA74),
    sky: Color(0xFF7DD3FC),
    heroStart: Color(0xFF4338CA),
    heroEnd: Color(0xFF1E1B4B),
  );

  /// Day: navy on a soft blue-gray, white cards.
  static const light = OrdoPalette(
    brightness: Brightness.light,
    indigo: Color(0xFF1B3A6B),
    indigoLight: Color(0xFF3F51B5),
    mint: Color(0xFF0F8A7E),
    ink: Color(0xFFFFFFFF),
    night: Color(0xFFE9EEF5),
    sheet: Color(0xFFFFFFFF),
    text: Color(0xFF0F1B2D),
    textMuted: Color(0xFF5A6578),
    textFaint: Color(0xFF8B94A3),
    glass: Color(0x0F0F1B2D),
    card: Color(0xF2FFFFFF),
    glassStrong: Color(0xFFFFFFFF),
    glassBorder: Color(0x1A0F1B2D),
    expense: Color(0xFFD02A43),
    warning: Color(0xFFB7791F),
    lavender: Color(0xFF7C3AED),
    peach: Color(0xFFD2691E),
    sky: Color(0xFF0284C7),
    heroStart: Color(0xFF1E3A6B),
    heroEnd: Color(0xFF0F1F3D),
  );
}

/// Colors of the current appearance. The app swaps [palette] when the mode
/// changes and rebuilds every widget, so reading these in `build` is enough.
abstract final class OrdoColors {
  static OrdoPalette palette = OrdoPalette.dark;

  static Color get indigo => palette.indigo;
  static Color get indigoLight => palette.indigoLight;
  static Color get mint => palette.mint;
  static Color get ink => palette.ink;
  static Color get night => palette.night;
  static Color get sheet => palette.sheet;
  static Color get text => palette.text;
  static Color get textMuted => palette.textMuted;
  static Color get textFaint => palette.textFaint;
  static Color get glass => palette.glass;
  static Color get card => palette.card;
  static Color get glassStrong => palette.glassStrong;
  static Color get glassBorder => palette.glassBorder;
  static Color get income => palette.mint;
  static Color get expense => palette.expense;
  static Color get warning => palette.warning;
  static Color get lavender => palette.lavender;
  static Color get peach => palette.peach;
  static Color get sky => palette.sky;
  static bool get isLight => palette.isLight;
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

  static ThemeData dark() => of(OrdoPalette.dark);

  static ThemeData light() => of(OrdoPalette.light);

  /// Theme for [p]; also makes [p] the current palette.
  static ThemeData of(OrdoPalette p) {
    OrdoColors.palette = p;
    final scheme = ColorScheme(
      brightness: p.brightness,
      primary: OrdoColors.indigoLight,
      onPrimary: p.isLight ? Colors.white : OrdoColors.night,
      primaryContainer: OrdoColors.indigo,
      onPrimaryContainer: Colors.white,
      secondary: OrdoColors.mint,
      onSecondary: OrdoColors.ink,
      secondaryContainer: OrdoColors.mint.withValues(alpha: 0.2),
      onSecondaryContainer: OrdoColors.mint,
      tertiary: OrdoColors.warning,
      onTertiary: OrdoColors.ink,
      error: OrdoColors.expense,
      onError: OrdoColors.ink,
      errorContainer: OrdoColors.expense.withValues(alpha: 0.25),
      onErrorContainer: OrdoColors.expense,
      surface: OrdoColors.sheet,
      onSurface: OrdoColors.text,
      onSurfaceVariant: OrdoColors.textMuted,
      surfaceContainerLowest: OrdoColors.night,
      surfaceContainerLow: p.isLight
          ? const Color(0xFFF4F6FA)
          : const Color(0xFF131036),
      surfaceContainer: OrdoColors.sheet,
      surfaceContainerHigh: p.isLight
          ? const Color(0xFFEEF1F6)
          : const Color(0xFF1E1A4A),
      surfaceContainerHighest: p.isLight
          ? const Color(0xFFE4E8EF)
          : const Color(0xFF262158),
      outline: OrdoColors.glassBorder,
      outlineVariant: OrdoColors.glassBorder.withValues(alpha: 0.6),
      inverseSurface: OrdoColors.text,
      onInverseSurface: OrdoColors.night,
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
      borderSide: BorderSide(color: OrdoColors.glassBorder),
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
        color: OrdoColors.card,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: BorderSide(color: OrdoColors.glassBorder),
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
          side: BorderSide(color: OrdoColors.glassBorder),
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
        side: BorderSide(color: OrdoColors.glassBorder),
        shape: pill,
        labelStyle: text.labelMedium,
        secondaryLabelStyle: text.labelMedium?.copyWith(color: OrdoColors.ink),
        checkmarkColor: OrdoColors.ink,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStatePropertyAll(pill),
          side: WidgetStatePropertyAll(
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
          borderSide: BorderSide(color: OrdoColors.mint, width: 1.5),
        ),
        errorBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: OrdoColors.expense),
        ),
        focusedErrorBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: OrdoColors.expense, width: 1.5),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: OrdoColors.sheet,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: OrdoColors.glassBorder,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: OrdoColors.sheet,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: BorderSide(color: OrdoColors.glassBorder),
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
          side: BorderSide(color: OrdoColors.glassBorder),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: OrdoColors.mint,
        linearTrackColor: OrdoColors.glass,
        circularTrackColor: Colors.transparent,
      ),
      dividerTheme: DividerThemeData(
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
