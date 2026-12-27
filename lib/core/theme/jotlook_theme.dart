import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design_system/jotlook_tokens.dart';

/// Neutral Monochrome V5 Brand Tokens:
/// - Charcoal Dark default (`#121314`) + crisp off-white (`#FBFBFA`)
/// - Light Paper option (`#F8F8F6`) + deep ink (`#1D1E1E`)
/// - Only the user's real photo colors serve as visual accents.
/// Preserves the pristine original icon/logo assets in `assets/branding/` untouched.
class JotlookBrandTokens {
  const JotlookBrandTokens._();

  static const Color skyPrimary = Color(0xFF232528);
  static const Color brandPrimary = Color(0xFF1D1E1E);
  static const Color brandPrimaryAccessible = Color(0xFF1D1E1E);
  static const Color moonlightPrimary = Color(0xFFFBFBFA);
  static const Color moonlightAccentAccessible = Color(0xFFFBFBFA);

  /// Charcoal Dark canvas (`#121314`).
  static const Color primary = Color(0xFF121314);

  /// Crisp ink accent (`#FBFBFA` dark / `#1D1E1E` light).
  static const Color accent = Color(0xFFFBFBFA);

  /// Pure crisp white (`#FBFBFA`).
  static const Color mark = Color(0xFFFBFBFA);

  /// Neutral subtle contour tones (zero rainbow / pastel glow).
  static const Color lightBubbleSky = Color(0xFFE2E2DE);
  static const Color lightBubbleLavender = Color(0xFFDCDCD8);
  static const Color lightBubbleMint = Color(0xFFE6E6E2);

  static const Color darkBubbleSky = Color(0xFF2D2F33);
  static const Color darkBubbleLavender = Color(0xFF282A2E);
  static const Color darkBubbleMint = Color(0xFF323438);

  /// Transparent RGBA high-res master logo for in-app branding contexts.
  static const String masterLogoAsset =
      'assets/branding/logo_master_transparent_4x.png';

  /// Opaque dark-background icon variant.
  static const String darkIconAsset = 'assets/branding/icon_dark_1024.png';

  /// Opaque light-background icon variant.
  static const String lightIconAsset = 'assets/branding/icon_light_1024.png';
}

/// Editorial motion curve: Cubic(0.22, 1.0, 0.36, 1.0)
const Curve kEditorialCurve = JotlookMotion.standardCurve;

/// Crisp tabular numeral feature so timestamps, countdowns, zoom ratios, and
/// calendar counts stay rhythmically aligned without crude Android monospace.
const List<FontFeature> kTabularFigures = [FontFeature.tabularFigures()];

/// Clean editorial numeric style using proportional typography with tabular
/// figure alignment instead of mismatched Android Droid Sans Mono.
TextStyle jotlookNumericStyle({
  required Color color,
  double fontSize = 12.0,
  FontWeight fontWeight = FontWeight.w500,
  double letterSpacing = 0.15,
  double? height,
}) {
  return TextStyle(
    color: color,
    fontSize: fontSize,
    fontWeight: fontWeight,
    letterSpacing: letterSpacing,
    height: height,
    fontFeatures: kTabularFigures,
  );
}

/// Matching system status bar & navigation bar style so Light mode ALWAYS
/// shows dark readable status-bar clock/icons and Dark mode shows light icons.
SystemUiOverlayStyle jotlookSystemOverlayStyle(bool isDark) {
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
    statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness:
        isDark ? Brightness.light : Brightness.dark,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarContrastEnforced: false,
  );
}

enum AppBrightnessPreference {
  dark,
  light,
  system,
}

/// Kept for schema compatibility; UI chrome stays strictly monochrome.
enum MoodThemeId {
  minimal,
  calm,
  warm,
  love,
  dreamy,
  free,
}

extension MoodThemeIdX on MoodThemeId {
  String get key => name;

  static MoodThemeId fromKey(String? value) {
    for (final item in MoodThemeId.values) {
      if (item.name == value) return item;
    }
    return MoodThemeId.minimal;
  }

  static MoodThemeId? fromNullableKey(String? value) {
    if (value == null || value.isEmpty) return null;
    for (final item in MoodThemeId.values) {
      if (item.name == value) return item;
    }
    return null;
  }
}

class MoodAccentSpec {
  const MoodAccentSpec({
    required this.id,
    required this.darkAccent,
    required this.darkOnAccent,
    required this.darkSoft,
    required this.lightAccent,
    required this.lightOnAccent,
    required this.lightSoft,
  });

  final MoodThemeId id;
  final Color darkAccent;
  final Color darkOnAccent;
  final Color darkSoft;
  final Color lightAccent;
  final Color lightOnAccent;
  final Color lightSoft;
}

const _skyInkDark = Color(0xFFFBFBFA);
const _skyInkDarkOn = Color(0xFF121314);
const _skySoftDark = Color(0xFF232528);
const _skyInkLight = Color(0xFF1D1E1E);
const _skyInkLightOn = Color(0xFFF8F8F6);
const _skySoftLight = Color(0xFFEBEBE8);

/// Unified Soft Sky Morning / Moonlight palette: calm airy chrome lets user photos shine.
const Map<MoodThemeId, MoodAccentSpec> kMoodAccentSpecs = {
  MoodThemeId.minimal: MoodAccentSpec(
    id: MoodThemeId.minimal,
    darkAccent: _skyInkDark,
    darkOnAccent: _skyInkDarkOn,
    darkSoft: _skySoftDark,
    lightAccent: _skyInkLight,
    lightOnAccent: _skyInkLightOn,
    lightSoft: _skySoftLight,
  ),
  MoodThemeId.calm: MoodAccentSpec(
    id: MoodThemeId.calm,
    darkAccent: _skyInkDark,
    darkOnAccent: _skyInkDarkOn,
    darkSoft: _skySoftDark,
    lightAccent: _skyInkLight,
    lightOnAccent: _skyInkLightOn,
    lightSoft: _skySoftLight,
  ),
  MoodThemeId.warm: MoodAccentSpec(
    id: MoodThemeId.warm,
    darkAccent: _skyInkDark,
    darkOnAccent: _skyInkDarkOn,
    darkSoft: _skySoftDark,
    lightAccent: _skyInkLight,
    lightOnAccent: _skyInkLightOn,
    lightSoft: _skySoftLight,
  ),
  MoodThemeId.love: MoodAccentSpec(
    id: MoodThemeId.love,
    darkAccent: _skyInkDark,
    darkOnAccent: _skyInkDarkOn,
    darkSoft: _skySoftDark,
    lightAccent: _skyInkLight,
    lightOnAccent: _skyInkLightOn,
    lightSoft: _skySoftLight,
  ),
  MoodThemeId.dreamy: MoodAccentSpec(
    id: MoodThemeId.dreamy,
    darkAccent: _skyInkDark,
    darkOnAccent: _skyInkDarkOn,
    darkSoft: _skySoftDark,
    lightAccent: _skyInkLight,
    lightOnAccent: _skyInkLightOn,
    lightSoft: _skySoftLight,
  ),
  MoodThemeId.free: MoodAccentSpec(
    id: MoodThemeId.free,
    darkAccent: _skyInkDark,
    darkOnAccent: _skyInkDarkOn,
    darkSoft: _skySoftDark,
    lightAccent: _skyInkLight,
    lightOnAccent: _skyInkLightOn,
    lightSoft: _skySoftLight,
  ),
};

@immutable
class JotlookThemeTokens extends ThemeExtension<JotlookThemeTokens> {
  const JotlookThemeTokens({
    required this.isDark,
    required this.moodId,
    required this.background,
    required this.surface,
    required this.surfaceElevated,
    required this.slotEmpty,
    required this.selectedSurface,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.hairline,
    required this.accent,
    required this.onAccent,
    required this.accentSoft,
    required this.brandPrimary,
    required this.brandAccent,
    required this.brandAccentAccessible,
    required this.accentForeground,
    required this.bubbleSky,
    required this.bubbleLavender,
    required this.bubbleMint,
    required this.success,
    required this.warning,
    required this.error,
    required this.info,
  });

  final bool isDark;
  final MoodThemeId moodId;
  final Color background;
  final Color surface;
  final Color surfaceElevated;

  /// Secondary surface (`#23394D` dark / `#EDF5FA` light).
  final Color slotEmpty;

  /// Selected tint surface (`#20364C` dark / `#E4F2FC` light).
  final Color selectedSurface;

  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;

  /// Hairline divider (`#263B50` dark / `#DCE8F2` light).
  final Color hairline;

  /// High-contrast neutral ink foreground/surface pair.
  final Color accent;
  final Color onAccent;
  final Color accentSoft;

  /// Soft Sky pastel brand surface (`#A8D8FA` light / `#A4D8FF` dark).
  final Color brandPrimary;

  /// Soft Sky accent (`#398BC8` light / `#A4D8FF` dark) for active icons & indicators.
  final Color brandAccent;

  /// WCAG AA >= 4.5:1 deep sky fill for crisp white foreground button labels.
  final Color brandAccentAccessible;

  /// High-contrast foreground paired with primary accent surfaces (`#FFFFFF` light / `#0E1C2A` dark).
  final Color accentForeground;

  /// Iridescent living bubble reflection palette.
  final Color bubbleSky;
  final Color bubbleLavender;
  final Color bubbleMint;

  /// Semantic status colors (red is strictly reserved for `error` / destructive actions).
  final Color success;
  final Color warning;
  final Color error;
  final Color info;

  Color get surfaceSecondary => slotEmpty;
  Color get border => hairline;

  factory JotlookThemeTokens.forBrightness({
    required bool isDark,
    MoodThemeId moodId = MoodThemeId.minimal,
  }) {
    if (isDark) {
      // DARK THEME — CHARCOAL (#121314 / #FBFBFA)
      return JotlookThemeTokens(
        isDark: true,
        moodId: moodId,
        background: const Color(0xFF121314),
        surface: const Color(0xFF1A1B1D),
        surfaceElevated: const Color(0xFF222427),
        slotEmpty: const Color(0xFF232528),
        selectedSurface: const Color(0xFF2B2D31),
        textPrimary: const Color(0xFFFBFBFA),
        textSecondary: const Color(0xFFA8AAB0),
        textMuted: const Color(0xFF81848B),
        hairline: const Color(0xFF2B2D31),
        accent: _skyInkDark,
        onAccent: _skyInkDarkOn,
        accentSoft: _skySoftDark,
        brandPrimary: const Color(0xFFFBFBFA),
        brandAccent: const Color(0xFFFBFBFA),
        brandAccentAccessible: const Color(0xFFFBFBFA),
        accentForeground: const Color(0xFF121314),
        bubbleSky: JotlookBrandTokens.darkBubbleSky,
        bubbleLavender: JotlookBrandTokens.darkBubbleLavender,
        bubbleMint: JotlookBrandTokens.darkBubbleMint,
        success: const Color(0xFF5DC488),
        warning: const Color(0xFFE2B35A),
        error: const Color(0xFFE05D5D),
        info: const Color(0xFFB7BAC2),
      );
    }
    // LIGHT THEME — WARM PAPER (#F8F8F6 / #1D1E1E)
    return JotlookThemeTokens(
      isDark: false,
      moodId: moodId,
      background: const Color(0xFFF8F8F6),
      surface: const Color(0xFFFFFFFF),
      surfaceElevated: const Color(0xFFFFFFFF),
      slotEmpty: const Color(0xFFEFEFED),
      selectedSurface: const Color(0xFFE6E6E2),
      textPrimary: const Color(0xFF1D1E1E),
      textSecondary: const Color(0xFF5C5E60),
      textMuted: const Color(0xFF6B6D70),
      hairline: const Color(0xFFE3E3DF),
      accent: _skyInkLight,
      onAccent: _skyInkLightOn,
      accentSoft: _skySoftLight,
      brandPrimary: const Color(0xFF1D1E1E),
      brandAccent: const Color(0xFF1D1E1E),
      brandAccentAccessible: const Color(0xFF1D1E1E),
      accentForeground: const Color(0xFFF8F8F6),
      bubbleSky: JotlookBrandTokens.lightBubbleSky,
      bubbleLavender: JotlookBrandTokens.lightBubbleLavender,
      bubbleMint: JotlookBrandTokens.lightBubbleMint,
      success: const Color(0xFF2E8555),
      warning: const Color(0xFFB67C23),
      error: const Color(0xFFC93E3E),
      info: const Color(0xFF4A4D52),
    );
  }

  @override
  JotlookThemeTokens copyWith({
    bool? isDark,
    MoodThemeId? moodId,
    Color? background,
    Color? surface,
    Color? surfaceElevated,
    Color? slotEmpty,
    Color? selectedSurface,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? hairline,
    Color? accent,
    Color? onAccent,
    Color? accentSoft,
    Color? brandPrimary,
    Color? brandAccent,
    Color? brandAccentAccessible,
    Color? accentForeground,
    Color? bubbleSky,
    Color? bubbleLavender,
    Color? bubbleMint,
    Color? success,
    Color? warning,
    Color? error,
    Color? info,
  }) {
    return JotlookThemeTokens(
      isDark: isDark ?? this.isDark,
      moodId: moodId ?? this.moodId,
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      slotEmpty: slotEmpty ?? this.slotEmpty,
      selectedSurface: selectedSurface ?? this.selectedSurface,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      hairline: hairline ?? this.hairline,
      accent: accent ?? this.accent,
      onAccent: onAccent ?? this.onAccent,
      accentSoft: accentSoft ?? this.accentSoft,
      brandPrimary: brandPrimary ?? this.brandPrimary,
      brandAccent: brandAccent ?? this.brandAccent,
      brandAccentAccessible:
          brandAccentAccessible ?? this.brandAccentAccessible,
      accentForeground: accentForeground ?? this.accentForeground,
      bubbleSky: bubbleSky ?? this.bubbleSky,
      bubbleLavender: bubbleLavender ?? this.bubbleLavender,
      bubbleMint: bubbleMint ?? this.bubbleMint,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      error: error ?? this.error,
      info: info ?? this.info,
    );
  }

  @override
  JotlookThemeTokens lerp(ThemeExtension<JotlookThemeTokens>? other, double t) {
    if (other is! JotlookThemeTokens) return this;
    return JotlookThemeTokens(
      isDark: t < 0.5 ? isDark : other.isDark,
      moodId: t < 0.5 ? moodId : other.moodId,
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      slotEmpty: Color.lerp(slotEmpty, other.slotEmpty, t)!,
      selectedSurface: Color.lerp(selectedSurface, other.selectedSurface, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      hairline: Color.lerp(hairline, other.hairline, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      brandPrimary: Color.lerp(brandPrimary, other.brandPrimary, t)!,
      brandAccent: Color.lerp(brandAccent, other.brandAccent, t)!,
      brandAccentAccessible:
          Color.lerp(brandAccentAccessible, other.brandAccentAccessible, t)!,
      accentForeground:
          Color.lerp(accentForeground, other.accentForeground, t)!,
      bubbleSky: Color.lerp(bubbleSky, other.bubbleSky, t)!,
      bubbleLavender: Color.lerp(bubbleLavender, other.bubbleLavender, t)!,
      bubbleMint: Color.lerp(bubbleMint, other.bubbleMint, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      error: Color.lerp(error, other.error, t)!,
      info: Color.lerp(info, other.info, t)!,
    );
  }
}

extension JotlookThemeContextX on BuildContext {
  JotlookThemeTokens get tokens =>
      Theme.of(this).extension<JotlookThemeTokens>() ??
      JotlookThemeTokens.forBrightness(isDark: true);
}

ThemeData buildJotlookTheme({
  required bool isDark,
  MoodThemeId moodId = MoodThemeId.minimal,
}) {
  final tokens = JotlookThemeTokens.forBrightness(
    isDark: isDark,
    moodId: moodId,
  );
  final base = isDark ? ThemeData.dark() : ThemeData.light();

  return base.copyWith(
    brightness: isDark ? Brightness.dark : Brightness.light,
    scaffoldBackgroundColor: tokens.background,
    canvasColor: tokens.background,
    cardColor: tokens.surface,
    dividerColor: tokens.hairline,
    // Eliminate generic Android ink ripples so every press uses Jotlook's tactile spring
    splashFactory: NoSplash.splashFactory,
    splashColor: Colors.transparent,
    highlightColor: Colors.transparent,
    hoverColor: Colors.transparent,
    colorScheme: (isDark ? const ColorScheme.dark() : const ColorScheme.light())
        .copyWith(
      primary: tokens.brandAccent,
      onPrimary: tokens.accentForeground,
      secondary: tokens.brandPrimary,
      onSecondary: tokens.textPrimary,
      surface: tokens.surface,
      onSurface: tokens.textPrimary,
      error: tokens.error,
      outline: tokens.hairline,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: tokens.background,
      foregroundColor: tokens.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      titleTextStyle: JotlookTypography.title(tokens.textPrimary)
          .copyWith(fontSize: 16),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor:
          tokens.isDark ? tokens.surfaceElevated : const Color(0xFF1D1E1E),
      contentTextStyle: JotlookTypography.label(
        const Color(0xFFFBFBFA),
        weight: FontWeight.w500,
      ),
      actionTextColor: const Color(0xFFFBFBFA),
      behavior: SnackBarBehavior.floating,
      elevation: 0,
      insetPadding: const EdgeInsets.fromLTRB(
        JotlookSpacing.s20,
        0,
        JotlookSpacing.s20,
        JotlookSpacing.s16,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: JotlookRadius.brLg,
        side: BorderSide(
          color: tokens.isDark
              ? tokens.hairline
              : Colors.white.withValues(alpha: 0.14),
          width: 0.75,
        ),
      ),
    ),
    textTheme: base.textTheme
        .copyWith(
          displayLarge: JotlookTypography.display(tokens.textPrimary),
          headlineLarge: JotlookTypography.h1(tokens.textPrimary),
          headlineMedium: JotlookTypography.h2(tokens.textPrimary),
          headlineSmall: JotlookTypography.h3(tokens.textPrimary),
          titleMedium: JotlookTypography.title(tokens.textPrimary),
          bodyLarge: JotlookTypography.bodyLarge(tokens.textPrimary),
          bodyMedium: JotlookTypography.body(tokens.textPrimary),
          labelMedium: JotlookTypography.label(tokens.textPrimary),
          bodySmall: JotlookTypography.caption(tokens.textMuted),
        )
        .apply(
          bodyColor: tokens.textPrimary,
          displayColor: tokens.textPrimary,
        ),
    extensions: [tokens],
  );
}

/// Calm Soft Sky / Moonlight ThemeData wrapper for platform DatePicker & TimePicker dialogs.
ThemeData jotlookPickerTheme(BuildContext context) {
  final tokens = context.tokens;
  final base = Theme.of(context);
  final scheme = (tokens.isDark
          ? const ColorScheme.dark()
          : const ColorScheme.light())
      .copyWith(
    primary: tokens.brandAccent,
    onPrimary: tokens.accentForeground,
    secondary: tokens.brandPrimary,
    onSecondary: tokens.textPrimary,
    surface: tokens.surface,
    onSurface: tokens.textPrimary,
    surfaceContainerHighest: tokens.slotEmpty,
    outline: tokens.hairline,
  );

  return base.copyWith(
    colorScheme: scheme,
    dialogTheme: DialogThemeData(
      backgroundColor: tokens.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(
          color: tokens.hairline,
          width: 0.8,
        ),
      ),
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: tokens.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      headerBackgroundColor: tokens.selectedSurface,
      headerForegroundColor: tokens.textPrimary,
      dividerColor: tokens.hairline,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(
          color: tokens.hairline,
          width: 0.8,
        ),
      ),
    ),
    timePickerTheme: TimePickerThemeData(
      backgroundColor: tokens.surface,
      elevation: 0,
      dialBackgroundColor: tokens.slotEmpty,
      dialHandColor: tokens.brandAccent,
      dialTextColor: tokens.textPrimary,
      hourMinuteColor: tokens.selectedSurface,
      hourMinuteTextColor: tokens.textPrimary,
      dayPeriodColor: tokens.slotEmpty,
      dayPeriodTextColor: tokens.textPrimary,
      dayPeriodBorderSide: BorderSide(color: tokens.hairline, width: 0.7),
      entryModeIconColor: tokens.textMuted,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(
          color: tokens.hairline,
          width: 0.8,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: tokens.brandAccent,
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
      ),
    ),
  );
}
