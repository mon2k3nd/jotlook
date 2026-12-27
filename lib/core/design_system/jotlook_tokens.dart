import 'package:material_ui/material_ui.dart';

/// 4pt base spacing scale (single source of truth across all screens).
abstract final class JotlookSpacing {
  static const double s4 = 4.0;
  static const double s8 = 8.0;
  static const double s12 = 12.0;
  static const double s16 = 16.0;
  static const double s20 = 20.0;
  static const double s24 = 24.0;
  static const double s32 = 32.0;
  static const double s40 = 40.0;
  static const double s48 = 48.0;
  static const double s64 = 64.0;
  static const double s80 = 80.0;
}

/// Systematic geometric border radius tokens derived from the brand mark.
abstract final class JotlookRadius {
  static const double xs = 4.0;
  static const double sm = 8.0;
  static const double md = 12.0;
  static const double lg = 16.0;
  static const double xl = 24.0;
  static const double full = 999.0;

  static BorderRadius get brXs => BorderRadius.circular(xs);
  static BorderRadius get brSm => BorderRadius.circular(sm);
  static BorderRadius get brMd => BorderRadius.circular(md);
  static BorderRadius get brLg => BorderRadius.circular(lg);
  static BorderRadius get brXl => BorderRadius.circular(xl);
  static BorderRadius get brFull => BorderRadius.circular(full);
}

/// Unified Lucide stroke icon sizes.
abstract final class JotlookIconSizes {
  static const double xs = 14.0;
  static const double sm = 16.0;
  static const double md = 20.0;
  static const double lg = 24.0;
  static const double xl = 32.0;
}

/// Motion duration tokens with automatic OS + in-app Reduce Motion support.
abstract final class JotlookMotion {
  static bool appReduceMotion = false;

  static const Duration instant = Duration(milliseconds: 100);
  static const Duration micro = Duration(milliseconds: 150);
  static const Duration component = Duration(milliseconds: 220);
  static const Duration page = Duration(milliseconds: 300);

  /// Clean deceleration curve.
  static const Curve standardCurve = Cubic(0.22, 1.0, 0.36, 1.0);
  static const Curve exitCurve = Curves.easeInCubic;

  /// Respects OS Reduce Motion (`MediaQuery.disableAnimationsOf`) & in-app toggle.
  static Duration resolve(BuildContext context, Duration normal) {
    return reduceMotion(context) ? Duration.zero : normal;
  }

  static bool reduceMotion(BuildContext context) {
    return appReduceMotion ||
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
  }
}

/// V5 Vietnamese-safe system typography scale:
/// - Natural system proportions, ZERO negative letterSpacing, ZERO italics,
///   ZERO FittedBox squeezing so OS font scaling (up to 200%) wraps cleanly.
abstract final class JotlookTypography {
  static const List<FontFeature> tabular = [FontFeature.tabularFigures()];

  /// Centered camera brand wordmark: 23 sp, w600.
  static TextStyle wordmark(Color color) => TextStyle(
        color: color,
        fontSize: 23,
        fontWeight: FontWeight.w600,
        height: 1.25,
        letterSpacing: 0.0,
      );

  static TextStyle display(Color color) => TextStyle(
        color: color,
        fontSize: 32,
        fontWeight: FontWeight.w600,
        height: 1.25,
        letterSpacing: 0.0,
      );

  static TextStyle h1(Color color) => TextStyle(
        color: color,
        fontSize: 26,
        fontWeight: FontWeight.w600,
        height: 1.28,
        letterSpacing: 0.0,
      );

  static TextStyle h2(Color color) => TextStyle(
        color: color,
        fontSize: 22,
        fontWeight: FontWeight.w600,
        height: 1.3,
        letterSpacing: 0.0,
      );

  /// Screen & section titles: 20 sp, w600.
  static TextStyle h3(Color color) => TextStyle(
        color: color,
        fontSize: 20,
        fontWeight: FontWeight.w600,
        height: 1.32,
        letterSpacing: 0.0,
      );

  /// Screen title alias: 20 sp, w600.
  static TextStyle title(Color color) => TextStyle(
        color: color,
        fontSize: 20,
        fontWeight: FontWeight.w600,
        height: 1.32,
        letterSpacing: 0.0,
      );

  /// Body text: 16 sp, line height 1.45.
  static TextStyle bodyLarge(Color color) => TextStyle(
        color: color,
        fontSize: 16,
        fontWeight: FontWeight.w400,
        height: 1.45,
        letterSpacing: 0.0,
      );

  /// Body text: 16 sp, line height 1.45.
  static TextStyle body(Color color) => TextStyle(
        color: color,
        fontSize: 16,
        fontWeight: FontWeight.w400,
        height: 1.45,
        letterSpacing: 0.0,
      );

  /// Control & action label: 15 sp, w500.
  static TextStyle label(Color color, {FontWeight weight = FontWeight.w500}) =>
      TextStyle(
        color: color,
        fontSize: 15,
        fontWeight: weight,
        height: 1.35,
        letterSpacing: 0.0,
      );

  static TextStyle caption(Color color) => TextStyle(
        color: color,
        fontSize: 13,
        fontWeight: FontWeight.w400,
        height: 1.38,
        letterSpacing: 0.0,
      );

  static TextStyle numeric(
    Color color, {
    double size = 13,
    FontWeight weight = FontWeight.w500,
    double letterSpacing = 0.0,
    double? height,
  }) =>
      TextStyle(
        color: color,
        fontSize: size,
        fontWeight: weight,
        letterSpacing: letterSpacing < 0 ? 0.0 : letterSpacing,
        height: height,
        fontFeatures: tabular,
      );
}

/// Adaptive viewport breakpoints for phones, foldables, tablets, and wide screens.
class JotlookLayoutInfo {
  const JotlookLayoutInfo({
    required this.width,
    required this.height,
  });

  final double width;
  final double height;

  bool get isCompact => width < 600;
  bool get isTablet => width >= 600 && width < 1024;
  bool get isExpanded => width >= 1024;
  bool get useNavigationRail => width >= 720;

  double get horizontalPadding => isExpanded
      ? JotlookSpacing.s32
      : (isTablet ? JotlookSpacing.s24 : JotlookSpacing.s16);

  double get maxReadingWidth => isExpanded ? 760.0 : (isTablet ? 640.0 : width);
  double get maxWorkspaceWidth =>
      isExpanded ? 1120.0 : (isTablet ? 860.0 : width);

  int get gridColumns => width >= 1024 ? 5 : (width >= 600 ? 4 : 3);

  static JotlookLayoutInfo of(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return JotlookLayoutInfo(width: size.width, height: size.height);
  }
}
