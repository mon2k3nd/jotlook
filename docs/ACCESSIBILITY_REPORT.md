# Jotlook — Accessibility Report (WCAG 2.2 AA)

## 1. Automated Color Contrast Audit

Verified programmatically in `test/design_system_test.dart` using WCAG 2.2 relative luminance formula `(L1 + 0.05) / (L2 + 0.05)`:

### Dark Theme (`#08090D` canvas / `#14161C` surface)

| Foreground | Background | Calculated Ratio | WCAG 2.2 AA Threshold | Status |
|---|---|---:|---:|---|
| `textPrimary` (`#F8F9FA`) | `background` (`#08090D`) | `18.87 : 1` | `>= 4.5 : 1` | PASS (AAA) |
| `textPrimary` (`#F8F9FA`) | `surface` (`#14161C`) | `17.07 : 1` | `>= 4.5 : 1` | PASS (AAA) |
| `textSecondary` (`#A8ADB7`) | `background` (`#08090D`) | `8.88 : 1` | `>= 4.5 : 1` | PASS (AAA) |
| `textSecondary` (`#A8ADB7`) | `surface` (`#14161C`) | `8.04 : 1` | `>= 4.5 : 1` | PASS (AAA) |
| `textMuted` (`#747B89`) | `background` (`#08090D`) | `4.77 : 1` | `>= 4.5 : 1` | PASS (AA) |
| `#FFFFFF` | `brandAccentAccessible` (`#D61F17`) | `4.95 : 1` | `>= 4.5 : 1` | PASS (AA) |

### Light Theme (`#F6F7F9` canvas / `#FFFFFF` surface)

| Foreground | Background | Calculated Ratio | WCAG 2.2 AA Threshold | Status |
|---|---|---:|---:|---|
| `textPrimary` (`#101218`) | `background` (`#F6F7F9`) | `17.56 : 1` | `>= 4.5 : 1` | PASS (AAA) |
| `textPrimary` (`#101218`) | `surface` (`#FFFFFF`) | `18.84 : 1` | `>= 4.5 : 1` | PASS (AAA) |
| `textSecondary` (`#505764`) | `background` (`#F6F7F9`) | `6.81 : 1` | `>= 4.5 : 1` | PASS (AA+) |
| `textSecondary` (`#505764`) | `surface` (`#FFFFFF`) | `7.31 : 1` | `>= 4.5 : 1` | PASS (AAA) |
| `textMuted` (`#697180`) | `surface` (`#FFFFFF`) | `4.93 : 1` | `>= 4.5 : 1` | PASS (AA) |
| `#FFFFFF` | `brandAccentAccessible` (`#D61F17`) | `4.95 : 1` | `>= 4.5 : 1` | PASS (AA) |

> **Design Note on Brand Red `#FF2D22`:** Pure `#FF2D22` against `#FFFFFF` yields `~3.99 : 1` (valid for non-text UI graphics, icons, dots, focus rings, and Large Bold Text `>= 3:1`, but below `4.5:1` for regular button text). Therefore, `JotlookButton(variant: primary)` and solid white-on-red badges use `tokens.brandAccentAccessible` (`#D61F17`, `4.95 : 1`), while pure `#FF2D22` powers icons, LIVE tally dots, active tab highlights, switches, and focus borders.

## 2. Touch Targets, Semantics & Screen Readers

- **Touch Targets:** `JotlookButton` enforces `minHeight: 48dp` and `minWidth: 48dp`; `StrokeIconButton` enforces `>= 44×44dp`; `JotlookSwitch` enforces `48×44dp`; PIN keypad buttons are `72×72dp`.
- **Semantic Labels:** Added `Semantics` roles (`button`, `selected`, `toggled`, `image`) and localized Vietnamese/English tooltips on top bars, navigation dock/rail destinations, PIN digits/biometrics/backspace, map recenter/replay controls, film reel mute/close buttons, and `JotlookBrandMark`.
- **Non-Color Status Encoding:** Every semantic state (`JotlookBadge`, PIN errors, Time Capsule locks, LIVE 3s recording indicators) pairs a crisp Lucide icon and/or text label with color — never color alone.

## 3. Dynamic Type & Reduced Motion

- **Dynamic Font Scaling:** Global `MediaQuery.textScaler` clamp expanded to `0.90x – 1.35x` in `lib/main.dart`, and fixed-height clipping containers removed in redesigned components.
- **Reduce Motion (`MediaQuery.disableAnimationsOf`):** Implemented `JotlookMotion.resolve(context, duration)` and `JotlookMotion.reduceMotion(context)`. Respected by `JotlookPageRoute`, `EditorialEntrance`, `JotlookButton`, `StrokeIconButton`, `JotlookSwitch`, `PinLockScreen` (disables error shake & scales cleanly), `PersonaSetupScreen`, and `CalendarHubScreen` tab transitions.

## 4. Remaining Manual Accessibility Verification

- Live TalkBack (Android) and VoiceOver (iOS) swipe-order walkthrough on physical devices, particularly on the custom CameraX organic viewfinder and interactive `FlutterMap` canvas.
