# Jotlook — UI/UX Audit Report

## 1. Repository & Stack Discovery

- **Framework:** Flutter `3.50.0` / Dart `3.14.0` (`material_ui` package, `flutter_riverpod` state management).
- **Supported Native Platforms:** Android (`compileSdk = 37`, `minSdk = 23`, Kotlin CameraX + hardware `LivingVideoPlayer` + PCM SFX) and iOS (`Runner`, `Assets.xcassets`). No `web/`, `windows/`, `macos/`, or `linux/` targets exist.
- **Core Architecture:** Offline-first SQLite v5 (`JotlookDatabase`), local media directories (`photos/`, `thumbs/`, `audio/`, `videos/`), Riverpod providers (`lib/state/app_providers.dart`), OpenStreetMap tile caching (`flutter_map`), SHA-256 verified ZIP backups, PIN + Biometric lock.

## 2. Full Screen & Overlay Inventory Audited

1. `CameraHomeScreen` (`lib/features/camera/camera_home_screen.dart`)
2. `TikTokTagShutterBar` (`lib/features/camera/tiktok_tag_shutter.dart`)
3. `BubbleNoteComposerOverlay` (`lib/features/camera/bubble_note_composer_overlay.dart`)
4. `PersonaSetupScreen` (`lib/features/onboarding/persona_setup_screen.dart`)
5. `PinLockScreen` (`lib/features/security/pin_lock_screen.dart`)
6. `CalendarHubScreen` — Desk, Calendar, Library/Search (`lib/features/calendar/calendar_hub_screen.dart`)
7. `DayTimelineScreen` & `_OrganicPhotoLightbox` (`lib/features/calendar/day_timeline_screen.dart`)
8. `PhotoMapView` (`lib/features/map/photo_map_view.dart`)
9. `RecapStudioView` (`lib/features/recap/recap_studio_view.dart`)
10. `LivingFilmReelDialog` (`lib/features/recap/living_film_reel_dialog.dart`)
11. `JourneyManagerScreen` & `IconVaultPickerSheet` (`lib/features/recap/journey_manager_screen.dart`)
12. `SettingsScreen` (`lib/features/settings/settings_screen.dart`)
13. `PrivacyPolicyScreen` & `PaywallScreen` (`lib/features/settings/`)

## 3. UI/UX Issues Identified Prior to Redesign

| Area | Finding | Resolution Applied |
|---|---|---|
| **Visual Identity Fragmentation** | Warm sepia/brown paper colors (`#1E1A16`, `#FDFAF4`, `#9E2A2B`, `#E0533C`) clashed with the crisp obsidian/white/red `#FF2D22` brand mark. | Unified entire palette around `#08090D` / `#F6F7F9` + `#FF2D22` / `#D61F17` semantic tokens in `JotlookThemeTokens`. |
| **Emoji Used as Functional Icons** | Persona selectors, desk banners, milestone chips, and settings used raw Unicode emojis (`🌙`, `👶`, `🐾`, `✈️`) alongside Lucide icons. | Replaced all functional UI emojis with unified Lucide stroke icons (`moonStar`, `baby`, `pawPrint`, `compass`) while preserving user-selectable `JourneyIconCatalog` tag icons. |
| **Nested Card-in-Card & Tilted Surfaces** | Desk empty state nested containers inside rotated cards; artifact cards applied random `Transform.rotate` tilt and decorative gradients. | Replaced with single-layer geometric `JotlookSurfaceCard` and `JotlookEmptyState` on an aligned grid. |
| **Component Duplication** | Nearly every screen hand-rolled its own CTA buttons, inputs, badges, and empty states with inconsistent heights (`36dp`–`52dp`) and radii. | Built standardized `JotlookButton`, `JotlookTextField`, `JotlookSurfaceCard`, `JotlookBadge`, `JotlookBrandMark`, `JotlookEmptyState`, `JotlookResponsiveBody`. |
| **Glassmorphism Overuse** | Every bottom sheet and bottom dock ran real-time `BackdropFilter(sigma: 20)` blurs, causing visual mud in Light Mode and unnecessary GPU cost. | Replaced modal sheets and dock chrome with crisp architectural elevated surfaces (`tokens.surface` / `tokens.surfaceElevated`) and `1px` `tokens.hairline` borders. |
| **Tablet & Wide Viewport Stretching** | Feeds stretched full width across 768–1440dp tablets; bottom dock floated wide; Library locked to 3 columns. | Added `JotlookLayoutInfo`, `JotlookResponsiveBody`, adaptive left `NavigationRail` (`>= 720dp`), 2-column Persona onboarding grid, and adaptive 3/4/5-column Library grid. |
| **Accessibility Gaps** | Many icon buttons lacked tooltips/semantic labels; PIN keypad had no width clamp on tablets; text scaling was tightly clamped at `1.15x`; OS Reduce Motion was ignored; `#FFFFFF` on `#FF2D22` was ~3.99:1 (< 4.5:1 AA). | Added `Semantics` & tooltips, WCAG AA `#D61F17` accessible button fill (`>= 4.6:1`), `JotlookMotion.reduceMotion` guards, 48dp hit targets, and `1.35x` Dynamic Type ceiling. |
| **Business Logic Verification** | All 100% offline SQLite v5, CameraX 3s LIVE clips, 4.5s audio bites, GPS/map, Time Capsules, and ZIP backups needed zero behavioral regression. | Kept 100% of data models, repositories, services, platform channels, package IDs, and business flows intact. |
