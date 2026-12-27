# Jotlook — Design System Specification

Single source of truth implemented in:
- `lib/core/design_system/jotlook_tokens.dart`
- `lib/core/theme/jotlook_theme.dart`
- `lib/core/design_system/jotlook_components.dart`

## 1. Aesthetic Direction

**Premium Minimalist Technology Interface** combining Swiss-inspired typographic hierarchy, crisp 1px structural hairlines, disciplined negative space, single-layer surfaces (zero card-in-card nesting), and intentional `#FF2D22` brand punctuation.

## 2. Semantic Color Tokens (`JotlookThemeTokens`)

All components read `context.tokens` instead of hardcoding hex values. Full support for **Dark Mode**, **Light Mode**, and **System Mode** (`ThemeMode.system`).

| Semantic Token | Dark Theme (`#08090D`) | Light Theme (`#F6F7F9`) | Purpose |
|---|---|---|---|
| `background` | `#08090D` | `#F6F7F9` | Root canvas & scaffold |
| `surface` | `#14161C` | `#FFFFFF` | Primary cards, sheets, navigation rail |
| `surfaceElevated` | `#1C1F27` | `#FFFFFF` | Selected cards, floating dock, active pills |
| `surfaceSecondary` (`slotEmpty`) | `#242730` | `#F0F1F4` | Input fills, segmented tracks, icon tiles |
| `hairline` (`border`) | `#30333D` | `#E2E5EA` | Structural 0.75–1px borders & dividers |
| `textPrimary` | `#F8F9FA` | `#101218` | Headings, body copy, high-emphasis labels |
| `textSecondary` | `#A8ADB7` | `#505764` | Subtitles, supporting copy, inactive tab text |
| `textMuted` | `#747B89` | `#697180` | Metadata timestamps, hints, subtle captions |
| `brandAccent` | `#FF2D22` | `#FF2D22` | Brand highlights, LIVE tally, active icons, switches |
| `brandAccentAccessible` | `#D61F17` | `#D61F17` | Primary solid red button/badge background for `#FFFFFF` text |
| `success` | `#22C55E` | `#16A34A` | Privacy/verified indicators |
| `warning` | `#F59E0B` | `#D97706` | Warnings & expiring states |
| `error` | `#EF4444` | `#DC2626` | Destructive actions & PIN/form errors |
| `info` | `#3B82F6` | `#2563EB` | Informational cues |

## 3. Typography Scale (`JotlookTypography`)

Platform-native Vietnamese-safe sans-serif with `FontFeature.tabularFigures()` for all timestamps, countdowns, zoom multipliers, and counts.

| Token | Size (sp) | Weight | Line Height | Tracking |
|---|---:|---:|---:|---:|
| `display` | 40 | 700 | 1.15 | -1.1 |
| `h1` | 32 | 700 | 1.18 | -0.8 |
| `h2` | 24 | 600 | 1.24 | -0.5 |
| `h3` | 20 | 600 | 1.28 | -0.35 |
| `title` | 18 | 600 | 1.32 | -0.25 |
| `bodyLarge` | 16 | 400 | 1.48 | -0.1 |
| `body` | 14 | 400 | 1.46 | 0.0 |
| `label` | 13 | 500 | 1.32 | +0.05 |
| `caption` | 12 | 400 | 1.35 | +0.1 |
| `numeric` | configurable | 500–700 | tabular | +0.15 |

Dynamic font scaling is respected globally via `MediaQuery.textScaler` clamped to `0.90x – 1.35x` in `lib/main.dart`.

## 4. Spacing & Radius Scale

- **Spacing (`JotlookSpacing`):** Strict 4pt progression — `4, 8, 12, 16, 20, 24, 32, 40, 48, 64, 80`.
- **Radii (`JotlookRadius`):** `xs: 4`, `sm: 8`, `md: 12`, `lg: 16`, `xl: 24`, `full: 999`.
- **Icon Sizes (`JotlookIconSizes`):** `xs: 14`, `sm: 16`, `md: 20`, `lg: 24`, `xl: 32` using unified **Lucide** stroke icons (`lucide_icons_flutter`).

## 5. Motion Tokens (`JotlookMotion`)

- **Standard Curve:** `Cubic(0.22, 1.0, 0.36, 1.0)` (fast kinetic attack, damped precision settle).
- **Durations:** `instant: 100ms`, `micro: 150ms`, `component: 220ms`, `page: 300ms`.
- **Reduce Motion:** `JotlookMotion.resolve(context, duration)` and `JotlookMotion.reduceMotion(context)` automatically disable or simplify spatial motion whenever the OS accessibility flag `MediaQuery.disableAnimationsOf(context)` is active.
