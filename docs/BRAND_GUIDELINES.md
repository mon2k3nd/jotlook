# Jotlook — Brand Guidelines

## 1. Brand DNA & Mark Analysis

The official Jotlook brand mark (sourced verbatim from `Antigravity_AppIcon_Kit`) defines the visual language across the entire application:

- **Geometry:** A precision white (`#FFFFFF`) stylized curved ribbon forming an abstract, forward-moving "J" silhouette.
- **Focal Accent:** A single geometric crimson-red dot (`#FF2D22`) anchored near center-left inside the negative space of the white ribbon — evoking a camera tally LED, shutter focal point, and wax seal simultaneously.
- **Ground:** Deep obsidian carbon (`#08090D`, 100% opaque on store icons).
- **Zero Ornament:** No text, no slogans, no external borders, no drop shadows, no artificial gradients or gloss baked into the mark.

### Brand Spirit
- **Precision & Technology:** Crisp hairlines, tabular numbers, optical darkroom surfaces.
- **Kinetic Motion:** Curves and transitions inspired by the sweeping ribbon (`Cubic(0.22, 1.0, 0.36, 1.0)`).
- **Private Confidence:** 100% offline-first, monochrome gallery framing where the user's real photographs supply all organic color, punctuated purposefully by Brand Red.

## 2. Official Brand Color Palette

| Role | Token | Hex | Purpose |
|---|---|---|---|
| Brand Primary Accent | `JotlookBrandTokens.brandPrimary` / `tokens.brandAccent` | `#FF2D22` | Active indicators, LIVE 3s tally LED, switches, focus rings, progress arcs, selected navigation icons |
| Brand Accessible Fill | `JotlookBrandTokens.brandPrimaryAccessible` / `tokens.brandAccentAccessible` | `#D61F17` | Solid red primary button/badge fills with `#FFFFFF` foreground text (WCAG 2.2 AA `>= 4.6:1`) |
| Brand Obsidian | `JotlookBrandTokens.primary` | `#08090D` | App icon ground, Dark Theme canvas, Splash screen background |
| Brand Mark White | `JotlookBrandTokens.mark` | `#FFFFFF` | Mark ribbon stroke and high-contrast foreground on red/dark pills |

### Usage Rules for Brand Red
- **Do** reserve `#FF2D22` / `#D61F17` for high-signal brand cues: primary CTAs, LIVE 3s capture dot, active tab/navigation icons, selected onboarding/plan rings, Today marker, and Time-Lock seal rings.
- **Do not** wash entire screens in red, use red as generic card backgrounds, or conflate Brand Red with destructive/error states (`tokens.error`) or success/warning/info semantic badges.

## 3. Master Assets & Platform Mapping

All production brand files live in `assets/branding/` and native platform bundles:

| Asset Path | Role | Alpha / Format |
|---|---|---|
| `assets/branding/logo_master_transparent_4x.png` | High-res transparent UI mark | RGBA PNG (transparent) |
| `assets/branding/icon_dark_1024.png` | Dark surface in-app icon (`JotlookBrandMark`) | RGB PNG (opaque `#08090D`) |
| `assets/branding/icon_light_1024.png` | Light contrast reference variant | RGB PNG (opaque) |
| `assets/branding/ios_app_store_1024.png` | iOS App Store listing icon (`1024×1024`) | 24bpp RGB PNG (opaque, unrounded) |
| `assets/branding/google_play_512.png` | Google Play Store listing icon (`512×512`) | 24bpp RGB PNG (opaque, unrounded) |
| `android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml` | Android Adaptive Icon declaration (`foreground`, `background`, `monochrome`) | XML + 5 density tiers (`mdpi`–`xxxhdpi`) |
| `android/app/src/main/res/drawable-*/jotlook_splash_mark.png` | Android launch & Android 12+ splash mark on `#08090D` | RGBA PNG |
| `ios/Runner/Assets.xcassets/AppIcon.appiconset/` | Complete 15-file iOS icon catalog matching `Contents.json` | 24bpp RGB PNG (opaque) |

### Mark Protection Rules
1. Never redraw, stretch, rotate, flip, crop, or shift the red dot relative to the white ribbon.
2. Never place the transparent white mark directly on light backgrounds; use `JotlookBrandMark(showBadgeFrame: true)` (default) so the obsidian frame preserves crisp contrast in Light Mode.
3. Never round store icon corners manually; iOS and Android launchers apply system masks automatically.
