import 'package:flutter/material.dart';
import 'package:ordo/app/module.dart';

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
    required this.segment,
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

  /// Selected option of a segmented control.
  final Color segment;

  bool get isLight => brightness == Brightness.light;

  /// Night: near-black indigo.
  static const dark = OrdoPalette(
    brightness: Brightness.dark,
    indigo: Color(0xFF5B50E0),
    indigoLight: Color(0xFF9A94FA),
    mint: Color(0xFF5EEAD4),
    ink: Color(0xFF12112A),
    night: Color(0xFF0F0E1D),
    sheet: Color(0xFF1E1D38),
    text: Color(0xFFF3F2FC),
    textMuted: Color(0xFFB0AFC8),
    textFaint: Color(0xFF9493AF),
    glass: Color(0xFF242341),
    card: Color(0xFF191830),
    glassStrong: Color(0xFF2E2D4F),
    glassBorder: Color(0xFF2C2B47),
    expense: Color(0xFFFDA4AF),
    warning: Color(0xFFFCD34D),
    lavender: Color(0xFFC4B5FD),
    peach: Color(0xFFFDBA74),
    sky: Color(0xFF7DD3FC),
    segment: Color(0xFF3B3A63),
  );

  /// Day: white cards on an almost white background.
  static const light = OrdoPalette(
    brightness: Brightness.light,
    indigo: Color(0xFF4338CA),
    indigoLight: Color(0xFF4338CA),
    mint: Color(0xFF0B7568),
    ink: Color(0xFFFFFFFF),
    night: Color(0xFFF7F7FB),
    sheet: Color(0xFFFFFFFF),
    text: Color(0xFF15152B),
    textMuted: Color(0xFF5A5D75),
    textFaint: Color(0xFF606379),
    glass: Color(0xFFECECF6),
    card: Color(0xFFFFFFFF),
    glassStrong: Color(0xFFE2E2F0),
    glassBorder: Color(0xFFE4E5EF),
    expense: Color(0xFFC62840),
    warning: Color(0xFF8F5B0C),
    lavender: Color(0xFF7C3AED),
    peach: Color(0xFFD2691E),
    sky: Color(0xFF0284C7),
    segment: Color(0xFFFFFFFF),
  );

  /// Bienestar: green.
  static const _fitnessDark = OrdoPalette(
    brightness: Brightness.dark,
    indigo: Color(0xFF3F7D2A),
    indigoLight: Color(0xFFA3E07A),
    mint: Color(0xFF5EEAD4),
    ink: Color(0xFF12112A),
    night: Color(0xFF0B120D),
    sheet: Color(0xFF18241B),
    text: Color(0xFFF1F8F2),
    textMuted: Color(0xFFAEC2B3),
    textFaint: Color(0xFF8FA595),
    glass: Color(0xFF1E2C22),
    card: Color(0xFF131D16),
    glassStrong: Color(0xFF283A2D),
    glassBorder: Color(0xFF25352A),
    expense: Color(0xFFFDA4AF),
    warning: Color(0xFFFCD34D),
    lavender: Color(0xFFC4B5FD),
    peach: Color(0xFFFDBA74),
    sky: Color(0xFF7DD3FC),
    segment: Color(0xFF345040),
  );

  /// Bienestar by day.
  static const _fitnessLight = OrdoPalette(
    brightness: Brightness.light,
    indigo: Color(0xFF2F7416),
    indigoLight: Color(0xFF2F7416),
    mint: Color(0xFF0B7568),
    ink: Color(0xFFFFFFFF),
    night: Color(0xFFF6FAF5),
    sheet: Color(0xFFFFFFFF),
    text: Color(0xFF14231A),
    textMuted: Color(0xFF52655A),
    textFaint: Color(0xFF586A5E),
    glass: Color(0xFFE8F1E6),
    card: Color(0xFFFFFFFF),
    glassStrong: Color(0xFFDCE9D9),
    glassBorder: Color(0xFFDFE9DC),
    expense: Color(0xFFC62840),
    warning: Color(0xFF8F5B0C),
    lavender: Color(0xFF7C3AED),
    peach: Color(0xFFD2691E),
    sky: Color(0xFF0284C7),
    segment: Color(0xFFFFFFFF),
  );

  /// XP: gold.
  static const _xpDark = OrdoPalette(
    brightness: Brightness.dark,
    indigo: Color(0xFF8A5F00),
    indigoLight: Color(0xFFFFC94D),
    mint: Color(0xFF5EEAD4),
    ink: Color(0xFF12112A),
    night: Color(0xFF141008),
    sheet: Color(0xFF282013),
    text: Color(0xFFFBF6EA),
    textMuted: Color(0xFFC9BDA3),
    textFaint: Color(0xFFAB9F86),
    glass: Color(0xFF302717),
    card: Color(0xFF1F190E),
    glassStrong: Color(0xFF3F331E),
    glassBorder: Color(0xFF3A301D),
    expense: Color(0xFFFDA4AF),
    warning: Color(0xFFFCD34D),
    lavender: Color(0xFFC4B5FD),
    peach: Color(0xFFFDBA74),
    sky: Color(0xFF7DD3FC),
    segment: Color(0xFF55452A),
  );

  /// XP by day.
  static const _xpLight = OrdoPalette(
    brightness: Brightness.light,
    indigo: Color(0xFF855300),
    indigoLight: Color(0xFF855300),
    mint: Color(0xFF0B7568),
    ink: Color(0xFFFFFFFF),
    night: Color(0xFFFCF9F2),
    sheet: Color(0xFFFFFFFF),
    text: Color(0xFF261D0C),
    textMuted: Color(0xFF6B5C3F),
    textFaint: Color(0xFF6E6045),
    glass: Color(0xFFF6EEDC),
    card: Color(0xFFFFFFFF),
    glassStrong: Color(0xFFEFE4CB),
    glassBorder: Color(0xFFECE3CF),
    expense: Color(0xFFC62840),
    warning: Color(0xFF8F5B0C),
    lavender: Color(0xFF7C3AED),
    peach: Color(0xFFD2691E),
    sky: Color(0xFF0284C7),
    segment: Color(0xFFFFFFFF),
  );

  /// Metas de vida: sky blue.
  static const _lifeDark = OrdoPalette(
    brightness: Brightness.dark,
    indigo: Color(0xFF1B6A9E),
    indigoLight: Color(0xFF7CCBFF),
    mint: Color(0xFF5EEAD4),
    ink: Color(0xFF12112A),
    night: Color(0xFF0A1118),
    sheet: Color(0xFF172430),
    text: Color(0xFFF0F6FB),
    textMuted: Color(0xFFA9BBCB),
    textFaint: Color(0xFF8DA1B3),
    glass: Color(0xFF1C2B39),
    card: Color(0xFF121C26),
    glassStrong: Color(0xFF263A4C),
    glassBorder: Color(0xFF223342),
    expense: Color(0xFFFDA4AF),
    warning: Color(0xFFFCD34D),
    lavender: Color(0xFFC4B5FD),
    peach: Color(0xFFFDBA74),
    sky: Color(0xFF7DD3FC),
    segment: Color(0xFF33506A),
  );

  /// Metas de vida by day.
  static const _lifeLight = OrdoPalette(
    brightness: Brightness.light,
    indigo: Color(0xFF0B5F99),
    indigoLight: Color(0xFF0B5F99),
    mint: Color(0xFF0B7568),
    ink: Color(0xFFFFFFFF),
    night: Color(0xFFF5F9FC),
    sheet: Color(0xFFFFFFFF),
    text: Color(0xFF12202C),
    textMuted: Color(0xFF4F6273),
    textFaint: Color(0xFF556878),
    glass: Color(0xFFE5F0F8),
    card: Color(0xFFFFFFFF),
    glassStrong: Color(0xFFD7E6F2),
    glassBorder: Color(0xFFDCE8F1),
    expense: Color(0xFFC62840),
    warning: Color(0xFF8F5B0C),
    lavender: Color(0xFF7C3AED),
    peach: Color(0xFFD2691E),
    sky: Color(0xFF0284C7),
    segment: Color(0xFFFFFFFF),
  );

  /// These colors in [module], with the same brightness.
  OrdoPalette of(AppModule module) => switch (module) {
    AppModule.finance => isLight ? light : dark,
    AppModule.fitness => isLight ? _fitnessLight : _fitnessDark,
    AppModule.xp => isLight ? _xpLight : _xpDark,
    AppModule.life => isLight ? _lifeLight : _lifeDark,
  };
}

/// Colors of the current appearance and module. The app swaps [palette] when
/// the mode changes and rebuilds every widget, so reading these in `build` is
/// enough.
abstract final class OrdoColors {
  static OrdoPalette _appearance = OrdoPalette.dark;

  /// Whose colors are shown; the shell sets it.
  static AppModule module = AppModule.finance;

  static OrdoPalette get palette => _appearance.of(module);
  static set palette(OrdoPalette p) => _appearance = p;

  static Color get indigo => palette.indigo;
  static Color get indigoLight => palette.indigoLight;

  /// Actions, links and what is selected; readable on every surface.
  static Color get accent => palette.indigoLight;

  /// Content on an [accent] fill.
  static Color get onAccent => palette.isLight ? Colors.white : palette.ink;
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

  /// Placeholders of what is loading.
  static Color get skeleton => palette.glassStrong;

  /// Selected option of a segmented control.
  static Color get segment => palette.segment;
  static Color get income => palette.mint;
  static Color get expense => palette.expense;
  static Color get warning => palette.warning;
  static Color get lavender => palette.lavender;
  static Color get peach => palette.peach;
  static Color get sky => palette.sky;
  static bool get isLight => palette.isLight;
}

/// Gaps between things. Use these instead of loose numbers.
abstract final class OrdoSpace {
  static const double xs = 8;
  static const double sm = 16;
  static const double md = 24;
  static const double lg = 32;
}

/// Corner radii.
abstract final class OrdoRadius {
  static const double sm = 10;
  static const double md = 14;
  static const double lg = 20;
  static const double full = 99;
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
  static ThemeData dark() => of(OrdoPalette.dark);

  static ThemeData light() => of(OrdoPalette.light);

  /// Theme for [p]; also makes [p] the current palette.
  static ThemeData of(OrdoPalette p) {
    OrdoColors.palette = p;
    final scheme = ColorScheme(
      brightness: p.brightness,
      primary: OrdoColors.indigoLight,
      onPrimary: OrdoColors.onAccent,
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
      surfaceContainerLow: p.isLight ? OrdoColors.night : OrdoColors.card,
      surfaceContainer: OrdoColors.sheet,
      surfaceContainerHigh: p.isLight ? OrdoColors.glass : OrdoColors.sheet,
      surfaceContainerHighest: p.isLight
          ? OrdoColors.glassStrong
          : OrdoColors.glass,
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
    final button = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(OrdoRadius.md),
    );
    const buttonPadding = EdgeInsets.symmetric(horizontal: 20, vertical: 14);
    // Filled fields need no edge until they have the focus or an error.
    final inputBorder = _FieldBorder(
      borderRadius: BorderRadius.circular(OrdoRadius.md),
      borderSide: BorderSide.none,
    );

    return ThemeData(
      useMaterial3: true,
      // The same sizes on Windows as on phones; desktop shrinks them.
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      colorScheme: scheme,
      fontFamily: 'Sora',
      textTheme: text,
      scaffoldBackgroundColor: Colors.transparent,
      canvasColor: OrdoColors.sheet,
      hoverColor: OrdoColors.text.withValues(alpha: 0.04),
      focusColor: OrdoColors.accent.withValues(alpha: 0.18),
      highlightColor: OrdoColors.text.withValues(alpha: 0.06),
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
          borderRadius: BorderRadius.circular(OrdoRadius.lg),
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
          backgroundColor: OrdoColors.accent,
          foregroundColor: OrdoColors.onAccent,
          disabledBackgroundColor: OrdoColors.glass,
          disabledForegroundColor: OrdoColors.textFaint,
          padding: buttonPadding,
          shape: button,
          textStyle: text.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: OrdoColors.text,
          side: BorderSide(color: OrdoColors.glassBorder),
          padding: buttonPadding,
          shape: button,
          textStyle: text.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: OrdoColors.accent,
          shape: button,
          textStyle: text.labelLarge,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: OrdoColors.textMuted),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: OrdoColors.accent,
        foregroundColor: OrdoColors.onAccent,
        elevation: 0,
        highlightElevation: 0,
        shape: pill,
        extendedTextStyle: text.labelLarge,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: OrdoColors.glass,
        selectedColor: OrdoColors.accent,
        side: BorderSide.none,
        shape: pill,
        labelStyle: text.labelMedium,
        secondaryLabelStyle: text.labelMedium?.copyWith(
          color: OrdoColors.onAccent,
        ),
        // The color already tells; a check would cover the icon.
        showCheckmark: false,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? OrdoColors.onAccent
              : OrdoColors.textMuted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? OrdoColors.accent
              : OrdoColors.glassStrong,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      inputDecorationTheme: InputDecorationTheme(
        errorMaxLines: 2,
        filled: true,
        fillColor: OrdoColors.glass,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 12,
        ),
        labelStyle: text.bodyMedium?.copyWith(color: OrdoColors.textMuted),
        floatingLabelStyle: text.bodySmall?.copyWith(color: OrdoColors.accent),
        hintStyle: text.bodyMedium?.copyWith(color: OrdoColors.textFaint),
        helperStyle: text.bodySmall,
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: OrdoColors.accent, width: 1.5),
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
        // Phones need the room, most of all with the keyboard open.
        insetPadding: const EdgeInsets.all(16),
        backgroundColor: OrdoColors.sheet,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(OrdoRadius.lg),
        ),
        titleTextStyle: text.titleLarge,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        // Inverted, so it stands out over the page.
        backgroundColor: OrdoColors.text,
        contentTextStyle: text.bodyMedium?.copyWith(color: OrdoColors.night),
        actionTextColor: p.isLight
            ? OrdoPalette.dark.indigoLight
            : OrdoPalette.light.indigoLight,
        shape: button,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: OrdoColors.accent,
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
          color: OrdoColors.text,
          borderRadius: BorderRadius.circular(OrdoRadius.sm),
        ),
        textStyle: text.bodySmall?.copyWith(color: OrdoColors.night),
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

/// Rounded border of a filled field. The label floats inside the field, not
/// over its edge, so the border has no gap for it.
class _FieldBorder extends OutlineInputBorder {
  const _FieldBorder({super.borderSide, super.borderRadius});

  @override
  bool get isOutline => false;

  @override
  _FieldBorder copyWith({
    BorderSide? borderSide,
    BorderRadius? borderRadius,
    double? gapPadding,
  }) => _FieldBorder(
    borderSide: borderSide ?? this.borderSide,
    borderRadius: borderRadius ?? this.borderRadius,
  );

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) => a is _FieldBorder
      ? _FieldBorder(
          borderSide: BorderSide.lerp(a.borderSide, borderSide, t),
          borderRadius: BorderRadius.lerp(a.borderRadius, borderRadius, t)!,
        )
      : super.lerpFrom(a, t);

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0,
    double gapPercentage = 0,
    TextDirection? textDirection,
  }) => super.paint(canvas, rect, textDirection: textDirection);
}
