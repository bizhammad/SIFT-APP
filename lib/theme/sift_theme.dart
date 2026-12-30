import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// "Warm Cream Luminescence" design tokens (see DESIGN.md from Stitch).
///
/// Warm cream canvas, deep espresso type, frosted glass layers and an
/// amber-gold accent trio. No pure greys, stark white blocks or pure black.
abstract final class SiftColors {
  // canvas & surfaces
  static const canvas = Color(0xFFF6EEE0);
  static const surfaceCream = Color(0xFFFBF6EC);
  static const darkBg = Color(0xFF17120E);

  // text
  static const text = Color(0xFF221A13); // espresso
  static const textSecondary = Color(0xFF7A6E62); // taupe
  static const textInverted = Color(0xFFF6EEE0);

  // gold accent trio + glow
  static const goldHighlight = Color(0xFFFFE7B3);
  static const goldMid = Color(0xFFF0AE4C);
  static const goldDeep = Color(0xFFC9792A);
  static const glowAmber = Color(0xFFF6B254);

  // semantic
  static const success = Color(0xFF5E9C76);
  static const pending = Color(0xFFD9A441);
  static const error = Color(0xFFC8553D);

  // frosted glass (light tier)
  static const glassFill = Color(0x80FFFFFF); // 50% white
  static const glassFieldFill = Color(0x66FFFFFF); // 40% white
  static const glassStroke = Color(0x99FFFFFF); // 60% white

  // structure
  static const outline = Color(0xFF837564);
  static const outlineVariant = Color(0xFFD5C4B1);
  static const hairline = Color(0x14221A13); // espresso 8%

  /// Material 3 roles from the Stitch export.
  static const primary = Color(0xFF825500);
  static const primaryContainer = Color(0xFFF0AE4C);
  static const onPrimaryContainer = Color(0xFF684300);
  static const inverseSurface = Color(0xFF343027);
}

abstract final class SiftGradients {
  /// Signature radiant gradient at 135°: highlight → mid → deep.
  static const gold = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [SiftColors.goldHighlight, SiftColors.goldMid, SiftColors.goldDeep],
  );

  /// Radial version used by the sparkle mark (matches the wordmark star).
  static const goldRadial = RadialGradient(
    colors: [SiftColors.goldHighlight, SiftColors.goldMid, SiftColors.goldDeep],
    stops: [0, 0.45, 1],
  );

  /// A flat colour shaped like [gold], so animated ShapeDecorations can
  /// tween between it and [gold] (they can't tween colour <-> gradient).
  static LinearGradient solid(Color c) => LinearGradient(
        begin: gold.begin,
        end: gold.end,
        colors: [c, c, c],
      );
}

abstract final class SiftRadii {
  static const badge = 12.0;
  static const field = 16.0;
  static const bubble = 20.0;
  static const card = 24.0;
  static const sheet = 28.0;
  static const pill = 999.0;
}

abstract final class SiftSpace {
  static const xxs = 4.0;
  static const xs = 8.0;
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
  static const xxl = 40.0;

  /// Standard phone edge margin.
  static const margin = 20.0;

  /// Clearance above the floating bottom nav.
  static const navClearance = 108.0;
}

abstract final class SiftShadows {
  static const glass = [
    BoxShadow(
      color: Color(0x0A221A13), // espresso 4%
      blurRadius: 30,
      offset: Offset(0, 10),
    ),
  ];
  static const floating = [
    BoxShadow(
      color: Color(0x14221A13), // espresso 8%
      blurRadius: 36,
      offset: Offset(0, 14),
    ),
  ];
}

/// Type scale: a single family, Plus Jakarta Sans.
abstract final class SiftText {
  static const family = 'PlusJakartaSans';

  static TextStyle _s(double size, double line, FontWeight w, double tracking) =>
      TextStyle(
        fontFamily: family,
        fontSize: size,
        height: line / size,
        fontWeight: w,
        letterSpacing: tracking * size,
        color: SiftColors.text,
      );

  static final headlineXl = _s(40, 48, FontWeight.w700, -0.03);
  static final headlineXlMobile = _s(32, 38, FontWeight.w700, -0.025);
  static final headlineLg = _s(28, 34, FontWeight.w700, -0.02);
  static final headlineSm = _s(20, 26, FontWeight.w700, -0.015);
  static final titleMd = _s(18, 24, FontWeight.w600, -0.01);
  static final titleSm = _s(16, 22, FontWeight.w600, -0.005);
  static final bodyLg = _s(16, 24, FontWeight.w400, 0);
  static final bodyMd = _s(14, 20, FontWeight.w400, 0);
  static final bodySm = _s(12, 16, FontWeight.w400, 0.01);
  static final labelLg = _s(14, 18, FontWeight.w500, 0.01);
  static final labelMd = _s(12, 16, FontWeight.w500, 0.02);
  static final labelSm = _s(11, 14, FontWeight.w600, 0.04);

  static TextTheme get textTheme => TextTheme(
        displayLarge: headlineXl,
        displayMedium: headlineXl,
        displaySmall: headlineXlMobile,
        headlineLarge: headlineXlMobile,
        headlineMedium: headlineLg,
        headlineSmall: headlineSm,
        titleLarge: titleMd,
        titleMedium: titleSm,
        titleSmall: labelLg.copyWith(fontWeight: FontWeight.w600),
        bodyLarge: bodyLg,
        bodyMedium: bodyMd,
        bodySmall: bodySm,
        labelLarge: labelLg,
        labelMedium: labelMd,
        labelSmall: labelSm,
      );
}

ThemeData buildSiftTheme() {
  const pill = StadiumBorder();
  const fieldRadius = BorderRadius.all(Radius.circular(SiftRadii.field));

  final scheme = ColorScheme.fromSeed(
    seedColor: SiftColors.goldMid,
    brightness: Brightness.light,
  ).copyWith(
    primary: SiftColors.primary,
    onPrimary: Colors.white,
    primaryContainer: SiftColors.primaryContainer,
    onPrimaryContainer: SiftColors.onPrimaryContainer,
    secondary: SiftColors.goldDeep,
    surface: SiftColors.canvas,
    onSurface: SiftColors.text,
    onSurfaceVariant: SiftColors.textSecondary,
    surfaceContainerLowest: SiftColors.surfaceCream,
    surfaceContainerLow: SiftColors.surfaceCream,
    surfaceContainer: const Color(0xFFF5EDDF),
    surfaceContainerHigh: const Color(0xFFEFE7D9),
    surfaceContainerHighest: const Color(0xFFE9E2D4),
    outline: SiftColors.outline,
    outlineVariant: SiftColors.outlineVariant,
    inverseSurface: SiftColors.inverseSurface,
    onInverseSurface: const Color(0xFFF8F0E2),
    error: SiftColors.error,
    onError: Colors.white,
  );

  final base = ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    fontFamily: SiftText.family,
    textTheme: SiftText.textTheme,
  );

  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: fieldRadius,
        borderSide: BorderSide(color: c, width: w),
      );

  final buttonText = SiftText.titleSm.copyWith(fontSize: 15);

  return base.copyWith(
    scaffoldBackgroundColor: SiftColors.canvas,
    splashFactory: InkSparkle.splashFactory,
    iconTheme: const IconThemeData(color: SiftColors.text),
    // Apple-style navigation everywhere: edge swipe back, parallax push.
    pageTransitionsTheme: PageTransitionsTheme(builders: {
      for (final p in TargetPlatform.values) p: const CupertinoPageTransitionsBuilder(),
    }),
    cupertinoOverrideTheme: CupertinoThemeData(
      brightness: Brightness.light,
      primaryColor: SiftColors.goldDeep,
      scaffoldBackgroundColor: SiftColors.canvas,
      barBackgroundColor: const Color(0xE6F6EEE0),
      textTheme: CupertinoTextThemeData(
        primaryColor: SiftColors.goldDeep,
        textStyle: SiftText.bodyLg,
        actionTextStyle: SiftText.bodyLg.copyWith(color: SiftColors.goldDeep),
        navTitleTextStyle: SiftText.titleSm.copyWith(fontSize: 17),
        navLargeTitleTextStyle: SiftText.headlineXl.copyWith(fontSize: 34, height: 1.2),
        navActionTextStyle: SiftText.bodyLg.copyWith(color: SiftColors.goldDeep),
      ),
    ),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: SiftColors.goldDeep,
      selectionColor: Color(0x66F0AE4C),
      selectionHandleColor: SiftColors.goldDeep,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: SiftColors.goldDeep,
    ),
    // frosted glass fields: 40% white, 60% white hairline, gold on focus
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: SiftColors.glassFieldFill,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      labelStyle: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary),
      floatingLabelStyle: SiftText.labelMd.copyWith(color: SiftColors.goldDeep),
      hintStyle: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary),
      helperStyle: SiftText.bodySm.copyWith(color: SiftColors.textSecondary),
      errorStyle: SiftText.bodySm.copyWith(color: SiftColors.error),
      suffixIconColor: SiftColors.textSecondary,
      border: border(SiftColors.glassStroke),
      enabledBorder: border(SiftColors.glassStroke),
      focusedBorder: border(SiftColors.goldMid, 1.5),
      errorBorder: border(SiftColors.error),
      focusedErrorBorder: border(SiftColors.error, 1.5),
    ),
    // primary action: solid espresso pill
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: SiftColors.text,
        foregroundColor: SiftColors.textInverted,
        disabledBackgroundColor: const Color(0x1F221A13),
        disabledForegroundColor: SiftColors.textSecondary,
        minimumSize: const Size.fromHeight(52),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        shape: pill,
        textStyle: buttonText,
        elevation: 0,
      ),
    ),
    // secondary action: frosted glass pill
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: SiftColors.glassFill,
        foregroundColor: SiftColors.text,
        minimumSize: const Size.fromHeight(48),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        side: const BorderSide(color: SiftColors.glassStroke),
        shape: pill,
        textStyle: buttonText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: SiftColors.goldDeep,
        disabledForegroundColor: SiftColors.textSecondary,
        shape: pill,
        textStyle: SiftText.labelLg.copyWith(fontWeight: FontWeight.w600),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(foregroundColor: SiftColors.text),
    ),
    dropdownMenuTheme: DropdownMenuThemeData(
      textStyle: SiftText.bodyLg,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: SiftColors.text,
      contentTextStyle: SiftText.bodyMd.copyWith(color: SiftColors.textInverted),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SiftRadii.field),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Color(0xE6F6EEE0),
      dragHandleColor: Color(0x4D7A6E62),
      dragHandleSize: Size(36, 4),
      showDragHandle: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(SiftRadii.sheet)),
      ),
    ),
    dividerTheme: const DividerThemeData(color: SiftColors.hairline),
  );
}

/// iOS-feel scrolling (rubber-band overscroll) on every platform.
class SiftScrollBehavior extends MaterialScrollBehavior {
  const SiftScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());

  @override
  Widget buildOverscrollIndicator(
          BuildContext context, Widget child, ScrollableDetails details) =>
      child;
}
