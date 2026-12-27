import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'package:jotlook/core/design_system/jotlook_components.dart';
import 'package:jotlook/core/design_system/jotlook_tokens.dart';
import 'package:jotlook/core/theme/jotlook_theme.dart';
import 'package:jotlook/core/utils/jotlook_persona.dart';
import 'package:jotlook/state/app_providers.dart';

double _relativeLuminance(Color c) {
  double linearize(double channel) {
    return channel <= 0.03928
        ? channel / 12.92
        : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * linearize(c.r) +
      0.7152 * linearize(c.g) +
      0.0722 * linearize(c.b);
}

double _contrastRatio(Color a, Color b) {
  final l1 = _relativeLuminance(a);
  final l2 = _relativeLuminance(b);
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  group('Jetlook V5 Design System — Charcoal Dark & Warm Paper Light + WCAG AA Contrast', () {
    test('Default app settings use Charcoal Dark theme & Quick Capture Auto-Save', () {
      const defaults = AppSettingsState();
      expect(defaults.brightness, AppBrightnessPreference.dark);
      expect(defaults.previewBeforeSave, isFalse);
      expect(defaults.livePhotoEnabled, isTrue);
      expect(defaults.reduceMotionOverride, isFalse);
    });

    test('Light theme (#F8F8F6 / #1D1E1E) tokens match V5 specification', () {
      final light = JotlookThemeTokens.forBrightness(isDark: false);
      expect(light.background, const Color(0xFFF8F8F6));
      expect(light.surface, const Color(0xFFFFFFFF));
      expect(light.textPrimary, const Color(0xFF1D1E1E));
      expect(light.brandAccent, isNot(const Color(0xFFFF2D22)));
    });

    test('Dark theme (#121314 / #FBFBFA) tokens match V5 specification', () {
      final dark = JotlookThemeTokens.forBrightness(isDark: true);
      expect(dark.background, const Color(0xFF121314));
      expect(dark.textPrimary, const Color(0xFFFBFBFA));
      expect(dark.background, isNot(const Color(0xFF000000)));
      expect(dark.brandAccent, isNot(const Color(0xFFFF2D22)));
    });

    test('Dark & Light primary, secondary, muted & primary CTA pass WCAG AA 4.5:1',
        () {
      final dark = JotlookThemeTokens.forBrightness(isDark: true);
      final light = JotlookThemeTokens.forBrightness(isDark: false);

      expect(_contrastRatio(dark.textPrimary, dark.background), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(dark.textPrimary, dark.surface), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(dark.textSecondary, dark.background), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(dark.textSecondary, dark.surface), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(dark.textMuted, dark.background), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(dark.accentForeground, dark.brandAccent), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(dark.accentForeground, dark.brandAccentAccessible), greaterThanOrEqualTo(4.5));

      expect(_contrastRatio(light.textPrimary, light.background), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(light.textPrimary, light.surface), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(light.textSecondary, light.background), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(light.textSecondary, light.surface), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(light.textMuted, light.background), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(light.textMuted, light.surface), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(light.accentForeground, light.brandAccentAccessible), greaterThanOrEqualTo(4.5));
    });

    test('All 4 personas expose unified Lucide functional icons & brand accent', () {
      for (final persona in JotlookPersona.values) {
        expect(persona.icon, isA<IconData>());
        expect(persona.accentColor, JotlookBrandTokens.brandPrimary);
      }
    });
  });

  group('Jotlook Responsive Breakpoints', () {
    test('Phone, tablet, and expanded viewports select expected layout tokens', () {
      const phone = JotlookLayoutInfo(width: 390, height: 844);
      expect(phone.isCompact, isTrue);
      expect(phone.useNavigationRail, isFalse);
      expect(phone.gridColumns, 3);
      expect(phone.horizontalPadding, JotlookSpacing.s16);

      const tablet = JotlookLayoutInfo(width: 768, height: 1024);
      expect(tablet.isTablet, isTrue);
      expect(tablet.useNavigationRail, isTrue);
      expect(tablet.gridColumns, 4);
      expect(tablet.maxReadingWidth, 640.0);

      const expanded = JotlookLayoutInfo(width: 1280, height: 800);
      expect(expanded.isExpanded, isTrue);
      expect(expanded.useNavigationRail, isTrue);
      expect(expanded.gridColumns, 5);
      expect(expanded.maxReadingWidth, 760.0);
    });
  });

  group('Jotlook Core Components Widget Smoke Tests', () {
    for (final isDark in [true, false]) {
      testWidgets(
        'Renders JotlookButton, SurfaceCard, Badge, EmptyState in ${isDark ? "Dark" : "Light"} mode',
        (tester) async {
          var tapped = false;
          await tester.pumpWidget(
            MaterialApp(
              theme: buildJotlookTheme(isDark: isDark),
              home: Scaffold(
                body: JotlookResponsiveBody(
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        JotlookSurfaceCard(
                          highlighted: true,
                          child: Row(
                            children: const [
                              JotlookBadge(
                                icon: LucideIcons.sparkles,
                                label: 'LIVE 3s',
                                tone: JotlookBadgeTone.brand,
                              ),
                            ],
                          ),
                        ),
                        JotlookEmptyState(
                          icon: LucideIcons.camera,
                          title: 'Empty State Title',
                          subtitle: 'Clean minimal architectural copy.',
                          actionLabel: 'Take Photo',
                          actionIcon: LucideIcons.camera,
                          onAction: () => tapped = true,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );

          expect(find.text('LIVE 3s'), findsOneWidget);
          expect(find.text('Take Photo'), findsOneWidget);
          expect(tester.takeException(), isNull);

          // Verify 48dp accessible touch target on JotlookButton
          final btnSize = tester.getSize(find.byType(JotlookButton));
          expect(btnSize.height, greaterThanOrEqualTo(48.0));

          await tester.tap(find.text('Take Photo'));
          await tester.pumpAndSettle();
          expect(tapped, isTrue);
        },
      );
    }
  });
}
